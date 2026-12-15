"""get_desk and propose_desk (2.37.0): a port of Windows' ToolLogicDeskDesignTests.cs for the Mac subset, plus the
shared design fixtures (Tests/SanduhrTests/Fixtures/desk-designs/) that the Swift DeskDesign is held to as well.
Temp folders only; the app's answer is played by a fake sleep. Standard library only:

    python3 -m unittest discover -s mac/integrations/tests
"""
import importlib.util
import json
import os
import shutil
import tempfile
import unittest
from datetime import datetime, timezone

HERE = os.path.dirname(os.path.abspath(__file__))
SERVER = os.path.join(os.path.dirname(HERE), "sanduhr_mcp.py")
DESIGNS = os.path.join(os.path.dirname(os.path.dirname(HERE)), "Tests", "SanduhrTests", "Fixtures", "desk-designs")

spec = importlib.util.spec_from_file_location("sanduhr_mcp_desk", SERVER)
mcp = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mcp)

NOW = datetime(2026, 7, 26, 12, 0, 0, tzinfo=timezone.utc)


def state_doc(edit=None):
    doc = {
        "schema_version": 1,
        "writer_version": "2.37.0",
        "design": {"layout": {"clock": {"anchor": "bl", "size": 1, "hidden": False, "tilt": 0},
                              "claude": {"anchor": "bl", "size": 1, "hidden": False, "tilt": 0, "style": "bar"},
                              "meters": {"hidden": True}},
                   "font": "EsteFont Pro", "ink": "#ffffff", "plate": False, "shadow": True},
        "pieces": list(mcp.DESIGN_PIECES),
        "anchors": list(mcp.DESIGN_ANCHORS),
        "fonts": {"desk": "EsteFont Pro", "message": "", "installed": ["Helvetica Neue", "Caveat"],
                  "bundled": list(mcp.DESIGN_BUNDLED_FONTS)},
        "shown": ["clock", "claude"],
        "message_color": "9ad7ff",
        "notch_text_color": "ffffff",
        "limits": {"piece_tilt": {"min": -20, "max": 20},
                   "piece_style": {"pieces": ["claude", "meters", "telemetry"], "values": ["bar", "slim", "ring", "ticks"], "default": "bar"}},
        "secret": "not passed on",
    }
    if edit:
        edit(doc)
    return doc


class Base(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="sanduhr-desk-test-")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.support = os.path.join(self.tmp, "Sanduhr")
        self.paths = mcp.Paths(support_dir=self.support)

    def write_state(self, edit=None, text=None):
        os.makedirs(self.support, exist_ok=True)
        with open(self.paths.design_state, "w", encoding="utf-8") as f:
            f.write(text if text is not None else json.dumps(state_doc(edit)))

    def propose(self, design, answer=None, wait=1.0, extra=None):
        args = {"design": design}
        args.update(extra or {})
        return self.propose_args(args, answer, wait)

    def propose_args(self, args, answer=None, wait=1.0):
        ticks = [0.0]

        def clock():
            return ticks[0]

        def sleep(seconds):
            ticks[0] += seconds
            if answer is None or not os.path.exists(self.paths.design_request):
                return
            req = self.request()
            os.makedirs(self.support, exist_ok=True)
            with open(self.paths.design_result, "w", encoding="utf-8") as f:
                json.dump({"id": req["id"], "completed_at": "2026-07-26T12:00:00.100Z", "result": answer(req)}, f)

        return mcp.build_propose_desk(args, now=NOW, paths=self.paths, wait=wait, poll=0.25, sleep=sleep, clock=clock)

    def request(self):
        with open(self.paths.design_request, encoding="utf-8") as f:
            return json.load(f)

    def assert_no_request(self):
        self.assertFalse(os.path.exists(self.paths.design_request), "a refused design must leave no request file")


class SharedFixtures(unittest.TestCase):
    """The same files and expected.json the Swift DeskDesignFixtureTests runs."""

    def test_the_corpus_is_all_there(self):
        names = sorted(n for n in os.listdir(DESIGNS) if n != "expected.json")
        with open(os.path.join(DESIGNS, "expected.json"), encoding="utf-8") as f:
            expected = json.load(f)
        self.assertEqual(names, sorted(expected["cases"]))
        self.assertGreaterEqual(len(names), 12)

    def test_every_design_is_judged_as_expected(self):
        with open(os.path.join(DESIGNS, "expected.json"), encoding="utf-8") as f:
            expected = json.load(f)
        for name, want in sorted(expected["cases"].items()):
            with self.subTest(name=name):
                with open(os.path.join(DESIGNS, name), encoding="utf-8") as f:
                    design = json.load(f)
                v = mcp.design_validate(design, expected["installed_fonts"], expected["monitors"])
                self.assertEqual(v["status"], want["status"])
                self.assertEqual(v["reasons"], want["reasons"])
                self.assertEqual(v["fonts"], want["fonts"])
                if "design" in want:
                    self.assertEqual(mcp.design_to_json(v["design"]), want["design"])
                else:
                    self.assertIsNone(v["design"])


