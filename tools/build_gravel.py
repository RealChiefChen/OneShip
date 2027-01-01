"""Builds simpler versions of the asteroids, for the thousands of them that there are in a cluster.

    python3 tools/build_gravel.py          (needs Python 3 with numpy)

Reads assets/models/asteroid_1.obj and its four siblings and writes assets/models/gravel.glb. Godot picks up the
result the next time its window gets focus. In there is every asteroid three times, with fewer and fewer triangles:
Rock1_320, Rock1_80, Rock1_20, Rock2_320 and so on. world/asteroid_cluster.gd draws those that are farther away
with fewer of them.

An asteroid is an icosahedron whose faces have been divided into four, three times in a row, before it was given
its bumps. The corners that came first are still the first ones in the file, and every four faces in a row were
one before. So the simpler versions are already in there, with the same bumps, only without the smallest ones.
They are a little smaller, because their faces cut off what is round. That is made up for, so that nobody can see
it when one takes the place of another.
"""
import sys
from pathlib import Path

import numpy as np

sys.dont_write_bytecode = True  # or this would leave a folder behind in the project
from build_station import Part, write_model

MODELS = Path(__file__).resolve().parent.parent / "assets/models"
PAINT = {"rock": ((0.214, 0.179, 0.155), 0.0, 0.95, None)}  # the game paints them with the same material as all others
CORNERS = {320: 162, 80: 42, 20: 12}


def volume(a, b, c):
    return (a * np.cross(b, c)).sum() / 6.0


parts = []
for number in range(1, 6):
    corners, faces = [], []
    for line in (MODELS / f"asteroid_{number}.obj").read_text().splitlines():
        what, *values = line.split() or [""]
        if what == "v":
            corners.append([float(value) for value in values])
        elif what == "f":
            faces.append([int(value.split("/")[0]) - 1 for value in values])
    assert len(corners) == 642 and len(faces) == 1280, "This is not an icosahedron that was divided three times."
    corners, faces = np.array(corners), np.array(faces)
    whole = volume(*(corners[faces[:, k]] for k in range(3)))
    told = []
    while len(faces) > 20:
        faces = np.stack([faces[k::4, 0] for k in range(3)], axis=1)
        assert faces.max() < CORNERS[len(faces)] and len(np.unique(faces)) == CORNERS[len(faces)], "The faces are in another order."
        grown = corners * (whole / volume(*(corners[faces[:, k]] for k in range(3)))) ** (1 / 3)
        part = Part(f"Rock{number}_{len(faces)}")
        for face in faces:
            a, b, c = grown[face]
            part.quad("rock", a, b, c, c, a + b + c)
        parts.append(part)
        told.append("%d triangles %.3f times as large" % (len(faces), np.linalg.norm(grown[0]) / np.linalg.norm(corners[0])))
    print(f"asteroid_{number}: farthest bump {np.linalg.norm(corners, axis=1).max():.2f},", ", ".join(told))
write_model(MODELS / "gravel.glb", parts, PAINT, "Gravel", "tools/build_gravel.py")
