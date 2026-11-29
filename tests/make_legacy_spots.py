# 3.2.2 (user picked idea 8): builds Tracker/LegacySpots.lua from LegacyForever's Data/Legacy.lua (LegacyForever,
# Copyright (C) cjber, GPL-3.0-or-later; its data comes from wago.tools DB2). Only the place of each zone-bound
# Legacy step: challenge ID, criteria ID, uiMapID, x, y. Run: python -I make_legacy_spots.py <path to LegacyForever>
import io, re, sys

src = sys.argv[1] if len(sys.argv) > 1 else r"D:\BattleNet\World of Warcraft\_forever_\Interface\AddOns\LegacyForever"
text = io.open(src + "/Data/Legacy.lua", encoding="utf-8").read()
zones = text.split("\tzones = {", 1)[1].split("\n\tcompletion = {", 1)[0]
parts, current = [], None
for line in zones.splitlines():
    m = re.match(r"\s*\[(\d+)\]\s*=\s*\{\s*$", line)
    if m:
        current = int(m.group(1))
        continue
    m = re.search(r"achievement = (\d+), criteria = (\d+), kind = \"(\w+)\".*?x = ([\d.]+), y = ([\d.]+)", line)
    if m and current:
        x, y = int(round(float(m.group(4)) * 1000)), int(round(float(m.group(5)) * 1000))
        parts.append("%s:%s:%d:%d:%d" % (m.group(1), m.group(2), current, x, y))
data = ";" + ";".join(parts) + ";"
out = ["-- 3.2.2 (user picked idea 8): where each zone-bound Legacy Challenge step is, for Own/Legacy.lua.",
       "-- Data from LegacyForever (Data/Legacy.lua), Copyright (C) 2026 cjber (https://github.com/cjber), GPL-3.0-or-later;",
       "-- its data comes from wago.tools DB2. Made by tests/make_legacy_spots.py: do not edit by hand.",
       "-- (speed) one string, read with string.find only for a tracked challenge's open steps (and the answer kept).",
       "-- \";challengeID:criteriaID:uiMapID:x:y;\" (x and y in 0..1 times 1000)",
       "local _, root = ...; local ns = root.tracker",
       "if ns.disabled then return end",
       'ns.legacySpots = "%s"' % data]
io.open(sys.argv[2] if len(sys.argv) > 2 else "../Tracker/LegacySpots.lua", "w", encoding="utf-8", newline="\n").write("\n".join(out) + "\n")
print("steps:", len(parts), "bytes:", len(data))