class GetDeskDesigns(Base):
    def put(self, name, doc):
        d = os.path.join(self.support, "designs")
        os.makedirs(d, exist_ok=True)
        with open(os.path.join(d, name), "w", encoding="utf-8") as f:
            f.write(doc if isinstance(doc, str) else json.dumps(doc))

    def design_doc(self, id, name="Look", pinned=False, applied="2026-12-01T10:00:00Z", **extra):
        doc = {"schema_version": 1, "id": id, "name": name, "pinned": pinned, "applied_at": applied,
               "design": {"font": "Secret Font"}}
        doc.update(extra)
        return doc

    def designs(self):
        self.write_state()
        return mcp.build_get_desk(now=NOW, paths=self.paths)["designs"]

    def test_absent_folder_is_an_empty_list(self):
        self.assertEqual(self.designs(), [])

    def test_lists_newest_first_with_four_fields_only(self):
        self.put("old.json", self.design_doc("old", "Old", False, "2026-12-01T10:00:00Z"))
        self.put("new.json", self.design_doc("new", "New", True, "2026-12-09T10:00:00Z"))
        self.put("mid.json", self.design_doc("mid", "Mid", False, "2026-12-05T10:00:00Z"))
        got = self.designs()
        self.assertEqual([d["id"] for d in got], ["new", "mid", "old"])
        self.assertEqual(got[0], {"id": "new", "name": "New", "pinned": True, "applied_at": "2026-12-09T10:00:00Z"})
        for d in got:
            self.assertEqual(sorted(d), ["applied_at", "id", "name", "pinned"])

    def test_skips_corrupt_wrong_schema_and_bad_ids(self):
        self.put("good.json", self.design_doc("good"))
        self.put("junk.json", "not json {")
        self.put("v2.json", self.design_doc("v2", schema_version=2))
        self.put("bad.json", self.design_doc("Bad_Id"))
        self.put("empty.json", self.design_doc(""))
        self.put("list.json", "[1, 2]")
        self.put("note.txt", json.dumps(self.design_doc("txt")))
        self.assertEqual([d["id"] for d in self.designs()], ["good"])
        self.assertNotIn("Secret", json.dumps(self.designs()))

    def test_the_description_names_designs_and_drops_the_old_no_saved_designs_claim(self):
        text = next(t for t in mcp.TOOLS if t["name"] == "get_desk")["description"]
        self.assertIn("designs", text)
        self.assertNotIn("no wallpaper summary, Launcher, saved designs", text)


