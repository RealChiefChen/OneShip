"""Builds the kraken.

    python3 tools/build_kraken.py          (needs Python 3 with numpy)

Overwrites assets/models/kraken.glb, so make changes to the kraken here. Godot picks up the
result the next time its window gets focus.

Everything is in meters. The mouth is at the origin and opens towards -Z, and the body is
behind it. What ends up in the model:
  Body     the head and the mantle, with fins and spines. UV2.x says how far out on a fin
           something is, from 0 to 1, because fins wave
  Eye0, 1  the large eyes. They look along their own -Z
  Eyes     the small ones
  Maw      the lips, the throat and the beak. UV.y is how deep in the throat something is, up to
           0.95. The outside of the beak begins at 1 and the inside at 2, plus how close it is to
           the cutting edge, from 0 to 0.5. UV.x is how close it is to the tip then, and UV2 is
           where the hinge of that half is: how high, and how deep
  Arms     all ten arms. Their shape is not in here, because they move all the time: a corner
           only knows its arm (COLOR.r times 255), where on it it is (UV) and how thick the
           arm is there (its X). kraken.gd bends them and kraken.gdshaderinc puts them in place

Colors, spots and suckers are drawn by assets/shaders/kraken_skin.gdshader.
"""
import json
import math
import struct
from pathlib import Path

import numpy as np

MODEL = Path(__file__).resolve().parent.parent / "assets/models/kraken.glb"

FLAT = 0.88  # the body is less high than wide
# The body from the lips to the tip: how far back, and how thick.
PROFILE = [(-17, 57), (-19, 63), (-14, 72), (0, 86), (24, 102), (56, 113), (92, 108), (122, 92), (142, 90), (152, 108), (164, 128), (196, 141), (250, 149),
           (318, 148), (388, 137), (460, 115), (528, 87), (590, 55), (636, 27), (662, 9), (670, 0.5)]
EYES = [((90, 31, 16), 34.0), ((-90, 31, 16), 34.0)]
SMALL_EYES = [((58, 72, 16), 11.0), ((-58, 72, 16), 11.0), ((110, 8, 66), 9.0), ((-110, 8, 66), 9.0), ((90, -30, 14), 9.0), ((-90, -30, 14), 9.0)]
# The two halves of the beak while it is shut, from the end in the flesh to the tip: how deep and
# how high its ridge is, the same for its cutting edge, and how wide it is there. It is that of a
# squid, so the lower half is the larger one and its tip goes in front of the upper one. With a
# parrot that is the other way around.
UPPER = [(44, 33, 48, 0, 28), (24, 42, 28, -4, 34), (2, 47, 5, -5, 36), (-20, 47, -17, -1, 33), (-40, 41, -36, 3, 27), (-57, 29, -52, 2, 19),
         (-68, 13, -65, -3, 10), (-73, -2, -72, -8, 3.6), (-73, -13, -73, -13.5, 0.15)]
LOWER = [(46, -33, 50, 2, 34), (26, -42, 30, 5, 40), (4, -47, 8, 7, 42), (-18, -48, -14, 5, 40), (-38, -44, -34, 5, 34), (-56, -34, -51, 4, 25),
         (-70, -19, -66, 3, 14), (-79, -3, -77, 6, 5), (-83, 12, -83, 12.5, 0.15)]
# How thick the horn is along the ridge, and where the halves turn: how high and how deep. The
# second one has to be the same in assets/shaders/kraken.gdshaderinc and in kraken.gd.
HORN = 5.5
HINGE = (26.0, 20.0)
ARMS = 10
LONG_ARMS = (0, 5)  # these end in a club


