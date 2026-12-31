"""Builds the space bar: the room, everything that stands in it, and the light on all of that.

    python3 tools/build_bar.py          (needs Python 3 with numpy, takes about half a minute)

Overwrites assets/models/space_bar.glb and space_bar.json, so make changes to the bar here. Godot
picks up the result the next time its window gets focus.

Everything is in meters. The floor is at zero, the crew comes in through the south wall (+Z) and looks
north, where a large window shows the docking bay with our ship. The round counter is in the middle.

The room has no real lights. This works out how much light of every lamp gets to every corner of the
model, and writes that into its colors. The .json is the plan of the room: where the lamps are, so that
everybody who moves is lit by them as well, what one bumps into, and where guests sit and stand. See
bar/bar_plan.gd.
"""
import json
import multiprocessing
from pathlib import Path

import numpy as np

from build_station import PAD_MIDDLE, PAD_TOP
from shapes import TAU, Mesh, ball, box, facing, grid_faces, lathe_out, plate, save, tube, unit, vec

FOLDER = Path(__file__).resolve().parent.parent / "assets/models"

# Half the width and depth of the room, and how high it is.
WIDE, DEEP, HIGH = 12.0, 9.0, 5.0
COUNTER = vec(0.0, 0.0, -0.8)
# The outer and the inner edge of the counter, and how high it is.
COUNTER_OUT, COUNTER_IN, COUNTER_TOP = 3.12, 2.30, 1.08
WINDOW = (-8.2, 8.2, 0.75, 4.25)
STAGE, STAGE_WIDE, STAGE_HIGH = vec(-8.6, 0.0, -5.6), 2.75, 0.30
BOOTHS = [vec(9.75, 0.0, z) for z in (-5.3, -0.2, 4.9)]
DANCE = vec(-8.3, 0.0, -0.9)
BOARD = vec(-11.86, 1.95, 4.2)     # the middle of the job board
DOOR = vec(-5.6, 0.0, 9.0)
GAME = vec(5.4, 0.0, 6.1)
# Where the middle of our ship is in the docking bay behind the window. The bay itself is the hangar of the
# station or titan, from build_station.py. It is turned around, so that its doors are far behind the ship.
SHIP = vec(-4.6, 1.9, -41.0)
SHIP_TURN = 2.55
BERTH = vec(0.0, -8.4, PAD_MIDDLE)      # a little higher than where it lands, so that nothing touches the platform
BAY_AT = SHIP - BERTH * vec(-1, 1, -1)
PAD = vec(SHIP[0], BAY_AT[1] + PAD_TOP, SHIP[2])     # the middle of the platform below it
BEAM = PAD + vec(0.0, 16.4, -3.0)                    # the middle of the crane above it
BATHROOM = vec(9.4, 0.0, DEEP)
# The way that the little machine takes around the counter.
SWEEP = [[-4.7, 0, 5.4], [-0.5, 0, 6.2], [3.3, 0, 4.7], [6.4, 0, 2.4], [6.6, 0, -2.6], [5.6, 0, -5.2], [1.4, 0, -6.2], [-3.6, 0, -6.0], [-5.2, 0, -2.2], [-5.6, 0, 2.6]]

PINK, TEAL, AMBER = vec(1.0, 0.07, 0.36), vec(0.03, 0.80, 0.72), vec(1.0, 0.47, 0.13)
VIOLET, ICE, GREEN = vec(0.36, 0.14, 1.0), vec(0.42, 0.66, 1.0), vec(0.16, 1.0, 0.36)

# What the shader does with a surface besides its light. The same numbers as in bar_room.gdshader.
PLAIN, TILES, PANELS, PADDED, NEON, DANCING, SCREEN, LEVELS, TANK, GLASS, POSTER = range(11)

# Name: color, how much it shines, what the shader does with it.
PAINTS = {
    "floor": (vec(0.034, 0.036, 0.050), 0.92, TILES),
    "wall": (vec(0.082, 0.086, 0.125), 0.45, PANELS),
    "ceiling": (vec(0.050, 0.052, 0.070), 0.20, PANELS),
    "padded": (vec(0.170, 0.030, 0.050), 0.45, PADDED),
    "seat": (vec(0.240, 0.032, 0.046), 0.50, PADDED),
    "seat2": (vec(0.030, 0.130, 0.150), 0.50, PADDED),
    "copper": (vec(0.480, 0.205, 0.095), 0.75, PLAIN),
    "steel": (vec(0.235, 0.250, 0.300), 0.65, PLAIN),
    "dark": (vec(0.026, 0.028, 0.038), 0.60, PLAIN),
    "top": (vec(0.020, 0.018, 0.026), 0.97, PLAIN),
    "white": (vec(0.560, 0.560, 0.580), 0.55, PLAIN),
    "leaf": (vec(0.030, 0.170, 0.075), 0.35, PLAIN),
    "soil": (vec(0.040, 0.026, 0.020), 0.05, PLAIN),
    "rubber": (vec(0.018, 0.018, 0.020), 0.15, PLAIN),
    "drum": (vec(0.300, 0.040, 0.180), 0.80, PLAIN),
    "skin": (vec(0.620, 0.580, 0.480), 0.30, PLAIN),
}

rng = np.random.default_rng(7)
meshes = {}
# What one bumps into: boxes [middle, size, turn] and upright cans [middle, radius, height]. They
# also throw the shadows. The others only do that.
solids, shades = [], []
# Lamps are lines that glow: [from, to, color with its strength, thickness, what it does]. Rings: [middle, radius, color, does].
lamps, rings = [], []
# Lamps that are only there while the light is worked out.
soft = []
seats = {}


def into(name):
    return meshes.setdefault(name, Mesh(name))


def put(points, faces, paint, where="Room", uv2=(0, 0), smooth=True, glow=0.0, color=None, pattern=None, gloss=None):
    base, shine, does = PAINTS[paint] if isinstance(paint, str) else (paint, 0.3, PLAIN)
    base = base if color is None else color
    into(where).add(points, faces, (*base, glow), (shine if gloss is None else gloss, does if pattern is None else pattern), uv2, smooth)


def flat(corner, along, up, paint, cell=0.4, towards=None, **more):
    """A wall, a floor or a ceiling, cut into cells that are small enough for soft light."""
    corner, along, up = map(np.asarray, (corner, along, up))
    points, faces, uv = plate(corner, along, up, max(1, int(np.ceil(np.linalg.norm(along) / cell))), max(1, int(np.ceil(np.linalg.norm(up) / cell))))
    if towards is not None:
        faces = facing(points, faces, corner + (along + up) / 2.0 - np.asarray(towards, float))
    put(points, faces, paint, uv2=uv, **more)


def block(middle, size, paint, turn=0.0, cell=0.5, solid=False, shade=False, **more):
    for points, faces in box(middle, size, turn, cell):
        put(points, faces, paint, **more)
    if solid:
        solids.append(["box", list(map(float, middle)), list(map(float, size)), float(turn)])
    elif shade:
        shades.append(["box", list(map(float, middle)), list(map(float, size)), float(turn)])


def turned(profile, paint, middle=(0, 0, 0), steps=24, start=0.0, end=TAU, smooth=True, inwards=False, **more):
    points, faces = lathe_out(profile, np.asarray(middle, float), steps, start, end, inwards)
    put(points, faces, paint, smooth=smooth, **more)


def pipe(line, radius, paint, steps=8, **more):
    points, faces = tube(line, radius, steps)
    put(points, faces, paint, **more)


def solid_can(middle, radius, height, only_shade=False):
    (shades if only_shade else solids).append(["can", list(map(float, middle)), float(radius), float(height)])


def neon(line, color, power, radius=0.022, does=0, lamp=True, where="Room"):
    """A glowing tube. Its light comes from straight pieces between the first and the last point."""
    points, faces = tube(line, radius, 6)
    put(points, faces, unit(color) * 1.15 + 0.10, where=where, glow=1.0, pattern=NEON, gloss=0.0, uv2=(does, 0.0))
    if lamp:
        lamps.append([list(map(float, line[0])), list(map(float, line[-1])), list(map(float, np.asarray(color) * power)), radius, does])


def arc(middle, radius, start, end, height, count=24):
    return [vec(middle[0] + radius * np.cos(a), height, middle[2] + radius * np.sin(a)) for a in np.linspace(start, end, count)]


# --------------------------------------------------------------------- the room

