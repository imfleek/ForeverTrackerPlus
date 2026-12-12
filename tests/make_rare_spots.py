# 3.2.2 (user picked idea 1): builds Tracker/RareSpots.lua from HandyNotes_RaresTreasuresForever's data.lua (GPL-3.0-or-later,
# by Kostas; its spawn data comes from CMaNGOS classic-db, GPL-3.0). Only the rares: NPC ID, name, level, elite, and
# every spot (the main one first). Run: python -I make_rare_spots.py <path to HandyNotes_RaresTreasuresForever>
import io, re, sys

src = sys.argv[1] if len(sys.argv) > 1 else r"D:\BattleNet\World of Warcraft\_forever_\Interface\AddOns\HandyNotes_RaresTreasuresForever"
text = io.open(src + "/data.lua", encoding="utf-8").read()
# not in the game yet (user, 2026-12-12): Avalanchion, Baron Charr, The Windreaver, Princess Tempestria
NOT_YET = {14464, 14461, 14454, 14457}
maps = {}
current = None
for line in text.splitlines():
    m = re.match(r"\s*P\[(\d+)\]\s*=\s*\{", line)
    if m:
        current = int(m.group(1))
        continue
    m = re.match(r'\s*\[(\d+)\]\s*=\s*\{(.*)\},?\s*$', line)
    if not m or current is None or 'k="rare"' not in m.group(2):
        continue
    body = m.group(2)
    nid = re.search(r"\bid=(\d+)", body)
    name = re.search(r'\bn="((?:[^"\\]|\\.)*)"', body)
    if not (nid and name) or int(nid.group(1)) in NOT_YET:
        continue
    lv = re.search(r"\blv=(\d+)", body)
    elite = re.search(r"\bel=true", body) is not None
    alt = re.search(r"\balt=\{([\d,\s]*)\}", body)
    spots = [int(m.group(1))] + ([int(x) for x in alt.group(1).split(",") if x.strip()] if alt else [])
    nm = name.group(1).split(" <")[0]  # "Captain Flat Tusk <Captain of the Battleguard>": the name only
    maps.setdefault(current, []).append((int(nid.group(1)), nm, int(lv.group(1)) if lv else 0, elite, spots))

out = ["-- 3.2.2 (user picked idea 1): Forever's rare spawn spots, for Rares.lua.",
       "-- Data from HandyNotes_RaresTreasuresForever (data.lua), Copyright (C) Kostas, GPL-3.0-or-later; its spawn data",
       "-- comes from CMaNGOS classic-db (GPL-3.0). Made by tests/make_rare_spots.py: do not edit by hand.",
       "-- ns.rareSpots[uiMapID] = { { npcID, name, level, elite, { spot, ... } }, ... }; a spot is x * 10000 * 10000 + y * 10000",
       "-- (x and y in 0..1 times 10000, as HandyNotes' coordinates).",
       "local _, root = ...; local ns = root.tracker",
       "if ns.disabled then return end",
       "ns.rareSpots = {"]
n = 0
for mid in sorted(maps):
    out.append("\t[%d] = {" % mid)
    for nid, nm, lv, el, spots in maps[mid]:
        n += 1
        out.append('\t\t{ %d, "%s", %d, %s, { %s } },' % (nid, nm, lv, "true" if el else "false", ", ".join(str(s) for s in spots)))
    out.append("\t},")
out.append("}")
io.open("../Tracker/RareSpots.lua", "w", encoding="utf-8", newline="\n").write("\n".join(out) + "\n")
print("rares:", n, "maps:", len(maps))
