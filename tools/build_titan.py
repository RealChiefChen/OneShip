"""Builds the titan, a warship that is exactly three kilometers long.

    python3 tools/build_titan.py          (needs Python 3 with numpy)

Overwrites assets/models/titan.glb, so make changes to the titan here. Godot picks up the
result the next time its window gets focus.

Everything is in meters. The titan flies towards -Z, and its stern is above the origin. What ends
up in the model:
  Hull0..7              the hull from the stern to the bow, in pieces, because nobody can
                        ever see all of it at once
  Tower                 the bridge and what it stands on
  Engines               five nozzles
  Bay0, Bay1, ...       the middle of the opening of each docking bay. +Z points out of it there
  Hangar, Barrier,      one docking bay, the same as in a space station, so ships dock in the
  Buoys, DoorPort0..2,  same way. dock.gd puts one everywhere
  DoorStarboard0..2
  House, Barrels        one gun. titan_guns.gd puts one on every mount
  Mount0, Mount1, ...   where the guns are, which way is up there and how large they are
  Nozzle0..4            where the flames come out, and how wide they are

Plates and windows are not in the model, because there are thousands of them. They are drawn
by assets/shaders/titan_hull.gdshader.
"""
import math
import sys
from pathlib import Path

import numpy as np

sys.dont_write_bytecode = True  # or this would leave a folder behind in the project
from build_station import Part, barrier, buoys, cuts, dice, disc, doors, hangar_in_hull, unit, vec, write_model

MODEL = Path(__file__).resolve().parent.parent / "assets/models/titan.glb"

# Name: base color, metallic, roughness, light it gives off. There can be eight at most. The
# game gives ACCENT another color for every titan.
PAINTS = {
    "hull": ((0.158, 0.182, 0.222), 0.30, 0.55, None),
    "hull2": ((0.090, 0.106, 0.136), 0.35, 0.60, None),
    "dark": ((0.022, 0.026, 0.035), 0.45, 0.65, None),
    "accent": ((0.520, 0.045, 0.026), 0.10, 0.55, None),
    "lamp": ((0.033, 0.033, 0.033), 0.00, 0.80, (1.0, 0.71, 0.34)),
    "glow": ((0.004, 0.010, 0.010), 0.00, 0.80, (0.10, 0.89, 0.89)),
    "engine": ((0.02, 0.03, 0.04), 0.00, 0.80, (0.55, 0.86, 1.0)),
    "beacon": ((0.05, 0.01, 0.01), 0.00, 0.80, (1.0, 0.10, 0.06)),
}

STERN, BOW, END = -60.0, -2970.0, 30.0
MIDDLE = 195.0  # how high the trench is that runs around the ship
# The hull from the stern to the bow: where, half the width, top, bottom, and half the width
# of the flat deck and of the flat belly.
SHAPE = [
    (STERN, 205, 322, 46, 118, 100), (-260, 228, 338, 44, 130, 108), (-900, 236, 342, 42, 132, 112), (-990, 206, 322, 62, 118, 92),
    (-1190, 206, 322, 62, 118, 92), (-1260, 230, 336, 48, 128, 108), (-1980, 216, 318, 60, 114, 96), (-2280, 158, 286, 92, 80, 64),
    (-2400, 158, 286, 92, 80, 64), (-2445, 204, 312, 64, 104, 86), (-2740, 184, 296, 82, 90, 74), (-2890, 104, 248, 138, 44, 38),
    (BOW, 46, 216, 174, 16, 14),
]
# What each side of the outline is, in the order of outline().
SIDES = ["slope", "belt", "ledge", "trench", "ledge", "belt", "slope", "belly", "slope", "belt", "ledge", "trench", "ledge", "belt", "slope", "deck"]
STRIPES = [(-1010, -960), (-1230, -1190), (-2520, -2450), (-330, -285)]  # bands of ACCENT around the hull
PIECES = 8
NOZZLES = [(-134, 252, 58), (0, 258, 58), (134, 252, 58), (-112, 118, 42), (112, 118, 42)]
TOWER = (-330, -865)