def shell():
    flat((-WIDE, 0, -DEEP), (2 * WIDE, 0, 0), (0, 0, 2 * DEEP), "floor", 0.25, towards=(0, 1, 0))
    flat((-WIDE, HIGH, -DEEP), (2 * WIDE, 0, 0), (0, 0, 2 * DEEP), "ceiling", 0.5, towards=(0, -1, 0))
    # Padded up to the hips, with a rail on top of that, and panels above.
    for x, inwards in ((-WIDE, 1.0), (WIDE, -1.0)):
        flat((x, 0.0, -DEEP), (0, 0, 2 * DEEP), (0, 1.0, 0), "padded", 0.4, towards=(inwards, 0, 0))
        flat((x, 1.0, -DEEP), (0, 0, 2 * DEEP), (0, HIGH - 1.0, 0), "wall", 0.4, towards=(inwards, 0, 0))
        block((x + inwards * 0.035, 1.02, 0), (0.09, 0.09, 2 * DEEP), "copper", cell=0.6)
        block((x + inwards * 0.03, 0.07, 0), (0.07, 0.14, 2 * DEEP), "dark", cell=0.6)
        for z in np.arange(-7.5, 8.0, 3.0):
            block((x + inwards * 0.07, HIGH / 2.0, z), (0.16, HIGH, 0.26), "steel", cell=0.5)
    solids.append(["box", [0, -0.5, 1.5], [2 * WIDE + 2, 1.0, 2 * DEEP + 5], 0.0])
    solids.append(["box", [-WIDE - 0.5, HIGH / 2, 0], [1.0, HIGH, 2 * DEEP + 2], 0.0])
    solids.append(["box", [WIDE + 0.5, HIGH / 2, 0], [1.0, HIGH, 2 * DEEP + 2], 0.0])
    solids.append(["box", [0, HIGH / 2, -DEEP - 0.55], [2 * WIDE + 2, HIGH, 1.0], 0.0])
    for a, b in ((-WIDE - 1.0, DOOR[0] - 1.15), (DOOR[0] + 1.15, WIDE + 1.0)):
        solids.append(["box", [float(a + b) / 2, HIGH / 2, DEEP + 1.6], [float(b - a), HIGH, 3.2], 0.0])
    solids.append(["box", [float(DOOR[0]), 3.7, DEEP + 1.6], [2.4, 2.0, 3.2], 0.0])
    solids.append(["box", [float(DOOR[0]), 1.4, DEEP + 3.2], [2.4, 2.8, 0.8], 0.0])

    # The wall with the window. It is thick, and the window leans outwards.
    left, right, low, high = WINDOW
    for a, b, c, d in ((-WIDE, left, 0.0, HIGH), (right, WIDE, 0.0, HIGH), (left, right, high, HIGH)):
        flat((a, c, -DEEP), (b - a, 0, 0), (0, d - c, 0), "wall", 0.4, towards=(0, 0, 1))
    flat((left, 0.0, -DEEP), (right - left, 0, 0), (0, low, 0), "padded", 0.4, towards=(0, 0, 1))
    deep = 0.75
    flat((left, low, -DEEP - deep), (right - left, 0, 0), (0, 0, deep), "copper", 0.4, towards=(0, 1, 0), gloss=0.8)
    flat((left, high, -DEEP - deep), (right - left, 0, 0), (0, 0, deep), "dark", 0.4, towards=(0, -1, 0))
    for x, inwards in ((left, 1.0), (right, -1.0)):
        flat((x, low, -DEEP - deep), (0, 0, deep), (0, high - low, 0), "dark", 0.4, towards=(inwards, 0, 0))
    for x in np.linspace(left, right, 5):
        block((x, (low + high) / 2, -DEEP - deep), (0.14, high - low, 0.20), "steel", cell=0.6)
    for y in (low + 0.03, high - 0.03):
        block((0, y, -DEEP - deep), (right - left, 0.12, 0.20), "steel", cell=0.6)
    block((0, low + 0.01, -DEEP + 0.03), (right - left + 0.2, 0.08, 0.10), "copper", cell=0.6)
    neon([vec(left, high + 0.10, -DEEP + 0.06), vec(right, high + 0.10, -DEEP + 0.06)], VIOLET, 5.0)

    # The wall with the door. The door itself is a part that moves.
    width, height = 1.15, 2.7
    for a, b, c, d in ((-WIDE, DOOR[0] - width, 0.0, HIGH), (DOOR[0] + width, WIDE, 0.0, HIGH), (DOOR[0] - width, DOOR[0] + width, height, HIGH)):
        if c == 0.0:
            flat((a, 0.0, DEEP), (b - a, 0, 0), (0, 1.0, 0), "padded", 0.4, towards=(0, 0, -1))
            flat((a, 1.0, DEEP), (b - a, 0, 0), (0, HIGH - 1.0, 0), "wall", 0.4, towards=(0, 0, -1))
            block(((a + b) / 2, 1.02, DEEP - 0.035), (b - a, 0.09, 0.09), "copper", cell=0.6)
        else:
            flat((a, c, DEEP), (b - a, 0, 0), (0, d - c, 0), "wall", 0.4, towards=(0, 0, -1))
    for side in (-1.0, 1.0):
        block((DOOR[0] + side * (width + 0.12), height / 2, DEEP - 0.10), (0.26, height, 0.34), "steel", cell=0.4, shade=True)
        neon([vec(DOOR[0] + side * (width + 0.02), 0.15, DEEP - 0.29), vec(DOOR[0] + side * (width + 0.02), height - 0.05, DEEP - 0.29)], GREEN, 0.9)
    block((DOOR[0], height + 0.13, DEEP - 0.10), (2 * width + 0.5, 0.30, 0.34), "steel", cell=0.4)
    for side, name in ((-1.0, "DoorLeft"), (1.0, "DoorRight")):
        block((DOOR[0] + side * width / 2, height / 2, DEEP + 0.02), (width, height, 0.10), "steel", cell=0.35, where=name)
        block((DOOR[0] + side * (width / 2), 1.55, DEEP - 0.04), (0.55, 0.75, 0.03), "dark", cell=0.35, where=name)
        block((DOOR[0] + side * 0.09, 1.1, DEEP - 0.05), (0.05, 0.6, 0.04), "copper", cell=0.35, where=name)

    # The lock behind the door.
    x, end = DOOR[0], DEEP + 2.8
    flat((x - width, 0, DEEP), (2 * width, 0, 0), (0, 0, end - DEEP), "steel", 0.3, towards=(0, 1, 0), gloss=0.7)
    flat((x - width, height, DEEP), (2 * width, 0, 0), (0, 0, end - DEEP), "white", 0.3, towards=(0, -1, 0))
    flat((x - width, 0, end), (2 * width, 0, 0), (0, height, 0), "white", 0.3, towards=(0, 0, -1), pattern=PANELS)
    for side in (-1.0, 1.0):
        flat((x + side * width, 0, DEEP), (0, 0, end - DEEP), (0, height, 0), "white", 0.3, towards=(-side, 0, 0), pattern=PANELS)
        neon([vec(x + side * (width - 0.06), height - 0.06, DEEP + 0.3), vec(x + side * (width - 0.06), height - 0.06, end - 0.2)], ICE, 1.3)
        block((x + side * (width - 0.05), 1.0, (DEEP + end) / 2), (0.06, 0.07, 2.2), "copper", cell=0.5)
    block((x, 1.3, end - 0.03), (1.5, 2.4, 0.06), "steel", cell=0.4)

    # Beams, ducts and cables.
    for x in np.arange(-10.0, 10.1, 4.0):
        block((x, HIGH - 0.17, 0), (0.30, 0.34, 2 * DEEP), "steel", cell=0.6, shade=True)
    for z, r in ((-6.9, 0.26), (6.6, 0.32)):
        pipe([vec(x, HIGH - 0.62, z) for x in np.linspace(-WIDE, WIDE, 41)], r, "copper" if r < 0.3 else "wall", 12, pattern=PLAIN)
        for x in np.arange(-9.0, 9.1, 3.0):
            pipe([vec(x - 0.06, HIGH - 0.62, z), vec(x + 0.06, HIGH - 0.62, z)], r + 0.035, "steel", 12)
    for k in range(3):
        sag = [vec(x, HIGH - 0.40 - 0.16 * np.sin((x + 12) / 24 * np.pi * 6 + k) ** 2 - 0.03 * k, 3.6 + 0.10 * k) for x in np.linspace(-WIDE, WIDE, 70)]
        pipe(sag, 0.022, "rubber", 5)
    # Light runs along the edges of the ceiling.
    for z in (-4.5, 4.5):
        neon([vec(-WIDE + 0.12, HIGH - 0.22, z - 4.2), vec(-WIDE + 0.12, HIGH - 0.22, z + 4.2)], PINK, 5.0)
        neon([vec(WIDE - 0.12, HIGH - 0.22, z - 4.2), vec(WIDE - 0.12, HIGH - 0.22, z + 4.2)], TEAL, 5.0)
    neon([vec(-2.5, HIGH - 0.22, DEEP - 0.12), vec(11.0, HIGH - 0.22, DEEP - 0.12)], VIOLET, 4.5)
    soft.append([[-7.0, 2.6, -DEEP - 0.6], [7.0, 2.6, -DEEP - 0.6], list(vec(0.86, 0.80, 0.74) * 4.6), 0.4, 0])
    points, faces, _ = plate(vec(left, low, -DEEP - deep + 0.12), vec(right - left, 0, 0), vec(0, high - low, 0), 8, 2)
    put(points, facing(points, faces, vec(0, 2, -DEEP - 9)), vec(1, 1, 1), where="Window", glow=1.0)


# ------------------------------------------------------------------ the counter

def bottle(middle, size, color, glow):
    """One of a few shapes, and the light behind it shines through."""
    kind = rng.integers(4)
    r, h = size * (0.038 + 0.014 * rng.random()), size * (0.24 + 0.10 * rng.random())
    if kind == 0:
        profile = [(0.0, 0), (r, 0), (r, h * 0.58), (r * 0.36, h * 0.74), (r * 0.36, h), (0, h)]
    elif kind == 1:
        profile = [(0.0, 0), (r * 0.7, 0), (r * 1.35, h * 0.22), (r * 0.9, h * 0.45), (r * 0.3, h * 0.6), (r * 0.3, h * 0.95), (0, h * 0.95)]
    elif kind == 2:
        profile = [(0.0, 0), (r * 1.1, 0), (r * 1.1, h * 0.45), (r * 0.45, h * 0.52), (r * 0.45, h * 0.66), (0, h * 0.66)]
    else:
        profile = [(0.0, 0), (r * 0.8, 0), (r * 0.8, h * 0.8), (r * 0.3, h * 0.86), (r * 0.3, h * 1.05), (0, h * 1.05)]
    turned(profile, color, middle, 7, pattern=GLASS, gloss=0.9, glow=glow, uv2=(rng.random(), 0.0))
    top = profile[-2]
    turned([(top[0] * 1.15, top[1]), (top[0] * 1.15, top[1] + 0.02 * size), (0, top[1] + 0.022 * size)], "dark", middle, 7)


