"""Tests for questie.py. Run: python3 -m unittest discover -s tests"""
import base64, os, sys, tempfile, unittest, zlib

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import questie  # noqa: E402

b64 = lambda raw: base64.b64encode(raw).decode()


class CborTest(unittest.TestCase):
    def test_integers(self):
        self.assertEqual(questie.cbor_decode(bytes([0x05])), 5)
        self.assertEqual(questie.cbor_decode(bytes([0x18, 0x28])), 40)
        self.assertEqual(questie.cbor_decode(bytes([0x19, 0x12, 0xBA])), 4794)
        self.assertEqual(questie.cbor_decode(bytes([0x1B, 0, 0, 0, 1, 0, 0, 0, 0x4D])), (1 << 32) + 77)
        self.assertEqual(questie.cbor_decode(bytes([0x38, 0x8C])), -141)

    def test_strings_arrays_maps(self):
        # QuestieDB writes names as byte strings (major 2); both string kinds decode to str.
        self.assertEqual(questie.cbor_decode(b"\x43abc"), "abc")
        self.assertEqual(questie.cbor_decode(b"\x63abc"), "abc")
        self.assertEqual(questie.cbor_decode(bytes([0x81, 0x81, 0x19, 0x12, 0xBA])), [[4794]])
        self.assertEqual(questie.cbor_decode(bytes([0xA2, 0x04, 0x18, 0x21, 0x41, 0x70, 0x01])), {4: 33, "p": 1})

    def test_floats_and_simple(self):
        self.assertEqual(questie.cbor_decode(bytes([0xF9, 0x3C, 0x00])), 1.0)
        self.assertAlmostEqual(questie.cbor_decode(bytes([0xFA, 0x42, 0x84, 0xAE, 0x14])), 66.34, places=4)
        self.assertEqual(questie.cbor_decode(bytes([0xF6])), None)
        self.assertEqual(questie.cbor_decode(bytes([0xF5])), True)

    def test_rejects_trailing_and_indefinite(self):
        with self.assertRaises(questie.QuestieError):
            questie.cbor_decode(bytes([0x01, 0x02]))
        with self.assertRaises(questie.QuestieError):
            questie.cbor_decode(bytes([0x9F, 0xFF]))


class ZoneNamesTest(unittest.TestCase):
    def test_skips_continent_table(self):
        text = ('l10n.continentLookup = {\n    [10] = "Battlegrounds",\n}\n'
                'l10n.zoneLookup = {\n    [0] = {\n        [10]="Duskwood",\n        [15]="Dustwallow Marsh",\n'
                '    },\n}\nl10n.zoneCategoryLookup = {\n    [15] = "Scenarios",\n    [-141] = "Paladin",\n}\n')
        names = questie.parse_zone_names(text)
        self.assertEqual(names[10], "Duskwood")
        self.assertEqual(names[15], "Dustwallow Marsh")
        self.assertEqual(names[-141], "Paladin")


def cbor_map(pairs):
    """Tiny encoder for test rows: small int keys and int/str values."""
    def item(v):
        if isinstance(v, str):
            raw = v.encode()
            return bytes([0x40 | len(raw)]) + raw
        if v < 24:
            return bytes([v])
        if v < 256:
            return bytes([0x18, v])
        if v < 65536:
            return bytes([0x19]) + v.to_bytes(2, "big")
        return bytes([0x1B]) + v.to_bytes(8, "big")
    return bytes([0xA0 | len(pairs)]) + b"".join(item(k) + item(v) for k, v in pairs)


