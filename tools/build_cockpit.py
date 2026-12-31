"""Builds the Pilot's cockpit.

    python3 tools/build_cockpit.py          (needs Python 3 with numpy)

Overwrites assets/models/cockpit.glb and stations/pilot/cockpit.tscn, so make
changes to the cockpit here rather than in those two files. Godot picks up the
result the next time its window gets focus.

It is a fighter jet's cabin: a head-up display on top of the dashboard, a
multi-function screen on each side, three round dials, a keypad, a panel with the crew's
stations overhead, and a slim canopy that comes to a point like an arrowhead.

Everything in it is about flying. How the shields, the engines and the reactor are doing is
for the rest of the crew to call out, so there is nothing about that in here. There is no
horizon either, because there is no up in space.

The pilot's eyes are at the origin, looking along -Z, with +Y up and +X to
starboard. The dashboard has three surfaces, a middle and two wings, and everything on them
is placed in meters by on_middle() and on_wing(). Most other things are placed by the pixel
they cover on a 1280 x 720 screen, which Frame.spot() turns into a place on a surface.

In the end it prints whether anything on the dashboard covers something else, as seen from
where the pilot sits. So move things around until it says that nothing does.

What ends up in the model:
  Cabin, Details        everything solid, painted by vertex color and drawn by
                        cockpit_solid.gdshader, which also adds two small lamps.
                        Details are the parts that are too small to cast a shadow
  Lamps, Halos          lights and the glow around them; cockpit_lamps.gdshader
                        and cockpit_halos.gdshader make them blink
  Glass                 the head-up display's glass and reflections in the canopy
  Dials, Screens,       drawn by the shaders of the same name, with readings from
  Plates                stations/pilot/cockpit.gd
  ThrottleLever, Stick  moved by cockpit.gd
"""
import json
import math
import re
import struct
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
MODEL = ROOT / "assets/models/cockpit.glb"
SCENE = ROOT / "stations/pilot/cockpit.tscn"
SCRIPT = ROOT / "stations/pilot/cockpit.gd"

# Change the seed for another random mix of keys, switches and lights.
rng = np.random.default_rng(7)
# The share of the keys that are lit, from 0 to 1. They stay lit. The only lights
# that blink are the ones that ask for it, which are easy to find: search for
# blinks and FLASH below.
GLOWING_KEYS = 0.22
# How fast those blink, in blinks per second.
CALM, QUICK = 0.7, 1.8


def vec(*p):
    return np.array(p, float)


def unit(v):
    return v / np.linalg.norm(v)


# ------------------------------------------------------- the shape of the cabin

EDGE = -0.262                   # height of the dashboard's top edge
TIP = vec(0, -0.372, -1.98)     # where the deck in front comes to a point
APEX = vec(0, 0.545, -1.16)     # top of the windshield frame
BOW_APEX = vec(0, 0.50, -0.62)  # top of the canopy bow over the pilot's head
PANEL_TILT = math.radians(20)   # how far the dashboard leans back
FLOOR = -0.86                   # the dashboard ends here, below the view


def inner(side):
    """Where the middle of the dashboard meets one of its wings."""
    return vec(side * 0.352, EDGE, -1.02)


def outer(side):
    """The far end of a wing of the dashboard."""
    return vec(side * 0.870, EDGE, -0.70)


def foot(side):
    """Lower end of the windshield frame."""
    return vec(side * 1.080, -0.300, -1.01)


# The warning plates. cockpit.gd lights them in this order.
WARNINGS = ["LOW PWR", "PING", "TORPEDO", "BOOST", "COURSE"]


# ------------------------------------------------------------------------ colors

GRAY = (0.300, 0.318, 0.335)    # the dashboard
RAISED = (0.345, 0.365, 0.385)
FRAME = (0.215, 0.230, 0.250)   # the canopy
BLACK = (0.115, 0.122, 0.132)   # hood, screens and grips
DEEP = (0.070, 0.076, 0.085)
STEEL = (0.74, 0.79, 0.85)
DARK_STEEL = (0.36, 0.39, 0.43)
PRINT = (0.80, 0.86, 0.90)
KEYS = [(0.215, 0.228, 0.245), (0.215, 0.228, 0.245), (0.265, 0.280, 0.300), (0.40, 0.42, 0.45), (0.160, 0.170, 0.185)]
BRIGHT_KEYS = [(0.78, 0.24, 0.17), (0.86, 0.68, 0.22), (0.74, 0.78, 0.80)]
STRIPE = (0.95, 0.74, 0.12)

RED = (1.0, 0.18, 0.11)
AMBER = (1.0, 0.62, 0.16)
GREEN = (0.25, 0.95, 0.45)
BLUE = (0.28, 0.62, 1.0)
WHITE = (0.85, 0.93, 1.0)
HUD_GREEN = (0.45, 1.0, 0.58)

# How a light behaves. See cockpit_blink.gdshaderinc.
STEADY, BLINK, FLASH, ALARM = 0.0, 0.2, 0.4, 1.0


def deepen(color):
    """The shades above are quoted lighter than they come out on the screen."""
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in color)


def paint(color, shade=1.0):
    return deepen([min(1.0, x * shade) for x in color]) + (1.0,)


# ------------------------------------------------------------------------ meshes

class Mesh:
    """Triangles, each corner with a normal, a color and two sets of UVs."""

    def __init__(self, name, origin=(0, 0, 0)):
        self.name = name
        self.origin = vec(*origin)
        self.points, self.normals, self.colors, self.uv, self.uv2 = [], [], [], [], []

    def triangle(self, points, normals, colors, uv=None, uv2=(0, 0)):
        a, b, c = points
        facing = np.cross(b - a, c - a)
        if np.linalg.norm(facing) < 1e-12:
            return
        order = (0, 1, 2) if np.dot(facing, normals[0] + normals[1] + normals[2]) >= 0 else (0, 2, 1)
        for i in order:
            self.points.append(points[i] - self.origin)
            self.normals.append(normals[i])
            self.colors.append(colors[i])
            self.uv.append(uv[i] if uv else (0, 0))
            self.uv2.append(uv2)

    def face(self, points, normal, color, uv=None, uv2=(0, 0)):
        """A flat polygon in one color, or with a list of one color per corner."""
        colors = color if isinstance(color, list) else [color] * len(points)
        for i in range(1, len(points) - 1):
            pick = (0, i, i + 1)
            self.triangle([points[k] for k in pick], [normal] * 3, [colors[k] for k in pick], uv and [uv[k] for k in pick], uv2)

    def side(self, points, inside, color):
        """A flat polygon that faces away from a point inside the object."""
        center = sum(points) / len(points)
        normal = np.zeros(3)
        for i, point in enumerate(points):
            normal += np.cross(point - center, points[(i + 1) % len(points)] - center)
        if np.linalg.norm(normal) < 1e-12:
            return
        normal = unit(normal)
        self.face(points, normal if np.dot(normal, center - inside) > 0 else -normal, color)


shell, metal, mirrors, lamps, halos = Mesh("Shell"), Mesh("Metal"), Mesh("Mirrors"), Mesh("Lamps"), Mesh("Halos")
dials, screens, plates, glass = Mesh("Dials"), Mesh("Screens"), Mesh("Plates"), Mesh("Glass")


# Size of one pixel of a 1280 x 720 screen, for something one meter away.
PIXEL = math.tan(math.radians(36.0)) / 360.0


