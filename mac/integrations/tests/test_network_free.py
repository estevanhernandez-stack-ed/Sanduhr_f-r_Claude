"""The MCP server and the statusline reach no network, by contract (repo CLAUDE.md, privacy page, What
leaves this Mac: the `claude-code` row says Sanduhr itself makes no call). This reads each file's
imports with the ast module and fails on any module that opens a connection, so a new `import socket`
fails CI before it can ship. A synthetic source proves the scan catches each form. Standard library
only:

    python3 -m unittest discover -s mac/integrations/tests
    python3 -m pytest -q mac/integrations/tests/test_network_free.py
"""
import ast
import os
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
INTEGRATIONS = os.path.dirname(HERE)
FILES = ["sanduhr_mcp.py", "sanduhr_statusline.py"]

# A module that opens, accepts or speaks over a connection, by its top-level name. `asyncio` is here
# because open_connection, start_server and create_connection live in it; nothing in these two files
# needs an event loop.
NETWORK_MODULES = {
    "socket", "socketserver", "ssl",
    "urllib", "http", "httplib", "urllib2", "urllib3", "requests", "httpx", "aiohttp",
    "asyncio", "ftplib", "smtplib", "poplib", "imaplib", "nntplib", "telnetlib", "xmlrpc",
    "websocket", "websockets", "paramiko", "twisted", "tornado", "grpc", "zmq",
}


def network_imports(source):
    """The network modules a source imports, as (line, module) pairs: `import x`, `from x import y`,
    a relative import is local and skipped, and `__import__("x")` / `import_module("x")` with a
    literal name."""
    found = []
    for node in ast.walk(ast.parse(source)):
        if isinstance(node, ast.Import):
            for alias in node.names:
                if alias.name.split(".")[0] in NETWORK_MODULES:
                    found.append((node.lineno, alias.name))
        elif isinstance(node, ast.ImportFrom):
            if node.level == 0 and node.module and node.module.split(".")[0] in NETWORK_MODULES:
                found.append((node.lineno, node.module))
        elif isinstance(node, ast.Call):
            name = node.func.attr if isinstance(node.func, ast.Attribute) else getattr(node.func, "id", "")
            if name in ("__import__", "import_module") and node.args:
                arg = node.args[0]
                if isinstance(arg, ast.Constant) and isinstance(arg.value, str) \
                        and arg.value.split(".")[0] in NETWORK_MODULES:
                    found.append((node.lineno, arg.value))
    return found


class NetworkFreeTests(unittest.TestCase):
    def test_the_server_and_the_statusline_import_no_network_module(self):
        for name in FILES:
            path = os.path.join(INTEGRATIONS, name)
            with open(path, encoding="utf-8") as f:
                source = f.read()
            self.assertEqual(network_imports(source), [], f"{name} imports a network module")

    def test_the_scan_reads_real_files(self):
        # It cannot pass vacuously: each file parses and has imports of its own for the scan to walk.
        for name in FILES:
            with open(os.path.join(INTEGRATIONS, name), encoding="utf-8") as f:
                tree = ast.parse(f.read())
            imports = [n for n in ast.walk(tree) if isinstance(n, (ast.Import, ast.ImportFrom))]
            self.assertGreater(len(imports), 5, name)

    def test_a_synthetic_import_of_each_kind_is_found(self):
        cases = {
            "import socket": "socket",
            "import socket as s": "socket",
            "import urllib.request": "urllib.request",
            "from urllib.request import urlopen": "urllib.request",
            "from http.client import HTTPSConnection": "http.client",
            "import http.server": "http.server",
            "import ssl": "ssl",
            "import requests": "requests",
            "from asyncio import open_connection": "asyncio",
            "import asyncio": "asyncio",
            "def f():\n    import socket": "socket",
            "try:\n    import urllib.parse\nexcept ImportError:\n    pass": "urllib.parse",
            "m = __import__('socket')": "socket",
            "import importlib\nm = importlib.import_module('http.client')": "http.client",
        }
        for source, module in cases.items():
            found = network_imports(source)
            self.assertEqual([m for _, m in found], [module], source)

    def test_a_synthetic_source_without_a_network_import_is_clean(self):
        clean = (
            "import json, os, re, subprocess\n"
            "from datetime import datetime\n"
            "from . import sibling\n"
            "import importlib.util\n"
            "spec = importlib.util.spec_from_file_location('x', 'x.py')\n"
            "text = 'import socket'  # a string, not an import\n"
            "# import socket\n"
        )
        self.assertEqual(network_imports(clean), [])


if __name__ == "__main__":
    unittest.main()
