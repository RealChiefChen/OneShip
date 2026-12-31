"""Builds everybody who can be met in the space bar: aliens, the bartender, and the crew.

    python3 tools/build_folk.py          (needs Python 3 with numpy)

Overwrites assets/models/bar_folk.glb, so make changes to them here. Godot picks up the result the
next time its window gets focus.

Everything is in meters. Everybody stands at the origin and looks to -Z. All of them have the same
bones, no matter how many legs they seem to have, so that bar/folk.gd can move all of them. Only the
bartender is different.

The color of a corner is not a color yet, but says which of eight paints it has: skin, a second skin,
cloth, a second cloth, leather, metal, eyes, and whatever glows. bar/folk.gd picks the paints. Next to
that is how much light gets there, and how much of the second skin shows.
"""
from pathlib import Path

import numpy as np

from shapes import TAU, Mesh, ball, box, facing, grid_faces, lathe_out, save, tube, unit, vec

MODEL = Path(__file__).resolve().parent.parent / "assets/models/bar_folk.glb"

SKIN, SKIN2, CLOTH, CLOTH2, LEATHER, METAL, EYE, LIGHT, FACE = range(9)

HIPS, SPINE, CHEST, NECK, HEAD, ARM_L, FORE_L, HAND_L, ARM_R, FORE_R, HAND_R, LEG_L, SHIN_L, FOOT_L, LEG_R, SHIN_R, FOOT_R, JAW, FEEL_L, FEEL_R = range(20)
NAMES = ["Hips", "Spine", "Chest", "Neck", "Head", "ArmL", "ForeL", "HandL", "ArmR", "ForeR", "HandR", "LegL", "ShinL", "FootL", "LegR", "ShinR", "FootR", "Jaw", "FeelL", "FeelR"]
PARENTS = [-1, 0, 1, 2, 3, 2, 5, 6, 2, 8, 9, 0, 11, 12, 0, 14, 15, 4, 4, 4]

rng = np.random.default_rng(11)


