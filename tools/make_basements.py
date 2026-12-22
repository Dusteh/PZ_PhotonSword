#!/usr/bin/env python3
"""Generate native B42 .pzby monastic chamber basements for Photon Sword.

Format verified byte-for-byte against vanilla B42 media/binmap/lot_basement_house_07_empty.pzby.
Clean timber walls, warm wooden floor, central meditation rug, austere shelving & storage crates.
"""

import os
import struct

OUT_DIR = os.path.normpath(os.path.join(
    os.path.dirname(__file__),
    "..", "PhotonSword", "Contents", "mods", "PhotonSwordSF", "42", "media", "binmap"
))

ROOM_NAME = "photonsword_monastic"

# Verified vanilla B42 tile sprites (all confirmed present in vanilla lot_basement_*.pzby).
FLOOR = "floors_interior_tilesandwood_01_42"  # Warm hardwood planks
WALL_W = "walls_exterior_wooden_01_24"
WALL_N = "walls_exterior_wooden_01_25"
WALL_NW = "walls_exterior_wooden_01_26"
WALL_SE = "walls_exterior_wooden_01_27"

STAIR_N_TOP = "fixtures_stairs_01_74"
STAIR_N_MID = "fixtures_stairs_01_73"
STAIR_N_BOT = "fixtures_stairs_01_72"

STAIR_W_TOP = "fixtures_stairs_01_66"
STAIR_W_MID = "fixtures_stairs_01_65"
STAIR_W_BOT = "fixtures_stairs_01_64"

SWITCH_W = "lighting_indoor_01_5"

SHELF_N = "furniture_shelving_01_40"  # 1-tile wooden bookcase flush against North wall

# Photon Sword 1x2 Monastic Shrine (Facing W, flush against East wall: tile 5 = 0,0 North half, tile 4 = 0,1 South half)
TABLE_N = "ps_shrine_01_5"
TABLE_S = "ps_shrine_01_4"

# Properly paired E-W oval meditation rug (verified in lot_basement_house_06_B_east.pzby)
RUG_W = "floors_rugs_01_48"
RUG_E = "floors_rugs_01_49"

CRATE = "carpentry_01_16"


def build_pzby(width, height, grid, room_name, switch_xy):
    """Encode a 1x1 chunk (width, height <= 8) single-story basement into .pzby bytes."""
    assert 1 <= width <= 8 and 1 <= height <= 8
    tile_to_idx = {}
    tiles = []

    def tid(name):
        i = tile_to_idx.get(name)
        if i is None:
            i = len(tiles)
            tile_to_idx[name] = i
            tiles.append(name)
        return i

    for x in range(8):
        for y in range(8):
            for s in grid.get((x, y), []):
                tid(s)

    buf = bytearray()
    buf += b"PZBY"
    buf += struct.pack("<ii", 0, len(tiles))
    for t in tiles:
        buf += t.encode("ascii") + b"\n"

    buf += struct.pack("<iii", 1, 1, 1)

    buf += struct.pack("<i", 1)
    buf += room_name.encode("ascii") + b"\n"
    buf += struct.pack("<ii", 0, 1)
    buf += struct.pack("<iiii", 0, 0, width - 1, height - 1)
    buf += struct.pack("<i", 1)
    buf += struct.pack("<iii", 7, switch_xy[0], switch_xy[1])

    buf += struct.pack("<iii", 1, 1, 0)

    chunk_offset = len(buf) + 8
    buf += struct.pack("<q", chunk_offset)

    # z=0: 64 empty squares
    buf += struct.pack("<ii", -1, 64)

    # z=1: 64 squares in x*8 + y order
    empty_run = 0
    for x in range(8):
        for y in range(8):
            ts = grid.get((x, y))
            if not ts:
                empty_run += 1
            else:
                if empty_run > 0:
                    buf += struct.pack("<ii", -1, empty_run)
                    empty_run = 0
                buf += struct.pack("<i", len(ts) + 1)
                for s in ts:
                    buf += struct.pack("<i", tid(s))
    if empty_run > 0:
        buf += struct.pack("<ii", -1, empty_run)

    return bytes(buf)


