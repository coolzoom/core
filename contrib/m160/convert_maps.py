#!/usr/bin/env python3
"""Convert TrinityCore 1.60 (Classic Forever) terrain .map tiles to the vmangos z1.4 format.

Both formats store the same four self-contained sections (AREA / MHGT / MLIQ / holes);
TrinityCore's only structural difference is an extra `buildMagic` uint32 in the file
header. Liquid type bits are numbered differently, so they are remapped.

Usage:
    python convert_maps.py --src <tc data/maps> --dst <vmangos data/maps> --maps 2959,2991
    python convert_maps.py --src ... --dst ... --maps 2900-3100 --dry-run
"""

import argparse
import os
import struct
import sys

TC_HEADER = struct.Struct("<4sII8I")   # magic, version, build, 8 offsets/sizes
VM_HEADER = struct.Struct("<4sI8I")    # magic, version, 8 offsets/sizes

MAP_VERSION = b"z1.4"
AREA_MAGIC = b"AREA"
HEIGHT_MAGIC = b"MHGT"
LIQUID_MAGIC = b"MLIQ"

# TrinityCore map_liquidHeaderTypeFlags -> vmangos MAP_LIQUID_TYPE_*
TC_WATER, TC_OCEAN, TC_MAGMA, TC_SLIME, TC_DARK = 0x01, 0x02, 0x04, 0x08, 0x10
VM_MAGMA, VM_OCEAN, VM_SLIME, VM_WATER, VM_DEEP, VM_WMO = 0x01, 0x02, 0x04, 0x08, 0x10, 0x20

_REMAP = {
    TC_WATER: VM_WATER,
    TC_OCEAN: VM_OCEAN,
    TC_MAGMA: VM_MAGMA,
    TC_SLIME: VM_SLIME,
    TC_DARK: VM_WATER | VM_DEEP,
}


def remap_liquid_flags(value: int) -> int:
    out = 0
    for tc_bit, vm_bit in _REMAP.items():
        if value & tc_bit:
            out |= vm_bit
    return out


def convert_tile(src_path: str, dst_path: str) -> str:
    with open(src_path, "rb") as f:
        raw = f.read()

    if len(raw) < TC_HEADER.size:
        raise ValueError("file too short")

    (magic, version, build, area_off, area_size, hgt_off, hgt_size,
     liq_off, liq_size, holes_off, holes_size) = TC_HEADER.unpack_from(raw, 0)

    if magic != b"MAPS":
        raise ValueError(f"bad map magic {magic!r}")
    if version != 10:
        raise ValueError(f"unexpected TrinityCore map version {version} (expected 10)")

    def section(off, size, name):
        if off == 0:
            return b""
        if off + size > len(raw):
            raise ValueError(f"{name} section out of bounds")
        return raw[off:off + size]

    area = bytearray(section(area_off, area_size, "area"))
    height = section(hgt_off, hgt_size, "height")
    liquid = bytearray(section(liq_off, liq_size, "liquid"))
    holes = section(holes_off, holes_size, "holes")

    if area and area[:4] != AREA_MAGIC:
        raise ValueError(f"bad area magic {area[:4]!r}")
    if height and height[:4] != HEIGHT_MAGIC:
        raise ValueError(f"bad height magic {height[:4]!r}")

    if liquid:
        if liquid[:4] != LIQUID_MAGIC:
            raise ValueError(f"bad liquid magic {liquid[:4]!r}")
        flags = liquid[4]
        # header: magic(4) flags(1) liquidFlags(1) liquidType(2) offX(1) offY(1) width(1) height(1) level(4)
        liquid[5] = remap_liquid_flags(liquid[5])
        if not flags & 0x01:  # not MAP_LIQUID_NO_TYPE -> per-cell entry/flag arrays follow
            base = 16 + 16 * 16 * 2  # after header + uint16 entries
            if base + 16 * 16 > len(liquid):
                raise ValueError("liquid flag array truncated")
            for i in range(16 * 16):
                liquid[base + i] = remap_liquid_flags(liquid[base + i])

    out = bytearray()
    out += VM_HEADER.pack(b"MAPS", *struct.unpack("<I", MAP_VERSION)[0:1], 0, 0, 0, 0, 0, 0, 0, 0)

    offsets = {}
    cursor = VM_HEADER.size
    for name, blob in (("area", area), ("height", height), ("liquid", liquid), ("holes", holes)):
        if blob:
            offsets[name] = (cursor, len(blob))
            out += blob
            cursor += len(blob)
        else:
            offsets[name] = (0, 0)

    struct.pack_into(
        "<4sI8I", out, 0, b"MAPS", struct.unpack("<I", MAP_VERSION)[0],
        offsets["area"][0], offsets["area"][1],
        offsets["height"][0], offsets["height"][1],
        offsets["liquid"][0], offsets["liquid"][1],
        offsets["holes"][0], offsets["holes"][1],
    )

    with open(dst_path, "wb") as f:
        f.write(out)
    return f"build {build}"


def parse_maps(spec: str):
    ids = set()
    for part in spec.split(","):
        part = part.strip()
        if not part:
            continue
        if "-" in part:
            lo, hi = part.split("-", 1)
            ids.update(range(int(lo), int(hi) + 1))
        else:
            ids.add(int(part))
    return ids


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", required=True, help="TrinityCore data/maps directory")
    ap.add_argument("--dst", required=True, help="vmangos data/maps directory")
    ap.add_argument("--maps", default="", help="comma list / ranges, e.g. 2959,2991,2900-3100")
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    wanted = parse_maps(args.maps) if args.maps else None
    names = sorted(n for n in os.listdir(args.src) if n.endswith(".map"))

    converted = skipped = failed = 0
    for name in names:
        stem = name[:-4]
        try:
            map_id_s, gx_s, gy_s = stem.split("_")
            map_id, gx, gy = int(map_id_s), int(gx_s), int(gy_s)
        except ValueError:
            continue
        if wanted is not None and map_id not in wanted:
            continue

        # vmangos names tiles "%03u%02u%02u.map": mapid + gx + gy, same order as TrinityCore.
        # Verified against a 1.12 tile: converting 0000_30_40.map to 0003040.map gives a
        # 100% height match, so no axis swap is needed.
        dst_name = f"{map_id:03d}{gx:02d}{gy:02d}.map"
        dst_path = os.path.join(args.dst, dst_name)
        if args.dry_run:
            print(f"{name} -> {dst_name}")
            converted += 1
            continue
        if os.path.exists(dst_path):
            skipped += 1
            continue
        try:
            convert_tile(os.path.join(args.src, name), dst_path)
            converted += 1
        except Exception as exc:  # noqa: BLE001 - report and continue
            failed += 1
            print(f"FAILED {name}: {exc}", file=sys.stderr)

    print(f"converted={converted} skipped={skipped} failed={failed}")
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
