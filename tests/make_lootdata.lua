-- Makes Tracker/LootData.lua (our own loot window and dungeon card, 3.2.6) from AtlasLootClassic (Forever edition),
-- GNU GPL. Run from tests/: texlua make_lootdata.lua <AddOns folder> ..
-- It runs AtlasLoot's data files with small stand-ins for AtlasLoot and the game, and writes only what we use:
-- instances (bosses: name, npc, display, level, items), drop chances, item sets, set collections, the Tarnished
-- Undermine Real vendor and PvP rewards; 3.2.6 later: the reputation rewards of AtlasLoot's factions.
local ADDONS, OUT = arg[1], arg[2] or ".."
assert(ADDONS, "usage: texlua make_lootdata.lua <AddOns folder> [repo]")

-- a stand-in for anything we do not care about: can be called, indexed and joined to text
local any
any = setmetatable({}, { __index = function() return any end, __call = function() return any end,
	__concat = function(a, b) return (type(a) == "string" and a or "") .. (type(b) == "string" and b or "") end,
	__tostring = function() return "" end })

local function newData()
	local methods = {}
	function methods:AddDifficulty(name) return "DIFF:" .. tostring(name) end
	function methods:AddItemTableType(a) return "IT:" .. tostring(a) end
	function methods:AddExtraItemTableType(a) return "EIT:" .. tostring(a) end
	function methods:AddContentType(a) return "CT:" .. tostring(a) end
	return setmetatable({}, { __index = methods })
end
local DB = {}
local locales = setmetatable({}, { __index = function(_, k) return k end })
local AtlasLoot = {
	ItemDB = { Add = function(_, name) DB[name] = DB[name] or newData(); return DB[name] end },
	Locales = locales, IngameLocales = locales,
	ReturnForGameVersion = function(a) return a end,
	CLASSIC_VERSION_NUM = 1, BC_VERSION_NUM = 2, WRATH_VERSION_NUM = 3,
	GameVersion_GE = function(_, v) return v <= 1 end,
	GameVersion_LT = function(_, v) return v > 1 end,
	GameVersion_EQ = function(_, v) return v == 1 end, GameVersion_LE = function(_, v) return v >= 1 end,
	GameVersion_GT = function(_, v) return v < 1 end,
	GetGameVersionDataTable = function() local t = {}; return t, t end,
	AddInitFunc = function() end,
	Data = setmetatable({}, { __index = function(t, k) local v = setmetatable({}, { __index = function() return function() return "" end end }); rawset(t, k, v); return v end }),
}
AtlasLoot.Data.ContentPhase = { GetActivePhase = function() return 6 end } -- every phase
setmetatable(AtlasLoot, { __index = function() return any end })
local function env()
	local e = {
		AtlasLoot = AtlasLoot, string = string, table = table, math = math, pairs = pairs, ipairs = ipairs,
		type = type, tostring = tostring, tonumber = tonumber, select = select, next = next, unpack = table.unpack,
		setmetatable = setmetatable, rawget = rawget, print = print, format = string.format,
		ATLASLOOT_IT_AMOUNT1 = "AMOUNT1", ATLASLOOT_IT_AMOUNT2 = "AMOUNT2",
		ATLASLOOT_IT_ALLIANCE = "ALLIANCE", ATLASLOOT_IT_HORDE = "HORDE",
		UnitFactionGroup = function() return "Alliance" end, FACTION_ALLIANCE = "Alliance", FACTION_HORDE = "Horde",
		C_Map = { GetAreaInfo = function(id) return "@area:" .. id end },
		C_Seasons = nil, LOCALIZED_CLASS_NAMES_MALE = {},
		FACTION_STANDING_LABEL5 = "Friendly", FACTION_STANDING_LABEL6 = "Honored", FACTION_STANDING_LABEL7 = "Revered",
		FACTION_STANDING_LABEL8 = "Exalted",
	}
	e._G = e
	e.getfenv = function() return e end
	return setmetatable(e, { __index = function() return any end })
end
local function run(path, ...)
	local fn = assert(loadfile(ADDONS .. "/" .. path, "t", env()))
	fn(...)
