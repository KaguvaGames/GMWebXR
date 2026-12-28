"""Makes the room of the VR demo, an astronomer's tower, out of nothing: shapes, colours, and the light on them, worked out once.

    python tools/make_tower.py [fast]        needs numpy, scipy and Pillow; about two minutes

Writes to source/GMWebXR_gml/datafiles/xr:
    tower.jpg   every surface side by side, colour times light. A headset only has to draw it: no lights, one draw call.
    tower.bin   triangles: position (3 x f32), normal and gloss (4 x u8), place in the picture (2 x f32) = 24 bytes a corner
Meters, +Y up, -Z ahead, like WebXR. Ours, free to use.
"""
import multiprocessing as mp
import os
import sys
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "source", "GMWebXR_gml", "datafiles", "xr")
FAST = "fast" in sys.argv
SIZE = 2048                 # the picture; its light is worked out at a half (lamps) and a quarter (everything else) of that
R, H = 3.2, 2.5             # the round room, and where the dome begins
WINDOWS = [(-58, 11, 0.95, 2.1), (58, 11, 0.95, 2.1)]       # angle from ahead, half its width in degrees, from, to
SLIT = 0.72                 # half the width of the dome's opening
MOON = np.array([0.10, 0.80, -0.50]); MOON /= np.linalg.norm(MOON)
LAMPS = [((0, 1.30, -0.35), (1.0, 0.66, 0.32), 1.55), ((-2.05, 1.86, -1.05), (1.0, 0.55, 0.22), 0.95), ((2.305, 1.12, 0.863), (1.0, 0.62, 0.28), 0.62), ((1.6, 1.95, 1.9), (1.0, 0.52, 0.2), 0.75)]
rng = np.random.default_rng(3)
patches, solids = [], []


def norm(v): return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


def frame(axis):
    a = norm(np.array(axis, float))
    b = norm(np.cross(a, [0, 0, 1] if abs(a[2]) < 0.9 else [1, 0, 0]))
    return np.stack([b, np.cross(a, b), a], 1)              # columns: across, across, along


def turn(deg):
    c, s = np.cos(np.radians(deg)), np.sin(np.radians(deg))
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])


def patch(fn, w, h, nu, nv, mat, dens=1.0, gloss=0.0, glow=0.0, seed=0):
    patches.append(dict(fn=fn, w=w, h=h, nu=nu, nv=nv, mat=mat, dens=dens, gloss=gloss, glow=glow, seed=seed + len(patches)))


def box(c, half, mat, rot=None, dens=1.6, gloss=0.0, solid=True, top=None, glow=0.0, skip=()):
    c, half, rot = np.array(c, float), np.array(half, float), np.eye(3) if rot is None else rot
    for ax in range(3):
        for sg in (1, -1):
            if (ax, sg) in skip: continue
            u, v = [(2, 1), (0, 2), (0, 1)][ax]
            def fn(a, b, ax=ax, sg=sg, u=u, v=v):
                p = np.zeros(a.shape + (3,)); p[..., ax] = sg * half[ax]
                p[..., u] = (a - 0.5) * 2 * half[u]; p[..., v] = (0.5 - b) * 2 * half[v]
                n = np.zeros(p.shape); n[..., ax] = sg
                return c + p @ rot.T, n @ rot.T
            patch(fn, 2 * half[u], 2 * half[v], 1, 1, top if (top and ax == 1 and sg == 1) else mat, dens * (0.4 if mat == "book" and ax == 0 else 1), gloss, glow)
    if solid: solids.append(("box", c, half, rot))


def tube(a, b, r0, r1, mat, seg=20, caps=True, dens=1.6, gloss=0.0, solid=True, glow=0.0, inner=0.0):
    a, b = np.array(a, float), np.array(b, float)
    f, l = frame(b - a), np.linalg.norm(b - a)
    def side(u, v):
        g = u * 2 * np.pi; r = r0 + (r1 - r0) * v
        d = np.stack([np.cos(g), np.sin(g), np.zeros_like(g)], -1)
        n = norm(d + np.array([0, 0, (r0 - r1) / l]))
        return a + (d * r[..., None] + np.stack([0 * v, 0 * v, v * l], -1)) @ f.T, n @ f.T
    patch(side, np.pi * (r0 + r1), l, seg, 1, mat, dens, gloss, glow)
    if caps:
        for end, r, s in ((a, r0, -1), (b, r1, 1)):
            if r < 0.004: continue
            def cap(u, v, end=end, r=r, s=s):
                g = u * 2 * np.pi; q = r * (inner + (1 - inner) * v)
                d = np.stack([np.cos(g) * q, np.sin(g) * q, np.zeros_like(g)], -1)
                n = np.zeros(d.shape); n[..., 2] = s
                return end + d @ f.T, n @ f.T
            patch(cap, np.pi * r, r, seg, 1, mat, dens, gloss, glow)
    if solid: solids.append(("tube", a, f[:, 2], l, (r0 + r1) / 2))