class Mesh:
    def __init__(self, name, place=(0, 0, 0), turn=(0, 0, 0, 1)):
        self.name, self.place, self.turn = name, place, turn
        self.points, self.normals, self.uv, self.uv2, self.colors, self.corners = [], [], [], [], [], []

    def grid(self, points, uv, uv2=None, color=0, flip=False, closed=False):
        """A sheet of rows and columns with soft edges between its faces."""
        rows, columns = points.shape[:2]
        down = np.gradient(points, axis=0)
        if closed:  # the last column is the first one again
            wide = np.concatenate([points[:, -2:-1], points, points[:, 1:2]], axis=1)
            along = (wide[:, 2:] - wide[:, :-2]) / 2
        else:
            along = np.gradient(points, axis=1)
        normals = np.cross(along, down)
        size = np.linalg.norm(normals, axis=2, keepdims=True)
        normals = normals / np.maximum(size, 1e-9) * (-1 if flip else 1)
        first = len(self.points)
        self.points.extend(points.reshape(-1, 3))
        self.normals.extend(normals.reshape(-1, 3))
        self.uv.extend(uv.reshape(-1, 2))
        self.uv2.extend((np.zeros((rows, columns, 2)) if uv2 is None else uv2).reshape(-1, 2))
        self.colors.extend([color] * (rows * columns))
        for i in range(rows - 1):
            for j in range(columns - 1):
                a, b, c, d = (first + i * columns + j, first + i * columns + j + 1, first + (i + 1) * columns + j + 1, first + (i + 1) * columns + j)
                # glTF wants the corners counterclockwise, seen from the side that the normal is on.
                self.corners.extend((a, c, b, a, d, c) if flip else (a, b, c, a, c, d))


def smooth(table, steps):
    """A smooth curve through the points of a table, by distance along it."""
    table = np.array(table, float)
    way = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(table, axis=0), axis=1))])
    at = np.linspace(0, way[-1], steps)
    out = np.empty((steps, table.shape[1]))
    for k in range(table.shape[1]):
        slope = np.gradient(table[:, k], way)
        i = np.clip(np.searchsorted(way, at, side="right") - 1, 0, len(way) - 2)
        h = way[i + 1] - way[i]
        t = (at - way[i]) / h
        out[:, k] = ((2 * t**3 - 3 * t**2 + 1) * table[i, k] + (t**3 - 2 * t**2 + t) * h * slope[i]
                     + (-2 * t**3 + 3 * t**2) * table[i + 1, k] + (t**3 - t**2) * h * slope[i + 1])
    return out


def uv_grid(rows, columns):
    v, u = np.meshgrid(np.linspace(0, 1, rows), np.linspace(0, 1, columns), indexing="ij")
    return np.stack([u, v], axis=2)


def body():
    mesh = Mesh("Body")
    rows, columns = 74, 49
    curve = smooth(PROFILE, rows)
    angle = np.linspace(0, math.tau, columns)
    points = np.empty((rows, columns, 3))
    for i, (z, r) in enumerate(curve):
        ribs = 1 + 0.018 * math.sin(z * 0.11) * (z > 160)
        points[i] = np.stack([np.cos(angle) * r * ribs, np.sin(angle) * r * ribs * FLAT, np.full(columns, z)], axis=1)
    # Sockets for the eyes, with heavy lids above them that make it look angry. They do not bend
    # the edge at the front, because the lips begin there.
    bends = np.clip(np.arange(rows) / 3.0, 0.0, 1.0)[:, None, None]
    for (x, y, z), r in EYES + SMALL_EYES:
        middle = np.array([x, y, z], float)
        away = points - middle
        far = np.linalg.norm(away, axis=2)
        out = points * np.array([1, 1, 0])
        out /= np.maximum(np.linalg.norm(out, axis=2, keepdims=True), 1e-6)
        rim = np.exp(-((far - r * 1.22) / (r * 0.34)) ** 2) * r * 0.42
        brow = np.exp(-((away[..., 1] - r * 0.95) / (r * 0.5)) ** 2 - (far / (r * 2.0)) ** 2) * r * 0.62
        hole = np.exp(-(far / (r * 0.75)) ** 2) * r * 0.55
        points += out * (rim + brow - hole)[..., None] * bends
    mesh.grid(points, uv_grid(rows, columns), closed=True)
    # Two fins near the tip.
    for side in (1, -1):
        n, m = 26, 12
        along, out = np.meshgrid(np.linspace(0, 1, n), np.linspace(0, 1, m), indexing="ij")
        root_z = 372 + along * 272
        root_x = np.interp(root_z, [p[0] for p in PROFILE], [p[1] for p in PROFILE]) * 0.9
        span = 196 * np.sin(np.pi * along ** 0.62) ** 0.85
        thick = 9.0 * (1 - out) ** 0.7 * np.sin(np.pi * np.clip(along, 0.02, 0.98)) ** 0.5
        for face in (1, -1):
            sheet = np.stack([side * (root_x + span * out), face * thick, root_z - 34 * out * (1 - along)], axis=2)
            mesh.grid(sheet, np.stack([out * 0.2, along], axis=2), np.stack([out, np.zeros_like(out)], axis=2), flip=(side * face > 0))
    # Spines along the back, large ones in the middle.
    for lean, count, tall in ((0.0, 10, 1.0), (0.62, 8, 0.58), (-0.62, 8, 0.58)):
        for k in range(count):
            z = 176 + k * (400 / count)
            r = np.interp(z, [p[0] for p in PROFILE], [p[1] for p in PROFILE])
            up = np.array([math.sin(lean), math.cos(lean) * FLAT, 0.0])
            base = up * r * 0.95 + np.array([0, 0, z])
            size = tall * (62 - 3.2 * k)
            spike(mesh, base, up * np.array([1, 1 / FLAT, 1]) + np.array([0, 0, 0.75]), size, size * 0.23, 9)
    return mesh


