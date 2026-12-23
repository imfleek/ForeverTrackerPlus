-- 3.3.4: the bugs found in the review of 21 December: "Stop tracking" in "Track all quests", clicks in a fight, the grey
-- range, dead ends with an item not loaded yet, free talent points
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and (c and true or false) end
local combat, said, watched, log, handlers, opened, unwatched = false, {}, {}, { 11, 22, 33 }, {}, nil, 0
local function frame()
	return setmetatable({}, { __index = function(_, k)
		if k == "SetScript" then return function(_, _, fn) handlers[#handlers + 1] = fn end end
		return function() end
	end })
end
local ns = { api = {}, onLogin = {}, db = { trackMode = "all" } }
local api = ns.api
local now, trivial, map = 100, 4, false
local env = setmetatable({
	CreateFrame = frame, GetTime = function() return now end, InCombatLockdown = function() return combat end,
	geterrorhandler = function() return error end, issecretvalue = function() return false end,
	GetCVar = function() return "1" end, SetCVar = function() end, UnitLevel = function() return 20 end,
	C_Timer = { After = function(_, fn) fn() end },
	DEFAULT_CHAT_FRAME = { AddMessage = function(_, t) said[#said + 1] = t end },
	WorldMapFrame = { IsShown = function() return map end },
	QuestMapFrame_OpenToQuestDetails = function(id) opened = id end,
	C_QuestLog = {
		GetNumQuestLogEntries = function() return #log end, GetInfo = function(i) return { questID = log[i], level = 15 } end,
		GetNumQuestWatches = function() local n = 0 for _ in pairs(watched) do n = n + 1 end return n end,
		GetQuestWatchType = function(id) return watched[id] and 1 or nil end,
		AddQuestWatch = function(id) watched[id] = true end,
		RemoveQuestWatch = function(id) watched[id] = nil; unwatched = unwatched + 1 end,
		GetTitleForQuestID = function(id) return "Quest " .. id end, GetTrivialRange = function() return trivial end,
		GetLogIndexForQuestID = function() return 1 end,
	},
}, { __index = _G })
env._G = env
local root = { tracker = ns }
local function load(f) return assert(loadfile(dir .. "/Tracker/" .. f, "t", env))("ForeverTrackerPlus", root) end

local who = "Me"
api.playerKey = function() return who end
load("Track.lua")
for _, fn in ipairs(ns.onLogin) do fn() end
local fire = handlers[#handlers]
fire(nil, "QUEST_LOG_UPDATE")
check("track all: every quest watched", watched[11] and watched[22] and watched[33])
api.untrackQuest(22)
fire(nil, "QUEST_LOG_UPDATE")
check("stop tracking: it stays off", not watched[22] and api.questHidden(22) and watched[11])
fire(nil, "QUEST_WATCH_LIST_CHANGED", 22, false)
check("the game's own untrack event does not bring it back", api.questHidden(22))
who = "Alt"; check("another character has its own list", not api.questHidden(22)); who = "Me"
watched[22] = true
fire(nil, "QUEST_WATCH_LIST_CHANGED", 22, true)
check("tracked again in the quest log: it is back", not api.questHidden(22))
api.untrackQuest(33); fire(nil, "QUEST_ACCEPTED", 33)
check("taken anew: it is back", not api.questHidden(33) and watched[33])
ns.db.zoneSort, ns.db.expandCurrentZone = true, true
api.inCurrentZone = function(id) return id == 11 end
watched = {}
fire(nil, "QUEST_LOG_UPDATE")
check("only the current zone: the other zones are not added", watched[11] and not watched[22] and not watched[33])
ns.db.zoneSort = false
ns.db.trackMode = "manual"; api.untrackQuest(11)
check("manual: only the watch goes", not watched[11] and not api.questHidden(11))

load("QuestClicks.lua")
api.questClick({ questID = 11 }, "LeftButton")
check("click: the quest log opens", opened == 11)
combat, opened, said = true, nil, {}
api.questClick({ questID = 11 }, "LeftButton"); api.questClick({ questID = 11 }, "LeftButton")
check("in a fight: not opened, said once", opened == nil and #said == 1)
map = true; api.questClick({ questID = 11 }, "LeftButton")
check("in a fight with the map open: it opens", opened == 11)
combat = false

-- the grey range (Core.lua api.greyRange) and dead ends
do
	local src = io.open(dir .. "/Tracker/Core.lua"):read("a"):gsub("\r\n", "\n")
	local a = src:find("function ns.api.greyRange", 1, true)
	assert(_G.load("local ns = ...\n" .. src:sub(a, (select(2, src:find("\nend\n", a, true)))), "grey", "t", env))(ns)
end
check("grey range from the game", api.greyRange() == 4)
-- a page's Defaults (Core.lua isUnlisted, resetDefaults)
do
	local src = io.open(dir .. "/Tracker/Core.lua"):read("a"):gsub("\r\n", "\n")
	local a = src:find("function ns.api.isUnlisted", 1, true)
	local b = src:find("function ns.api.resetDefaults", a, true)
	local text = src:sub(a, (select(2, src:find("\nend\n", b, true))))
	local n2 = { api = { applyGuideScale = function() end, applyLayout = function() end } }
	n2.api.notASetting = function(k) return k == "flightFix32" end
	local db = { scale = 2, bagMarks = false, autoAccept = true, lootHistory = { 1 }, flightFix32 = true, other = false }
	assert(_G.load("local ns, db, DEFAULTS, say = ...\nlocal function copyDefault(v) return v end\nlocal homePosition = copyDefault\n" .. text,
		"reset", "t", env))(n2, db, { scale = 1, height = 500 }, function() end)
	local done = n2.api.resetDefaults({ scale = true, bagMarks = true, autoAccept = true, lootHistory = true, flightFix32 = true }, "x")
	check("Defaults: the settings with no saved default too", done and db.scale == 1 and db.bagMarks == nil and db.autoAccept == nil)
	check("Defaults: collected data and other pages stay", db.lootHistory and db.flightFix32 and db.other == false and db.height == nil)
end
load("DeadEnd.lua")
check("level 15 at 20: grey with a range of 4", api.deadEndIsGrey(15) == true and api.deadEndIsGrey(16) == false)
api.questieOn = function() return true end
api.questieGet = function() return nil end
api.questieNextQuests = function() return {} end
local links, missing = {}, true
api.questRewardLinks = function() return links, missing end
check("its item is not loaded yet: no dead end", api.deadEndReason(11) == nil)
missing = false
check("no reward at all: a dead end", api.deadEndReason(11) ~= nil)
load("Reminders.lua")
api.talentUnspent = function() return 3 end
check("free talent points from the talent tree", api.unspentTalents() == 3)
print(pass and "PASS" or "FAILED")
