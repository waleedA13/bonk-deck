"""Bakes the Practice Range room's 16 pictures from noise and the room's own measurements (#24).

    python tools/art/range/room_maps.py <out folder>

Four surfaces that tile in both directions (brick, floor, panel, steel), each as colour (light grey, so the part's colour
stays the colour), normal (OpenGL, Y up) and roughness. Then the floor's baked light and contact shadows, the dark edges
of walls and ceiling, the sky outside the windows and the soft glow the floor mirror uses.
Move a prop, a lamp or a window in the room and the lists in floor_light have to follow. Needs numpy and Pillow.
"""
import sys, os
import numpy as np
from PIL import Image
OUT = sys.argv[1]; N = 512

def fbm(cells, octaves=4, gain=0.5, seed=0):
    """periodic value noise, 0..1"""
    r = np.random.default_rng(seed); out = np.zeros((N, N)); amp, tot = 1.0, 0.0
    for o in range(octaves):
        c = cells * 2 ** o
        if c > N // 2: break
        g = r.random((c, c)); t = np.arange(N) * c / N; i = t.astype(int); f = t - i; f = f * f * (3 - 2 * f); j = (i + 1) % c
        a = g[np.ix_(i, i)] * (1 - f)[None, :] + g[np.ix_(i, j)] * f[None, :]
        b = g[np.ix_(j, i)] * (1 - f)[None, :] + g[np.ix_(j, j)] * f[None, :]
        out += amp * (a * (1 - f)[:, None] + b * f[:, None]); tot += amp; amp *= gain
    out /= tot; return (out - out.min()) / (out.max() - out.min())

def blur(a, r):
    """wrap-around gaussian, so the seams stay clean"""
    k = np.fft.fftfreq(N)[:, None] ** 2 + np.fft.fftfreq(N)[None, :] ** 2
    return np.real(np.fft.ifft2(np.fft.fft2(a) * np.exp(-2 * (np.pi * r) ** 2 * k)))

def normal(h, strength):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength; dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    n = np.dstack([-dx, dy, np.ones_like(h)]); n /= np.linalg.norm(n, axis=2, keepdims=True)
    return (n * 127 + 127).round().clip(0, 255).astype(np.uint8)

def grey(a): return np.repeat((a.clip(0, 1) * 255).round().astype(np.uint8)[:, :, None], 3, 2)
def save(name, col, h, strength, rough):
    for tag, im in (("Colour", grey(col)), ("Normal", normal(h, strength)), ("Roughness", grey(rough))): write(name + tag, im)
def write(name, im): Image.fromarray(im).save(os.path.join(OUT, f"BonkDeck_Range_{name}.png"), optimize=True)

def cells(cols, rows, gap, soft, offset=False, seed=1):
    """a grid of cells: height with rounded edges (0 in the joint, 1 on the face) and one random value per cell"""
    y, x = np.mgrid[0:N, 0:N] + 0.5; row = (y * rows / N).astype(int); w, hgt = N / cols, N / rows
    xs = (x + (row % 2) * (w / 2 if offset else 0)) % N; col = (xs / w).astype(int)
    ex = np.minimum(xs % w, w - xs % w); ey = np.minimum(y % hgt, hgt - y % hgt); d = np.minimum(ex, ey) - gap / 2
    r = np.random.default_rng(seed).random((rows, cols))
    return np.clip(d / soft, 0, 1) ** 0.6, r[row, col], d


def srgb(hexv): return np.array([int(hexv[i:i + 2], 16) for i in (1, 3, 5)], float)

