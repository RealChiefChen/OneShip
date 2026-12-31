"""Builds the drone nest.

    python3 tools/build_nest.py          (needs Python 3 with numpy)

Overwrites assets/models/drone_nest.glb, so make changes to the nest here. Godot picks up the
result the next time its window gets focus.

Everything is in meters, and the middle of the nest is at the origin. It is a ball of armor plates
around a glowing core, like a football: the twenty hexagons are plates, and the twelve pentagons are
ports that drones come out of. What ends up in the model:
  Shell          the plates, the ports and the antennas
  RingA, RingB   two rings around it. The first one turns around the X axis, and carries the other
                 one, which turns around the Y axis of the first. See world/drone_nest.gd

The core is not in here. It is a plain ball, drawn by assets/shaders/nest_core.gdshader.
"""
import math
import sys
from pathlib import Path

import numpy as np

sys.dont_write_bytecode = True  # or this would leave a folder behind in the project
from build_station import Part, dice, unit, vec, write_model

MODEL = Path(__file__).resolve().parent.parent / "assets/models/drone_nest.glb"

# Name: base color, metallic, roughness, light it gives off. The game gives GLOW another color when
# the nest is angry.
PAINTS = {
    "hull": ((0.115, 0.120, 0.135), 0.45, 0.50, None),
    "hull2": ((0.215, 0.225, 0.250), 0.55, 0.42, None),
    "dark": ((0.018, 0.020, 0.026), 0.50, 0.60, None),
    "metal": ((0.420, 0.430, 0.450), 0.85, 0.32, None),
    "accent": ((0.780, 0.330, 0.020), 0.15, 0.50, None),
    "glow": ((0.004, 0.010, 0.010), 0.00, 0.80, (0.10, 0.80, 1.00)),
    "beacon": ((0.05, 0.01, 0.01), 0.00, 0.80, (1.0, 0.16, 0.05)),
}

RADIUS = 31.0        # from the middle to the corners of the plates
RING_A = (43.0, 5.2, 2.6)   # radius, how wide and how thick
RING_B = (52.0, 3.6, 2.0)


def football():
    """The outlines of the ports and of the plates, as directions from the middle. Each one is a list of
    corners around its own middle."""
    golden = (1 + math.sqrt(5)) / 2
    corners = [vec(0, a, b * golden) for a in (1, -1) for b in (1, -1)]
    corners += [vec(a, b * golden, 0) for a in (1, -1) for b in (1, -1)] + [vec(b * golden, 0, a) for a in (1, -1) for b in (1, -1)]
    near = [[j for j in range(12) if j != i and np.linalg.norm(corners[i] - corners[j]) < 2.1] for i in range(12)]
    third = {(i, j): unit(corners[i] * 2 + corners[j]) for i in range(12) for j in near[i]}

    def in_order(points):
        middle = unit(sum(points))
        right = unit(points[0] - middle * np.dot(points[0], middle))
        up = np.cross(middle, right)
        return sorted(points, key=lambda p: math.atan2(np.dot(p, up), np.dot(p, right)))

    ports = [in_order([third[i, j] for j in near[i]]) for i in range(12)]
    plates = []
    for i in range(12):
        for j in near[i]:
            for k in near[i]:
                if i < j < k and k in near[j]:
                    plates.append(in_order([third[a, b] for a in (i, j, k) for b in (i, j, k) if a != b]))
    return ports, plates


def outline(corners, share, height):
    """A flat outline above the middle of `corners`: this share as large, and that high above them."""
    middle = unit(sum(corners))
    flat = np.dot(corners[0], middle) * RADIUS + height
    return [middle * flat + (p - middle * np.dot(p, middle)) * RADIUS * share for p in corners]


def band(part, material, one, two, out=None):
    """The strip between two outlines. `material` can depend on the side."""
    middle = (sum(one) + sum(two)) / (2 * len(one))
    up = unit(middle)
    for i in range(len(one)):
        j = (i + 1) % len(one)
        face = (one[i] + one[j] + two[i] + two[j]) / 4
        aside = face - up * np.dot(face, up)
        part.quad(material(i) if callable(material) else material, one[i], one[j], two[j], two[i], up * (1.0 if out is None else 0.35) + (aside * 0.02 if out is None else unit(aside) * out))