def counter():
    m = COUNTER
    out, inner, top = COUNTER_OUT, COUNTER_IN, COUNTER_TOP
    turned([(out - 0.26, 0.0), (out - 0.26, 0.13)], "rubber", m, 72)
    turned([(out - 0.26, 0.13), (out - 0.14, 0.15), (out - 0.14, 0.22)], "copper", m, 72)
    turned([(out - 0.14, 0.22), (out - 0.14, 0.45), (out - 0.14, 0.68), (out - 0.14, top - 0.13)], "padded", m, 72, uv2=np.stack([np.tile(np.arange(72) * 0.2618, 4), np.repeat([0.0, 0.25, 0.5, 0.72], 72)], 1))
    turned([(out - 0.14, top - 0.13), (out - 0.10, top - 0.12), (out - 0.10, top - 0.07)], "copper", m, 72)
    turned([(out - 0.03, top - 0.07), (out, top - 0.05), (out, top - 0.012), (out - 0.02, top), (out - 0.28, top), (out - 0.55, top), (inner + 0.02, top), (inner, top - 0.02), (inner, top - 0.07)], "top", m, 72)
    turned([(out - 0.03, top - 0.07), (inner, top - 0.07)], "dark", m, 72, inwards=True)
    turned([(out - 0.035, top - 0.004), (out - 0.045, top + 0.004), (out - 0.055, top - 0.004)], "copper", m, 72)
    turned([(inner + 0.12, 0.0), (inner + 0.12, top - 0.07)], "steel", m, 72, inwards=True)
    for k in range(24):  # ribs
        a = k * TAU / 24
        block(m + vec(np.cos(a) * (out - 0.12), 0.58, np.sin(a) * (out - 0.12)), (0.05, 0.72, 0.045), "copper", -a, cell=0.4)
    solid_can(m, out - 0.02, top)
    # A rail for the feet.
    points = arc(m, out + 0.12, 0, TAU, 0.24, 73)
    pipe(points, 0.024, "copper", 8)
    for k in range(12):
        a = k * TAU / 12 + 0.13
        pipe([m + vec(np.cos(a) * (out - 0.16), 0.20, np.sin(a) * (out - 0.16)), m + vec(np.cos(a) * (out + 0.12), 0.24, np.sin(a) * (out + 0.12))], 0.016, "copper", 6)
    # Light under the edge of the top, and at the floor.
    neon(arc(m, out - 0.075, 0, TAU, top - 0.095, 73), TEAL, 1.0, 0.014, lamp=False)
    rings.append([list(m + vec(0, top - 0.10, 0)), out + 0.02, list(TEAL * 3.6), 0])
    neon(arc(m, out - 0.225, 0, TAU, 0.075, 73), PINK, 1.0, 0.014, lamp=False)
    rings.append([list(m + vec(0, 0.07, 0)), out - 0.16, list(PINK * 1.5), 0])

    # The tower with the bottles goes up to the ceiling.
    turned([(0.62, 0.0), (0.62, 0.62), (0.56, 0.68), (0.56, 3.55), (0.62, 3.62), (0.62, HIGH)], "steel", m, 32, gloss=0.85)
    for k in range(16):
        a = k * TAU / 16
        neon([m + vec(np.cos(a) * 0.575, 0.75, np.sin(a) * 0.575), m + vec(np.cos(a) * 0.575, 3.5, np.sin(a) * 0.575)], [ICE, AMBER][k % 2], 1.0, 0.010, lamp=False)
    solid_can(m, 0.62, HIGH)
    colors = [vec(0.95, 0.38, 0.05), vec(0.10, 0.75, 0.40), vec(0.12, 0.42, 0.95), vec(0.90, 0.10, 0.28), vec(0.72, 0.20, 0.92), vec(0.95, 0.75, 0.15), vec(0.10, 0.80, 0.85), vec(0.80, 0.80, 0.75)]
    for row, y in enumerate((0.72, 1.22, 1.72, 2.22, 2.72)):
        r = 1.02 - 0.05 * row
        turned([(0.56, y - 0.022), (r - 0.012, y - 0.022), (r, y - 0.012), (r, y), (0.56, y)], "top", m, 48, gloss=0.95)
        neon(arc(m, r + 0.004, 0, TAU, y - 0.012, 49), TEAL if row % 2 else ICE, 1.0, 0.007, lamp=False)
        shades.append(["can", list(m + vec(0, y - 0.02, 0)), r, 0.02])
        a = rng.random()
        while a < TAU - 0.05:
            size = 0.9 + 0.45 * rng.random()
            bottle(m + vec(np.cos(a) * (r - 0.13), y, np.sin(a) * (r - 0.13)), size, colors[rng.integers(len(colors))], 0.30 + 0.35 * rng.random())
            if rng.random() < 0.4:
                b = a + 0.07
                bottle(m + vec(np.cos(b) * (r - 0.28), y, np.sin(b) * (r - 0.28)), size * 1.1, colors[rng.integers(len(colors))], 0.25 + 0.3 * rng.random())
            a += (0.115 + 0.12 * rng.random()) / r
    rings.append([list(m + vec(0, 1.9, 0)), 0.85, list(vec(0.80, 0.68, 0.62) * 2.6), 0])
    # The rail that the bartender rides on.
    turned([(1.52, 0.0), (1.52, 0.05), (1.60, 0.05), (1.60, 0.0)], "steel", m, 48)
    turned([(1.80, 0.0), (1.80, 0.05), (1.88, 0.05), (1.88, 0.0)], "steel", m, 48)

    # A roof over all of that, with glasses and lamps under it.
    y = 3.42
    turned([(2.35, y), (2.42, y - 0.06), (3.20, y - 0.06), (3.30, y), (3.30, y + 0.22), (3.22, y + 0.30), (2.42, y + 0.30), (2.35, y + 0.22), (2.35, y)], "dark", m, 64)
    turned([(3.302, y + 0.06), (3.315, y + 0.08), (3.315, y + 0.14), (3.302, y + 0.16)], "copper", m, 64)
    neon(arc(m, 3.335, 0, TAU, y - 0.02, 73), PINK, 1.0, 0.018, lamp=False)
    neon(arc(m, 3.335, 0, TAU, y + 0.24, 73), AMBER, 1.0, 0.014, lamp=False)
    rings.append([list(m + vec(0, y, 0)), 3.42, list(PINK * 5.0 + AMBER * 1.4), 0])
    shades.append(["can", list(m + vec(0, y - 0.06, 0)), 3.25, 0.34])
    for k in range(8):
        a = (k + 0.5) * TAU / 8
        pipe([m + vec(np.cos(a) * 2.8, y + 0.28, np.sin(a) * 2.8), m + vec(np.cos(a) * 2.8, HIGH, np.sin(a) * 2.8)], 0.02, "steel", 6)
    for k in range(10):
        a = (k + 0.5) * TAU / 10
        spot = m + vec(np.cos(a) * 2.72, 0, np.sin(a) * 2.72)
        pipe([spot + vec(0, y - 0.05, 0), spot + vec(0, 2.62, 0)], 0.008, "rubber", 5)
        turned([(0.025, 2.64), (0.035, 2.60), (0.13, 2.45), (0.135, 2.43)], "copper", spot, 14)
        turned([(0.125, 2.43), (0.03, 2.585)], AMBER * 0.8, spot, 14, inwards=True, glow=0.5)
        points, faces = ball(spot + vec(0, 2.47, 0), 0.042, 8, 6)
        put(points, faces, vec(1.0, 0.78, 0.45), glow=1.0, pattern=NEON, gloss=0.0)
    rings.append([list(m + vec(0, 2.42, 0)), 2.72, list(vec(1.0, 0.56, 0.24) * 7.0), 0])
    for k in range(30):
        a = (k + 0.25) * TAU / 30
        for r in (2.52, 3.02):
            spot = m + vec(np.cos(a) * r, y - 0.075, np.sin(a) * r)
            turned([(0.030, 0.0), (0.004, -0.008), (0.004, -0.065), (0.022, -0.085), (0.036, -0.120), (0.032, -0.165)], ICE * 0.5, spot, 7, pattern=GLASS, gloss=0.95, glow=0.12, inwards=True)
    # Things that stand around on the counter.
    for a in np.arange(12) * TAU / 12 + 0.36:
        spot = m + vec(np.cos(a) * 2.44, top, np.sin(a) * 2.44)
        if rng.random() < 0.5:
            turned([(0.05, 0), (0.055, 0.0), (0.055, 0.10), (0.045, 0.10), (0.045, 0.02), (0, 0.02)], "copper", spot, 10)
            for _ in range(5):
                lean = rng.normal(0, 0.02, 2)
                pipe([spot + vec(lean[0] * 0.4, 0.02, lean[1] * 0.4), spot + vec(lean[0] * 2, 0.19, lean[1] * 2)], 0.004, [PINK, TEAL, AMBER][rng.integers(3)] * 0.5, 5)
        else:
            bottle(spot, 1.0, colors[rng.integers(len(colors))], 0.2)
    # Stools. Those at the north side have the best view.
    seats["stools"] = []
    for k in range(12):
        a = (k + 0.5) * TAU / 12
        stool(m + vec(np.cos(a) * 3.78, 0, np.sin(a) * 3.78))
        seats["stools"].append([*map(float, m + vec(np.cos(a) * 3.70, 0.80, np.sin(a) * 3.70)), float(np.arctan2(np.cos(a), np.sin(a)))])


def stool(at, high=0.78, paint="seat"):
    turned([(0.0, 0.028), (0.19, 0.022), (0.215, 0.0)][::-1], "copper", at, 18)
    turned([(0.032, 0.02), (0.032, high - 0.10), (0.10, high - 0.085)], "steel", at, 10)
    pipe(arc(at, 0.155, 0, TAU, 0.30, 17), 0.013, "copper", 6)
    for k in range(3):
        a = k * TAU / 3
        pipe([at + vec(0, 0.30, 0), at + vec(np.cos(a) * 0.155, 0.30, np.sin(a) * 0.155)], 0.010, "copper", 5)
    turned([(0.10, high - 0.085), (0.195, high - 0.085), (0.21, high - 0.06), (0.21, high - 0.02), (0.185, high + 0.01), (0.10, high + 0.018), (0.0, high + 0.012)], paint, at, 20, pattern=PLAIN)
    solid_can(at, 0.21, high)


# ------------------------------------------------------------ booths and tables

def table(at, radius=0.62, high=0.76, glow=TEAL):
    turned([(0.30, 0.0), (0.28, 0.03), (0.07, 0.06), (0.055, high - 0.10), (0.16, high - 0.05)], "steel", at, 18)
    turned([(0.16, high - 0.05), (radius - 0.03, high - 0.05), (radius, high - 0.035), (radius, high - 0.01), (radius - 0.015, high), (radius * 0.6, high), (0.0, high)], "top", at, 40)
    neon(arc(at, radius + 0.004, 0, TAU, high - 0.026, 41), glow, 1.0, 0.008, lamp=False)
    solid_can(at, radius - 0.04, high)


def lamp_above(at, y, color, power, wide=0.24):
    pipe([at + vec(0, HIGH, 0), at + vec(0, y + 0.18, 0)], 0.010, "rubber", 5)
    turned([(0.03, y + 0.20), (0.05, y + 0.15), (wide, y + 0.01), (wide + 0.006, y)], "copper", at, 22)
    turned([(wide - 0.006, y), (0.05, y + 0.135)], color * 0.8, at, 22, inwards=True, glow=0.45)
    points, faces = ball(at + vec(0, y + 0.06, 0), 0.055, 10, 7)
    put(points, faces, unit(color) * 0.5 + 0.6, glow=1.0, pattern=NEON, gloss=0.0)
    lamps.append([list(map(float, at + vec(0, y, 0))), list(map(float, at + vec(0, y, 0))), list(map(float, color * power)), 0.10, 0])


def booths():
    seats["booths"] = []
    for k, m in enumerate(BOOTHS):
        table(m, 0.66, 0.76, [TEAL, PINK, TEAL][k])
        lamp_above(m, 2.05, vec(1.0, 0.55, 0.22), 2.4)
        # A round bench that is open to the west.
        paint = ["seat", "seat2", "seat"][k]
        a, b, n = -0.66 * np.pi, 0.66 * np.pi, 34
        uv = lambda rows: np.stack([np.tile(np.linspace(0, 7.4, n + 1), rows), np.repeat(np.linspace(0, 0.55, rows), n + 1)], 1)
        turned([(1.20, 0.0), (1.20, 0.10)], "rubber", m, n, a, b, inwards=True)
        turned([(1.13, 0.10), (1.13, 0.40), (1.16, 0.455), (1.25, 0.47), (1.45, 0.465), (1.64, 0.455)], paint, m, n, a, b, inwards=True, uv2=uv(6))
        turned([(1.62, 0.455), (1.66, 0.80), (1.74, 1.18), (1.80, 1.235), (1.88, 1.20), (1.90, 1.10)], paint, m, n, a, b, inwards=True, uv2=uv(6))
        turned([(1.90, 0.0), (1.90, 0.6), (1.90, 1.10)], "dark", m, n, a, b)
        for angle in (a, b):  # its ends
            c, s = np.cos(angle), np.sin(angle)
            side = [(1.13, 0.0), (1.13, 0.40), (1.16, 0.455), (1.64, 0.455), (1.66, 0.80), (1.74, 1.18), (1.80, 1.235), (1.88, 1.20), (1.90, 1.10), (1.90, 0.0)]
            points = np.array([m + vec(c * r, y, s * r) for r, y in side])
            faces = np.array([(0, 1, 2), (0, 2, 3), (0, 3, 9), (3, 4, 9), (4, 5, 9), (5, 8, 9), (5, 6, 8), (6, 7, 8)])
            put(points, facing(points, faces, points.mean(0) - np.sign(angle) * vec(-s, 0, c)), "copper", smooth=False)
        for j in range(9):
            angle = a + (b - a) * (j + 0.5) / 9
            solids.append(["box", list(m + vec(np.cos(angle) * 1.52, 0.24, np.sin(angle) * 1.52)), [0.76, 0.48, 0.80], float(-angle)])
            solids.append(["box", list(m + vec(np.cos(angle) * 1.80, 0.62, np.sin(angle) * 1.80)), [0.22, 1.24, 0.92], float(-angle)])
        for angle in np.array([-0.46, -0.16, 0.16, 0.46]) * np.pi:
            seats["booths"].append([*map(float, m + vec(np.cos(angle) * 1.38, 0.47, np.sin(angle) * 1.38)), float(np.arctan2(np.cos(angle), np.sin(angle))), k])
    # Plants between them.
    for z in (-2.75, 2.35):
        at = vec(10.9, 0.0, z)
        block(at + vec(0, 0.36, 0), (1.9, 0.72, 0.42), "dark", solid=True, cell=0.4)
        block(at + vec(0, 0.73, 0), (1.96, 0.05, 0.48), "copper", cell=0.4)
        block(at + vec(0, 0.745, 0), (1.80, 0.03, 0.32), "soil", cell=0.4)
        for x in np.linspace(-0.75, 0.75, 6):
            plant(at + vec(x, 0.75, rng.normal(0, 0.04)), 0.55 + 0.35 * rng.random())