def ball(c, r, mat, seg=20, dens=1.6, gloss=0.0, solid=True, glow=0.0, squash=1.0, spin=None):
    c = np.array(c, float); spin = np.eye(3) if spin is None else spin
    def fn(u, v):
        g, t = u * 2 * np.pi, v * np.pi
        d = np.stack([np.sin(t) * np.cos(g), np.cos(t), np.sin(t) * np.sin(g)], -1)
        return c + (d * r * np.array([1, squash, 1])) @ spin.T, norm(d / np.array([1, squash, 1])) @ spin.T
    patch(fn, 2 * np.pi * r * 0.8, np.pi * r, seg, seg // 2 + 2, mat, dens, gloss, glow)
    if solid: solids.append(("ball", c, r))


def ring(c, axis, r, thick, mat, seg=48, dens=1.6, gloss=0.0, part=1.0, start=0.0, solid=False):
    c, f = np.array(c, float), frame(axis)
    def fn(u, v):
        g, t = (start + u * part) * 2 * np.pi, v * 2 * np.pi
        d = np.stack([np.cos(g), np.sin(g), np.zeros_like(g)], -1)
        n = d * np.cos(t)[..., None] + np.stack([0 * t, 0 * t, np.sin(t)], -1)
        return c + (d * r + n * thick) @ f.T, n @ f.T
    patch(fn, 2 * np.pi * r * part, 2 * np.pi * thick, seg, 7, mat, dens, gloss)


# ------------------------------------------------------------------------------------------------ what is in the room
def around(deg, r, y=0.0): return np.array([np.sin(np.radians(deg)) * r, y, -np.cos(np.radians(deg)) * r])


def wall(a0, a1, y0, y1):
    n = max(1, int(abs(a1 - a0) / 6))
    def fn(u, v):
        g = np.radians(a0 + (a1 - a0) * u); y = y1 + (y0 - y1) * v
        return np.stack([np.sin(g) * R, y, -np.cos(g) * R], -1), np.stack([-np.sin(g), 0 * g, np.cos(g)], -1)
    patch(fn, np.radians(a1 - a0) * R, y1 - y0, n, 1, "stone")


def build():
    def floor(u, v):
        x, z = (u - 0.5) * 2 * R, (v - 0.5) * 2 * R
        return np.stack([x, 0 * x, z], -1), np.stack([0 * x, 0 * x + 1, 0 * x], -1)
    patch(floor, 2 * R, 2 * R, 1, 1, "planks", 1.0, 0.18)
    marks = [-180.0] + [e for a, h, _, _ in WINDOWS for e in (a - h, a + h)] + [180.0]
    for i in range(0, len(marks), 2): wall(marks[i], marks[i + 1], 0, H)
    for a, h, y0, y1 in WINDOWS:
        wall(a - h, a + h, 0, y0); wall(a - h, a + h, y1, H)
        rot, w = turn(-a), np.sin(np.radians(h)) * R
        at = lambda x, y, z: around(a, R * np.cos(np.radians(h)) + 0.02) + rot @ np.array([x, y, z])
        for s in (-1, 1): box(at(s * w, (y0 + y1) / 2, 0), (0.05, (y1 - y0) / 2 + 0.05, 0.10), "wood", rot)
        box(at(0, y1 + 0.02, 0), (w + 0.05, 0.05, 0.10), "wood", rot); box(at(0, y0 - 0.02, 0.05), (w + 0.12, 0.035, 0.17), "wood", rot)
        box(at(0, (y0 + y1) / 2, 0), (0.018, (y1 - y0) / 2, 0.02), "wood", rot, solid=False)
        box(at(0, (y0 + y1) / 2 + 0.12, 0), (w, 0.018, 0.02), "wood", rot, solid=False)
    # the dome, open ahead: two halves, each between the opening and the back
    for s in (-1, 1):
        def dome(u, v, s=s):
            t = v * np.pi / 2                                  # from the edge to the top
            y, q = np.sin(t) * R, np.cos(t) * R
            edge = np.where(q > SLIT, np.arcsin(np.minimum(SLIT / np.maximum(q, 1e-6), 1)), np.pi / 2)
            g = edge + (np.pi - edge) * u
            p = np.stack([s * np.sin(g) * q, y + H, -np.cos(g) * q], -1)
            return p, -norm(p - np.array([0, H, 0]))
        patch(dome, np.pi * R, np.pi / 2 * R, 20, 18, "dome", 0.85)
        # its gilded edge
        x = s * SLIT; q = np.sqrt(R * R - SLIT * SLIT)
        ring((x, H, 0), (1, 0, 0), q - 0.02, 0.035, "brass", 40, 1.6, 0.7, 0.25, 0.25)
    ring((0, H, 0), (0, 1, 0), R - 0.03, 0.055, "wood", 72); ring((0, 0.03, 0), (0, 1, 0), R - 0.02, 0.06, "wood", 72)
    # the carpet
    tube((0, 0.0, -0.35), (0, 0.014, -0.35), 1.62, 1.60, "carpet", 56, dens=1.5, solid=False)
    # the model of the planets: its foot and rings (the planets move, the game draws them)
    c = np.array([0, 0, -0.35])
    for y0, y1, r0, r1, m in ((0.014, 0.07, 0.34, 0.33, "wood"), (0.07, 0.12, 0.30, 0.18, "wood"), (0.12, 0.62, 0.085, 0.06, "wood"), (0.62, 0.70, 0.075, 0.13, "brass"), (0.70, 0.73, 0.15, 0.15, "brass"), (0.73, 1.21, 0.018, 0.014, "brass")):
        tube(c + [0, y0, 0], c + [0, y1, 0], r0, r1, m, 28, gloss=0.8 if m == "brass" else 0.12, solid=r1 > 0.02)
    ring(c + [0, 0.40, 0], (0, 1, 0), 0.082, 0.02, "brass", 28, gloss=0.8)
    for r in (0.30, 0.44, 0.60, 0.80, 1.02): ring(c + [0, 1.30, 0], (0, 1, 0), r, 0.0035, "brass", 72, 1.0, 0.9)
    # the telescope
    d = norm(np.array([0, 0.74, -0.67])); m = np.array([0, 1.72, -2.12])
    tube((0, 0, -2.12), (0, 0.10, -2.12), 0.42, 0.38, "wood", 28); tube((0, 0.10, -2.12), (0, 1.28, -2.12), 0.16, 0.10, "iron", 24, gloss=0.4)
    for s in (-1, 1):
        box((s * 0.235, 1.50, -2.12), (0.035, 0.30, 0.10), "iron", gloss=0.4); tube((s * 0.18, 1.72, -2.12), (s * 0.30, 1.72, -2.12), 0.075, 0.075, "brass", 24, gloss=0.9)
    box((0, 1.24, -2.12), (0.27, 0.05, 0.10), "iron", gloss=0.4)
    tube(m - d * 0.85, m + d * 0.95, 0.150, 0.170, "brass", 32, True, 1.6, 0.9)
    for k, r in ((-0.85, 0.165), (-0.35, 0.170), (0.30, 0.178), (0.95, 0.195)): ring(m + d * k, d, r, 0.022, "copper", 32, gloss=0.9)
    tube(m + d * 0.95, m + d * 1.12, 0.185, 0.200, "brass", 32, False, gloss=0.9); tube(m + d * 0.96, m + d * 0.97, 0.18, 0.18, "lens", 32, True, gloss=1.0, solid=False)
    tube(m - d * 1.05, m - d * 0.85, 0.07, 0.12, "copper", 24, gloss=0.9); tube(m - d * 1.24, m - d * 1.05, 0.042, 0.042, "iron", 20, gloss=0.5)
    up = norm(np.cross([1, 0, 0], d)); f = m + up * -0.235
    tube(f - d * 0.45, f + d * 0.35, 0.035, 0.045, "brass", 20, gloss=0.9); tube(f + d * 0.35, f + d * 0.42, 0.055, 0.055, "copper", 20, gloss=0.9)
    ring((0.33, 1.72, -2.12), (1, 0, 0), 0.15, 0.014, "brass", 32, gloss=0.9)
    for k in range(3): tube((0.33, 1.72, -2.12), (0.33, 1.72 + 0.15 * np.cos(k * 2.09), -2.12 + 0.15 * np.sin(k * 2.09)), 0.008, 0.008, "brass", 8, gloss=0.9, solid=False)
    # two book cases
    for a in (-98, -134):
        rot, o = turn(-a), around(a, 2.80)
        at = lambda x, y, z, rot=rot, o=o: o + rot @ np.array([x, y, z])
        w, h = 0.62, 2.12
        for s in (-1, 1): box(at(s * w, h / 2, 0), (0.025, h / 2, 0.16), "wood", rot, gloss=0.12)
        box(at(0, h / 2, -0.15), (w, h / 2, 0.012), "darkwood", rot)
        shelves = [0.08, 0.50, 0.90, 1.30, 1.68, h]
        for i, y in enumerate(shelves): box(at(0, y, 0), (w + (0.05 if y == h else 0), 0.02, 0.16 + (0.03 if y == h else 0)), "wood", rot, gloss=0.12)
        for i in range(5):
            x, room = -w + 0.045, shelves[i + 1] - shelves[i] - 0.05
            full = w - rng.uniform(0.0, 0.5)
            while x < full:
                bw, bh = rng.uniform(0.014, 0.032), min(room - 0.02, rng.uniform(0.62, 0.93) * 0.34)
                box(at(x + bw, shelves[i] + 0.022 + bh / 2, 0.02 + rng.uniform(-0.01, 0.015)), (bw - 0.001, bh / 2, 0.105), "book", rot, 1.25, 0.10, False, skip=((2, -1), (1, -1)))
                x += 2 * bw
            solids.append(("box", at((x - w) / 2, shelves[i] + 0.15, 0.02), np.array([(x + w) / 2, 0.13, 0.10]), rot))
            if full < w - 0.24: ball(at(w - 0.14, shelves[i] + 0.12, 0.02), 0.085, ["globe", "brass", "copper"][i % 3], 20, gloss=0.6)
    # the desk
    a = 100; rot, o = turn(-a), around(a, 2.42)
    at = lambda x, y, z: o + rot @ np.array([x, y, z])
    box(at(0, 0.76, 0), (0.80, 0.025, 0.38), "wood", rot, 1.8, 0.2)
    for s in (-1, 1): box(at(s * 0.58, 0.38, 0), (0.19, 0.355, 0.33), "wood", rot, gloss=0.12)
    for s in (-1, 1):
        for k in range(3):
            box(at(s * 0.58, 0.16 + 0.22 * k, 0.335), (0.165, 0.095, 0.012), "wood", rot, solid=False, gloss=0.12); ball(at(s * 0.58, 0.16 + 0.22 * k, 0.36), 0.016, "brass", 10, gloss=0.8, solid=False)
    for s in (-1, 1): box(at(-0.02 + s * 0.135, 0.802, 0.12), (0.13, 0.012, 0.18), "pages", rot @ frame_tilt(s * 5), 2.2, solid=False, top="text")
    box(at(-0.02, 0.788, 0.12), (0.29, 0.005, 0.20), "leather", rot, solid=False)
    tube(at(0.45, 0.785, 0.0), at(0.45, 0.80, 0.0), 0.10, 0.10, "brass", 24, gloss=0.8); tube(at(0.45, 0.80, 0), at(0.45, 1.03, 0), 0.014, 0.012, "brass", 12, gloss=0.8, solid=False)
    ball(LAMPS[2][0], 0.075, "glass", 20, glow=1.0, solid=False); ring(np.array(LAMPS[2][0]) + [0, -0.07, 0], (0, 1, 0), 0.05, 0.012, "brass", 24, gloss=0.8)
    g = at(-0.52, 1.0, -0.05); ball(g, 0.15, "globe", 28, 2.2, 0.5, spin=turn(40)); ring(g, rot @ np.array([0.0, 0.1, 1.0]), 0.172, 0.008, "brass", 40, gloss=0.8); tube(at(-0.52, 0.785, -0.05), at(-0.52, 0.84, -0.05), 0.09, 0.03, "wood", 20)
    for k in range(4): tube(at(0.12 + 0.05 * k, 0.81, -0.26 + 0.015 * k), at(0.50 + 0.03 * k, 0.81, -0.24 + 0.02 * k), 0.022, 0.022, "pages", 12, solid=False)
    tube(at(0.05, 0.46, 0.70), at(0.05, 0.50, 0.70), 0.19, 0.20, "leather", 24)
    for k in range(3): tube(at(0.05, 0.46, 0.70), at(0.05 + 0.2 * np.cos(k * 2.09), 0.0, 0.70 + 0.2 * np.sin(k * 2.09)), 0.02, 0.016, "wood", 10)
    # star maps on the wall, a chest, crates, rolled maps
    for a, m in ((-31, "map1"), (31, "map2")):
        rot = turn(-a); box(around(a, R - 0.05, 1.55), (0.40, 0.55, 0.012), m, rot, 2.4, solid=False)
        for s in (-1, 1): tube(around(a, R - 0.05, 1.55 + s * 0.56) + rot @ np.array([-0.44, 0, 0]), around(a, R - 0.05, 1.55 + s * 0.56) + rot @ np.array([0.44, 0, 0]), 0.02, 0.02, "wood", 12, solid=False)
    rot, o = turn(-150), around(150, 2.55)
    at = lambda x, y, z: o + rot @ np.array([x, y, z])
    box(at(0, 0.22, 0), (0.42, 0.20, 0.25), "wood", rot); tube(at(-0.42, 0.42, 0), at(0.42, 0.42, 0), 0.25, 0.25, "wood", 24)
    for x in (-0.32, 0, 0.32): tube(at(x - 0.03, 0.42, 0), at(x + 0.03, 0.42, 0), 0.262, 0.262, "brass", 28, gloss=0.6, solid=False); box(at(x, 0.21, 0.255), (0.03, 0.21, 0.008), "brass", rot, gloss=0.6, solid=False)
    p = around(76, 2.75); tube(p, p + [0, 0.45, 0], 0.16, 0.19, "leather", 24, inner=0.86)
    for k in range(6):
        g = k * 1.05; tube(p + [0.07 * np.cos(g), 0.05, 0.07 * np.sin(g)], p + [0.16 * np.cos(g), 0.72 + 0.05 * (k % 3), 0.16 * np.sin(g)], 0.028, 0.028, "pages", 12, solid=False)
    # hanging lanterns
    for i in (1, 3):
        l = np.array(LAMPS[i][0]); tube(l + [0, 0.17, 0], (l[0], H + np.sqrt(R * R - l[0] ** 2 - l[2] ** 2), l[2]), 0.006, 0.006, "iron", 6, False, solid=False)
        tube(l + [0, -0.10, 0], l + [0, 0.10, 0], 0.062, 0.062, "glass", 20, glow=1.0, solid=False)
        tube(l + [0, 0.10, 0], l + [0, 0.18, 0], 0.095, 0.02, "copper", 20, gloss=0.8, solid=False); tube(l + [0, -0.13, 0], l + [0, -0.10, 0], 0.07, 0.085, "copper", 20, gloss=0.8, solid=False)
        for k in range(4): tube(l + [0.075 * np.cos(k * 1.571), -0.10, 0.075 * np.sin(k * 1.571)], l + [0.075 * np.cos(k * 1.571), 0.10, 0.075 * np.sin(k * 1.571)], 0.006, 0.006, "copper", 6, False, solid=False)


def frame_tilt(deg):
    c, s = np.cos(np.radians(deg)), np.sin(np.radians(deg)); return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])