class GetDesk(Base):
    def test_it_returns_the_weather_nickname_and_the_new_pieces(self):
        def edit(doc):
            doc["design"]["weather"] = {"nickname": "Funky Town"}
            doc["design"]["layout"]["telemetry"] = {"anchor": "tr", "size": 1, "hidden": False, "tilt": 0, "style": "ring"}
            doc["design"]["layout"]["weather"] = {"anchor": "mr", "size": 1, "hidden": False, "tilt": 0}
        self.write_state(edit)
        r = mcp.build_get_desk(now=NOW, paths=self.paths)
        self.assertEqual(r["design"]["weather"]["nickname"], "Funky Town")
        self.assertEqual(r["design"]["layout"]["telemetry"]["style"], "ring")
        self.assertIn("telemetry", r["pieces"])
        self.assertIn("weather", r["pieces"])

    def test_without_a_state_file_it_says_to_start_sanduhr(self):
        r = mcp.build_get_desk(now=NOW, paths=self.paths)
        self.assertEqual((r["status"], r["reason"]), ("no_data", "missing"))
        self.assertIn("Start Sanduhr", r["remedy"])
        self.assertNotIn("design", r)

    def test_it_returns_the_apps_state_and_nothing_it_did_not_promise(self):
        self.write_state()
        t = NOW.timestamp() - 42
        os.utime(self.paths.design_state, (t, t))
        r = mcp.build_get_desk(now=NOW, paths=self.paths)
        self.assertEqual(r["status"], "ok")
        self.assertEqual(r["state_age_seconds"], 42)
        self.assertEqual(r["writer_version"], "2.37.0")
        self.assertEqual(r["design"]["font"], "EsteFont Pro")
        self.assertEqual(r["design"]["layout"]["clock"]["anchor"], "bl")
        self.assertEqual(len(r["pieces"]), 10)
        self.assertEqual(len(r["anchors"]), 8)
        self.assertEqual(r["fonts"]["installed"][1], "Caveat")
        self.assertEqual(r["shown"], ["clock", "claude"])
        self.assertEqual(r["message_color"], "9ad7ff")
        self.assertNotIn("secret", r)
        for windows_only in ("wallpaper", "direct", "start_menu_apps"):
            self.assertNotIn(windows_only, r)

    def test_it_passes_the_tilts_and_the_styles_and_their_limits_through(self):
        def edit(doc):
            doc["design"]["layout"]["clock"]["tilt"] = 12
            doc["design"]["layout"]["claude"]["style"] = "ring"
        self.write_state(edit)
        r = mcp.build_get_desk(now=NOW, paths=self.paths)
        self.assertEqual(r["design"]["layout"]["clock"]["tilt"], 12)
        self.assertEqual(r["design"]["layout"]["claude"]["style"], "ring")
        self.assertEqual(len(r["limits"]["piece_style"]["values"]), 4)
        self.assertEqual(r["limits"]["piece_tilt"], {"min": -20, "max": 20})

    def test_it_reports_each_usage_pieces_source_and_the_pieces_that_take_one(self):
        def edit(doc):
            doc["design"]["layout"]["claude"]["source"] = "combined"
            doc["design"]["layout"]["meters"] = {"anchor": "tr", "size": 1, "hidden": False, "tilt": 0, "style": "ring", "source": "codex"}
            doc["limits"]["piece_source"] = {"pieces": ["claude", "meters"], "values": ["combined", "claude", "codex"], "default": "combined"}
        self.write_state(edit)
        r = mcp.build_get_desk(now=NOW, paths=self.paths)
        self.assertEqual(r["design"]["layout"]["claude"]["source"], "combined")
        self.assertEqual(r["design"]["layout"]["meters"]["source"], "codex")
        self.assertNotIn("source", r["design"]["layout"]["clock"])
        self.assertEqual(r["limits"]["piece_source"]["pieces"], ["claude", "meters"])
        self.assertEqual(r["limits"]["piece_source"]["values"], ["combined", "claude", "codex"])
        self.assertEqual(r["limits"]["piece_source"]["default"], "combined")

    def test_it_names_what_is_wrong_with_a_state_it_cannot_use(self):
        for text, reason in (("not json", "malformed"), ("[]", "malformed"),
                             (json.dumps({"schema_version": 2}), "schema_unsupported"),
                             (json.dumps({"schema_version": True}), "schema_unsupported"),
                             (json.dumps({"design": {}}), "schema_unsupported")):
            with self.subTest(reason=reason, text=text):
                self.write_state(text=text)
                r = mcp.build_get_desk(now=NOW, paths=self.paths)
                self.assertEqual((r["status"], r["reason"]), ("no_data", reason))

    def test_it_will_not_read_a_state_over_a_megabyte(self):
        self.write_state(text=json.dumps({"schema_version": 1, "pad": "x" * (mcp.DESIGN_MAX_STATE_BYTES + 10)}))
        self.assertEqual(mcp.build_get_desk(now=NOW, paths=self.paths)["reason"], "too_large")

    def test_it_writes_nothing(self):
        self.write_state()
        before = sorted(os.listdir(self.support))
        mcp.build_get_desk(now=NOW, paths=self.paths)
        self.assertEqual(sorted(os.listdir(self.support)), before)