def plant(at, size, color=None):
    """Long leaves that bend over, and something that glows at the end of a few of them."""
    for k in range(9):
        a = k * TAU / 9 + rng.random() * 0.5
        out, up = size * (0.28 + 0.25 * rng.random()), size * (0.75 + 0.45 * rng.random())
        line = np.array([at + vec(np.cos(a) * out * t ** 1.6, up * (t - 0.42 * t ** 3), np.sin(a) * out * t ** 1.6) for t in np.linspace(0, 1, 7)])
        side = vec(-np.sin(a), 0, np.cos(a))
        wide = size * 0.055 * np.sin(np.linspace(0.25, np.pi, 7)) ** 0.8
        points = np.vstack([line - side * wide[:, None], line + vec(0, -0.012, 0), line + side * wide[:, None]])
        faces = np.vstack([grid_faces(7, 3), grid_faces(7, 3)[:, ::-1]])
        put(points, faces, "leaf", color=PAINTS["leaf"][0] * (0.7 + 0.6 * rng.random()), smooth=False)
        if k % 3 == 0:
            points, faces = ball(line[-1], 0.022 * size + 0.008, 7, 5)
            put(points, faces, [PINK, TEAL, VIOLET][k % 9 // 3] * 0.8 + 0.2, glow=0.9, pattern=NEON, uv2=(3.0, rng.random()))


def tables():
    """The high tables at the window, and the one where they play."""
    seats["window"], seats["game"] = [], []
    for at in (vec(-2.6, 0, -7.0), vec(4.9, 0, -7.0)):
        table(at, 0.42, 1.12, VIOLET)
        for a in (0.45, 2.5):
            spot = at + vec(np.cos(a) * 0.78, 0, np.sin(a) * 0.78)
            seats["window"].append([*map(float, spot), float(np.arctan2(np.cos(a), np.sin(a)))])
    table(GAME, 0.60, 0.74, GREEN)
    lamp_above(GAME, 2.25, vec(0.45, 1.0, 0.62), 1.5)
    for x in (-1.0, 1.0):
        at = GAME + vec(x, 0, 0)
        stool(at, 0.50, "seat2")
        seats["game"].append([*map(float, at + vec(0, 0.52, 0)), float(np.arctan2(x, 0.0))])


# ------------------------------------------------------------- stage and dancing

def stage():
    m, r, h = STAGE, STAGE_WIDE, STAGE_HIGH
    turned([(r - 0.06, 0.0), (r - 0.06, h - 0.10)], "dark", m, 56)
    turned([(r, h - 0.10), (r, h - 0.02), (r - 0.03, h)], "copper", m, 56)
    turned([(r - 0.03, h), (r * 0.66, h), (r * 0.33, h), (0, h)], "floor", m, 56, pattern=PLAIN, gloss=0.8)
    neon(arc(m, r - 0.02, 0, TAU, h - 0.14, 57), PINK, 1.0, 0.016, lamp=False)
    rings.append([list(m + vec(0, h - 0.16, 0)), r + 0.05, list(PINK * 2.2), 1])
    solid_can(m, r, h)
    # Steps, so that nobody has to jump. They only count for the feet.
    for k in range(3):
        solids.append(["can", list(map(float, m)), r + 0.12 * (3 - k), h * (k + 1) / 4.0])
    # A wall of light behind the band.
    start, end = np.pi * 0.86, np.pi * 1.66
    n = 40
    high = np.linspace(0.45, 3.4, 9)
    points = np.array([m + vec(np.cos(a) * 2.95, y, np.sin(a) * 2.95) for y in high for a in np.linspace(start, end, n + 1)])
    faces = grid_faces(n + 1, len(high))
    uv = np.stack([np.tile(np.linspace(0, 1, n + 1), len(high)), np.repeat(np.linspace(0, 1, len(high)), n + 1)], 1)
    put(points, facing(points, faces, m)[:, ::-1], vec(0.6, 0.2, 0.9), glow=1.0, pattern=LEVELS, uv2=uv, gloss=0.6)
    for y in (0.38, 3.46):
        pipe(arc(m, 2.95, start, end, y, 40), 0.05, "steel", 8)
    for a in np.linspace(start, end, 6):
        pipe([m + vec(np.cos(a) * 3.0, 0, np.sin(a) * 3.0), m + vec(np.cos(a) * 3.0, 3.5, np.sin(a) * 3.0)], 0.035, "steel", 7)
    for a in np.linspace(start, end, 7)[1:-1:2]:
        lamps.append([list(m + vec(np.cos(a) * 2.6, 1.0, np.sin(a) * 2.6)), list(m + vec(np.cos(a) * 2.6, 3.0, np.sin(a) * 2.6)), list(vec(0.62, 0.20, 1.0) * 2.0), 0.1, 2])
    # Loudspeakers.
    for a, high in ((np.pi * 1.80, 1.35), (np.pi * 0.72, 1.35)):
        at = m + vec(np.cos(a) * 2.3, STAGE_HIGH, np.sin(a) * 2.3)
        turn = np.arctan2(1.0, 0.4)
        block(at + vec(0, high / 2, 0), (0.55, high, 0.50), "dark", turn, solid=True)
        ahead = vec(np.sin(turn), 0, np.cos(turn))
        for y, size in ((0.38, 0.21), (0.92, 0.15), (1.19, 0.06)):
            one, other = vec(np.cos(turn), 0, -np.sin(turn)), vec(0, 1, 0)
            for radius, depth, paint in ((size, 0.253, "copper"), (size * 0.88, 0.256, "rubber"), (size * 0.35, 0.262, "steel")):
                points = np.array([at + vec(0, y, 0) + ahead * depth] + [at + vec(0, y, 0) + ahead * depth + (one * np.cos(t) + other * np.sin(t)) * radius for t in np.arange(16) * TAU / 16])
                faces = np.array([(0, 1 + i, 1 + (i + 1) % 16) for i in range(16)])
                put(points, facing(points, faces, points[0] - ahead), paint, smooth=False)
    # Three spots at the ceiling.
    for k, (x, z, color) in enumerate(((-6.6, -3.2, PINK), (-8.6, -2.4, ICE), (-6.0, -5.4, TEAL))):
        top = vec(x, HIGH - 0.45, z)
        aim = unit(m + vec(0, 0.8, 0) - top)
        pipe([top + vec(0, 0.35, 0), top], 0.03, "dark", 6)
        pipe([top - aim * 0.16, top + aim * 0.10], 0.09, "dark", 12)
        points, faces = ball(top + aim * 0.10, 0.075, 10, 6)
        put(points, faces, unit(color) * 0.7 + 0.5, glow=1.0, pattern=NEON, uv2=(3.0, 0.0))
        seats.setdefault("spots", []).append([list(map(float, top + aim * 0.12)), list(map(float, top + aim * ((top[1] - STAGE_HIGH) / -aim[1]))), list(map(float, color)), k])
        lamps.append([list(top + aim * 0.4), list(top + aim * 0.4), list(color * 7.0), 0.05, 1])
    # The drums.
    at = m + vec(-0.75, h, -0.95)
    for x, z, radius, low, high in ((0.0, 0.55, 0.27, 0.10, 0.58), (-0.42, 0.40, 0.20, 0.45, 0.72), (0.42, 0.40, 0.20, 0.45, 0.72), (0.0, 0.05 + 0.42, 0.15, 0.68, 0.86)):
        spot = at + vec(x, 0, z)
        turned([(radius, low), (radius, high)], "drum", spot, 20)
        turned([(radius + 0.012, high - 0.03), (radius + 0.012, high), (radius * 0.96, high + 0.004)], "steel", spot, 20)
        turned([(radius * 0.96, high + 0.004), (0, high + 0.004)], "skin", spot, 20)
        for k in range(3):
            a = k * TAU / 3 + 0.4
            pipe([spot + vec(np.cos(a) * radius, low + 0.1, np.sin(a) * radius), spot + vec(np.cos(a) * radius * 1.25, 0, np.sin(a) * radius * 1.25)], 0.012, "steel", 5)
    for x, y in ((-0.72, 1.12), (0.72, 1.20)):
        spot = at + vec(x, 0, 0.30)
        pipe([spot, spot + vec(0, y, 0)], 0.012, "steel", 5)
        turned([(0.21, y), (0.04, y + 0.03), (0.0, y + 0.035)], "copper", spot, 20, gloss=0.95)
        turned([(0.21, y), (0.0, y + 0.02)], "copper", spot, 20, inwards=True, gloss=0.95)
    seats["drums"] = [*map(float, at + vec(0, 0.50, -0.10)), 0.0]
    stool(at + vec(0, 0, -0.10), 0.48, "seat2")
    # A keyboard that is bent around whoever plays it.
    at = m + vec(1.05, h, -0.95)
    turn = -0.35
    seats["keys"] = [*map(float, at), turn]
    for r, y, high, paint, a, b in ((0.62, 0.92, 0.10, "dark", 0.12, 0.88),):
        points, faces = lathe_out([(r - 0.17, y), (r + 0.17, y - 0.01), (r + 0.17, y + high), (r - 0.13, y + high * 0.75), (r - 0.17, y + 0.04), (r - 0.17, y)], vec(0, 0, 0), 20, np.pi * a, np.pi * b)
        c, s = np.cos(turn), np.sin(turn)
        spin = np.array([[c, 0, -s], [0, 1, 0], [s, 0, c]])
        put(points @ spin + at, faces, paint)
        for k in range(28):
            t = np.pi * (a + (b - a) * (k + 0.5) / 28)
            spot = vec(np.cos(t) * (r - 0.05), y + high * 0.86, np.sin(t) * (r - 0.05)) @ spin + at
            for p, f in box(spot, (0.10, 0.022, 0.034), -t + turn, 1.0):
                put(p, f, [ICE, VIOLET][k % 5 in (1, 3)] * 0.8 + 0.1, glow=0.55, pattern=NEON, uv2=(4.0, k / 28))
        for t in (0.2, 0.8):
            foot = vec(np.cos(np.pi * t) * r, 0, np.sin(np.pi * t) * r) @ spin + at
            pipe([foot, foot + vec(0, y, 0)], 0.022, "steel", 6)
    seats["horn"] = [*map(float, m + vec(0.9, h, 1.05)), 0.75]

    # Tiles of light to dance on.
    n = 2.0
    flat(DANCE + vec(-n, 0.012, -n), (2 * n, 0, 0), (0, 0, 2 * n), vec(0.5, 0.5, 0.5), 1.0, towards=(0, 1, 0), glow=1.0, pattern=DANCING, gloss=0.9)
    for x, z, w, d in ((0, -n, 2 * n + 0.1, 0.07), (0, n, 2 * n + 0.1, 0.07), (-n, 0, 0.07, 2 * n + 0.1), (n, 0, 0.07, 2 * n + 0.1)):
        block(DANCE + vec(x, 0.012, z), (w, 0.03, d), "copper", cell=0.5)
    lamps.append([list(DANCE + vec(-1.2, 0.05, 0)), list(DANCE + vec(1.2, 0.05, 0)), list(vec(0.7, 0.35, 0.9) * 1.5), 0.4, 2])
    seats["dance"] = [[*map(float, DANCE + vec(x, 0.02, z)), t] for x, z, t in ((-0.7, 0.35, 0.8), (0.85, -0.45, -2.2))]


# --------------------------------------------------------------- along the walls

def board():
    """The frame of the job board. What is on it is up to the game."""
    x, y, z = BOARD
    wide, high = 3.5, 1.95
    flat((x + 0.03, y - high / 2, z - wide / 2), (0, 0, wide), (0, high, 0), "dark", 0.4, towards=(1, 0, 0), gloss=0.3)
    for sign in (-1, 1):
        block((x + 0.05, y + sign * (high / 2 + 0.07), z), (0.22, 0.14, wide + 0.28), "copper", cell=0.35)
        block((x + 0.05, y, z + sign * (wide / 2 + 0.07)), (0.22, high, 0.14), "copper", cell=0.35)
        for other in (-1, 1):
            points, faces = ball(vec(x + 0.17, y + sign * (high / 2 + 0.07), z + other * (wide / 2 + 0.07)), 0.03, 8, 5)
            put(points, faces, "steel")
    for k in (-1, 0, 1):
        at = vec(x + 0.62, y + high / 2 + 0.52, z + k * 1.15)
        pipe([vec(x, y + high / 2 + 0.40, at[2]), vec(x + 0.30, y + high / 2 + 0.60, at[2]), at], 0.016, "steel", 6)
        turned([(0.02, 0.10), (0.05, 0.08), (0.12, 0.0)], "copper", at, 14)
        turned([(0.115, 0.0), (0.04, 0.07)], AMBER * 0.7 + 0.2, at, 14, inwards=True, glow=0.6)
    lamps.append([[x + 0.75, y + 1.35, z - 1.2], [x + 0.75, y + 1.35, z + 1.2], list(vec(1.0, 0.72, 0.42) * 1.8), 0.05, 0])
    lamps.append([[x + 0.30, y, z - 1.3], [x + 0.30, y, z + 1.3], list(vec(0.35, 0.95, 0.65) * 1.1), 0.5, 0])
    block((x + 0.30, 0.42, z), (0.55, 0.84, 2.6), "dark", solid=True, cell=0.4)
    block((x + 0.32, 0.87, z), (0.66, 0.06, 2.7), "copper", cell=0.4)
    seats["board"] = [x + 2.35, 0.0, z]


def machines():
    """Three games, a tank with a piece of a kraken, crates, and a door that nobody can open."""
    for k, (x, color) in enumerate(((-1.7, PINK), (-0.6, TEAL), (0.5, AMBER))):
        z = DEEP - 0.42
        side = [(0.40, 0.0), (0.40, 2.02), (-0.30, 2.02), (-0.36, 1.80), (-0.12, 1.66), (-0.02, 1.12), (-0.42, 0.98), (-0.42, 0.88), (-0.24, 0.80), (-0.24, 0.0)]
        for s in (-1.0, 1.0):
            points = np.array([vec(x + s * 0.36, y, z + d) for d, y in side])
            faces = np.array([(0, 8, 9), (0, 7, 8), (0, 5, 7), (5, 6, 7), (0, 1, 5), (1, 4, 5), (1, 3, 4), (1, 2, 3)])
            put(points, facing(points, faces, points.mean(0) - vec(s, 0, 0)), "dark", color=PAINTS["dark"][0] + unit(color) * 0.05, smooth=False)
        for i in range(1, len(side) - 1):
            (d, y), (e, v) = side[i], side[i + 1]
            screen, marquee = i == 4, i == 2
            corner = vec(x - 0.36, y, z + d)
            flat(corner, (0.72, 0, 0), vec(0, v - y, e - d), "dark" if not screen and not marquee else unit(color) * 0.6 + 0.2, 0.3, towards=(0, 0.3, -1),
                 glow=1.0 if screen or marquee else 0.0, pattern=SCREEN if screen else NEON if marquee else PLAIN, gloss=0.8)
        for j in range(4):
            points, faces = ball(vec(x + 0.02 + j * 0.075, 1.075 - 0.02 * (j % 2), z - 0.17), 0.018, 8, 5)
            put(points, faces, [PINK, AMBER, GREEN, ICE][j], glow=0.7, pattern=NEON)
        pipe([vec(x - 0.18, 1.04, z - 0.22), vec(x - 0.18, 1.16, z - 0.24)], 0.010, "steel", 6)
        points, faces = ball(vec(x - 0.18, 1.18, z - 0.24), 0.028, 9, 6)
        put(points, faces, "drum")
        solids.append(["box", [x, 1.0, z], [0.74, 2.0, 0.82], 0.0])
        lamps.append([[x, 1.40, z - 0.55], [x, 1.40, z - 0.55], list(unit(color) * 0.75), 0.15, 0])
    # The tank.
    at = vec(10.6, 0, -8.1)
    turned([(0.62, 0.0), (0.62, 0.30), (0.56, 0.36)], "copper", at, 28)
    turned([(0.52, 0.36), (0.52, 1.0), (0.52, 1.8), (0.52, 2.5)], GREEN * 0.55, at, 28, glow=0.6, pattern=TANK, gloss=0.95, where="Tank", uv2=np.stack([np.tile(np.arange(28) / 28.0, 4), np.repeat([0.36, 1.0, 1.8, 2.5], 28)], 1))
    turned([(0.56, 2.5), (0.62, 2.56), (0.62, 2.80), (0.40, 2.92), (0.0, 2.95)], "copper", at, 28)
    curl = [at + vec(np.cos(t * 5.2) * (0.30 - 0.20 * t), 0.42 + 1.75 * t, np.sin(t * 5.2) * (0.30 - 0.20 * t)) for t in np.linspace(0, 1, 34)]
    points, faces = tube(curl, 0.105 * (1.0 - np.linspace(0, 1, 34)) ** 0.7 + 0.012, 10)
    put(points, faces, vec(0.50, 0.16, 0.42), glow=0.0, gloss=0.5)
    for i in range(3, 30, 2):
        points, faces = ball(curl[i] + unit(at + vec(0, curl[i][1], 0) - curl[i]) * 0.10 * (1.0 - i / 34) ** 0.7, 0.026 * (1.0 - i / 40), 7, 5)
        put(points, faces, vec(0.85, 0.60, 0.62))
    lamps.append([list(at + vec(0, 0.7, 0)), list(at + vec(0, 2.2, 0)), list(GREEN * 1.5), 0.45, 0])
    solid_can(at, 0.62, 2.9)
    # Crates by the door.
    for x, y, z, size, turn in ((-9.9, 0.35, 8.1, 0.70, 0.1), (-10.75, 0.35, 7.8, 0.70, -0.25), (-10.3, 1.0, 8.0, 0.60, 0.35), (-10.9, 0.28, 6.95, 0.56, 0.5)):
        block((x, y, z), (size, size, size), "wall", turn, 0.35, solid=True, pattern=PLAIN, gloss=0.3)
        for a in (-1, 1):
            for b in (-1, 1):
                block(vec(x, y, z) + vec(np.cos(turn) * a + np.sin(turn) * b, 0, -np.sin(turn) * a + np.cos(turn) * b) * size * 0.5, (0.05, size + 0.02, 0.05), "copper", turn, 1.0)
        block((x, y + size * 0.5, z), (size * 0.5, 0.012, size * 0.18), AMBER * 0.35, turn, 1.0)
    # Plants on both sides of the bathroom.
    for x in (8.2, 10.7):
        at = vec(x, 0, DEEP - 0.55)
        turned([(0.16, 0.0), (0.24, 0.42), (0.25, 0.45), (0.21, 0.45), (0.20, 0.38), (0.0, 0.38)], "copper", at, 18)
        plant(at + vec(0, 0.38, 0), 1.25)
        solid_can(at, 0.25, 0.8)


def sign(lines, color, middle, right, size, power, radius=0.016):
    """Neon tubes that show something. `lines` are in two dimensions, one for each tube."""
    right = np.asarray(right, float)
    for line in lines:
        points = [middle + right * x * size + vec(0, y * size, 0) for x, y in line]
        neon(points, color, 1.0, radius, lamp=False)
        for end in (points[0], points[-1]):
            put(*ball(end, radius * 1.6, 7, 5), "dark")
    if power:
        lamps.append([list(map(float, middle)), list(map(float, middle)), list(map(float, np.asarray(color) * power)), 0.25 * size, 0])


def loop(x, y, rx, ry, lean=0.0, start=0.0, end=TAU, count=30):
    a = np.linspace(start, end, count)
    u, v = np.cos(a) * rx, np.sin(a) * ry
    return [(x + p * np.cos(lean) - q * np.sin(lean), y + p * np.sin(lean) + q * np.cos(lean)) for p, q in zip(u, v)]


def decoration():
    """Signs of light, and pictures of places that are worth a visit."""
    out = 0.09
    east, west, south = vec(WIDE - out, 2.75, 0), vec(-WIDE + out, 2.75, 0), vec(0, 2.75, DEEP - out)
    # A planet with a ring, a glass with something in it, a rocket, and a face that is not from here.
    sign([loop(0, 0, 0.5, 0.5)], AMBER, east + vec(0, 0.1, 3.0), (0, 0, 1), 1.0, 0.8)
    sign([loop(0, 0, 0.92, 0.22, 0.32, 0.62 * np.pi, 2.38 * np.pi)], PINK, east + vec(-0.03, 0.1, 3.0), (0, 0, 1), 1.0, 0.8)
    glass = [(-0.42, 0.55), (0.0, 0.0), (0.42, 0.55), (-0.42, 0.55)]
    sign([glass, [(0.0, 0.0), (0.0, -0.45)], [(-0.24, -0.45), (0.24, -0.45)]], TEAL, west + vec(0, 0.05, 0.15), (0, 0, -1), 1.15, 0.9)
    sign([loop(-0.05, 0.36, 0.07, 0.07, count=14), [(-0.02, 0.30), (0.34, 0.86)]], PINK, west + vec(0.03, 0.05, 0.15), (0, 0, -1), 1.15, 0.0)
    rocket = [(-0.16, -0.40), (-0.20, 0.05), (-0.13, 0.38), (0.0, 0.62), (0.13, 0.38), (0.20, 0.05), (0.16, -0.40), (-0.16, -0.40)]
    sign([rocket, loop(0, 0.12, 0.075, 0.075, count=14), [(-0.18, -0.10), (-0.38, -0.36), (-0.36, -0.55), (-0.16, -0.40)], [(0.18, -0.10), (0.38, -0.36), (0.36, -0.55), (0.16, -0.40)]], ICE, east + vec(0, 0.15, -6.0), (0, 0, 1), 1.1, 0.8)
    sign([[(-0.09, -0.47), (0.0, -0.85), (0.09, -0.47)]], AMBER, east + vec(-0.02, 0.15, -6.0), (0, 0, 1), 1.1, 0.0)
    face = [(0.0, -0.50), (-0.20, -0.36), (-0.36, -0.05), (-0.38, 0.22), (-0.24, 0.44), (0.0, 0.52), (0.24, 0.44), (0.38, 0.22), (0.36, -0.05), (0.20, -0.36), (0.0, -0.50)]
    sign([face, loop(-0.17, 0.05, 0.13, 0.075, -0.5, count=18), loop(0.17, 0.05, 0.13, 0.075, 0.5, count=18), [(-0.07, -0.28), (0.07, -0.28)]], GREEN, south + vec(4.2, 0.12, 0), (-1, 0, 0), 1.15, 0.9)
    for number, (middle, right, inwards) in enumerate(((east + vec(0, -0.15, -3.0), (0, 0, 1), (-1, 0, 0)), (east + vec(0, -0.15, 0.0), (0, 0, 1), (-1, 0, 0)), (east + vec(0, -0.15, 6.0), (0, 0, 1), (-1, 0, 0)),
                                                       (south + vec(2.35, -0.15, 0), (-1, 0, 0), (0, 0, -1)), (south + vec(6.6, -0.15, 0), (-1, 0, 0), (0, 0, -1)), (vec(-10.2, 2.6, -DEEP + out), (1, 0, 0), (0, 0, 1)))):
        right, inwards = vec(*right), vec(*inwards)
        wide, high = 1.25, 1.75
        corner = middle - right * wide / 2 - vec(0, high / 2, 0)
        points, faces, uv = plate(corner, right * wide, vec(0, high, 0), 3, 4)
        put(points, facing(points, faces, corner - inwards * 5.0), vec(1, 1, 1), glow=0.55, pattern=POSTER, gloss=0.75, uv2=uv / vec(wide, high) + vec(number * 2.0, 0))
        for along, w, h in ((vec(0, high / 2, 0), wide + 0.12, 0.06), (vec(0, -high / 2, 0), wide + 0.12, 0.06), (right * wide / 2, 0.06, high), (-right * wide / 2, 0.06, high)):
            block(middle + along, np.abs(right) * w + vec(0, h, 0) + np.abs(inwards) * 0.07, "copper", cell=0.5)


# ----------------------------------------------------------------- the bathroom

# Flat shapes for the signs, as lists of outlines. An outline gets filled from its middle, so every one of
# its corners has to be visible from there.

def disc2(x, y, r, n=22):
    return oval2(x, y, r, r, 0.0, n)


def oval2(x, y, rx, ry, lean=0.0, n=22):
    a = np.arange(n) * TAU / n
    u, v = np.cos(a) * rx, np.sin(a) * ry
    return [np.stack([x + u * np.cos(lean) - v * np.sin(lean), y + u * np.sin(lean) + v * np.cos(lean)], 1)]


def poly2(*points):
    return [np.array(points, float)]


def line2(width, *points):
    """A line with round ends, as one shape for every piece of it."""
    shapes = []
    for (x, y), (u, v) in zip(points[:-1], points[1:]):
        way = unit(vec(u - x, v - y)) * width / 2
        a = np.arctan2(way[1], way[0])
        shapes.append(np.array([(u + np.cos(a + s) * width / 2, v + np.sin(a + s) * width / 2) for s in np.linspace(-np.pi / 2, np.pi / 2, 7)]
                               + [(x - np.cos(a + s) * width / 2, y - np.sin(a + s) * width / 2) for s in np.linspace(-np.pi / 2, np.pi / 2, 7)]))
    return shapes


def lens2(x, y, rx, ry, n=12):
    a = np.linspace(-1, 1, n)
    return [np.array([(x + rx * s, y + ry * (1 - s * s)) for s in a] + [(x - rx * s, y - ry * (1 - s * s)) for s in a[1:-1]])]


def both2(shape, *arguments):
    """The same on the left and on the right."""
    shapes = shape(*arguments)
    return shapes + [points * vec(-1, 1) for points in shapes]


def visitors():
    """Fourteen pictures of those who may use this door. None of them has two arms, two legs and a head on
    top. Each is (name, shapes, what is cut out of them, what is on top of that again), one unit wide."""
    spiral = [(0.08 + np.cos(a) * r, -0.02 + np.sin(a) * r) for a, r in zip(np.linspace(0, 4.4 * np.pi, 34), np.linspace(0.205, 0.02, 34))]
    star = [(np.sin(k * np.pi / 5) * (0.43 if k % 2 == 0 else 0.19), np.cos(k * np.pi / 5) * (0.43 if k % 2 == 0 else 0.19) - 0.02) for k in range(10)]
    worm = [(-0.32, -0.33), (-0.14, -0.35), (0.04, -0.31), (0.12, -0.20), (0.06, -0.08), (-0.07, 0.00), (-0.12, 0.11), (-0.04, 0.21), (0.10, 0.25)]
    return [
        ("octopus", oval2(0, 0.15, 0.25, 0.24) + sum((line2(0.066, (x * 0.9, 0.02), (x * 1.25, -0.14), (x * 1.65, -0.28), (x * 1.65 + (0.07 if x >= 0 else -0.07), -0.37)) for x in (-0.21, -0.105, 0.0, 0.105, 0.21)), []),
         both2(oval2, 0.09, 0.13, 0.042, 0.062), []),
        ("tripod", disc2(0, 0.18, 0.215) + line2(0.06, (0, 0.0), (0, -0.36)) + both2(line2, 0.06, (0.09, 0.02), (0.20, -0.18), (0.27, -0.36)) + disc2(0, -0.37, 0.052) + both2(disc2, 0.28, -0.37, 0.052),
         disc2(0, 0.19, 0.140), disc2(0.02, 0.18, 0.078)),
        ("jellyfish", [np.array([(np.cos(a) * 0.31, 0.06 + np.sin(a) * 0.33) for a in np.linspace(0, np.pi, 24)])] + sum((disc2(x, 0.06, 0.062) for x in (-0.248, -0.124, 0.0, 0.124, 0.248)), [])
         + sum((line2(0.034, (x, 0.02), (x + 0.045, -0.10), (x - 0.035, -0.22), (x + 0.035, -0.38)) for x in (-0.20, -0.07, 0.06, 0.19)), []),
         sum((disc2(x, y, 0.034) for x, y in ((-0.10, 0.18), (0.10, 0.18), (0.0, 0.25))), []), []),
        ("mushroom", [np.array([(np.cos(a) * 0.37, 0.04 + np.sin(a) * 0.35) for a in np.linspace(0, np.pi, 24)])] + poly2((-0.10, 0.05), (0.10, 0.05), (0.15, -0.38), (-0.15, -0.38)),
         disc2(-0.18, 0.15, 0.052) + disc2(0.03, 0.25, 0.066) + disc2(0.21, 0.12, 0.045) + both2(oval2, 0.052, -0.11, 0.024, 0.046), []),
        ("crystal", poly2((0, 0.42), (0.13, 0.17), (0.10, -0.37), (-0.10, -0.37), (-0.13, 0.17)) + poly2((-0.29, 0.20), (-0.19, 0.03), (-0.13, -0.37), (-0.31, -0.37), (-0.39, 0.0)) + poly2((0.28, 0.07), (0.38, -0.09), (0.33, -0.37), (0.13, -0.37), (0.18, -0.05)),
         line2(0.014, (0, 0.40), (0.03, 0.12), (0.02, -0.36)) + line2(0.014, (-0.29, 0.18), (-0.26, -0.04), (-0.23, -0.36)) + lens2(0, 0.06, 0.088, 0.050), disc2(0, 0.06, 0.028)),
        ("snail", disc2(0.08, -0.02, 0.26) + line2(0.12, (-0.31, -0.31), (0.36, -0.31)) + line2(0.12, (-0.27, -0.29), (-0.31, -0.06)) + line2(0.034, (-0.32, -0.04), (-0.39, 0.20)) + line2(0.034, (-0.29, -0.04), (-0.22, 0.22)) + disc2(-0.39, 0.22, 0.046) + disc2(-0.22, 0.24, 0.046),
         line2(0.026, *spiral), []),
        ("bug", disc2(0, 0.27, 0.105) + oval2(0, 0.10, 0.13, 0.12) + oval2(0, -0.17, 0.17, 0.23) + both2(line2, 0.026, (0.04, 0.34), (0.10, 0.42), (0.19, 0.43)) + both2(line2, 0.036, (0.10, 0.13), (0.28, 0.23), (0.37, 0.12)) + both2(line2, 0.036, (0.12, 0.05), (0.32, 0.02), (0.40, -0.12)) + both2(line2, 0.036, (0.13, -0.08), (0.30, -0.20), (0.33, -0.38)),
         line2(0.022, (0, 0.02), (0, -0.38)) + both2(disc2, 0.085, -0.10, 0.032) + both2(disc2, 0.080, -0.24, 0.028), []),
        ("winged eye", lens2(0, 0.06, 0.22, 0.17) + both2(poly2, (0.15, 0.06), (0.24, 0.27), (0.43, 0.27), (0.38, 0.13), (0.43, 0.02), (0.31, 0.02), (0.26, -0.10), (0.16, -0.01)) + line2(0.036, (0, -0.10), (0.06, -0.20), (-0.04, -0.29), (0.04, -0.40)),
         disc2(0, 0.06, 0.108), disc2(0, 0.06, 0.058)),
        ("cloud", disc2(-0.21, 0.07, 0.145) + disc2(0.0, 0.18, 0.20) + disc2(0.21, 0.08, 0.155) + line2(0.17, (-0.22, 0.0), (0.24, 0.0)) + line2(0.050, (0.02, -0.13), (-0.08, -0.25), (0.04, -0.25), (-0.06, -0.40)) + line2(0.034, (0.22, -0.13), (0.18, -0.26)) + line2(0.034, (-0.20, -0.13), (-0.24, -0.26)),
         oval2(-0.13, 0.07, 0.028, 0.046) + oval2(0.0, 0.14, 0.028, 0.046) + oval2(0.13, 0.07, 0.028, 0.046), []),
        ("crab", oval2(0, -0.08, 0.25, 0.155) + both2(line2, 0.034, (0.08, 0.04), (0.10, 0.19)) + both2(disc2, 0.10, 0.21, 0.048) + both2(line2, 0.050, (0.22, -0.03), (0.34, 0.08)) + both2(disc2, 0.335, 0.19, 0.105)
         + both2(line2, 0.034, (0.20, -0.13), (0.34, -0.16), (0.40, -0.28)) + both2(line2, 0.034, (0.16, -0.18), (0.27, -0.26), (0.30, -0.38)) + both2(line2, 0.034, (0.08, -0.21), (0.14, -0.31), (0.13, -0.41)),
         both2(poly2, (0.335, 0.18), (0.39, 0.34), (0.26, 0.34)) + line2(0.020, (-0.08, -0.09), (0, -0.12), (0.08, -0.09)), []),
        ("worm", line2(0.17, *worm) + disc2(0.19, 0.25, 0.155),
         disc2(0.20, 0.25, 0.108) + line2(0.018, (-0.20, -0.27), (-0.20, -0.42)) + line2(0.018, (0.03, -0.24), (0.10, -0.38)) + line2(0.018, (0.0, -0.13), (0.13, -0.02)) + line2(0.018, (-0.20, 0.03), (-0.03, 0.07)),
         [np.array([(0.20 + np.cos(a - 0.26) * 0.110, 0.25 + np.sin(a - 0.26) * 0.110), (0.20 + np.cos(a + 0.26) * 0.110, 0.25 + np.sin(a + 0.26) * 0.110), (0.20 + np.cos(a) * 0.046, 0.25 + np.sin(a) * 0.046)]) for a in np.arange(8) * TAU / 8]),
        ("starfish", [np.array(star)] + sum((disc2(np.sin(k * TAU / 5) * 0.40, np.cos(k * TAU / 5) * 0.40 - 0.02, 0.040, 12) for k in range(5)), []),
         disc2(0, -0.02, 0.105) + sum((disc2(np.sin(k * TAU / 5) * 0.23, np.cos(k * TAU / 5) * 0.23 - 0.02, 0.024, 10) for k in range(5)), []), disc2(0, -0.02, 0.054)),
        ("snapping plant", poly2((-0.14, -0.22), (0.14, -0.22), (0.10, -0.42), (-0.10, -0.42)) + line2(0.052, (-0.16, -0.21), (0.16, -0.21)) + line2(0.046, (0, -0.21), (-0.05, -0.08), (0.0, 0.05)) + oval2(-0.17, -0.07, 0.12, 0.045, 0.5) + oval2(0.12, -0.05, 0.12, 0.045, -0.5) + disc2(0.01, 0.22, 0.20),
         poly2((-0.02, 0.21), (0.27, 0.36), (0.27, 0.06)) + disc2(-0.03, 0.325, 0.030),
         [np.array([(x, y), (x + 0.050, y + 0.026 * s), (x + 0.028, y - 0.050 * s)]) for s in (1.0, -1.0) for x, y in ((0.055, 0.21 + 0.039 * s), (0.110, 0.21 + 0.067 * s))]),
        ("brain in a jar", line2(0.034, (-0.25, -0.31), (-0.25, 0.22), (-0.18, 0.28), (0.18, 0.28), (0.25, 0.22), (0.25, -0.31), (-0.25, -0.31)) + poly2((-0.19, 0.30), (0.19, 0.30), (0.19, 0.40), (-0.19, 0.40)) + poly2((-0.31, -0.42), (0.31, -0.42), (0.27, -0.32), (-0.27, -0.32))
         + disc2(-0.09, 0.05, 0.095) + disc2(0.08, 0.06, 0.10) + disc2(-0.01, 0.11, 0.10) + disc2(-0.12, -0.03, 0.07) + disc2(0.12, -0.03, 0.075) + disc2(0.0, -0.04, 0.10) + line2(0.034, (0.0, -0.12), (0.03, -0.19), (-0.02, -0.26)) + disc2(-0.17, -0.17, 0.020, 10) + disc2(0.17, -0.15, 0.026, 10) + disc2(0.14, -0.24, 0.015, 10),
         line2(0.018, (-0.14, 0.08), (-0.07, 0.02), (-0.01, 0.09), (0.06, 0.02), (0.13, 0.08)) + line2(0.018, (-0.12, -0.05), (-0.04, -0.02), (0.03, -0.07), (0.11, -0.03)), []),
    ]


def bathroom():
    """The door to a room that every species needs, with a sign for each of them. The place in the middle of
    the right side is taken by the handle."""
    at = BATHROOM
    wide, high = 1.32, 2.34
    block(at + vec(0, high / 2 + 0.03, -0.03), (wide + 0.22, high + 0.18, 0.10), "dark", cell=0.4)
    block(at + vec(0, high / 2, -0.06), (wide, high, 0.08), "steel", cell=0.33)
    front = DEEP - 0.10
    tints = [TEAL, PINK, AMBER, GREEN, VIOLET * 1.2 + 0.12, ICE]
    black = PAINTS["dark"][0] * 0.5
    pictures = visitors()
    spots = [(column, row) for row in range(5) for column in range(3) if (column, row) != (2, 2)]
    assert len(pictures) == len(spots) == 14
    side = 0.375
    edge = (side + 0.02) / 2 - 0.016
    frame = line2(0.022, *[(x * edge / side, y * (edge + 0.007) / side) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1), (-1, -1))])
    for number, ((_, shapes, holes, details), (column, row)) in enumerate(zip(pictures, spots)):
        # Whoever looks at the door has -X on the right.
        middle = vec(at[0] + 0.418 * (1 - column), 2.09 - 0.448 * row, 0)
        tint = tints[(number * 5 + row) % len(tints)]
        light = tint * 0.95 + 0.10
        block(middle + vec(0, 0, front - 0.006), (side + 0.02, side + 0.035, 0.012), black, cell=0.5, pattern=PLAIN, gloss=0.0)
        # One in front of the other, in millimeters. What is cut out has the same color as the plate.
        for layer, color, outlines in ((13.5, tint * 0.85, frame), (14.5, light, shapes), (17.5, black, holes), (20.5, light, details)):
            for outline in outlines:
                corners = np.vstack([outline, outline.mean(0)])
                points = np.stack([middle[0] - corners[:, 0] * side, middle[1] + corners[:, 1] * side, np.full(len(corners), front - layer / 1000)], 1)
                fan = np.array([(i, (i + 1) % len(outline), len(outline)) for i in range(len(outline))])
                put(points, facing(points, fan, vec(at[0], 1.2, DEEP + 5)), color, glow=0.0 if color is black else 1.0, pattern=PLAIN, gloss=0.0, smooth=False)
    # The handle.
    hand = at + vec(-0.418, 1.194, 0)
    block(hand + vec(0, 0, -0.106), (0.16, 0.36, 0.014), "copper", cell=0.4)
    pipe([hand + vec(0, -0.13, -0.11), hand + vec(0, -0.12, -0.17), hand + vec(0, 0.12, -0.17), hand + vec(0, 0.13, -0.11)], 0.016, "steel", 8)
    # A lamp above it.
    block(at + vec(0, high + 0.24, -0.14), (0.9, 0.05, 0.20), "copper", cell=0.4)
    block(at + vec(0, high + 0.21, -0.14), (0.82, 0.02, 0.14), vec(1.0, 0.92, 0.80), glow=0.8, cell=0.4)
    soft.append([[at[0] - 0.4, high + 0.16, DEEP - 0.22], [at[0] + 0.4, high + 0.16, DEEP - 0.22], list(vec(1.0, 0.86, 0.68) * 0.8), 0.1, 0])


