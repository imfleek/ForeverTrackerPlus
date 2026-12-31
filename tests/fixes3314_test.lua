-- 3.3.14 (user: "Fix them all"): every dungeon and raid can be cleared (what counts can be marked dead), Umbrinoth's NPC
-- ID, the counts of the class and profession quests, and watch changes the game's hidden tracker does not hear.
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c and true or false end
local function read(p) local f = assert(io.open(dir .. "/" .. p, "rb")); local s = f:read("a"):gsub("\r\n", "\n"); f:close(); return s end
local function none() return setmetatable({}, { __index = function() return function() end end }) end

-- 1. the clear
local here
local db = { stratAsk = false }
local ns = { api = {}, onLogin = {}, db = db }
local api = ns.api
local frames, now = {}, 50
local env = setmetatable({ C_Timer = { After = function() end, NewTicker = function() end }, GetTime = function() return now end,
	time = function() return 100000 + now end, InCombatLockdown = function() return false end, GetMoney = function() return 0 end,
	CreateFrame = function()
		local f = none(); f.scripts = {}; f.SetScript = function(s, k, fn) s.scripts[k] = fn end
		frames[#frames + 1] = f
		return f
	end, DEFAULT_CHAT_FRAME = { AddMessage = function() end }, geterrorhandler = function() return error end,
	GetInstanceInfo = function() return "X", "party", 1, "", 5, 0, false, 999 end, UnitFactionGroup = function() return "Horde" end,
	UnitClass = function() return "Mage", "MAGE", 8 end }, { __index = _G })
env.strsplit = function(sep, s)
	local out = {}
	for part in (s .. sep):gmatch("(.-)%" .. sep) do out[#out + 1] = part end
	return table.unpack(out)
end
env._G = env
for _, f in ipairs({ "LootData", "LootForever", "BossNotes", "LootCore" }) do
	assert(loadfile(dir .. "/Tracker/" .. f .. ".lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
end
api.dungeonInstance = function() return "party", "X", 999 end
api.playerKey = function() return "Me" end
api.lootHere = function() return here, ns.lootData.instances[here] end
assert(loadfile(dir .. "/Tracker/DungeonPlus.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
local D = ns.lootData
local fight = {}
for _, f in pairs(D.encounters) do
	fight[f[1]] = true
	for _, n in ipairs(f.also or {}) do fight[n] = true end
end
local bad, empty, seen = {}, {}, 0
for key in pairs(D.instances) do
	here = key
	local n = 0
	for _, b in ipairs(api.dungeonBossList()) do
		if api.bossCounts(b) and not api.dungeonIsTrash(b) then
			n, seen = n + 1, seen + 1
			if not b.npc and not fight[b.name] then bad[#bad + 1] = key .. ": " .. b.name end
		end
	end
	if n == 0 then empty[#empty + 1] = key end
end
table.sort(bad); table.sort(empty)
check(("every boss that counts can be marked dead (%d bosses)"):format(seen), seen > 200 and #bad == 0)
if #bad > 0 then print("  " .. table.concat(bad, "; ")) end
check("no dungeon or raid is left with no boss", #empty == 0)
if #empty > 0 then print("  " .. table.concat(empty, "; ")) end
local function entry(key, name) for _, b in ipairs(D.instances[key].bosses) do if b.name == name then return b end end end
check("chests, the arena bosses and a vendor are not needed", not api.bossCounts(entry("BlackrockDepths", "Dark Coffer"))
	and not api.bossCounts(entry("BlackrockDepths", "Gorosh the Dervish")) and not api.bossCounts(entry("DireMaulNorth", "Tribute"))
	and entry("DireMaulWest", "Shen'dralar Provisioner").notBoss == true)
check("the real bosses still count", api.bossCounts(entry("BlackrockDepths", "Emperor Dagran Thaurissan")) and api.bossCounts(entry("MoltenCore", "Ragnaros"))
	and not entry("MoltenCore", "Ragnaros").notBoss and entry("MoltenCore", "Tier 1 Sets").notBoss == true)

-- a whole run: Whitemane's fight also marks Mograine, also when her own death came first
for _, fn in ipairs(ns.onLogin) do fn() end
here = "ScarletMonasteryCathedral"
local onEvent
for _, f in ipairs(frames) do if f.scripts.OnEvent then onEvent = f.scripts.OnEvent end end
local run = api.dungeonRunInfo and api.dungeonRunInfo()
check("a run is on", run ~= nil)
if run then
	for _, b in ipairs(api.dungeonBossList()) do
		if api.bossCounts(b) and not api.dungeonIsTrash(b) and b.name ~= "Scarlet Commander Mograine" and b.name ~= "High Inquisitor Whitemane" then
			now = now + 5
			api.dungeonOnUnitDied("Creature-0-1-2-3-" .. b.npc .. "-0000AB")
		end
	end
	api.dungeonOnUnitDied("Creature-0-1-2-3-3977-0000AB")
	check("Mograine is still missing: not cleared", not run.cleared)
	onEvent(nil, "ENCOUNTER_END", 450, "High Inquisitor Whitemane", 1, 5, 1)
	check("her fight ends: Mograine counts too, the run is cleared", api.dungeonRunKilled("Scarlet Commander Mograine") and run.cleared == true)
end

-- 2. Umbrinoth
here = "BarrowDeepsRaid"
local u = api.lootBossByNpc(259913)
check("Umbrinoth is found by his NPC ID", u and u.name == "Umbrinoth")

-- 3. the quest counts
do
	local done, on, ready = {}, true, false
	local quests = { [1] = { requiredClasses = 128, nextQuestInChain = 2 }, [2] = { requiredClasses = 128 }, [3] = { requiredClasses = 128 },
		[4] = { requiredClasses = 1 }, [5] = { requiredSkill = { 164, 50 } }, [6] = { requiredSkill = { 164, 90 } }, [7] = { requiredSkill = { 197, 1 } } }
	local cns = { api = {}, onLogin = {}, db = {} }
	local c = cns.api
	local e = setmetatable({ bit = { band = function(a, b) return a & math.floor(b) end }, CreateFrame = none, C_Timer = { After = function() end },
		UnitClass = function() return "Mage", "MAGE", 8 end, UnitFactionGroup = function() return "Horde" end, C_QuestLog = {},
		C_SkillInfo = { GetSkillLineInfoByID = function(id) return id == 164 and { rank = 60 } or nil end } }, { __index = _G })
	e._G = e
	c.questieOn = function() return on end
	c.questieGet = function(_, id, f) return quests[id] and quests[id][f] end
	c.guideQuestDone = function(id) return done[id] or false end
	c.guideProfessions = { [164] = "Blacksmithing", [197] = "Tailoring" }
	c.questieScan = function(_, keep)
		if not ready then return nil end
		local l = {}
		for id = 1, 7 do if keep(id, function(_, q, f) return quests[q][f] end) then l[#l + 1] = id end end
		return l
	end
	assert(loadfile(dir .. "/Tracker/Chains.lua", "t", e))("ForeverTrackerPlus", { tracker = cns })
	for _, fn in ipairs(cns.onLogin) do pcall(fn) end
	check("quest counts: not known while Questie is still read", c.chainsClassCount() == nil and c.chainsProfCount() == nil)
	ready = true
	local a, b = c.chainsClassCount()
	check("class quests: 0 of 2 (a chain is one)", a == 0 and b == 2)
	done[1] = true
	check("half a chain is not done", c.chainsClassCount() == 0)
	done[2], done[5] = true, true
	a, b = c.chainsClassCount()
	check("class quests: 1 of 2", a == 1 and b == 2)
	a, b = c.chainsProfCount()
	check("profession quests: 1 of 2, only the professions you know", a == 1 and b == 2)
	on = false
	check("no Questie: no count", c.chainsClassCount() == nil and c.chainsProfCount() == nil)
end

-- 4. the game's hidden tracker does not hear our watch changes (the event comes inside the call)
do
	local src = read("Tracker/Own/Frame.lua")
	local body = assert(src:match('(local WATCH_EVENT = .-\nend)\nlocal function startHiding'))
	local function module(events)
		return { ev = events, heard = 0, IsEventRegistered = function(s, x) return s.ev[x] == true end,
			UnregisterEvent = function(s, x) s.ev[x] = nil end, RegisterEvent = function(s, x) s.ev[x] = true end }
	end
	local W = "QUEST_WATCH_LIST_CHANGED"
	local q, s = module({ [W] = true, QUEST_LOG_UPDATE = true }), module({ SCENARIO_UPDATE = true })
	local mods = { q, s }
	local function add(x) for _, m in ipairs(mods) do if m.ev[W] then m.heard = m.heard + 1 end end return x end
	local t = { api = {}, pcall = pcall, error = error, ipairs = ipairs, eachModule = function(fn) for _, m in ipairs(mods) do fn(m) end end }
	t.muted = true
	assert(load(body, "quiet", "t", t))()
	check("hidden: our change is made, the hidden tracker does not hear it", t.api.quietWatch(add, 7) == 7 and q.heard == 0)
	check("after it: it hears the event again, the others were left alone", q.ev[W] and q.ev.QUEST_LOG_UPDATE and not s.ev[W])
	local ok = pcall(t.api.quietWatch, function() error("x") end)
	check("an error in between: told, and it still hears the event again", not ok and q.ev[W])
	t.muted = false
	t.api.quietWatch(add, 1)
	check("the game's own tracker is shown: it hears the change", q.heard == 1)
	local loose = {}
	for _, f in ipairs({ "Tracker/Track.lua", "Tracker/ZoneFilter.lua", "Tracker/QuestClicks.lua", "Tracker/Own/Rows.lua" }) do
		for line in read(f):gmatch("[^\n]+") do
			if line:find("[AR]%a+QuestWatch%s*[%(,]") and not line:find("quiet", 1, true) and not line:find("^%s*%-%-") then loose[#loose + 1] = f .. ": " .. line end
		end
	end
	check("no watch change goes past it", #loose == 0 and read("Tracker/ZoneSort.lua"):find("pcall(api.quietWatch or pcall, function()", 1, true)
		and read("Objectives/features/QuestFocus.lua"):find("api.quietWatch(changeWatches, wanted)", 1, true))
	if #loose > 0 then print(table.concat(loose, "\n")) end
end
print(pass and "PASS" or "FAILED")
if not pass then os.exit(1) end