class ProposeRefusals(Base):
    def test_the_handoff_names_and_limits_match_the_app(self):
        self.assertEqual((mcp.DESIGN_REQUEST_FILE, mcp.DESIGN_RESULT_FILE, mcp.DESIGN_STATE_FILE),
                         ("desk-request.json", "desk-result.json", "desk-state.json"))
        self.assertEqual(mcp.DESIGN_MAX_JSON_BYTES, 128 * 1024)
        self.assertEqual(mcp.DESIGN_ANSWER_STATUSES, ("previewing", "applied", "rejected", "needs_font"))
        self.assertEqual(self.paths.design_request, os.path.join(self.support, "desk-request.json"))
        self.assertEqual(self.paths.design_result, os.path.join(self.support, "desk-result.json"))
        self.assertEqual(self.paths.design_state, os.path.join(self.support, "desk-state.json"))

    def test_an_unknown_argument_is_refused_without_a_request_file(self):
        r = self.propose_args({"design": {}, "apply": True})
        self.assertEqual(r["status"], "rejected")
        self.assertEqual(r["reasons"][0]["field"], "arguments")
        self.assert_no_request()

    def test_a_missing_or_misshapen_design_is_refused(self):
        for args in ({}, {"design": "dusk"}, {"design": []}, {"design": None}):
            with self.subTest(args=args):
                r = self.propose_args(args)
                self.assertEqual(r["status"], "rejected")
                self.assertEqual(r["reasons"][0]["field"], "design")
                self.assert_no_request()

    def test_a_null_argument_set_is_refused_not_crashed(self):
        r = mcp.build_propose_desk(None, now=NOW, paths=self.paths)
        self.assertEqual(r["status"], "rejected")

    def test_a_bad_design_is_refused_with_its_field_and_leaves_no_request_file(self):
        cases = (
            ({"plate": "yes"}, "plate"),
            ({"ink": "red"}, "ink"),
            ({"layout": {"toaster": {"anchor": "bl"}}}, "layout.toaster"),
            ({"layout": {"clock": {"anchor": "middle"}}}, "layout.clock.anchor"),
            ({"layout": {"clock": {"size": 9}}}, "layout.clock.size"),
            ({"font": "/Library/Fonts/evil.ttf"}, "font"),
            ({"name": "line one\nline two"}, "name"),
            ({"command": "open -a Calculator"}, "design"),
            ({"layout": {"clock": {"tilt": 40}}}, "layout.clock.tilt"),
            ({"layout": {"clock": {"anchor": "bl", "style": "ring"}}}, "layout.clock.style"),
            ({"layout": {"meters": {"style": "gauge"}}}, "layout.meters.style"),
            ({"layout": {"claude": {"style": True}}}, "layout.claude.style"),
            ({"layout": {"clock": {"anchor": "bl", "source": "codex"}}}, "layout.clock.source"),
            ({"layout": {"telemetry": {"source": "claude"}}}, "layout.telemetry.source"),
            ({"layout": {"meters": {"source": "gpt"}}}, "layout.meters.source"),
            ({"layout": {"claude": {"source": True}}}, "layout.claude.source"),
            ({"layout": {"claude": {"source": 2}}}, "layout.claude.source"),
        )
        for design, field in cases:
            with self.subTest(design=design):
                r = self.propose(design)
                self.assertEqual(r["status"], "rejected")
                self.assertIn(field, [x["field"] for x in r["reasons"]])
                self.assertTrue(all(x["message"] for x in r["reasons"]))
                self.assertNotIn("request_id", r)
                self.assert_no_request()

    def test_what_only_windows_has_is_refused_with_a_reason_never_dropped(self):
        cases = (
            ({"launcher": {"buttons": []}}, "launcher", "Windows only"),
            ({"messages": {"lines": ["Hello."]}}, "messages", "propose_desk_messages"),
            ({"looks": []}, "looks", "propose_now_playing_looks"),
            ({"theme": {"name": "x"}}, "theme", "propose_theme"),
            ({"layout": {"system": {"anchor": "tr"}}}, "layout.system", "not a Desk piece"),
            ({"layout": {"launcher": {"anchor": "tr"}}}, "layout.launcher", "no Launcher"),
            ({"layout": {"glow": {}}}, "layout.glow", "no glow piece"),
        )
        for design, field, needle in cases:
            with self.subTest(design=design):
                r = self.propose(design)
                self.assertEqual(r["status"], "rejected")
                hit = [x for x in r["reasons"] if x["field"] == field]
                self.assertTrue(hit, r)
                self.assertIn(needle, hit[0]["message"])
                self.assert_no_request()

    def test_the_ink_words_are_accepted_trimmed_and_case_insensitive_and_sent_lowercase(self):
        for given, sent in (("auto", "auto"), ("Light", "light"), (" dark ", "dark"), ("THEME", "theme")):
            with self.subTest(ink=given):
                v = mcp.design_validate({"ink": given}, [], [])
                self.assertEqual(v["status"], "ok", v)
                self.assertEqual(mcp.design_to_json(v["design"]), {"ink": sent})

    def test_a_bad_ink_word_is_refused_with_the_new_help_text(self):
        v = mcp.design_validate({"ink": "blue"}, [], [])
        self.assertEqual(v["status"], "rejected")
        self.assertEqual(v["reasons"], [{"field": "ink", "message": "must be auto, light, dark, theme, one #rrggbb color, or two to four colors for a gradient"}])
        v = mcp.design_validate({"ink": 5}, [], [])
        self.assertEqual(v["reasons"][0]["message"], "must be auto, light, dark, theme, one #rrggbb color, or two to four colors for a gradient")

    def test_two_pieces_of_one_stack_with_different_tilts_are_refused(self):
        r = self.propose({"layout": {"clock": {"anchor": "ml", "tilt": -10}, "claude": {"anchor": "ml", "tilt": 12}}})
        self.assertEqual(r["status"], "rejected")
        self.assertEqual(r["reasons"][0]["field"], "layout.clock.tilt")
        self.assertEqual(r["reasons"][0]["message"], "the pieces at ml share one slant; give clock and claude the same tilt")
        self.assert_no_request()

    def test_a_runaway_design_is_refused_without_a_request_file(self):
        r = mcp.build_propose_desk({"design": {"note": "x" * 500000}}, now=NOW, paths=self.paths)
        self.assertEqual(r["status"], "rejected")
        self.assertIn("128 KB", r["reasons"][0]["message"])
        self.assert_no_request()

    def test_the_calls_name_and_note_win_over_the_designs(self):
        r = self.propose({"name": "Inner", "note": "Inner note.", "plate": True}, extra={"name": "Outer", "note": "Outer note."})
        self.assertEqual(r["status"], "queued")
        design = self.request()["design"]
        self.assertEqual((design["name"], design["note"]), ("Outer", "Outer note."))


