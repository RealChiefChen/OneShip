"""Builds the space station.

    python3 tools/build_station.py          (needs Python 3 with numpy)

Overwrites assets/models/space_station.glb, so make changes to the station here.
Godot picks up the result the next time its window gets focus.

Everything is in meters. The middle of the hangar's opening is at the origin, and
+Z points out of it, towards the ships that come in. What ends up in the model:
  Hangar, Core          always there: the bay with its front, and the spine behind it
  Ring                  turns around the spine
  Tower, Tanks, Solar   not every station has these; space_station.gd picks by seed
  Buoys                 lights that lead up to the opening
  Barrier               the barrier of energy in the opening
  DoorPort0..2,         slide shut behind a ship. The ones with the highest number
  DoorStarboard0..2     are the farthest in

Details are never laid on top of a surface, where they would flicker from far away.
Walls are cut into cells instead, and each cell gets its own material. Where a wall with many cells
meets one with few, stitch() makes sure that no gaps open between them, which would flicker as well.
"""
import json
import math
import struct
from pathlib import Path

import numpy as np

MODEL = Path(__file__).resolve().parent.parent / "assets/models/space_station.glb"

# Name: base color, metallic, roughness, light it gives off. The same paint as the
# other models. The game gives ACCENT another color for every station.
MATERIALS = {
    "hull": ((0.319, 0.367, 0.462), 0.20, 0.60, None),
    "hull2": ((0.179, 0.223, 0.307), 0.30, 0.60, None),
    "dark": ((0.030, 0.037, 0.052), 0.45, 0.65, None),
    "accent": ((0.869, 0.196, 0.017), 0.10, 0.55, None),
    "lamp": ((0.033, 0.033, 0.033), 0.00, 0.80, (1.0, 0.71, 0.34)),
    "glow": ((0.004, 0.010, 0.010), 0.00, 0.80, (0.10, 0.89, 0.89)),
    "cells": ((0.016, 0.040, 0.140), 0.65, 0.28, None),
}

# The opening: half its width and height, and how much of each corner is cut off.
OPENING = (54.0, 30.0, 10.0)
FRONT = 8.0              # the front of the hangar sticks out this far
SEAL = -0.3              # the back of the opening, where the doors press against it
BAY = (71.0, 34.0)       # half the width and height of the room behind it
BAY_END = -172.0
SHELL = (76.0, 48.0, 12.0)
SHELL_END = -186.0
PAD_TOP = -13.0
PAD_MIDDLE = -100.0
RING_AT = -300.0


def vec(*p):
    return np.array(p, float)


def unit(v):
    return v / np.linalg.norm(v)


def dice(*numbers):
    """A number from 0 to 1 that is always the same for the same place."""
    n = 0
    for x in numbers:
        n = (n * 1103515245 + int(x) * 12345 + 98765) & 0x7FFFFFFF
        n ^= n >> 11
    return (n % 10007) / 10007.0


