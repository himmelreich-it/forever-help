"""Offline reader for Questie's WoW Forever quest database. Standard library only.

QuestieDB ("baked" mode, contracts 5 to 7) stores every quest, NPC, object and item as
TOC metadata lines in QuestieDB_Forever.toc:

  ## X-Quest-<id>-S: <base64 CBOR map>    scalar fields, keyed by field index
  ## X-Quest-<id>-<field>: <base64 CBOR>   one table field
  ## X-Quest-IDS: <base64 zlib CBOR list>  all quest IDs

A value of the form "~N~" is a chunk header: the real value is the parts
<key>-1 .. <key>-N joined. From contract 6 the scalar row also carries "p", a bitmask of
the table fields that are present (bit fieldIndex-1); a table field whose bit is clear is
absent even if a stale key exists. Contract 7 stores rows the same way, but leaves out NPC
fields whose value is the same for all (npcMeta.lua, constantValues); none is read here.
Field indices come from QuestieDB/src/meta/*Meta.lua.
Static corrections are already folded into these rows. The dynamic ones (by faction or
class, applied in game) never change level, minimum level or flags, but they do pick
givers, prerequisites, next quest and races per faction. This reader does not apply them,
so those fields are the base data with both factions merged.

Used by `./bnet questie`. Reads the game folder only; never writes to it.
"""
import base64, os, re, struct, zlib

CONTRACTS = ("5", "6", "7")

# Field indices (QuestieDB/src/meta/questMeta.lua, npcMeta.lua, objectMeta.lua, itemMeta.lua).
Q_NAME, Q_STARTS, Q_ENDS, Q_MIN_LEVEL, Q_LEVEL, Q_RACES, Q_CLASSES = 1, 2, 3, 4, 5, 6, 7
Q_PRE_GROUP, Q_PRE_SINGLE, Q_ZONE, Q_NEXT, Q_FLAGS, Q_MAX_LEVEL = 12, 13, 17, 22, 23, 32
NPC_NAME, NPC_SPAWNS, NPC_ZONE = 1, 7, 9
OBJ_NAME, OBJ_SPAWNS, OBJ_ZONE = 1, 4, 5
ITEM_NAME = 1

# QuestieDB/src/corrections/enum/quests.lua: questFlags SHARABLE = 8.
FLAG_SHARABLE = 8
# Forever race bits (QuestieDB/src/corrections/enum/expansions.lua): classic races plus
# Skyborne Alliance (2^32) and Skyborne Horde (2^33).
ALLIANCE = 1 | 4 | 8 | 64 | (1 << 32)
HORDE = 2 | 16 | 32 | 128 | (1 << 33)
# Classic class bits (Forever uses the Classic class keys).
# Zones whose map Forever redrew (QuestieDB/src/support/eraToForever.lua: Mulgore, Eastern
# Plaguelands, Redridge Mountains, Stormwind City). Most spawn coordinates there are on the
# Classic map and QuestieDB never converts them on read; which ones (if any) are already
# Forever coordinates can't be told from the data, so all are shown but flagged.
CLASSIC_MAP_ZONES = {215, 139, 44, 1519}
CLASSES = {1: "Warrior", 2: "Paladin", 4: "Hunter", 8: "Rogue", 16: "Priest", 64: "Shaman",
           128: "Mage", 256: "Warlock", 1024: "Druid"}


class QuestieError(Exception):
    pass


def cbor_decode(data):
    """Decode one CBOR item (the subset QuestieDB writes). Byte strings become str."""
    value, end = _cbor(data, 0)
    if end != len(data):
        raise QuestieError(f"CBOR: {len(data) - end} trailing bytes")
    return value


def _cbor(b, i):
    head = b[i]
    major, info = head >> 5, head & 31
    i += 1
    if major == 7:
        if info == 25:
            h = struct.unpack(">H", b[i:i + 2])[0]
            exp, frac = (h >> 10) & 31, h & 1023
            f = frac * 2 ** -24 if exp == 0 else (1 + frac / 1024) * 2 ** (exp - 15)
            return (-f if h >> 15 else f), i + 2
        if info == 26:
            return struct.unpack(">f", b[i:i + 4])[0], i + 4
        if info == 27:
            return struct.unpack(">d", b[i:i + 8])[0], i + 8
        simple = {20: False, 21: True, 22: None, 23: None}
        if info in simple:
            return simple[info], i
        raise QuestieError(f"CBOR: unsupported simple value {info}")
    if info < 24:
        n = info
    elif info in (24, 25, 26, 27):
        size = 1 << (info - 24)
        n = int.from_bytes(b[i:i + size], "big")
        i += size
    else:
        raise QuestieError(f"CBOR: indefinite length (major {major}) not supported")
    if major == 0:
        return n, i
    if major == 1:
        return -1 - n, i
    if major in (2, 3):
        return b[i:i + n].decode("utf-8"), i + n
    if major == 4:
        out = []
        for _ in range(n):
            v, i = _cbor(b, i)
            out.append(v)
        return out, i
    if major == 5:
        out = {}
        for _ in range(n):
            k, i = _cbor(b, i)
            v, i = _cbor(b, i)
            out[k] = v
        return out, i
    raise QuestieError(f"CBOR: unsupported major type {major}")