# ------------------------------------------------------------------------------------------------ rays
def nearest(p):
    """How far the closest thing is (not counting the round wall)"""
    best = np.full(p.shape[0], 9.0, np.float32)
    for s in solids:
        if s[0] == "ball": d = np.linalg.norm(p - s[1], axis=1) - s[2]
        elif s[0] == "box":
            q = np.abs((p - s[1]) @ s[3]) - s[2]
            d = np.linalg.norm(np.maximum(q, 0), axis=1) + np.minimum(q.max(1), 0)
        else:
            q = p - s[1]; along = q @ s[2]; across = np.sqrt(np.maximum((q * q).sum(1) - along * along, 0)) - s[4]
            e = np.abs(along - s[3] / 2) - s[3] / 2
            d = np.sqrt(np.maximum(across, 0) ** 2 + np.maximum(e, 0) ** 2) + np.minimum(np.maximum(across, e), 0)
        np.minimum(best, d, out=best)
    return best


def shell(p, d):
    """Where a ray leaves the room: (distance, True when it goes out into the sky)"""
    a = d[:, 0] ** 2 + d[:, 2] ** 2; b = p[:, 0] * d[:, 0] + p[:, 2] * d[:, 2]; c = p[:, 0] ** 2 + p[:, 2] ** 2 - R * R
    t = (-b + np.sqrt(np.maximum(b * b - a * c, 0))) / np.maximum(a, 1e-9)
    y = p[:, 1] + d[:, 1] * t
    down = np.where(d[:, 1] < -1e-6, -p[:, 1] / np.minimum(d[:, 1], -1e-6), 1e9)
    q = p - np.array([0, H, 0]); b = (q * d).sum(1); c = (q * q).sum(1) - R * R
    ts = -b + np.sqrt(np.maximum(b * b - c, 0))
    dome = y > H
    out = np.where(dome, ts, np.minimum(t, down)); e = p + d * out[:, None]
    sky = dome & (np.abs(e[:, 0]) < SLIT) & (e[:, 2] < 0)
    g = np.degrees(np.arctan2(e[:, 0], -e[:, 2]))
    for a, h, y0, y1 in WINDOWS: sky |= ~dome & (t < down) & (np.abs(g - a) < h) & (e[:, 1] > y0) & (e[:, 1] < y1)
    return out, sky