def surfaces():
    # painted brick (walls): 3 x 8 bricks per tile, thick paint, shallow joints, +-3% noise
    h, id_, d = cells(3, 8, 5, 9, True, 3); big, fine = fbm(3, 3, seed=11), fbm(24, 3, seed=12)
    ao = blur((d < 1.5).astype(float), 5)
    save("Brick", 0.975 - 0.085 * ao - 0.035 * (d < 1) + 0.05 * (id_ - 0.5) + 0.05 * (big - 0.5), blur(h, 1.6) + 0.10 * fine + 0.05 * (id_ - 0.5), 1.5,
         0.70 + 0.10 * (fine - 0.5) + 0.12 * ao)
    # glazed floor: 4 x 4 tiles, thin warm grout, every tile a touch different in tone and gloss
    h, id_, d = cells(4, 4, 3.4, 5, False, 5); big, fine = fbm(2, 4, seed=21), fbm(32, 2, seed=22)
    ao = blur((d < 1).astype(float), 4); g = blur((d < 0).astype(float), 0.7)
    save("Floor", 0.98 - 0.05 * ao - 0.13 * g + 0.045 * (id_ - 0.5) + 0.03 * (big - 0.5), blur(h, 1.0) + 0.012 * fine, 1.1,
         np.where(d < 0, 0.78, 0.28 + 0.08 * (big - 0.5) + 0.06 * (id_ - 0.5)))
    # satin panel (ceiling and lower band): one panel per tile with a soft seam
    h, _, d = cells(1, 1, 5, 7, False, 7); big, fine = fbm(3, 4, seed=31), fbm(32, 2, seed=32)
    ao = blur((d < 1).astype(float), 5)
    save("Panel", 0.975 - 0.09 * ao - 0.05 * blur((d < 0).astype(float), 0.7) + 0.018 * (big - 0.5), blur(h, 1.2) + 0.012 * fine, 1.0, 0.62 + 0.08 * (fine - 0.5))
    # brushed steel: no seams (the seams are ink parts), long horizontal brush strokes
    r = np.random.default_rng(41).random((N, N)); f = np.fft.fft2(r); kx = np.fft.fftfreq(N)[None, :]; ky = np.fft.fftfreq(N)[:, None]
    b = np.real(np.fft.ifft2(f * np.exp(-2 * (np.pi * 90 * kx) ** 2 - 2 * (np.pi * 0.9 * ky) ** 2))); b = (b - b.min()) / (b.max() - b.min()); big = fbm(2, 3, seed=42)
    save("Steel", 0.965 + 0.075 * (b - 0.5) + 0.03 * (big - 0.5), 0.03 * b, 1.0, 0.36 + 0.22 * (b - 0.5) + 0.06 * (big - 0.5))

# ---- maps with alpha: baked light and shadow ---------------------------------------------------------------------
SHADE, WARM = srgb("#4A3B6B"), srgb("#FFF3C4")
def over(shade_a, glow_a):
    a = 1 - (1 - shade_a) * (1 - glow_a); c = (WARM * glow_a[..., None] + SHADE * (shade_a * (1 - glow_a))[..., None]) / np.maximum(a, 1e-4)[..., None]
    return np.dstack([c, a * 255]).round().clip(0, 255).astype(np.uint8)
def box(px, pz, cx, cz, sx, sz):
    qx, qz = np.abs(px - cx) - sx / 2, np.abs(pz - cz) - sz / 2
    return np.hypot(np.maximum(qx, 0), np.maximum(qz, 0)) + np.minimum(np.maximum(qx, qz), 0)

def floor_light(n=512):
    """the whole floor (54 x 64 studs, middle 0, -14) as one picture: contact shadows, lamp pools, window light. North (-Z) is up."""
    v, u = np.mgrid[0:n, 0:n] + 0.5; X = -27 + 54 * u / n; Z = -46 + 64 * v / n
    boxes = [(0, -41.25, 50, 5.5), (-11.5, -30, 7, 3), (0, -30, 9, 3), (11.5, -30, 7, 3), (-23.75, -6, 2.5, 5), (-23.75, -12, 2.5, 5), (23.75, -4, 2.5, 6),
             (19.5, 6, 11, 1), (7.6, 3.4, 4.8, 2.4), (-15.5, -10, 1.6, 1.6), (-3.5, -10, 1.6, 1.6), (16, -10, 1.6, 1.6), (-14.5, -20, 1.6, 1.6), (8.5, -20, 1.6, 1.6)]
    keep = np.ones((n, n))
    for b in boxes:
        d = np.maximum(box(X, Z, *b), 0); big = min(1.0, max(b[2], b[3]) / 6)
        keep *= 1 - (0.34 * np.exp(-d / 0.55) + 0.16 * big * np.exp(-d / 2.2))
    d = np.minimum.reduce([X + 25, 25 - X, Z + 44, 16 - Z]).clip(0); keep *= 1 - (0.26 * np.exp(-d / 0.7) + 0.16 * np.exp(-d / 3.2))
    glow = np.zeros((n, n))
    for lx in (-15, 0, 15):
        for lz in (-29, -15, -1): glow = np.maximum(glow, 0.24 * np.exp(-(np.maximum(box(X, Z, lx, lz, 8, 2.4), 0) / 2.6) ** 2))
    for side in (-1, 1):   # light from the high windows: slanted patches by the side walls, clear of the lanes
        for wz in (-29.5, -23.5, -17.5, -11.5, -5.5, 0.5):
            if wz == -5.5 or (side < 0 and wz == -11.5): continue   # that light lands on the machines and the fridge
            t = (side * X - 17.6) / 5.0; e = np.minimum(t, 1 - t) * 5.0; w = 2.35 - np.abs(Z - (wz + 1.2 * t))
            m = np.clip(np.minimum(e, w) / 0.7, 0, 1); glow = np.maximum(glow, 0.62 * m * m * (3 - 2 * m))
    return over(1 - keep, glow * keep)