class ProposeSource(Base):
    """Which source a usage piece draws (2.46): Windows' field names and words, on the pieces that take one."""

    def test_a_source_is_accepted_on_the_pieces_that_take_one_and_queued(self):
        r = self.propose({"layout": {"meters": {"anchor": "tr", "source": "codex"}, "claude": {"source": " Claude "}}})
        self.assertEqual(r["status"], "queued")
        layout = self.request()["design"]["layout"]
        self.assertEqual(layout["meters"], {"anchor": "tr", "source": "codex"})
        self.assertEqual(layout["claude"], {"source": "claude"})

    def test_every_word_is_accepted(self):
        for word in mcp.DESIGN_SOURCES:
            with self.subTest(word=word):
                self.assertEqual(self.propose({"layout": {"meters": {"source": word}}})["status"], "queued")
                self.assertEqual(self.request()["design"]["layout"]["meters"]["source"], word)

    def test_the_pieces_and_words_are_the_apps(self):
        self.assertEqual(mcp.DESIGN_SOURCE_PIECES, ("claude", "meters"))
        self.assertEqual(mcp.DESIGN_SOURCES, ("combined", "claude", "codex"))

    def test_a_design_that_names_no_source_sends_none(self):
        self.propose({"layout": {"meters": {"anchor": "tr", "style": "ring"}}})
        self.assertNotIn("source", self.request()["design"]["layout"]["meters"])

    def test_a_hidden_piece_has_no_source(self):
        self.propose({"layout": {"meters": {"hidden": True, "source": "codex"}}})
        self.assertEqual(self.request()["design"]["layout"]["meters"], {"hidden": True})

    def test_the_refusals_name_the_pieces_and_the_words(self):
        r = self.propose({"layout": {"clock": {"source": "codex"}, "meters": {"source": "gpt"}}})
        self.assertEqual(r["status"], "rejected")
        by_field = {x["field"]: x["message"] for x in r["reasons"]}
        self.assertEqual(by_field["layout.clock.source"], "only claude, meters take a source")
        self.assertEqual(by_field["layout.meters.source"], "must be one of combined, claude, codex")
        self.assert_no_request()

    def test_the_unknown_member_message_lists_source(self):
        r = self.propose({"layout": {"clock": {"color": "red"}}})
        self.assertIn("use anchor, size, hidden, monitor, tilt, style and source", r["reasons"][0]["message"])

    def test_the_tool_descriptions_and_schema_say_so(self):
        tool = next(t for t in mcp.TOOLS if t["name"] == "propose_desk")
        self.assertIn("source", tool["description"])
        self.assertIn("combined|claude|codex", tool["inputSchema"]["properties"]["design"]["properties"]["layout"]["description"])
        self.assertIn("source", next(t for t in mcp.TOOLS if t["name"] == "get_desk")["description"])


class ProposeGlow(Base):
    """The neon glow (2.49): a top-level design field, false, true or 0.2 to 1.0, never with shadow: true."""

    def test_each_form_is_accepted_and_queued_as_sent(self):
        for glow in (False, True, 0.2, 0.8, 1.0):
            with self.subTest(glow=glow):
                self.assertEqual(self.propose({"glow": glow})["status"], "queued")
                self.assertEqual(self.request()["design"], {"glow": mcp.design_out(glow)})

    def test_out_of_range_and_wrong_types_are_refused_on_the_glow_field(self):
        for glow in (0.1, 1.2, 0, -1, "on", [], {"a": 1}):
            with self.subTest(glow=glow):
                r = self.propose({"glow": glow})
                self.assertEqual(r["status"], "rejected")
                self.assertEqual([x["field"] for x in r["reasons"]], ["glow"])
                self.assertEqual(r["reasons"][0]["message"], "must be true, false, or a number from 0.2 to 1.0")
                self.assert_no_request()

    def test_glow_with_a_shadow_is_refused_naming_both_fields(self):
        for glow in (True, 0.5):
            with self.subTest(glow=glow):
                r = self.propose({"glow": glow, "shadow": True})
                self.assertEqual(r["status"], "rejected")
                self.assertEqual(len(r["reasons"]), 1)
                self.assertEqual(r["reasons"][0]["field"], "glow")
                self.assertIn("shadow", r["reasons"][0]["message"])
                self.assert_no_request()
        self.assertEqual(self.propose({"glow": False, "shadow": True})["status"], "queued")
        self.assertEqual(self.propose({"glow": True, "shadow": False})["status"], "queued")

    def test_the_fields_the_schema_and_the_windows_piece_refusal(self):
        self.assertEqual(mcp.DESIGN_FIELDS[-1], "glow")
        tool = next(t for t in mcp.TOOLS if t["name"] == "propose_desk")
        glow = tool["inputSchema"]["properties"]["design"]["properties"]["glow"]
        self.assertEqual(glow["type"], ["boolean", "number"])
        self.assertEqual((glow["minimum"], glow["maximum"]), (0.2, 1.0))
        r = self.propose({"layout": {"glow": {}}})
        self.assertIn("no glow piece", [x for x in r["reasons"] if x["field"] == "layout.glow"][0]["message"])

    def test_get_desk_passes_the_glow_through(self):
        def edit(doc):
            doc["design"]["glow"] = True
            doc["design"]["glow_strength"] = 0.8
        self.write_state(edit)
        r = mcp.build_get_desk(now=NOW, paths=self.paths)
        self.assertEqual(r["design"]["glow"], True)
        self.assertEqual(r["design"]["glow_strength"], 0.8)
        self.assertIn("glow", next(t for t in mcp.TOOLS if t["name"] == "get_desk")["description"])