def fill(part, material, corners, out):
    middle = sum(corners) / len(corners)
    for i in range(len(corners)):
        part.quad(material, middle, corners[i], corners[(i + 1) % len(corners)], corners[(i + 1) % len(corners)], out)


def rod(part, material, start, end, r0, r1, steps=6):
    way = unit(end - start)
    right = unit(np.cross(way, vec(0, 1, 0) if abs(way[1]) < 0.9 else vec(1, 0, 0)))
    up = np.cross(way, right)
    rings = [[p + (right * math.cos(math.tau * i / steps) + up * math.sin(math.tau * i / steps)) * r for i in range(steps)] for p, r in ((start, r0), (end, r1))]
    part.loft(rings, lambda k, i: material)


def gem(part, material, at, size):
    axes = [vec(size, 0, 0), vec(0, size, 0), vec(0, 0, size)]
    for a in (1, -1):
        for b in (1, -1):
            for c in (1, -1):
                p, q, r = at + axes[0] * a, at + axes[1] * b, at + axes[2] * c
                part.quad(material, p, q, r, r, p + q + r - 3 * at)


def shell():
    part = Part("Shell")
    ports, plates = football()
    for n, corners in enumerate(plates):
        up = unit(sum(corners))
        top = 0.0
        main = "hull" if n % 3 else "hull2"
        # A plate with a slanted edge, a groove around the middle, and a raised lid.
        band(part, main, outline(corners, 0.935, top - 1.3), outline(corners, 0.86, top))
        band(part, lambda i, n=n: "accent" if n % 4 == 0 and i % 3 == 0 else main, outline(corners, 0.86, top), outline(corners, 0.66, top))
        band(part, "dark", outline(corners, 0.66, top), outline(corners, 0.62, top - 0.9))
        band(part, "dark", outline(corners, 0.62, top - 0.9), outline(corners, 0.55, top - 0.9))
        band(part, "metal", outline(corners, 0.55, top - 0.9), outline(corners, 0.50, top + 0.7), 0.7)
        band(part, "hull2", outline(corners, 0.50, top + 0.7), outline(corners, 0.22, top + 0.7))
        band(part, "glow", outline(corners, 0.22, top + 0.7), outline(corners, 0.17, top + 0.7))
        fill(part, "dark", outline(corners, 0.17, top + 0.7), up)
        # Its thickness, and the side that faces the core.
        band(part, "dark", outline(corners, 0.935, top - 1.3), outline(corners, 0.90, top - 5.0), 1.0)
        fill(part, "hull2", outline(corners, 0.90, top - 5.0), -up)
        # An antenna with a light at its tip.
        foot = outline(corners, 0.0, top + 0.7)[0]
        length = 4.0 + 5.0 * dice(n, 5)
        rod(part, "metal", foot, foot + up * 1.6, 1.0, 0.45)
        rod(part, "metal", foot + up * 1.6, foot + up * length, 0.22, 0.12)
        gem(part, "beacon", foot + up * (length + 0.5), 0.62)
    for n, corners in enumerate(ports):
        up = unit(sum(corners))
        top = 1.2
        # A frame around a hole, with a strip of light inside.
        band(part, "hull2", outline(corners, 0.93, top - 2.4), outline(corners, 0.88, top), 0.8)
        band(part, lambda i: "accent", outline(corners, 0.88, top), outline(corners, 0.78, top))
        band(part, "dark", outline(corners, 0.78, top), outline(corners, 0.68, top))
        for low, high, material in ((-1.0, 0.0, "metal"), (-2.4, -1.0, "glow"), (-6.0, -2.4, "dark")):
            band(part, material, outline(corners, 0.68, top + high), outline(corners, 0.68 if low > -3 else 0.74, top + low), -1.0)
        band(part, "dark", outline(corners, 0.93, top - 2.4), outline(corners, 0.90, top - 6.0), 1.0)
        for p in outline(corners, 0.83, top + 0.2):
            gem(part, "beacon", p, 0.45)
    return part