def vignette(n=256):
    """dark along all four edges: walls, ceiling and the lower band"""
    v, u = (np.mgrid[0:n, 0:n] + 0.5) / n; d = np.minimum.reduce([u * 2.4, (1 - u) * 2.4, v, 1 - v])
    return over(0.30 * np.exp(-d / 0.035) + 0.16 * np.exp(-d / 0.13), np.zeros((n, n)))

def soft(n=128):
    """a lamp seen in a glossy floor: a bright middle that fades out softly on every side"""
    v, u = np.abs((np.mgrid[0:n, 0:n] + 0.5) / n * 2 - 1); f = lambda t: (lambda k: k * k * (3 - 2 * k))(np.clip((1 - t) / 0.55, 0, 1))
    return np.dstack([np.full((n, n, 3), 255.0), 255 * f(u) * f(v)]).round().astype(np.uint8)

def sky(w=1024, h=512):
    """a cartoon sky from noise: clear blue with puffy two-tone clouds. Tiles in both directions (48 x 24 studs)."""
    img = np.zeros((h, w, 3)) + srgb("#5DBBF7"); yy, xx = np.mgrid[0:h, 0:w]; r = np.random.default_rng(77)
    lift = np.zeros((h, w)) - 9.0; low = np.zeros((h, w)); g = np.random.default_rng(5).random((h, w)); k = np.fft.fftfreq(h)[:, None] ** 2 + np.fft.fftfreq(w)[None, :] ** 2
    edge = np.real(np.fft.ifft2(np.fft.fft2(g) * np.exp(-2 * (np.pi * 5) ** 2 * k))); edge = (edge - edge.min()) / (edge.max() - edge.min())
    spots = [(0.10, 0.22), (0.42, 0.10), (0.74, 0.30), (0.26, 0.58), (0.60, 0.66), (0.92, 0.80), (0.04, 0.92)]
    for cx, cy in spots:   # each cloud: a flat bottom and a heap of round puffs
        cx, cy, s_ = cx * w, cy * h, 30 + 26 * r.random()
        for p in range(7):
            px, rad = cx + (p - 3) * s_ * 0.62, s_ * (1.0 - 0.17 * abs(p - 3) + 0.25 * r.random())
            dx = (xx - px + w / 2) % w - w / 2; dy = (yy - cy + h / 2) % h - h / 2
            e = 1 - np.hypot(dx, (dy + rad * 0.45) * 1.05) / rad; e = np.where(dy > 0, -9, e); low = np.where(e > lift, -dy / (s_ * 1.6), low); lift = np.maximum(lift, e)
    m = np.clip((lift + 0.10 * (edge - 0.5)) * 14, 0, 1)[..., None]; sh = np.clip(1.15 - low * 1.5 + 0.5 * (edge - 0.5), 0, 1)[..., None]
    img = img * (1 - m) + (srgb("#FFFFFF") * (1 - sh) + srgb("#CFE3FA") * sh) * m
    return np.dstack([img, np.full((h, w), 255)]).round().clip(0, 255).astype(np.uint8)

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    surfaces()
    write("FloorLight", floor_light()[::-1, ::-1])  # a Top decal's up is south, so the picture is turned round
    write("SoftGlow", soft())
    write("WallShade", vignette())
    write("WindowSky", np.asarray(Image.fromarray(sky()).convert("RGB").resize((512, 256), Image.LANCZOS)))