class Frame:
    """A flat work surface: x to the right, y up, z out towards the pilot."""

    def __init__(self, origin, right, up):
        self.origin = vec(*origin)
        self.right = unit(vec(*right))
        self.out = unit(np.cross(self.right, vec(*up)))
        self.up = np.cross(self.out, self.right)

    def way(self, x, y, z=0.0):
        return self.right * x + self.up * y + self.out * z

    def at(self, x, y, z=0.0):
        return self.origin + self.way(x, y, z)

    def moved(self, x, y, z=0.0, turn=0.0):
        """Another frame on this one, turned in its plane."""
        return Frame(self.at(x, y, z), self.way(math.cos(turn), math.sin(turn)), self.way(-math.sin(turn), math.cos(turn)))

    def spot(self, across, down):
        """The place on this surface, as (x, y), that is behind a pixel."""
        ray = vec((across - 640.0) * PIXEL, (360.0 - down) * PIXEL, -1.0)
        there = ray * np.dot(self.origin, self.out) / np.dot(ray, self.out) - self.origin
        return np.dot(there, self.right), np.dot(there, self.up)

    def on(self, across, down):
        """A frame centered behind a pixel, and the size of one pixel there."""
        x, y = self.spot(across, down)
        return self.moved(x, y), -self.at(x, y)[2] * PIXEL


# ----------------------------------------------------------- nothing covers anything
# Everything on the dashboard remembers which part of the screen it takes up from where the
# pilot looks, with its height. In the end check_overlaps() looks for things that cover each other.

fittings = []


def named(kind):
    """A name for the next one of its kind."""
    return f"{kind} {sum(1 for name, _, _ in fittings if name.rsplit(' ', 1)[0] == kind) + 1}"


def seen(point):
    """The pixel of a 1280 x 720 screen that a point in space is behind."""
    return 640.0 - point[0] / point[2] / PIXEL, 360.0 + point[1] / point[2] / PIXEL


def around(points):
    """The convex outline of some pixels, clockwise."""
    points = sorted(set((round(x, 4), round(y, 4)) for x, y in points))
    halves = []
    for way in (points, points[::-1]):
        half = []
        for p in way:
            while len(half) > 1 and (half[-1][0] - half[-2][0]) * (p[1] - half[-2][1]) - (half[-1][1] - half[-2][1]) * (p[0] - half[-2][0]) <= 0:
                half.pop()
            half.append(p)
        halves += half[:-1]
    return halves


def fitting(name, points, on=None):
    """Remembers something by some points around it. `on` is the name of the plate that it belongs to."""
    fittings.append((name, on, around([seen(p) for p in points])))
    return name


def solid(frame, outline, high, low=0.0):
    """The corners of something that stands on a surface."""
    return [frame.at(x, y, z) for x, y in outline for z in (low, high)]


def overlap(a, b):
    """How many pixels one outline reaches into the other. Below zero they are that far apart."""
    least = math.inf
    for one, other in ((a, b), (b, a)):
        for i, start in enumerate(one):
            along = np.subtract(one[(i + 1) % len(one)], start)
            across = np.array([along[1], -along[0]]) / max(np.linalg.norm(along), 1e-9)
            least = min(least, np.max(np.dot(one, across)) - np.min(np.dot(other, across)))
    return least


def is_free(points):
    outline = around([seen(p) for p in points])
    return all(overlap(outline, other) < 0 for _, _, other in fittings)


def check_overlaps(slack=0.3):
    found = []
    plates = {name: on for name, on, _ in fittings}

    def everything_below(name):
        return set() if name is None else {name} | everything_below(plates.get(name))

    for i, (name, on, outline) in enumerate(fittings):
        for other, other_on, other_outline in fittings[:i]:
            if name in everything_below(other_on) or other in everything_below(on) or on == other_on and on in ("hood", "in front"):
                continue
            reach = overlap(outline, other_outline)
            if reach > slack:
                found.append(f"{name} and {other} by {reach:.1f} pixels")
        plate = next((shape for other, _, shape in fittings if other == on), None)
        if plate and max(max(np.dot(outline, a) - np.max(np.dot(plate, a))) for a in (np.array([math.cos(t), math.sin(t)]) for t in np.linspace(0, math.tau, 16))) > slack:
            found.append(f"{name} reaches over the edge of {on}")
    print(f"{len(fittings)} fittings, " + ("nothing covers anything else" if not found else f"{len(found)} overlaps:\n  " + "\n  ".join(found)))


# ------------------------------------------------------------------------ shapes

def circle(steps):
    return [(math.cos(math.tau * i / steps), math.sin(math.tau * i / steps)) for i in range(steps)]


def oblong(x, y, width, height, cut=0.0):
    """A rectangle round (x, y), with its corners cut off if asked."""
    a, b = width / 2, height / 2
    if not cut:
        return [(x - a, y - b), (x + a, y - b), (x + a, y + b), (x - a, y + b)]
    return [(x - a + cut, y - b), (x + a - cut, y - b), (x + a, y - b + cut), (x + a, y + b - cut),
            (x + a - cut, y + b), (x - a + cut, y + b), (x - a, y + b - cut), (x - a, y - b + cut)]


def inset(outline, by):
    """Moves every edge of a convex outline inwards."""
    center = np.mean(outline, axis=0)
    edges = []
    for i, start in enumerate(outline):
        start, end = np.array(start, float), np.array(outline[(i + 1) % len(outline)], float)
        across = np.array([-(end - start)[1], (end - start)[0]]) / np.linalg.norm(end - start)
        if np.dot(across, center - start) < 0:
            across = -across
        edges.append((across, np.dot(across, start) + by))
    return [tuple(np.linalg.solve(np.array([edges[i - 1][0], edges[i][0]]), np.array([edges[i - 1][1], edges[i][1]]))) for i in range(len(edges))]


def prism(mesh, frame, outline, low, high, color, bevel=0.0):
    """A plate from height `low` to `high`, with sloping edges if it has a bevel."""
    top = inset(outline, bevel) if bevel else outline
    rim = high - bevel * 0.8
    inside = frame.at(*np.mean(outline, axis=0), low - 0.05)
    for i in range(len(outline)):
        j = (i + 1) % len(outline)
        if rim > low + 1e-6:
            mesh.side([frame.at(*outline[i], low), frame.at(*outline[j], low), frame.at(*outline[j], rim), frame.at(*outline[i], rim)], inside, color)
        if bevel:
            mesh.side([frame.at(*outline[i], rim), frame.at(*outline[j], rim), frame.at(*top[j], high), frame.at(*top[i], high)], inside, color)
    mesh.face([frame.at(*p, high) for p in top], frame.out, color)


def block(mesh, frame, x, y, width, height, low, high, color, bevel=0.0):
    prism(mesh, frame, oblong(x, y, width, height), low, high, color, bevel)


def turned(mesh, frame, x, y, profile, steps, color, uv2=None):
    """Spins a profile [(radius, z), ...] into a round shape. With `uv2` set it
    also gets UVs that run from -1 to 1 across it."""
    colors = color if isinstance(color, list) else [color] * (len(profile) - 1)
    widest = max(radius for radius, _ in profile)
    ring = circle(steps)
    for (r0, z0), (r1, z1), tint in zip(profile, profile[1:], colors):
        length = math.hypot(r1 - r0, z1 - z0)
        if length < 1e-9:
            continue
        outward, forward = (z1 - z0) / length, (r0 - r1) / length
        for i in range(steps):
            (c0, s0), (c1, s1) = ring[i], ring[(i + 1) % steps]
            corners = [(r0, z0, c0, s0), (r0, z0, c1, s1), (r1, z1, c1, s1), (r1, z1, c0, s0)]
            points = [frame.at(x + r * c, y + r * s, z) for r, z, c, s in corners]
            normals = [frame.way(outward * c, outward * s, forward) for _, _, c, s in corners]
            uv = None if uv2 is None else [(r * c / widest, -r * s / widest) for r, _, c, s in corners]
            for pick in ((0, 1, 2), (0, 2, 3)):
                mesh.triangle([points[k] for k in pick], [normals[k] for k in pick], [tint] * 3, uv and [uv[k] for k in pick], uv2 or (0, 0))