class Part:
    """One node of the model: triangles, sorted by material."""

    def __init__(self, name, origin=(0, 0, 0)):
        self.name = name
        self.origin = vec(*origin)
        self.points = {}
        self.normals = {}

    def quad(self, material, a, b, c, d, out):
        """Four corners in order around the edge, facing `out`. Without a material there is no wall."""
        if material is None:
            return
        normal = np.cross(c - a, d - b)
        size = np.linalg.norm(normal)
        if size < 1e-9:
            return
        normal /= size
        corners = [a, b, c, a, c, d]
        if np.dot(normal, out) < 0:
            normal = -normal
        # glTF wants the corners counterclockwise, seen from the front.
        if np.dot(np.cross(b - a, c - a) + np.cross(c - a, d - a), normal) < 0:
            corners = [a, c, b, a, d, c]
        for i in (0, 3):
            triangle = corners[i:i + 3]
            if np.linalg.norm(np.cross(triangle[1] - triangle[0], triangle[2] - triangle[0])) > 1e-9:
                self.points.setdefault(material, []).extend(p - self.origin for p in triangle)
                self.normals.setdefault(material, []).extend([normal] * 3)

    def grid(self, corner, along, up, us, vs, out, paint):
        """A flat wall cut into cells. `corner` is where it starts, `us` and `vs`
        are the distances of the cuts along both directions, and paint(i, j) says
        what the cell in column i and row j is made of."""
        along, up = unit(along), unit(up)
        for i in range(len(us) - 1):
            for j in range(len(vs) - 1):
                self.quad(paint(i, j), corner + along * us[i] + up * vs[j], corner + along * us[i + 1] + up * vs[j],
                          corner + along * us[i + 1] + up * vs[j + 1], corner + along * us[i] + up * vs[j + 1], out)

    def box(self, material, middle, size, turn=0.0, skip=()):
        """A box, optionally turned around the X axis. `skip` lists faces to leave
        out: "x", "-x", "y", "-y", "z" or "-z"."""
        middle, half = vec(*middle), vec(*size) / 2
        c, s = math.cos(turn), math.sin(turn)
        axes = [vec(1, 0, 0), vec(0, c, s), vec(0, -s, c)]
        for k, name in enumerate("xyz"):
            a, b = axes[(k + 1) % 3] * half[(k + 1) % 3], axes[(k + 2) % 3] * half[(k + 2) % 3]
            for sign in (1, -1):
                if ("" if sign > 0 else "-") + name in skip:
                    continue
                face = middle + axes[k] * half[k] * sign
                self.quad(material, face - a - b, face + a - b, face + a + b, face - a + b, axes[k] * sign)

    def loft(self, rings, paint, middle=None):
        """Joins outlines, which are lists of equally many points, into a skin.
        Faces point away from the line through the middles of the outlines."""
        for k in range(len(rings) - 1):
            one, two = rings[k], rings[k + 1]
            center = (np.mean(one, axis=0) + np.mean(two, axis=0)) / 2 if middle is None else middle
            for i in range(len(one)):
                j = (i + 1) % len(one)
                face = (one[i] + one[j] + two[i] + two[j]) / 4
                self.quad(paint(k, i), one[i], one[j], two[j], two[i], face - center)


# ------------------------------------------------------------------------ outlines

def oblong(half_width, half_height, cut):
    """The corners of a rectangle with its corners cut off, counterclockwise."""
    w, h = half_width, half_height
    return [(w, -h + cut), (w, h - cut), (w - cut, h), (-w + cut, h), (-w, h - cut), (-w, -h + cut), (-w + cut, -h), (w - cut, -h)]


def disc(radius, z, steps, x=0.0, y=0.0):
    return [vec(x + radius * math.cos(math.tau * i / steps), y + radius * math.sin(math.tau * i / steps), z) for i in range(steps)]


def cuts(start, end, size):
    """Distances from start to end in equal steps of about `size`."""
    steps = max(1, round(abs(end - start) / size))
    return [start + (end - start) * i / steps for i in range(steps + 1)]


# ------------------------------------------------------------------------ the hangar

def hangar():
    part = Part("Hangar")
    front_of_hangar(part)
    shell_of_hangar(part)
    bay(part)
    return part


def hangar_in_hull(depth):
    """The same for a ship that has it inside. There is nothing around it but a frame, which goes this far
    into the hull."""
    part = Part("Hangar")
    front_of_hangar(part)
    corners = oblong(*SHELL)
    for side in range(8):
        a, b = vec(*corners[side], FRONT), vec(*corners[(side + 1) % 8], FRONT)
        along, out = b - a, (a + b) / 2 * vec(1, 1, 0)
        columns = cuts(0, np.linalg.norm(along), 12.0)
        part.grid(a, along, vec(0, 0, -1), columns, [0, 2, FRONT + depth], out, lambda i, j: "dark" if j == 0 else "accent" if (i + side) % 2 else "hull2")
    bay(part)
    return part


