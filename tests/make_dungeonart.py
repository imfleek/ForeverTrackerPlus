# Run from the repo root: python tests/make_dungeonart.py (dev-only; tests/ is not shipped).
# Extra pictures of the dungeon card (DungeonBosses.lua), all white, tinted in the game:
#   TrailHole.tga   128x128: a square with a round hole (TrailCover's shape): makes a portrait round on any colour
#   TrailBend.tga   64x128: the right half of a ring: the trail's bend from the end of one row to the next row
#   TrailPoint.tga  32x16: a small triangle that points up (the Next panel to its boss)
# 4x4 supersampling, 32-bit TGA.
import math, struct
SS = 4

def save(name, w, h, inside):
    out = bytearray(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, w, h, 32, 8 | 0x20))
    for y in range(h):
        for x in range(w):
            n = sum(1 for sy in range(SS) for sx in range(SS) if inside(x + (sx + .5) / SS, y + (sy + .5) / SS))
            out += bytes((255, 255, 255, int(round(255 * n / SS ** 2))))
    open("Textures/%s.tga" % name, "wb").write(out)

save("TrailHole", 128, 128, lambda x, y: math.hypot(x - 64, y - 64) / 128 > 0.465)
save("TrailBend", 64, 128, lambda x, y: 55.5 < math.hypot(x, y - 64) < 63)
save("TrailPoint", 32, 16, lambda x, y: abs(x - 16) <= y)
print("wrote Textures/TrailHole, TrailBend, TrailPoint")
