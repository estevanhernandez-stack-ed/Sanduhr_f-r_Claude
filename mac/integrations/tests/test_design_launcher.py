"""The launcher in designs (plan Task 6): propose_desk accepts `launcher`, design_launcher mirrors the Swift
LauncherFormat, and get_desk passes the launcher and sprite_packs through. The shared fixtures
(Tests/SanduhrTests/Fixtures/desk-designs/) are judged by test_propose_desk.SharedFixtures. Temp folders only."""
import importlib.util
import json
import os
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SERVER = os.path.join(os.path.dirname(HERE), "sanduhr_mcp.py")

spec = importlib.util.spec_from_file_location("sanduhr_mcp_launcher", SERVER)
mcp = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mcp)

import test_propose_desk as desk  # noqa: E402  (same folder; the Base class and state_doc live there)

IMG = "a1" * 16 + ".png"


class DesignLauncher(unittest.TestCase):
    def test_launcher_is_no_longer_windows_only(self):
        self.assertNotIn("launcher", mcp.DESIGN_WINDOWS_ONLY_FIELDS)
        self.assertNotIn("launcher", mcp.DESIGN_WINDOWS_ONLY_PIECES)
        self.assertIn("launcher", mcp.DESIGN_PIECES)

    def test_a_good_launcher_is_kept_in_the_contract_shape(self):
        v = mcp.design_validate({"launcher": {"orientation": " Column ", "buttons": [
            {"kind": "app", "mac_target": "com.example.pet", "sprite": "hopper", "behavior": "alive", "runs_away": True, "catch": 2},
            {"kind": "link", "target": "https://example.com", "glow": "ABC"}]}}, [], [], launcher_images=[])
        self.assertEqual(v["status"], "ok", v["reasons"])
        self.assertEqual(mcp.design_to_json(v["design"])["launcher"], {"orientation": "column", "buttons": [
            {"kind": "app", "mac_target": "com.example.pet", "sprite": "hopper", "behavior": "alive", "runs_away": True, "catch": 2},
            {"kind": "link", "target": "https://example.com", "glow": "#aabbcc"}]})

    def test_the_image_must_be_a_name_get_desk_returned(self):
        d = {"launcher": {"buttons": [{"kind": "link", "target": "https://example.com", "image": IMG}]}}
        self.assertEqual(mcp.design_validate(d, [], [], launcher_images=[IMG])["status"], "ok")
        r = mcp.design_validate(d, [], [], launcher_images=[])
        self.assertEqual(r["reasons"], [{"field": "launcher.buttons[0].image", "message":
            "must be the stored image name from get_desk, or null; Claude cannot supply a new image"}])

    def test_nine_buttons_and_a_bad_orientation(self):
        r = mcp.design_validate({"launcher": {"orientation": "x", "buttons": [{}] * 9}}, [], [])
        self.assertEqual([x["field"] for x in r["reasons"]], ["launcher.orientation", "launcher.buttons"])


class GetDeskLauncher(desk.Base):
    def test_get_desk_lists_launcher_and_sprite_packs(self):
        launcher = {"orientation": "row", "buttons": [{"kind": "app", "mac_target": "com.example.pet", "image": IMG, "label": "Pet",
                    "glow": "#9ad7ff", "sprite": "hopper", "behavior": "alive", "runs_away": True, "catch": 3}]}
        packs = [{"id": "hopper", "name": "Hopper"}]

        def edit(doc):
            doc["launcher"] = launcher
            doc["sprite_packs"] = packs
        self.write_state(edit)
        got = mcp.build_get_desk(now=desk.NOW, paths=self.paths)
        self.assertEqual(got["launcher"], launcher)
        self.assertEqual(got["sprite_packs"], packs)

    def test_a_saved_designs_images_count_as_names_get_desk_returned(self):
        d = os.path.join(self.support, "designs")
        os.makedirs(d)
        other = "b2" * 16 + ".png"
        with open(os.path.join(d, "x.json"), "w", encoding="utf-8") as f:
            json.dump({"schema_version": 1, "id": "x", "name": "X", "pinned": False, "applied_at": "2026-12-01T10:00:00Z",
                       "design": {"layout": "clock:bl", "launcher": {"orientation": "row", "buttons": [
                           {"kind": "link", "target": "https://example.com", "image": other}]}}}, f)
        self.write_state()
        r = self.propose({"launcher": {"buttons": [{"kind": "link", "target": "https://example.com", "image": other}]}})
        self.assertEqual(r["status"], "queued", r)

    def test_the_tool_text_no_longer_says_windows_only(self):
        tool = next(t for t in mcp.TOOLS if t["name"] == "propose_desk")
        text = json.dumps(tool)
        self.assertNotIn("Windows only: refused here", text)
        self.assertIn("runs_away", text)
        self.assertIn("sprite_packs", next(t for t in mcp.TOOLS if t["name"] == "get_desk")["description"])


if __name__ == "__main__":
    unittest.main()