def front_of_hangar(part):
    """The face around the opening: a strip of light, warning stripes, then plates."""
    w, h, cut = OPENING
    borders = [oblong(w, h, cut), oblong(w + 1.6, h + 1.6, cut + 0.7), oblong(w + 7.5, h + 7.5, cut + 3.1), oblong(*SHELL)]
    for side in range(8):
        ends = [(vec(*border[side], FRONT), vec(*border[(side + 1) % 8], FRONT)) for border in borders]
        steps = max(2, 2 * round(np.linalg.norm(ends[0][1] - ends[0][0]) / 10.0))
        for i in range(steps):
            line = [[a + (b - a) * t for a, b in ends] for t in (i / steps, (i + 1) / steps)]
            for band in range(3):
                material = ("glow", "accent" if i % 2 else "dark", "hull2" if (i // 2 + side) % 2 else "hull")[band]
                part.quad(material, line[0][band], line[1][band], line[1][band + 1], line[0][band + 1], vec(0, 0, 1))
        # The inside of the opening, back to where the bay starts.
        a, b = ends[0]
        inward = -unit((a + b) / 2 * vec(1, 1, 0))
        for z0, z1, material in ((FRONT, 4.0, "dark"), (4.0, 1.5, "hull2"), (1.5, SEAL, "dark")):
            deep = [p * vec(1, 1, 0) + vec(0, 0, z) for z in (z0, z1) for p in (a, b)]
            part.quad(material, deep[0], deep[1], deep[3], deep[2], inward)


def shell_of_hangar(part):
    corners = oblong(*SHELL)
    for side in range(8):
        a, b = vec(*corners[side], 0), vec(*corners[(side + 1) % 8], 0)
        length, out = np.linalg.norm(b - a), (a + b) / 2
        if side in (0, 4):  # the tall sides, with three rows of windows
            rows, columns = [0, 16, 19, 32, 35, 48, 51, length], cuts(0, FRONT - SHELL_END, 4.0)

            def paint(i, j, side=side):
                if j in (1, 3, 5):
                    return "lamp" if 3 < i < 44 and i % 12 not in (0, 1) and dice(i, j, side) > 0.42 else "dark"
                return "hull2" if (i // 4 + j) % 5 == 0 else "accent" if j == 0 and i // 2 % 12 == 1 else "hull"
        elif side in (2, 6):  # top and bottom
            rows, columns = cuts(0, length, 16.0), cuts(0, FRONT - SHELL_END, 16.2)

            def paint(i, j, side=side):
                return "accent" if i == 1 else "dark" if dice(i, j, side) > 0.90 else "hull2" if (i + j) % 3 == 0 else "hull"
        else:  # the slanted edges
            rows, columns = [0, length], cuts(0, FRONT - SHELL_END, 16.2)

            def paint(i, j):
                return "accent" if i == 1 else "hull2"
        part.grid(a + vec(0, 0, FRONT), vec(0, 0, -1), b - a, columns, rows, out, paint)
    # The back, with ribs around the place where the spine begins.
    back = [vec(x, y, SHELL_END) for x, y in corners]
    middle = [vec(x * 0.62, y * 0.72, SHELL_END) for x, y in corners]
    for i in range(8):
        j = (i + 1) % 8
        part.quad("hull2", back[i], back[j], middle[j], middle[i], vec(0, 0, -1))
        part.quad("dark", middle[i], middle[j], middle[j] * vec(0, 0, 1), middle[i] * vec(0, 0, 1), vec(0, 0, -1))
    for x in (-66, 66):
        part.box("hull2", (x, 0, SHELL_END - 6), (10, 60, 12), skip=("z",))
    # Beams along the outside, so that it does not look like a shoe box.
    for x in (-1, 1):
        for y in (-1, 1):
            part.box("hull2", (x * 74, y * 30, -90), (12, 7, 150))
            part.box("dark", (x * 38, y * 50, -96), (9, 8, 132))


def bay(part):
    """The room that ships park in."""
    w, h = BAY
    bays = [0.0] + [b + SEAL + 2.0 for b in cuts(0, -2.0 - BAY_END, 8.5)[1:]]
    lanes = [0, 26, 36, 40, 69, 73, 102, 106, 116, 2 * w]

    def floor(i, j):
        if j in (2, 6):
            return "accent" if i % 2 else "dark"
        if j == 4:
            return "glow" if i % 2 == 0 and i < 7 else "dark"
        return "hull2" if (i // 2 + j) % 2 else "dark"

    def ceiling(i, j):
        return "lamp" if j in (2, 6) and i % 3 != 2 else "dark" if (i // 2 + j) % 3 == 0 else "hull2"

    def wall(i, j):
        if j == 3:
            return "lamp" if i % 4 in (1, 2) else "dark"
        return "accent" if j == 1 else "hull2" if (i // 4 + j) % 2 else "dark"

    part.grid(vec(-w, -h, SEAL), vec(0, 0, -1), vec(1, 0, 0), bays, lanes, vec(0, 1, 0), floor)
    part.grid(vec(-w, h, SEAL), vec(0, 0, -1), vec(1, 0, 0), bays, lanes, vec(0, -1, 0), ceiling)
    front_from_inside(part)
    for side in (-1, 1):
        part.grid(vec(side * w, -h, SEAL), vec(0, 0, -1), vec(0, 1, 0), bays, [0, 14, 17, 38, 43, 2 * h], vec(-side, 0, 0), wall)
        for z in (-44, -78, -112, -146):  # pillars
            part.box("hull2", (side * (w - 2.5), 0, z), (5, 2 * h, 6), skip=("x" if side > 0 else "-x", "y", "-y"))

    def far_wall(i, j):
        if j == 3 and 2 <= i <= 9:
            return "lamp"
        if j == 1 and i in (4, 5, 6, 7):
            return "glow"
        return "hull2" if (i + j) % 3 else "dark"

    part.grid(vec(-w, -h, BAY_END), vec(1, 0, 0), vec(0, 1, 0), cuts(0, 2 * w, 12.0), [0, 18, 20, 40, 50, 2 * h], vec(0, 0, 1), far_wall)

    # The platform that the ship comes to rest over.
    rings = [disc(r, 0, 16) for r in (30, 30, 24, 21, 0.01)]
    heights = [-h, PAD_TOP - 3, PAD_TOP, PAD_TOP, PAD_TOP]
    rings = [[vec(p[0], y, PAD_MIDDLE + p[1]) for p in ring] for ring, y in zip(rings, heights)]
    part.loft(rings, lambda k, i: ("hull2", "accent" if i % 2 else "dark", "glow", "dark")[k], vec(0, -h - 30, PAD_MIDDLE))


# ------------------------------------------------------------------------ the rest

def core():
    """The spine behind the hangar, with the reactor at the far end."""
    part = Part("Core")
    steps = 24
    sections = [(SHELL_END + 1, 46, "dark"), (-200, 34, "hull"), (-212, 32, "windows"), (-216, 32, "hull2"), (-236, 32, "accent"), (-240, 32, "hull"),
                (-262, 32, "windows"), (-266, 32, "hull2"), (-282, 32, "dark"), (-318, 32, "hull2"), (-336, 32, "windows"), (-340, 32, "hull"),
                (-356, 32, "accent"), (-360, 32, "hull2"), (-404, 32, "dark"), (-418, 50, "hull"), (-434, 56, "glow"), (-438, 56, "hull"),
                (-444, 56, "windows"), (-448, 56, "hull"), (-466, 48, "hull2"), (-482, 30, "accent"), (-488, 18, "dark"), (-488, 0.01, "")]
    rings = [disc(r, z, steps) for z, r, _ in sections]

    def paint(k, i):
        kind = sections[k][2]
        if kind == "windows":
            return "lamp" if dice(k, i) > 0.35 else "dark"
        return "hull2" if kind == "hull" and i % 6 == 0 else kind

    part.loft(rings, paint)
    # The last ring closes the end.
    for i in range(steps):
        part.quad("dark", rings[-2][i], rings[-2][(i + 1) % steps], rings[-1][(i + 1) % steps], rings[-1][i], vec(0, 0, -1))
    for i in range(4):  # pipes along the spine
        angle = math.tau * (i + 0.5) / 4
        x, y = 35 * math.cos(angle), 35 * math.sin(angle)
        part.loft([disc(4, z, 8, x, y) for z in (-206, -284)], lambda k, i: "hull2")
        part.loft([disc(4, z, 8, x, y) for z in (-316, -410)], lambda k, i: "hull2")
    return part


def ring():
    """The ring that people live in. It turns, so its origin is on the spine."""
    part = Part("Ring", (0, 0, RING_AT))
    steps = 96
    # Its cross section: distance from the spine, distance along it, and what the
    # strip up to the next point is made of.
    section = [(154, -9, "inner"), (154, 9, "hull"), (160, 15, "hull"), (163.5, 15, "windows"), (168, 15, "hull"), (172, 15, "hull2"),
               (178, 9, "hull"), (178, 3, "accent"), (178, -3, "hull"), (178, -9, "hull2"), (172, -15, "hull"), (168, -15, "windows"),
               (163.5, -15, "hull"), (160, -15, "hull")]
    around = [(math.cos(math.tau * i / steps), math.sin(math.tau * i / steps)) for i in range(steps + 1)]
    for k, (r0, z0, kind) in enumerate(section):
        r1, z1, _ = section[(k + 1) % len(section)]
        for i in range(steps):
            (c0, s0), (c1, s1) = around[i], around[i + 1]
            material = kind
            if kind == "windows":
                material = "lamp" if i % 12 not in (0, 1) and dice(i, k) > 0.30 else "dark"
            elif kind == "inner":
                material = "glow" if i % 24 == 12 else "dark" if i % 4 == 0 else "hull2"
            elif kind == "accent" and i % 12 not in (4, 5, 6, 7):
                material = "hull2"
            elif kind == "hull" and i % 24 == 0:
                material = "dark"
            out_r, out_z = (r0 + r1) / 2 - 166, (z0 + z1) / 2
            c, s = (c0 + c1) / 2, (s0 + s1) / 2
            part.quad(material, vec(r0 * c0, r0 * s0, RING_AT + z0), vec(r0 * c1, r0 * s1, RING_AT + z0), vec(r1 * c1, r1 * s1, RING_AT + z1),
                      vec(r1 * c0, r1 * s0, RING_AT + z1), vec(out_r * c, out_r * s, out_z))
    # The hub and four spokes.
    part.loft([disc(r, RING_AT + z, 24) for r, z in ((32, -13), (39, -11), (39, 11), (32, 13))], lambda k, i: "hull2" if k != 1 else "accent" if i % 6 == 0 else "hull")
    for i in range(4):
        angle = math.tau * i / 4
        out, across = vec(math.cos(angle), math.sin(angle), 0), vec(-math.sin(angle), math.cos(angle), 0)
        stops = [38, 60, 64, 128, 132, 155]
        rings = [[out * r + across * a * 5 + vec(0, 0, RING_AT + b * 5) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))] for r in stops]
        part.loft(rings, lambda k, i: ("hull2", "accent", "hull", "accent", "hull2")[k])
    return part


def tower():
    part = Part("Tower")
    top = SHELL[1]
    part.box("hull2", (0, top + 7, -120), (46, 16, 62), skip=("-y",))
    # The control room, with windows all around.
    for axis, x, z, width in ((0, 0, -103, 30), (0, 0, -137, 30), (1, 15, -120, 34), (1, -15, -120, 34)):
        out = vec(0, 0, z + 120) if axis == 0 else vec(x, 0, 0)
        along = vec(1, 0, 0) if axis == 0 else vec(0, 0, 1)
        start = vec(x, top + 15, z) - along * width / 2
        part.grid(start, along, vec(0, 1, 0), cuts(0, width, 5.0), [0, 8, 12, 24, 28, 36], out, lambda i, j: "lamp" if j in (1, 3) and dice(i, j, x, z) > 0.2 else "dark" if j in (1, 3) else "hull")
    part.box("hull2", (0, top + 53, -120), (38, 4, 42))
    part.box("dark", (0, top + 82, -126), (4, 56, 4), skip=("-y",))
    for y, width in ((70, 26), (84, 18), (98, 10)):
        part.box("hull2", (0, top + y, -126), (width, 2, 2))
    part.box("lamp", (0, top + 112, -126), (5, 5, 5), skip=("-y",))
    # A dish that listens ahead.
    middle, look = vec(0, top + 68, -108), unit(vec(0.35, 0.55, 0.8))
    right = unit(np.cross(vec(0, 1, 0), look))
    up = np.cross(look, right)
    bowl = [[middle + look * z + (right * math.cos(math.tau * i / 16) + up * math.sin(math.tau * i / 16)) * r for i in range(16)] for r, z in ((1.5, 0), (9, 1.6), (15, 5))]
    for inside in (True, False):
        for k in range(2):
            for i in range(16):
                j = (i + 1) % 16
                part.quad("hull" if inside else "hull2", bowl[k][i], bowl[k][j], bowl[k + 1][j], bowl[k + 1][i], look if inside else -look)
    part.box("dark", (0, top + 60, -112), (3, 14, 3))
    return part


def tanks():
    part = Part("Tanks")
    profile = [(-272, 0.01), (-270, 9), (-262, 16.5), (-250, 17), (-246, 17), (-230, 17), (-226, 17), (-214, 16.5), (-206, 9), (-204, 0.01)]
    for i in range(4):
        angle = math.tau * i / 4
        x, y = 54 * math.cos(angle), 54 * math.sin(angle)
        part.loft([disc(r, z, 16, x, y) for z, r in profile], lambda k, i: "accent" if k in (3, 5) else "hull")
        part.box("dark", (x * 0.72, y * 0.72, -238), (18 if abs(x) > 1 else 6, 18 if abs(y) > 1 else 6, 26))
    return part


def solar():
    """Two wings of solar panels on a boom behind the ring."""
    part = Part("Solar")
    turn, z = math.radians(24), -385
    c, s = math.cos(turn), math.sin(turn)
    across = vec(0, -s, c)  # the short way over a panel
    face = vec(0, c, s)
    for side in (-1, 1):
        part.box("hull2", (side * 146, 0, z), (232, 5, 5), turn, skip=("-x" if side > 0 else "x",))
        for k in range(3):
            left = side * (58 + k * 68) if side > 0 else side * (58 + k * 68) - 60
            for wing in (-1, 1):
                start = vec(left, 0, z) + across * (5 if wing > 0 else -47)
                us = [0, 1.5] + [1.5 + 19 * n for n in range(1, 4)] + [60]
                vs = [0, 1.5] + [1.5 + 13 * n for n in range(1, 4)] + [42]
                for up in (1, -1):
                    part.grid(start + face * 0.9 * up, vec(1, 0, 0), across, us, vs, face * up,
                              lambda i, j: "hull2" if i in (0, 4) or j in (0, 4) else "cells" if (i + j) % 2 else "dark")
                middle = start + vec(30, 0, 0) + across * 21
                part.box("hull2", middle, (60, 1.8, 42), turn, skip=("y", "-y"))
    return part


def front_from_inside(part):
    """The wall around the opening, as seen from the bay. The doors close in front of it."""
    w, h, cut = OPENING
    wide, high = BAY
    back = vec(0, 0, -1)
    for side in (-1, 1):
        part.grid(vec(side * w, -high, SEAL), vec(side, 0, 0), vec(0, 1, 0), [0, 8.5, wide - w], cuts(0, 2 * high, 8.5), back, lambda i, j: "dark" if (i + j) % 3 == 0 else "hull2")
        part.grid(vec(-w, side * h, SEAL), vec(1, 0, 0), vec(0, side, 0), cuts(0, 2 * w, 12.0), [0, high - h], back, lambda i, j: "hull2" if i % 2 else "dark")
        for up in (-1, 1):
            corner = vec(side * w, up * h, SEAL)
            part.quad("dark", corner, corner - vec(side * cut, 0, 0), corner - vec(0, up * cut, 0), corner - vec(0, up * cut, 0), back)


def doors():
    """Three leaves on each side that slide over each other. Then they are pushed against the opening,
    side by side. Each has its origin in its own middle, and bay.gd puts it in place."""
    parts = []
    for name in ("DoorPort", "DoorStarboard"):
        for k in range(3):
            part = Part(f"{name}{k}")
            edge = 1 if name == "DoorPort" else -1  # the side that meets the other door
            rows = cuts(0, 64, 6.4)
            columns = [0, 3.4, 9.5, 19] if edge < 0 else [0, 9.5, 15.6, 19]
            strip = 0 if edge < 0 else 2

            def paint(i, j, k=k, strip=strip):
                if i == strip:
                    return ("accent" if j % 2 else "dark") if k == 0 else "dark"
                return "hull" if (j // 2 + i) % 3 == 0 else "hull2"

            part.grid(vec(-9.5, -32, 1), vec(1, 0, 0), vec(0, 1, 0), columns, rows, vec(0, 0, 1), paint)
            part.box("dark", (0, 0, 0), (19, 64, 2), skip=("z", "-z"))

            # The side that one sees from inside: plates between strong ribs, lamps, and a stripe where the
            # two sides of the door meet.
            def inside(i, j, k=k, strip=strip):
                if i == strip:
                    return ("accent" if j % 2 else "dark") if k == 0 else "dark"
                if j in (3, 6) and i == 1:
                    return "lamp"
                return "hull" if (j + i + k) % 3 == 0 else "hull2"

            part.grid(vec(-9.5, -32, -1), vec(1, 0, 0), vec(0, 1, 0), columns, rows, vec(0, 0, -1), inside)
            for y in (-25.6, -12.8, 0.0, 12.8, 25.6):
                part.box("hull", (0, y, -1.45), (18.4, 1.7, 0.9), skip=("z",))
            part.box("hull2", (edge * -7.6, 0, -1.35), (2.2, 63.0, 0.7), skip=("z",))
            parts.append(part)
    return parts


def barrier():
    part = Part("Barrier")
    corners = [vec(x, y, 0) for x, y in oblong(*OPENING)]
    for i in range(1, 7, 2):
        part.quad("glow", corners[0], corners[i], corners[i + 1], corners[min(i + 2, 7)], vec(0, 0, 1))
    return part


def buoys():
    part = Part("Buoys")
    for z in range(60, 361, 50):
        for x in (-70, 70):
            for y in (-34, 34):
                middle, r = vec(x, y, z), 1.8
                square = [middle + vec(a, 0, b) * r for a, b in ((1, 0), (0, 1), (-1, 0), (0, -1))]
                for tip in (1, -1):
                    for i in range(4):
                        a, b, c = square[i], square[(i + 1) % 4], middle + vec(0, tip * r * 1.5, 0)
                        part.quad("glow", a, b, c, c, (a + b + c) / 3 - middle)
    return part


# ------------------------------------------------------------------------ writing

def stitch(points, normals, owners):
    """Sews the walls of a part together. A corner in the middle of somebody else's edge never lies on that
    edge exactly, so now and then one can look through between them for a moment, always somewhere else. So
    every edge gets a corner wherever there is one. Takes and returns triangles: their corners, the normals
    there, and a number for each of them that is kept."""
    while True:
        corners = np.unique(points.reshape(-1, 3), axis=0)
        done, again = [], False
        for triangle, normal, owner in zip(points, normals, owners):
            extra = []
            for k in range(3):
                a, along = triangle[k], triangle[(k + 1) % 3] - triangle[k]
                low, high = np.minimum(a, a + along) - 0.003, np.maximum(a, a + along) + 0.003
                near = corners[((corners >= low) & (corners <= high)).all(1)]
                share = (near - a) @ along / (along @ along)
                away = np.linalg.norm(near - a - share[:, None] * along, axis=1)
                found = (away < 0.003) & (share * np.linalg.norm(along) > 0.01) & ((1 - share) * np.linalg.norm(along) > 0.01)
                extra.append(sorted(zip(share[found], map(tuple, near[found]))))
            again = again or any(extra)
            waiting = [(triangle, normal, extra)]
            while waiting:
                (a, b, c), (na, nb, nc), (ab, bc, ca) = waiting.pop()
                if ab:  # cut it in two at a corner in the middle of this edge
                    share, middle = ab[len(ab) // 2]
                    before = [(s / share, p) for s, p in ab if s < share]
                    after = [((s - share) / (1 - share), p) for s, p in ab if s > share]
                    middle, n = np.array(middle), unit(na + (nb - na) * share)
                    waiting += [((a, middle, c), (na, n, nc), (before, [], ca)), ((middle, b, c), (n, nb, nc), (after, bc, []))]
                elif bc or ca:  # the same for the next edge
                    waiting.append(((b, c, a), (nb, nc, na), (bc, ca, ab)))
                else:
                    done.append(((a, b, c), (na, nb, nc), owner))
        points, normals, owners = np.array([d[0] for d in done]), np.array([d[1] for d in done]), [d[2] for d in done]
        if not again:
            return points, normals, owners


def write_model(path, parts, paints=MATERIALS, title="SpaceStation", tool="tools/build_station.py", spots=()):
    """Writes a binary glTF file with a node for each part. `spots` are empty nodes that only
    mark a place: a name, where it is, which way it is turned and how large it is."""
    blob = bytearray()
    names = list(paints)
    materials = []
    for name, (color, metallic, roughness, light) in paints.items():
        material = {"name": name, "pbrMetallicRoughness": {"baseColorFactor": [*color, 1.0], "metallicFactor": metallic, "roughnessFactor": roughness}}
        if light:
            material["emissiveFactor"] = list(light)
        materials.append(material)
    doc = {"asset": {"version": "2.0", "generator": tool}, "scene": 0, "scenes": [{"name": title, "nodes": list(range(len(parts) + len(spots)))}],
           "nodes": [], "meshes": [], "accessors": [], "bufferViews": [], "materials": materials}

    def store(array, kind, number, target):
        while len(blob) % 4:
            blob.append(0)
        raw = array.tobytes()
        doc["bufferViews"].append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(raw), "target": target})
        blob.extend(raw)
        accessor = {"bufferView": len(doc["bufferViews"]) - 1, "componentType": number, "count": len(array), "type": kind}
        if kind == "VEC3":
            accessor["min"], accessor["max"] = array.min(axis=0).tolist(), array.max(axis=0).tolist()
        doc["accessors"].append(accessor)
        return len(doc["accessors"]) - 1

    total = 0
    for part in parts:
        primitives = []
        owners = [name for name in names for _ in range(len(part.points.get(name, [])) // 3)]
        points, normals, owners = stitch(np.round(np.array([p for name in names for p in part.points.get(name, [])], np.float64), 3).reshape(-1, 3, 3),
                                         np.array([n for name in names for n in part.normals.get(name, [])], np.float64).reshape(-1, 3, 3), owners)
        owners = np.array(owners)
        for name in names:
            mine = owners == name
            if not mine.any():
                continue
            rows = np.hstack([points[mine].reshape(-1, 3).astype(np.float32), np.round(normals[mine].reshape(-1, 3).astype(np.float32), 4)])
            table, order = np.unique(rows, axis=0, return_inverse=True)
            attributes = {"POSITION": store(table[:, :3].copy(), "VEC3", 5126, 34962), "NORMAL": store(table[:, 3:].copy(), "VEC3", 5126, 34962)}
            indices = store(order.reshape(-1).astype(np.uint32), "SCALAR", 5125, 34963)
            primitives.append({"attributes": attributes, "indices": indices, "material": names.index(name)})
            total += len(rows) // 3
        doc["meshes"].append({"name": part.name, "primitives": primitives})
        node = {"name": part.name, "mesh": len(doc["meshes"]) - 1}
        if np.any(part.origin):
            node["translation"] = part.origin.tolist()
        doc["nodes"].append(node)
    for name, place, turn, size in spots:
        doc["nodes"].append({"name": name, "translation": list(place), "rotation": list(turn), "scale": [size] * 3})

    while len(blob) % 4:
        blob.append(0)
    doc["buffers"] = [{"byteLength": len(blob)}]
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    with open(path, "wb") as file:
        file.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(text) + 8 + len(blob)))
        file.write(struct.pack("<II", len(text), 0x4E4F534A) + text)
        file.write(struct.pack("<II", len(blob), 0x004E4942) + bytes(blob))
    print(f"{path.name}: {total} triangles in {len(parts)} parts, {path.stat().st_size // 1024} KB")


if __name__ == "__main__":
    write_model(MODEL, [hangar(), core(), ring(), tower(), tanks(), solar(), barrier(), buoys(), *doors()])
