# 3.2.2 (user picked idea 6): builds Tracker/RecipeBands.lua from SkillUpForever's Data/Thresholds.lua and
# Data/Recipes.lua (SkillUpForever, Copyright (C) cjber, GPL-3.0-or-later; its bands come from wago.tools DB2).
# Only each recipe's skill line and its four bands. Run: python -I make_recipe_bands.py <path to SkillUpForever>
import io, re, sys

src = sys.argv[1] if len(sys.argv) > 1 else r"D:\BattleNet\World of Warcraft\_forever_\Interface\AddOns\SkillUpForever"
thr = io.open(src + "/Data/Thresholds.lua", encoding="utf-8").read()
rec = io.open(src + "/Data/Recipes.lua", encoding="utf-8").read()

bands = {}
for m in re.finditer(r"^\s*\[(\d+)\]\s*=\s*\{\s*(\d+),\s*(\d+),\s*(\d+),\s*(\d+)\s*\}", thr, re.M):
    a, b, c, d = (int(m.group(i)) for i in range(2, 6))
    if a <= b <= c <= d:
        bands[int(m.group(1))] = (a, b, c, d)
lines = {}
for m in re.finditer(r"^\s*\[(\d+)\]\s*=\s*\{\s*skillLine\s*=\s*(\d+)", rec, re.M):
    lines[int(m.group(1))] = int(m.group(2))
names = dict((n, int(v)) for n, v in re.findall(r'\["([^"]+)"\]\s*=\s*(\d+),', rec.split("ns.ProfessionSkillLines = {", 1)[1].split("}", 1)[0]))

parts = []
for rid in sorted(bands):
    if rid in lines:
        parts.append("%d:%d,%d,%d,%d,%d" % ((rid, lines[rid]) + bands[rid]))
data = ";" + ";".join(parts) + ";"

out = ["-- 3.2.2 (user picked idea 6): each recipe's skill bands (orange, yellow, green, grey), for Own/Recipes.lua.",
       "-- Data from SkillUpForever (Data/Thresholds.lua, Data/Recipes.lua), Copyright (C) 2026 cjber",
       "-- (https://github.com/cjber), GPL-3.0-or-later; its bands come from wago.tools DB2. Made by tests/make_recipe_bands.py:",
       "-- do not edit by hand.",
       "-- (speed) one string, read with string.find only for a tracked recipe (and the answer kept): no big table in memory.",
       "-- \";recipeID:skillLine,orange,yellow,green,grey;\"",
       "local _, root = ...; local ns = root.tracker",
       "if ns.disabled then return end",
       "ns.recipeSkillLines = {"]
for n in sorted(names):
    out.append('\t["%s"] = %d,' % (n, names[n]))
out.append("}")
out.append('ns.recipeBands = "%s"' % data)
io.open(sys.argv[2] if len(sys.argv) > 2 else "../Tracker/RecipeBands.lua", "w", encoding="utf-8", newline="\n").write("\n".join(out) + "\n")
print("recipes:", len(parts), "bytes:", len(data))