# The docking bays: where along the ship there is one on each side. Around it the hull is a flat plate that
# reaches this far to both sides of its middle, with a hole for the hangar that has these half sizes. The
# frame of the hangar covers the edges of that. The barrier is a little deeper than the hull.
BAYS = (-530, -1090, -1780)
BAY_PLATE = 84.0
BAY_HOLE = (72.0, 39.0)
BAY_DEPTH = 3.5

# The guns: where along the ship, how large, and how much higher than usual they stand. Some
# look over the one in front of them.
ON_DECK = [(-190, 1.3, 0), (-1090, 1.6, 34), (-1400, 1.7, 0), (-1660, 1.6, 0), (-1920, 1.5, 0), (-2340, 1.1, 16), (-2600, 1.4, 0)]
UNDER_BELLY = [(-1090, 1.3, 0), (-1480, 1.5, 0), (-1840, 1.4, 0), (-2590, 1.2, 0)]
ON_FLANKS = [(-380, 0.8, 0), (-680, 0.8, 0), (-1340, 0.8, 0), (-1640, 0.8, 0), (-1920, 0.75, 0), (-2590, 0.7, 0)]


def shape(z):
    """Half the width, top, bottom, deck and belly of the hull at this point."""
    row = np.array(SHAPE, float)
    return [np.interp(-z, -row[:, 0], row[:, i]) for i in range(1, 6)]


def outline(z):
    w, top, bottom, deck, belly = shape(z)
    gap, deep = 1 + 9 * w / 230, 16 * w / 230
    right = [(deck, top), (w, MIDDLE + (top - MIDDLE) * 0.46), (w, MIDDLE + gap), (w - deep, MIDDLE + gap * 0.6), (w - deep, MIDDLE - gap * 0.6),
             (w, MIDDLE - gap), (w, MIDDLE - (MIDDLE - bottom) * 0.46), (belly, bottom)]
    return [vec(x, y, z) for x, y in right + [(-x, y) for x, y in reversed(right)]]


def mounts():
    """Every gun as [place on the hull, up, size, how far it stands above that place]."""
    found = []
    for z, size, lift in ON_DECK:
        found.append((vec(0, shape(z)[1] - 1, z), vec(0, 1, 0), size, 9 * size + lift))
    for z, size, lift in UNDER_BELLY:
        found.append((vec(0, shape(z)[2] + 1, z), vec(0, -1, 0), size, 9 * size + lift))
    for z, size, lift in ON_FLANKS:
        w, top = shape(z)[:2]
        for side in (1, -1):
            found.append((vec(side * (w - 1), MIDDLE + (top - MIDDLE) * 0.26, z), vec(side, 0, 0), size, 9 * size + lift))
    return found


# ------------------------------------------------------------------------ shapes

def block(part, material, middle, size, up):
    """A box that stands on a surface, long side along the ship. Its underside is left out."""
    along = vec(0, 0, 1)
    across = unit(np.cross(up, along))
    axes = [across * size[0] / 2, up * size[1] / 2, along * size[2] / 2]
    for k in range(3):
        a, b = axes[(k + 1) % 3], axes[(k + 2) % 3]
        for sign in (1, -1):
            if k == 1 and sign < 0:
                continue
            face = middle + axes[1] + axes[k] * sign
            part.quad(material, face - a - b, face + a - b, face + a + b, face - a + b, axes[k] * sign)


def drum(part, place, up, rings, steps, paint):
    """Something round that stands on a surface. `rings` has the height and the radius of each edge."""
    along = vec(0, 0, 1)
    across = unit(np.cross(up, along))
    loops = [[place + up * h + (across * math.cos(math.tau * i / steps) + along * math.sin(math.tau * i / steps)) * r for i in range(steps)] for h, r in rings]
    for k in range(len(rings) - 1):
        for i in range(steps):
            j = (i + 1) % steps
            face = (loops[k][i] + loops[k][j] + loops[k + 1][i] + loops[k + 1][j]) / 4
            flat = rings[k + 1][0] - rings[k][0]
            out = face - place - up * np.dot(face - place, up) if flat > 0.01 else up
            part.quad(paint(k, i), loops[k][i], loops[k][j], loops[k + 1][j], loops[k + 1][i], out)