class ProposeWeather(Base):
    def test_telemetry_and_weather_pieces_are_accepted(self):
        r = self.propose({"layout": {"telemetry": {"anchor": "tr", "style": "ring"}, "weather": {"anchor": "mr"}}})
        self.assertEqual(r["status"], "queued")
        layout = self.request()["design"]["layout"]
        self.assertEqual(layout["telemetry"]["style"], "ring")
        self.assertEqual(layout["weather"]["anchor"], "mr")

    def test_a_nickname_is_trimmed_and_queued_and_empty_goes_back_to_the_place(self):
        self.propose({"weather": {"nickname": "  Funky Town "}})
        self.assertEqual(self.request()["design"]["weather"]["nickname"], "Funky Town")
        self.propose({"weather": {"nickname": ""}})
        self.assertEqual(self.request()["design"]["weather"]["nickname"], "")

    def test_a_bad_nickname_is_refused_without_a_request(self):
        cases = (
            ({"weather": {"nickname": "Dallas Fort Worth Metroplex Area"}}, "weather.nickname"),
            ({"weather": {"nickname": "abcdefghijklmnopqrstuvwxy"}}, "weather.nickname"),
            ({"weather": {"nickname": "two\nlines"}}, "weather.nickname"),
            ({"weather": {"city": "Paris"}}, "weather"),
            ({"weather": "Funky Town"}, "weather"),
            ({"weather": {}}, "weather.nickname"),
            ({"layout": {"weather": {"style": "slim"}}}, "layout.weather.style"),
        )
        for design, field in cases:
            with self.subTest(design=design):
                r = self.propose(design)
                self.assertEqual(r["status"], "rejected")
                self.assertIn(field, [x["field"] for x in r["reasons"]])
                self.assert_no_request()

    def test_the_guide_names_the_nickname(self):
        propose = [t for t in mcp.TOOLS if t["name"] == "propose_desk"][0]
        self.assertIn("weather {nickname}", propose["description"])
        self.assertIn("nickname", propose["inputSchema"]["properties"]["design"]["properties"]["weather"]["properties"])


MAIN_ID = "3C1A9E52-7B44-4F0D-A6E2-11D8B0C4F9A7"   # made-up display ids
SIDE_ID = "9B2E6D10-55AF-4C3B-8E71-D04A2F6C8B35"
TWO_MONITORS = [
    {"id": MAIN_ID, "name": "1512\u00d7982, main", "width": 1512, "height": 982, "primary": True, "left": 0, "top": 0},
    {"id": SIDE_ID, "name": "1024\u00d7768, left of main", "width": 1024, "height": 768, "primary": False,
     "left": -1024, "top": 0},
]


