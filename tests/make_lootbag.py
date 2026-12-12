# Run from the repo root: python tests/make_lootbag.py [preview.png] (dev-only; tests/ is not shipped).
# Textures/LootBag.tga (64x64, 32-bit): the Gold per Hour bag on the Quests header and the Gold Journal's logo
# (user: "Remove the black background from behind the lootbag icon. Draw our own icon in our style."). A brown leather
# pouch with a gold drawstring, a frilled top and a gold coin in front, on a see-through background, with the thin
# dark outline of Book.tga so it reads on any background. 4x4 supersampling.
import math, os, struct, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

N, SS = 64, 4
OUT = 2.2
EDGE = (0.16, 0.08, 0.03)
LEATHER_TOP, LEATHER_BOTTOM = (0.66, 0.38, 0.18), (0.38, 0.18, 0.07)
FRILL_TOP, FRILL_BOTTOM = (0.56, 0.31, 0.14), (0.36, 0.17, 0.07)
GOLD_LIGHT, GOLD_DARK = (1.00, 0.88, 0.45), (0.80, 0.56, 0.14)

def smin(a, b, k):
    h = max(k - abs(a - b), 0.0) / k
    return min(a, b) - h * h * k * 0.25

def ellipse(x, y, cx, cy, rx, ry):
    # an approximate signed distance (good enough near the edge)
    q = math.hypot((x - cx) / rx, (y - cy) / ry)
    return (q - 1) * min(rx, ry)

def rrect(x, y, r, rad):
    x0, y0, x1, y1 = r
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    hx, hy = (x1 - x0) / 2 - rad, (y1 - y0) / 2 - rad
    qx, qy = abs(x - cx) - hx, abs(y - cy) - hy
    return math.hypot(max(qx, 0), max(qy, 0)) + min(max(qx, qy), 0) - rad

def mix(a, b, k): k = min(max(k, 0), 1); return tuple(p + (q - p) * k for p, q in zip(a, b))

BODY_C = (30.0, 40.0)
COIN_C, COIN_R = (45.0, 48.0), 10.5

def body_d(x, y):
    belly = ellipse(x, y, BODY_C[0], BODY_C[1], 20.0, 17.5)
    neck = rrect(x, y, (24.0, 17.0, 36.0, 32.0), 3.0)
    return smin(belly, neck, 9.0)

def frill_d(x, y):
    # the opening above the tie: wider at the top, with a wavy rim
    wave = math.sin((x - 18) / 3.2) * 1.2
    top = ellipse(x, y, 30.0, 12.5 + wave * 0.3, 12.5, 5.5)
    stem = rrect(x, y, (23.0, 11.0, 37.0, 20.0), 2.5)
    return smin(top, stem, 5.0)

def tie_d(x, y):
    return rrect(x, y, (21.0, 18.5, 39.0, 23.5), 2.4)

def colour(x, y):
    dcoin = math.hypot(x - COIN_C[0], y - COIN_C[1]) - COIN_R
    if dcoin <= 0:                              # the coin sits in front of everything
        if dcoin > -OUT:
            return EDGE
        r = math.hypot(x - COIN_C[0], y - COIN_C[1])
        t = (y - (COIN_C[1] - COIN_R)) / (2 * COIN_R)
        if abs(r - (COIN_R - 4.6)) < 0.8:        # the inner ring
            return GOLD_DARK
        base = mix(GOLD_LIGHT, GOLD_DARK, t)
        k = max(0.0, 1 - math.hypot(x - (COIN_C[0] - 3), y - (COIN_C[1] - 3.5)) / 5) * 0.5
        return mix(base, (1, 1, 0.85), k)
    if dcoin < OUT * 0.9:                       # a dark gap round the coin, so it stands off the bag
        if body_d(x, y) <= 0:
            return EDGE
    dt = tie_d(x, y)
    if dt <= 0:
        if dt > -1.6:
            return EDGE
        t = (y - 18.5) / 5
        # rope twists
        twist = (int((x + y * 0.8) / 2.6) % 2) == 0
        return mix(GOLD_LIGHT, GOLD_DARK, t * 0.7 + (0.25 if twist else 0))
    # the tie's loose end hanging on the left
    ax, ay, bx, by = 23.0, 22.0, 18.5, 31.0
    vx, vy = bx - ax, by - ay
    k = max(0.0, min(1.0, ((x - ax) * vx + (y - ay) * vy) / (vx * vx + vy * vy)))
    de = math.hypot(x - (ax + vx * k), y - (ay + vy * k)) - 2.0
    if de <= 0:
        return EDGE if de > -1.1 else mix(GOLD_LIGHT, GOLD_DARK, k)
    dfr = frill_d(x, y)
    db = body_d(x, y)
    d = min(dfr, db)
    if d > 0:
        return None
    if d > -OUT:
        return EDGE
    if dfr <= 0 and y < 19:
        t = (y - 7) / 12
        # folds in the frill
        fold = math.sin((x - 18) / 3.2)
        base = mix(FRILL_TOP, FRILL_BOTTOM, t)
        if fold > 0.75:
            return mix(base, EDGE, 0.45)
        # the dark inside of the opening along the top rim
        if ellipse(x, y, 30.0, 11.0, 10.0, 2.6) <= 0:
            return mix((0.12, 0.06, 0.02), base, 0.2)
        return base
    t = (y - 17) / 41
    base = mix(LEATHER_TOP, LEATHER_BOTTOM, t)
    # creases from the tie down the belly
    for cx in (25.0, 35.0):
        if abs(x - cx - (y - 24) * (0.25 if cx > 30 else -0.25)) < 0.7 and 25 < y < 36:
            return mix(base, EDGE, 0.5)
    # a soft light on the upper left of the belly
    k = max(0.0, 1 - math.hypot(x - 22, y - 33) / 16) * 0.22
    return mix(base, (1, 0.85, 0.65), k)

out = []
for oy in range(N):
    for ox in range(N):
        acc = [0.0, 0.0, 0.0]
        n = 0
        for sy in range(SS):
            for sx in range(SS):
                c = colour(ox + (sx + 0.5) / SS, oy + (sy + 0.5) / SS)
                if c:
                    n += 1
                    acc = [a + b for a, b in zip(acc, c)]
        if n:
            out.append(tuple(v / n * 255 for v in acc) + (n / (SS * SS) * 255,))
        else:
            out.append((0, 0, 0, 0))

with open("Textures/LootBag.tga", "wb") as f:
    f.write(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, N, N, 32, 8 | 0x20))
    for r, g, b, a in out:
        f.write(bytes((int(round(b)), int(round(g)), int(round(r)), int(round(a)))))

if len(sys.argv) > 1:  # preview at 4x on mid grey
    import png
    rows = [[tuple(int(round(v)) for v in out[(y // 4) * N + x // 4]) for x in range(N * 4)] for y in range(N * 4)]
    png.write(sys.argv[1], N * 4, N * 4, rows, bg=110)
print("wrote Textures/LootBag.tga")