def tube(part, x, y, profile, steps, paint, inward=False):
    rings = [disc(r, z, steps, x, y) for z, r in profile]
    for k in range(len(rings) - 1):
        for i in range(steps):
            j = (i + 1) % steps
            face = (rings[k][i] + rings[k][j] + rings[k + 1][i] + rings[k + 1][j]) / 4
            out = (face - vec(x, y, face[2])) * (-1 if inward else 1)
            if abs(profile[k][0] - profile[k + 1][0]) < 0.01:
                out = vec(0, 0, 1)
            part.quad(paint(k, i), rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i], out)


# ------------------------------------------------------------------------ the hull

def bay_at(z):
    """The middle of the docking bays that are here, or None."""
    return next((bay for bay in BAYS if abs(z - bay) < BAY_PLATE), None)


def paint_of_hull(k, i, z):
    side = SIDES[i]
    if side in ("belt", "ledge", "trench") and bay_at(z):
        return None  # see sides_of_bay()
    if side == "trench":
        return "glow" if k % 3 == 1 else "dark"
    if side == "ledge":
        return "dark"
    if side != "deck" and any(low <= z <= high for low, high in STRIPES):
        return "accent"
    lot = dice(k // 2, min(i, 14 - i) if i < 15 else 15, 3)
    if side == "belt":
        return "hull2" if lot > 0.78 else "hull"
    if side == "slope":
        return "hull2" if lot > 0.6 else "hull"
    return "dark" if lot > 0.88 else "hull2"


def hull():
    parts = [Part(f"Hull{n}") for n in range(PIECES)]
    piece_of = lambda z: parts[min(PIECES - 1, max(0, int((STERN - (bay_at(z) or z)) / (STERN - BOW) * PIECES)))]
    corners = sorted([row[0] for row in SHAPE] + [bay + end for bay in BAYS for end in (BAY_PLATE, -BAY_PLATE)], reverse=True)
    stops = [STERN]
    for one, two in zip(corners, corners[1:]):
        stops += cuts(one, two, 45.0)[1:]
    for k in range(len(stops) - 1):
        z = (stops[k] + stops[k + 1]) / 2
        piece_of(z).loft([outline(stops[k]), outline(stops[k + 1])], lambda _, i: paint_of_hull(k, i, z))
    # Both ends are closed.
    for z, out in ((STERN, 1), (BOW, -1)):
        ring = outline(z)
        for i in range(len(ring)):
            a, b = ring[i], ring[(i + 1) % len(ring)]
            middle = vec(0, MIDDLE, z)
            piece_of(z).quad("hull2", a, b, middle, middle, vec(0, 0, out))
    for bay in BAYS:
        sides_of_bay(piece_of(bay), bay)

    guns = mounts()
    for place, up, size, height in guns:
        drum(piece_of(place[2]), place - up * 6, up, [(0, 33 * size), (6 + height, 31 * size), (6 + height, 27 * size), (6 + height, 0.01)], 20,
             lambda k, i: "hull2" if k == 0 else "accent" if k == 1 and i % 2 else "dark")
    clutter(piece_of, guns)
    # A blade under the ship, with a lamp at its tip.
    for k, (z0, z1, w, y) in enumerate(((-1590, -1760, 26, 40), (-1610, -1740, 18, -10), (-1630, -1715, 11, -62))):
        parts[4].box("hull" if k == 0 else "hull2", (0, y, (z0 + z1) / 2), (w, 60, z0 - z1), skip=("y",))
    parts[4].box("beacon", (0, -95, -1672), (6, 6, 6), skip=("y",))
    return parts


def sides_of_bay(part, bay):
    """The hull around the docking bays on both sides: a plate with a hole in it. The trench ends there."""
    wide, high = BAY_HOLE

    def at(z, row, half):
        """A corner of the outline, on this side of the ship."""
        return outline(z)[row] * vec(half, 1, 1)

    for half in (1, -1):
        out = vec(half, 0, 0)
        for end in (1, -1):
            far, near = bay + end * BAY_PLATE, bay + end * wide
            part.quad("accent", at(far, 1, half), at(near, 1, half), at(near, 6, half), at(far, 6, half), out)
            part.quad("hull2", *(at(far, row, half) for row in (2, 3, 4, 5)), vec(0, 0, end))
        for row, edge in ((1, high), (6, -high)):
            inner = [at(bay + end * wide, 2, half) * vec(1, 0, 1) + vec(0, MIDDLE + edge, 0) for end in (1, -1)]
            part.quad("hull", at(bay + wide, row, half), at(bay - wide, row, half), inner[1], inner[0], out)


def bays():
    """Every docking bay as [the middle of its opening, which way it is turned]. First come those to starboard."""
    found = []
    for half in (1, -1):
        for z in BAYS:
            angle = half * math.pi / 2
            found.append((vec(half * (shape(z)[0] - BAY_DEPTH), MIDDLE, z), (0.0, math.sin(angle / 2), 0.0, math.cos(angle / 2))))
    return found


def clutter(piece_of, guns):
    """Blocks of machinery all over the hull. They show how big it is."""
    def is_free(place, room):
        return all(np.linalg.norm(place - gun) > room + 42 * size for gun, _, size, _ in guns)

    for n in range(620):
        a, b, c, d, e = (dice(n, salt, 11) for salt in range(5))
        z = STERN - 30 - a * (STERN - BOW - 190)
        where = ("deck", "slope", "slope", "belly", "belt")[n % 5]
        ring = outline(z)
        half = 1 if n % 2 else -1
        size = vec(8 + 22 * c, 3 + 8 * d * d, 16 + 54 * e)
        if where == "deck":
            x = half * (b * 0.82 + 0.10) * ring[0][0]
            if TOWER[0] + 40 > z > TOWER[1] - 40 or size[0] / 2 + abs(x) > ring[0][0]:
                continue
            place, up = vec(x, ring[0][1], z), vec(0, 1, 0)
        elif where == "belly":
            x = half * (b * 0.8 + 0.1) * ring[7][0]
            if size[0] / 2 + abs(x) > ring[7][0]:
                continue
            place, up = vec(x, ring[7][1], z), vec(0, -1, 0)
        elif where == "belt":
            if any(abs(z - bay) < BAY_PLATE + 8 + size[2] / 2 for bay in BAYS):
                continue
            top, low = (ring[1], ring[2]) if c > 0.4 else (ring[5], ring[6])
            place, up = (top + (low - top) * (0.25 + 0.5 * b)) * vec(half, 1, 1), vec(half, 0, 0)
            size = vec(min(size[0], abs(top[1] - low[1]) * 0.45), size[1] * 0.7, size[2])
        else:
            top, low = (ring[0], ring[1]) if c > 0.35 else (ring[7], ring[6])
            slope = low - top
            up = unit(vec(abs(slope[1]), abs(slope[0]) * (1 if c > 0.35 else -1), 0)) * vec(half, 1, 1)
            place = (top + slope * (0.2 + 0.6 * b)) * vec(half, 1, 1)
        if is_free(place, size[2] / 2):
            material = "dark" if d > 0.9 else "hull2" if dice(n, 6, 11) > 0.45 else "hull"
            block(piece_of(z), material, place - up * 2, size + vec(0, 2, 0), up)


def tower():
    part = Part("Tower")
    for (y0, y1), (z0, z1), width, material in (((332, 394), TOWER, 196, "hull"), ((394, 440), (-385, -760), 138, "hull"), ((440, 486), (-430, -640), 96, "hull2")):
        part.box(material, (0, (y0 + y1) / 2, (z0 + z1) / 2), (width, y1 - y0, z0 - z1), skip=("-y",))
    for x in (-98, 98):  # buttresses, so that it does not look like a pile of boxes
        for z in range(-370, -850, -80):
            part.box("hull2", (x, 356, z), (22, 44, 26), skip=("-y",))
    for z in (-420, -700):
        part.box("accent", (0, 442, z), (146, 7, 18), skip=("-y",))
    # The bridge itself: a wing across the ship with windows in front.
    part.box("hull", (0, 499, -520), (262, 26, 74), skip=("-z",))
    part.grid(vec(-131, 486, -557), vec(1, 0, 0), vec(0, 1, 0), cuts(0, 262, 6.0), [0, 9, 18, 26], vec(0, 0, -1),
              lambda i, j: "lamp" if j == 1 and i % 7 and dice(i, 5) > 0.12 else "dark" if j == 1 else "hull2")
    part.box("hull2", (0, 521, -512), (74, 18, 50), skip=("-y",))
    for x in (-92, 92):  # radar domes
        drum(part, vec(x, 510, -512), vec(0, 1, 0), [(0, 17), (9, 21), (20, 19), (29, 12), (34, 0.01)], 14, lambda k, i: "hull2" if k == 0 else "hull")
    part.box("dark", (0, 566, -506), (5, 74, 5), skip=("-y",))
    for y, width in ((556, 44), (574, 30), (590, 18)):
        part.box("hull2", (0, y, -506), (width, 3, 3))
    for x, y, z in ((0, 606, -506), (-131, 516, -520), (131, 516, -520)):
        part.box("beacon", (x, y, z), (6, 6, 6))
    return part


def engines():
    part = Part("Engines")
    for x, y, r in NOZZLES:
        tube(part, x, y, [(STERN - 2, r * 0.80), (-34, r * 0.94), (-4, r * 1.03), (END, r * 1.08), (END, r * 0.97)], 24,
             lambda k, i: ("dark", "hull2", "accent" if i % 6 == 0 else "hull", "dark")[k])
        tube(part, x, y, [(END, r * 0.97), (0, r * 0.84), (-36, r * 0.60)], 24, lambda k, i: "dark" if i % 2 else "hull2", inward=True)
        tube(part, x, y, [(-36, r * 0.60), (-36, 0.01)], 24, lambda k, i: "engine")
    return part


# ------------------------------------------------------------------------ one gun

def house():
    """The part of a gun that turns. Its muzzles are towards -Z."""
    part = Part("House")
    levels = [(0, 1.0, 0), (9, 1.0, 0), (17, 0.80, 2)]
    corners = [(11, -24), (19, -10), (19, 22), (13, 30), (-13, 30), (-19, 22), (-19, -10), (-11, -24)]
    rings = [[vec(x * share, y, z * share + back) for x, z in corners] for y, share, back in levels]
    part.loft(rings, lambda k, i: "accent" if k == 1 and i in (1, 5) else "hull2" if k == 0 else "hull", vec(0, 6, 0))
    top = rings[-1]
    for i in range(1, 7):
        part.quad("hull2", top[0], top[i], top[i + 1], top[i + 1], vec(0, 1, 0))
    part.box("dark", (0, 19, 12), (12, 4, 14), skip=("-y",))
    return part


def barrels():
    """The part that also tips up and down. It turns around the origin."""
    part = Part("Barrels")
    for x in (-7.5, 7.5):
        rings = [disc(r, z, 10, x, 0) for z, r in ((4, 3.6), (-22, 3.6), (-22.1, 2.4), (-54, 2.1), (-54.1, 3.1), (-64, 3.1))]
        part.loft(rings, lambda k, i: ("hull2", "dark", "hull", "dark", "hull2")[k])
        for i in range(10):
            part.quad("dark", rings[-1][i], rings[-1][(i + 1) % 10], vec(x, 0, -64), vec(x, 0, -64), vec(0, 0, -1))
    return part


# ------------------------------------------------------------------------ writing

def turn_to(up):
    """The rotation, as a quaternion, that puts +Y on `up` and leaves +Z where it is."""
    angle = math.atan2(-up[0], up[1])
    return (0.0, 0.0, math.sin(angle / 2), math.cos(angle / 2))


if __name__ == "__main__":
    spots = [(f"Mount{n}", place + up * height, turn_to(up), size) for n, (place, up, size, height) in enumerate(mounts())]
    spots += [(f"Nozzle{n}", (x, y, END - 24), (0, 0, 0, 1), r) for n, (x, y, r) in enumerate(NOZZLES)]
    spots += [(f"Bay{n}", place, turn, 1.0) for n, (place, turn) in enumerate(bays())]
    parts = [*hull(), tower(), engines(), hangar_in_hull(6.0), barrier(), buoys(), *doors(), house(), barrels()]
    ends = np.array([p for part in parts if part.name.startswith("Hull") or part.name == "Engines" for points in part.points.values() for p in points])[:, 2]
    assert abs(ends.max() - ends.min() - 3000.0) < 0.001, "The titan has to be three kilometers long."
    write_model(MODEL, parts, PAINTS, "Titan", "tools/build_titan.py", spots)
    print(f"{ends.max() - ends.min():.0f} m long, {len(mounts())} guns, {len(bays())} docking bays")