class QuestieDBTest(unittest.TestCase):
    def make_db(self, lines, zones='l10n.zoneLookup = {\n [0] = {\n  [15]="Dustwallow Marsh",\n },\n}\n',
                contract="5"):
        tmp = tempfile.mkdtemp()
        self.addCleanup(lambda: __import__("shutil").rmtree(tmp))
        os.makedirs(os.path.join(tmp, "QuestieDB"))
        os.makedirs(os.path.join(tmp, "Questie", "Localization", "lookups"))
        header = ["## Version: 1.1.11", "## X-Mode: baked", f"## X-Contract-Version: {contract}", "## X-BUILD-TIME: 2023-11-14"]
        with open(os.path.join(tmp, "QuestieDB", "QuestieDB_Forever.toc"), "w") as f:
            f.write("\n".join(header + lines) + "\n")
        with open(os.path.join(tmp, "Questie", "Localization", "lookups", "lookupZones.lua"), "w") as f:
            f.write(zones)
        return questie.QuestieDB(tmp)

    def test_quest_fields_and_chunks(self):
        row = b64(cbor_map([(1, "... and Bugs"), (4, 33), (5, 40), (6, (1 << 32) + 77), (17, 15), (23, 8)]))
        half = len(row) // 2
        npc = b64(cbor_map([(1, "Morgan Stern"), (9, 15)]))
        ids = b64(zlib.compress(bytes([0x81, 0x19, 0x04, 0xEA])))  # [1258]
        db = self.make_db([
            f"## X-Quest-IDS: {ids}",
            "## X-Quest-1258-S: ~2~", f"## X-Quest-1258-S-1: {row[:half]}", f"## X-Quest-1258-S-2: {row[half:]}",
            f"## X-Quest-1258-2: {b64(bytes([0x81, 0x81, 0x19, 0x12, 0xBA]))}",
            f"## X-Npc-4794-S: {npc}",
        ])
        q = db.quest(1258)
        self.assertEqual((q["name"], q["level"], q["min_level"]), ("... and Bugs", 40, 33))
        self.assertEqual((q["zone"], q["faction"], q["shareable"]), ("Dustwallow Marsh", "Alliance", True))
        self.assertEqual(q["starts"][0]["name"], "Morgan Stern")
        self.assertEqual(q["starts"][0]["zone"], "Dustwallow Marsh")
        self.assertEqual(db.find("BUGS"), [1258])
        self.assertIsNone(db.quest(1))
        self.assertIn("lvl 40 (min 33)", questie.quest_line(q))

    def test_lua_tables_and_classic_map_flag(self):
        # A dense Lua table arrives as a CBOR list: spawns {[1519] = {{48.5, 49.1}}} is a map,
        # but the inner point list and a dense scalar row are lists.
        self.assertEqual(questie.lua_table([10, None, 30]), {1: 10, 3: 30})
        self.assertEqual(questie.lua_table({3: [22727]}), {3: [22727]})
        npc = b64(bytes([0xA1, 0x01]) + b"\x49Katherine")
        spawns = b64(bytes([0xA1, 0x19, 0x05, 0xEF, 0x81, 0x82, 0x18, 0x30, 0x18, 0x31]))  # {1519: [[48, 49]]}
        starts = b64(bytes([0xA1, 0x01, 0x81, 0x19, 0x15, 0x74]))  # {1: [5492]}
        row = b64(cbor_map([(1, "A Brother In Need")]))
        db = self.make_db([f"## X-Quest-79946-S: {row}", f"## X-Quest-79946-2: {starts}",
                           f"## X-Npc-5492-S: {npc}", f"## X-Npc-5492-7: {spawns}"])
        giver = db.quest(79946)["starts"][0]
        self.assertEqual((giver["name"], giver["coords"], giver["classic_map"]), ("Katherine", [48, 49], True))
        self.assertIn("48,49 map changed in Forever", questie.giver_text(giver))

    def test_instance_sentinel_levels_and_prereqs(self):
        self.assertIn("(Scarlet Monastery inside)", questie.giver_text(
            {"type": "npc", "id": 1, "name": "Vorrel", "zone": "Scarlet Monastery", "coords": [-1, -1],
             "spawns": 1, "inside": True}))
        q = {"id": 1, "name": "X", "level": -1, "min_level": 1, "zone": None, "faction": "Both", "classes": [],
             "shareable": None, "starts": [], "ends": [], "requires_all": [1, 2], "requires_one": [3], "next": None}
        line = questie.quest_line(q)
        self.assertIn("lvl scales (min 1)", line)
        self.assertIn("after all of: 1, 2", line)
        self.assertIn("after one of: 3", line)

    def test_presence_mask(self):
        for contract in ("6", "7"):
            with self.subTest(contract=contract):
                self.check_presence_mask(contract)

    def check_presence_mask(self, contract):
        # Rows from contract 6 on carry "p": bit (fieldIndex - 1) set for each present table field.
        # startedBy (2) is present; finishedBy (3) has a stale key but its bit is clear.
        row = b64(cbor_map([(1, "Favor for Krazek"), (4, 32), (5, 37), ("p", 1 << 1)]))
        npc = b64(cbor_map([(1, "Krazek")]))
        givers = b64(bytes([0x81, 0x81, 0x19, 0x03, 0x05]))  # [[773]]
        db = self.make_db([f"## X-Quest-627-S: {row}", f"## X-Quest-627-2: {givers}",
                           f"## X-Quest-627-3: {givers}", f"## X-Npc-773-S: {npc}"], contract=contract)
        q = db.quest(627)
        self.assertEqual((q["name"], q["level"], q["min_level"]), ("Favor for Krazek", 37, 32))
        self.assertEqual([g["name"] for g in q["starts"]], ["Krazek"])
        self.assertEqual(q["ends"], [])

    def test_bad_data_raises_questie_error(self):
        db = self.make_db(["## X-Quest-9-S: oQ=="])  # map of 1 pair, truncated
        with self.assertRaises(questie.QuestieError):
            db.quest(9)
        with self.assertRaises(questie.QuestieError):
            db.quest_ids()

    def test_missing_flag_is_unknown_not_no(self):
        row = b64(cbor_map([(1, "A Brother In Need"), (4, 35), (5, 40), (7, 2)]))
        q = self.make_db([f"## X-Quest-79946-S: {row}"]).quest(79946)
        self.assertIsNone(q["shareable"])
        self.assertEqual((q["classes"], q["faction"]), (["Paladin"], "Both"))
        self.assertIn("shareable: not marked", questie.quest_line(q))

    def test_incomplete_chunk_and_format_check(self):
        db = self.make_db(["## X-Quest-7-S: ~2~", "## X-Quest-7-S-1: oA=="])
        with self.assertRaises(questie.QuestieError):
            db.quest(7)
        tmp = tempfile.mkdtemp()
        self.addCleanup(lambda: __import__("shutil").rmtree(tmp))
        os.makedirs(os.path.join(tmp, "QuestieDB"))
        for header in ("## X-Mode: source\n## X-Contract-Version: 7\n", "## X-Mode: baked\n## X-Contract-Version: 8\n"):
            with open(os.path.join(tmp, "QuestieDB", "QuestieDB_Forever.toc"), "w") as f:
                f.write(header)
            with self.assertRaises(questie.QuestieError):
                questie.QuestieDB(tmp)
        with self.assertRaises(questie.QuestieError):
            questie.QuestieDB(os.path.join(tmp, "nope"))


if __name__ == "__main__":
    unittest.main()