def spike(mesh, base, way, length, width, steps):
    """A pointed cone."""
    way = np.asarray(way, float) / np.linalg.norm(way)
    right = np.cross(way, [0, 0, 1.0]) if abs(way[2]) < 0.95 else np.cross(way, [0, 1.0, 0])
    right /= np.linalg.norm(right)
    up = np.cross(right, way)
    rows = []
    for t in (0.0, 0.35, 0.7, 1.0):
        turn = np.linspace(0, math.tau, steps + 1)
        r = width * (1 - t) ** 0.85 + 0.01
        rows.append(np.asarray(base) + way * length * t + np.outer(np.cos(turn), right) * r + np.outer(np.sin(turn), up) * r)
    points = np.array(rows)
    mesh.grid(points, np.full((*points.shape[:2], 2), 0.5), flip=True, closed=True)


def ball(mesh, middle, radius, rows, columns):
    """A sphere with its pole towards -Z. UV.y is the angle from there, as a share of half a turn."""
    v, u = np.meshgrid(np.linspace(0, 1, rows), np.linspace(0, 1, columns), indexing="ij")
    points = np.stack([np.sin(v * math.pi) * np.cos(u * math.tau), np.sin(v * math.pi) * np.sin(u * math.tau), -np.cos(v * math.pi)], axis=2) * radius + np.array(middle)
    first = len(mesh.points)
    mesh.grid(points, np.stack([u, v], axis=2), closed=True)
    for i in range(first, len(mesh.points)):  # exact, also at the poles
        mesh.normals[i] = (mesh.points[i] - np.array(middle)) / radius


def look_along(way):
    """The rotation, as a quaternion, that turns -Z to a direction."""
    back = -np.asarray(way, float) / np.linalg.norm(way)
    right = np.cross([0, 1.0, 0], back)
    right /= np.linalg.norm(right)
    up = np.cross(back, right)
    m = np.stack([right, up, back], axis=1)
    w = math.sqrt(max(0.0, 1 + m[0, 0] + m[1, 1] + m[2, 2])) / 2
    return (float((m[2, 1] - m[1, 2]) / (4 * w)), float((m[0, 2] - m[2, 0]) / (4 * w)), float((m[1, 0] - m[0, 1]) / (4 * w)), float(w))


