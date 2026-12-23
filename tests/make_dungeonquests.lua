-- Makes Tracker/DungeonQuestData.lua (3.2.6): ForeverDungeonJournal's dungeon quests (used with permission), for the
-- loot journal's Quests page and the dungeon card's warnings when Questie or ForeverDungeonJournal is not loaded.
-- Run from tests/: texlua make_dungeonquests.lua <AddOns folder> ..
local ADDONS, OUT = arg[1], arg[2] or ".."
assert(ADDONS, "usage: texlua make_dungeonquests.lua <AddOns folder> [repo]")
local DIR = ADDONS .. "/ForeverDungeonJournal/"
-- tables that make themselves: FDJ.X[1] = ... works for any X
local function auto()
	-- (a number key reads nil, so a loop over it ends)
	return setmetatable({}, { __index = function(t, k)
		if type(k) == "number" then return nil end
		local v = auto(); rawset(t, k, v); return v
	end })
end
local FDJ = auto()
local any
any = setmetatable({}, { __index = function() return any end, __call = function() return any end,
	__concat = function(a, b) return (type(a) == "string" and a or "") .. (type(b) == "string" and b or "") end })
local env = setmetatable({}, { __index = function(_, k) if _G[k] ~= nil then return _G[k] end return any end })
env.ForeverDungeonJournal_NS = FDJ
local toc = assert(io.open(DIR .. "ForeverDungeonJournal.toc")):read("a")
for line in toc:gmatch("[^\r\n]+") do
	line = line:gsub("\\", "/")
	local want = { ["Data/Dungeons.lua"] = true, ["Data/QuestChains.lua"] = true, ["Data/QuestRewards.lua"] = true,
		["Data/QuestUpdates.lua"] = true }
	if want[line] then
		local f = assert(loadfile(DIR .. line, "t", env))
		local ok, err = pcall(f, "ForeverDungeonJournal", FDJ)
		if not ok then io.stderr:write("skipped ", line, ": ", tostring(err), "\n") end
	end