def march(p, d, far):
    """Follows rays; returns the distance to what they meet, or `far`"""
    t = np.full(len(p), 0.02, np.float32); live = np.arange(len(p)); hit = np.zeros(len(p), bool)
    for _ in range(40):
        s = nearest(p[live] + d[live] * t[live, None]); h = s < 0.004; hit[live[h]] = True
        t[live] += np.maximum(s, 0.004); live = live[~h & (t[live] < far[live])]
        if len(live) == 0: break
    return np.where(hit, np.minimum(t, far), far), hit


def lamps(args):
    p, n, k = args; r = np.random.default_rng(k); light = np.zeros((len(p), 3), np.float32); o = p + n * 0.012
    rounds = 1 if FAST else 3
    for at, col, power in LAMPS:
        for _ in range(rounds):
            v = np.array(at) + r.normal(size=(len(p), 3)) * 0.035 - o; l = np.linalg.norm(v, axis=1); d = v / l[:, None]; c = (n * d).sum(1); on = c > 0
            if not on.any(): continue
            _, hit = march(o[on], d[on], np.maximum(l[on] - 0.09, 0.03))
            light[np.where(on)[0]] += (np.array(col) * power * (c[on] / (l[on] ** 2 + 0.05) * ~hit)[:, None] / rounds)
    for _ in range(rounds):
        d = norm(np.tile(MOON, (len(p), 1)) + r.normal(size=(len(p), 3)) * 0.012); c = (n * d).sum(1); on = c > 0
        if not on.any(): continue
        far, sky = shell(o[on], d[on]); _, hit = march(o[on], d[on], far)
        light[np.where(on)[0]] += np.array([0.42, 0.60, 1.0]) * 1.5 * (c[on] * (sky & ~hit))[:, None] / rounds
    return light


