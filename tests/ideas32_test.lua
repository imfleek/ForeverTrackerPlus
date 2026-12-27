-- 3.2 (user ideas 10, 12, 14, 16, 24, 31): DungeonLoot, DungeonRuns, QuestLogTags, CorpseRun, BugReport.
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end

local function frame(name)
	local f = { name = name, shown = false, scripts = {}, lines = {} }
	local methods = {
		Show = function(self) self.shown = true end, Hide = function(self) self.shown = false end,
		SetShown = function(self, v) self.shown = v and true or false end, IsShown = function(self) return self.shown end,
		SetScript = function(self, k, fn) self.scripts[k] = fn end, GetScript = function(self, k) return self.scripts[k] end,
		CreateFontString = function() return frame("text") end, CreateTexture = function() return frame("tex") end,
		SetText = function(self, t) self.text = t end, GetText = function(self) return self.text end,
		NumLines = function(self) return #self.lines end,
	}
	return setmetatable(f, { __index = function(_, k) return methods[k] or function() end end })
end

local now, money, xp, xpMax, level = 100, 50000, 1000, 5000, 30
local api = { addSlash = function() end }
local ns = { api = api, onLogin = {}, db = {} }
local env
local scan -- the hidden tooltip: SetItemByID fills its lines
local SBT = "|TInterface\\AddOns\\SpecBisTooltip\\icon"
env = setmetatable({
	CreateFrame = function(kind, name)
		local f = frame(name)
		if kind == "GameTooltip" then
			scan = f
			f.SetItemByID = function(self, id)
				self.lines = {}
				env[name .. "TextLeft1"], env[name .. "TextRight1"] = frame(), frame()
				env[name .. "TextLeft1"].text = "Item " .. id
				if id == 101 then -- best in slot for your spec
					env[name .. "TextLeft2"], env[name .. "TextRight2"] = frame(), frame()
					env[name .. "TextLeft2"].text = "|cff90ee90Fury|r"
					env[name .. "TextRight2"].text = SBT .. ":14|t"
					self.lines = { 1, 2 }
				else
					self.lines = { 1 }
				end
			end
		end
		return f
	end,
	UIParent = frame("UIParent"),
	GetTime = function() return now end, time = function() return 1700000000 end,
	GetMoney = function() return money end, UnitXP = function() return xp end, UnitXPMax = function() return xpMax end,
	UnitLevel = function() return level end, UnitName = function() return "Tester" end, GetRealmName = function() return "Realm" end,
	C_AddOns = { IsAddOnLoaded = function(n) return n == "SpecBisTooltip" end,
		GetAddOnMetadata = function(n, f) if n == "SpecBisTooltip" and f == "IconTexture" then return "Interface\\AddOns\\SpecBisTooltip\\icon" end
			if f == "Version" then return "3.2" end end },
	GetItemInfo = function(id) return "Item " .. id, "|cffa335ee[Item " .. id .. "]|r", 4 end,
	C_Item = { GetItemInfoInstant = function() return 1, "Armor", "Plate", "INVTYPE_CHEST" end },
	C_Timer = { After = function(_, fn) end, NewTicker = function() end },
	InCombatLockdown = function() return false end,
	wipe = function(t) for k in pairs(t) do t[k] = nil end return t end,
	hooksecurefunc = function() end, issecretvalue = function() return false end,
	date = function() return "27 Nov" end, BreakUpLargeNumbers = function(n) return tostring(n) end,
	GetBuildInfo = function() return "1.15.8", "65000", "", 11508 end, GetLocale = function() return "enUS" end,
	DEFAULT_CHAT_FRAME = { AddMessage = function() end },
}, { __index = _G })
env._G = env
local function load(file)
	local chunk = assert(loadfile(dir .. "/Tracker/" .. file, "t", env))
	chunk("ForeverTrackerPlus", { tracker = ns })
end

-- 12. Loot you want -------------------------------------------------------------------------------------------------
-- 3.2.6 (no DungeonJournal): this dungeon's items from our own loot data, the favourites our own (LootCore.lua)
local lootEntry = { name = "The Deadmines", bosses = { { name = "Rhahk'Zor", items = { 100, 101 } },
	{ name = "VanCleef", items = { 102 } } } }
