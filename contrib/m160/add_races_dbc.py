#!/usr/bin/env python3
"""Add the Classic 1.60 "Skyborne" player races to the 1.12 server DBC files.

TrinityCore 1.60 (D:\\GitHub\\blizzard\\TrinityCore, RaceMask.h) defines two player
races that do not exist in 1.12: RACE_SKYBORNE_ALLIANCE = 95 and
RACE_SKYBORNE_HORDE = 96. vmangos only knows what its DBC files contain, so the
rows are cloned from an existing race of the same faction and re-labelled.

ChrRaces layout (1.12, 29 fields, 116 bytes/record):
    0 id, 1 flags, 2 faction, 3 exploration sound, 4 male model, 5 female model,
    6 client prefix (string), 7 unused, 8 base language, 9 creature type,
    10 login spell, 11 daze spell, 12 res sickness spell, 13 splash sound,
    14 starting taxi mask, 15 client file string, 16 cinematic,
    17..24 name[8] (strings), 25 string flags, 26..27 facial hair (strings),
    28 hair (string)

CharBaseInfo: 2 fields (race, class), no strings.

Run against both data/dbc and data/5875/dbc. A .bak copy is written once.
"""

import argparse
import os
import shutil
import struct
import sys

WANTED_RACES = {
    95: dict(name="Skyborne", clone_from=1, faction=None),   # High Order (Alliance)
    96: dict(name="Skyborne", clone_from=2, faction=None),   # Windshaper (Horde)
}
CLASSES = {
    95: [1, 3, 4, 8, 11],   # Warrior, Hunter, Rogue, Mage, Druid
    96: [1, 3, 4, 7, 11],   # Warrior, Hunter, Rogue, Shaman, Druid
}


class Dbc:
    def __init__(self, path):
        self.path = path
        with open(path, "rb") as f:
            self.raw = f.read()
        magic, self.records, self.fields, self.rec_size, self.str_size = struct.unpack_from("<4sIIII", self.raw, 0)
        if magic != b"WDBC":
            raise ValueError(f"{path}: not a DBC file")
        self.header = 20
        self.string_start = self.header + self.records * self.rec_size
        self.strings = self.raw[self.string_start:self.string_start + self.str_size]
        self.rows = [
            bytearray(self.raw[self.header + i * self.rec_size: self.header + (i + 1) * self.rec_size])
            for i in range(self.records)
        ]

    def get(self, row, field):
        width = self.rec_size // self.fields
        if width == 1:
            return row[field]
        return struct.unpack_from("<I", row, field * 4)[0]

    def set(self, row, field, value):
        width = self.rec_size // self.fields
        if width == 1:
            row[field] = value
        else:
            struct.pack_into("<I", row, field * 4, value)

    def string_at(self, offset):
        end = self.strings.find(b"\0", offset)
        return self.strings[offset:end if end >= 0 else len(self.strings)]

    def add_string(self, text):
        data = text.encode("utf-8") + b"\0"
        offset = len(self.strings)
        self.strings = self.strings + data
        return offset

    def save(self, backup=True):
        if backup:
            bak = self.path + ".bak"
            if not os.path.exists(bak):
                shutil.copy2(self.path, bak)
        body = b"".join(bytes(r) for r in self.rows)
        out = struct.pack("<4sIIII", b"WDBC", len(self.rows), self.fields, self.rec_size, len(self.strings))
        with open(self.path, "wb") as f:
            f.write(out + body + self.strings)


def patch_chrraces(path):
    dbc = Dbc(path)
    if dbc.fields != 29:
        raise ValueError(f"{path}: expected 29 ChrRaces fields, got {dbc.fields}")

    existing = {dbc.get(r, 0) for r in dbc.rows}
    added = []
    for race_id, spec in WANTED_RACES.items():
        if race_id in existing:
            continue
        template = next((r for r in dbc.rows if dbc.get(r, 0) == spec["clone_from"]), None)
        if template is None:
            raise ValueError(f"clone source race {spec['clone_from']} not found")
        row = bytearray(template)
        dbc.set(row, 0, race_id)
        name_off = dbc.add_string(spec["name"])
        for field in range(17, 25):          # name[8]
            dbc.set(row, field, name_off)
        dbc.rows.append(row)
        added.append(race_id)

    if added:
        dbc.save()
    return added


def patch_charbase(path):
    dbc = Dbc(path)
    if dbc.fields != 2:
        raise ValueError(f"{path}: expected 2 CharBaseInfo fields, got {dbc.fields}")
    existing = {(dbc.get(r, 0), dbc.get(r, 1)) for r in dbc.rows}
    added = []
    for race_id, classes in CLASSES.items():
        for class_id in classes:
            if (race_id, class_id) in existing:
                continue
            row = bytearray(struct.pack("<BB", race_id, class_id))
            dbc.rows.append(row)
            added.append((race_id, class_id))
    if added:
        dbc.save()
    return added


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", action="append", required=True,
                    help="server data dir; can be repeated (data/dbc and data/5875/dbc)")
    args = ap.parse_args()

    for data_dir in args.data:
        for name, fn in (("ChrRaces.dbc", patch_chrraces), ("CharBaseInfo.dbc", patch_charbase)):
            p = os.path.join(data_dir, name)
            if not os.path.exists(p):
                print(f"missing {p}", file=sys.stderr)
                continue
            result = fn(p)
            print(f"{p}: +{len(result)} {result}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
