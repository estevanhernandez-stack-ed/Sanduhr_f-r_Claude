"""Tests for the statusline's streamer-mode label (streamer.json beside seats.json): the real label
when the file is missing or off, the account codename when on, none when the file is stale or broken
once streamer mode has been used. Temp folders and made-up labels only. Standard library only.
"""
import hashlib
import importlib.util
import json
import os
import shutil
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
STATUSLINE = os.path.join(os.path.dirname(HERE), "sanduhr_statusline.py")

spec = importlib.util.spec_from_file_location("sanduhr_statusline_streamer", STATUSLINE)
sl = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sl)


def account_ref(label):
    return hashlib.sha256(label.encode("utf-8")).hexdigest()[:8]


def streamer_ref(label):
    return hashlib.sha256(account_ref(label).encode("utf-8")).hexdigest()[:8]


class StreamerLabel(unittest.TestCase):
    def setUp(self):
        self.dir = os.path.realpath(tempfile.mkdtemp(prefix="sanduhr-streamer-test-"))
        self.support = os.path.join(self.dir, "Sanduhr")
        os.makedirs(self.support)
        self.work = os.path.join(self.dir, ".claude-work")
        os.makedirs(self.work)
        with open(os.path.join(self.support, "seats.json"), "w", encoding="utf-8") as f:
            json.dump({"schema_version": 1, "seats": [
                {"folder": self.work, "account_ref": account_ref("Workspace Zed"), "label": "Workspace Zed"}]}, f)
        self.env = {"HOME": self.dir, "PATH": os.environ.get("PATH", ""), "SANDUHR_SUPPORT_DIR": self.support,
                    "CLAUDE_CONFIG_DIR": self.work}

    def tearDown(self):
        shutil.rmtree(self.dir, ignore_errors=True)

    def streamer(self, doc):
        with open(os.path.join(self.support, "streamer.json"), "w", encoding="utf-8") as f:
            f.write(doc if isinstance(doc, str) else json.dumps(doc))

    def doc(self, **kw):
        d = {"schema_version": 1, "on": True, "accounts": {streamer_ref("Workspace Zed"): "Dune Fox"}, "shown": []}
        d.update(kw)
        return d

    def test_missing_file_shows_the_real_label(self):
        self.assertEqual(sl.seat_label(self.env), "Workspace Zed")

    def test_off_shows_the_real_label(self):
        self.streamer(self.doc(on=False, accounts={}))
        self.assertEqual(sl.seat_label(self.env), "Workspace Zed")

    def test_on_shows_the_codename(self):
        self.streamer(self.doc())
        self.assertEqual(sl.seat_label(self.env), "Dune Fox")

    def test_shown_ref_shows_the_real_label(self):
        self.streamer(self.doc(accounts={}, shown=[streamer_ref("Workspace Zed")]))
        self.assertEqual(sl.seat_label(self.env), "Workspace Zed")

    def test_malformed_json_shows_nothing(self):
        self.streamer("{not json")
        self.assertIsNone(sl.seat_label(self.env))

    def test_not_an_object_shows_nothing(self):
        self.streamer("[1, 2]")
        self.assertIsNone(sl.seat_label(self.env))

    def test_other_schema_shows_nothing(self):
        self.streamer(self.doc(schema_version=2))
        self.assertIsNone(sl.seat_label(self.env))

    def test_on_not_a_bool_shows_nothing(self):
        self.streamer(self.doc(on="true"))
        self.assertIsNone(sl.seat_label(self.env))

    def test_on_with_no_entry_shows_nothing(self):
        self.streamer(self.doc(accounts={"deadbeef": "Dune Fox"}))
        self.assertIsNone(sl.seat_label(self.env))

    def test_on_with_a_non_string_entry_shows_nothing(self):
        self.streamer(self.doc(accounts={streamer_ref("Workspace Zed"): 7}))
        self.assertIsNone(sl.seat_label(self.env))

    def test_an_oversized_file_shows_nothing(self):
        self.streamer(" " * (70 * 1024))
        self.assertIsNone(sl.seat_label(self.env))

    def test_codename_is_cleaned_like_a_label(self):
        self.streamer(self.doc(accounts={streamer_ref("Workspace Zed"): "Dune\x1b[31m Fox"}))
        self.assertNotIn("\x1b", sl.seat_label(self.env))


if __name__ == "__main__":
    unittest.main()