# --------------------------------------------------------------- the docking bay

def on_ship(x, y, z):
    """Where a point of our ship is in the room. This is how Godot turns things as well."""
    c, s = np.cos(SHIP_TURN), np.sin(SHIP_TURN)
    return SHIP + vec(x * c + z * s, y, z * c - x * s)


def bay():
    """What stands around our ship behind the window. The walls, the platform and the doors are those of the
    dock, see SpaceBar. This is what has to be there for a ship that is looked after."""
    m, top = PAD, PAD[1]
    on = dict(where="Bay", pattern=PLAIN)
    yellow, blue = vec(0.72, 0.38, 0.04), vec(0.05, 0.22, 0.42)
    # Lights and a railing around the platform.
    r = 23.4
    for k in range(32):
        a = k * TAU / 32
        points, faces = ball(m + vec(np.cos(a) * r, 0.10, np.sin(a) * r), (0.24, 0.16, 0.24), 8, 5)
        put(points, faces, [ICE, AMBER][k % 2] * 0.9 + 0.1, where="Bay", glow=1.0, pattern=NEON, uv2=(3.0, k / 32))
    for a, b in ((0.10, 1.38), (1.76, 3.04), (3.24, 4.10), (5.30, 6.18)):
        rail = arc(m, r + 0.4, a, b, 0, 40)
        for y in (0.6, 1.15):
            pipe([p + vec(0, y + top, 0) for p in rail], 0.045, "steel", 5, **on)
        for p in rail[::5]:
            pipe([p + vec(0, top, 0), p + vec(0, top + 1.18, 0)], 0.05, "steel", 5, **on)
    # The arms that hold the ship.
    for side in (-1, 1):
        for z, high in ((-7.5, -1.30), (7.0, -1.90)):
            foot = on_ship(side * 5.0, 0, z) * vec(1, 0, 1) + vec(0, top, 0)
            block(foot + vec(0, 0.3, 0), (2.4, 0.6, 2.4), "dark", SHIP_TURN, 1.2, **on)
            pipe([foot + vec(0, 0.5, 0), on_ship(side * 4.6, high - 1.5, z), on_ship(side * 1.8, high - 0.35, z)], [0.50, 0.42, 0.30], yellow, 10, **on)
            block(on_ship(side * 1.75, high - 0.175, z), (1.5, 0.35, 1.7), "steel", SHIP_TURN, 1.0, **on)
    # A crane that reaches over everything. Its trolley is a part that moves.
    beam = BEAM[1]
    for side in (-1, 1):
        x = m[0] + side * 26.5
        block((x, beam - 18.0, BEAM[2]), (2.6, 39.0, 2.6), "steel", cell=4.0, **on)
        for y in np.arange(-33.0, 1.0, 5.0):
            block((x, beam + y, BEAM[2]), (2.9, 0.7, 2.9), yellow if int(y) % 2 else "dark", cell=3.0, **on)
        for z in (-1.0, 1.0):
            pipe([vec(x, beam - 9.0, BEAM[2] + z), vec(x - side * 7.5, beam - 0.8, BEAM[2] + z)], 0.30, "steel", 7, **on)
    for z in (-1.35, 1.35):
        block((m[0], beam, BEAM[2] + z), (53.0, 1.5, 0.45), yellow * 0.9, cell=4.0, **on)
        for k in range(26):
            block((m[0] - 26.0 + k * 2.08, beam, BEAM[2] + z * 1.02), (0.18, 1.7, 0.50), "dark", cell=2.0, **on)
    for x in np.linspace(-21, 21, 6):
        block((m[0] + x, beam - 0.85, BEAM[2]), (3.0, 0.22, 1.3), vec(1.0, 0.93, 0.80), glow=1.0, where="Bay", pattern=NEON, cell=2.0)
    block((0, 0.95, 0), (3.2, 0.7, 3.1), "dark", cell=1.5, where="Trolley", pattern=PLAIN)
    block((0, 1.5, 0), (2.2, 0.5, 2.2), yellow, cell=1.5, where="Trolley", pattern=PLAIN)
    for x, z in ((-0.7, -0.5), (0.7, -0.5), (-0.7, 0.5), (0.7, 0.5)):
        pipe([vec(x, 0.3, z), vec(x * 0.6, -2.9, z * 0.6)], 0.035, "rubber", 5, where="Trolley")
    block((0, -3.2, 0), (1.5, 0.7, 1.1), yellow, cell=1.5, where="Trolley", pattern=PLAIN)
    pipe([vec(0, -3.5, 0), vec(0, -4.1, 0), vec(0.45, -4.6, 0), vec(0.05, -5.1, 0), vec(-0.45, -4.7, 0)], [0.16, 0.16, 0.15, 0.12, 0.05], "steel", 8, where="Trolley")
    points, faces = ball(vec(0, -3.2, 0.62), 0.14, 8, 5)
    put(points, faces, vec(1.0, 0.25, 0.10), where="Trolley", glow=1.0, pattern=NEON, uv2=(3.0, 0.3))
    # The way on board: a covered bridge from a tower to the starboard side.
    door = on_ship(4.05, -0.3, -1.9)
    out = on_ship(1, 0, 0) - on_ship(0, 0, 0)
    a, b = door + out * 23.0, door + out * 1.9
    way, side = -out, vec(-out[2], 0, out[0])
    turn = float(np.arctan2(-way[2], way[0]))
    long_ = float(np.linalg.norm(b - a))
    block((a + b) / 2, (long_, 2.9, 3.0), "steel", turn, 2.0, **on)
    for s in (-1, 1):
        block((a + b) / 2 + side * 1.52 * s + vec(0, 0.35, 0), (long_ - 2.5, 0.75, 0.06), vec(1.0, 0.86, 0.60), turn, 2.0, where="Bay", glow=0.85, pattern=PLAIN)
        block((a + b) / 2 + side * 1.55 * s + vec(0, -1.25, 0), (long_, 0.35, 0.10), yellow, turn, 2.0, **on)
        for t_ in np.linspace(0.1, 0.9, 7):
            block(a + (b - a) * t_ + side * 1.56 * s, (0.30, 2.9, 0.14), "dark", turn, 2.0, **on)
    for k in range(5):
        block(b + way * (0.2 + 0.40 * k), (0.26, 3.2 - 0.16 * (k % 2), 3.3 - 0.16 * (k % 2)), "rubber", turn, 2.0, **on)
    foot = a + out * 2.4
    block(foot * vec(1, 0, 1) + vec(0, SHIP[1] - 9.0, 0), (5.6, 28.0, 5.6), "steel", turn, 4.0, **on)
    for y in (-16.0, -9.0, 2.6, 4.8):
        block(foot + vec(0, y, 0), (5.8, 0.5, 5.8), yellow if y == 2.6 else "dark", turn, 3.0, **on)
    for y in (-12.5, -5.5, 3.7):
        block(foot + vec(0, y, 0), (5.7, 0.9, 5.7), vec(1.0, 0.86, 0.60), turn, 3.0, where="Bay", glow=0.75, pattern=PLAIN)
    # Fuel: tanks, a pump, and hoses that hang between it and the engine on the port side.
    for k, (x, z) in enumerate(((18.2, -6.2), (19.9, -3.0), (18.0, 0.2))):
        at = m + vec(x, 0, z)
        turned([(0.0, 0.2), (1.15, 0.25), (1.30, 0.7), (1.30, 3.6), (1.0, 4.2), (0.35, 4.45), (0.0, 4.5)], [blue, "white", blue][k], at, 18, **on)
        turned([(1.33, 1.6), (1.34, 1.7), (1.34, 2.1), (1.33, 2.2)], yellow, at, 18, **on)
    pump = m + vec(14.6, 0, 2.6)
    block(pump + vec(0, 1.0, 0), (1.6, 2.0, 2.4), "dark", SHIP_TURN, 1.0, **on)
    block(pump + unit(out) * -0.82 + vec(0, 1.45, 0), (0.06, 0.45, 1.5), GREEN * 0.8, SHIP_TURN, 1.0, glow=0.9, where="Bay", pattern=NEON)
    for k, z in enumerate((4.0, 6.4, 9.0)):
        skin, away = on_ship(-7.86, -0.6, z), -0.7 * out + vec(0, -0.7, 0)
        pipe([skin - away * 0.1, skin + away * 0.45], 0.24, "steel", 10, **on)
        pipe([skin + away * 0.30, skin + away * 0.40], 0.32, yellow, 10, **on)
        start, end = pump + out * 0.7 + vec(0, 1.5, 0) + side * 0.75 * (k - 1), skin + away * 0.4
        pipe([(1 - s) ** 3 * start + 3 * s * (1 - s) ** 2 * (start + out * 2.6 + vec(0, -0.6, 0)) + 3 * s * s * (1 - s) * (end + away * 3.2) + s ** 3 * end for s in np.linspace(0, 1, 16)], 0.13, [yellow, "rubber", blue][k], 7, **on)
    # Cargo that somebody still has to carry on board.
    for x, y, z, w, h, d, turn, color in ((-18.6, 0, -3.5, 5.0, 2.4, 2.4, 1.35, yellow), (-18.4, 2.4, -3.7, 5.0, 2.4, 2.4, 1.42, blue), (-16.8, 0, -10.6, 5.0, 2.4, 2.4, 0.9, vec(0.42, 0.10, 0.07)), (14.4, 0, 12.2, 2.0, 1.7, 2.0, 0.5, "white"), (16.8, 0, 9.4, 2.0, 1.7, 2.0, 0.1, yellow), (14.6, 1.7, 12.1, 1.5, 1.3, 1.5, 0.9, "steel")):
        at = m + vec(x, y + h / 2, z)
        block(at, (w, h, d), color, turn, 1.0, **on)
        for s in (-1, 1):
            block(at + vec(np.cos(turn) * s * w * 0.5, 0, -np.sin(turn) * s * w * 0.5), (0.16, h + 0.05, d + 0.08), "dark", turn, 1.0, **on)
        for t_ in np.linspace(-0.3, 0.3, 4):
            block(at + vec(np.cos(turn) * t_ * w, 0, -np.sin(turn) * t_ * w), (0.12, h * 0.86, d + 0.06), "dark" if w > 4 else "steel", turn, 1.0, **on)
    # A small robot that welds. The game moves a few of them.
    for middle, size, paint in ((vec(0, 0, 0), (0.50, 0.44, 0.60), yellow), (vec(0, 0.02, -0.38), (0.36, 0.30, 0.30), "dark")):
        points, faces = ball(middle, size, 14, 9)
        put(points, faces, paint, where="Welder", pattern=PLAIN)
    points, faces = ball(vec(0, 0.06, -0.62), 0.12, 9, 6)
    put(points, faces, ICE, where="Welder", glow=1.0, pattern=NEON)
    turned([(0.52, -0.06), (0.58, 0.0), (0.52, 0.06)], "steel", vec(0, 0, 0), 20, where="Welder", pattern=PLAIN)
    for x in (-0.42, 0.42):
        pipe([vec(x, -0.25, -0.2), vec(x * 1.4, -0.55, -0.7), vec(x * 0.5, -0.45, -1.25)], [0.07, 0.06, 0.04], "steel", 7, where="Welder")
        turned([(0.10, 0.0), (0.17, -0.16), (0.12, -0.30), (0.0, -0.30)], "dark", vec(x * 1.15, -0.05, 0.42), 10, where="Welder", pattern=PLAIN)


