"""Shapes for the tools that build the bar and those who are in it, and the file they go into.

A Mesh collects triangles. Every corner has a color and up to four more numbers for the shader, and
for models that move also the bones that it hangs on. See build_bar.py and build_folk.py.
"""
import json
import struct

import numpy as np

TAU = 2.0 * np.pi


def vec(*p):
    return np.array(p, float)


def unit(v):
    v = np.asarray(v, float)
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


class Mesh:
    def __init__(self, name):
        self.name = name
        self.rows = []    # position, normal, color, uv, uv2, bones, weights
        self.count = 0
        self.faces = []

    def add(self, points, faces, color=(1, 1, 1, 0), uv=(0, 0), uv2=(0, 0), smooth=True, bones=(0, 0, 0, 0), weights=(1, 0, 0, 0)):
        """`color` and everything after it can be one value for all points, or one for each of them."""
        points = np.asarray(points, float)
        faces = np.asarray(faces, int)
        parts = [np.broadcast_to(np.asarray(part, float), (len(points), size)) for part, size in ((color, 4), (uv, 2), (uv2, 2), (bones, 4), (weights, 4))]
        a, b, c = points[faces[:, 0]], points[faces[:, 1]], points[faces[:, 2]]
        across = np.cross(b - a, c - a)
        faces = faces[np.linalg.norm(across, axis=1) > 1e-10]
        across = across[np.linalg.norm(across, axis=1) > 1e-10]
        if smooth:
            normals = np.zeros_like(points)
            for k in range(3):
                np.add.at(normals, faces[:, k], across)
            # Corners at the same place belong together, even if a shape is closed there.
            key = np.round(points, 5)
            _, same = np.unique(key, axis=0, return_inverse=True)
            total = np.zeros((same.max() + 1, 3))
            np.add.at(total, same.reshape(-1), normals)
            normals = unit(total[same.reshape(-1)])
        else:
            order = faces.reshape(-1)
            points = points[order]
            parts = [part[order] for part in parts]
            normals = np.repeat(unit(across), 3, axis=0)
            faces = np.arange(len(order)).reshape(-1, 3)
        color, uv, uv2, bones, weights = parts
        self.rows.append(np.hstack([points, normals, color, uv, uv2, bones, weights]))
        self.faces.append(faces + self.count)
        self.count += len(points)

    def table(self):
        return np.vstack(self.rows), np.vstack(self.faces)


# ------------------------------------------------------------- where the corners are

def grid_faces(across, down, closed=False):
    """Triangles for `down` rows with `across` corners each. A closed one goes all the way round."""
    faces = []
    for j in range(down - 1):
        for i in range(across if closed else across - 1):
            a, b = j * across + i, j * across + (i + 1) % across
            c, d = a + across, b + across
            faces += [(a, b, d), (a, d, c)]
    return np.array(faces, int)


def facing(points, faces, middles):
    """Turns all triangles so that they face away from `middles`."""
    a, b, c = points[faces[:, 0]], points[faces[:, 1]], points[faces[:, 2]]
    out = np.sum(np.cross(b - a, c - a) * ((a + b + c) / 3.0 - middles))
    return faces if out >= 0.0 else faces[:, ::-1]


def plate(corner, along, up, columns, rows):
    """A flat grid. It faces to where `along` x `up` points."""
    u, v = np.meshgrid(np.linspace(0, 1, columns + 1), np.linspace(0, 1, rows + 1))
    points = corner + u.reshape(-1, 1) * along + v.reshape(-1, 1) * up
    return points, grid_faces(columns + 1, rows + 1), np.stack([u.reshape(-1) * np.linalg.norm(along), v.reshape(-1) * np.linalg.norm(up)], 1)


def box(middle, size, turn=0.0, cell=0.5):
    """Six flat grids. Returns a list, because every side has hard edges."""
    c, s = np.cos(turn), np.sin(turn)
    x, y, z = vec(c, 0, -s), vec(0, 1, 0), vec(s, 0, c)
    half = np.asarray(size, float) / 2.0
    sides = []
    for out, along, up, d, w, h in ((x, z, y, half[0], half[2], half[1]), (-x, z, y, half[0], half[2], half[1]), (y, x, z, half[1], half[0], half[2]),
                                    (-y, x, z, half[1], half[0], half[2]), (z, x, y, half[2], half[0], half[1]), (-z, x, y, half[2], half[0], half[1])):
        points, faces, _ = plate(np.asarray(middle, float) + out * d - along * w - up * h, along * 2 * w, up * 2 * h, max(1, int(np.ceil(2 * w / cell))), max(1, int(np.ceil(2 * h / cell))))
        sides.append((points, facing(points, faces, np.asarray(middle, float))))
    return sides