def ring(name, size, seed):
    """A ring in the XY plane with boxes on it. Strips of light run along its inner side."""
    part = Part(name)
    radius, wide, thick = size
    steps = 60
    cells = [-wide / 2, -wide * 0.14, wide * 0.14, wide / 2]
    for i in range(steps):
        a, b = (math.tau * k / steps for k in (i, i + 1))
        ways = [vec(math.cos(t), math.sin(t), 0) for t in (a, b)]
        out = unit(ways[0] + ways[1])
        for j in range(3):
            z0, z1 = cells[j], cells[j + 1]
            outer = [w * (radius + thick / 2) + vec(0, 0, z) for w, z in ((ways[0], z0), (ways[1], z0), (ways[1], z1), (ways[0], z1))]
            inner = [w * (radius - thick / 2) + vec(0, 0, z) for w, z in ((ways[0], z0), (ways[1], z0), (ways[1], z1), (ways[0], z1))]
            part.quad("accent" if j != 1 and i % 15 == 3 else "dark" if j == 1 else "hull2" if (i // 3 + seed) % 2 else "hull", *outer, out)
            part.quad("glow" if j == 1 and i % 5 else "dark", *inner, -out)
        for z in (-wide / 2, wide / 2):
            side = [w * r + vec(0, 0, z) for w, r in ((ways[0], radius - thick / 2), (ways[1], radius - thick / 2), (ways[1], radius + thick / 2), (ways[0], radius + thick / 2))]
            part.quad("metal" if i % 3 else "dark", *side, vec(0, 0, z))
    # Machines on the ring, each with a window that glows.
    for k in range(6):
        t = math.tau * (k + 0.5 + 0.18 * dice(k, seed)) / 6
        out, along = vec(math.cos(t), math.sin(t), 0), vec(-math.sin(t), math.cos(t), 0)
        large = wide * (1.25 if k % 2 else 0.95)
        block(part, out * (radius + thick * 0.2), along, out, (large * 1.5, thick * 2.6, large * 1.25), "hull", "hull2", "glow")
    return part


def block(part, middle, along, up, size, material, lid, light):
    """A box with slanted edges on both sides of the ring."""
    across = np.cross(along, up)
    half = vec(*size) / 2

    def at(x, y, z):
        return middle + along * x * half[0] + up * y * half[1] + across * z * half[2]

    rings = [[at(x * s, y, z * s) for x, z in ((1, 1), (-1, 1), (-1, -1), (1, -1))] for y, s in ((-1, 0.72), (-0.6, 1.0), (0.6, 1.0), (1, 0.72))]
    part.loft(rings, lambda k, i: material if k == 1 else lid, middle)
    for y, s, sign in ((-1, 0.72, -1), (1, 0.72, 1)):
        part.quad(lid, *[at(x * s, y, z * s) for x, z in ((1, 1), (-1, 1), (-1, -1), (1, -1))], up * sign)
        part.quad(light, *[at(x * 0.42, y * 1.02, z * 0.30) for x, z in ((1, 1), (-1, 1), (-1, -1), (1, -1))], up * sign)
    for sign in (1, -1):
        part.quad(light, *[at(x * 0.60, y * 0.34, 1.01 * sign) for x, y in ((1, 1), (-1, 1), (-1, -1), (1, -1))], across * sign)


def rings():
    inner, outer = ring("RingA", RING_A, 1), ring("RingB", RING_B, 2)
    for sign in (1, -1):
        # What each of them turns on.
        rod(inner, "metal", vec(sign * 27.5, 0, 0), vec(sign * (RING_A[0] - 1.0), 0, 0), 1.7, 1.1, 10)
        rod(inner, "hull2", vec(sign * 29.0, 0, 0), vec(sign * 33.5, 0, 0), 3.0, 2.3, 10)
        rod(outer, "metal", vec(0, sign * (RING_A[0] + 1.0), 0), vec(0, sign * (RING_B[0] - 0.8), 0), 1.2, 0.9, 10)
    return [inner, outer]


if __name__ == "__main__":
    write_model(MODEL, [shell(), *rings()], PAINTS, "DroneNest", "tools/build_nest.py")