# --------------------------------------------------------------------- the light

def samples():
    """Points that stand for all the lamps: where they are, their light, and how large they are."""
    places, light, sizes = [], [], []
    for a, b, color, radius, _ in lamps + soft:
        a, b = np.array(a), np.array(b)
        count = 1 if np.allclose(a, b) else max(3, min(9, int(np.linalg.norm(b - a) / 1.2) + 2))
        for t in (np.arange(count) + 0.5) / count:
            places.append(a + (b - a) * t)
            light.append(np.array(color) / count)
            sizes.append(max(radius, 0.08))
    for middle, radius, color, _ in rings:
        for k in range(12):
            a = (k + 0.5) * TAU / 12
            places.append(np.array(middle) + vec(np.cos(a) * radius, 0, np.sin(a) * radius))
            light.append(np.array(color) / 12)
            sizes.append(0.12)
    return np.array(places), np.array(light), np.array(sizes)


def edges_of(kind, middle, *size):
    """The corners of the upright box around something solid."""
    if kind == "box":
        (w, h, d), turn = size
        c, s = abs(np.cos(turn)), abs(np.sin(turn))
        half = np.array([w * c + d * s, h, w * s + d * c]) / 2.0
        return np.array(middle) - half, np.array(middle) + half
    return np.array(middle) - (size[0], 0, size[0]), np.array(middle) + (size[0], size[1], size[0])