end
-- our dungeons: name -> area (zone ID)
local ours = { api = {}, onLogin = {} }
assert(loadfile(OUT .. "/Tracker/LootData.lua", "t", setmetatable({}, { __index = _G })))("ForeverTrackerPlus", { tracker = ours })
local function norm(s) return (s:lower():gsub("^the ", ""):gsub("[^%w]", "")) end
-- our dungeons: name -> our key (Onyxia's Lair: the classic one)
local areaOf = {}
for key, e in pairs(ours.lootData.instances) do
	if key ~= "OnyxiasLairNew" then areaOf[norm(e.name)] = key end
end
local ALIAS = { [norm("Stratholme: Undead")] = "Stratholme", [norm("Stratholme: Living")] = "Stratholme",
	[norm("Onyxia Attunement")] = "Onyxia's Lair", [norm("Sunken Temple")] = "The Temple of Atal'Hakkar",
	[norm("Mallet of Zul'Farrak")] = "Zul'Farrak" }
local function str(s) return type(s) == "string" and s ~= "" and s or nil end
local SKIP = { ["optional, not required"] = true }
local Q, byArea, missing = {}, {}, {}
local function addQuest(q, area)
	local id = tonumber(q.id)
	if not id then return end
	local e = Q[id] or {}
	Q[id] = e
	e.n = e.n or str(q.name)
	e.l = e.l or tonumber(q.level)
	e.r = e.r or tonumber(q.requires)
	e.f = e.f or (q.faction ~= "Both" and str(q.faction)) or nil
	e.p = e.p or str(q.pickup)
	e.t = e.t or str(q.turnin)
	e.o = e.o or str(q.objective)
	local w = str(q.warning)
	if w and not SKIP[w:lower()] then e.w = e.w or w end
	-- (23 Dec: by hand, the hidden quest Ever After)
	if e.n == "Ever After" then e.w = "Go to him first: he leaves 5 minutes after the first of your group goes in. On the bridge north over the lava, just east of the Ring of Law, step on the left railing by the small brazier. Jump to the platform on the wall, follow it to the corner and drop to the ledge. There is no way back." end
	e.x = e.x or rawget(FDJ.FOREVER_QUEST_XP_FALLBACK, id) or tonumber(q.liveXPFallback)
	e.s = e.s or (q.startsInDungeon and true) or nil
	if area then
		byArea[area] = byArea[area] or {}
		local seen = false
		for _, x in ipairs(byArea[area]) do if x == id then seen = true end end
		if not seen then table.insert(byArea[area], id) end
	end
end
-- (21 Dec: by name, so the order is the same each time: the first dungeon's text of a quest wins)
local names = {}
for name in pairs(rawget(FDJ, "DB") or {}) do names[#names + 1] = name end
table.sort(names, function(a, b) return tostring(a) < tostring(b) end)
for _, name in ipairs(names) do
	local d = FDJ.DB[name]
	local area = areaOf[norm(name)] or (ALIAS[norm(name)] and areaOf[norm(ALIAS[norm(name)])])
	if not area then missing[#missing + 1] = name end
	for _, q in ipairs(type(d) == "table" and type(d.quests) == "table" and d.quests or {}) do
		if type(q) == "table" then addQuest(q, area) end
	end
end
-- the steps before each quest (its chain), and their details
local chains = {}
local chainIds = {}
for id in pairs(rawget(FDJ, "QUEST_PREREQ_CHAINS") or {}) do chainIds[#chainIds + 1] = id end
table.sort(chainIds, function(a, b) return tostring(a) < tostring(b) end)
for _, id in ipairs(chainIds) do
	local steps = FDJ.QUEST_PREREQ_CHAINS[id]
	if type(id) == "number" and Q[id] and type(steps) == "table" then
		local c = {}
		for _, s in ipairs(steps) do
			local sid = type(s) == "table" and tonumber(s.id)
			if sid then
				c[#c + 1] = sid
				local det = rawget(FDJ.QUEST_PREREQ_DETAILS, sid)
				addQuest(setmetatable({ id = sid, name = s.name, startsInDungeon = s.startsInDungeon },
					{ __index = type(det) == "table" and det or nil }))
			end
		end
		if #c > 0 then chains[id] = c end
	end
end
-- 3.2.6 (user: "1 & 2"): QuestieDB's quest XP and levels measured in WoW Forever (support/Forever/QuestXP/
-- xpDB-traces.lua, players' traces) win: they fill the XP we lack and fix a wrong level or XP
local traced, fixed = 0, 0
local tf = io.open(ADDONS .. "/QuestieDB/support/Forever/QuestXP/xpDB-traces.lua", "rb")
if tf then
	for id, lvl, xp in tf:read("a"):gmatch("QuestXP%.db%[(%d+)%] = {(%d+), (%d+)}") do
		local e = Q[tonumber(id)]
		lvl, xp = tonumber(lvl), tonumber(xp)
		if e then
			if not e.x then traced = traced + 1 elseif e.x ~= xp or (lvl > 0 and e.l ~= lvl) then fixed = fixed + 1 end
			e.x = xp
			if lvl > 0 then e.l = lvl end
		end
	end
	tf:close()
end
print(("QuestieDB traces: %d XP filled, %d fixed"):format(traced, fixed))
local function q(s) return ("%q"):format(s) end
local out = {}
out[#out + 1] = "-- 3.2.6: dungeon quests of WoW Forever, ForeverDungeonJournal's (used with permission). Made by"
out[#out + 1] = "-- tests/make_dungeonquests.lua: do not edit by hand. ns.dungeonQuestData.byInst[our instance key] = { quest IDs };"
out[#out + 1] = "-- .q[id] = { n = name, l = level, r = needs level, f = faction (one only), p = where it starts, t = where it ends,"
out[#out + 1] = "-- o = objective, w = warning, x = XP, s = starts in the dungeon }; .chains[id] = { the steps before it }"
out[#out + 1] = "local _, root = ...; local ns = root.tracker"
out[#out + 1] = "ns.dungeonQuestData = { byInst = {"
local areas = {}
for a in pairs(byArea) do areas[#areas + 1] = a end
table.sort(areas)
for _, a in ipairs(areas) do out[#out + 1] = ("\t[%q] = { %s },"):format(a, table.concat(byArea[a], ", ")) end
out[#out + 1] = "}, chains = {"
local cids = {}
for id in pairs(chains) do cids[#cids + 1] = id end
table.sort(cids)
for _, id in ipairs(cids) do out[#out + 1] = ("\t[%d] = { %s },"):format(id, table.concat(chains[id], ", ")) end
out[#out + 1] = "}, q = {"
local ids = {}
for id in pairs(Q) do ids[#ids + 1] = id end
table.sort(ids)
for _, id in ipairs(ids) do
	local e, parts = Q[id], {}
	for _, k in ipairs({ "n", "l", "r", "f", "p", "t", "o", "w", "x", "s" }) do
		local v = e[k]
		if v ~= nil then parts[#parts + 1] = k .. " = " .. (type(v) == "string" and q(v) or tostring(v)) end
	end
	out[#out + 1] = ("\t[%d] = { %s },"):format(id, table.concat(parts, ", "))
end
out[#out + 1] = "} }"
local f = assert(io.open(OUT .. "/Tracker/DungeonQuestData.lua", "wb"))
f:write(table.concat(out, "\n"), "\n"); f:close()
print(("areas %d, quests %d, chains %d; not ours: %s"):format(#areas, #ids, #cids, table.concat(missing, ", ")))