def lua_table(value):
    """A decoded Lua table as {key: value}. Lua sequences arrive as CBOR lists (Lua index 1 is
    Python index 0); sparse tables arrive as maps keyed by the Lua index or ID."""
    if isinstance(value, list):
        return {i: v for i, v in enumerate(value, 1) if v is not None}
    return value or {}


def parse_zone_names(text):
    """Area and quest-sort names from Questie's lookupZones.lua, read as text, never run.
    Starts at l10n.zoneLookup: the continentLookup table above it reuses small IDs
    (e.g. [10] = "Battlegrounds") that are also area IDs. The first name for an ID wins."""
    start = text.find("l10n.zoneLookup")
    text = text[start:] if start >= 0 else text
    names = {}
    for m in re.finditer(r'\[(-?\d+)\]\s*=\s*"((?:[^"\\]|\\.)*)"', text):
        names.setdefault(int(m.group(1)), m.group(2).replace('\\"', '"'))
    return names


class QuestieDB:
    def __init__(self, addons_dir):
        toc = os.path.join(addons_dir, "QuestieDB", "QuestieDB_Forever.toc")
        if not os.path.isfile(toc):
            raise QuestieError(f"QuestieDB for Forever not found in {addons_dir} (is Questie installed?)")
        self.meta, header = {}, {}
        with open(toc, encoding="utf-8") as f:
            for line in f:
                if line.startswith("## "):
                    key, _, value = line[3:].rstrip("\r\n").partition(": ")
                    (self.meta if key.startswith("X-") else header)[key] = value
        mode, contract = self.meta.get("X-Mode"), self.meta.get("X-Contract-Version")
        if mode != "baked" or contract not in CONTRACTS:
            raise QuestieError(f"QuestieDB format changed (mode {mode}, contract {contract}); "
                               f"this reader knows mode baked, contract {' or '.join(CONTRACTS)}")
        self.version = header.get("Version", "?")
        self.built = self.meta.get("X-BUILD-TIME", "?")
        # Zone names come from Questie itself. lookupZonesCorrections.lua is skipped: it holds
        # Cataclysm and later renames that don't apply to Forever's Classic-era map.
        self.zones = {}
        path = os.path.join(addons_dir, "Questie", "Localization", "lookups", "lookupZones.lua")
        if os.path.isfile(path):
            with open(path, encoding="utf-8") as f:
                self.zones = parse_zone_names(f.read())
        self._ids = None

    def _raw(self, key):
        value = self.meta.get(key)
        m = re.fullmatch(r"~(\d+)~", value or "")
        if m:
            parts = [self.meta.get(f"{key}-{i}") for i in range(1, int(m.group(1)) + 1)]
            if None in parts:
                raise QuestieError(f"QuestieDB: chunked value {key} is incomplete")
            value = "".join(parts)
        return value

    def _decode(self, key):
        value = self._raw(key)
        if value is None:
            return None
        try:
            return cbor_decode(base64.b64decode(value))
        except (ValueError, IndexError, struct.error) as e:
            raise QuestieError(f"QuestieDB: can't decode {key}: {e}") from e

    def row(self, entity, ident):
        row = self._decode(f"X-{entity}-{ident}-S")
        return None if row is None else lua_table(row)

    def field(self, entity, ident, index):
        presence = (self.row(entity, ident) or {}).get("p")
        if isinstance(presence, int) and not presence >> (index - 1) & 1:
            return None
        return self._decode(f"X-{entity}-{ident}-{index}")

    def quest_ids(self):
        if self._ids is None:
            try:
                raw = base64.b64decode(self._raw("X-Quest-IDS") or "")
                self._ids = cbor_decode(zlib.decompress(raw))
            except (ValueError, IndexError, struct.error, zlib.error) as e:
                raise QuestieError(f"QuestieDB: can't decode the quest ID list: {e}") from e
        return self._ids

    def find(self, text):
        """Quest IDs whose name contains text (case-insensitive)."""
        text = text.lower()
        return [q for q in self.quest_ids() if text in (self.row("Quest", q) or {}).get(Q_NAME, "").lower()]

    def zone(self, ident):
        return self.zones.get(ident, f"zone {ident}") if ident else None

    def _place(self, entity, ident):
        """Name, zone and first spawn of an NPC or object."""
        name_i, spawns_i, zone_i = (NPC_NAME, NPC_SPAWNS, NPC_ZONE) if entity == "Npc" else (OBJ_NAME, OBJ_SPAWNS, OBJ_ZONE)
        row = self.row(entity, ident) or {}
        out = {"type": entity.lower(), "id": ident, "name": row.get(name_i)}
        spawns = lua_table(self.field(entity, ident, spawns_i))
        points = [(z, p) for z, ps in spawns.items() for p in lua_table(ps).values()
                  if isinstance(p, list) and len(p) >= 2]
        zone_id = points[0][0] if points else row.get(zone_i)
        out["zone"] = self.zone(zone_id)
        if points:
            out["coords"] = [round(points[0][1][0], 1), round(points[0][1][1], 1)]
            out["spawns"] = len(points)
            out["inside"] = points[0][1][:2] == [-1, -1]
            out["classic_map"] = zone_id in CLASSIC_MAP_ZONES and not out["inside"]
        return out

    def _givers(self, value):
        """startedBy / finishedBy: [npcIds?, objectIds?, itemIds?]."""
        slots = lua_table(value)
        ids = lambda slot: lua_table(slots.get(slot)).values()
        out = [self._place("Npc", n) for n in ids(1)]
        out += [self._place("Object", o) for o in ids(2)]
        out += [{"type": "item", "id": i, "name": (self.row("Item", i) or {}).get(ITEM_NAME)} for i in ids(3)]
        return out

    def quest(self, qid):
        row = self.row("Quest", qid)
        if row is None:
            return None
        races = row.get(Q_RACES, 0)
        ally, horde = bool(races & ALLIANCE), bool(races & HORDE)
        classes = row.get(Q_CLASSES, 0)
        zone = row.get(Q_ZONE)
        return {
            "id": qid,
            "name": row.get(Q_NAME),
            "level": row.get(Q_LEVEL),
            "min_level": row.get(Q_MIN_LEVEL),
            "max_level": row.get(Q_MAX_LEVEL),
            "faction": "Alliance" if ally and not horde else "Horde" if horde and not ally else "Both",
            "classes": [n for bit, n in CLASSES.items() if classes & bit],
            # True when the SHARABLE flag is set. A missing flag is not evidence of "not shareable":
            # Forever-only quests (IDs from about 79000) almost never carry it.
            "shareable": True if row.get(Q_FLAGS, 0) & FLAG_SHARABLE else None,
            "zone": self.zone(zone),
            "starts": self._givers(self.field("Quest", qid, Q_STARTS)),
            "ends": self._givers(self.field("Quest", qid, Q_ENDS)),
            "requires_all": list(lua_table(self.field("Quest", qid, Q_PRE_GROUP)).values()),
            "requires_one": list(lua_table(self.field("Quest", qid, Q_PRE_SINGLE)).values()),
            "next": row.get(Q_NEXT),
        }