class Displays(Base):
    """The Desk per display (2.44.0): get_desk's monitors and every piece's monitor, propose_desk's monitor."""

    def two_monitors(self, doc):
        doc["monitors"] = TWO_MONITORS
        doc["design"]["layout"]["clock"]["monitor"] = SIDE_ID
        doc["design"]["layout"]["claude"]["monitor"] = "main"

    def test_get_desk_passes_two_monitors_and_each_pieces_monitor_through(self):
        self.write_state(self.two_monitors)
        r = mcp.build_get_desk(now=NOW, paths=self.paths)
        self.assertEqual(r["monitors"], TWO_MONITORS)
        self.assertEqual(r["design"]["layout"]["clock"]["monitor"], SIDE_ID)
        self.assertEqual(r["design"]["layout"]["claude"]["monitor"], "main")

    def test_an_unknown_id_is_rejected_naming_the_field_and_nothing_is_written(self):
        self.write_state(self.two_monitors)
        r = self.propose({"layout": {"clock": {"anchor": "tl", "monitor": "00000000-1111-2222-3333-444444444444"}}})
        self.assertEqual(r["status"], "rejected")
        self.assertEqual(r["reasons"], [{"field": "layout.clock.monitor", "message":
                         'is not a display connected to this Mac; use "all", "main" or an id from monitors in get_desk.'}])
        self.assert_no_request()

    def test_a_known_id_passes_the_servers_check_in_any_case(self):
        self.write_state(self.two_monitors)
        r = self.propose({"layout": {"weather": {"anchor": "br", "monitor": SIDE_ID.lower()}}})
        self.assertEqual(r["status"], "queued")
        self.assertEqual(self.request()["design"]["layout"]["weather"], {"anchor": "br", "monitor": SIDE_ID.lower()})

    def test_a_word_that_is_not_a_string_is_refused(self):
        self.write_state(self.two_monitors)
        r = self.propose({"layout": {"clock": {"monitor": 2}}})
        self.assertEqual([x["field"] for x in r["reasons"]], ["layout.clock.monitor"])

    def test_slants_are_per_display_and_a_piece_with_no_monitor_keeps_its_display(self):
        # clock is on the side display now (two_monitors), claude on main: one anchor, two stacks.
        self.write_state(self.two_monitors)
        r = self.propose({"layout": {"clock": {"anchor": "tl", "tilt": 8}, "claude": {"anchor": "tl", "tilt": -8}}})
        self.assertEqual(r["status"], "queued")
        # The main display's own id is the main display's stack.
        r = self.propose({"layout": {"clock": {"anchor": "tl", "tilt": 8, "monitor": MAIN_ID},
                                     "claude": {"anchor": "tl", "tilt": -8}}})
        self.assertEqual([x["field"] for x in r["reasons"]], ["layout.clock.tilt"])

    def test_without_monitors_in_the_state_an_id_is_left_to_the_app(self):
        self.write_state()
        r = self.propose({"layout": {"clock": {"monitor": SIDE_ID}}})
        self.assertEqual(r["status"], "queued")

    def test_the_companion_takes_a_monitor_like_any_piece(self):
        # 2.45: the companion roams the display it is placed on; All draws it on the main one.
        self.write_state(self.two_monitors)
        r = self.propose({"layout": {"companion": {"anchor": "br", "monitor": SIDE_ID}}})
        self.assertEqual(r["status"], "queued")
        self.assertEqual(self.request()["design"]["layout"]["companion"], {"anchor": "br", "monitor": SIDE_ID})
        r = self.propose({"layout": {"companion": {"monitor": "00000000-1111-2222-3333-444444444444"}}})
        self.assertEqual([x["field"] for x in r["reasons"]], ["layout.companion.monitor"])
        propose = [t for t in mcp.TOOLS if t["name"] == "propose_desk"][0]
        self.assertIn('so "all" draws it on the main display only', propose["description"])

    def test_the_tool_text_says_the_mac_desk_places_pieces_per_display(self):
        read = [t for t in mcp.TOOLS if t["name"] == "get_desk"][0]["description"]
        propose = [t for t in mcp.TOOLS if t["name"] == "propose_desk"][0]
        self.assertIn("monitors", read)
        self.assertNotIn("no monitors", read)
        self.assertIn("no wallpaper summary, Launcher or direct-change switch", read)
        self.assertIn("from get_desk monitors", propose["description"])
        self.assertIn("monitor: main|all", propose["inputSchema"]["properties"]["design"]["properties"]["layout"]["description"])