def is_free(start, end, things):
    """Whether nothing stands between two lists of points."""
    free = np.ones(len(start), bool)
    way = end - start
    for kind, middle, *size in things:
        if kind == "box":
            (w, h, d), turn = size
            c, s = np.cos(turn), np.sin(turn)
            off = start - middle
            o = np.stack([off[:, 0] * c - off[:, 2] * s, off[:, 1], off[:, 0] * s + off[:, 2] * c], 1)
            v = np.stack([way[:, 0] * c - way[:, 2] * s, way[:, 1], way[:, 0] * s + way[:, 2] * c], 1)
            v = np.where(np.abs(v) < 1e-9, 1e-9, v)
            half = np.array([w, h, d]) / 2.0
            one, other = (-half - o) / v, (half - o) / v
            enter = np.minimum(one, other).max(1)
            leave = np.maximum(one, other).min(1)
            inside = np.all(np.abs(o) < half, 1)
        else:
            radius, high = size
            o, v = start - middle, way
            a = np.maximum(v[:, 0] ** 2 + v[:, 2] ** 2, 1e-12)
            b = o[:, 0] * v[:, 0] + o[:, 2] * v[:, 2]
            root = b * b - a * (o[:, 0] ** 2 + o[:, 2] ** 2 - radius * radius)
            spread = np.sqrt(np.maximum(root, 0.0))
            up = np.where(np.abs(v[:, 1]) < 1e-9, 1e-9, v[:, 1])
            low, top = -o[:, 1] / up, (high - o[:, 1]) / up
            enter = np.where(root > 0, np.maximum((-b - spread) / a, np.minimum(low, top)), 9.0)
            leave = np.where(root > 0, np.minimum((-b + spread) / a, np.maximum(low, top)), -9.0)
            inside = (o[:, 0] ** 2 + o[:, 2] ** 2 < radius * radius) & (o[:, 1] > 0) & (o[:, 1] < high)
        free &= ~((enter < leave) & (enter > 0.004) & (enter < 0.985)) | inside
    return free