def sheet(corners, columns, rows, color, normal, shade):
    """A large surface split into cells so that shade can be painted on it.
    Corners go bottom left, bottom right, top right, top left."""
    bottom_left, bottom_right, top_right, top_left = corners

    def at(s, t):
        return (bottom_left * (1 - s) + bottom_right * s) * (1 - t) + (top_left * (1 - s) + top_right * s) * t

    for i in range(columns):
        for j in range(rows):
            cell = [(i / columns, j / rows), ((i + 1) / columns, j / rows), ((i + 1) / columns, (j + 1) / rows), (i / columns, (j + 1) / rows)]
            shell.face([at(*q) for q in cell], normal, [paint(color, shade(*q)) for q in cell])


def beam(start, end, width, depth, facing=None, bevel=0.010, color=FRAME, shade=1.0):
    """A bar with its wide face towards the pilot, or towards `facing`. Returns
    that face as a Frame whose x runs along the bar, and the bar's length."""
    along = unit(end - start)
    look = -(start + end) / 2 if facing is None else facing
    out = unit(look - along * np.dot(look, along))
    frame = Frame(start, along, np.cross(out, along))
    length = np.linalg.norm(end - start)
    half = width / 2
    section = [(-half, -depth), (-half, -bevel), (-half + bevel, 0), (half - bevel, 0), (half, -bevel), (half, -depth)]
    for (y0, z0), (y1, z1) in zip(section, section[1:]):
        shell.side([frame.at(0, y0, z0), frame.at(length, y0, z0), frame.at(length, y1, z1), frame.at(0, y1, z1)], frame.at(length / 2, 0, -depth / 2), paint(color, shade))
    return frame, length


def curve(start, middle, end, steps):
    """Points along a smooth curve from start to end, bent towards middle."""
    return [start * (1 - t) ** 2 + middle * 2 * t * (1 - t) + end * t ** 2 for t in (i / steps for i in range(steps + 1))]


# ---------------------------------------------------------------------- fittings

def pick(choices):
    return choices[rng.integers(len(choices))]


def light(frame, x, y, radius, color, kind=STEADY, speed=1.0, halo=4.2, on=None):
    """A small round light."""
    fitting(named("light"), solid(frame, oblong(x, y, radius * 2.9, radius * 2.9, radius * 0.85), radius * 0.8), on)
    pattern = (rng.uniform(0, 1), speed)
    tint = deepen(color) + (kind,)
    turned(metal, frame, x, y, [(radius * 1.45, 0), (radius * 1.40, radius * 0.3), (radius, radius * 0.3)], 10, paint(DARK_STEEL, 0.8))
    turned(lamps, frame, x, y, [(radius, 0), (radius * 0.72, radius * 0.62), (0, radius * 0.8)], 8, tint, pattern)
    glow(frame, x, y, radius * halo, radius * halo, radius * 0.9 + 0.004, tint, pattern)


def glow(frame, x, y, reach_x, reach_y, z, tint, pattern):
    corners = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
    halos.face([frame.at(x + a * reach_x, y + b * reach_y, z) for a, b in corners], frame.out, tint, corners, pattern)


def lit_key(frame, x, y, width, height, color, kind, speed, z=0.0):
    """A key that is a light. Adding 2 to UV2.x tells the shader so."""
    shift = rng.uniform(0, 1)
    tint = deepen(color) + (kind,)
    top = z + 0.007
    outline = oblong(x, y, width, height)
    middle = oblong(x, y, width * 0.86, height * 0.82)

    def uv(p):
        return (p[0] - x) / (width / 2), (y - p[1]) / (height / 2)

    lamps.face([frame.at(*p, top) for p in middle], frame.out, tint, [uv(p) for p in middle], (shift + 2.0, speed))
    for i in range(4):
        j = (i + 1) % 4
        lamps.face([frame.at(*outline[i], z), frame.at(*outline[j], z), frame.at(*middle[j], top), frame.at(*middle[i], top)], frame.out, tint,
                   [uv(outline[i]), uv(outline[j]), uv(middle[j]), uv(middle[i])], (shift + 2.0, speed))
    glow(frame, x, y, width * 0.95, height * 1.0, top + 0.004, tint, (shift, speed))


def plain_key(frame, x, y, width, height, z=0.0):
    color = pick(BRIGHT_KEYS) if rng.random() < 0.10 else pick(KEYS)
    block(shell, frame, x, y, width, height, z, z + 0.008, paint(color, rng.uniform(0.9, 1.1)), min(width, height) * 0.14)
    if rng.random() < 0.75:  # a line of lettering
        block(shell, frame, x + rng.uniform(-0.1, 0.1) * width, y + height * 0.12, width * rng.uniform(0.35, 0.6), height * 0.12, z + 0.008, z + 0.0083, paint(PRINT, 1.2))


def key(frame, x, y, width, height, z=0.0, glowing=GLOWING_KEYS, blinks=False, on=None):
    """A push button: a plain one, one that is lit, or one of the few that blink."""
    fitting(named("key"), solid(frame, oblong(x, y, width * 1.16, height * 1.18), z + 0.008, z), on)
    block(shell, frame, x, y, width * 1.16, height * 1.18, z, z + 0.0015, paint(DEEP))
    if blinks or rng.random() < glowing:
        color = pick([AMBER, GREEN, GREEN, WHITE, WHITE, BLUE])
        lit_key(frame, x, y, width, height, color, BLINK if blinks else STEADY, CALM, z)
    else:
        plain_key(frame, x, y, width, height, z)


def toggle(frame, x, y, size, guard=False, on=None):
    """A flick switch, up or down, sometimes under a red guard."""
    wide = size * (2.1 if guard else 1.24)
    fitting(named("switch"), solid(frame, oblong(x, y, wide, size * (2.4 if guard else 1.24)), size * (1.1 if guard else 0.5))
            + solid(frame, oblong(x, y, size * 0.6, size * 2.9), size * 1.8), on)
    turned(metal, frame, x, y, [(size * 0.62, 0), (size * 0.62, 0.002), (size * 0.42, 0.005), (0, 0.005)], 8, paint(DARK_STEEL, 1.3))
    lean = 0.62 if rng.random() < 0.6 else -0.62
    lever = Frame(frame.at(x, y, 0.004), frame.right, frame.up * math.cos(lean) - frame.out * math.sin(lean))
    turned(metal, lever, 0, 0, [(size * 0.17, 0), (size * 0.27, size * 1.35), (size * 0.30, size * 1.75), (size * 0.18, size * 1.95), (0, size * 2.0)], 8, paint(STEEL, 1.1))
    if guard:
        for side in (-1, 1):
            block(shell, frame, x + side * size * 0.95, y, size * 0.2, size * 2.4, 0, size * 1.1, paint((0.72, 0.16, 0.12)))


def knob(frame, x, y, radius, on=None):
    fitting(named("knob"), solid(frame, oblong(x, y, radius * 2.24, radius * 2.24, radius * 0.65), radius), on)
    turned(metal, frame, x, y, [(radius * 1.12, 0), (radius * 1.12, 0.002), (radius, 0.004), (radius * 0.9, radius * 0.85), (radius * 0.78, radius), (0, radius)], 14, paint(BLACK, 1.5))
    block(shell, frame.moved(x, y, radius, rng.uniform(-2.2, 2.2)), 0, radius * 0.45, radius * 0.16, radius * 0.62, 0.0, 0.0008, paint((0.92, 0.95, 0.98)))