def lathe(profile, middle=(0, 0, 0), steps=24, start=0.0, end=TAU):
    """Turns a line of (radius, height) around the upright axis."""
    whole = end - start > TAU - 1e-6
    count = steps if whole else steps + 1
    angles = start + (end - start) * np.arange(count) / steps
    profile = np.asarray(profile, float)
    points = np.array([(r * np.cos(a), y, r * np.sin(a)) for r, y in profile for a in angles]) + middle
    faces = grid_faces(count, len(profile), whole)
    return points, faces


def lathe_out(profile, middle=(0, 0, 0), steps=24, start=0.0, end=TAU, inwards=False):
    points, faces = lathe(profile, middle, steps, start, end)
    # The outside is to the right of the line, seen with the axis on the left and going up.
    a, b, c = (points[faces[:, k]] - middle for k in range(3))
    normal = np.cross(b - a, c - a)
    at = (a + b + c) / 3.0
    profile = np.asarray(profile, float)
    count = len(points) // len(profile)
    row = np.minimum(faces.min(axis=1) // count, len(profile) - 2)
    along = profile[row + 1] - profile[row]
    out = unit(np.stack([at[:, 0], np.zeros(len(at)), at[:, 2]], 1)) * along[:, 1:2] - vec(0, 1, 0) * along[:, 0:1]
    if np.sum(normal * out) * (-1.0 if inwards else 1.0) < 0.0:
        faces = faces[:, ::-1]
    return points, faces


def frames(line):
    """Two directions across a line for each of its points, without twisting along the way."""
    line = np.asarray(line, float)
    ways = unit(np.gradient(line, axis=0))
    first = vec(0, 1, 0) if abs(ways[0][1]) < 0.9 else vec(1, 0, 0)
    side = unit(np.cross(ways[0], first))
    sides = []
    for way in ways:
        side = unit(side - way * np.dot(side, way))
        sides.append(side)
    sides = np.array(sides)
    return sides, np.cross(ways, sides)


def tube(line, radii, steps=10, flat=1.0, caps=True):
    """A round thing along a line, with a radius for each point. `flat` squeezes it."""
    line = np.asarray(line, float)
    radii = np.broadcast_to(np.asarray(radii, float), (len(line),))
    one, other = frames(line)
    angles = np.arange(steps) * TAU / steps
    points = np.array([line[k] + (one[k] * np.cos(a) + other[k] * np.sin(a) * flat) * radii[k] for k in range(len(line)) for a in angles])
    faces = grid_faces(steps, len(line), True)
    middles = np.repeat(line[:-1], steps * 2, axis=0) * 0.5 + np.repeat(line[1:], steps * 2, axis=0) * 0.5
    faces = facing(points, faces, middles)
    if caps:
        for end, tip, k in ((0, line[0], 0), (len(line) - 1, line[-1], -1)):
            points = np.vstack([points, tip])
            fan = np.array([(end * steps + i, end * steps + (i + 1) % steps, len(points) - 1) for i in range(steps)])
            faces = np.vstack([faces, facing(points, fan, line[1] if k == 0 else line[-2])])
    return points, faces


def ball(middle, radii, columns=14, rows=9):
    radii = np.broadcast_to(np.asarray(radii, float), (3,))
    v = np.linspace(-np.pi / 2, np.pi / 2, rows)
    points = np.array([(np.cos(b) * np.cos(a), np.sin(b), np.cos(b) * np.sin(a)) for b in v for a in np.arange(columns) * TAU / columns]) * radii + middle
    faces = grid_faces(columns, rows, True)
    return points, facing(points, faces, np.asarray(middle, float))


# ------------------------------------------------------------------- the file

def save(path, meshes, bones=None, title="Scene", tool=""):
    """Writes a binary glTF file with a node for each mesh. `bones` is a list of skeletons, each of them
    (name, [(bone, parent or -1, where)], names of the meshes that hang on it)."""
    blob = bytearray()
    doc = {"asset": {"version": "2.0", "generator": tool}, "scene": 0, "scenes": [{"name": title, "nodes": []}], "nodes": [], "meshes": [],
           "accessors": [], "bufferViews": [], "materials": [{"name": "paint"}]}

    def store(array, kind, number, target=None, normalized=False):
        while len(blob) % 4:
            blob.append(0)
        raw = array.tobytes()
        view = {"buffer": 0, "byteOffset": len(blob), "byteLength": len(raw)}
        if target:
            view["target"] = target
        doc["bufferViews"].append(view)
        blob.extend(raw)
        accessor = {"bufferView": len(doc["bufferViews"]) - 1, "componentType": number, "count": len(array), "type": kind}
        if normalized:
            accessor["normalized"] = True
        if kind == "VEC3":
            accessor["min"], accessor["max"] = array.min(axis=0).tolist(), array.max(axis=0).tolist()
        doc["accessors"].append(accessor)
        return len(doc["accessors"]) - 1

    skin_of = {}
    for name, skeleton, members in bones or []:
        for member in members:
            skin_of[member] = name
    skins = {}
    total = 0
    roots = []
    for name, skeleton, members in bones or []:
        first = len(doc["nodes"])
        holder = {"name": name, "children": []}
        doc["nodes"].append(holder)
        roots.append(first)
        joints = []
        for bone, parent, where in skeleton:
            node = {"name": bone, "translation": [round(float(x), 5) for x in (np.asarray(where) - (np.asarray(skeleton[parent][2]) if parent >= 0 else 0.0))]}
            doc["nodes"].append(node)
            joints.append(len(doc["nodes"]) - 1)
            if parent >= 0:
                doc["nodes"][joints[parent]].setdefault("children", []).append(joints[-1])
            else:
                holder["children"].append(joints[-1])
        inverse = np.array([np.array([[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [-w[0], -w[1], -w[2], 1]], np.float32) for _, _, w in skeleton]).reshape(len(skeleton), 16)
        doc.setdefault("skins", []).append({"name": name, "joints": joints, "inverseBindMatrices": store(inverse, "MAT4", 5126)})
        skins[name] = (len(doc["skins"]) - 1, first)
    for mesh in meshes:
        rows, faces = mesh.table()
        rows = np.round(rows, 5)
        rows[:, 6:10] = np.round(np.clip(rows[:, 6:10], 0, 1) * 255) / 255
        table, order = np.unique(rows, axis=0, return_inverse=True)
        order = order.reshape(-1)
        attributes = {"POSITION": store(table[:, 0:3].astype(np.float32), "VEC3", 5126, 34962), "NORMAL": store(table[:, 3:6].astype(np.float32), "VEC3", 5126, 34962),
                      "COLOR_0": store(np.round(table[:, 6:10] * 255).astype(np.uint8), "VEC4", 5121, 34962, True),
                      "TEXCOORD_0": store(table[:, 10:12].astype(np.float32), "VEC2", 5126, 34962), "TEXCOORD_1": store(table[:, 12:14].astype(np.float32), "VEC2", 5126, 34962)}
        node = {"name": mesh.name, "mesh": len(doc["meshes"])}
        if mesh.name in skin_of:
            attributes["JOINTS_0"] = store(table[:, 14:18].astype(np.uint8), "VEC4", 5121, 34962)
            attributes["WEIGHTS_0"] = store((table[:, 18:22] / np.maximum(table[:, 18:22].sum(1, keepdims=True), 1e-6)).astype(np.float32), "VEC4", 5126, 34962)
            node["skin"] = skins[skin_of[mesh.name]][0]
        doc["meshes"].append({"name": mesh.name, "primitives": [{"attributes": attributes, "indices": store(order[faces].reshape(-1).astype(np.uint32), "SCALAR", 5125, 34963), "material": 0}]})
        doc["nodes"].append(node)
        if mesh.name in skin_of:
            doc["nodes"][skins[skin_of[mesh.name]][1]]["children"].append(len(doc["nodes"]) - 1)
        else:
            roots.append(len(doc["nodes"]) - 1)
        total += len(faces)
    doc["scenes"][0]["nodes"] = roots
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
