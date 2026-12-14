"""What agents can change (Settings, Privacy) lists every tool the MCP server serves, each in exactly one
row. This reads the tool names from `sanduhr_mcp.py`'s tool table and from the `tools: [...]` lists in
`Models/AgentConsents.swift`, and fails when the sets differ or a tool sits in two rows: a new tool fails
CI until it has a row, and a renamed or removed one fails until the row follows. A synthetic source proves
the Swift reader sees what it should. Standard library only:

    python3 -m unittest discover -s mac/integrations/tests
    python3 -m pytest -q mac/integrations/tests/test_agent_consents.py
"""
import os
import re
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
INTEGRATIONS = os.path.dirname(HERE)
SWIFT = os.path.join(os.path.dirname(INTEGRATIONS), "Sources", "Sanduhr", "Models", "AgentConsents.swift")

sys.path.insert(0, INTEGRATIONS)
import sanduhr_mcp  # noqa: E402  (importing it only builds its tool table; it opens nothing)

ROW = re.compile(r"""AgentConsent\(\s*(?P<id>[A-Za-z_]\w*|"[^"]+")\s*,(?P<body>.*?)tools:\s*\[(?P<tools>[^\]]*)\]\s*\)""", re.S)
TOOL = re.compile(r'"([a-z][a-z0-9_]*)"')


def swift_rows(source):
    """The rows of a Swift `AgentConsents.all`, as (id expression, [tool names]) in order."""
    return [(m.group("id"), TOOL.findall(m.group("tools"))) for m in ROW.finditer(source)]


def swift_tools(source):
    return [t for _, tools in swift_rows(source) for t in tools]


def server_tools():
    return [t["name"] for t in sanduhr_mcp.TOOLS]


class AgentConsentsTools(unittest.TestCase):
    def setUp(self):
        with open(SWIFT, encoding="utf-8") as f:
            self.source = f.read()

    def test_the_server_serves_21_tools(self):
        names = server_tools()
        self.assertEqual(len(names), len(set(names)))
        self.assertEqual(len(names), 21)

    def test_the_rows_are_found(self):
        self.assertEqual(len(swift_rows(self.source)), 9)

    def test_every_tool_is_in_a_row_and_every_row_tool_is_served(self):
        served, listed = set(server_tools()), set(swift_tools(self.source))
        self.assertEqual(served - listed, set(), "tools with no row in AgentConsents.swift")
        self.assertEqual(listed - served, set(), "row tools the server no longer serves")

    def test_no_tool_sits_in_two_rows(self):
        tools = swift_tools(self.source)
        dupes = sorted({t for t in tools if tools.count(t) > 1})
        self.assertEqual(dupes, [], "tools in more than one row")

    def test_the_tools_the_mac_drops_have_no_row(self):
        for name in sanduhr_mcp.TOOLS_NOT_ON_MAC:
            self.assertNotIn(name, swift_tools(self.source))


class SwiftReaderControl(unittest.TestCase):
    """Synthetic sources: the reader and the two checks catch what they should."""

    SYNTHETIC = '''
        static let all: [AgentConsent] = [
            AgentConsent(
                one, name: "One",
                caption: "Words, with a [bracket] and a tools: mention.",
                kind: .switch, key: "k", section: .watchers,
                tools: ["alpha", "beta_two"]),
            AgentConsent(
                "two", name: "Two", caption: "Words.", kind: .noSwitch, section: .mods,
                tools: ["gamma"]),
        ]
    '''

    def test_it_reads_rows_and_tools_in_order(self):
        rows = swift_rows(self.SYNTHETIC)
        self.assertEqual(rows, [("one", ["alpha", "beta_two"]), ('"two"', ["gamma"])])
        self.assertEqual(swift_tools(self.SYNTHETIC), ["alpha", "beta_two", "gamma"])

    def test_a_missing_tool_and_a_stale_tool_both_show(self):
        listed = set(swift_tools(self.SYNTHETIC))
        served = {"alpha", "beta_two", "delta"}
        self.assertEqual(served - listed, {"delta"})
        self.assertEqual(listed - served, {"gamma"})

    def test_a_tool_in_two_rows_shows(self):
        doubled = self.SYNTHETIC.replace('tools: ["gamma"]', 'tools: ["gamma", "alpha"]')
        tools = swift_tools(doubled)
        self.assertEqual(sorted({t for t in tools if tools.count(t) > 1}), ["alpha"])


if __name__ == "__main__":
    unittest.main()
