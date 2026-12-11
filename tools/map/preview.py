"""Draws the map without Roblox Studio, and checks that a wide vehicle can reach everything.

    lune run tools/map/build preview.json
    python tools/map/preview.py preview.json <output folder>

Needs numpy and Pillow. A rough picture only: flat colours, one light, no shadows or text.
"""

import collections
import json
import sys

import numpy as np
from PIL import Image

VEHICLE_RADIUS = 6  # studs: the trailer truck is 8.5 wide
CELL = 2
SPAWN = (55, 22)
REACH = 14  # how close a vehicle must get to a pile or shop
WALL_HEIGHT = 8

BOX = np.array([[x, y, z] for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)], float) / 2
BOX_FACES = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
# Roblox wedge: the slope rises from the front (-Z) bottom edge to the back (+Z) top edge.
WEDGE = np.array([[-1, -1, -1], [1, -1, -1], [-1, -1, 1], [1, -1, 1], [-1, 1, 1], [1, 1, 1]], float) / 2
WEDGE_FACES = [(0, 1, 3, 2), (2, 3, 5, 4), (0, 4, 5, 1), (0, 2, 4), (1, 5, 3)]
LIGHT = np.array([0.45, 0.8, -0.4]) / np.linalg.norm([0.45, 0.8, -0.4])


def corners(part):
    c = np.array(part["c"])
    shape = WEDGE if part["w"] else BOX
    return (shape * np.array(part["s"])) @ c[3:].reshape(3, 3).T + c[:3]


def render(parts, eye, target, path, size=(1280, 720), fov=70, sky=(170, 210, 240), dim=1.0):
    w, h = size
    eye, target = np.array(eye, float), np.array(target, float)
    f = target - eye
    f /= np.linalg.norm(f)
    r = np.cross(f, [0, 1, 0])
    r /= np.linalg.norm(r)
    u = np.cross(r, f)
    view = np.stack([r, u, f])
    focal = (h / 2) / np.tan(np.radians(fov / 2))
    color = np.empty((h, w, 3))
    color[:] = np.array(sky) / 255
    depth = np.zeros((h, w))  # 1/distance; bigger is nearer
    near = 1.0
    for part in parts:
        if part["t"] >= 1:
            continue
        pts = corners(part)
        cam = (pts - eye) @ view.T
        if cam[:, 2].max() < near:
            continue
        base = np.array(part["k"])
        center = pts.mean(axis=0)
        for face in WEDGE_FACES if part["w"] else BOX_FACES:
            p = pts[list(face)]
            n = np.cross(p[1] - p[0], p[2] - p[0])
            length = np.linalg.norm(n)
            if length < 1e-9:
                continue
            n /= length
            if n @ (p.mean(axis=0) - center) < 0:
                n = -n
            if n @ (eye - p[0]) <= 0:
                continue
            shade = 1.0 if part["n"] else (0.55 + 0.45 * max(0, n @ LIGHT)) * dim
            poly = [q for q in cam[list(face)]]
            # Clip against the near plane.
            clipped = []
            for i, a in enumerate(poly):
                b = poly[(i + 1) % len(poly)]
                if a[2] >= near:
                    clipped.append(a)
                if (a[2] >= near) != (b[2] >= near):
                    t = (near - a[2]) / (b[2] - a[2])
                    clipped.append(a + (b - a) * t)
            if len(clipped) < 3:
                continue
            c = np.array(clipped)
            sx = w / 2 + focal * c[:, 0] / c[:, 2]
            sy = h / 2 - focal * c[:, 1] / c[:, 2]
            iz = 1 / c[:, 2]
            for i in range(1, len(c) - 1):
                tri(color, depth, sx[[0, i, i + 1]], sy[[0, i, i + 1]], iz[[0, i, i + 1]], np.minimum(base * shade, 1), np.array(sky) / 255)
    Image.fromarray((color * 255).astype("uint8")).save(path)


def tri(color, depth, x, y, iz, rgb, sky):
    h, w = depth.shape
    x0, x1 = max(int(np.floor(x.min())), 0), min(int(np.ceil(x.max())) + 1, w)
    y0, y1 = max(int(np.floor(y.min())), 0), min(int(np.ceil(y.max())) + 1, h)
    if x0 >= x1 or y0 >= y1:
        return
    area = (x[1] - x[0]) * (y[2] - y[0]) - (x[2] - x[0]) * (y[1] - y[0])
    if abs(area) < 1e-6:
        return
    gx, gy = np.meshgrid(np.arange(x0, x1) + 0.5, np.arange(y0, y1) + 0.5)
    b1 = ((gx - x[0]) * (y[2] - y[0]) - (x[2] - x[0]) * (gy - y[0])) / area
    b2 = ((x[1] - x[0]) * (gy - y[0]) - (gx - x[0]) * (y[1] - y[0])) / area
    b0 = 1 - b1 - b2
    inside = (b0 >= 0) & (b1 >= 0) & (b2 >= 0)
    z = b0 * iz[0] + b1 * iz[1] + b2 * iz[2]
    part = depth[y0:y1, x0:x1]
    win = inside & (z > part)
    part[win] = z[win]
    fog = np.clip((1 / z[win] - 300) / 1200, 0, 0.6)[:, None]
    color[y0:y1, x0:x1][win] = rgb * (1 - fog) + sky * fog