def digit(frame, x, y, height, number):
    """A digit made of seven strokes, small enough to be printed on a key."""
    w, h, line = height * 0.52, height, height * 0.15
    strokes = {"a": (0, h / 2, w, line), "b": (w / 2, h / 4, line, h / 2), "c": (w / 2, -h / 4, line, h / 2), "d": (0, -h / 2, w, line),
               "e": (-w / 2, -h / 4, line, h / 2), "f": (-w / 2, h / 4, line, h / 2), "g": (0, 0, w, line)}
    for name in ["abcdef", "bc", "abged", "abgcd", "fgbc", "afgcd", "afgedc", "abc", "abcdefg", "abcdfg"][number]:
        sx, sy, sw, sh = strokes[name]
        block(shell, frame, x + sx, y + sy, sw, sh, 0, 0.0003, paint(PRINT, 1.25))


def screw(frame, x, y, radius, on=None):
    if on:
        fitting(named("screw"), solid(frame, oblong(x, y, radius * 2, radius * 2, radius * 0.58), radius * 0.6), on)
    turned(metal, frame, x, y, [(radius, 0), (radius, radius * 0.25), (radius * 0.7, radius * 0.45), (0, radius * 0.45)], 8, paint(STEEL, 0.62))
    block(shell, frame.moved(x, y, 0, rng.uniform(0, math.pi)), 0, 0, radius * 1.5, radius * 0.34, radius * 0.45, radius * 0.6, paint(DEEP))


def screwed_plate(frame, width, height, color=RAISED, kind="plate"):
    """A raised plate with a screw in each corner. Returns a Frame on top of it and its name."""
    outline = oblong(0, 0, width, height, 0.009)
    prism(shell, frame, outline, 0, 0.005, paint(color), 0.003)
    name = fitting(named(kind), solid(frame, outline, 0.005))
    top = frame.moved(0, 0, 0.005)
    for x in (-1, 1):
        for y in (-1, 1):
            screw(top, x * (width / 2 - 0.0070), y * (height / 2 - 0.0070), 0.0028, name)
    return top, name


def key_block(frame, columns, rows, across, down, width, height, on=None, glowing=GLOWING_KEYS, blinks=None):
    """Keys in rows and columns, `across` and `down` apart. No two that are next to each other are
    lit, or their light would run together. `blinks` is the (column, row) of one that does."""
    lit = set()
    for row in range(rows):
        for column in range(columns):
            alone = not any((column + a, row + b) in lit for a in (-1, 0, 1) for b in (-1, 0, 1))
            shines = (column, row) == blinks or (alone and rng.random() < glowing * 1.7)
            if shines:
                lit.add((column, row))
            key(frame, (column - (columns - 1) / 2) * across, ((rows - 1) / 2 - row) * down, width, height, 0.0, 1.0 if shines else 0.0, (column, row) == blinks, on)


def striped_handle(frame, px, color):
    """A pull handle in warning stripes, on two posts."""
    fitting(named("handle"), solid(frame, oblong(1.5 * px, 0, 50 * px, 9 * px), 18 * px, 11 * px))
    for side in (-1, 1):
        block(shell, frame, side * 15 * px, 0, 5 * px, 7 * px, 0, 12 * px, paint(DARK_STEEL))
    bar = frame.moved(0, 0, 11 * px)
    half, slant = 4.5 * px, 3 * px
    for i in range(9):
        left, right = (i - 4.5) * 5.2 * px, (i - 3.5) * 5.2 * px
        prism(shell, bar, [(left, -half), (right, -half), (right + slant, half), (left + slant, half)], 0, 7 * px, paint(color if i % 2 else DEEP))


# ------------------------------------------------------- dials, screens, lettering

dial_names, labels = [], []


def label(name, frame, x, y, text, size, color=(0.78, 0.84, 0.88), z=0.003, on=None, longest=None):
    """Real text, added to the scene as a Label3D. `longest` is what it can say later on."""
    fitting(f"text {longest or text}", solid(frame, oblong(x, y, size * 0.65 * len(longest or text), size * 0.74), z), on)
    labels.append((name, frame, frame.at(x, y, z), text, size, color))


def bezel(frame, x, y, radius, steps, scale=1.0):
    profile = [(1.24, 0), (1.24, 0.006), (1.15, 0.012), (1.04, 0.012), (0.99, 0.004)]
    turned(metal, frame, x, y, [(radius * r, z * scale) for r, z in profile], steps, [paint(BLACK), paint(DARK_STEEL, 1.1), paint(BLACK, 1.5), paint(DEEP)])


def dial(frame, radius, name, text, on=None):
    """A working dial in the middle of a frame, with its name below it. The name must also be in DIALS
    in cockpit.gd."""
    bezel(frame, 0, 0, radius, 36)
    whole = fitting(f"dial {name}", solid(frame, [(radius * 1.24 * c, radius * 1.24 * s) for c, s in circle(16)], 0.012), on)
    dials.face([frame.at(c * radius, s * radius, 0.004) for c, s in circle(36)], frame.out, (1, 1, 1, 1), [(c, -s) for c, s in circle(36)],
               (len(dial_names), 30))
    dial_names.append(name)
    label(name + "Label", frame, 0, -radius * 1.24 - 0.0125, text, 0.0185, on=on)
    label(name + "Value", frame, 0, -radius * 0.62, "0", radius * 0.42, (0.95, 0.98, 1.0), 0.006, whole, "-100")


# What a screen shows. See cockpit_screens.gdshader.
RADAR, NAV, CREW = 0, 1, 2


def lamp_panel(frame, colors, across, down, blinks):
    """Small lights in rows on a dark plate. `colors` has a list for each row, and `blinks` is the
    (column, row) of the one that flashes."""
    columns, rows = len(colors[0]), len(colors)
    top, name = screwed_plate(frame, columns * across + 0.016, rows * down + 0.012, BLACK, "lamp panel")
    for row in range(rows):
        for column in range(columns):
            flashes = (column, row) == blinks
            light(top, (column - (columns - 1) / 2) * across, ((rows - 1) / 2 - row) * down, 0.0036, colors[row][column], FLASH if flashes else STEADY, QUICK if flashes else 1.0, 3.2, name)


def multi_function_screen(frame, width, shows):
    """A display with five keys on either side. `width` is that of the picture on it."""
    u = width / 128
    height = 112 * u
    outline = oblong(0, 0, 172 * u, 130 * u, 9 * u)
    prism(shell, frame, outline, 0, 9 * u, paint(BLACK, 1.1), 3 * u)
    name = fitting(named("screen"), solid(frame, outline, 9 * u))
    top = frame.moved(0, 0, 9 * u)
    prism(shell, top, oblong(0, 0, width + 7 * u, height + 7 * u, 4 * u), 0, 1.6 * u, paint(DEEP), 1.0 * u)
    picture = oblong(0, 0, width, height)
    screens.face([top.at(*p, 1.8 * u) for p in picture], top.out, (1, 1, 1, 1), [(0, 1), (1, 1), (1, 0), (0, 0)], (shows, width / height))
    fitting(named("picture"), solid(top, picture, 1.8 * u), name)
    for i in range(5):
        for side in (-1, 1):
            x, y, w, h = side * (width / 2 + 12.5 * u), (i - 2) * 20 * u, 9.5 * u, 13 * u
            fitting(named("screen key"), solid(top, oblong(x, y, w * 1.16, h * 1.16), 4.4 * u), name)
            block(shell, top, x, y, w * 1.16, h * 1.16, 0, 0.5 * u, paint(DEEP, 0.6))
            block(shell, top, x, y, w, h, 0.4 * u, 4.2 * u, paint((0.30, 0.32, 0.34)), 1.3 * u)
            block(shell, top, x, y, w * 0.45, 1.3 * u, 4.2 * u, 4.4 * u, paint(PRINT))
    for x in (-1, 1):
        for y in (-1, 1):
            screw(top, x * 78 * u, y * 57 * u, 2.6 * u, name)


