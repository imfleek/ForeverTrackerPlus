# Run from the repo root: python -I tests/make_toolsigns.py (dev-only; tests/ is not shipped).
# Textures/ToolSigns.tga: 256x256, 16 cells of 64: the line signs of our menus, click tips and windows (Tracker/Menu.lua
# api.tools.sign knows the cells). White, tinted in the game; the mouse signs have their own two colours.
import math, re, struct
WHITE, GOLD, PALE = (1, 1, 1), (0.941, 0.753, 0.376), (0.86, 0.83, 0.77)

def points(d):  # an SVG path (absolute M L H V C A Z) -> lists of points
    out, cur, x, y = [], None, 0, 0
    tok = re.findall(r"[MLHVCAZ]|-?\d*\.?\d+", d)
    i, cmd = 0, None
    def num():
        nonlocal i
        i += 1
        return float(tok[i - 1])
    while i < len(tok):
        if tok[i].isalpha():
            cmd = tok[i]; i += 1
            if cmd == "Z": cur.append(cur[0]); continue
        if cmd == "M":
            x, y = num(), num(); cur = [(x, y)]; out.append(cur); cmd = "L"; continue
        if cmd == "L": x, y = num(), num(); cur.append((x, y))
        elif cmd == "H": x = num(); cur.append((x, y))
        elif cmd == "V": y = num(); cur.append((x, y))
        elif cmd == "C":
            p = [(x, y)] + [(num(), num()) for _ in range(3)]
            for k in range(1, 11):
                t = k / 10; w = ((1 - t) ** 3, 3 * t * (1 - t) ** 2, 3 * t * t * (1 - t), t ** 3)
                cur.append(tuple(sum(w[j] * p[j][a] for j in range(4)) for a in (0, 1)))
            x, y = p[3]
        elif cmd == "A":  # a circle's arc
            r, _, _, large, sweep, ex, ey = [num() for _ in range(7)]
            hx, hy = (x - ex) / 2, (y - ey) / 2
            q = hx * hx + hy * hy
            r = max(r, math.sqrt(q))
            k = math.sqrt(max(r * r - q, 0) / q) * (-1 if large == sweep else 1)
            cx, cy = k * hy + (x + ex) / 2, -k * hx + (y + ey) / 2
            a0, a1 = math.atan2(y - cy, x - cx), math.atan2(ey - cy, ex - cx)
            if sweep and a1 < a0: a1 += 2 * math.pi
            if not sweep and a1 > a0: a1 -= 2 * math.pi
            for n in range(1, 13):
                a = a0 + (a1 - a0) * n / 12
                cur.append((cx + r * math.cos(a), cy + r * math.sin(a)))
            x, y = ex, ey
    return out
def ring(cx, cy, r): return "M%g %gA%g %g 0 0 1 %g %gA%g %g 0 0 1 %g %g" % (cx - r, cy, r, r, cx + r, cy, r, r, cx - r, cy)

MOUSE = "M3 8A6 6 0 0 1 9 2A6 6 0 0 1 15 8V16A6 6 0 0 1 9 22A6 6 0 0 1 3 16Z"
# name: (box size, [(path, colour, filled)])
SIGNS = [
    ("group", 20, [(ring(7, 7, 3) + ring(14, 8, 2.4) + "M2 17C2 13 4 12 7 12C10 12 12 13 12 17M14 12.5C17 12.5 18 14 18 16.5", WHITE, 0)]),
    ("focus", 20, [(ring(10, 10, 6) + "M10 1V5M10 15V19M1 10H5M15 10H19", WHITE, 0)]),
    ("map", 20, [("M2 5L7 3L13 5L18 3V15L13 17L7 15L2 17ZM7 3V15M13 5V17", WHITE, 0)]),
    ("book", 20, [("M10 5C8 3 5 3 2 4V16C5 15 8 15 10 17C12 15 15 15 18 16V4C15 3 12 3 10 5ZM10 5V17", WHITE, 0)]),
    ("share", 20, [("M3 11V17H17V11M10 13V2M6 6L10 2L14 6", WHITE, 0)]),
    ("link", 20, [("M8 12L12 8M9 5L11 3A4 4 0 0 1 17 9L15 11M11 15L9 17A4 4 0 0 1 3 11L5 9", WHITE, 0)]),
    ("hide", 20, [("M2 10C5 5 15 5 18 10C15 15 5 15 2 10ZM3 17L17 3", WHITE, 0)]),
    ("trash", 20, [("M4 6H16M8 6V3H12V6M6 6L7 17H13L14 6", WHITE, 0)]),
    ("left", 24, [("M9 2A6 6 0 0 0 3 8V9.5H9Z", GOLD, 1), (MOUSE + "M9 2V9.5M3 9.5H15", PALE, 0)]),
    ("right", 24, [("M9 2A6 6 0 0 1 15 8V9.5H9Z", GOLD, 1), (MOUSE + "M9 2V9.5M3 9.5H15", PALE, 0)]),
    ("drag", 24, [(MOUSE, PALE, 0), ("M9 5V9", GOLD, 0)]),
    ("close", 20, [("M4 4L16 16M16 4L4 16", WHITE, 0)]),
    ("lock", 20, [("M3 9H17V18H3Z", WHITE, 1), ("M3 9H17V18H3ZM6 9V6A4 4 0 0 1 14 6V9", WHITE, 0)]),
]

def dist(u, v, seg):
    ax, ay, bx, by = seg
    dx, dy = bx - ax, by - ay
    L = dx * dx + dy * dy
    t = max(0, min(1, ((u - ax) * dx + (v - ay) * dy) / L)) if L else 0
    return math.hypot(u - ax - t * dx, v - ay - t * dy)
def inside(u, v, segs):
    c = False
    for ax, ay, bx, by in segs:
        if (ay > v) != (by > v) and u < (bx - ax) * (v - ay) / (by - ay) + ax: c = not c
    return c

S = 256
pix = [[(1, 1, 1, 0)] * S for _ in range(S)]
for n, (name, box, layers) in enumerate(SIGNS):
    k = 58 / box
    offx, offy = 32 - (9 if box == 24 else 10) * k, 32 - box / 2 * k
    for path, colour, filled in layers:
        segs = [(*a, *b) for line in points(path) for a, b in zip(line, line[1:])]
        for py in range(64):
            for px in range(64):
                u, v = (px + .5 - offx) / k, (py + .5 - offy) / k
                d = min(dist(u, v, s) for s in segs)
                if filled: d = -d if inside(u, v, segs) else d
                else: d -= 0.9
                a = max(0, min(1, 0.5 - d * k))
                if a <= 0: continue
                X, Y = n % 4 * 64 + px, n // 4 * 64 + py
                r, g, b, old = pix[Y][X]
                total = a + old * (1 - a)
                pix[Y][X] = tuple((c * a + o * old * (1 - a)) / total for c, o in zip(colour, (r, g, b))) + (total,)
out = bytearray(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, S, S, 32, 8 | 0x20))
for row in pix:
    for r, g, b, a in row: out += bytes(int(round(c * 255)) for c in (b, g, r, a))
open("Textures/ToolSigns.tga", "wb").write(out)
print("wrote Textures/ToolSigns.tga: " + ", ".join(s[0] for s in SIGNS))