def eyes():
    meshes = []
    for n, (place, radius) in enumerate(EYES):
        # They look ahead and to the side, so that both can be seen from the front.
        eye = Mesh(f"Eye{n}", place, look_along((place[0] * 0.62, 8, -72)))
        ball(eye, (0, 0, 0), radius, 17, 25)
        meshes.append(eye)
    small = Mesh("Eyes")
    for place, radius in SMALL_EYES:
        ball(small, place, radius, 8, 11)
    meshes.append(small)
    return meshes


def maw():
    """The lips roll inwards from where the body ends, in deep folds."""
    mesh = Mesh("Maw")
    rows, columns, folds = 34, 145, 24
    curve = smooth([(-17, 57), (-24, 54), (-27, 50), (-24, 46.5), (-15, 45.5), (0, 47), (16, 44), (34, 37), (62, 26), (110, 14), (150, 9), (152, 0.5)], rows)
    angle = np.linspace(0, math.tau, columns)
    points = np.empty((rows, columns, 3))
    for i, (z, r) in enumerate(curve):
        t = i / (rows - 1)
        deep = 3.6 * min(1.0, t / 0.08) * max(0.0, 1.0 - t / 0.17)  # none where they meet the body
        fold = deep * np.abs(np.sin(angle * folds / 2 + 0.5 * np.sin(angle * 5))) ** 0.7
        points[i] = np.stack([np.cos(angle) * (r - fold), np.sin(angle) * (r - fold), z - fold * 0.8], axis=1)
    uv = uv_grid(rows, columns)
    uv[..., 1] *= 0.95
    mesh.grid(points, uv, flip=True, closed=True)
    half_of_beak(mesh, UPPER, 1)
    half_of_beak(mesh, LOWER, -1)
    return mesh


def half_of_beak(mesh, table, side):
    """A shell of horn. Its ridge is round, and it gets thinner towards the cutting edges."""
    rows, columns = 30, 23
    curve = smooth(table, rows)
    along = np.linspace(0, 1, rows)
    across = np.linspace(-1, 1, columns)
    turn = across * math.pi / 2
    way = np.gradient(curve[:, :2], axis=0)
    way /= np.linalg.norm(way, axis=1, keepdims=True)
    inwards = np.stack([way[:, 1], -way[:, 0]], axis=1) * -side  # from the ridge, as (z, y)
    for inside in (False, True):
        points, uv = np.empty((rows, columns, 3)), np.empty((rows, columns, 2))
        for i, (z, y, edge_z, edge_y, wide) in enumerate(curve):
            if inside:
                z, y = np.array([z, y]) + inwards[i] * HORN * (1 - along[i]) ** 0.4
            drop = 1 - np.cos(turn)
            points[i] = np.stack([np.sin(turn) * wide, y + (edge_y - y) * drop, z + (edge_z - z) * drop], axis=1)
            uv[i] = np.stack([along[i] + 0.10 * across ** 2 * (1 - along[i]), (2 if inside else 1) + 0.5 * np.abs(across) ** 3], axis=1)
        hinge = np.empty((rows, columns, 2))
        hinge[:] = (side * HINGE[0], HINGE[1])
        mesh.grid(points, uv, hinge, flip=(side > 0) == inside)


def arms():
    mesh = Mesh("Arms")
    rows, columns = 53, 15
    for arm in range(ARMS):
        long = arm in LONG_ARMS
        # KrakenArms.thickness() has to be the same.
        along = np.linspace(0, 1, rows)
        thick = (14 if long else 22) * (1 - along) ** (0.55 if long else 0.8) + 1.2
        if long:
            thick = np.where(along < 0.76, 14 * (1 - along) ** 0.55 + 1.2, 0) + np.where(along >= 0.76, 1.2 + 17 * np.sin(np.pi * np.clip((along - 0.70) / 0.30, 0, 1)) ** 0.8, 0)
        thick[-1] = 0.05
        uv = uv_grid(rows, columns)
        first = len(mesh.points)
        mesh.points.extend(np.array([(t, 0, 0) for t in np.repeat(thick, columns)]))
        mesh.normals.extend(np.tile([0, 1.0, 0], (rows * columns, 1)))
        mesh.uv.extend(uv.reshape(-1, 2))
        mesh.uv2.extend(np.zeros((rows * columns, 2)))
        mesh.colors.extend([arm] * (rows * columns))
        for i in range(rows - 1):
            for j in range(columns - 1):
                a, b, c, d = first + i * columns + j, first + i * columns + j + 1, first + (i + 1) * columns + j + 1, first + (i + 1) * columns + j
                mesh.corners.extend((a, b, c, a, c, d))
    return mesh