def warning(i, frame, width, height, size):
    """One of the warning plates that cockpit.gd lights up, with letters of this size."""
    name = fitting(named("warning plate"), solid(frame, oblong(0, 0, width + 0.006, height + 0.006), 0.006))
    block(shell, frame, 0, 0, width + 0.006, height + 0.006, 0, 0.004, paint(DEEP))
    plates.face([frame.at(*p, 0.006) for p in oblong(0, 0, width, height)], frame.out, (1, 1, 1, 1), [(-1, 1), (1, 1), (1, -1), (-1, -1)], (i, width / height))
    label("Warning%d" % i, frame, 0, 0, WARNINGS[i], size, (0.45, 0.50, 0.56), 0.0085, name)


# --------------------------------------------------------------- the dashboard
# `side` is -1 for port and 1 for starboard throughout.

def facet(start, end):
    """A flat part of the dashboard that hangs from the line between two points."""
    right = unit(end - start)
    level = np.cross(right, vec(0, 1, 0))
    normal = unit((level if level[2] > 0 else -level) * math.cos(PANEL_TILT) + vec(0, 1, 0) * math.sin(PANEL_TILT))
    return Frame(start, right, np.cross(normal, right))


def crease(point, along):
    """Follows a line from the dashboard's top edge down to the floor."""
    return point + along * (FLOOR - point[1]) / along[1]


MIDDLE = facet(inner(-1), inner(1))
WINGS = {-1: facet(outer(-1), inner(-1)), 1: facet(inner(1), outer(1))}


def on_middle(x, down):
    """A frame on the middle of the dashboard, in meters from its center line and below its top edge."""
    return MIDDLE.moved(np.linalg.norm(inner(1) - inner(-1)) / 2 + x, -down)


def on_wing(side, out, down):
    """The same on a wing, in meters from where it meets the middle."""
    return WINGS[side].moved(out if side > 0 else np.linalg.norm(outer(1) - inner(1)) - out, -down)


# Where there is room. The hood covers the uppermost 3 cm. At the bottom of the screen is the list of
# keys, which begins 35 cm below the edge in the middle, and higher up towards the ends of the
# wings: 30 cm at 20 cm from the middle, 24 cm at 40 cm, and 18 cm at 60 cm. The stick and the
# throttle are in front of the far ends, from about 9 cm down.
KEY_LIST = [(8, 686), (1272, 686), (1272, 719), (8, 719)]


def dashboard():
    def shade(s, t):  # dark under the hood, and towards the floor
        return (0.42 + 0.58 * min(1.0, (1 - t) * 7.0)) * (0.62 + 0.38 * min(1.0, t * 1.6))

    seams = {side: crease(inner(side), np.cross(MIDDLE.out, WINGS[side].out)) for side in (-1, 1)}
    ends = {side: crease(outer(side), WINGS[side].up) for side in (-1, 1)}
    sheet([seams[-1], seams[1], inner(1), inner(-1)], 16, 14, GRAY, MIDDLE.out, shade)
    sheet([ends[-1], seams[-1], inner(-1), outer(-1)], 16, 14, GRAY, WINGS[-1].out, shade)
    sheet([seams[1], ends[1], outer(1), inner(1)], 16, 14, GRAY, WINGS[1].out, shade)


def keypad():
    """The keypad under the head-up display, with two readouts above it."""
    base = on_middle(0, 0.120)
    outline = oblong(0, 0, 0.344, 0.168, 0.014)
    prism(shell, base, outline, 0, 0.026, paint(BLACK, 1.2), 0.006)
    name = fitting("keypad", solid(base, outline, 0.026))
    top = base.moved(0, 0, 0.026)
    for i, longest in enumerate(("NAV 10", "GUN FIRE")):
        x = (i - 0.5) * 0.150
        block(shell, top, x, 0.0585, 0.140, 0.030, 0, 0.0024, paint(DEEP, 0.5))
        label("Readout%d" % i, top, x, 0.0585, "-", 0.0225, HUD_GREEN, 0.0044, name, longest)
    for row in range(3):
        for column in range(4):
            x, y = (column - 1.5) * 0.045, 0.022 - row * 0.037
            fitting(named("number key"), solid(top, oblong(x, y, 0.037, 0.030), 0.009), name)
            block(shell, top, x, y, 0.037, 0.030, 0, 0.009, paint((0.30, 0.32, 0.34)), 0.003)
            if column < 3:
                digit(top.moved(x, y, 0.009), 0, 0, 0.0125, row * 3 + column + 1)
            else:
                block(shell, top, x, y, 0.020, 0.003, 0.009, 0.0096, paint(PRINT))
    for side in (-1, 1):
        key_block(top.moved(side * 0.1145, -0.015), 1, 3, 0.04, 0.037, 0.031, 0.025, name, 0.5, (0, 0) if side > 0 else None)
        for y in (0.013, -0.043):
            knob(top, side * 0.1495, y, 0.0098, name)
    for x in (-1, 1):
        for y in (-1, 1):
            screw(top, x * 0.1600, y * 0.0720, 0.0044, name)


def middle_of_dashboard():
    keypad()
    # The speed is right in front of the pilot, between two blocks of keys.
    top, name = screwed_plate(on_middle(0, 0.2845), 0.620, 0.119)
    dial(top.moved(0, 0.0105), 0.0375, "Speed", "SPEED", name)
    for side in (-1, 1):
        key_block(top.moved(side * 0.176, 0), 5, 4, 0.0410, 0.0268, 0.032, 0.0195, name, blinks=(3, 1) if side < 0 else None)
        # Torpedo warning and master caution to port, boost and course to starboard.
        warning(2 if side < 0 else 3, on_middle(side * 0.259, 0.056), 0.124, 0.032, 0.0225)
        frame = on_middle(side * 0.259, 0.102)
        if side < 0:
            fitting("master caution", solid(frame, oblong(0, 0, 0.130, 0.038), 0.011))
            block(shell, frame, 0, 0, 0.130, 0.038, 0, 0.004, paint(DEEP))
            lit_key(frame, 0, 0, 0.120, 0.030, AMBER, ALARM, 1.0, 0.004)
        else:
            warning(4, frame, 0.124, 0.032, 0.0225)
        key_block(on_middle(side * 0.259, 0.149), 3, 1, 0.0455, 0.04, 0.035, 0.029, glowing=0.6)
        for i in range(5):
            light(on_middle(side * 0.259 + (i - 2) * 0.026, 0.190), 0, 0, 0.0040, [GREEN, GREEN, WHITE, BLUE, AMBER][i], halo=3.4)