def light_on(points, normals):
    """How much light gets to some points that are close together."""
    places, light, sizes = samples()
    things = [(thing, *edges_of(*thing)) for thing in solids + shades]
    low, high = points.min(0) - 0.05, points.max(0) + 0.05
    start = points + normals * 0.02
    total = np.zeros((len(points), 3))
    for place, color, size in zip(places, light, sizes):
        way = place - points
        away = np.sum(way * way, 1)
        facing_it = np.sum(way * normals, 1) / np.sqrt(np.maximum(away, 1e-6))
        strength = np.maximum((facing_it + 0.12) / 1.12, 0.0) / (away + size * size + 0.02)
        some = strength * color.max() > 0.002
        if np.any(some):
            a, b = np.minimum(low, place), np.maximum(high, place)
            between = [thing for thing, c, d in things if np.all(c < b) and np.all(d > a)]
            strength[some] *= is_free(start[some], np.broadcast_to(place, (some.sum(), 3)), between)
            total += strength[:, None] * color
    # Corners get less of the light that comes from everywhere.
    near = [thing for thing, c, d in things if np.all(c < high + 1.8) and np.all(d > low - 1.8)]
    helper = np.where(np.abs(normals[:, 1:2]) < 0.9, vec(0, 1, 0), vec(1, 0, 0))
    one = unit(np.cross(normals, helper))
    other = np.cross(normals, one)
    open_ = np.zeros(len(points))
    for u, a in zip(np.linspace(0.12, 0.98, 20), np.arange(20) * 2.4):
        way = (one * np.cos(a) + other * np.sin(a)) * np.sqrt(1 - u * u) + normals * u
        open_ += is_free(start, start + way * 1.8, near) & (np.abs(start[:, 0] + way[:, 0] * 1.4) < WIDE) & (np.abs(start[:, 2] + way[:, 2] * 1.4) < DEEP)
    sky = 0.5 + 0.5 * normals[:, 1:2]
    return total + (vec(0.085, 0.048, 0.078) * (1 - sky) + vec(0.050, 0.047, 0.088) * sky) * (open_[:, None] / 20) ** 1.3


def bake():
    """Works out the light for everything, one part of the room after the other, and on all processors."""
    for mesh in meshes.values():
        mesh.rows = [np.vstack(mesh.rows)]
    jobs, targets = [], []
    for name, mesh in meshes.items():
        rows = mesh.rows[0]
        mesh.light = np.zeros((len(rows), 3))
        if name in ("Bay", "Trolley", "Welder"):
            # Two large lamps under the ceiling of the bay, where the dock has them, and what comes back from
            # its walls. Nothing throws a shadow there.
            away = {"Trolley": BEAM, "Welder": SHIP + vec(0, 4, 4)}.get(name, vec(0, 0, 0))
            for lamp in (vec(0, 20, -46), vec(0, 20, -118)):
                way = lamp * vec(-1, 1, -1) + BAY_AT - (rows[:, 0:3] + away)
                far = np.linalg.norm(way, axis=1)
                facing_it = np.maximum(np.sum(way * rows[:, 3:6], 1) / far, 0.0)
                mesh.light += (facing_it * np.maximum(1.0 - (far / 130.0) ** 4, 0.0) ** 2 * 30.0 / far)[:, None] * vec(1.0, 0.86, 0.68)
            mesh.light += vec(0.20, 0.23, 0.30) + np.maximum(-rows[:, 4:5], 0.0) * vec(0.10, 0.10, 0.10)
            continue
        needed = np.flatnonzero(rows[:, 9] < 0.999)
        if len(needed) == 0:
            continue
        # Corners that are the same are only worked out once.
        table, back = np.unique(np.round(rows[needed, 0:6], 3), axis=0, return_inverse=True)
        cells = np.floor(table[:, 0:3] / 1.5).astype(int)
        _, group = np.unique(cells, axis=0, return_inverse=True)
        order = np.argsort(group.reshape(-1), kind="stable")
        for part in np.split(order, np.flatnonzero(np.diff(group.reshape(-1)[order])) + 1):
            jobs.append((table[part, 0:3], table[part, 3:6]))
            targets.append((mesh, needed, back.reshape(-1), part, len(table)))
    with multiprocessing.get_context("fork").Pool() as pool:
        results = pool.starmap(light_on, jobs, chunksize=2)
    found = {}
    for (mesh, needed, back, part, count), light in zip(targets, results):
        found.setdefault(mesh.name, (mesh, needed, back, np.zeros((count, 3))))[3][part] = light
    for mesh, needed, back, light in found.values():
        mesh.light[needed] = light[back]
    for mesh in meshes.values():
        rows, glow = mesh.rows[0], mesh.rows[0][:, 9:10]
        rows[:, 6:9] = rows[:, 6:9] * mesh.light * (1 - glow) + rows[:, 6:9] * glow
        rows[:, 6:9] = np.sqrt(np.clip(rows[:, 6:9] / 2.0, 0.0, 1.0))


if __name__ == "__main__":
    shell()
    counter()
    booths()
    tables()
    stage()
    board()
    machines()
    decoration()
    bathroom()
    bay()
    bake()
    save(FOLDER / "space_bar.glb", list(meshes.values()), title="SpaceBar", tool="tools/build_bar.py")

    def rounded(value):
        return round(value, 3) if isinstance(value, float) else [rounded(v) for v in value] if isinstance(value, (list, tuple, np.ndarray)) else value

    spots = seats.pop("spots")
    plan = {"lamps": rounded(lamps), "rings": rounded(rings), "solids": rounded(solids), "seats": {key: rounded(value) for key, value in seats.items()},
            "door": rounded(list(map(float, DOOR))), "board": rounded(list(map(float, BOARD))), "stage": rounded(list(map(float, STAGE))), "dance": rounded(list(map(float, DANCE))),
            "game": rounded(list(map(float, GAME))), "spots": rounded(spots), "sweep": SWEEP, "counter": rounded(list(map(float, COUNTER))), "bay": rounded(list(map(float, BAY_AT))), "ship": rounded([*map(float, SHIP), SHIP_TURN]), "beam": rounded(list(map(float, BEAM))), "booths": rounded([list(map(float, b)) for b in BOOTHS])}
    (FOLDER / "space_bar.json").write_text(json.dumps(plan, separators=(",", ":")) + "\n")
    print(f"space_bar.json: {len(lamps)} lamps, {len(rings)} rings, {len(solids)} solids")