ns.lootData = { instances = { deadmines = lootEntry } }
api.lootHere = function() return "deadmines", lootEntry end
api.lootFav = function(id) return id == 102 end
local madeFrames, realCF = {}, env.CreateFrame
env.CreateFrame = function(...) local f = realCF(...); madeFrames[#madeFrames + 1] = f; return f end
load("DungeonLoot.lua")
env.CreateFrame = realCF
-- 3.2.2 (user's /ftp perf: a tracker layout about once a second): item info outside a dungeon lays nothing out
do
	local onEvent
	for _, f in ipairs(madeFrames) do if f.scripts.OnEvent then onEvent = f.scripts.OnEvent end end
	local timers, realAfter = 0, env.C_Timer.After
	env.C_Timer.After = function() timers = timers + 1 end
	api.dungeonInstance = function() return false end
	onEvent(nil, "GET_ITEM_INFO_RECEIVED", 5)
	check("item info outside a dungeon: no layout asked for", timers == 0)
	api.dungeonInstance = function() return true end
	onEvent(nil, "GET_ITEM_INFO_RECEIVED", 5)
	check("item info in a dungeon: one layout asked for", timers == 1)
	api.dungeonInstance, env.C_Timer.After = nil, realAfter
end
-- 3.2.6 (user: "For loot you want, show the item name instead of item id.")
check("loot you want: the item's name, not its ID", api.dungeonLootItemName(102) == "Item 102")
do
	local real = env.GetItemInfo
	env.GetItemInfo = function() return nil end
	check("item not loaded yet: (loading), not the ID", api.dungeonLootItemName(103) == "(loading)")
	env.GetItemInfo = real
end
-- 3.2.8 (user: "store that data locally"): our own pick, nothing read live
do
	local old = api.ourBisPick
	api.ourBisPick = function(id) return id == 101 end
	check("your spec's pick in our lists: best in slot; another item: nothing", api.lootVerdict(101) == "bis" and api.lootVerdict(100) == nil)
	api.ourBisPick = old
end
-- (user: "The dungeon card Loot you want should only show BIS for your character's chosen specialization, bis
-- alternatives for that spec, or favorited items."): our lists for your spec (LootCore.lua api.ourListTier)
api.ourListTier = function(id) if id == 101 then return "bis" elseif id == 100 then return "alt" end end
api.lootUsable = function(id) return id ~= 100 end
local list = api.dungeonWantedLoot("Deadmines")
check("wanted: your spec's best in slot and your favourite; an item you cannot equip left out", #list == 2
	and list[1].id == 101 and list[1].why == "best in slot" and list[2].id == 102 and list[2].why == "favourite")
api.lootUsable = nil
list = api.dungeonWantedLoot("Deadmines")
check("wanted: an alternative from your spec's lists", #list == 3 and list[1].id == 100 and list[1].why == "alternative")
api.ourListTier = function(id) if id == 101 then return "bis" end end
local e = api.dungeonLootEntry("Deadmines")
check("the card line names the first and counts the rest", e and e.text:find("Item 101", 1, true) and e.text:find("+1", 1, true))
-- 3.2.6 (user: "Don't show items you own in the Loot you want")
api.lootOwned = function(id) return id == 102 end
local owned = api.dungeonWantedLoot("Deadmines")
check("an item you own: left out of Loot you want", #owned == 1 and owned[1].id == 101)
api.lootOwned = nil
ns.db.dungeonLoot = false
check("switched off: no line", api.dungeonLootEntry("Deadmines") == nil)
ns.db.dungeonLoot = nil

-- 14 / 16. Run summary and history -------------------------------------------------------------------------------
load("DungeonRuns.lua")
local run = { key = "36", name = "Deadmines", start = now, kills = {} }
api.dungeonRunForTests = function() return run end
api.dungeonRunStarted(run)
xp = 4800
api.dungeonRunsXPEvent()
xp, xpMax = 300, 6000 -- a level-up: 200 to the end of the level, then 300
api.dungeonRunsXPEvent()
check("experience counted over a level-up: 3800 + 200 + 300", run.xp == 4300)
money = 80000
run.kills = { { "Rhahk'Zor", 60 }, { "VanCleef", 900 } }
run.cleared, run.deaths, run.bosses = true, 2, 2
run.money = 25000 -- (looted: the Discord line says this, as the card does, not the purse's change of 3g)
now = now + 1000
run.left = now
api.dungeonAuctionValue = function() return 4200, "TSM" end
api.auctionSource = function() return "TSM" end
api.dungeonRunLeft(run)
local h = ns.db.dungeonRuns
check("the run is kept", type(h) == "table" and #h == 1 and h[1].dur == 1000 and h[1].money == 30000 and h[1].cleared)
check("3.2.6: the items' auction value kept with the run (TSM)", h[1].ahValue == 4200 and h[1].ahSource == "TSM")
api.dungeonAuctionValue, api.auctionSource = nil, nil
run.left = nil; now = now + 100; run.left = now
api.dungeonRunLeft(run)
check("a resumed run updates its record", #ns.db.dungeonRuns == 1 and ns.db.dungeonRuns[1].dur == 1100)
local text = api.runDiscordText(ns.db.dungeonRuns[1])
check("Discord line: one line with time, bosses, deaths, gold", not text:find("\n") and text:find("Deadmines cleared", 1, true)
	and text:find("15:00", 1, true) and text:find("2/2 bosses", 1, true) and text:find("2 deaths", 1, true) and text:find("2g 50s", 1, true)
	and not text:find("3g 0s", 1, true))
check("Discord line: an old record without looted gold says the purse's change", api.runDiscordText({ name = "Deadmines", dur = 60, kills = 1, bosses = 2,
	deaths = 0, xp = 0, money = 30000 }):find("3g 0s", 1, true) ~= nil)
local rows = api.dungeonRunRows()
check("per dungeon: best time and run count", rows[1] and rows[1][1] == "15:00" and rows[1][2] == "Deadmines" and rows[1][3]:find("1 run,", 1, true))
check("last runs list", #api.dungeonLastRunRows() == 1)
-- 3.2.6 (user: "I liked the loot history a lot ... improve our Dungeon runs"): the last drops on the Dungeon runs page
api.lootHistory = function() return { { id = 501, at = 1, boss = "VanCleef", mine = true }, { id = 502, at = 1, boss = "VanCleef", won = "Alice" } } end
api.lootHistoryItem = function(id) return "Item" .. id, "item:" .. id, 3, "icon" .. id end
api.lootHistoryWinner = function(x) return x.mine and "you" or x.won or "" end
local ld = api.dungeonLastDropRows()
check("last drops: item, boss and who got it", #ld == 2 and ld[1][2] == "Item501" and ld[1][3] == "VanCleef  you" and ld[2][3] == "VanCleef  Alice")
api.lootHistory, api.lootHistoryItem, api.lootHistoryWinner = nil, nil, nil
local r0 = { key = "x", name = "Stockade", start = now, kills = {} }
api.dungeonRunStarted(r0); r0.left = now
api.dungeonRunLeft(r0)
check("a run with no boss kill is not kept", #ns.db.dungeonRuns == 1)

-- 10. Quest log tags ------------------------------------------------------------------------------------------------
env.C_QuestLog = { GetLogIndexForQuestID = function() return 1 end, GetInfo = function() return { level = 24 } end }
api.questDifficultyRGB = function() return 1, 1, 0 end
api.foreverIcon = function(id) if id >= 90000 then return { file = "W" } end end
load("QuestLogTags.lua")
local t = api.questLogTagText(91000)
check("quest log tag: the Forever W and the level", t:find("|TW:13:13|t", 1, true) and t:find("[24]", 1, true))
ns.db.questLogLevels = false
check("no level when it is off", not api.questLogTagText(91000):find("[24]", 1, true))

-- 31. Corpse run ----------------------------------------------------------------------------------------------------
load("CorpseRun.lua")
check("spirit healer below 11: no sickness", api.corpseHealerText(9):find("no sickness", 1, true))
check("spirit healer at 15: 5 min", api.corpseHealerText(15):find("5 min", 1, true))
check("spirit healer at 60: 10 min", api.corpseHealerText(60):find("10 min", 1, true))
check("run text: yards and seconds", api.corpseRunText(140, 7):find("140 yds", 1, true) and api.corpseRunText(140, 7):find("20 s", 1, true))
-- (user: Warsong Gulch) measured on your map with its size in yards
env.C_Map = { GetBestMapForUnit = function() return 1460 end, GetPlayerMapPosition = function() return { x = 0.5, y = 0.5 } end,
	GetMapWorldSize = function() return 1000, 1000 end }
env.C_DeathInfo = { GetCorpseMapPosition = function() return { x = 0.5, y = 0.45 } end }
local yards, angle = api.corpseDirection()
check("corpse 50 yards to the north", yards and math.abs(yards - 50) < 0.01 and math.abs(angle) < 1e-6)
env.C_DeathInfo = { GetCorpseMapPosition = function() return { x = 0.45, y = 0.5 } end }
yards, angle = api.corpseDirection()
check("corpse to the west: a quarter turn left", yards and math.abs(angle - math.pi / 2) < 1e-6)
env.C_Map.GetPlayerMapPosition = function() return nil end
yards, angle = api.corpseDirection()
check("no position for you: says why", yards == nil and angle == "you")

-- 24. Bug report ----------------------------------------------------------------------------------------------------
api.DEFAULTS = { scale = 1, tooltips = true }
ns.db.scale = 1.2
ns.db.tooltips = true
env.BugGrabber = { GetDB = function() return { { message = "Other addon error", counter = 1 },
	{ message = "ForeverTrackerPlus/Tracker/X.lua:1: boom", stack = "stack", counter = 3 } } end }
load("BugReport.lua")
local report = api.bugReportText()
check("bug report: version and build", report:find("Version 3.2", 1, true) and report:find("1.15.8", 1, true))
check("bug report: only our errors", report:find("boom", 1, true) and not report:find("Other addon", 1, true))
check("bug report: changed settings only", report:find("scale=1.2", 1, true) and not report:find("tooltips=", 1, true))
-- 3.2.6 (user): each error says which session it was from
env.BugGrabber = { GetSessionId = function() return 12 end, GetDB = function() return {
	{ message = "ForeverTrackerPlus/Tracker/Old.lua:9: old one", counter = 157, session = 9, time = "2026/11/20 21:10:00" },
	{ message = "ForeverTrackerPlus/Tracker/New.lua:1: new one", counter = 1, session = 12, time = "2026/11/30 23:45:52" } } end }
report = api.bugReportText()
check("bug report: this session / sessions ago, with the time", report:find("x1  (this session, 2026/11/30 23:45:52)  ", 1, true)
	and report:find("x157  (3 sessions ago, 2026/11/20 21:10:00)  ", 1, true))
-- (user) only the last 20 sessions, this one included
env.BugGrabber = { GetSessionId = function() return 50 end, GetDB = function() return {
	{ message = "ForeverTrackerPlus/Tracker/A.lua:1: twenty ago", counter = 1, session = 30 },
	{ message = "ForeverTrackerPlus/Tracker/B.lua:1: nineteen ago", counter = 1, session = 31 } } end }
report = api.bugReportText()
check("bug report: only the last 20 sessions", report:find("nineteen ago", 1, true) and not report:find("twenty ago", 1, true))

-- 35. Dead-end alert (rules 1 and 2; small reward = grey) -----------------------------------------------------------
level = 40
env.GetQuestGreenRange = function() return 8 end
local qlevel, nextQ, opens, links, rep = { [1] = 20, [2] = 38 }, {}, {}, {}, {}
env.C_QuestLog = { GetLogIndexForQuestID = function(id) return id end, GetInfo = function(i) return { level = qlevel[i] } end }
api.questieOn = function() return true end
api.questieGet = function(_, id, field) if field == "nextQuestInChain" then return nextQ[id] end end
api.questieForPlayer = function(id) return id ~= 99 end
api.questieNextQuests = function(id) return opens[id] end
api.questRewardLinks = function(id) return links[id] or {} end
api.repRewards = function(id) return rep[id] or {} end
opens[1], opens[2] = {}, {}
load("DeadEnd.lua")
check("dead end: grey, no follow-up, no item", api.deadEndReason(1) ~= nil and api.deadEndIcon(1) ~= nil)
check("not grey: not a dead end", api.deadEndReason(2) == nil)
nextQ[1] = 99
check("rule 2: a follow-up for another class still leaves it a dead end", api.deadEndReason(1) ~= nil)
nextQ[1] = 50
check("a follow-up you can take: not a dead end", api.deadEndReason(1) == nil)
nextQ[1] = nil; opens[1] = nil
check("Questie still building: not a dead end", api.deadEndReason(1) == nil)
opens[1] = {}
links[3], qlevel[3], opens[3] = { "item" }, 10, {}
check("an item reward: not a dead end", api.deadEndReason(3) == nil)
ns.db.deadEnd = false
check("switched off: nothing", api.deadEndReason(1) == nil)
ns.db.deadEnd = nil

print(pass and "ALL OK" or "SOME FAILED")