def wing(side):
    """The part of the dashboard on one side, turned a little towards the pilot."""
    multi_function_screen(on_wing(side, 0.1690, 0.1470), 0.2150, RADAR if side < 0 else NAV)

    # A dial with a warning plate above it and lights below.
    warning(0 if side < 0 else 1, on_wing(side, 0.3805, 0.0480), 0.092, 0.022, 0.0170)
    dial(on_wing(side, 0.3805, 0.1155), 0.0385, "Throttle" if side < 0 else "HelmPower", "THROTTLE" if side < 0 else "HELM PWR")
    lamp_panel(on_wing(side, 0.3805, 0.2070), [[GREEN, GREEN, GREEN, WHITE], [WHITE, GREEN, BLUE, AMBER]], 0.0205, 0.0130, (3, 1))

    # The far end: keys above the pilot's hand, and a handle and switches beside it.
    top, name = screwed_plate(on_wing(side, 0.5105, 0.0628), 0.1295, 0.0595)
    key_block(top, 4, 2, 0.0275, 0.0215, 0.0210, 0.0145, name, blinks=(2, 0))
    striped_handle(on_wing(side, 0.4830, 0.1180), 0.00150, STRIPE if side < 0 else RED)
    for i in range(3):
        toggle(on_wing(side, 0.4830 + (i - 1) * 0.0265, 0.1590), 0, 0, 0.0085, i == 1 - side)


# --------------------------------------------------------- hood and canopy

def lip(point):
    """The hood sticks out over the dashboard's top edge."""
    return point * vec(0.985, 1.0, 0.955) + vec(0, 0.020, 0)


def hood():
    """The black hood over the dashboard, and the deck in front of it that runs
    out to a point under the windshield."""
    line = [lip(p) for p in (outer(-1), inner(-1), inner(1), outer(1))]
    for start, end in zip(line, line[1:]):
        along = unit(end - start)
        bar, length = beam(start - along * 0.004, end + along * 0.004, 0.044, 0.05, vec(0, 0.62, 1.0), 0.015, BLACK, 0.62)
        fitting(named("hood"), solid(bar, [(0, -0.022), (length, -0.022), (length, 0.022), (0, 0.022)], 0.0, -0.05), "hood")
    middle = [line[1], line[2], TIP]
    shell.face(middle, vec(0, 1, 0), [paint(BLACK, 0.50), paint(BLACK, 0.50), paint(BLACK, 0.32)])
    for side in (-1, 1):
        near, far = lip(inner(side)), lip(outer(side))
        for corner in ([near, far, foot(side)], [near, foot(side), TIP]):
            normal = unit(np.cross(corner[1] - corner[0], corner[2] - corner[0]))
            shell.face(corner, normal if normal[1] > 0 else -normal, [paint(BLACK, 0.50), paint(BLACK, 0.45), paint(BLACK, 0.32)])
        # The lower edge of the windshield, with slots that blow warm air at it.
        sill, length = beam(foot(side), TIP, 0.026, 0.03, vec(0, 1, 0.35), 0.006)
        for i in range(7):
            block(shell, sill, 0.14 + i * 0.13, 0, 0.085, 0.008, 0, 0.0006, paint(DEEP, 0.5))


def head_up_display():
    """The tilted pane that flight_display.gd draws on, and what projects it."""
    lean = math.radians(15)
    pane = Frame((0, 0, -1.055), (1, 0, 0), (0, math.cos(lean), math.sin(lean)))
    corners = [(502, 474), (493, 258), (522, 222), (758, 222), (787, 258), (778, 474)]
    outline = [pane.spot(*c) for c in corners]
    px = 1.055 * PIXEL
    glass.face([pane.at(*p) for p in outline], pane.out, deepen(HUD_GREEN) + (0.0,), [((a - 640) / 147, (b - 348) / 126) for a, b in corners], (0, 0))
    points = [pane.at(*p) for p in outline]
    for i, (start, end) in enumerate(zip(points, points[1:])):
        along = unit(end - start)
        beam(start - along * 0.003, end + along * 0.003, (6.0 if i in (0, 4) else 4.0) * px, 0.016, pane.out, 0.003, BLACK, 1.35)
    for side in (-1, 1):
        for down in (300, 372, 440):
            x, y = pane.spot(640 + side * (146 - (down - 258) * 0.042), down)
            screw(pane, x, y, 1.7 * px)
    # The projector sits on the hood, with its lens tilted up at the pane.
    base = Frame((0, EDGE + 0.012, -1.10), (1, 0, 0), (0, 0, -1))
    prism(shell, base, [(-0.150, -0.075), (0.150, -0.075), (0.118, 0.105), (-0.118, 0.105)], -0.03, 0.040, paint(BLACK, 1.15), 0.010)
    turned(metal, base, 0, 0.015, [(0.062, 0.040), (0.062, 0.046), (0.052, 0.048), (0.050, 0.042)], 28, paint(DARK_STEEL))
    turned(lamps, base, 0, 0.015, [(0.050, 0.043), (0, 0.045)], 28, deepen((0.20, 0.62, 0.34)) + (STEADY,), (0.5, 1.0))
    for side in (-1, 1):
        beam(pane.at(*pane.spot(640 + side * 139, 470)), vec(side * 0.150, EDGE + 0.012, -1.03), 0.020, 0.020, None, 0.004, BLACK, 1.3)


def arch(points, width, depth, rivets):
    """A curved canopy frame through a list of points, with a row of screws."""
    travelled = 0.0
    for start, end in zip(points, points[1:]):
        along = unit(end - start)
        bar, length = beam(start - along * width * 0.10, end + along * width * 0.10, width, depth, None, width * 0.22)
        for i in range(int(length / rivets) + 1):
            x = rivets * (i + 1) - travelled % rivets
            if x < length:
                screw(bar, x, 0, width * 0.085)
        travelled += length


def canopy(side):
    """The windshield frame, which comes to a point at the top, the bow just over
    the pilot's head, and a mirror between them."""
    front = curve(foot(side) + vec(0, -0.03, 0), vec(side * 0.68, 0.205, -1.11), APEX, 9)
    arch(front, 0.036, 0.035, 0.062)
    bow = curve(vec(side * 0.84, -0.34, -0.42), vec(side * 0.70, 0.40, -0.56), BOW_APEX, 10)
    arch(bow, 0.046, 0.045, 0.046)
    beam(foot(side), vec(side * 1.00, -0.255, -0.30), 0.050, 0.05, None, 0.012, BLACK, 0.7)

    # A handle to pull yourself up by.
    grab = [p * 0.985 for p in bow[3:6]]
    for start, end in ((bow[3] * 0.999, grab[0] * 0.975), (grab[0] * 0.975, grab[2] * 0.975), (grab[2] * 0.975, bow[5] * 0.999)):
        beam(start, end, 0.012, 0.010, None, 0.004, BLACK, 1.5)

    # The mirror shows the sky behind the ship.
    away = 1.02
    middle = vec(side * 222 * PIXEL, 184 * PIXEL, -1.0) * away
    level = Frame(middle, (1, 0, 0), (0, 1, 0)).moved(0, 0, 0, side * -0.42)
    px = away * PIXEL
    prism(shell, level, oblong(0, 0, 104 * px, 36 * px, 11 * px), -14 * px, 3 * px, paint(BLACK, 1.2), 2 * px)
    mirrors.face([level.at(*p, 3.4 * px) for p in oblong(0, 0, 95 * px, 27 * px, 8 * px)], level.out, (0.50, 0.55, 0.60, 1.0))
    beam(level.at(side * 8 * px, -14 * px, -6 * px), front[5] * 0.99 + vec(0, 0.01, 0), 0.016, 0.014, None, 0.003, BLACK, 1.2)

    # Two long, faint reflections in the canopy.
    for near, far, strength in ((0.24, 0.34, 0.9), (0.52, 0.56, 0.6)):
        for i in range(9):
            strip = [front[i] * (1 - near) + bow[i] * near, front[i] * (1 - far) + bow[i] * far, front[i + 1] * (1 - far) + bow[i + 1] * far, front[i + 1] * (1 - near) + bow[i + 1] * near]
            along = [(0, i / 9), (1, i / 9), (1, (i + 1) / 9), (0, (i + 1) / 9)]
            glass.face(strip, unit(-strip[0]), deepen((0.62, 0.74, 0.86)) + (1.0,), along, (strength, 0))