class ProposeHandoff(Base):
    def test_a_good_design_is_queued_normalized_and_the_apps_answer_comes_back(self):
        seen = {}

        def answer(req):
            seen.update(req)
            return {"status": "previewing", "changes": ["Ink: white to #ffaa00", "Clock: size 100% to 120%"]}

        r = self.propose({"name": "  Dusk ", "ink": "FA0", "layout": {"clock": {"anchor": "bl", "size": 1.23}}},
                         answer=answer, extra={"note": "Warm and low."})
        self.assertEqual(r["status"], "previewing")
        self.assertRegex(r["request_id"], r"^[0-9a-f]{32}$")
        self.assertEqual(r["changes"][0], "Ink: white to #ffaa00")
        self.assertEqual(seen["schema_version"], 1)
        self.assertEqual(seen["id"], r["request_id"])
        self.assertEqual(seen["requested_at"], "2026-07-26T12:00:00.000Z")
        design = seen["design"]
        self.assertEqual(design["name"], "Dusk")
        self.assertEqual(design["note"], "Warm and low.")
        self.assertEqual(design["ink"], "#ffaa00")
        self.assertEqual(design["layout"]["clock"]["size"], 1.2)
        self.assertNotIn("plate", design)   # the server marks nothing the user did not ask for

    def test_the_request_file_is_owner_only_and_leaves_no_temp_file(self):
        self.propose({"plate": True})
        self.assertEqual(os.stat(self.paths.design_request).st_mode & 0o777, 0o600)
        self.assertEqual(os.listdir(self.support), ["desk-request.json"])

    def test_each_status_the_app_may_give_is_passed_on_with_its_details(self):
        for status in ("applied", "rejected", "needs_font"):
            with self.subTest(status=status):
                r = self.propose({"plate": True}, answer=lambda req, s=status: {
                    "status": s, "reasons": [{"field": "ink", "message": "no"}],
                    "fonts": [{"family": "Caveat", "link": "https://example.com/c"}], "private": "dropped"})
                self.assertEqual(r["status"], status)
                self.assertEqual(r["reasons"][0]["field"], "ink")
                self.assertEqual(r["fonts"][0]["family"], "Caveat")
                self.assertNotIn("private", r)

    def test_a_status_the_server_does_not_know_is_not_passed_on_as_success(self):
        r = self.propose({"plate": True}, answer=lambda req: {"status": "applied-ish"})
        self.assertEqual(r["status"], "rejected")
        self.assertEqual(r["reason"], "unexpected_answer")

    def test_the_not_ready_app_answers_and_the_reason_arrives(self):
        r = self.propose({"plate": True}, answer=lambda req: {
            "status": "rejected", "reason": "not_ready",
            "reasons": [{"field": "design", "message": "not_ready: this version of Sanduhr checks designs but cannot preview them yet"}]})
        self.assertEqual(r["status"], "rejected")
        self.assertEqual(r["reason"], "not_ready")
        self.assertEqual(r["reasons"][0]["field"], "design")

    def test_a_silent_app_leaves_the_request_queued_and_says_so(self):
        r = self.propose({"plate": True})
        self.assertEqual(r["status"], "queued")
        self.assertEqual(r["reason"], "widget_not_responding")
        self.assertRegex(r["request_id"], r"^[0-9a-f]{32}$")
        self.assertIn("ten minutes", r["remedy"])
        self.assertTrue(os.path.exists(self.paths.design_request))

    def test_a_queued_design_that_needs_a_font_still_lists_it(self):
        self.write_state()
        r = self.propose({"font": {"family": "Pacifico", "link": "https://fonts.google.com/specimen/Pacifico"}})
        self.assertEqual(r["status"], "queued")
        self.assertEqual(r["fonts"][0], {"family": "Pacifico", "link": "https://fonts.google.com/specimen/Pacifico"})
        self.assertTrue(os.path.exists(self.paths.design_request))   # valid: the review shows the link and waits

    def test_an_installed_or_bundled_font_is_not_a_need(self):
        self.write_state()
        self.assertNotIn("fonts", self.propose({"font": "caveat"}))
        os.remove(self.paths.design_request)
        self.assertNotIn("fonts", self.propose({"font": "EsteFont 26"}))

    def test_the_apps_own_font_list_fills_in_when_the_app_gave_none(self):
        self.write_state()
        r = self.propose({"font": "Pacifico"}, answer=lambda req: {"status": "needs_font"})
        self.assertEqual(r["status"], "needs_font")
        self.assertEqual(r["fonts"], [{"family": "Pacifico", "link": None}])

    def test_another_requests_answer_is_not_taken(self):
        os.makedirs(self.support, exist_ok=True)
        with open(self.paths.design_result, "w", encoding="utf-8") as f:
            json.dump({"id": "someone-elses-id", "result": {"status": "applied"}}, f)
        self.assertEqual(self.propose({"plate": True})["status"], "queued")

    def test_without_a_state_file_the_font_rule_is_left_to_the_app_but_the_shape_rules_still_hold(self):
        self.assertEqual(self.propose({"font": "Anything", "ink": "#fff"})["status"], "queued")
        os.remove(self.paths.design_request)
        self.assertEqual(self.propose({"ink": "nope"})["status"], "rejected")
        self.assert_no_request()

    def test_two_requests_in_a_row_leave_one_request_file(self):
        self.propose({"plate": True})
        self.propose({"plate": False})
        self.assertEqual(os.listdir(self.support), ["desk-request.json"])
        self.assertIs(self.request()["design"]["plate"], False)

    def test_an_unwritable_folder_is_a_typed_error(self):
        blocked = os.path.join(self.tmp, "file")
        open(blocked, "w").close()
        paths = mcp.Paths(support_dir=os.path.join(blocked, "inside"))
        r = mcp.build_propose_desk({"design": {"plate": True}}, now=NOW, paths=paths, wait=0.0)
        self.assertEqual((r["status"], r["reason"]), ("error", "request_write_failed"))


class Catalog(unittest.TestCase):
    def test_the_two_tools_are_listed_with_closed_shapes(self):
        self.assertIn("get_desk", mcp.TOOL_NAMES)
        self.assertIn("propose_desk", mcp.TOOL_NAMES)
        get = [t for t in mcp.TOOLS if t["name"] == "get_desk"][0]
        self.assertTrue(get["annotations"]["readOnlyHint"])
        self.assertEqual(get["inputSchema"]["properties"], {})
        propose = [t for t in mcp.TOOLS if t["name"] == "propose_desk"][0]
        self.assertFalse(propose["annotations"]["readOnlyHint"])
        self.assertFalse(propose["annotations"]["destructiveHint"])
        self.assertEqual(sorted(propose["inputSchema"]["properties"]), ["design", "name", "note"])
        self.assertEqual(propose["inputSchema"]["required"], ["design"])
        self.assertFalse(propose["inputSchema"]["additionalProperties"])
        self.assertFalse(propose["inputSchema"]["properties"]["design"]["additionalProperties"])
        self.assertIn("tilt: -20 to 20 degrees", json.dumps(propose["inputSchema"]))
        self.assertIn("style: bar|slim|ring|ticks, only on claude, meters and telemetry", json.dumps(propose["inputSchema"]))
        self.assertIn("ticks (ten segmented cells, the OLED-friendly one)", propose["description"])

    def test_call_tool_routes_both(self):
        self.assertEqual(mcp.call_tool("propose_desk", {})["status"], "rejected")


if __name__ == "__main__":
    unittest.main()