def write(path, meshes):
    """Writes a binary glTF file with a node for each mesh."""
    blob = bytearray()
    doc = {"asset": {"version": "2.0", "generator": "tools/build_kraken.py"}, "scene": 0, "scenes": [{"name": "Kraken", "nodes": list(range(len(meshes)))}],
           "nodes": [], "meshes": [], "accessors": [], "bufferViews": [], "materials": [{"name": "skin"}]}

    def store(array, kind, number, target, normalized=False):
        while len(blob) % 4:
            blob.append(0)
        raw = array.tobytes()
        doc["bufferViews"].append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(raw), "target": target})
        blob.extend(raw)
        accessor = {"bufferView": len(doc["bufferViews"]) - 1, "componentType": number, "count": len(array), "type": kind}
        if normalized:
            accessor["normalized"] = True
        elif kind == "VEC3":
            accessor["min"], accessor["max"] = array.min(axis=0).tolist(), array.max(axis=0).tolist()
        doc["accessors"].append(accessor)
        return len(doc["accessors"]) - 1

    total = 0
    for mesh in meshes:
        colors = np.zeros((len(mesh.points), 4), np.uint8)
        colors[:, 0], colors[:, 3] = mesh.colors, 255
        attributes = {
            "POSITION": store(np.array(mesh.points, "<f4"), "VEC3", 5126, 34962), "NORMAL": store(np.array(mesh.normals, "<f4"), "VEC3", 5126, 34962),
            "TEXCOORD_0": store(np.array(mesh.uv, "<f4"), "VEC2", 5126, 34962), "TEXCOORD_1": store(np.array(mesh.uv2, "<f4"), "VEC2", 5126, 34962),
            "COLOR_0": store(colors, "VEC4", 5121, 34962, True)}
        indices = store(np.array(mesh.corners, "<u4"), "SCALAR", 5125, 34963)
        doc["meshes"].append({"name": mesh.name, "primitives": [{"attributes": attributes, "indices": indices, "material": 0}]})
        doc["nodes"].append({"name": mesh.name, "mesh": len(doc["meshes"]) - 1, "translation": list(mesh.place), "rotation": list(mesh.turn)})
        total += len(mesh.corners) // 3
    while len(blob) % 4:
        blob.append(0)
    doc["buffers"] = [{"byteLength": len(blob)}]
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    with open(path, "wb") as file:
        file.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(text) + 8 + len(blob)))
        file.write(struct.pack("<II", len(text), 0x4E4F534A) + text)
        file.write(struct.pack("<II", len(blob), 0x004E4942) + bytes(blob))
    print(f"{path.name}: {total} triangles in {len(meshes)} parts, {path.stat().st_size // 1024} KB")


def check(mesh):
    """Every triangle has to face the way that its corners say."""
    points, normals, corners = np.array(mesh.points), np.array(mesh.normals), np.array(mesh.corners).reshape(-1, 3)
    a, b, c = points[corners[:, 0]], points[corners[:, 1]], points[corners[:, 2]]
    faces = np.cross(b - a, c - a)
    large = np.linalg.norm(faces, axis=1) > 0.5
    wrong = np.sum(faces * normals[corners].sum(axis=1), axis=1)[large] < 0
    assert wrong.mean() < 0.01, f"{mesh.name}: {wrong.mean():.0%} of the triangles are inside out"


if __name__ == "__main__":
    parts = [body(), *eyes(), maw(), arms()]
    for part in parts[:-1]:  # the arms get their shape in the shader
        check(part)
    write(MODEL, parts)