def reachable(parts, targets):
    x0, z0 = -270, -260
    nx, nz = 540 // CELL, 970 // CELL
    blocked = np.zeros((nx, nz), bool)
    xs = x0 + (np.arange(nx) + 0.5) * CELL
    zs = z0 + (np.arange(nz) + 0.5) * CELL
    gx, gz = np.meshgrid(xs, zs, indexing="ij")
    for part in parts:
        if not part["solid"] or part["name"] == "Ground" or "ZoneGate" in part["name"]:
            continue
        pts = corners(part)
        if pts[:, 1].min() > WALL_HEIGHT or pts[:, 1].max() < 0.8:
            continue
        c = np.array(part["c"])
        m = c[3:].reshape(3, 3)
        near = (abs(gx - c[0]) < 80) & (abs(gz - c[2]) < 80)
        lx = abs((gx - c[0]) * m[0, 0] + (gz - c[2]) * m[2, 0])
        lz = abs((gx - c[0]) * m[0, 2] + (gz - c[2]) * m[2, 2])
        dx = np.maximum(lx - part["s"][0] / 2, 0)
        dz = np.maximum(lz - part["s"][2] / 2, 0)
        blocked |= near & (dx * dx + dz * dz < VEHICLE_RADIUS**2)
    start = (int((SPAWN[0] - x0) / CELL), int((SPAWN[1] - z0) / CELL))
    seen = np.zeros_like(blocked)
    seen[start] = True
    queue = collections.deque([start])
    while queue:
        i, j = queue.popleft()
        for a, b in ((i + 1, j), (i - 1, j), (i, j + 1), (i, j - 1)):
            if 0 <= a < nx and 0 <= b < nz and not seen[a, b] and not blocked[a, b]:
                seen[a, b] = True
                queue.append((a, b))
    ok = True
    for name, x, z in targets:
        d = np.sqrt((gx - x) ** 2 + (gz - z) ** 2)
        best = d[seen].min()
        if best > REACH:
            ok = False
            print(f"FAIL {name} at ({x}, {z}): a vehicle gets no closer than {best:.0f} studs")
    edge = seen[0].any() or seen[-1].any() or seen[:, 0].any() or seen[:, -1].any()
    if edge:
        ok = False
        print("FAIL a vehicle can drive off the edge of the map")
    print("reach check:", "ok" if ok else "FAILED")
    img = np.zeros((nz, nx, 3), "uint8") + 60
    img[seen.T] = (90, 170, 90)
    img[blocked.T] = (170, 60, 60)
    for _, x, z in targets:
        img[int((z - z0) / CELL) - 2 : int((z - z0) / CELL) + 2, int((x - x0) / CELL) - 2 : int((x - x0) / CELL) + 2] = (255, 255, 0)
    return img, ok


VIEWS = {
    "1-top-community": ((0, 420, -330), (0, 0, -20), 1.0),
    "2-spawn": ((55, 9, 40), (55, 5, -20), 1.0),
    "3-soi": ((-150, 14, 60), (60, 8, 60), 1.0),
    "4-plots": ((-200, 45, -150), (40, 0, -150), 1.0),
    "5-factory": ((-200, 14, 85), (-222, 8, 140), 1.0),
    "6-night-gate": ((0, 14, 105), (0, 12, 200), 1.0),
    "7-night-lane": ((-8, 10, 228), (130, 8, 228), 0.5),
    "8-night-top": ((0, 160, 130), (0, 0, 290), 0.6),
    "9-gold-shop": ((128, 9, 320), (176, 6, 320), 0.6),
    "10-temple-road": ((0, 12, 410), (0, 12, 540), 1.0),
    "11-temple-top": ((-60, 130, 420), (0, 10, 600), 1.0),
    "12-brass": ((125, 10, 508), (142, 6, 545), 1.0),
}

if __name__ == "__main__":
    with open(sys.argv[1], encoding="utf-8") as file:
        data = json.load(file)
    out = sys.argv[2]
    wanted = sys.argv[3:]
    picture, good = reachable(data["parts"], data["targets"])
    Image.fromarray(picture).save(f"{out}/reach.png")
    for name, (eye, target, dim) in VIEWS.items():
        if wanted and not any(name.startswith(w + "-") for w in wanted):
            continue
        sky = (170, 210, 240) if dim == 1 else (40, 36, 70)
        render(data["parts"], eye, target, f"{out}/{name}.png", sky=sky, dim=dim)
    sys.exit(0 if good else 1)