def looks(args):
    """Rays in all directions from a place: how much sky each sees, and which point of the room"""
    p, n, k, rays = args; r = np.random.default_rng(1000 + k); o = p + n * 0.012
    sky, where = np.zeros(len(p), np.float32), np.zeros((len(p), rays, 3), np.float32)
    t = np.where(np.abs(n[:, :1]) < 0.9, [[1.0, 0, 0]], [[0, 1.0, 0]]); u = norm(np.cross(t, n)); w = np.cross(n, u)
    spin = r.random(len(p))
    for i in range(rays):
        a = 2 * np.pi * ((i * 0.618034 + spin) % 1); q = (i + r.random(len(p))) / rays; s = np.sqrt(q)
        d = u * (s * np.cos(a))[:, None] + w * (s * np.sin(a))[:, None] + n * np.sqrt(1 - q)[:, None]
        far, out = shell(o, d); l, hit = march(o, d, far)
        sky += out & ~hit; where[:, i] = np.where((out & ~hit)[:, None], 99, o + d * l[:, None])
    return sky / rays, where


# ------------------------------------------------------------------------------------------------ colours
def noise(x, y, seed=0):
    def h(a, b): v = np.sin(a * 127.1 + b * 311.7 + seed * 17.3) * 43758.5453; return v - np.floor(v)
    i, j = np.floor(x), np.floor(y); f, g = x - i, y - j; f, g = f * f * (3 - 2 * f), g * g * (3 - 2 * g)
    return (h(i, j) * (1 - f) + h(i + 1, j) * f) * (1 - g) + (h(i, j + 1) * (1 - f) + h(i + 1, j + 1) * f) * g


def cloudy(x, y, seed=0): return noise(x, y, seed) * 0.55 + noise(x * 2.1, y * 2.1, seed + 1) * 0.3 + noise(x * 4.3, y * 4.3, seed + 2) * 0.15


def mix(a, b, k): return np.array(a) * (1 - k[..., None]) + np.array(b) * k[..., None]