def verify_pzby(data, expected_room):
    assert data[:4] == b"PZBY"
    ver, ntiles = struct.unpack_from("<ii", data, 4)
    assert ver == 0 and ntiles > 0
    pos = 12
    for _ in range(ntiles):
        pos = data.index(b"\n", pos) + 1
    wc, hc, maxl = struct.unpack_from("<iii", data, pos); pos += 12
    assert (wc, hc, maxl) == (1, 1, 1)
    nrooms, = struct.unpack_from("<i", data, pos); pos += 4
    assert nrooms == 1
    nl = data.index(b"\n", pos)
    assert data[pos:nl].decode("ascii") == expected_room
    pos = nl + 1
    lvl, nrects = struct.unpack_from("<ii", data, pos); pos += 8 + nrects * 16
    nm, = struct.unpack_from("<i", data, pos); pos += 4 + nm * 12
    nb, = struct.unpack_from("<i", data, pos); pos += 4
    for _ in range(nb):
        nr, = struct.unpack_from("<i", data, pos); pos += 4 + nr * 4
    off0, = struct.unpack_from("<q", data, pos); pos += 8
    assert off0 == pos
    sq = 0
    nonempty = 0
    while pos < len(data):
        v, = struct.unpack_from("<i", data, pos); pos += 4
        if v == -1:
            skip, = struct.unpack_from("<i", data, pos); pos += 4
            sq += skip
        else:
            n = v - 1
            idxs = struct.unpack_from(f"<{n}i", data, pos); pos += 4 * n
            for idx in idxs:
                assert 0 <= idx < ntiles
            sq += 1
            nonempty += 1
    assert sq == 128 and pos == len(data) and nonempty > 0
    return ntiles, nonempty


def make_shell(w, h):
    """Create a 7x7 clean timber monastic basement shell."""
    grid = {}

    def add(x, y, *sprites):
        grid.setdefault((x, y), []).extend(sprites)

    iw, ih = w - 1, h - 1
    for x in range(iw):
        for y in range(ih):
            add(x, y, FLOOR)
            if x == 0 and y == 0:
                add(x, y, WALL_NW)
            elif x == 0:
                add(x, y, WALL_W)
            elif y == 0:
                add(x, y, WALL_N)

    for x in range(iw):
        add(x, ih, WALL_N)
    for y in range(ih):
        add(iw, y, WALL_W)
    add(iw, ih, WALL_SE)
    return grid, add


def build_monastic_n():
    """7x7 Monastic Chamber, North stairs at (0,0)-(0,2), stairx=0 stairy=0 stairDir='N'."""
    grid, add = make_shell(7, 7)

    add(0, 0, STAIR_N_TOP)
    add(0, 1, STAIR_N_MID)
    add(0, 2, STAIR_N_BOT)
    add(0, 3, SWITCH_W)

    # Austere north-wall shelving (flush wooden bookcases) & NE corner crate
    add(2, 0, SHELF_N)
    add(3, 0, SHELF_N)
    add(5, 0, CRATE)

    # Quiet open center with properly aligned E-W oval meditation rug
    add(2, 2, RUG_W)
    add(3, 2, RUG_E)

    # East-wall solid wood study/crafting table & SE corner crate
    add(5, 2, TABLE_N)
    add(5, 3, TABLE_S)
    add(5, 5, CRATE)

    return build_pzby(7, 7, grid, ROOM_NAME, (0, 3))


def build_monastic_w():
    """7x7 Monastic Chamber, West stairs at (0,5)-(2,5), stairx=0 stairy=5 stairDir='W'."""
    grid, add = make_shell(7, 7)

    add(0, 5, STAIR_W_TOP)
    add(1, 5, STAIR_W_MID)
    add(2, 5, STAIR_W_BOT)
    add(0, 3, SWITCH_W)

    # Austere north-wall shelving (flush wooden bookcases) & NE corner crate
    add(2, 0, SHELF_N)
    add(3, 0, SHELF_N)
    add(5, 0, CRATE)

    # Quiet open center with properly aligned E-W oval meditation rug
    add(2, 2, RUG_W)
    add(3, 2, RUG_E)

    # East-wall solid wood study/crafting table & SE corner crate
    add(5, 2, TABLE_N)
    add(5, 3, TABLE_S)
    add(5, 5, CRATE)

    return build_pzby(7, 7, grid, ROOM_NAME, (0, 3))


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    outputs = [
        ("photonsword_monastic_n.pzby", build_monastic_n()),
        ("photonsword_monastic_w.pzby", build_monastic_w()),
    ]
    for fname, data in outputs:
        ntiles, nonempty = verify_pzby(data, ROOM_NAME)
        path = os.path.join(OUT_DIR, fname)
        with open(path, "wb") as f:
            f.write(data)
        print(f"Wrote {path} ({len(data)} bytes, {ntiles} tiles, {nonempty} squares)")


if __name__ == "__main__":
    main()