def overhead_panel():
    """The panel bolted to the canopy bow over the pilot's head, with a key for each
    station. crew_page.gd draws what the keys show."""
    roof = Frame((0, 0.345, -0.535), (1, 0, 0), (0, 0.90, 0.43))
    frame, px = roof.on(640, 46)
    prism(shell, frame, oblong(0, 0, 548 * px, 84 * px, 14 * px), -34 * px, 0, paint(FRAME, 1.15), 5 * px)
    prism(shell, frame, oblong(0, 0, 524 * px, 66 * px, 5 * px), 0, 1.0 * px, paint(DEEP))
    for i in range(5):
        x = (i - 2) * 103.5 * px
        prism(shell, frame, oblong(x, 0, 99 * px, 60 * px, 4 * px), 1.0 * px, 7 * px, paint(BLACK, 1.5), 2.5 * px)
        face = [(-46, -27), (46, -27), (46, 27), (-46, 27)]
        screens.face([frame.at(x + a * px, b * px, 7.2 * px) for a, b in face], frame.out, (1, 1, 1, 1),
                     [((i + (a / 46 + 1) / 2) / 5, (1 - b / 27) / 2) for a, b in face], (CREW, 92 / 54))
    for side in (-1, 1):
        for y in (-1, 1):
            screw(frame, side * 267 * px, y * 27 * px, 2.8 * px)
        # Brackets that hold it to the bow, and the cable that feeds it.
        beam(frame.at(side * 215 * px, 30 * px, -30 * px), vec(side * 0.25, 0.455, -0.60), 0.030, 0.012, None, 0.003, BLACK, 1.4)
    beam(frame.at(0, -30 * px, -30 * px), APEX * 0.99, 0.022, 0.016, None, 0.005, FRAME)


def side_wall(side):
    """The wall beside the pilot, below the edge of the canopy."""
    top_far, low_far = outer(side), crease(outer(side), WINGS[side].up)
    top_near, low_near = vec(side * 0.98, -0.255, -0.28), vec(side * 0.90, FLOOR, -0.28)
    normal = unit(np.cross(top_near - top_far, low_near - top_far))
    normal = normal if normal[0] * side < 0 else -normal
    sheet([low_far, low_near, top_near, top_far], 6, 6, GRAY, normal, lambda s, t: 0.40 + 0.35 * t)
    shell.face([outer(side), foot(side), top_near], vec(0, 1, 0), paint(BLACK, 0.5))
    # Switches and keys on it, which only show on wide screens. There are none behind the pilot's hands.
    right = (top_far - top_near) * -side
    wall = Frame(top_far, right, np.cross(normal, right))
    for row in range(6):
        for i in range(12):
            x, y = side * (0.040 + i * 0.031), -0.045 - row * 0.032
            if not is_free(solid(wall, oblong(x, y, 0.030, 0.026), 0.017)):
                continue
            if row % 3 == 1:
                toggle(wall, x, y, 0.0095, i % 5 == 2)
            else:
                key(wall, x, y, 0.024, 0.018)


def hand_controls():
    """Twin throttles and the stick, each with its origin where it pivots."""
    lever = Mesh("ThrottleLever", (-0.725, -0.548, -0.545))
    base = Frame(lever.origin, (1, 0, 0), (0, 0, -1))  # z points up
    for x in (-0.026, 0.026):
        turned(lever, base, x, 0, [(0.008, -0.03), (0.007, 0.175), (0, 0.175)], 8, paint(STEEL, 0.9))
        grip = Frame(base.at(x, 0.0, 0.205), (1, 0, 0), (0, 0.93, -0.37))
        prism(lever, grip, oblong(0, 0, 0.044, 0.078, 0.012), -0.045, 0.012, paint(BLACK, 1.35), 0.006)
        for i in range(3):
            block(lever, grip, 0, -0.022 + i * 0.010, 0.030, 0.003, 0.012, 0.0128, paint(DEEP))
        block(lever, grip, 0, 0.025, 0.020, 0.012, 0.012, 0.019, paint((0.62, 0.64, 0.66) if x > 0 else (0.72, 0.18, 0.12)), 0.003)
    block(lever, Frame(base.at(0, 0, 0.215), (1, 0, 0), (0, 0.93, -0.37)), 0, 0, 0.006, 0.060, -0.04, 0.006, paint(STRIPE))

    stick = Mesh("Stick", (0.652, -0.540, -0.545))
    base = Frame(stick.origin, (1, 0, 0), (0, 0, -1))
    turned(stick, base, 0, 0, [(0.036, -0.04), (0.032, 0.030), (0.020, 0.060), (0.013, 0.080), (0.013, 0.110)], 14, paint(BLACK, 0.8))
    turned(stick, base, 0, 0, [(0.013, 0.105), (0.026, 0.113), (0.024, 0.140), (0.020, 0.165), (0.021, 0.190), (0.027, 0.215), (0.030, 0.238), (0.024, 0.252), (0, 0.256)], 16, paint(BLACK, 1.45))
    head = Frame(base.at(0, -0.010, 0.236), (1, 0, 0), (0, 0.75, -0.66))
    prism(stick, head, oblong(0, 0.004, 0.056, 0.048, 0.012), -0.02, 0.018, paint(BLACK, 1.7), 0.006)
    turned(stick, head, -0.013, 0.010, [(0.0075, 0.018), (0.0075, 0.024), (0.0045, 0.028), (0, 0.028)], 10, paint((0.66, 0.68, 0.70)))
    turned(stick, head, 0.013, 0.012, [(0.0075, 0.018), (0.0075, 0.025), (0, 0.027)], 10, paint((0.80, 0.16, 0.11)))
    turned(stick, head, 0.004, -0.010, [(0.0060, 0.018), (0.0060, 0.023), (0, 0.024)], 10, paint((0.40, 0.42, 0.44)))
    for side in (-1, 1):  # finger grooves
        block(stick, Frame(base.at(side * 0.018, 0.012, 0.165), (0, 0, -1), (0, 1, 0)), 0, 0, 0.004, 0.03, 0, 0.012, paint(DEEP))
    for part in (lever, stick):
        fitting(part.name, [p + part.origin for p in part.points if p[2] + part.origin[2] < -0.1], "in front")
    return [lever, stick]


# ----------------------------------------------------------------------- writing

# How metallic and how rough each solid part is, and the shaders of all the others.
FINISHES = {"Shell": (0.08, 0.68), "Metal": (0.55, 0.42), "Mirrors": (1.0, 0.06), "ThrottleLever": (0.08, 0.68), "Stick": (0.08, 0.68)}
DRAWN = {"Lamps": "cockpit_lamps", "Halos": "cockpit_halos", "Dials": "cockpit_dials", "Screens": "cockpit_screens", "Glass": "cockpit_glass", "Plates": "cockpit_plates"}


# Anything smaller than this is too small for the shadow map, so it casts no shadow.
SHADOW_SIZE = 0.05
# Glows and glass are drawn after everything else in the cabin.
PRIORITIES = {"Halos": 1, "Glass": 2}
# The screens that show a drawing: a viewport for each, with its script.
PAGES = {"RadarPage": ("radar_page", 384, 336), "NavPage": ("nav_page", 384, 336), "CrewPage": ("crew_page", 1360, 160)}


