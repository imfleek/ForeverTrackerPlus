-- 3.3.4: the dungeon card, the raid lock and the run summary in the new look (Trail.lua loaded, the real card files
-- together): the trail with its bends, the Next panel, party quests, rares, folded, hour limit, all dead, no protected
-- change in combat, the kill times a run is saved with, and the summary with and without them.
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c and true or false end

local all, named, combat, broke = {}, {}, false, 0
local function frame(kind, name, parent, template)
	local f = { kind = kind, name = name, parent = parent, points = {}, shown = true, w = 100, h = 20, scripts = {}, hooks = {}, attrs = {} }
	local secure = type(template) == "string" and template:find("Secure", 1, true)
	local function guard() if secure and combat then broke = broke + 1 end end
	local m = {
		ClearAllPoints = function(s) guard(); s.points = {} end, SetPoint = function(s, ...) guard(); s.points[#s.points + 1] = { ... } end,
		GetPoint = function(s, i) return table.unpack(s.points[i or 1] or {}) end, GetNumPoints = function(s) return #s.points end,
		Show = function(s) guard(); s.shown = true end, Hide = function(s) guard(); s.shown = false end,
		SetShown = function(s, v) guard(); s.shown = v and true or false end, IsShown = function(s) return s.shown end,
		IsVisible = function(s) local p = s; while p do if not p.shown then return false end p = rawget(p, "parent") end return true end,
		SetSize = function(s, w, h) guard(); s.w, s.h = w, h end, SetWidth = function(s, w) s.w = w end, SetHeight = function(s, h) s.h = h end,
		GetWidth = function(s) return s.w end, GetHeight = function(s) return s.h end, GetSize = function(s) return s.w, s.h end,
		SetAttribute = function(s, k, v) guard(); s.attrs[k] = v end,
		GetParent = function(s) return rawget(s, "parent") end, SetParent = function(s, p) s.parent = p end,
		GetLeft = function() return 10 end, GetTop = function() return 500 end, GetEffectiveScale = function() return 1 end,
		GetScale = function() return 1 end, GetFrameLevel = function() return 1 end, GetFrameStrata = function() return "MEDIUM" end,
		SetScript = function(s, k, fn) s.scripts[k] = fn end, GetScript = function(s, k) return s.scripts[k] end,
		HookScript = function(s, k, fn) s.hooks[k] = fn end,
		-- (as the game: text before a font is an error)
		SetText = function(s, t)
			if s.kind == "text" and not rawget(s, "size") and t ~= nil and t ~= "" then error("FontString:SetText(): Font not set", 2) end
			s.text = t
		end, GetText = function(s) return s.text end,
		SetFormattedText = function(s, t, ...) s.text = t:format(...) end,
		GetFont = function(s) return "font", s.size or 12, "" end, SetFont = function(s, _, z) s.size = z end,
		GetStringWidth = function(s) return #tostring(rawget(s, "text") or "") * 6 end,
		GetUnboundedStringWidth = function(s) return #tostring(rawget(s, "text") or "") * 6 end,
		GetStringHeight = function() return 12 end,
		SetTexture = function(s, t) s.texture = t end, SetVertexColor = function(s, ...) s.color = { ... } end,
		SetTextColor = function(s, ...) s.textColor = { ... } end,
		CreateTexture = function(s) return frame("tex", nil, s) end, CreateFontString = function(s, _, _, template) local t = frame("text", nil, s); if template then t.size = 12 end return t end,
		CreateLine = function(s) return frame("line", nil, s) end, CreateMaskTexture = function(s) return frame("mask", nil, s) end,
		SetStartPoint = function(s, ...) s.from = { ... } end, SetEndPoint = function(s, ...) s.to = { ... } end,
	}
	all[#all + 1] = f
	if name then named[name] = f end
	return setmetatable(f, { __index = function(_, k) return m[k] or function() end end })
end
local function visible(f) return f.kind == "text" and type(rawget(f, "text")) == "string" and f.text ~= "" and f:IsVisible() end
local function shows(t) for _, f in ipairs(all) do if visible(f) and f.text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):find(t, 1, true) then return f end end end
local function art(name) -- how many visible pictures with this file
	local n = 0
	for _, f in ipairs(all) do
		if f.kind == "tex" and type(rawget(f, "texture")) == "string" and f.texture:find(name .. "$") and f:IsVisible() then n = n + 1 end
	end
	return n
end

local BOSSES, RARE = {}, { name = "Old Rare", npc = 90, rare = true, d = 90 }
local function setBosses(n)
	for i in pairs(BOSSES) do BOSSES[i] = nil end
	for i = 1, n do BOSSES[i] = { name = "Boss " .. string.char(64 + i), npc = i, d = i, lvl = 20 + i } end
	BOSSES[#BOSSES + 1] = RARE
end
setBosses(7)
local inside, kind, clockNow, gameNow = true, "party", 100000, 1000
local ns = { api = {}, onLogin = {}, db = { bossPortrait2D = true, animations = false, dungeonGoldAsk = false },
	lootData = { encounters = {}, instances = { Deadmines = { name = "The Deadmines", bosses = BOSSES } } } }
local api, db = ns.api, ns.db
local col = setmetatable({}, { __index = function() return { 0.5, 0.5, 0.5 } end })
api.themeKit = { C = col, solid = function(f) return f:CreateTexture() end, border = function() return {} end, gradient = function() end,
	text = function(p) return p:CreateFontString(nil, "OVERLAY", "GameFontNormal") end,
	makeButton = function(p, label, w, fn) local b = frame("Button", nil, p); b.text, b.w, b.scripts.OnClick = label, w, fn; return b end }
api.playerKey, api.playerName = function() return "Me" end, function() return "Me", "Me" end
api.lootHere = function() if inside then return "Deadmines", ns.lootData.instances.Deadmines end end
api.dungeonInstance = function() if inside then return kind, "The Deadmines", 36 end end
api.lootBossByNpc = function(npc) for _, b in ipairs(BOSSES) do if b.npc == npc then return b end end end
api.placeArt = function() return true end
api.bossAbilities = nil
local cap, limit, nextIn = 3, 5, nil
api.instanceCapOn = function() return true end
api.instanceCap = function() return cap, limit, nextIn, "Next", { { name = "The Deadmines", left = clockNow } } end
local layouts = 0
api.applyLayout = function() layouts = layouts + 1 end
local classic = false
local env = setmetatable({
	CreateFrame = function(k, name, parent, template) return frame(k, name, parent, template) end,
	UIParent = frame("Frame", "UIParent"), GameTooltip = frame("tip"), UISpecialFrames = {}, tinsert = table.insert,
	InCombatLockdown = function() return combat end, IsShiftKeyDown = function() return false end,
	IsInInstance = function() return inside, inside and kind or "none" end,
	GetInstanceInfo = function() return "The Deadmines", kind, 1, "Normal", 5, 0, false, 36 end,
	GetNumGroupMembers = function() return 5 end, IsInRaid = function() return kind == "raid" end, IsInGroup = function() return true end,
	UnitExists = function() return false end, UnitName = function() return "Me" end, GetRealmName = function() return "R" end,
	UnitIsDeadOrGhost = function() return false end, UnitIsFeignDeath = function() return false end,
	GetTime = function() return gameNow end, time = function() return clockNow end, GetMoney = function() return 0 end,
	UnitXP = function() return 0 end, UnitXPMax = function() return 1 end,
	issecretvalue = function() return false end, unpack = table.unpack, LFG_TYPE_DUNGEON = "Dungeon", LFG_TYPE_RAID = "Raid",
	SetPortraitTextureFromCreatureDisplayID = function(t, d) t.portrait = d end,
	wipe = function(t) for k in pairs(t) do t[k] = nil end return t end, hooksecurefunc = function() end,
	C_Timer = { After = function() end, NewTicker = function() end }, DEFAULT_CHAT_FRAME = { AddMessage = function() end },
	C_QuestLog = { GetNumQuestLogEntries = function() return 1 end, GetInfo = function() return { questID = 7 } end,
		GetTitleForQuestID = function(id) return "Quest " .. id end,
		GetQuestObjectives = function() return { { text = "Boss D slain: 0/1", finished = false } } end },
}, { __index = _G })
env._G = env
for _, f in ipairs({ "Trail", "Dungeon", "DungeonBosses", "DungeonPlus", "DungeonRuns" }) do
	assert(loadfile(dir .. "/Tracker/" .. f .. ".lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
end
local realClassic = api.cardClassic
api.cardClassic = function() return classic end
for _, fn in ipairs(ns.onLogin) do pcall(fn) end
api.dungeonQuestHolders = function() return { [8] = { "You", "Ana", "Bo", "Cy" }, [9] = { "You", "Ana" } } end
local host = frame("Frame", nil, env.UIParent)
host.w = 250
local function layout() return api.layoutDungeonCard(host, 0, 1) end
local run = api.dungeonRunInfo()
check("setup: a run, the new look", run ~= nil and api.dungeonTrailLook() and type(realClassic) == "function")
run.kills = { { "Boss A", 100, 130 }, { "Boss B", 200 }, { "Boss C", 300, 335 } }
run.start = gameNow - 400

-- where the places of a path stand
local x1, y1 = api.dungeonTrailSpot(1, 4, 50, 0)
local x4, y4 = api.dungeonTrailSpot(4, 4, 50, 0)
local x5, y5 = api.dungeonTrailSpot(5, 4, 50, 0)
local x8 = api.dungeonTrailSpot(8, 4, 50, 0)
check("the path bends: the fifth place under the fourth, the eighth under the first", x4 > x1 and y1 == y4 and x5 == x4 and y5 ~= y4 and x8 == x1)

local h = layout()
check("the card: the name, the header, the time", h and h > 150 and shows("The Deadmines") and shows("Dungeon") and shows("6:40") ~= nil)
check("the pace against your best: the last boss with one", api.dungeonPace() == -35 and shows("0:35") ~= nil)
check("instances this hour", shows("3 of 5") ~= nil)
check("three checks for the three dead", art("TrailCheck") == 3)
check("the Next panel: the boss and your quest for it", shows("Next") and shows("Boss D") and shows("Quest 7") ~= nil)
check("party quests: the most shared first, the count, the share button", shows("Party quests") and shows("Quest 8") and shows("4 of 5")
	and shows("2 of 5") and shows("Share") ~= nil)
check("pace texts: longest first, a short one last", (function()
	local t = api.dungeonPaceTexts(-35, false)
	return t[1]:find("ahead", 1, true) and #t[#t - 0] < #t[1]
end)())

-- in combat: the card is drawn, no protected frame is touched
combat = true
run.kills[4] = { "Boss D", 380, 370 }
local okC = pcall(layout)
if api.dungeonBossesKill then pcall(api.dungeonBossesKill, "Boss D") end
pcall(api.dungeonBossesTick)
check("in combat: drawn anew with no protected change", okC and broke == 0 and shows("Boss E") ~= nil and art("TrailCheck") == 4)
check("behind your best: said so", api.dungeonPace() == 10 and shows("0:10") ~= nil)
combat = false
h = layout()

-- folded: from the header's button or a click on the card
db.dungeonBossesHidden = true
local hs = layout()
check("folded: a strip with the name and the time, no panel", hs < h / 2 and shows("The Deadmines") and shows("6:40") and not shows("Party quests") and not shows("Next"))
db.dungeonBossesHidden = nil
db.dungeonCollapsed = true
check("folded by the header: the same strip", layout() == hs)
do -- 3.3.16 (user): the gold rows stay under the folded strip
	local oldL, oldH, top, hid = api.dungeonGoldLayout, api.dungeonGoldHide, nil, 0
	api.dungeonGoldLayout = function(_, t) top = t; return 50 end
	api.dungeonGoldHide = function() hid = hid + 1 end
	local hg = layout()
	check("folded with gold per hour: the strip, then the gold rows", hg > hs + 50 and hg < h and hid == 0 and top and top > 40 and top <= hs)
	api.dungeonGoldLayout, api.dungeonGoldHide = oldL, oldH
end
db.dungeonCollapsed = nil
check("unfolded: the card again", layout() == h and shows("Party quests") ~= nil)

-- the original look and back
classic = true
local okO, ho = pcall(layout)
check("original card look: the old card, nothing of the new one", okO and ho and not shows("Party quests") and not shows("Next") and not shows("this hour"))
classic = false
check("and back", layout() == h and shows("Party quests") ~= nil)

-- the header as the tracker's own sections (Own/Look.lua), and back to the Quests header's in the original look
do
	local looks, faded = {}, 0
	api.ownFont = function(k) return "font:" .. k end
	api.ownFadeLine = function() faded = faded + 1 end
	api.ownRoundButton = function(b)
		local a = {}
		for _, k in ipairs({ "disc", "ring", "flat", "up", "light" }) do a[k] = b:CreateTexture() end
		function a:Look(plus) looks[#looks + 1] = plus and true or false; self.up:SetShown(plus) end
		looks.art = a
		return a
	end
	layout()
	check("the header: the section's round button (a minus) and fading line", looks[1] == false and faded > 0 and looks.art.disc.shown)
	db.dungeonBossesHidden = true
	layout()
	check("folded: a plus", looks[#looks] == true and looks.art.up.shown)
	db.dungeonBossesHidden = nil
	classic = true
	local n = #looks
	layout()
	check("original look: the old button, nothing left of the round one", #looks == n and not looks.art.disc.shown and not looks.art.up.shown and not looks.art.flat.shown)
	classic = false
	layout()
	check("back: the round one", looks.art.disc.shown and looks.art.flat.shown and not looks.art.up.shown)
end

-- a raid lock
kind = "raid"
local saved = api.dungeonRunSaved
api.dungeonRunSaved = function(name) return name == "Boss A" end
layout()
check("a raid: dead in your lock has its own badge and the marks are explained", art("TrailLock") >= 2 and shows("Dead in your raid lock") and shows("Killed today") ~= nil)
kind, api.dungeonRunSaved = "party", saved

-- all dead
for i, b in ipairs({ "E", "F", "G" }) do run.kills[4 + i] = { "Boss " .. b, 400 + i * 50, 420 + i * 50 } end
layout()
check("all dead (a rare does not count): the last boss's time, 7 of 7, no Next", api.dungeonAllDead() and shows("9:10") and shows("7 of 7") and not shows("Next"))

-- the hour limit, outside
local ran = run
inside = false
cap, nextIn = 5, 700
layout()
if api.dungeonLimitCard then api.dungeonLimitCard() end
check("outside at the limit: a small card with the wait", shows("Next instance in") and shows("5 of 5") ~= nil)
cap, nextIn = 3, nil
layout()
check("under the limit: no card outside", not shows("this hour"))
inside = true

-- the saved run
ran.cleared, ran.bosses, ran.wall, ran.epoch, ran.name = true, 7, clockNow - 700, clockNow - 700, "The Deadmines"
ran.left = ran.start + 560
api.dungeonDeathList = function() return { { n = "Ana", t = clockNow - 9000 }, { n = "Bo", t = clockNow - 450 } } end
db.dungeonRuns = { { name = "The Deadmines", side = ran.side, char = "Me-R", at = 1, dur = 700, lastKill = 622, cleared = true, kills = 7, bosses = 7, deaths = 0, xp = 0 } }
api.dungeonRunLeft(ran)
local r = db.dungeonRuns[2]
check("saved with the run: each kill's time and your best before it", r and #r.splits == 7 and r.splits[1][1] == "Boss A" and r.splits[1][2] == 100
	and r.splits[1][3] == 130 and r.splits[2][3] == nil)
check("the deaths of this run only, in seconds from its start", #r.deathTimes == 1 and r.deathTimes[1] == 250)
check("the best before it", r.oldBest == 622 and r.newBest and r.best == 550)
check("the run's place", api.runPlace(r) == "Deadmines" and api.runPlace({ name = "Deadmines" }) == "Deadmines" and api.runPlace({ name = "Nowhere" }) == nil)

-- the summary
api.showRunSummary(r)
local card = named.ForeverTrackerPlusRunSummary
check("summary: the time, faster by how much, cleared", card.shown and card.time.text == "9:10" and card.pace.text == "New best time, 1:12 faster"
	and card.state.text:find("7 of 7", 1, true) and card.check.shown)
local s1, s2, s7 = card.band.stops[1], card.band.stops[2], card.band.stops[7]
check("summary trail: each boss with its time and difference", card.band.shown and s1.time.text == "1:40" and s1.diff.text == "-0:30" and s1.name.text == "Boss A"
	and s2.diff.text == "first" and not s2.gem.shown and s1.gem.shown and card.band.stops[4].diff.text == "+0:10")
check("summary trail: from left to right, inside the window", s1.points[1][4] < s2.points[1][4] and s7.points[1][4] <= 560)
check("summary trail: the boss's own picture", s1.pic.portrait == 1)
check("summary trail: one tombstone, between its bosses", #card.band.dead == 1 and card.band.dead[1].points[1][4] > s2.points[1][4]
	and card.band.dead[1].points[1][4] < card.band.stops[3].points[1][4])
local tall = card.h
api.showRunSummary({ name = "The Deadmines", char = "Me-R", at = 5, dur = 700, kills = 3, bosses = 7, deaths = 2, xp = 5, money = 30000 })
check("an old run without kill times: the plain summary", card.shown and not card.band.shown and card.h < tall and card.time.text == "11:40"
	and card.stats.big[1][1].text == "3g 0s" and card.state.text == "3 of 7 bosses" and not card.check.shown)
local x = api.runTrailSpread({ 10, 11, 12, 600 }, 0, 400, 60, 600)
check("bosses killed close together stand apart, in order", x[1] >= 0 and x[2] - x[1] >= 59 and x[3] - x[2] >= 59 and x[4] == 400)
check("a time between two bosses stands between them", (function()
	local at = api.runTrailPlace(306, { 10, 11, 12, 600 }, x, 0, 420)
	return at > x[3] and at < x[4]
end)())
print(pass and "PASS" or "FAILED")