def giver_text(g):
    text = g.get("name") or f"{g['type']} {g['id']}"
    if g["type"] == "item":
        return f"item {text}"
    where = g.get("zone") or ""
    if "coords" in g:
        if g.get("inside"):
            where += " inside"
        else:
            where += f" {g['coords'][0]},{g['coords'][1]}" + (" map changed in Forever" if g.get("classic_map") else "")
        where += f" (+{g['spawns'] - 1} more)" if g["spawns"] > 1 else ""
    return f"{text} ({where.strip()})" if where.strip() else text


def quest_line(q):
    # Questie stores -1 for quests that scale to the player's level.
    lvl = {None: "lvl ?", -1: "lvl scales"}.get(q["level"], f"lvl {q['level']}")
    lvl += f" (min {q['min_level']})" if q["min_level"] is not None else " (min ?)"
    bits = [q["name"] or "?", lvl, q["zone"] or "", q["faction"]]
    if q["classes"]:
        bits.append("/".join(q["classes"]))
    bits.append("shareable" if q["shareable"] else "shareable: not marked")
    if q["starts"]:
        bits.append("starts: " + "; ".join(giver_text(g) for g in q["starts"]))
    if q["ends"]:
        bits.append("ends: " + "; ".join(giver_text(g) for g in q["ends"]))
    if q["requires_all"]:
        bits.append("after all of: " + ", ".join(str(r) for r in q["requires_all"]))
    if q["requires_one"]:
        bits.append("after one of: " + ", ".join(str(r) for r in q["requires_one"]))
    if q["next"]:
        bits.append(f"next: {q['next']}")
    return f"{q['id']} | " + " | ".join(b for b in bits if b)