def smooth(t):
    t = np.clip(t, 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


class Folk:
    """One of them: its bones, and what hangs on them."""

    def __init__(self, name, hip=0.92, torso=0.58, neck=0.09, shoulders=0.20, hips=0.10, arm=0.30, fore=0.27, foot=0.08, lean=0.0):
        self.name, self.mesh = name, Mesh(name)
        self.hip, self.torso = hip, torso
        top = hip + torso
        thigh = (hip - foot) * 0.52
        self.at = [None] * 20
        self.at[HIPS] = vec(0, hip, 0)
        self.at[SPINE] = vec(0, hip + torso * 0.33, 0)
        self.at[CHEST] = vec(0, hip + torso * 0.66, 0)
        self.at[NECK] = vec(0, top, lean * 0.5)
        self.at[HEAD] = vec(0, top + neck, lean)
        for side, first in ((-1, ARM_L), (1, ARM_R)):
            shoulder = vec(side * shoulders, hip + torso * 0.90, 0)
            elbow = shoulder + vec(side * arm * 0.16, -arm, 0)
            self.at[first], self.at[first + 1], self.at[first + 2] = shoulder, elbow, elbow + vec(side * fore * 0.06, -fore, -fore * 0.10)
        for side, first in ((-1, LEG_L), (1, LEG_R)):
            self.at[first] = vec(side * hips, hip - 0.02, 0)
            self.at[first + 1] = vec(side * hips * 1.05, hip - thigh, -0.01)
            self.at[first + 2] = vec(side * hips * 1.05, foot, 0.015)
        self.at[JAW] = self.at[HEAD] + vec(0, 0.02, -0.04)
        self.at[FEEL_L], self.at[FEEL_R] = self.at[HEAD] + vec(-0.06, 0.12, 0), self.at[HEAD] + vec(0.06, 0.12, 0)

    def bones(self):
        return [(NAMES[i], PARENTS[i], self.at[i]) for i in range(20)]

    def add(self, points, faces, paint, bone=HEAD, shade=1.0, second=0.0, flat=False, weights=None, bones=None):
        count = len(points)
        color = np.zeros((count, 4))
        color[:, 0] = paint / 255.0
        color[:, 1] = shade
        color[:, 2] = second
        color[:, 3] = 1.0
        if bones is None:
            bones, weights = np.tile([bone, 0, 0, 0], (count, 1)), np.tile([1.0, 0, 0, 0], (count, 1))
        self.mesh.add(points, faces, color, smooth=not flat, bones=bones, weights=weights)

    # --------------------------------------------------------- round shapes

    def ball(self, middle, radii, paint, bone=HEAD, columns=14, rows=9, turn=None, **more):
        points, faces = ball(vec(0, 0, 0), radii, columns, rows)
        if turn is not None:
            points = points @ np.asarray(turn).T
        self.add(points + middle, faces, paint, bone, **more)

    def tube(self, line, radii, paint, bone=HEAD, steps=8, flat_=1.0, **more):
        points, faces = tube(line, radii, steps, flat_)
        self.add(points, faces, paint, bone, **more)

    def lathe(self, profile, middle, paint, bone, steps=20, inwards=False, **more):
        points, faces = lathe_out(profile, np.asarray(middle, float), steps, inwards=inwards)
        self.add(points, faces, paint, bone, **more)

    # --------------------------------------------- the parts that everybody has

    def stack(self, rings, paint, steps=18, square=2.0, shade=None, second=None, legs=0.0, caps=(False, False), flat=False):
        """Flat rings on top of each other: (height, half the width, half the depth, how far back it is). It bends
        with the back. `legs` is how much of it moves with the legs below the hips."""
        rings = np.asarray(rings, float)
        angles = np.arange(steps) * TAU / steps
        c, s = np.cos(angles), np.sin(angles)
        bend = lambda v: np.sign(v) * np.abs(v) ** (2.0 / square)
        points = np.array([(rx * bend(a), y, rz * bend(b) + back) for y, rx, rz, back in rings for a, b in zip(c, s)])
        faces = facing(points, grid_faces(steps, len(rings), True), np.repeat(np.stack([np.zeros(len(rings) - 1), (rings[:-1, 0] + rings[1:, 0]) / 2, (rings[:-1, 3] + rings[1:, 3]) / 2], 1), steps * 2, axis=0))
        for k, use in ((0, caps[0]), (len(rings) - 1, caps[1])):
            if use:
                points = np.vstack([points, vec(0, rings[k, 0], rings[k, 3])])
                fan = np.array([(k * steps + i, k * steps + (i + 1) % steps, len(points) - 1) for i in range(steps)])
                faces = np.vstack([faces, facing(points, fan, vec(0, rings[1 if k == 0 else -2, 0], rings[k, 3]))])
        bones, weights = np.zeros((len(points), 4)), np.zeros((len(points), 4))
        y = points[:, 1]
        chain = [HIPS, SPINE, CHEST, NECK, HEAD]
        w = np.zeros((len(points), 20))
        w[:, HIPS] = 1.0
        for bone in chain[1:]:
            t = smooth((y - self.at[bone][1]) / 0.12 + 0.5)
            w *= (1.0 - t)[:, None]
            w[:, bone] += t
        if legs:
            down = smooth((self.hip - 0.01 - y) / 0.10) * legs
            right = smooth(points[:, 0] / 0.12 + 0.5)
            knee = smooth((self.at[SHIN_L][1] - y) / 0.10 + 0.5)
            w *= (1.0 - down)[:, None]
            w[:, LEG_L] += down * (1 - right) * (1 - knee)
            w[:, SHIN_L] += down * (1 - right) * knee
            w[:, LEG_R] += down * right * (1 - knee)
            w[:, SHIN_R] += down * right * knee
        order = np.argsort(-w, axis=1)[:, :4]
        bones, weights = order, np.take_along_axis(w, order, 1)
        self.add(points, faces, paint, shade=1.0 if shade is None else np.repeat(np.append(shade, []), steps)[:len(points)] if np.ndim(shade) == 1 and len(np.repeat(shade, steps)) >= len(points) else 1.0,
                 second=0.0 if second is None else second(points), flat=flat, bones=bones, weights=weights)

    def limb(self, first, radii, paint, steps=9, start=0.0, end=1.0, second=None, flat=False, tip=0.0):
        """An arm or a leg from the bone `first` to the one after the next. `start` and `end` say which part of it, and
        `radii` are for points that are spread out evenly on that part."""
        a, b, c = self.at[first], self.at[first + 1], self.at[first + 2]
        c = c + unit(c - b) * tip
        one, other = np.linalg.norm(b - a), np.linalg.norm(c - b)
        count = max(len(radii), 9)
        radii = np.interp(np.linspace(0, 1, count), np.linspace(0, 1, len(radii)), radii)
        s = (start + (end - start) * np.linspace(0, 1, count)) * (one + other)
        # Rounded at the joint, so that it bends nicely.
        line = np.array([a + (b - a) * min(x / one, 1.0) if x <= one else b + (c - b) * (x - one) / other for x in s])
        points, faces = tube(line, radii, steps)
        along = np.append(np.repeat(s, steps), [s[0], s[-1]])
        t = smooth((along - one) / 0.10 + 0.5)
        last = smooth((along - one - other) / 0.06 + 0.5)
        bones = np.tile([first, first + 1, first + 2, 0], (len(points), 1))
        weights = np.stack([(1 - t), t * (1 - last), t * last, np.zeros(len(points))], 1)
        self.add(points, faces, paint, second=0.0 if second is None else second(points), flat=flat, bones=bones, weights=weights)

    def hand(self, first, size, paint=SKIN, fingers=3, length=1.0, flat=False):
        at, side = self.at[first + 2], np.sign(self.at[first + 2][0])
        self.ball(at + vec(0, -size * 0.75, 0), (size * 0.55, size * 0.95, size * 0.80), paint, first + 2, 9, 6, flat=flat)
        for k in range(fingers):
            z = (k - (fingers - 1) / 2.0) * size * 1.15 / max(fingers - 1, 1)
            base = at + vec(0, -size * 1.35, z)
            self.tube([base, base + vec(-side * size * 0.12, -size * 0.65 * length, 0), base + vec(-side * size * 0.42, -size * 1.15 * length, 0)], [size * 0.27, size * 0.25, size * 0.16], paint, first + 2, 6, flat=flat)
        thumb = at + vec(-side * size * 0.15, -size * 0.45, -size * 0.75)
        self.tube([thumb, thumb + vec(-side * size * 0.35, -size * 0.45, -size * 0.35), thumb + vec(-side * size * 0.6, -size * 0.85, -size * 0.25)], [size * 0.27, size * 0.24, size * 0.16], paint, first + 2, 6, flat=flat)

    def shoe(self, first, size, paint=LEATHER, flat=False):
        at = self.at[first + 2]
        points, faces = ball(vec(0, 0, 0), (size * 0.52, size * 0.50, size * 1.15), 12, 8)
        points[:, 1] = np.maximum(points[:, 1], -size * 0.20)
        self.add(points + vec(at[0], size * 0.20, at[2] - size * 0.45), faces, paint, first + 2, flat=flat)

    def eye(self, middle, radius, look=(0, 0, -1), iris=LIGHT, pupil=0.55, lid=None, bone=HEAD):
        """A ball with a glowing iris and a dark hole in it."""
        look = unit(look)
        self.ball(middle, radius, EYE, bone, 12, 8)
        side = unit(np.cross(look, vec(0, 1, 0)))
        up = np.cross(side, look)
        angles = np.arange(12) * TAU / 12
        for outer, inner, paint, rise in ((0.62, 0.62 * pupil, iris, 1.0),):
            ring = np.array([middle + (side * np.cos(a) + up * np.sin(a)) * radius * r + look * radius * (np.sqrt(1 - r * r) + 0.03) for r in (outer, inner) for a in angles])
            self.add(ring, facing(ring, grid_faces(12, 2, True), middle), paint, bone)
        if lid is not None:
            points, faces = ball(vec(0, 0, 0), radius * 1.12, 12, 8)
            keep = points[:, 1] > radius * lid
            faces = faces[np.all(keep[faces], 1)]
            self.add(points + middle, faces, SKIN, bone)


def turn_x(a):
    return np.array([[1, 0, 0], [0, np.cos(a), -np.sin(a)], [0, np.sin(a), np.cos(a)]])


def turn_y(a):
    return np.array([[np.cos(a), 0, np.sin(a)], [0, 1, 0], [-np.sin(a), 0, np.cos(a)]])


def turn_z(a):
    return np.array([[np.cos(a), -np.sin(a), 0], [np.sin(a), np.cos(a), 0], [0, 0, 1]])


def both(paint=None):
    return ((-1.0, ARM_L, LEG_L, FEEL_L), (1.0, ARM_R, LEG_R, FEEL_R))


# ------------------------------------------------------------------- the aliens

def grey():
    """Tall and thin, with a long neck and very large eyes. Wears a robe."""
    f = Folk("Grey", hip=1.02, torso=0.52, neck=0.26, shoulders=0.155, hips=0.075, arm=0.36, fore=0.36, lean=-0.02)
    h, t = f.hip, f.hip + f.torso
    f.stack([(0.10, 0.20, 0.19, 0.02), (0.45, 0.175, 0.16, 0.01), (0.80, 0.145, 0.125, 0.0), (h, 0.125, 0.105, 0.0), (h + 0.16, 0.105, 0.085, 0.0), (h + 0.32, 0.135, 0.10, 0.0), (h + 0.44, 0.165, 0.10, 0.0), (t, 0.105, 0.075, 0.0), (t + 0.02, 0.075, 0.060, 0.0)], CLOTH, legs=0.95)
    f.stack([(h - 0.03, 0.134, 0.114, 0.0), (h + 0.03, 0.128, 0.108, 0.0)], CLOTH2)
    f.stack([(t - 0.05, 0.150, 0.100, 0.0), (t + 0.015, 0.105, 0.085, 0.0), (t + 0.05, 0.090, 0.080, 0.0), (t + 0.045, 0.070, 0.062, 0.0)], METAL)
    f.stack([(t, 0.052, 0.050, 0.0), (t + 0.10, 0.040, 0.040, -0.01), (t + 0.20, 0.040, 0.042, -0.02), (t + 0.28, 0.056, 0.060, -0.02)], SKIN)
    head = f.at[HEAD]
    f.stack([(head[1] - 0.035, 0.028, 0.030, -0.075), (head[1] - 0.005, 0.056, 0.062, -0.055), (head[1] + 0.05, 0.088, 0.098, -0.035), (head[1] + 0.12, 0.120, 0.132, -0.015), (head[1] + 0.19, 0.134, 0.152, 0.005), (head[1] + 0.26, 0.122, 0.145, 0.020), (head[1] + 0.315, 0.080, 0.100, 0.030), (head[1] + 0.335, 0.030, 0.040, 0.034)], SKIN, 20, caps=(True, True), second=lambda p: smooth((p[:, 1] - head[1] - 0.17) / 0.14) * 0.8)
    for side, arm, leg, feel in both():
        f.ball(head + vec(side * 0.066, 0.115, -0.098), (0.030, 0.052, 0.024), EYE, turn=turn_z(side * 0.55) @ turn_y(-side * 0.55), columns=16, rows=10)
        f.limb(arm, [0.056, 0.048, 0.044, 0.050, 0.066], CLOTH, end=0.88)
        f.limb(arm, [0.026, 0.022], SKIN, start=0.80)
        f.hand(arm, 0.036, SKIN, 3, 1.9)
        f.shoe(leg, 0.085)
    f.tube([head + vec(-0.020, 0.012, -0.122), head + vec(0, 0.008, -0.127), head + vec(0.020, 0.012, -0.122)], 0.004, EYE, JAW, 5)
    return f


def brute():
    """As wide as a door, with tusks. Friendlier than it looks."""
    f = Folk("Brute", hip=0.80, torso=0.76, neck=0.05, shoulders=0.36, hips=0.16, arm=0.38, fore=0.34, lean=-0.11)
    h, t = f.hip, f.hip + f.torso
    f.stack([(h - 0.14, 0.22, 0.17, 0.0), (h, 0.27, 0.21, 0.0), (h + 0.12, 0.285, 0.23, -0.01)], CLOTH2, square=2.6, legs=0.5)
    f.stack([(h + 0.10, 0.290, 0.235, -0.01), (h + 0.18, 0.293, 0.238, -0.01)], LEATHER, square=2.6)
    f.ball(vec(0, h + 0.14, -0.245), (0.065, 0.055, 0.022), METAL, HIPS, 12, 7)
    f.stack([(h + 0.17, 0.285, 0.230, -0.012), (h + 0.34, 0.325, 0.245, -0.015), (h + 0.52, 0.375, 0.255, -0.01), (h + 0.66, 0.360, 0.235, 0.0), (t, 0.250, 0.180, -0.02), (t + 0.06, 0.140, 0.120, -0.05)], SKIN, 22, square=2.4, caps=(False, True),
            second=lambda p: smooth((-p[:, 2] - 0.12) / 0.10) * smooth((0.20 - np.abs(p[:, 0])) / 0.10))
    for side, arm, leg, feel in both():  # a vest that is open at the front
        a = np.linspace(-0.42 * np.pi, 0.62 * np.pi, 11)
        rows = [(h + 0.19, 0.300, 0.245), (h + 0.36, 0.340, 0.260), (h + 0.54, 0.392, 0.272), (h + 0.68, 0.375, 0.250), (t + 0.015, 0.255, 0.195)]
        points = np.array([(side * rx * np.cos(x) ** 1.0 if np.cos(x) > 0 else side * rx * np.cos(x), y, rz * np.sin(x)) for y, rx, rz in rows for x in a])
        points[:, 0] = np.where(points[:, 0] * side < 0.0, 0.0, points[:, 0])
        faces = grid_faces(11, 5)
        faces = facing(points, faces, vec(0, h + 0.4, 0))
        y = points[:, 1]
        w = smooth((y - f.at[CHEST][1]) / 0.2 + 0.5)
        f.add(points, faces, CLOTH, bones=np.tile([SPINE, CHEST, 0, 0], (len(points), 1)), weights=np.stack([1 - w, w, 0 * w, 0 * w], 1))
        f.limb(arm, [0.150, 0.158, 0.128, 0.105, 0.128, 0.120, 0.085], SKIN, 12, second=lambda p: np.zeros(len(p)))
        f.ball(f.at[arm] + vec(side * 0.03, 0.06, 0), (0.17, 0.12, 0.17), LEATHER, arm, 14, 8)
        for k in range(3):
            angle = (k - 1) * 0.7
            base = f.at[arm] + vec(side * (0.10 + 0.02 * np.cos(angle)), 0.13, np.sin(angle) * 0.11)
            f.tube([base, base + vec(side * 0.05, 0.10, np.sin(angle) * 0.03)], [0.030, 0.004], METAL, arm, 7)
        wrist = f.at[arm + 2]
        f.tube([wrist + vec(-side * 0.0, 0.13, 0.012), wrist + vec(0, 0.03, 0.002)], [0.112, 0.100], LEATHER, arm + 1, 12)
        f.hand(arm, 0.092, SKIN, 3, 0.85)
        f.limb(leg, [0.150, 0.150, 0.115, 0.115, 0.105], CLOTH2, 12)
        f.shoe(leg, 0.175)
    head = f.at[HEAD]
    f.ball(head + vec(0, 0.095, -0.03), (0.135, 0.130, 0.150), SKIN, HEAD, 16, 10)
    f.ball(head + vec(0, 0.125, -0.125), (0.125, 0.034, 0.055), SKIN, HEAD, 14, 7, second=0.35)
    f.ball(head + vec(0, 0.005, -0.090), (0.135, 0.068, 0.125), SKIN, JAW, 16, 8, second=0.5)
    f.tube([head + vec(-0.095, 0.045, -0.165), head + vec(0, 0.040, -0.215), head + vec(0.095, 0.045, -0.165)], 0.010, EYE, JAW, 6)
    for side, arm, leg, feel in both():
        f.eye(head + vec(side * 0.055, 0.100, -0.158), 0.022, (side * 0.15, 0, -1), pupil=0.4)
        tusk = head + vec(side * 0.070, 0.030, -0.180)
        f.tube([tusk, tusk + vec(side * 0.018, 0.045, -0.035), tusk + vec(side * 0.010, 0.105, -0.040)], [0.020, 0.016, 0.003], SKIN2, JAW, 8)
        horn = head + vec(side * 0.10, 0.175, 0.0)
        f.tube([horn, horn + vec(side * 0.06, 0.05, 0.02), horn + vec(side * 0.085, 0.12, 0.0)], [0.034, 0.026, 0.004], METAL, HEAD, 8)
        f.ball(head + vec(side * 0.145, 0.09, -0.01), (0.022, 0.045, 0.036), SKIN, HEAD, 8, 6, second=0.4)
    return f


def toad():
    """Short and round, with eyes on top of its head and a very wide mouth."""
    f = Folk("Toad", hip=0.42, torso=0.46, neck=0.04, shoulders=0.215, hips=0.13, arm=0.22, fore=0.21, foot=0.05, lean=-0.03)
    h, t = f.hip, f.hip + f.torso
    belly = lambda p: smooth((-p[:, 2] - 0.06) / 0.12) * smooth((t - 0.02 - p[:, 1]) / 0.1)
    f.stack([(h - 0.12, 0.155, 0.150, 0.0), (h, 0.225, 0.215, -0.01), (h + 0.14, 0.255, 0.250, -0.025), (h + 0.28, 0.235, 0.215, -0.015), (h + 0.40, 0.195, 0.160, 0.0), (t + 0.01, 0.150, 0.130, 0.0)], SKIN, 22, second=belly, caps=(True, True), legs=0.4)
    f.stack([(h - 0.05, 0.215, 0.205, 0.0), (h + 0.06, 0.252, 0.245, -0.015), (h + 0.10, 0.262, 0.256, -0.02), (h + 0.095, 0.250, 0.244, -0.02)], CLOTH, 22, legs=0.4)
    for side, arm, leg, feel in both():  # straps
        line = [vec(side * 0.13, h + 0.10, -0.232), vec(side * 0.125, h + 0.26, -0.205), vec(side * 0.12, h + 0.40, -0.130), vec(side * 0.12, h + 0.445, 0.0), vec(side * 0.12, h + 0.36, 0.165), vec(side * 0.10, h + 0.10, 0.215)]
        f.tube(line, 0.018, CLOTH, CHEST, 6)
        f.ball(line[0] + vec(0, 0.0, -0.022), 0.016, METAL, SPINE, 8, 5)
        f.limb(arm, [0.062, 0.055, 0.045, 0.040, 0.034], SKIN, 9)
        f.hand(arm, 0.046, SKIN, 3, 1.35)
        f.limb(leg, [0.095, 0.090, 0.060, 0.050], SKIN, 10, start=0.0)
        f.shoe(leg, 0.125, SKIN)
        for k in (-1, 0, 1):
            f.ball(vec(f.at[leg + 2][0] + k * 0.045, 0.022, f.at[leg + 2][2] - 0.205), (0.024, 0.018, 0.045), SKIN, leg + 2, 8, 5)
    head = f.at[HEAD]
    f.ball(head + vec(0, 0.095, -0.03), (0.215, 0.098, 0.175), SKIN, HEAD, 20, 10, second=0.0)
    f.ball(head + vec(0, 0.035, -0.035), (0.205, 0.078, 0.172), SKIN, JAW, 20, 9, second=0.85)
    lip = [head + vec(np.sin(a) * 0.207, 0.062 + 0.018 * abs(np.sin(a)) ** 3, -0.034 - np.cos(a) * 0.176) for a in np.linspace(-1.25, 1.25, 15)]
    f.tube(lip, 0.009, EYE, JAW, 6)
    for side, arm, leg, feel in both():
        at = head + vec(side * 0.105, 0.185, -0.045)
        f.at[feel] = at + vec(0, -0.05, 0)
        f.ball(at + vec(0, -0.035, 0.01), (0.070, 0.062, 0.068), SKIN, HEAD, 12, 7)
        f.eye(at, 0.061, (side * 0.30, 0.10, -1), pupil=0.42, lid=0.30)
        f.ball(head + vec(side * 0.035, 0.125, -0.193), 0.008, EYE, HEAD, 6, 4)
    for k in range(9):
        a, b = rng.uniform(0.3, 2.8), rng.uniform(0.15, 0.6)
        f.ball(head + vec(np.cos(a) * 0.195 * np.cos(b), 0.095 + 0.090 * np.sin(b), -0.03 + np.sin(a) * 0.16 * np.cos(b)), rng.uniform(0.012, 0.022), SKIN, HEAD, 7, 5, second=0.6)
    return f


def mantis():
    """An insect with six limbs, a lot of patience, and eyes that see everything."""
    f = Folk("Mantis", hip=0.98, torso=0.60, neck=0.13, shoulders=0.165, hips=0.07, arm=0.36, fore=0.38, lean=-0.05)
    h, t = f.hip, f.hip + f.torso
    f.stack([(h - 0.10, 0.070, 0.075, 0.02), (h, 0.095, 0.095, 0.015), (h + 0.08, 0.070, 0.070, 0.0), (h + 0.16, 0.055, 0.055, 0.0)], SKIN, 14, caps=(True, False), legs=0.3)
    f.stack([(h + 0.14, 0.060, 0.058, 0.0), (h + 0.26, 0.110, 0.095, -0.01), (h + 0.42, 0.160, 0.115, -0.01), (h + 0.54, 0.150, 0.095, 0.0), (t + 0.02, 0.060, 0.050, -0.005)], SKIN, 16, second=lambda p: smooth((-p[:, 2] - 0.04) / 0.05) * 0.9)
    for k, (y, rx, rz) in enumerate(((h + 0.30, 0.138, 0.120), (h + 0.42, 0.178, 0.132), (h + 0.54, 0.168, 0.112))):  # plates on its back
        a = np.linspace(-0.06 * np.pi, 1.06 * np.pi, 15)
        points = np.array([(rx * m * np.cos(x), y + dy, rz * m * np.sin(x) - 0.005) for m, dy in ((0.94, -0.085), (1.05, -0.055), (1.0, 0.02), (0.85, 0.06)) for x in a])
        w = smooth((points[:, 1] - f.at[CHEST][1]) / 0.12 + 0.5)
        f.add(points, facing(points, grid_faces(15, 4), vec(0, y, 0)), METAL, bones=np.tile([SPINE, CHEST, 0, 0], (len(points), 1)), weights=np.stack([1 - w, w, 0 * w, 0 * w], 1))
    for k in range(6):  # the part behind it
        s = k / 5
        f.ball(vec(0, h - 0.02 - 0.30 * s, 0.10 + 0.22 * np.sin(s * 1.5)), (0.098 * (1 - 0.72 * s ** 1.5), 0.066, 0.090 * (1 - 0.7 * s ** 1.5)), SKIN, HIPS, 12, 7, second=0.75 * (k % 2))
    f.stack([(t, 0.034, 0.034, 0.0), (t + 0.08, 0.027, 0.027, -0.03), (t + 0.15, 0.036, 0.036, -0.05)], SKIN, 10)
    for side, arm, leg, feel in both():
        f.limb(arm, [0.036, 0.030, 0.026], SKIN, 8, end=0.5)
        f.limb(arm, [0.024, 0.046, 0.038, 0.020], SKIN, 8, start=0.47)
        for k in range(5):
            b, c = f.at[arm + 1], f.at[arm + 2]
            base = b + (c - b) * (0.18 + 0.15 * k)
            f.tube([base + vec(0, 0, -0.03), base + vec(0, -0.018, -0.075)], [0.009, 0.001], METAL, arm + 1, 5)
        f.hand(arm, 0.030, SKIN, 2, 2.2)
        elbow, end = vec(side * 0.21, h + 0.12, -0.12), vec(side * 0.07, h + 0.22, -0.27)
        f.tube([vec(side * 0.09, h + 0.25, -0.05), elbow, end], [0.022, 0.019, 0.012], SKIN, SPINE, 7)
        f.tube([end, end + vec(-side * 0.02, 0.02, -0.06)], [0.010, 0.003], SKIN2, SPINE, 5)
        f.limb(leg, [0.056, 0.045, 0.030, 0.034, 0.024], SKIN, 8)
        f.shoe(leg, 0.085, SKIN)
    head = f.at[HEAD]
    f.stack([(head[1] - 0.045, 0.014, 0.020, -0.085), (head[1] - 0.01, 0.032, 0.040, -0.075), (head[1] + 0.05, 0.068, 0.062, -0.060), (head[1] + 0.11, 0.105, 0.075, -0.045), (head[1] + 0.155, 0.095, 0.070, -0.035), (head[1] + 0.180, 0.045, 0.040, -0.030)], SKIN, 16, caps=(True, True))
    for side, arm, leg, feel in both():
        f.ball(head + vec(side * 0.100, 0.105, -0.065), (0.050, 0.072, 0.056), LIGHT, HEAD, 14, 9, turn=turn_z(-side * 0.35), second=1.0)
        f.at[feel] = head + vec(side * 0.035, 0.170, -0.060)
        line = [f.at[feel] + vec(side * 0.16 * s, 0.30 * s - 0.16 * s * s, -0.05 - 0.16 * s * s) for s in np.linspace(0, 1, 9)]
        f.tube(line, np.linspace(0.0085, 0.003, 9), SKIN, feel, 6)
        f.ball(line[-1], 0.011, LIGHT, feel, 7, 5)
        f.tube([head + vec(side * 0.018, -0.030, -0.095), head + vec(side * 0.030, -0.065, -0.110), head + vec(side * 0.006, -0.085, -0.115)], [0.012, 0.009, 0.002], METAL, JAW, 6)
    return f


def mushroom():
    """It has grown here. Nobody knows who invited it, but everybody likes it."""
    f = Folk("Mushroom", hip=0.30, torso=0.44, neck=0.03, shoulders=0.135, hips=0.075, arm=0.17, fore=0.16, foot=0.04)
    h, t = f.hip, f.hip + f.torso
    f.stack([(h - 0.13, 0.105, 0.100, 0.0), (h, 0.150, 0.142, 0.0), (h + 0.13, 0.155, 0.146, 0.0), (h + 0.28, 0.130, 0.124, 0.0), (t, 0.118, 0.112, 0.0), (t + 0.12, 0.112, 0.108, 0.0), (t + 0.27, 0.095, 0.092, 0.0)], SKIN2, 20, caps=(True, True), legs=0.4)
    points = np.array([(r * np.cos(a), y + 0.018 * np.sin(a * 9), r * np.sin(a)) for r, y in ((0.116, t - 0.060), (0.145, t - 0.080), (0.175, t - 0.125)) for a in np.arange(36) * TAU / 36])
    f.add(points, facing(points, grid_faces(36, 3, True), vec(0, t - 0.2, 0)), SKIN2, CHEST, second=0.0)
    f.add(points, facing(points, grid_faces(36, 3, True), vec(0, t - 0.2, 0))[:, ::-1], SKIN2, CHEST, shade=0.5)
    head = f.at[HEAD]
    m = head + vec(0, 0.165, 0)
    f.lathe([(0.34, -0.030), (0.375, 0.000), (0.372, 0.030), (0.320, 0.110), (0.225, 0.185), (0.110, 0.230), (0.0, 0.242)], m, SKIN, HEAD, 30)
    f.lathe([(0.34, -0.030), (0.22, 0.012), (0.10, 0.030), (0.0, 0.032)], m, SKIN2, HEAD, 30, inwards=True, shade=0.62)
    for k in range(30):  # gills
        a = k * TAU / 30
        c, s = np.cos(a), np.sin(a)
        blade = np.array([m + vec(c * r, y, s * r) for r, y in ((0.10, 0.028), (0.22, 0.010), (0.33, -0.028), (0.24, -0.028), (0.11, -0.004))])
        faces = np.array([(0, 1, 4), (1, 3, 4), (1, 2, 3)])
        f.add(np.vstack([blade, blade]), np.vstack([faces, faces[:, ::-1] + 5]), SKIN2, HEAD, shade=0.42)
    for k in range(13):
        a, r = k * 2.4, 0.33 * np.sqrt((k + 0.6) / 13)
        y = np.interp(r, [0.0, 0.110, 0.225, 0.320, 0.372], [0.242, 0.230, 0.185, 0.110, 0.030])
        f.ball(m + vec(np.cos(a) * r, y - 0.004, np.sin(a) * r), np.array([1.0, 0.42, 1.0]) * (0.052 - 0.070 * r), LIGHT, HEAD, 10, 6, second=1.0)
    for side, arm, leg, feel in both():
        f.ball(head + vec(side * 0.044, 0.075, -0.104), (0.021, 0.032, 0.014), EYE, HEAD, 12, 8)
        f.ball(head + vec(side * 0.074, 0.030, -0.092), (0.021, 0.013, 0.012), SKIN, HEAD, 8, 5)
        f.limb(arm, [0.040, 0.036, 0.034, 0.040], SKIN2, 9)
        f.ball(f.at[arm + 2] + vec(0, -0.018, 0), 0.044, SKIN2, arm + 2, 10, 7)
        f.limb(leg, [0.066, 0.062, 0.060], SKIN2, 10)
        f.shoe(leg, 0.105, SKIN2)
    f.tube([head + vec(-0.026, 0.030, -0.106), head + vec(0, 0.018, -0.111), head + vec(0.026, 0.030, -0.106)], 0.0055, EYE, JAW, 5)
    f.stack([(h + 0.17, 0.158, 0.149, 0.0), (h + 0.21, 0.153, 0.145, 0.0)], CLOTH, 20)
    f.ball(vec(0, h + 0.17, -0.155), (0.030, 0.026, 0.020), CLOTH, SPINE, 9, 6)
    return f


def squid():
    """A thinker with a beard of arms. Wears a long coat, and probably knows the future."""
    f = Folk("Squid", hip=0.95, torso=0.58, neck=0.08, shoulders=0.19, hips=0.09, arm=0.32, fore=0.30, lean=-0.02)
    h, t = f.hip, f.hip + f.torso
    f.stack([(0.16, 0.225, 0.215, 0.02), (0.50, 0.190, 0.175, 0.01), (h - 0.04, 0.150, 0.130, 0.0), (h + 0.12, 0.128, 0.104, 0.0), (h + 0.30, 0.165, 0.122, 0.0), (h + 0.47, 0.200, 0.120, 0.0), (t - 0.01, 0.120, 0.090, 0.0)], CLOTH, 22, legs=0.9)
    f.stack([(h + 0.06, 0.140, 0.117, 0.0), (h + 0.13, 0.136, 0.112, 0.0)], CLOTH2, 22)
    a = np.linspace(-0.34 * np.pi, 1.34 * np.pi, 23)  # a collar that stands up behind its head
    points = np.array([(rx * np.cos(x), y + lift * max(np.sin(x), -0.2), rz * np.sin(x)) for y, rx, rz, lift in ((t - 0.06, 0.150, 0.105, 0.0), (t + 0.03, 0.160, 0.130, 0.05), (t + 0.10, 0.195, 0.170, 0.14)) for x in a])
    faces = facing(points, grid_faces(23, 3), vec(0, t, 0))
    f.add(points, faces, CLOTH2, CHEST)
    f.add(points, faces[:, ::-1], CLOTH, CHEST, shade=0.7)
    head = f.at[HEAD]
    f.stack([(t - 0.02, 0.070, 0.065, 0.0), (head[1], 0.080, 0.078, 0.0)], SKIN, 14)
    f.stack([(head[1] - 0.03, 0.055, 0.060, -0.015), (head[1] + 0.02, 0.098, 0.105, -0.015), (head[1] + 0.09, 0.118, 0.128, 0.0), (head[1] + 0.17, 0.120, 0.135, 0.025), (head[1] + 0.26, 0.112, 0.128, 0.060), (head[1] + 0.35, 0.082, 0.095, 0.095), (head[1] + 0.41, 0.036, 0.042, 0.115)], SKIN, 20, caps=(True, True), second=lambda p: smooth((p[:, 1] - head[1] - 0.16) / 0.2) * (0.5 + 0.5 * np.sin(p[:, 0] * 90) * np.sin(p[:, 1] * 80)))
    for side, arm, leg, feel in both():
        f.eye(head + vec(side * 0.092, 0.080, -0.072), 0.030, (side * 0.75, 0.0, -1), pupil=0.35, lid=0.45)
        fin = [head + vec(side * (0.10 + 0.10 * np.sin(s * np.pi)), 0.17 + 0.20 * s, 0.045 + 0.05 * s) for s in np.linspace(0, 1, 9)]
        base = [head + vec(side * 0.10 * (1 - 0.3 * s), 0.17 + 0.20 * s, 0.045 + 0.05 * s) for s in np.linspace(0, 1, 9)]
        points = np.array(base + fin)
        f.add(points, grid_faces(9, 2), SKIN, HEAD, second=np.repeat([0.0, 1.0], 9))
        f.add(points, grid_faces(9, 2)[:, ::-1], SKIN, HEAD, second=np.repeat([0.0, 1.0], 9))
        f.limb(arm, [0.074, 0.062, 0.056, 0.066, 0.082], CLOTH, 11, end=0.90)
        f.limb(arm, [0.074, 0.084], CLOTH2, 11, start=0.84, end=0.92)
        for k in range(4):  # arms of its own instead of fingers
            at = f.at[arm + 2]
            line = [at + vec(side * 0.012 * (k % 2), 0.03, (k - 1.5) * 0.020)] + [at + vec(-side * 0.055 * s * s, -0.13 * s, (k - 1.5) * 0.024 * (1 + s)) for s in (0.3, 0.6, 0.85, 1.0)]
            f.tube(line, [0.017, 0.016, 0.013, 0.009, 0.003], SKIN, arm + 2, 7)
        f.shoe(leg, 0.095)
    for k in range(9):
        x = (k - 4) / 4.0
        start = head + vec(x * 0.070, -0.005 - 0.012 * (1 - x * x), -0.095 + 0.045 * x * x)
        long_ = 0.20 + 0.09 * rng.random()
        line = [start + vec(x * 0.045 * s + 0.018 * np.sin(s * 5 + k), -long_ * s, -0.030 * np.sin(s * np.pi) - 0.030 * s * (k % 2)) for s in np.linspace(0, 1, 9)]
        points, faces = tube(line, 0.0175 * (1 - np.linspace(0, 1, 9)) ** 0.7 + 0.003, 7)
        s = np.append(np.repeat(np.linspace(0, 1, 9), 7), [0, 1])
        f.add(points, faces, SKIN, bones=np.tile([HEAD, JAW, CHEST, 0], (len(points), 1)), weights=np.stack([1 - s, s * 0.75, s * 0.25, 0 * s], 1), second=s * 0.6)
    return f


def furry():
    """Knee-high, all ears, and always hungry."""
    f = Folk("Furry", hip=0.32, torso=0.36, neck=0.03, shoulders=0.125, hips=0.075, arm=0.17, fore=0.15, foot=0.04, lean=-0.02)
    h, t = f.hip, f.hip + f.torso

    def fur(middle, radii, bone, count, second=0.0, long_=0.05):
        f.ball(middle, np.asarray(radii) * 0.97, SKIN, bone, 14, 9, second=second, shade=0.75)
        for k in range(count):
            u = 1 - 2 * (k + 0.5) / count
            a = k * 2.39996
            out = vec(np.cos(a) * np.sqrt(1 - u * u), u, np.sin(a) * np.sqrt(1 - u * u))
            base = middle + out * radii * 0.93
            down = unit(out + vec(0, -0.75, 0.25))
            side = unit(np.cross(down, out) + 1e-6)
            wide = long_ * 0.62
            points = np.array([base - side * wide, base + side * wide, base + out * wide * 0.7, base + down * long_ * 1.5 + out * long_ * 0.35])
            f.add(points, np.array([(0, 1, 3), (1, 2, 3), (2, 0, 3)]), SKIN, bone, second=np.array([second, second, second, second + 0.25]), shade=np.array([0.7, 0.7, 0.85, 1.0]))

    fur(vec(0, h + 0.09, 0.0), (0.150, 0.155, 0.135), HIPS, 90)
    fur(vec(0, h + 0.27, 0.0), (0.125, 0.130, 0.112), CHEST, 80)
    f.ball(vec(0, h + 0.13, -0.075), (0.088, 0.130, 0.075), SKIN2, SPINE, 12, 8)
    f.stack([(t - 0.045, 0.115, 0.108, 0.0), (t - 0.005, 0.105, 0.100, -0.01), (t + 0.020, 0.100, 0.098, -0.01)], CLOTH, 16)
    head = f.at[HEAD]
    fur(head + vec(0, 0.110, -0.01), (0.140, 0.120, 0.120), HEAD, 110, long_=0.045)
    f.ball(head + vec(0, 0.065, -0.095), (0.065, 0.045, 0.055), SKIN2, HEAD, 12, 8)
    f.ball(head + vec(0, 0.035, -0.080), (0.045, 0.026, 0.050), SKIN2, JAW, 10, 6, shade=0.8)
    f.ball(head + vec(0, 0.090, -0.148), (0.017, 0.012, 0.011), EYE, HEAD, 8, 6)
    for side, arm, leg, feel in both():
        f.eye(head + vec(side * 0.060, 0.128, -0.092), 0.040, (side * 0.18, 0.0, -1), pupil=0.62)
        f.at[feel] = head + vec(side * 0.085, 0.175, 0.0)
        for paint, wide, depth in ((SKIN, 1.0, 0.0), (SKIN2, 0.66, -0.010)):
            line = [f.at[feel] + vec(side * (0.26 * s), 0.14 * s - 0.08 * s * s, 0.02 * s) for s in np.linspace(0, 1, 8)]
            points, faces = tube(line, wide * np.array([0.028, 0.048, 0.062, 0.066, 0.060, 0.045, 0.026, 0.003]), 9, 0.22)
            f.add(points + vec(0, 0, depth), faces, paint, feel)
        f.limb(arm, [0.042, 0.042, 0.040, 0.034], SKIN, 9)
        f.hand(arm, 0.034, SKIN2, 3, 0.9)
        f.limb(leg, [0.066, 0.060, 0.050], SKIN, 9)
        f.shoe(leg, 0.115, SKIN)
    line = [vec(0, h, 0.12), vec(0.02, h + 0.02, 0.24), vec(0.05, h + 0.14, 0.31), vec(0.05, h + 0.27, 0.29)]
    f.tube(line, [0.030, 0.042, 0.046, 0.010], SKIN, HIPS, 9, second=0.35)
    return f


def crystal():
    """Made of stone, with light in its cracks. It has been sitting here since before there was a bar."""
    f = Folk("Crystal", hip=0.84, torso=0.64, neck=0.06, shoulders=0.27, hips=0.12, arm=0.32, fore=0.31, lean=-0.03)
    h, t = f.hip, f.hip + f.torso

    def rock(middle, radii, bone, paint=SKIN, sides=7, turn=0.0, second=0.0):
        rows = [(-1.0, 0.45), (-0.45, 0.95), (0.25, 1.0), (0.75, 0.70), (1.0, 0.25)]
        points = np.array([(r * np.cos(a + k * 0.4 + turn) * (1 + 0.10 * np.sin(5 * a + turn * 9 + k)), y, r * np.sin(a + k * 0.4 + turn) * (1 + 0.10 * np.cos(4 * a + k + turn))) for k, (y, r) in enumerate(rows) for a in np.arange(sides) * TAU / sides]) * radii
        faces = facing(points, grid_faces(sides, len(rows), True), vec(0, 0, 0))
        points = np.vstack([points, vec(0, -1.0, 0) * radii, vec(0, 1.06, 0) * radii])
        for k, tip, low in ((0, len(points) - 2, True), (len(rows) - 1, len(points) - 1, False)):
            fan = np.array([(k * sides + i, k * sides + (i + 1) % sides, tip) for i in range(sides)])
            faces = np.vstack([faces, facing(points, fan, vec(0, 0, 0))])
        f.add(points + middle, faces, paint, bone, second=second, flat=True)

    for y, r, bone in ((h + 0.12, 0.085, SPINE), (h + 0.30, 0.10, SPINE), (h + 0.60, 0.085, CHEST)):
        f.ball(vec(0, y, 0), (r, 0.10, r), LIGHT, bone, 9, 6, second=1.0)
    rock(vec(0, h - 0.01, 0), (0.20, 0.13, 0.16), HIPS, turn=0.2)
    rock(vec(0, h + 0.21, -0.01), (0.185, 0.095, 0.150), SPINE, turn=0.9, second=0.4)
    rock(vec(0, h + 0.46, -0.01), (0.325, 0.185, 0.215), CHEST, sides=8, turn=1.7)
    for k in range(7):  # crystals grow on its back
        x, y = rng.uniform(-0.2, 0.2), h + rng.uniform(0.40, 0.62)
        base = vec(x, y, 0.13)
        out = unit(vec(x * 2.0, 0.7 + rng.random() * 0.6, 0.9))
        long_ = rng.uniform(0.12, 0.26)
        points, faces = tube([base, base + out * long_ * 0.75, base + out * long_], [0.034, 0.030, 0.002], 6)
        f.add(points, faces, LIGHT, CHEST, flat=True, second=0.45)
    for side, arm, leg, feel in both():
        a, b, c = f.at[arm], f.at[arm + 1], f.at[arm + 2]
        rock(a + vec(side * 0.02, 0.02, 0), (0.125, 0.115, 0.125), arm, turn=side)
        rock((a + b) / 2 - vec(0, 0.03, 0), (0.082, 0.135, 0.082), arm, sides=6, turn=side * 2, second=0.3)
        f.ball(b, 0.050, LIGHT, arm + 1, 8, 6, second=1.0)
        rock((b + c) / 2, (0.092, 0.140, 0.092), arm + 1, sides=6, turn=side * 3)
        rock(c - vec(0, 0.075, 0), (0.080, 0.092, 0.085), arm + 2, sides=6, turn=side * 4, second=0.3)
        a, b, c = f.at[leg], f.at[leg + 1], f.at[leg + 2]
        rock((a + b) / 2, (0.110, 0.185, 0.110), leg, sides=6, turn=side * 5)
        f.ball(b, 0.055, LIGHT, leg + 1, 8, 6, second=1.0)
        rock((b + c) / 2, (0.095, 0.180, 0.095), leg + 1, sides=6, turn=side * 6, second=0.3)
        rock(c - vec(0, 0.012, 0.045), (0.105, 0.072, 0.145), leg + 2, sides=7, turn=side * 7)
    head = f.at[HEAD]
    rock(head + vec(0, 0.095, -0.01), (0.125, 0.155, 0.130), HEAD, sides=7, turn=0.45)
    rock(head + vec(0, -0.020, -0.045), (0.085, 0.050, 0.080), JAW, sides=6, turn=0.2, second=0.3)
    for side, arm, leg, feel in both():
        points = np.array([head + vec(side * x, y, z) for x, y, z in ((0.020, 0.095, -0.136), (0.082, 0.118, -0.112), (0.078, 0.092, -0.120), (0.024, 0.076, -0.138))]) + vec(0, 0, -0.012)
        f.add(points, facing(points, np.array([(0, 1, 2), (0, 2, 3)]), head + vec(0, 0.1, 0.2)), LIGHT, HEAD, second=1.0, flat=True)
        points, faces = tube([head + vec(side * 0.05, 0.20, 0.03), head + vec(side * 0.085, 0.31, 0.06), head + vec(side * 0.095, 0.36, 0.065)], [0.030, 0.024, 0.002], 5)
        f.add(points, faces, LIGHT, HEAD, flat=True, second=0.5)
    return f


def jelly():
    """It floats, and it hears with all of its body. Its arms follow the bones that others have."""
    f = Folk("Jelly", hip=1.05, torso=0.30, neck=0.04, shoulders=0.10, hips=0.07, arm=0.30, fore=0.34, foot=0.30)
    head = f.at[HEAD]
    f.lathe([(0.265, -0.060), (0.285, 0.000), (0.275, 0.090), (0.225, 0.185), (0.130, 0.250), (0.0, 0.272)], head, SKIN, HEAD, 28, second=np.repeat([1.0, 0.7, 0.25, 0.1, 0.0, 0.0], 28))
    f.lathe([(0.265, -0.060), (0.205, 0.030), (0.110, 0.120), (0.0, 0.150)], head, SKIN2, HEAD, 28, inwards=True, shade=0.8)
    f.ball(head + vec(0, 0.085, 0), (0.115, 0.085, 0.115), LIGHT, HEAD, 14, 9, second=1.0)
    for k in range(14):
        a = k * TAU / 14
        f.ball(head + vec(np.cos(a) * 0.272, -0.055, np.sin(a) * 0.272), 0.019, LIGHT, HEAD, 8, 5, second=1.0)
    for side, arm, leg, feel in both():
        f.ball(head + vec(side * 0.090, 0.055, -0.262), (0.026, 0.036, 0.016), EYE, HEAD, 10, 7)
    f.stack([(f.hip - 0.10, 0.030, 0.030, 0.0), (f.hip + 0.05, 0.055, 0.055, 0.0), (f.hip + 0.20, 0.085, 0.085, 0.0), (head[1] + 0.02, 0.105, 0.105, 0.0)], SKIN2, 14, caps=(True, False))
    chains = [(ARM_L, 0.0), (ARM_R, 0.0), (LEG_L, 0.0), (LEG_R, 0.0), (ARM_L, 0.9), (ARM_R, -0.9), (LEG_L, 0.8), (LEG_R, -0.8), (LEG_L, -0.9), (LEG_R, 0.9)]
    for k, (first, turn) in enumerate(chains):
        a, b, c = f.at[first], f.at[first + 1], f.at[first + 2]
        spin = turn_y(turn)
        points_ = [spin @ (p * vec(1, 0, 1)) * (1.4 if first in (LEG_L, LEG_R) else 1.1) + vec(0, p[1], 0) for p in (a, b, c)]
        line = np.array([points_[0] * (1 - s) + points_[1] * s for s in np.linspace(0, 1, 6)] + [points_[1] * (1 - s) + points_[2] * s for s in np.linspace(0.2, 1.15, 6)])
        s = np.linspace(0, 1, 12)
        line[:, 0] += 0.012 * np.sin(s * 14 + k)
        line[:, 2] += 0.012 * np.cos(s * 13 + k * 2)
        points, faces = tube(line, 0.021 * (1 - s) ** 0.6 + 0.004, 7)
        t = np.append(np.repeat(s, 7), [0, 1])
        w = smooth((t - 0.45) / 0.2 + 0.5)
        f.add(points, faces, SKIN, bones=np.tile([first, first + 1, 0, 0], (len(points), 1)), weights=np.stack([1 - w, w, 0 * w, 0 * w], 1), second=t)
        f.ball(line[-1], 0.012, LIGHT, first + 1, 7, 5, second=1.0)
    return f


def crew():
    """One of us, in a suit with the color of the station."""
    f = Folk("Crew", hip=0.92, torso=0.56, neck=0.06, shoulders=0.215, hips=0.10, arm=0.30, fore=0.27)
    h, t = f.hip, f.hip + f.torso
    f.stack([(h - 0.10, 0.150, 0.125, 0.0), (h, 0.172, 0.138, 0.0), (h + 0.10, 0.160, 0.128, 0.0)], CLOTH, 20, square=2.4, legs=0.5)
    f.stack([(h + 0.075, 0.170, 0.138, 0.0), (h + 0.125, 0.166, 0.134, 0.0)], LEATHER, 20, square=2.4)
    f.stack([(h + 0.10, 0.158, 0.126, 0.0), (h + 0.26, 0.182, 0.140, 0.0), (h + 0.42, 0.208, 0.145, 0.0), (h + 0.51, 0.190, 0.130, 0.0), (t, 0.120, 0.105, 0.0)], CLOTH, 20, square=2.4)
    f.stack([(h + 0.30, 0.193, 0.149, 0.0), (h + 0.38, 0.206, 0.153, 0.0)], CLOTH2, 20, square=2.4)
    f.stack([(t - 0.03, 0.135, 0.120, 0.0), (t + 0.02, 0.128, 0.118, 0.0), (t + 0.045, 0.112, 0.105, 0.0)], METAL, 20)
    for points, faces in box((0, h + 0.36, 0.195), (0.27, 0.36, 0.13)):
        f.add(points, faces, METAL, CHEST)
    for points, faces in box((0, h + 0.36, 0.265), (0.14, 0.22, 0.02)):
        f.add(points, faces, CLOTH2, CHEST)
    for points, faces in box((0.075, h + 0.44, -0.150), (0.085, 0.060, 0.020)):
        f.add(points, faces, LEATHER, CHEST)
    for k in range(3):
        f.ball(vec(0.052 + k * 0.022, h + 0.44, -0.162), 0.007, LIGHT, CHEST, 7, 5, second=1.0)
    head = f.at[HEAD]
    f.ball(head + vec(0, 0.115, 0.0), (0.150, 0.160, 0.162), CLOTH, HEAD, 22, 14)
    points, faces = ball(vec(0, 0, 0), (0.138, 0.112, 0.130), 22, 14)
    f.add(points @ turn_x(-0.12).T + head + vec(0, 0.118, -0.052), faces, EYE, HEAD)
    f.stack([(head[1] + 0.105, 0.156, 0.166, 0.004), (head[1] + 0.135, 0.156, 0.166, 0.004)], CLOTH2, 22)
    for side, arm, leg, feel in both():
        f.ball(head + vec(side * 0.150, 0.110, 0.012), (0.022, 0.050, 0.050), CLOTH2, HEAD, 12, 7)
        f.ball(f.at[arm] + vec(side * 0.01, 0.01, 0), (0.088, 0.085, 0.088), CLOTH2, arm, 12, 8)
        f.limb(arm, [0.070, 0.066, 0.058, 0.060, 0.054], CLOTH, 11)
        wrist = f.at[arm + 2]
        f.tube([wrist + vec(0, 0.055, 0.004), wrist + vec(0, 0.0, 0)], [0.064, 0.060], CLOTH2, arm + 1, 11)
        f.hand(arm, 0.047, LEATHER, 3, 0.95)
        f.limb(leg, [0.092, 0.088, 0.070, 0.070, 0.066], CLOTH, 12)
        knee = f.at[leg + 1]
        f.ball(knee + vec(0, 0.0, -0.045), (0.052, 0.062, 0.040), CLOTH2, leg + 1, 10, 7)
        ankle = f.at[leg + 2]
        f.tube([ankle + vec(0, 0.13, 0), ankle + vec(0, 0.0, 0)], [0.080, 0.076], LEATHER, leg + 1, 12)
        f.shoe(leg, 0.135)
    return f


# -------------------------------------------------------- the bartender and things

def bartender():
    """A barrel on a rail, with four arms, a bow tie and a mustache."""
    mesh = Mesh("Bartender")
    bones = [("Base", -1, vec(0, 0.05, 0)), ("Body", 0, vec(0, 0.62, 0)), ("Head", 1, vec(0, 1.42, 0))]
    places = {}
    for name, x, y, z, long_ in (("A", -0.27, 1.24, 0.0, 0.34), ("B", 0.27, 1.24, 0.0, 0.34), ("C", -0.24, 0.98, 0.06, 0.28), ("D", 0.24, 0.98, 0.06, 0.28)):
        side = np.sign(x)
        a, b = vec(x, y, z), vec(x + side * 0.06, y - long_, z)
        c = b + vec(0, -long_ * 0.92, 0)
        first = len(bones)
        bones += [("Arm" + name, 1, a), ("Fore" + name, first, b), ("Grip" + name, first + 1, c)]
        places[name] = (first, a, b, c)

    def add(points, faces, paint, bone, shade=1.0, second=0.0, flat=False):
        color = np.zeros((len(points), 4))
        color[:, 0], color[:, 1], color[:, 2], color[:, 3] = paint / 255.0, shade, second, 1.0
        mesh.add(points, faces, color, smooth=not flat, bones=(bone, 0, 0, 0))

    def lathe(profile, paint, bone, steps=26, middle=(0, 0, 0), **more):
        points, faces = lathe_out(profile, np.asarray(middle, float), steps, inwards=more.pop("inwards", False))
        add(points, faces, paint, bone, **more)

    lathe([(0.20, 0.0), (0.26, 0.02), (0.26, 0.10), (0.20, 0.14), (0.10, 0.17)], METAL, 0)
    lathe([(0.262, 0.045), (0.262, 0.075)], LIGHT, 0, second=1.0)
    lathe([(0.075, 0.16), (0.075, 0.62)], LEATHER, 0, 16)
    for k in range(5):
        lathe([(0.088, 0.20 + k * 0.085), (0.098, 0.225 + k * 0.085), (0.088, 0.25 + k * 0.085)], LEATHER, 0, 16)
    lathe([(0.0, 0.58), (0.14, 0.60), (0.215, 0.68), (0.250, 0.80), (0.262, 0.95), (0.262, 1.12), (0.245, 1.24), (0.195, 1.33), (0.115, 1.375), (0.0, 1.38)], SKIN, 1, 30)
    for y, r in ((0.735, 0.239), (1.265, 0.238)):
        lathe([(r + 0.000, y - 0.022), (r + 0.012, y - 0.014), (r + 0.012, y + 0.014), (r - 0.006, y + 0.022)], METAL, 1, 30)
    # An apron, and buttons.
    a = np.linspace(-0.80, 0.80, 11)
    points = np.array([(np.sin(x) * r, y, -np.cos(x) * r) for y, r in ((0.60, 0.245), (0.78, 0.262), (0.96, 0.274), (1.10, 0.274)) for x in a])
    add(points, facing(points, grid_faces(11, 4), vec(0, 0.85, 0)), CLOTH, 1)
    for k in range(3):
        add(*ball(vec(0, 1.14 + k * 0.055, -0.262 + 0.012 * k), 0.011, 8, 5), METAL, 1)
    for side in (-1.0, 1.0):  # the bow tie
        points = np.array([vec(side * x, 1.325 + y, z) for x, y, z in ((0.012, 0.018, -0.232), (0.012, -0.018, -0.232), (0.085, 0.042, -0.222), (0.085, -0.042, -0.222), (0.012, 0.018, -0.205), (0.012, -0.018, -0.205), (0.085, 0.042, -0.195), (0.085, -0.042, -0.195))])
        faces = np.array([(0, 1, 2), (1, 3, 2), (4, 5, 6), (5, 7, 6), (0, 2, 4), (2, 6, 4), (1, 3, 5), (3, 7, 5), (2, 3, 6), (3, 7, 6)])
        add(np.vstack([points, points]), np.vstack([faces, faces[:, ::-1] + 8]), CLOTH2, 1, flat=True)
    add(*ball(vec(0, 1.325, -0.226), (0.020, 0.024, 0.018), 9, 6), CLOTH2, 1)
    # The head: a dome with one long window for its eyes.
    lathe([(0.060, 1.36), (0.060, 1.45)], LEATHER, 2, 14)
    lathe([(0.0, 1.435), (0.115, 1.44), (0.150, 1.465), (0.158, 1.52), (0.158, 1.62), (0.145, 1.69), (0.100, 1.745), (0.040, 1.768), (0.0, 1.77)], SKIN, 2, 28)
    lathe([(0.152, 1.462), (0.166, 1.475), (0.166, 1.495), (0.156, 1.505)], METAL, 2, 28)
    a = np.linspace(-1.15, 1.15, 19)
    points = np.array([(np.sin(x) * 0.166, y, -np.cos(x) * 0.166) for y in (1.545, 1.585, 1.625, 1.665) for x in a])
    color = np.zeros((len(points), 4))
    color[:, 0], color[:, 1], color[:, 3] = FACE / 255.0, 1.0, 1.0
    mesh.add(points, facing(points, grid_faces(19, 4), vec(0, 1.6, 0)), color, uv=np.stack([np.tile(np.linspace(-1, 1, 19), 4), np.repeat(np.linspace(0, 1, 4), 19)], 1), bones=(2, 0, 0, 0))
    for y in (1.540, 1.670):
        add(*tube([(np.sin(x) * 0.166, y, -np.cos(x) * 0.166) for x in a], 0.007, 6), METAL, 2)
    for side in (-1.0, 1.0):
        line = [vec(side * x, 1.505 + y, -0.170 + z) for x, y, z in ((0.004, 0.004, -0.004), (0.035, -0.012, -0.002), (0.070, -0.010, 0.014), (0.100, 0.014, 0.034), (0.108, 0.042, 0.042), (0.094, 0.054, 0.034), (0.084, 0.044, 0.028))]
        add(*tube(line, [0.014, 0.017, 0.013, 0.009, 0.006, 0.004, 0.002], 8), METAL, 2)
        add(*ball(vec(side * 0.166, 1.60, 0.0), (0.022, 0.042, 0.042), 12, 7), METAL, 2)
    add(*tube([vec(0.05, 1.755, 0.02), vec(0.062, 1.86, 0.03)], 0.005, 6), METAL, 2)
    add(*ball(vec(0.063, 1.875, 0.031), 0.015, 9, 6), LIGHT, 2, second=1.0)
    for name, (first, a, b, c) in places.items():
        side = np.sign(a[0])
        add(*ball(a, (0.058, 0.058, 0.058), 12, 8), METAL, first)
        add(*tube([a, b], [0.030, 0.026], 9), LEATHER, first)
        add(*tube([a + (b - a) * 0.25, a + (b - a) * 0.75], [0.040, 0.037], 10), SKIN, first)
        add(*ball(b, 0.038, 10, 7), METAL, first + 1)
        add(*tube([b, c], [0.024, 0.021], 9), LEATHER, first + 1)
        add(*tube([b + (c - b) * 0.22, b + (c - b) * 0.72], [0.034, 0.030], 10), SKIN, first + 1)
        add(*tube([c + vec(0, 0.02, 0), c - vec(0, 0.03, 0)], [0.030, 0.034], 10), METAL, first + 2)
        for angle in (0.0, 2.1, 4.2):
            out = vec(np.cos(angle), 0, np.sin(angle))
            add(*tube([c - vec(0, 0.02, 0) + out * 0.024, c - vec(0, 0.065, 0) + out * 0.044, c - vec(0, 0.115, 0) + out * 0.026], [0.010, 0.009, 0.005], 6), METAL, first + 2)
    return mesh, bones


def things():
    """What they hold in their hands, and the little machine that cleans the floor."""
    def thing(name):
        mesh = Mesh(name)

        def add(points, faces, paint, shade=1.0, second=0.0, flat=False):
            color = np.zeros((len(points), 4))
            color[:, 0], color[:, 1], color[:, 2], color[:, 3] = paint / 255.0, shade, second, 1.0
            mesh.add(points, faces, color, smooth=not flat)
        return mesh, add

    found = []
    # Two kinds of glasses. The drink in them is the part that glows.
    mesh, add = thing("Glass")
    add(*lathe_out([(0.0, 0.0), (0.033, 0.0), (0.040, 0.10)], steps=14), LIGHT, second=0.8)
    add(*lathe_out([(0.040, 0.10), (0.0, 0.10)], steps=14), LIGHT, second=1.0)
    add(*lathe_out([(0.036, -0.004), (0.037, 0.004), (0.045, 0.135), (0.042, 0.136), (0.040, 0.10)], steps=14), SKIN2)
    add(*tube([(0.02, 0.03, 0.0), (-0.035, 0.19, 0.015)], 0.0035, 5), CLOTH2)
    found.append(mesh)
    mesh, add = thing("Cup")
    add(*lathe_out([(0.0, 0.0), (0.038, 0.0), (0.040, 0.008), (0.006, 0.014), (0.006, 0.085), (0.010, 0.095)], steps=14), SKIN2)
    add(*lathe_out([(0.010, 0.092), (0.050, 0.150), (0.0, 0.150)], steps=14), LIGHT, second=0.9)
    add(*lathe_out([(0.012, 0.090), (0.062, 0.164), (0.060, 0.165), (0.050, 0.150)], steps=14), SKIN2)
    add(*ball((0.035, 0.160, 0.02), 0.012, 8, 6), CLOTH2)
    found.append(mesh)
    mesh, add = thing("Mug")
    add(*lathe_out([(0.0, 0.0), (0.050, 0.0), (0.053, 0.010), (0.050, 0.020), (0.050, 0.125), (0.053, 0.135), (0.046, 0.137), (0.045, 0.115)], steps=16), METAL)
    add(*lathe_out([(0.046, 0.115), (0.0, 0.118)], steps=16), LIGHT, second=0.6)
    add(*tube([(0.050, 0.110, 0), (0.088, 0.100, 0), (0.092, 0.055, 0), (0.050, 0.030, 0)], 0.008, 7), METAL)
    for k in range(7):
        a = k * TAU / 7
        add(*ball((np.cos(a) * 0.028, 0.125, np.sin(a) * 0.028), (0.020, 0.014, 0.020), 8, 5), SKIN2)
    found.append(mesh)
    # A horn that goes twice around itself.
    mesh, add = thing("Horn")
    s = np.linspace(0, 1, 60)
    line = np.array([(0.14 * np.cos(t * 4 * np.pi) * (1 - 0.25 * t), 0.14 * np.sin(t * 4 * np.pi) * (1 - 0.25 * t) , -0.05 - 0.10 * t) for t in s])
    line = np.vstack([[(0.14, 0.03, 0.14), (0.14, 0.01, 0.05)], line, [(0.12, 0.05, -0.20), (0.15, 0.14, -0.27), (0.17, 0.24, -0.34), (0.18, 0.31, -0.40)]])
    radii = np.concatenate([[0.008, 0.009], np.linspace(0.010, 0.026, 60), [0.034, 0.052, 0.085, 0.135]])
    points, faces = tube(line, radii, 12, caps=False)
    add(points, faces, METAL)
    add(points, faces[:, ::-1], METAL, shade=0.6)
    add(*tube([(0.14, 0.032, 0.150), (0.14, 0.030, 0.13)], [0.017, 0.010], 9), METAL)
    for k in range(4):
        add(*tube([(0.02 + k * 0.032, 0.13, -0.02), (0.02 + k * 0.032, 0.17, -0.02)], 0.008, 7), LIGHT, second=0.7)
    found.append(mesh)
    mesh, add = thing("Stick")
    add(*tube([(0, 0, 0.10), (0, 0, -0.28)], [0.008, 0.006], 6), SKIN2)
    add(*ball((0, 0, -0.29), 0.012, 7, 5), LIGHT, second=1.0)
    found.append(mesh)
    # The arm that a player sees, in a suit, with its hand around whatever stands at the origin.
    mesh, add = thing("Arm")
    elbow, wrist = vec(0.115, -0.30, 0.36), vec(0.050, -0.045, 0.085)
    add(*tube([elbow, wrist + (elbow - wrist) * 0.12], [0.072, 0.052], 14), CLOTH)
    add(*tube([wrist + (elbow - wrist) * 0.30, wrist + (elbow - wrist) * 0.05], [0.064, 0.060], 14), CLOTH2)
    add(*ball(wrist + vec(-0.004, 0.030, -0.028), (0.034, 0.052, 0.046), 12, 8), LEATHER)
    for k in range(4):  # fingers
        y = 0.018 + 0.026 * k
        around = [vec(np.cos(a) * 0.057, y - 0.004 * k, np.sin(a) * 0.057) for a in np.linspace(0.55, -2.35, 9)]
        add(*tube(around, np.linspace(0.0145, 0.0105, 9), 8), LEATHER)
    add(*tube([vec(np.cos(a) * 0.057, 0.066 + 0.030 * s, np.sin(a) * 0.057) for s, a in zip(np.linspace(0, 1, 7), np.linspace(1.0, 2.9, 7))], np.linspace(0.0165, 0.0115, 7), 8), LEATHER)
    found.append(mesh)
    # The little machine: a disc with brushes, two eyes and a light.
    mesh, add = thing("Sweeper")
    add(*lathe_out([(0.0, 0.03), (0.20, 0.03), (0.215, 0.05), (0.21, 0.095), (0.17, 0.125), (0.0, 0.14)], steps=26), SKIN)
    add(*lathe_out([(0.216, 0.055), (0.219, 0.065), (0.215, 0.078)], steps=26), LIGHT, second=1.0)
    add(*lathe_out([(0.09, 0.125), (0.09, 0.165), (0.07, 0.19), (0.0, 0.197)], steps=18), METAL)
    for side in (-1.0, 1.0):
        add(*tube([(side * 0.05, 0.13, -0.13), (side * 0.055, 0.21, -0.15)], 0.008, 6), METAL)
        add(*ball((side * 0.055, 0.225, -0.152), 0.028, 11, 8), EYE)
        add(*ball((side * 0.057, 0.227, -0.168), 0.015, 9, 6), LIGHT, second=1.0)
        for k in range(10):
            a = k * TAU / 10
            at = vec(side * 0.13, 0.025, -0.15)
            add(*tube([at, at + vec(np.cos(a) * 0.075, -0.018, np.sin(a) * 0.075)], [0.006, 0.003], 4), CLOTH2)
    found.append(mesh)
    # What stands on the table where they play: a board of light and some pieces.
    for name, profile in (("PieceA", [(0.0, 0.0), (0.030, 0.0), (0.026, 0.012), (0.010, 0.030), (0.010, 0.055), (0.022, 0.075), (0.0, 0.10)]), ("PieceB", [(0.0, 0.0), (0.030, 0.0), (0.030, 0.012), (0.016, 0.022), (0.022, 0.050), (0.012, 0.060), (0.016, 0.075), (0.0, 0.085)])):
        mesh, add = thing(name)
        add(*lathe_out(profile, steps=9), LIGHT, second=0.8, flat=True)
        found.append(mesh)
    return found


if __name__ == "__main__":
    everybody = [grey(), brute(), toad(), mantis(), mushroom(), squid(), furry(), crystal(), jelly(), crew()]
    robot, robot_bones = bartender()
    skeletons = [(f.name + "Bones", f.bones(), [f.name]) for f in everybody] + [("BartenderBones", robot_bones, ["Bartender"])]
    save(MODEL, [f.mesh for f in everybody] + [robot] + things(), skeletons, "BarFolk", "tools/build_folk.py")
    for f in everybody:
        points, faces = f.mesh.table()
        print(f"  {f.name}: {len(faces)} triangles, {points[:, 1].max():.2f} m high")