def step(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


def grain(along, across, seed, dark, light):
    k = cloudy(along * 1.6 + 5 * noise(across * 9, along * 0.7, seed), across * 38, seed); k = 0.75 * k + 0.25 * noise(along * 14, across * 260, seed + 5)
    return mix(dark, light, step(0.2, 0.8, k))


def star(x, y, r, points=5, deep=0.45):
    a = np.arctan2(x, -y) * points / (2 * np.pi); f = np.abs(a - np.round(a)) * 2
    return np.hypot(x, y) < r * (1 - (1 - deep) * f)


def colours(p, u, v, pos):
    m, s, t, k = p["mat"], u * p["w"], v * p["h"], p["seed"]
    if m == "planks":
        x, z = pos[..., 0], pos[..., 2]; b = np.floor(x / 0.17); off = noise(b * 3.7, b * 0 + 1, 3) * 2.2; l = (z + off) / 1.9; e = np.floor(l)
        c = grain(z + b * 3.1 + e * 7, x, 4, (0.15, 0.068, 0.028), (0.36, 0.19, 0.085)) * (0.72 + 0.5 * noise(b * 5.3 + e * 1.7, e * 2.9, 9))[..., None]
        gap = np.minimum(np.abs(x / 0.17 - np.round(x / 0.17)) * 0.17, np.abs(l - np.round(l)) * 1.9); return c * (0.25 + 0.75 * step(0.001, 0.007, gap))[..., None]
    if m == "stone":
        g = np.arctan2(pos[..., 0], -pos[..., 2]); y = pos[..., 1] / 0.25; row = np.floor(y); n = 44; x = g / (2 * np.pi) * n + 0.5 * (row % 2) + 0.16 * noise(row * 3.3, row * 0, 2); b = np.floor(x)
        r = noise(b * 1.9 + row * 7.7, row * 3.1 + b, 5); wob = 0.02 * (cloudy(x * 4, y * 4, 3) - 0.5)
        e = np.minimum((0.5 - np.abs(x - b - 0.5)) * 0.457, (0.5 - np.abs(y - row - 0.5)) * 0.25) + wob
        c = mix((0.17, 0.16, 0.175), (0.36, 0.325, 0.30), r) * (0.62 + 0.62 * cloudy(x * 5, y * 5, 8))[..., None]
        return mix((0.10, 0.092, 0.09), (1, 1, 1), step(0.004, 0.020, e)) * np.where((e > 0.02)[..., None], c, c * 0.9 + 0.02)
    if m == "dome":
        q = pos - np.array([0, H, 0]); g = np.arctan2(q[..., 0], -q[..., 2]); up = np.arcsin(np.clip(q[..., 1] / R, -1, 1))
        c = mix((0.028, 0.045, 0.14), (0.05, 0.085, 0.23), cloudy(g * 3, up * 5, 2)); gold = np.zeros(g.shape, bool)
        rib = np.abs(g / np.radians(30) - np.round(g / np.radians(30))) * np.radians(30) * np.cos(up) * R; gold |= (rib < 0.026) & (up < 1.36)
        gold |= np.abs(up - 1.38) < 0.02
        for e in (0.32, 0.72, 1.12): gold |= np.abs(up - e) * R < 0.02
        # painted stars and pictures of stars
        gx, gy = g * 7, up * 9; i, j = np.floor(gx), np.floor(gy); h = noise(i * 13.1, j * 7.7, 21); h2 = noise(i * 3.9, j * 11.3, 22); wide = np.maximum(np.cos(up), 0.2)
        gold |= star((gx - i - 0.3 - 0.4 * h) / 7 * R * wide, (gy - j - 0.3 - 0.4 * h2) / 9 * R, 0.02 + 0.045 * h * h, 5, 0.42) & (h2 > 0.35)
        return np.where(gold[..., None], np.array([0.80, 0.55, 0.20]) * (0.8 + 0.3 * noise(g * 60, up * 60, 1))[..., None], c)
    if m in ("wood", "darkwood"):
        along, across = (s, t) if p["w"] > p["h"] else (t, s)
        if p["nu"] > 4: along, across = t, s
        c = grain(along + k * 1.7, across + k * 0.37, k % 31, (0.13, 0.052, 0.022), (0.34, 0.16, 0.065)); return c * (0.45 if m == "darkwood" else 1)
    if m == "carpet":
        x, z = pos[..., 0], pos[..., 2] + 0.35; r = np.hypot(x, z); g = np.arctan2(x, -z); c = mix((0.055, 0.03, 0.13), (0.08, 0.05, 0.19), noise(x * 90, z * 90, 1)); gold = np.zeros(r.shape, bool); red = (r > 1.18) & (r < 1.52)
        c = np.where(red[..., None], mix((0.30, 0.025, 0.045), (0.40, 0.045, 0.06), noise(x * 90, z * 90, 2)), c)
        for e, w in ((1.55, 0.02), (1.50, 0.006), (1.18, 0.012), (0.70, 0.008)): gold |= np.abs(r - e) < w
        a = g / (2 * np.pi) * 12; q = (a - np.round(a)) / 12 * 2 * np.pi * r; gold |= star(q, 1.34 - r, 0.085, 5, 0.42); a -= 0.5; q = (a - np.round(a)) / 12 * 2 * np.pi * r
        gold |= (np.hypot(q, r - 1.34) < 0.045) & (np.hypot(q - 0.022, r - 1.34) > 0.038); a = g / (2 * np.pi) * 24; q = np.abs(a - np.round(a)) * 2; gold |= (r > 0.74) & (r < 0.74 + 0.34 * np.where(np.round(a) % 2 == 0, 1.0, 0.55) * (1 - q * 1.4))
        return np.where(gold[..., None], np.array([0.78, 0.52, 0.18]), c) * (0.8 + 0.35 * noise(x * 160, z * 160, 3))[..., None]
    if m == "book":
        h = np.random.default_rng(int(k)).random(4); base = np.array([(0.42, 0.05, 0.05), (0.05, 0.12, 0.34), (0.06, 0.24, 0.13), (0.36, 0.20, 0.07), (0.22, 0.05, 0.24), (0.45, 0.33, 0.14), (0.10, 0.22, 0.27)][int(h[0] * 7)]) * (0.7 + 0.7 * h[1])
        c = np.ones(u.shape + (3,)) * base * (0.75 + 0.4 * noise(s * 60, t * 60, k))[..., None]; back = p["h"] > 0.12 and p["w"] < 0.08
        if back: c[((np.abs(v - 0.14) < 0.018) | (np.abs(v - 0.86) < 0.018) | ((np.abs(v - 0.34) < 0.09) & (np.abs(u - 0.5) < 0.28) & (h[2] > 0.4)))] = (0.75, 0.52, 0.2)
        if p["h"] < 0.23 and p["w"] < 0.08 and not back: c[:] = (0.62, 0.54, 0.40)
        return c
    if m == "text":
        c = np.ones(u.shape + (3,)) * np.array([0.80, 0.70, 0.50]); a, b = (u, v) if p["w"] < p["h"] else (v, u); line = (b * 16) % 1
        on = (line > 0.35) & (line < 0.62) & (a > 0.12) & (a < 0.86) & (b > 0.08) & (b < 0.92) & (noise(a * 34, np.floor(b * 16) * 3.3, k) > 0.32); c[on] = (0.16, 0.10, 0.07); return c
    if m in ("map1", "map2"):
        c = mix((0.62, 0.50, 0.31), (0.78, 0.66, 0.44), cloudy(u * 6, v * 8, 4))
        if p["w"] < 0.1 or p["h"] < 0.1: return c
        x, y = (u - 0.5) * p["w"], (v - 0.5) * p["h"]; ink = np.zeros(u.shape, bool); r = np.hypot(x, y + (0.08 if m == "map1" else 0.0))
        c = np.where((np.maximum(np.abs(x) - 0.35, np.abs(y) - 0.50) < 0)[..., None], c, c * 0.72)
        if m == "map1":
            c = np.where((r < 0.31)[..., None], np.array([0.05, 0.08, 0.20]), c); ink |= np.abs(r - 0.33) < 0.004
            g = np.random.default_rng(8); q = g.normal(size=(26, 2)) * 0.13; q = q[np.hypot(q[:, 0], q[:, 1]) < 0.28]; gold = np.abs(r - 0.31) < 0.006
            for i, (a, b) in enumerate(q):
                gold |= np.hypot(x - a, y + 0.08 - b) < 0.006 + 0.004 * (i % 3)
                j = np.argsort(np.hypot(*(q - q[i]).T))[1 + i % 2]; d = q[j] - q[i]; l = np.hypot(*d); w = np.clip(((x - a) * d[0] + (y + 0.08 - b) * d[1]) / l ** 2, 0, 1); gold |= np.hypot(x - a - d[0] * w, y + 0.08 - b - d[1] * w) < 0.0022
            c = np.where(gold[..., None], np.array([0.85, 0.65, 0.28]), c); c = np.where(ink[..., None], np.array([0.2, 0.11, 0.06]), c)
            for i in range(5): e = np.hypot(x + 0.24 - 0.12 * i, y - 0.40); c = np.where((e < 0.042)[..., None], np.where(((x + 0.24 - 0.12 * i) * 1.0 > (i - 2) * 0.021)[..., None], np.array([0.12, 0.11, 0.16]), np.array([0.88, 0.80, 0.58])), c)
        else:
            for i, e in enumerate((0.07, 0.115, 0.165, 0.22, 0.28, 0.335)):
                ink |= np.abs(r - e) < 0.0025; a = i * 2.2 + 0.6; c = np.where((np.hypot(x - e * np.cos(a), y - e * np.sin(a)) < 0.012 + 0.006 * (i % 3))[..., None], np.array([(0.5, 0.15, 0.08), (0.12, 0.2, 0.42), (0.55, 0.36, 0.1)][i % 3]), c)
            c = np.where((star(x, y, 0.055, 12, 0.6))[..., None], np.array([0.75, 0.42, 0.10]), c); ink |= (np.abs(np.maximum(np.abs(x) - 0.34, np.abs(y) - 0.49)) < 0.003); c = np.where(ink[..., None], np.array([0.2, 0.11, 0.06]), c)
        return c
    if m == "globe":
        g, l = u * 2 * np.pi, v * np.pi; x, y, z = np.sin(l) * np.cos(g) * 2.2 + 5, np.cos(l) * 2.2 + 5, np.sin(l) * np.sin(g) * 2.2 + 5
        land = cloudy(x + z * 0.9, y + z * 0.4, 13) > 0.53; c = np.where(land[..., None], np.array([0.62, 0.46, 0.22]), np.array([0.08, 0.24, 0.30]))
        lines = (np.abs(u * 12 - np.round(u * 12)) < 0.02) | (np.abs(v * 6 - np.round(v * 6)) < 0.012); return np.where(lines[..., None], c * 0.6, c)
    plain = dict(brass=(0.72, 0.46, 0.15), copper=(0.62, 0.26, 0.12), iron=(0.10, 0.105, 0.12), lens=(0.10, 0.22, 0.38), pages=(0.74, 0.64, 0.45), leather=(0.24, 0.085, 0.04), glass=(1.0, 0.78, 0.42))[m]
    return np.ones(u.shape + (3,)) * np.array(plain) * (0.86 + 0.28 * noise(s * 70, t * 70, k))[..., None]


# ------------------------------------------------------------------------------------------------ all together
def pack(small):
    """Places for all surfaces in a square of `small` light points: each goes where the pile is lowest"""
    scale = 30.0
    while True:
        for p in patches: p["lw"], p["lh"] = max(1, int(np.ceil(p["w"] * scale * p["dens"]))), max(1, int(np.ceil(p["h"] * scale * p["dens"])))
        top = np.zeros(small, int); ok = True                    # how high each column is filled
        for p in sorted(patches, key=lambda p: (-p["lh"], -p["lw"])):
            w = p["lw"] + 1
            if w > small: ok = False; break
            ground = np.lib.stride_tricks.sliding_window_view(top, w).max(1); x = int(ground.argmin()); y = int(ground[x])
            if y + p["lh"] + 1 > small: ok = False; break
            p["x"], p["y"] = x, y; top[x:x + w] = y + p["lh"] + 1
        if ok: return scale
        scale *= 0.985


def places(p, f):
    w, h = p["lw"] * f, p["lh"] * f; v, u = np.meshgrid((np.arange(h) + 0.5) / h, (np.arange(w) + 0.5) / w, indexing="ij"); pos, n = p["fn"](u, v); return u, v, pos, n


def main():
    build(); os.makedirs(OUT, exist_ok=True)
    small = SIZE // 4; scale = pack(small); print(len(patches), "surfaces,", len(solids), "solids,", round(100 / scale, 1), "cm between light points")
    rays = 16 if FAST else 72; coarse = [places(p, 1) for p in patches]; fine = [places(p, 2) for p in patches]
    P = np.concatenate([c[2].reshape(-1, 3) for c in coarse]).astype(np.float32); N = np.concatenate([c[3].reshape(-1, 3) for c in coarse]).astype(np.float32)
    A = np.concatenate([colours(p, c[0], c[1], c[2]).reshape(-1, 3) for p, c in zip(patches, coarse)]).astype(np.float32); G = np.concatenate([np.full(p["lw"] * p["lh"], p["glow"]) for p in patches])
    P2 = np.concatenate([c[2].reshape(-1, 3) for c in fine]).astype(np.float32); N2 = np.concatenate([c[3].reshape(-1, 3) for c in fine]).astype(np.float32); print(len(P), "light points")
    with mp.Pool(max(2, mp.cpu_count() - 2)) as pool:
        cut = lambda a, n: np.array_split(a, max(1, len(a) // n))
        direct2 = np.concatenate(pool.map(lamps, [(a, b, i) for i, (a, b) in enumerate(zip(cut(P2, 4000), cut(N2, 4000)))], chunksize=2)); print("lamps done", flush=True)
        direct = np.concatenate(pool.map(lamps, [(a, b, i) for i, (a, b) in enumerate(zip(cut(P, 4000), cut(N, 4000)))], chunksize=2))
        seen = pool.map(looks, [(a, b, i, rays) for i, (a, b) in enumerate(zip(cut(P, 1500), cut(N, 1500)))], chunksize=2); print("looks done", flush=True)
    sky = np.concatenate([s[0] for s in seen]); where = np.concatenate([s[1] for s in seen]); out = where[..., 0] > 50
    _, who = cKDTree(P).query(where.reshape(-1, 3), workers=-1); who = who.reshape(out.shape)
    night = sky[:, None] * np.array([0.10, 0.17, 0.40]) * 1.5 + np.array([0.010, 0.012, 0.022]); around_light = night.copy()
    for _ in range(4):
        lit = (direct + around_light) * A + (G * 1.2)[:, None] * A; got = lit[who]; got[out] = 0; around_light = night + got.mean(1)
    picture, i, j = np.zeros((SIZE, SIZE, 3), np.float32), 0, 0; verts = []
    for p, c, f in zip(patches, coarse, fine):
        w, h = p["lw"], p["lh"]; soft = around_light[i:i + w * h].reshape(h, w, 3); i += w * h; hard = direct2[j:j + 4 * w * h].reshape(2 * h, 2 * w, 3); j += 4 * w * h
        soft = np.stack([gaussian_filter(soft[..., q], 1.1, mode="nearest") for q in range(3)], -1); hard = np.stack([gaussian_filter(hard[..., q], 0.6, mode="nearest") for q in range(3)], -1)
        big = lambda a, z: np.stack([np.asarray(Image.fromarray(a[..., q].astype(np.float32)).resize((4 * w, 4 * h), Image.BICUBIC)) for q in range(3)], -1)
        u, v, pos, _ = places(p, 12); light = np.maximum(big(soft, 4) + big(hard, 2), 0); c = colours(p, u, v, pos).reshape(4 * h, 3, 4 * w, 3, 3).mean((1, 3)); light = light ** 1.18 * 1.05; c = c * light * (1 - 0.55 * max(0, p["gloss"] - 0.3) / 0.7) if p["glow"] == 0 else c * 3.0
        y, x = p["y"] * 4, p["x"] * 4; picture[y:y + 4 * h, x:x + 4 * w] = c
        picture[y:y + 4 * h, x + 4 * w:x + 4 * w + 4] = c[:, -1:]; y1 = min(SIZE, y + 4 * h + 4); picture[y + 4 * h:y1, x:x + 4 * w] = c[-1:]
        # triangles; half a point inside, so that nothing of the neighbour shows
        nu, nv = p["nu"], p["nv"]; gv, gu = np.meshgrid(np.linspace(0, 1, nv + 1), np.linspace(0, 1, nu + 1), indexing="ij"); pos, n = p["fn"](gu, gv)
        tu, tv = (x + 0.75 + gu * (4 * w - 1.5)) / SIZE, (y + 0.75 + gv * (4 * h - 1.5)) / SIZE
        row = np.concatenate([pos, n, np.full(gu.shape + (1,), p["gloss"]), tu[..., None], tv[..., None]], -1)
        a, b, d, e = row[:-1, :-1], row[:-1, 1:], row[1:, :-1], row[1:, 1:]; verts.append(np.stack([a, b, e, a, e, d], 2).reshape(-1, 9))
    v = np.concatenate(verts); flat = np.ones(len(v) // 3, bool); q = v.reshape(-1, 3, 9)[:, :, :3]
    flat = np.linalg.norm(np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0]), axis=1) > 1e-9; v = v.reshape(-1, 3, 9)[flat].reshape(-1, 9)
    data = np.zeros(len(v), dtype=[("p", "<f4", 3), ("n", "u1", 4), ("t", "<f4", 2)]); data["p"] = v[:, :3]; data["n"][:, :3] = np.clip(v[:, 3:6] * 127.5 + 127.5, 0, 255); data["n"][:, 3] = v[:, 6] * 255; data["t"] = v[:, 7:9]
    data.tofile(os.path.join(OUT, "tower.bin")); picture *= 1.15; m = picture.max(-1, keepdims=True); picture = picture / (1 + 0.42 * m)
    c = np.clip(np.power(picture, 1 / 2.2) * 255 + np.random.default_rng(1).random(picture.shape) - 0.5, 0, 255).astype(np.uint8)
    Image.fromarray(c).save(os.path.join(OUT, "tower.jpg"), quality=86, subsampling=0, optimize=True, progressive=True)
    print(len(v) // 3, "triangles,", os.path.getsize(os.path.join(OUT, "tower.bin")) // 1024, "KB,", os.path.getsize(os.path.join(OUT, "tower.jpg")) // 1024, "KB picture")


if __name__ == "__main__": main()
