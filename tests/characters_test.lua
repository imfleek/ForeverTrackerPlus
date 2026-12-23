-- 3.3.4: all your characters (Tracker/Characters.lua): the book, lockouts, crafters, the Legacy plan, the race
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c and true or false end
local clock, wall, said, timers = 100, 1000000, {}, {}
local ns = { api = {}, onLogin = {}, db = {} }
local api = ns.api
api.playerKey = function() return "Ana Reed-Realm" end
api.guideProfessions = { [197] = "Tailoring", [164] = "Blacksmithing" }
api.addSlash = function() end
api.runPlace = function(r) return r.name == "Molten Core" and "MoltenCore" or nil end
local xp = 5000
local env = setmetatable({ time = function() return wall end, date = function() return "Tue 12:00" end, GetTime = function() return clock end,
	UnitClass = function() return "Mage", "MAGE" end, UnitLevel = function() return 23 end, UnitXP = function() return xp end, UnitXPMax = function() return 10000 end,
	GetNumSavedInstances = function() return 2 end,
	GetSavedInstanceInfo = function(i) if i == 1 then return "Molten Core", 1, 7200, 9, true, false, 0, true, 40, "40 Player", 10, 3 end return "Old", 2, 0, 1, false end,
	C_SkillInfo = { GetSkillLineInfoByID = function(id) return id == 197 and { rank = 120, maxRank = 150 } or { rank = 0 } end },
	C_Traits = { GetConfigIDByTreeID = function(t) if t == 1188 then return 7 end end, GetTreeCurrencyInfo = function() return { { traitCurrencyID = 4225, quantity = 3, spent = 12 } } end,
		GetTraitCurrencyForAchievement = function(_, id) return ({ [1] = 1, [2] = 1, [3] = 5, [4] = 2, [6] = 9 })[id] or 0 end },
	C_Timer = { After = function(_, f) timers[#timers + 1] = f end }, DEFAULT_CHAT_FRAME = { AddMessage = function(_, t) said[#said + 1] = t end },
	CreateFrame = function() return setmetatable({}, { __index = function() return function() end end }) end }, { __index = _G })
env._G = env
assert(loadfile(dir .. "/Tracker/Characters.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
for _, fn in ipairs(ns.onLogin) do fn() end
api.charRecord()
local e = ns.db.charBook["Ana Reed-Realm"]
check("the book: name, class, level, professions, Legacy points", e.name == "Ana Reed" and e.class == "MAGE" and e.level == 23 and e.profs[197].rank == 120
	and not e.profs[164] and e.legacy.free == 3 and e.legacy.spent == 12)
check("the book: only a real lock, with its end", #e.locks == 1 and e.locks[1].ends == wall + 7200 and e.locks[1].note == "3 of 10 bosses")
ns.db.charBook["Bob Hill-Realm"] = { name = "Bob Hill", class = "DRUID", level = 60, at = 5, locks = { { name = "Onyxia's Lair", ends = wall - 5 } }, profs = { [164] = { rank = 300, max = 300 } } }
local rows = api.charLockRows()
check("lockouts: this character first, a lock that ended is gone", rows[1].head == "Ana Reed, level 23 (you)" and rows[2].title == "Molten Core" and rows[2].place == "MoltenCore"
	and rows[2].right == "2 h 0 min" and rows[3].head == "No locks" and rows[4].title == "Bob Hill" and #rows == 4)

ns.db.goldRecipes = { ["Bob Hill-Realm"] = { [164] = { name = "Blacksmithing", list = { [1] = { o = 500 }, [2] = { o = 500 } } } },
	["Ana Reed-Realm"] = { [197] = { name = "Tailoring", list = { [3] = { o = 501 } } } } }
local lines = {}
local tip = { AddLine = function(_, t) lines[#lines + 1] = t end }
api.crafterTipLines(tip, 500); api.crafterTipLines(tip, 501); api.crafterTipLines(tip, 502)
check("crafters: who can make it, each one once", #lines == 2 and lines[1]:find("Bob Hill (Blacksmithing)", 1, true) and not lines[1]:find(",", 1, true) and lines[2]:find("you (Tailoring)", 1, true))
ns.db.crafterTooltip = false; api.crafterTipLines(tip, 500); check("crafters: switched off", #lines == 2)
rows = api.charCraftRows()
check("crafters: the list", rows[2].title == "Tailoring" and rows[2].right == "120 / 150" and rows[2].sub == "1 recipe known" and rows[4].title == "Blacksmithing")

local function a(id, have, need, o) local t = { id = id, name = "C" .. id, have = have, need = need, needs = {}, blocked = {}, category = "Cat" }
	for k, v in pairs(o or {}) do t[k] = v end return t end
api.guideLegacyData = function() return { categories = { { list = { a(1, 0, 4), a(2, 3, 4), a(3, 0, 1, { needs = { "Blacksmithing" }, needIDs = { 164 } }),
	a(4, 0, 1, { otherClass = true, classTokens = { DRUID = true }, blocked = { "For another class: Druid" } }),
	a(5, 0, 1, { otherClass = true, classTokens = { ROGUE = true }, blocked = { "x" } }), a(6, 1, 1, { done = true }) } } } } end
local plan, by = api.legacyPlan(), {}
for _, x in ipairs(plan) do by[x.a.id] = x end
check("Legacy: the most points for the least work first", by[2].score > by[1].score and not by[6])
check("Legacy: another character that has the profession or the class", by[3].who.key == "Bob Hill-Realm" and by[4].who.key == "Bob Hill-Realm" and not by[5] and not by[1].who)
rows = api.charLegacyRows()
check("Legacy: the list", rows[1].head == "Legacy points" and rows[2].right == "3 to spend" and rows[3].head == "Next for this character" and rows[4].title == "C2"
	and rows[6].head == "Better on another character")

check("race: nothing counted: no error", #api.ghostRace() == 0)
ns.db.statsRuns = { ["Ana Reed-Realm"] = { reached = { [23] = 36000 }, played = 39000, updated = wall - 600 },
	["Bob Hill-Realm"] = { class = "DRUID", reached = { [23] = 38000, [24] = 44000 } }, ["Low-Realm"] = { reached = { [5] = 10 } },
	["Ana Reed-Realm (previous)"] = { reached = { [23] = 30000, [24] = 34000 } } }
local list = api.ghostRace()
check("race: in the middle of the level", #list == 2 and list[1].name == "Bob Hill" and list[1].diff == 39600 - 41000 and list[2].name == "Ana Reed (before)" and list[2].diff == 7600)
api.ghostLevelLine()
check("race: the line at a new level", #said == 1 and said[1]:find("level 23, 33 min ahead of Bob Hill", 1, true))
ns.db.ghostLine = false; api.ghostLevelLine(); check("race: switched off", #said == 1)
rows = api.charRaceRows(); check("race: the list", rows[1].title == "23 min ahead of Bob Hill" and rows[2].title == "2 h 6 min behind Ana Reed (before)")
print(pass and "ALL OK" or "SOME FAILED")
if not pass then os.exit(1) end
