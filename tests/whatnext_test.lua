-- 3.3.4: what to do next (Tracker/WhatNext.lua) in its window (Tracker/ListWindow.lua): the ranked dungeons, the bring
-- list, the star on a quest with your best item, the next quest after a hand-in
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c and true or false end
local all = {}
local function obj(kind, parent)
	local o = { kind = kind, parent = parent, shown = true, scripts = {} }
	all[#all + 1] = o
	local m = {}
	function m:SetText(t) self.text = t end
	function m:Show() local was = self.shown; self.shown = true; if not was and self.scripts.OnShow then self.scripts.OnShow(self) end end
	function m:Hide() self.shown = false end
	function m:SetShown(v) if v then self:Show() else self:Hide() end end
	function m:IsShown() return self.shown end
	function m:SetScript(n, fn) self.scripts[n] = fn end
	function m:CreateTexture() return obj("texture", self) end
	function m:CreateFontString() return obj("text", self) end
	function m:GetWidth() return 36 end
	return setmetatable(o, { __index = function(_, k) return m[k] or function() end end })
end
local function shows(t)
	for _, f in ipairs(all) do
		if f.kind == "text" and type(f.text) == "string" and f.text:find(t, 1, true) then
			local p, ok = f, true
			while p do if rawget(p, "shown") == false then ok = false end; p = rawget(p, "parent") end
			if ok then return true end
		end
	end
	return false
end
local timers, now, level, laid, combat = {}, 100, 22, 0, false
local function run(n) for _ = 1, n or 40 do local t = timers; timers = {}; if #t == 0 then break end; for _, f in ipairs(t) do f() end end end
local col = setmetatable({}, { __index = function() return { 0.5, 0.5, 0.5 } end })
local ns = { api = {}, onLogin = {}, db = {} }
local api = ns.api
ns.lootData = { instances = {
	Deadmines = { name = "The Deadmines", inst = 36, content = "Dungeons", lvl = { 10, 17, 26 }, bosses = {} },
	Shadowfang = { name = "Shadowfang Keep", inst = 33, content = "Dungeons", lvl = { 10, 20, 30 }, bosses = {} },
	Ragefire = { name = "Ragefire Chasm", inst = 389, content = "Dungeons", lvl = { 8, 13, 22 }, bosses = {} },
	Uldaman = { name = "Uldaman", inst = 70, content = "Dungeons", lvl = { 30, 41, 51 }, bosses = {} },
	MoltenCore = { name = "Molten Core", inst = 409, content = "40 Raids", lvl = { 1, 1, 60 }, bosses = {} } } }
api.levelCapital = { Ragefire = "h" }
api.lootGearSheet = function() return { dungeons = { { key = "Shadowfang", count = 3, list = { { "Head", "level", 501, nil, nil, "head", "Arugal" } } } } } end
api.dungeonPartyQuests = function(n) return n == "The Deadmines" and { { id = 1 } } or {} end
api.dungeonOurQuestChains = function(k) return k == "Deadmines" and { { 1 }, { 2, 3 }, { 4 } } or nil end
api.levelingBig, api.runPlace = tostring, function(r) return r.place end
api.savedLockout = function() return nil end
api.addSlash = function(w, _, fn) ns[w] = fn end
api.applyLayout = function() laid = laid + 1 end
api.themeKit = { C = col, text = function(p) return p:CreateFontString() end, makeButton = function(p, label, _, fn) local b = obj("Button", p); b.label, b.click = label, fn; return b end }
api.trail = { C = col, icon = function(p) local i = obj("Frame", p); i.pic, i.ring = obj("texture", i), obj("texture", i); return i end }
api.tools = { window = function() local f = obj("Frame"); f.shown = false; f.top = 42; return f end }
local log, done = { [1] = true, [3] = true }, { [4] = true }
local counts, bank = { [10] = 2, [11] = 5 }, { [10] = 3 }
local env = setmetatable({ CreateFrame = function(k, _, p) return obj(k, p) end, GameTooltip = obj("tip"), InCombatLockdown = function() return combat end,
	UnitLevel = function() return level end, UnitFactionGroup = function() return "Alliance" end, GetTime = function() return now end,
	C_Timer = { After = function(_, f) timers[#timers + 1] = f end },
	C_QuestLog = { GetLogIndexForQuestID = function(id) return log[id] and 1 or nil end, IsQuestFlaggedCompleted = function(id) return done[id] == true end },
	C_Item = { GetItemCount = function(id, b) return (counts[id] or 0) + (b and bank[id] or 0) end, GetItemInfo = function(id) return "Thing" .. id end,
		GetItemInfoInstant = function(id) return id, "", "", "", 1, id == 12 and 12 or 7 end, GetItemIconByID = function() return 1 end } }, { __index = _G })
env._G = env
local objectives = {}
for _, f in ipairs({ "ListWindow", "WhatNext" }) do assert(loadfile(dir .. "/Tracker/" .. f .. ".lua", "t", env))("ForeverTrackerPlus", { tracker = ns, objectives = objectives }) end
ns.db.dungeonRuns = { { place = "Deadmines", xp = 20000, dur = 3600 } }

local d = api.nextDungeons()
check("dungeons for your level and side, no raid", #d == 2)
check("three upgrades beat two quests", d[1].key == "Shadowfang" and d[1].gear == 3 and d[2].key == "Deadmines")
check("quests: yours once, a finished one not", d[2].quests == 2 and d[2].open == 0 and d[2].rate == 20000)
api.savedLockout = function(n) return n == "Shadowfang Keep" and { reset = 60 } or nil end
d = api.nextDungeons()
check("a locked dungeon stands last", d[1].key == "Deadmines" and d[2].lock ~= nil)
for _, fn in ipairs(ns.onLogin) do fn() end
ns.next()
check("the window: ranked, with the reasons", shows("1.  The Deadmines") and shows("2 quests in the log") and shows("3 upgrades") and shows("level 17-26"))

check("bring list: no guide: nil", api.bringList() == nil)
local at = 2
local steps = { { elements = { { tag = "collect", id = 99, qty = 9 } } }, { elements = { { tag = "collect", id = 10, qty = 6 }, { tag = "goto" } } },
	{ elements = { { tag = "buy", id = 10, qty = 4 }, { tag = "collect", id = 11, qty = 5 }, { tag = "collect", id = 12, qty = 3 } } },
	{ elements = { { tag = "collect", id = 13, qty = 1, questId = 4 }, { tag = "collect", id = 14, qty = 2, subtract = true }, { tag = "buy", id = 15, qty = 1 } } } }
for i = 5, 40 do steps[i] = { elements = { { tag = "collect", id = 100 + i, qty = 1, completed = i < 40 or nil } } } end
objectives.rxp = { currentGuide = { steps = steps }, GetGuideProgress = function() return at end }
local b = api.bringList()
check("bring list: what is missing, most needed count once, no quest item, no finished quest, only 20 steps", #b == 2 and b[1].id == 10 and b[1].need == 6
	and b[1].have == 2 and b[1].bank == 3 and b[2].id == 15 and b[2].step == 4)
ns.bring()
check("the window: the bring list", shows("4 x Thing10") and shows("step 2, 3 in your bank") and shows("2 / 6") and not shows("The Deadmines"))

-- the star
api.levelPicksOn = function() return true end
local gear = { [1] = { { id = 700, kind = "q", key = 55, score = 10 } }, [5] = { { id = 701, kind = "i", key = "X", score = 9 }, { id = 702, kind = "q", key = 56, score = 8 } },
	[7] = { { id = 703, kind = "q", key = 57, score = 5 } } }
api.levelGearFor = function(s) return gear[s] or {} end
api.levelWornScore = function(s) return s == 7 and 5 or 1, false end -- (two answers, as the real one)
timers = {}; laid = 0
combat = true; api.bestRewardRebuild(); check("star: not in a fight", api.bestReward(55) == nil)
combat = false; run()
check("star: the best item of a slot, better than what you wear", api.bestReward(55) and api.bestReward(55).slot == "head" and not api.bestReward(56) and not api.bestReward(57) and laid == 1)
check("star: on the title", api.bestRewardStar(55):find("Star:0", 1, true) and api.bestRewardStar(56) == "")
ns.db.bestRewardMark = false; check("star: switched off", api.bestRewardStar(55) == ""); ns.db.bestRewardMark = nil

-- the next quest
api.questieLoaded = function() return true end
local ready = false
api.questieUnlocks = function(id) if not ready then return nil end return id == 70 and { { quest = 71, alsoNeeds = { "x" } }, { quest = 72 }, { quest = 73 } } or {} end
api.questieGet = function(_, id) return id == 72 and 30 or 10 end
api.prereqQuestName = function(id) return "Quest " .. id end
api.guideGiverSpot = function() return 1429, 0.4, 0.5, "Westfall", "Gryan Stoutmantle" end
local went
api.guideWaypoint = function(m) went = m end
api.nextQuestHandedIn(70); timers[1](); table.remove(timers, 1)
check("next quest: waits for Questie", api.nextQuestEntry() == nil and #timers == 1)
ready = true; local t = timers; timers = {}; t[1]()
local e = api.nextQuestEntry()
check("next quest: the first you can take now, and who gives it", e and e.title == "Next: Quest 73" and e.hint == "from Gryan Stoutmantle, Westfall")
e[2](); check("next quest: a click sets the marker", went == 1429)
log[73] = true; check("next quest: taken: gone", api.nextQuestEntry() == nil); log[73] = nil
now = now + 100; check("next quest: gone after a while", api.nextQuestEntry() == nil)
print(pass and "ALL OK" or "SOME FAILED")
if not pass then os.exit(1) end
