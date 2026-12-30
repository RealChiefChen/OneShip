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
  Maw      the throat and three rings of teeth. For teeth, UV is the angle around the mouth and
           1, and UV2 is where their hinge is: how far from the middle, and how deep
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
# Rings of teeth: how many, how long, how far from the middle and how deep.
TEETH = [(24, 27.0, 54.0, -13.0), (19, 21.0, 43.0, 5.0), (14, 16.0, 31.0, 24.0)]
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
    # Sockets for the eyes, with heavy lids above them that make it look angry.
    for (x, y, z), r in EYES + SMALL_EYES:
        middle = np.array([x, y, z], float)
        away = points - middle
        far = np.linalg.norm(away, axis=2)
        out = points * np.array([1, 1, 0])
        out /= np.maximum(np.linalg.norm(out, axis=2, keepdims=True), 1e-6)
        rim = np.exp(-((far - r * 1.22) / (r * 0.34)) ** 2) * r * 0.42
        brow = np.exp(-((away[..., 1] - r * 0.95) / (r * 0.5)) ** 2 - (far / (r * 2.0)) ** 2) * r * 0.62
        hole = np.exp(-(far / (r * 0.75)) ** 2) * r * 0.55
        points += out * (rim + brow - hole)[..., None]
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


def spike(mesh, base, way, length, width, steps, uv=(0.5, 0.5), uv2=None, bend=0.0):
    """A pointed cone. `bend` lets its tip lean towards the middle of the ship."""
    way = np.asarray(way, float) / np.linalg.norm(way)
    right = np.cross(way, [0, 0, 1.0]) if abs(way[2]) < 0.95 else np.cross(way, [0, 1.0, 0])
    right /= np.linalg.norm(right)
    up = np.cross(right, way)
    rows = []
    for t in (0.0, 0.35, 0.7, 1.0):
        turn = np.linspace(0, math.tau, steps + 1)
        r = width * (1 - t) ** 0.85 + 0.01
        middle = np.asarray(base) + way * length * t + (-np.asarray(base) * np.array([1, 1, 0])) * bend * t * t
        rows.append(middle + np.outer(np.cos(turn), right) * r + np.outer(np.sin(turn), up) * r)
    points = np.array(rows)
    shape = points.shape[:2]
    grid = np.empty((*shape, 2))
    grid[:] = uv
    second = None
    if uv2 is not None:
        second = np.empty((*shape, 2))
        second[:] = uv2
    mesh.grid(points, grid, second, flip=True, closed=True)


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
    mesh = Mesh("Maw")
    curve = smooth([(-17, 57), (-10, 55), (8, 48), (30, 37), (62, 25), (110, 14), (150, 9), (152, 0.5)], 22)
    angle = np.linspace(0, math.tau, 37)
    points = np.stack([np.stack([np.cos(angle) * r, np.sin(angle) * r, np.full(37, z)], axis=1) for z, r in curve])
    uv = uv_grid(22, 37)
    uv[..., 1] *= 0.99  # exactly 1 is for teeth
    mesh.grid(points, uv, flip=True, closed=True)
    for count, length, radius, depth in TEETH:
        for k in range(count):
            a = math.tau * (k + 0.5 * (count % 2)) / count
            out = np.array([math.cos(a), math.sin(a), 0.0])
            size = length * (1.0 if k % 2 else 0.78)
            # They stand wide open. The shader turns them inwards when the mouth closes.
            spike(mesh, out * radius + np.array([0, 0, depth]), out * 0.25 + np.array([0, 0, -1.0]), size, size * 0.17, 7, (a / math.tau, 1.0), (radius, depth), 0.10)
    return mesh


def arms():
    mesh = Mesh("Arms")
    rows, columns = 43, 11
    for arm in range(ARMS):
        long = arm in LONG_ARMS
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