end
local priv = {}
run("AtlasLootClassic_DungeonsAndRaids/data.lua", "AtlasLootClassic_DungeonsAndRaids", priv)
run("AtlasLootClassic_Collections/private.lua", "AtlasLootClassic_Collections", priv)
run("AtlasLootClassic_Collections/data.lua", "AtlasLootClassic_Collections", priv)
run("AtlasLootClassic_PvP/private.lua", "AtlasLootClassic_PvP", priv)
run("AtlasLootClassic_PvP/data.lua", "AtlasLootClassic_PvP", priv)
run("AtlasLootClassic_Factions/data.lua", "AtlasLootClassic_Factions", priv)
-- drop chances: AtlasLoot.Data.Droprate gets them from its own file
local dropRaw = io.open(ADDONS .. "/AtlasLootClassic_DungeonsAndRaids/droprate.lua"):read("*a")
local dropBody = dropRaw:match("local DropRateData = (%b{})")
local DROP = assert(load("return " .. dropBody))()
-- item sets: the classic block of AtlasLoot's ItemSet.lua
local setsRaw = io.open(ADDONS .. "/AtlasLootClassic/Data/ItemSet.lua"):read("*a")
local setsBody = setsRaw:match("ITEM_SET_DATA_RAW%.CLASSIC = (%b{})")
local SETS = assert(load("return " .. setsBody))()
-- Forever re-uses set IDs for its PvP sets (AtlasLoot's WOW_PROJECT_CAMELOT block): kept apart, for the PvP sets
local foreverBody = setsRaw:match("WOW_PROJECT_CAMELOT then%s*ITEM_SET_DATA_RAW%.CLASSIC = (%b{})")
local PVPSETS = assert(load("return " .. foreverBody))()

-- one table of items: { itemID, ... } with headers as { "h", text } and prices as { itemID, amount }
local function items(list)
	local out = {}
	if type(list) ~= "table" then return out end
	local rows = {}
	for _, r in ipairs(list) do if type(r) == "table" and type(r[1]) == "number" then rows[#rows + 1] = r end end
	table.sort(rows, function(a, b) return a[1] < b[1] end)
	for _, r in ipairs(rows) do
		local v = r[2]
		if type(v) == "number" then
			local amount = r.AMOUNT2 or r.AMOUNT1
			out[#out + 1] = amount and { v, amount } or v
		elseif type(v) == "string" and type(r[4]) == "string" and r[4] ~= "" then
			out[#out + 1] = { "h", (r[4]:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) }
		end
	end
	return out
end
local function firstDiff(t)
	local keys = {}
	for k, v in pairs(t) do if type(k) == "string" and k:find("^DIFF:") and type(v) == "table" then keys[#keys + 1] = k end end
	table.sort(keys, function(a, b)
		if (a == "DIFF:NORMAL") ~= (b == "DIFF:NORMAL") then return a == "DIFF:NORMAL" end
		return a < b
	end)
	if keys[1] then return t[keys[1]], keys[1] end
end
local function diffs(t)
	local found = {}
	for k, v in pairs(t) do if type(k) == "string" and k:find("^DIFF:") and type(v) == "table" then found[k:sub(6)] = v end end
	return found
end
local function plain(s)
	if type(s) ~= "string" then return nil end
	return (s:gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

-- names the game gives at run time in AtlasLoot (C_Map.GetAreaInfo), or keys without spaces: the English names
local AREA = { [796] = "Scarlet Monastery", [2557] = "Dire Maul", [1977] = "Zul'Gurub", [3428] = "Ahn'Qiraj" }
local NAMES = { BlackwingLair = "Blackwing Lair", MoltenCore = "Molten Core", Onyxia = "Onyxia's Lair",
	OnyxiasLairNew = "Onyxia's Lair", TheRuinsofAhnQiraj = "Ruins of Ahn'Qiraj",
	TheTempleofAhnQiraj = "Temple of Ahn'Qiraj", ["TheTempleOfAtal'Hakkar"] = "The Temple of Atal'Hakkar",
	Ragefire = "Ragefire Chasm", Naxxramas = "Naxxramas" }
local function fixName(key, name)
	if NAMES[key] then return NAMES[key] end
	name = name:gsub("@area:(%d+)", function(id) return AREA[tonumber(id)] or "" end)
	return name
end

-- instances
local instances, order = {}, {}
-- 3.2.6 (user: "Henry Stern is not a boss" / "Take Henry Stern off the boss list"): kept for its items in the loot
-- window, left off the dungeon card, its kill count and "next boss" (notBoss)
local NOT_BOSS = { [8696] = true } -- Henry Stern, Razorfen Downs
-- 3.2.6 (user: "take Keys, Books, Plans, Misc, Enchants, Chests and urns off"; "Add back Chest of Seven"): by name
local NOT_BOSS_NAME = { ["Keys"] = true, ["Books"] = true, ["Class books"] = true, ["Plans"] = true, ["Misc"] = true,
	["Misc Sets"] = true, ["Enchants"] = true, ["Ahn'Qiraj enchants"] = true, ["Baelog's Chest"] = true,
	["Shadowforge Cache"] = true, ["Knot Thimblejack's Cache"] = true,
	["Doan's Strongbox"] = true, ["Conspicuous Urn"] = true }

for key, inst in pairs(DB.AtlasLootClassic_DungeonsAndRaids) do
	if type(inst) == "table" and type(inst.items) == "table" then
		local name = plain(inst.name) or key
		local area = name:match("^@area:(%d+)$")
		local e = { key = key, name = fixName(key, area and (key:gsub("^The(%u)", "The %1"):gsub("(%l)(%u)", "%1 %2")) or name),
			area = tonumber(area), map = type(inst.MapID) == "number" and inst.MapID or nil,
			inst = type(inst.InstanceID) == "number" and inst.InstanceID or nil,
			content = type(inst.ContentType) == "string" and inst.ContentType:sub(4) or nil,
			lvl = type(inst.LevelRange) == "table" and inst.LevelRange or nil, bosses = {} }
		for _, b in ipairs(inst.items) do
			if type(b) == "table" then
				local list = firstDiff(b)
				local boss = { name = plain(b.name) or "?", npc = type(b.npcID) == "number" and b.npcID
					or type(b.npcID) == "table" and b.npcID[1] or nil,
					d = type(b.DisplayIDs) == "table" and type(b.DisplayIDs[1]) == "table" and b.DisplayIDs[1][1] or nil,
					lvl = type(b.Level) == "number" and b.Level or nil, rare = b.specialType == "rare" or nil,
					trash = b.ExtraList or nil, items = items(list) }
				if (boss.npc and NOT_BOSS[boss.npc]) or NOT_BOSS_NAME[boss.name] then boss.notBoss = true end
				if #boss.items > 0 or boss.npc then e.bosses[#e.bosses + 1] = boss end
			end
		end
		if #e.bosses > 0 then instances[key] = e; order[#order + 1] = key end
	end
end
table.sort(order)

-- collections: { name, groups = { { name, items or sets } } }
local function collection(src, key, kind)
	local c = src[key]
	if type(c) ~= "table" then io.stderr:write("missing " .. key .. "\n"); return nil end
	local out = { name = fixName(key, plain(c.name) or key), groups = {} }
	for _, g in ipairs(c.items or {}) do
		if type(g) == "table" and plain(g.name) ~= "PvP Ranks" then -- (rank icons, not items)
			local found = diffs(g)
			local names = {}
			for n in pairs(found) do names[#names + 1] = n end
			table.sort(names)
			for _, diffName in ipairs(names) do
				local list = found[diffName]
				local grp = { name = fixName("", plain(g.name) or "?"), side = (diffName == "Alliance" or diffName == "Horde") and diffName or nil }
				if kind == "sets" then
					grp.sets = {}
					local rows = {}
					for _, r in ipairs(list) do if type(r) == "table" and type(r[2]) == "number" then rows[#rows + 1] = r end end
					table.sort(rows, function(a, b) return a[1] < b[1] end)
					for _, r in ipairs(rows) do grp.sets[#grp.sets + 1] = r[2] end
				else
					grp.items = items(list)
				end
				-- a set list per faction (AtlasLoot shows the classes of your side): one list, both sides' classes
				local last = out.groups[#out.groups]
				if grp.sets and last and last.sets and last.name == grp.name then
					local have = {}
					for _, id in ipairs(last.sets) do have[id] = true end
					for _, id in ipairs(grp.sets) do if not have[id] then last.sets[#last.sets + 1] = id end end
					last.side = nil
				else
					out.groups[#out.groups + 1] = grp
				end
			end
		end
	end
	return out
end
NAMES.AlteracValley, NAMES.WarsongGulch, NAMES.ArathiBasin = "Alterac Valley", "Warsong Gulch", "Arathi Basin"
local COL = DB.AtlasLootClassic_Collections
local PVP = DB.AtlasLootClassic_PvP
local collections = {
	{ "tier", collection(COL, "TierSets", "sets") },
	{ "dungeonSets", collection(COL, "DungeonSets", "sets") },
	{ "zgSets", collection(COL, "ZGSets", "sets") },
	{ "aqSets", collection(COL, "AQSets", "sets") },
	{ "reals", collection(COL, "TarnishedUndermineReal", "items") },
	{ "pvpForeverSets", collection(PVP, "ForeverSets", "sets") },
	{ "pvpForeverArmor", collection(PVP, "ForeverArmor", "items") },
	{ "pvpForeverWeapons", collection(PVP, "ForeverWeapons", "items") },
	{ "pvpAV", collection(PVP, "AlteracValley", "items") },
	{ "pvpWSG", collection(PVP, "WarsongGulch", "items") },
	{ "pvpAB", collection(PVP, "ArathiBasin", "items") },
	{ "pvpClassSets", collection(PVP, "ClassSets", "sets") },
	{ "pvpArmor", collection(PVP, "Armor", "items") },
	{ "pvpWeapons", collection(PVP, "Weapons", "items") },
}
-- factions: { key, id, name, secondary, groups = { { name, standing, side, items } } } (amounts are trade-ins, left out)
local FACTION_NAMES = { ArgentDawn = "Argent Dawn", Timbermaw = "Timbermaw Hold", ThoriumBrotherhood = "Thorium Brotherhood",
	CenarionCircle = "Cenarion Circle", ZandalarTribe = "Zandalar Tribe", BroodOfNozdormu = "Brood of Nozdormu",
	HydraxianWaterlords = "Hydraxian Waterlords", BloodsailBuccaneers = "Bloodsail Buccaneers",
	WintersaberTrainers = "Wintersaber Trainers" }
local STANDING = { Exalted = 8, Revered = 7, Honored = 6, Friendly = 5, Neutral = 4 }
local factions = {}
for key, f in pairs(DB.AtlasLootClassic_Factions) do
	if type(f) == "table" and type(f.FactionID) == "number" and type(f.items) == "table" then
		local e = { key = key, id = f.FactionID, name = FACTION_NAMES[key] or (type(f.name) == "string" and f.name ~= "" and f.name) or key,
			secondary = f.ContentType == "CT:Secondary factions" or nil, groups = {} }
		for _, g in ipairs(f.items) do
			local found = diffs(g)
			local names = {}
			for n in pairs(found) do names[#names + 1] = n end
			table.sort(names)
			for _, diffName in ipairs(names) do
				local list = {}
				for _, it in ipairs(items(found[diffName])) do if type(it) == "number" then list[#list + 1] = it end end
				local gname = plain(g.name) or "?"
				if #list > 0 then
					e.groups[#e.groups + 1] = { name = gname, standing = STANDING[gname],
						side = (diffName == "Alliance" or diffName == "Horde") and diffName or nil, items = list }
				end
			end
		end
		if #e.groups > 0 then factions[#factions + 1] = e end
	end
end
table.sort(factions, function(a, b)
	if (a.secondary or false) ~= (b.secondary or false) then return not a.secondary end
	return a.name < b.name
end)

-- the sets used
local usedSets, usedPvp = {}, {}
for _, c in ipairs(collections) do
	local into = c[1]:find("^pvp") and usedPvp or usedSets
	if c[2] then for _, g in ipairs(c[2].groups) do for _, s in ipairs(g.sets or {}) do into[s] = true end end end
end

-- writing
local out = {}
local function w(s) out[#out + 1] = s end
local function q(s) return string.format("%q", s) end
local function list(t)
	local p = {}
	for _, v in ipairs(t) do
		if type(v) == "number" then p[#p + 1] = tostring(v)
		elseif v[1] == "h" then p[#p + 1] = '{"h",' .. q(v[2]) .. '}'
		else p[#p + 1] = "{" .. v[1] .. "," .. v[2] .. "}" end
	end
	return "{" .. table.concat(p, ",") .. "}"
end
w("-- 3.2.6: our own dungeon loot (the loot window, the dungeon card). Made by tests/make_lootdata.lua: do not edit by hand.")
local ALVER = "?"
do
	local t = io.open(ADDONS .. "/AtlasLootClassic/AtlasLootClassic.toc")
	if t then ALVER = (t:read("*a"):match("## Version:%s*([^\r\n]+)") or "?"); t:close() end
end
w("-- Data from AtlasLootClassic (Forever edition, " .. ALVER .. "), GNU GPL; item and NPC facts of the game.")
w("-- ns.lootData.instances[key] = { name, area, map, inst, content, lvl = { min, from, to }, bosses = { { name, npc, d")
w("--   (display ID), lvl, rare, items = { itemID | {\"h\", header} | { itemID, cost } } } } }")
w("-- ns.lootData.drop[npcID][itemID] = percent; .sets[setID] = { itemIDs } (.pvpSets: Forever's own PvP sets, which")
w("--   re-use set IDs); .collections[key] = { name, groups = { { name, side, sets | items } } }")
w("local _, root = ...; local ns = root.tracker")
w("if not ns or ns.disabled then return end")
w("local D = {}")
w("ns.lootData = D")
w("D.instances = {")
local nB, nI = 0, 0
for _, key in ipairs(order) do
	local e = instances[key]
	local head = ("\t[%s] = { name = %s"):format(q(key), q(e.name))
	if e.area then head = head .. ", area = " .. e.area end
	if e.map then head = head .. ", map = " .. e.map end
	if e.inst then head = head .. ", inst = " .. e.inst end
	if e.content then head = head .. ", content = " .. q(e.content) end
	if e.lvl then head = head .. (", lvl = { %s }"):format(table.concat(e.lvl, ", ")) end
	w(head .. ", bosses = {")
	for _, b in ipairs(e.bosses) do
		local s = "\t\t{ name = " .. q(b.name)
		if b.npc then s = s .. ", npc = " .. b.npc end
		if b.d then s = s .. ", d = " .. b.d end
		if b.lvl then s = s .. ", lvl = " .. b.lvl end
		if b.rare then s = s .. ", rare = true" end
		if b.notBoss then s = s .. ", notBoss = true" end
		s = s .. ", items = " .. list(b.items) .. " },"
		w(s); nB = nB + 1; nI = nI + #b.items
	end
	w("\t} },")
end
w("}")
w("D.drop = {")
local npcs = {}
for k in pairs(DROP) do npcs[#npcs + 1] = k end
table.sort(npcs)
for _, n in ipairs(npcs) do
	local p, ids = {}, {}
	for id in pairs(DROP[n]) do ids[#ids + 1] = id end
	table.sort(ids)
	for _, id in ipairs(ids) do p[#p + 1] = ("[%d]=%s"):format(id, tostring(DROP[n][id])) end
	w(("\t[%d] = {%s},"):format(n, table.concat(p, ",")))
end
w("}")
local sids = {}
local function writeSets(name, used, from, alt)
	w(name .. " = {")
	local ids = {}
	for s in pairs(used) do ids[#ids + 1] = s end
	table.sort(ids)
	for _, s in ipairs(ids) do
		local d = from[s] or alt and alt[s]
		-- c: the classes that can wear it (AtlasLoot's allowableClasses: a bit per class ID, 0 or nil = every class)
		local c = tonumber(d[5]) or 0
		if d then w(("\t[%d] = { %s%s },"):format(s, c > 0 and ("c = " .. c .. ", ") or "", table.concat(d[1], ", "))); sids[#sids + 1] = s
		else io.stderr:write("no set " .. s .. "\n") end
	end
	w("}")
end
writeSets("D.sets", usedSets, SETS)
writeSets("D.pvpSets", usedPvp, PVPSETS, SETS)
w("D.collections = {")
for _, c in ipairs(collections) do
	if c[2] then
		w(("\t%s = { name = %s, groups = {"):format(c[1], q(c[2].name)))
		for _, g in ipairs(c[2].groups) do
			local s = "\t\t{ name = " .. q(g.name)
			if g.side then s = s .. ", side = " .. q(g.side) end
			if g.sets then s = s .. ", sets = { " .. table.concat(g.sets, ", ") .. " }" end
			if g.items then s = s .. ", items = " .. list(g.items) end
			w(s .. " },")
		end
		w("\t} },")
	end
end
w("}")
w("-- .factions = { { key, id (the game's faction ID), name, secondary, groups = { { name, standing (4-8), side, items } } } }")
w("D.factions = {")
for _, e in ipairs(factions) do
	w(("\t{ key = %s, id = %d, name = %s%s, groups = {"):format(q(e.key), e.id, q(e.name), e.secondary and ", secondary = true" or ""))
	for _, g in ipairs(e.groups) do
		w(("\t\t{ name = %s%s%s, items = %s },"):format(q(g.name), g.standing and (", standing = " .. g.standing) or "",
			g.side and (", side = " .. q(g.side)) or "", list(g.items)))
	end
	w("\t} },")
end
w("}")
local f = assert(io.open(OUT .. "/Tracker/LootData.lua", "wb"))
f:write(table.concat(out, "\r\n") .. "\r\n")
f:close()
print(("instances %d, bosses %d, items %d, drop npcs %d, sets %d, factions %d"):format(#order, nB, nI, #npcs, #sids, #factions))