def solids(mesh):
    """The corners of each solid in a mesh. Triangles that share a corner belong together."""
    leader = {}

    def leader_of(corner):
        while leader[corner] != corner:
            leader[corner] = leader[leader[corner]]
            corner = leader[corner]
        return corner

    corners = [tuple(point) for point in np.round(mesh.points, 5).tolist()]
    for corner in corners:
        leader[corner] = corner
    for i in range(0, len(corners), 3):
        for other in corners[i + 1:i + 3]:
            leader[leader_of(other)] = leader_of(corners[i])
    found = {}
    for i in range(0, len(corners), 3):
        found.setdefault(leader_of(corners[i]), []).extend(range(i, i + 3))
    return found.values()


def joined(name, meshes, fits=lambda size: True):
    """One mesh out of several, so that they are drawn in one go. `fits` can leave out
    some of the solids by their size in meters."""
    whole = Mesh(name)
    for mesh in meshes:
        points = np.array(mesh.points)
        for solid in solids(mesh):
            if fits(np.linalg.norm(np.ptp(points[solid], axis=0))):
                whole.points += [mesh.points[i] for i in solid]
                whole.normals += [mesh.normals[i] for i in solid]
                whole.colors += [mesh.colors[i] for i in solid]
                whole.uv += [FINISHES[mesh.name]] * len(solid)
                whole.uv2 += [mesh.uv2[i] for i in solid]
    whole.origin = meshes[0].origin
    return whole


def write_model(path, meshes):
    """Writes a binary glTF file with one node for each mesh."""
    blob = bytearray()
    doc = {"asset": {"version": "2.0", "generator": "tools/build_cockpit.py"}, "scene": 0, "scenes": [{"name": "Cockpit", "nodes": list(range(len(meshes)))}],
           "nodes": [], "meshes": [], "accessors": [], "bufferViews": []}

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
    for mesh in meshes:
        # One row for each corner; identical corners are shared.
        rows = np.hstack([np.round(np.array(a, np.float32), digits) for a, digits in
                          ((mesh.points, 5), (mesh.normals, 3), (mesh.colors, 4), (mesh.uv, 4), (mesh.uv2, 4))])
        table, order = np.unique(rows, axis=0, return_inverse=True)
        columns = [("POSITION", 0, 3), ("NORMAL", 3, 6), ("COLOR_0", 6, 10), ("TEXCOORD_0", 10, 12)]
        if mesh.name in DRAWN:
            columns.append(("TEXCOORD_1", 12, 14))
        attributes = {name: store(table[:, a:b].copy(), "VEC%d" % (b - a), 5126, 34962) for name, a, b in columns}
        indices = store(order.reshape(-1).astype(np.uint32), "SCALAR", 5125, 34963)
        doc["meshes"].append({"name": mesh.name, "primitives": [{"attributes": attributes, "indices": indices}]})
        node = {"name": mesh.name, "mesh": len(doc["meshes"]) - 1}
        if np.any(mesh.origin):
            node["translation"] = mesh.origin.tolist()
        doc["nodes"].append(node)
        total += len(rows) // 3

    while len(blob) % 4:
        blob.append(0)
    doc["buffers"] = [{"byteLength": len(blob)}]
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    with open(path, "wb") as file:
        file.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(text) + 8 + len(blob)))
        file.write(struct.pack("<II", len(text), 0x4E4F534A) + text)
        file.write(struct.pack("<II", len(blob), 0x004E4942) + bytes(blob))
    print(f"{path.name}: {total} triangles, {len(details.points) // 3} of them without a shadow, {len(dial_names)} dials")


def write_scene(path, meshes):
    """Writes the scene that gives the model its materials, lettering and script."""
    def numbers(values):
        return ", ".join("%.6g" % v if abs(v) > 5e-7 else "0" for v in values)

    out = ["[gd_scene format=3]", "",
           '[ext_resource type="Script" path="res://stations/pilot/cockpit.gd" id="script"]',
           '[ext_resource type="PackedScene" path="res://assets/models/cockpit.glb" id="model"]',
           '[ext_resource type="FontFile" path="res://assets/fonts/ChakraPetch-SemiBold.ttf" id="font"]',
           '[ext_resource type="Theme" path="res://ui/theme.tres" id="theme"]']
    out += [f'[ext_resource type="Script" path="res://stations/pilot/{file}.gd" id="{file}"]' for file, _, _ in PAGES.values()]
    shaders = {"Solid": "cockpit_solid", **DRAWN}
    out += [f'[ext_resource type="Shader" path="res://assets/shaders/{file}.gdshader" id="{file}"]' for file in shaders.values()]
    for name, file in shaders.items():
        out += ["", f'[sub_resource type="ShaderMaterial" id="{name}"]', f"render_priority = {PRIORITIES.get(name, 0)}", f'shader = ExtResource("{file}")']

    out += ["", '[node name="Cockpit" type="Node3D"]', 'script = ExtResource("script")', "", '[node name="Model" parent="." instance=ExtResource("model")]']
    for index, mesh in enumerate(meshes):
        out += ["", f'[node name="{mesh.name}" parent="Model" index="{index}"]', f'material_override = SubResource("{mesh.name if mesh.name in DRAWN else "Solid"}")']
        if mesh.name in DRAWN or mesh.name == "Details":
            out.append("cast_shadow = 0")
    out += ["", '[node name="Labels" type="Node3D" parent="."]']
    for name, frame, at, text, size, color in labels:
        axes = np.array([frame.right, frame.up, frame.out]).T.reshape(-1)
        out += ["", f'[node name="{name}" type="Label3D" parent="Labels"]', f"transform = Transform3D({numbers([*axes, *at])})",
                f"pixel_size = {numbers([size / 40.0])}", "double_sided = false", "render_priority = 2", f"modulate = Color({numbers(color)}, 1)",
                f'text = "{text}"', 'font = ExtResource("font")', "font_size = 40", "outline_size = 0"]
    for name, (file, width, height) in PAGES.items():
        out += ["", f'[node name="{name}" type="SubViewport" parent="."]', "disable_3d = true", "gui_disable_input = true", f"size = Vector2i({width}, {height})", "render_target_update_mode = 1",
                "", f'[node name="Page" type="Control" parent="{name}"]', 'theme = ExtResource("theme")', "layout_mode = 3", "anchors_preset = 15", "anchor_right = 1.0",
                "anchor_bottom = 1.0", "grow_horizontal = 2", "grow_vertical = 2", f'script = ExtResource("{file}")']
    out += ["", '[editable path="Model"]', ""]
    path.write_text("\n".join(out))


fittings.append(("list of keys", "in front", KEY_LIST))
hands = hand_controls()
dashboard()
hood()
middle_of_dashboard()
head_up_display()
for half in (-1, 1):
    wing(half)
    canopy(half)
    side_wall(half)
overhead_panel()
cabin = joined("Cabin", [shell, metal, mirrors], lambda size: size > SHADOW_SIZE)
details = joined("Details", [shell, metal, mirrors], lambda size: size <= SHADOW_SIZE)
everything = [cabin, details, lamps, halos, dials, screens, plates, glass] + [joined(part.name, [part]) for part in hands]

write_model(MODEL, everything)
write_scene(SCENE, everything)
check_overlaps()

# The script finds each dial by its place in the list, so the two must agree.
listed = re.search(r"const DIALS := \{\n(.*?)\n\}", SCRIPT.read_text(), re.S)
if listed and re.findall(r'^\t"(\w+)":', listed.group(1), re.M) != dial_names:
    print("DIALS in stations/pilot/cockpit.gd must list these, in this order:", ", ".join(dial_names))
