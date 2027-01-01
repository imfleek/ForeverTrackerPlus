-- 3.2.10: the gold bag, the Gold per Hour card and the Gold Journal (Tracker/GoldFarm.lua)
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end
local RET = { GetEffectiveScale = 1, GetWidth = 260, GetHeight = 20, IsShown = true, GetFrameLevel = 1,
	GetFrameStrata = "LOW", GetText = "", GetStringWidth = 10, IsMouseOver = false }
local made = {}
local function obj(name)
	local o = {}
	return setmetatable(o, { __index = function(t, k)
		if RET[k] ~= nil then local v = RET[k]; return function() return v end end
		if k == "SetPoint" then return function(self, ...) rawset(self, "points", (rawget(self, "points") or 0) + 1); rawset(self, "lastPoint", { ... }) end end
		if k == "Show" then return function(self) rawset(self, "shown", true) end end
		if k == "Hide" then return function(self) rawset(self, "shown", false) end end
		if k == "SetText" then return function(self, v) rawset(self, "text", v) end end
		if k == "SetScript" then return function(self, n, f) rawset(self, "s_" .. n, f) end end
		-- as in the game: SetText on a font string without a font (no template, no SetFont yet) is an error
		if k == "CreateFontString" then return function(_, _, _, template)
			local fs = obj()
			rawset(fs, "font", template)
			rawset(fs, "SetFont", function(self, f) rawset(self, "font", f) end)
			rawset(fs, "SetFontObject", function(self, f) rawset(self, "font", f) end)
			rawset(fs, "SetText", function(self, v)
				if not rawget(self, "font") then error("FontString:SetText(): Font not set", 2) end
				rawset(self, "text", v)
			end)
			return fs
		end end
		if k == "CreateTexture" then return function() return obj() end end
		return function() end
	end })
end
local clock = 1000
local bags = {}
local ns = { api = {}, onLogin = {}, db = {} }
local prices = { [2447] = 100, [2589] = 50, [2592] = 120, [4306] = 300, [2318] = 80, [2996] = 400 }
local class = { [2589] = 7, [2592] = 7, [4306] = 7, [2447] = 7, [2318] = 7, [884] = 15, [790] = 2 }
local env = setmetatable({
	CreateFrame = function(_, name) local f = obj(); if name then made[name] = f end return f end,
	time = function() return clock end,
	GetTime = function() return clock end,
	UnitLevel = function() return 30 end,
	UnitClass = function() return "Rogue" end,
	UnitFactionGroup = function() return "Horde" end,
	UnitName = function() return "Me" end,
	GetRealmName = function() return "Realm" end,
	IsInInstance = function() return false, "none" end,
	C_Item = {
		GetItemCount = function(id) return bags[id] or 0 end,
		GetItemInfo = function(id) return "Item" .. id, "|Hitem:" .. id .. "|h[Item" .. id .. "]|h", (class[id] == 2 or class[id] == 4) and 2 or 1, 10, 1, "Trade", "", 20, "", "icon", 5 end,
		GetItemInfoInstant = function(id) return id, "", "", "", "icon", class[id] end,
		GetItemIconByID = function() return "icon" end,
	},
	C_SkillInfo = { GetSkillLineInfoByID = function(id) if id == 182 then return { name = "Herbalism", rank = 120, maxRank = 150 } end end },
	LOOT_ITEM_SELF = "You receive loot: %s.", LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d.",
	GOLD_AMOUNT = "%d Gold", SILVER_AMOUNT = "%d Silver", COPPER_AMOUNT = "%d Copper",
	STANDARD_TEXT_FONT = "font",
	UIParent = obj(), GameTooltip = obj(), DEFAULT_CHAT_FRAME = { AddMessage = function() end },
	strsplit = function(sep, s) local t = {} for p in (s .. sep):gmatch("(.-)%" .. sep) do t[#t + 1] = p end return unpack(t) end,
	unpack = unpack or table.unpack,
}, { __index = _G })
env._G = env
-- (3.3.4: the card and the journal are drawn with the Trail toolkit)
assert(loadfile(dir .. "/Tracker/Trail.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
assert(loadfile(dir .. "/Tracker/GoldFarm.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
for _, fn in ipairs(ns.onLogin) do fn() end
local api = ns.api
api.auctionPrice = function(id) return prices[id] end
api.auctionSource = function() return "TSM" end

-- coins
check("coins gold", api.goldCoins(310500) == "31|cffffd700g|r 5|cffc7c7cfs|r")
check("coins silver", api.goldCoins(4437) == "44|cffc7c7cfs|r 37|cffeda55fc|r")
check("coins negative", api.goldCoins(-154):sub(1, 1) == "-")

-- chat lines
check("money line", api.goldParseMoney("You loot 1 Gold, 5 Silver, 3 Copper") == 10503)
check("money copper", api.goldParseMoney("You loot 7 Copper") == 7)
local id, n = api.goldParseLoot("You receive loot: |cffffffff|Hitem:2589::::::::|h[Linen Cloth]|h|rx3.")
check("loot many", id == 2589 and n == 3)
id, n = api.goldParseLoot("You receive loot: |cffffffff|Hitem:2447::::::::|h[Peacebloom]|h|r.")
check("loot one", id == 2447 and n == 1)

-- the session
check("no bag before the header", api.goldBagFrame() == nil)
api.goldCardToggle(true)
check("card on", ns.db.goldCards["Me-Realm"] == true and api.goldSession() ~= nil)
api.goldOnMoney("You loot 5 Silver")
api.goldOnLoot("You receive loot: |cffffffff|Hitem:2589::::::::|h[Linen Cloth]|h|rx4.")
clock = clock + 1800
local s = api.goldSession()
check("money counted", s.money == 500)
check("items counted", s.items[2589] == 4)
check("elapsed", api.goldElapsed() == 1800)
check("per hour", math.abs(api.goldPerHour() - (500 + 200) * 2) < 0.01)
api.goldPause()
api.goldOnMoney("You loot 9 Silver")
clock = clock + 600
check("paused: no counting", s.money == 500 and api.goldElapsed() == 1800)
api.goldPause()
clock = clock + 600
check("unpaused: time goes on", api.goldElapsed() == 2400)
local top = api.goldTopItems(s, 3)
check("top items", #top == 1 and top[1].id == 2589 and top[1].v == 200)
-- disenchant: the item leaves the list, its dust comes in as loot
api.goldOnLoot("You receive loot: |cffffffff|Hitem:790::::::::|h[Sword]|h|r.")
api.goldOnLoot("You receive loot: |cffffffff|Hitem:790::::::::|h[Sword]|h|r.")
bags[790], bags[2589] = 2, 4
api.goldOnSpell("UNIT_SPELLCAST_START", "player", 13262)
bags[790] = 1
api.goldOnSpell("UNIT_SPELLCAST_SUCCEEDED", "player", 13262)
check("disenchanted item: one less", s.items[790] == 1 and s.items[2589] == 4)
api.goldOnSpell("UNIT_SPELLCAST_START", "player", 13262)
api.goldOnSpell("UNIT_SPELLCAST_SUCCEEDED", "player", 13262)
check("bags not changed yet: kept", s.items[790] == 1)
bags[790] = 0
check("bag update: removed", api.goldDisenchantCheck() == true and s.items[790] == nil)
api.goldOnSpell("UNIT_SPELLCAST_START", "player", 13262)
bags[2589] = 3
api.goldOnSpell("UNIT_SPELLCAST_FAILED", "player", 13262)
api.goldOnSpell("UNIT_SPELLCAST_SUCCEEDED", "player", 133)
check("failed cast or other spell: nothing removed", s.items[2589] == 4)
s.zones = { Duskwood = 20, Elwynn = 3 }
api.goldReset()
check("reset", api.goldSession().money == 0 and next(api.goldSession().items) == nil)
-- 3.2.10 (idea 1): the farm is saved to the log on Start again
local log = ns.db.goldLog
check("log: the farm saved", type(log) == "table" and #log == 1 and log[1].money == 500 and log[1].zone == "Duskwood"
	and log[1].char == "Me-Realm" and log[1].secs >= 1800)
-- (user: "Kills aren't being tracked"): kills from looted corpses and from mobs you fought, each corpse once
do
	local g = function(n) return "Creature-0-4465-1-41-7428-" .. n end
	local slots = { { g("A"), 2, g("B"), 1 }, { g("A"), 1 } }
	env.GetNumLootItems = function() return #slots end
	env.GetLootSourceInfo = function(i) return (table.unpack or unpack)(slots[i]) end
	env.GetLootSlotLink = function(i) return "|Hitem:" .. (2588 + i) .. "|h" end
	api.goldOnLootOpened() api.goldOnLootOpened()
	check("kills: two looted corpses, once each", api.goldSession().kills == 2)
	check("kills: the mob's own counts", ns.db.goldOwn[7428].k == 2 and ns.db.goldOwn[7428].i[2589] == 3)
	api.goldOnKill(g("A")) api.goldOnKill(g("C"))
	check("kills: a fought mob that died counts, a looted one not again", api.goldSession().kills == 3)
	ns.db.goldOwn = nil
	env.GetNumLootItems, env.GetLootSourceInfo, env.GetLootSlotLink = nil, nil, nil
end
-- the full name on Forever
do
	api.playerName = function() return "Me Fleek", "Me" end
	api.playerKey = function(saved)
		if type(saved) == "table" and saved["Me-Realm"] ~= nil then saved["Me Fleek-Realm"], saved["Me-Realm"] = saved["Me-Realm"], nil end
		return "Me Fleek-Realm"
	end
	api.goldLogNames()
	check("names: old farms get the surname", log[1].char == "Me Fleek-Realm" and api.goldCharKey() == "Me Fleek-Realm")
	check("names: the running farm and card get the surname", api.goldSession() ~= nil and ns.db.goldSessions["Me-Realm"] == nil and api.goldMine("goldCards") == true)
	for _, t in ipairs({ ns.db.goldSessions, ns.db.goldCards }) do t["Me-Realm"], t["Me Fleek-Realm"] = t["Me Fleek-Realm"], nil end
	api.playerName, api.playerKey, log[1].char = nil, nil, "Me-Realm"
end
clock = clock + 60
api.goldReset()
check("log: under 5 minutes not saved", #ns.db.goldLog == 1)
clock = clock + 30
local lr = api.goldLogRows()
check("log rows: now first, then saved", lr[1].now == true and lr[2].log == true and lr[2].hour > 0)
-- 3.2.10 (idea 2): the gold goal
env.GetMoney = function() return 400000 end
check("no goal", api.goldGoalState() == nil)
api.goldSetGoal(1000000)
local gs = api.goldGoalState()
check("goal: the gold you have does not count", gs and gs.goal == 1000000 and gs.have == 0 and gs.part == 0 and not gs.done)
check("goal per character", ns.db.goldGoals["Me-Realm"] == 1000000 and ns.db.goldGoalBase["Me-Realm"] == 400000)
env.GetMoney = function() return 800000 end
gs = api.goldGoalState()
check("goal: 40g earned of 100g", gs.have == 400000 and math.abs(gs.part - 0.4) < 1e-9 and not gs.done)
env.GetMoney = function() return 300000 end
check("goal: spending more than you earned is 0, not less", api.goldGoalState().have == 0)
env.GetMoney = function() return 1400000 end
check("goal reached", api.goldGoalState().done == true and api.goldGoalState().part == 1)
ns.db.goldGoalBase["Me-Realm"] = nil
check("old goal without a base: counts from now", api.goldGoalState().have == 0)
api.goldSetGoal(nil)
check("goal cleared", api.goldGoalState() == nil)

-- the card in the tracker's slot
local anchor = obj()
local h = api.layoutGoldCard(anchor, 0, 1)
check("card laid out", type(h) == "number" and h > 0)
local glows = 0
api.animGoldRate = function() glows = glows + 1 end
api.goldPaintCard()
check("no glow without new loot", glows == 0)
api.goldOnMoney("You loot 3 Silver")
api.applyLayout = function() api.layoutGoldCard(anchor, 0, 1) end -- (the first loot: another state, so laid out again)
api.goldPaintCard()
api.applyLayout = nil
check("glow when loot comes in", glows == 1)
api.goldPaintCard()
check("glow only once", glows == 1)
-- 3.3.4: the graph's samples: none in the first minute, one each 30 s, 40 at most
do
	local s = api.goldSession()
	local start, idle, graph = s.start, s.idle, s.graph
	s.idle, s.graph, s.start = 0, nil, env.time() - 30
	check("graph: no sample in the first minute", api.goldSample() == false and s.graph == nil)
	s.start = env.time() - 61
	check("graph: then one, not two", api.goldSample() == true and api.goldSample() == false and #s.graph == 1)
	for i = 1, 200 do s.start = s.start - 30; api.goldSample() end
	check("graph: never over 40, the step grows", #s.graph <= 40 and #s.graph >= 20 and s.graph.step > 30)
	check("graph: drawn", pcall(api.goldRefreshContent))
	-- 3.3.4: it was drawn again each second before the first sample; now only with a new sample
	local graphF = api.goldCardParts().graph
	s.idle, s.graph, s.start = 0, nil, env.time() - 30
	api.layoutGoldCard(anchor, 0, 1)
	local n = graphF.draws
	for _ = 1, 5 do api.goldPaintCard(); api.goldRefreshContent() end
	check("graph: not drawn before the first sample", graphF.draws == n)
	s.start = env.time() - 61
	api.goldSample()
	api.layoutGoldCard(anchor, 0, 1)
	check("graph: drawn with the first sample", graphF.draws == n + 1)
	for _ = 1, 5 do api.goldPaintCard(); api.goldRefreshContent() end
	check("graph: not again without a new sample", graphF.draws == n + 1)
	s.start = s.start - 60
	api.goldSample(); api.goldPaintCard()
	check("graph: a new sample draws it", graphF.draws == n + 2)
	s.start, s.idle, s.graph = start, idle, graph
end
-- (user: "To the dungeon card and GPH card, in the rightclick tooltip add an option to change the theme")
do
	local classic, items = true, {}
	api.cardClassic = function() return classic end
	api.cardThemeItem = function(r) r:CreateButton("Original card look", function() end) end
	api.contextMenu = function(o, build)
		build(o, { CreateTitle = function(_, t) items[#items + 1] = t end, CreateButton = function(_, t) items[#items + 1] = t end })
	end
	api.goldSetGoal(100000)
	local new = (function() classic = false; return api.layoutGoldCard(anchor, 0, 1) end)()
	classic = true
	local old = api.layoutGoldCard(anchor, 0, 1)
	check("original look: no graph and no second line, so shorter", old < new - 40)
	check("original look: painted", pcall(api.goldRefreshContent))
	api.goldCardMenu(anchor)
	check("the gold card's right-click menu", items[1] == "Gold per Hour" and items[2] == "Original card look")
	classic = false
	check("back: as before", api.layoutGoldCard(anchor, 0, 1) == new)
	api.goldSetGoal(nil)
	api.cardClassic, api.cardThemeItem, api.contextMenu = nil, nil, nil
end
-- 3.3.4: the card's numbers and states
do
	local two, sum = api.goldAddUp({ 43649, 305551 })
	check("coin and items add up to the sum", two[1] + two[2] == sum and sum == 349200)
	local small, sum2 = api.goldAddUp({ 12, 34 })
	check("small sums: to the copper", small[1] == 12 and small[2] == 34 and sum2 == 46)
	local rowsV = api.goldAddUp({ 128049, 96049, 33049, 48404 }, 100, two[2])
	check("the item rows add up to the items", rowsV[1] + rowsV[2] + rowsV[3] + rowsV[4] == two[2])
	check("gold marks: round steps, 3 at most", api.goldNiceStep(490000) == 200000 and api.goldNiceStep(1000000) == 500000
		and api.goldNiceStep(90) == 50 and api.goldNiceStep(0) == 1)
	-- your best farm in a zone: this character's, by gold an hour
	local db, keep = ns.db, ns.db.goldLog
	local function e(zone, gold, secs, char) return { t = 5, zone = zone, money = gold * 10000, items = 0, secs = secs, kills = 1, char = char or "Me-Realm" } end
	db.goldLog = { e("Felwood", 20, 3600), e("Felwood", 30, 1800), e("Felwood", 90, 3600, "Alt-Realm"), e("The Shaper's Terrace", 7, 3600) }
	check("your best here: from the log, not another character's", api.goldBestLogged("Felwood") == 600000)
	check("your best here: with or without The", api.goldBestLogged("Shaper's Terrace") == 70000)
	check("your best here: none in a new zone", api.goldBestLogged("Winterspring") == nil)
	db.goldLog = keep
	-- the states
	local s = api.goldSession()
	local old = { s.money, s.items, s.kills, s.paused, s.start, s.idle }
	s.money, s.items, s.kills, s.paused, s.start, s.idle = 0, {}, 0, nil, env.time() - 21, 0
	local L = api.goldCardParts()
	local function lay() return api.layoutGoldCard(anchor, 0, 1) end
	local hNew = lay()
	check("just started: says what to do, no number, no graph", api.goldCardState() == "new" and L.start.shown and not L.rate.shown and not L.graph.shown and L.setGoal.shown)
	s.money = 5000
	local hRun = lay()
	check("counting: the number, no graph in the first minute", api.goldCardState() == "run" and L.rate.shown and not L.graph.shown and hRun > hNew)
	s.start = env.time() - 100
	api.goldSample(); lay()
	check("counting: the graph after the first sample", L.graph.shown == true)
	s.paused = env.time()
	lay()
	check("paused: the big play button, no graph", api.goldCardState() == "paused" and L.go.shown and not L.graph.shown)
	s.paused = nil
	env.GetMoney = function() return 0 end
	api.goldSetGoal(100000)
	lay()
	check("a goal: its trail in place of the button", L.goal.shown and not L.setGoal.shown)
	env.GetMoney = function() return 200000 end
	lay()
	check("goal reached: its own panel", api.goldCardState() == "done" and L.done.shown and not L.graph.shown)
	ns.db.goldCollapsed = true
	local hFold = lay()
	check("folded: one row that still shows the number", hFold > 0 and hFold < 70 and L.rate.shown and L.spark.shown and L.foldBar.shown and not L.done.shown
		and api.goldCardFolded() == true)
	ns.db.goldCollapsed = nil
	lay()
	api.goldGoalAgain()
	check("start again: the same goal from zero", api.goldGoal() == 100000 and api.goldGoalState().have == 0)
	api.goldSetGoal(nil)
	env.GetMoney = function() return 0 end
	s = api.goldSession()
	s.money, s.items, s.kills, s.paused, s.start, s.idle = old[1], old[2], old[3], old[4], old[5], old[6]
	lay()
end
-- 3.2.10: the goal reached animates once, when it happens (not at the first paint)
local reached = 0
api.animGoalReached = function() reached = reached + 1 end
env.GetMoney = function() return 900000 end
api.goldSetGoal(100000)
api.layoutGoldCard(anchor, 0, 1)
api.goldPaintGoal()
check("goal not reached: no animation", reached == 0)
env.GetMoney = function() return 1000000 end
api.goldPaintGoal()
check("goal reached: animates once", reached == 1)
api.goldPaintGoal()
check("goal reached: not again", reached == 1)
api.goldSetGoal(nil)
api.goldSetGoal(500000)
api.layoutGoldCard(anchor, 0, 1)
api.goldPaintGoal()
check("a goal set below your gold: no animation", reached == 1)
api.goldSetGoal(nil)
env.IsInInstance = function() return true, "party" end
check("no card in a dungeon", api.layoutGoldCard(anchor, 0, 1) == 0)
-- the gold rows on the Dungeon Card: asked alone in a dungeon, the answer kept for the same dungeon
do
	local members, where = 0, { "party", "Maraudon", 349 }
	env.GetNumGroupMembers = function() return members end
	api.dungeonInstance = function() return where[1], where[2], where[3] end
	local dbody = obj()
	members = 3
	check("in a group: asked too, not about solo", api.goldDungeonQuestion() ~= nil
		and api.goldDungeonQuestion().text == "Track gold per hour in this dungeon?")
	members = 0
	where = {}; api.goldDungeonQuestion(); where = { "raid", "Molten Core", 409 }
	check("a raid: no question", api.goldDungeonQuestion() == nil)
	where = { "party", "Maraudon", 349 }
	local q = api.goldDungeonQuestion()
	check("alone in a dungeon: asked, Yes or No", q and q.gold and #q.choices == 2 and q.choices[1][2] == true)
	ns.db.dungeonGoldAsk = false
	check("setting off: no question", api.goldDungeonQuestion() == nil)
	ns.db.dungeonGoldAsk = nil
	check("no answer yet: no rows", api.dungeonGoldLayout(dbody, 80, 260) == 0)
	local before = api.goldSession()
	q.pick(false)
	check("No: no rows, not asked again, the farm goes on", api.goldDungeonQuestion() == nil and api.dungeonGoldLayout(dbody, 80, 260) == 0
		and api.goldSession() == before)
	clock = clock + 1801
	check("away over 30 minutes: asked again", api.goldDungeonQuestion() ~= nil)
	q.pick(true)
	local farm = api.goldSession()
	check("Yes: a new farm, for this dungeon", farm ~= before and farm.money == 0 and farm.zones.Maraudon == 1)
	local h0 = api.dungeonGoldLayout(dbody, 80, 260)
	check("Yes: the rows on the card", h0 > 30 and api.goldDungeonQuestion() == nil)
	api.goldOnLoot("You receive loot: |cffffffff|Hitem:2589::::::::|h[Linen Cloth]|h|rx4.")
	local laid = 0
	api.applyLayout = function() laid = laid + 1; h0 = api.dungeonGoldLayout(dbody, 80, 260) end
	local h1 = h0
	api.goldRefreshContent(); api.goldRefreshContent()
	check("a new item: one more row, laid out once", laid == 1 and h0 > h1)
	where = {}; clock = clock + 600; api.goldDungeonQuestion()
	where = { "party", "Maraudon", 349 }
	check("back after a reset: the same farm, not asked", api.goldDungeonQuestion() == nil and api.goldDungeonOn() and api.goldSession() == farm)
	api.goldDungeonSet(false); api.goldDungeonSet(true)
	check("hidden and shown by the menu: the farm goes on", api.goldSession() == farm)
	where = { "party", "Uldaman", 70 }
	check("another dungeon: asked", api.goldDungeonQuestion() ~= nil)
	check("the farm before Yes went to the log", #ns.db.goldLog == 2)
	table.remove(ns.db.goldLog, 1)
	api.applyLayout, api.dungeonInstance, env.GetNumGroupMembers = nil, nil, nil
end
env.IsInInstance = function() return false, "none" end
check("back in the world: the rows on their own card", api.layoutGoldCard(anchor, 0, 1) > 30)
api.goldMine("goldCards", false)
check("no card when off", api.layoutGoldCard(anchor, 0, 1) == 0)

-- the bag
local header = obj()
api.ownQuestsHeaderFrame = function() return header end
local layer = obj()
local bagScripts, realCreate = {}, env.CreateFrame
env.CreateFrame = function(...)
	local f = realCreate(...)
	f.SetScript = function(_, k, fn) bagScripts[k] = fn end
	f.GetScript = function(_, k) return bagScripts[k] end
	f.IsMouseOver = function() return false end
	return f
end
api.placeGoldBag(layer)
env.CreateFrame = realCreate
local bag = api.goldBagFrame()
check("bag made", bag ~= nil and bag.shown == true)
check("bag before the layer icon: right after Quests", bag.lastPoint[1] == "LEFT" and bag.lastPoint[2] ~= layer)
api.placeGoldBag(nil)
check("bag after Quests without a layer button", bag.anchoredTo == false and bag.shown == true)
env.IsInInstance = function() return true, "raid" end
api.placeGoldBag(layer)
check("bag hidden in a raid", bag.shown == false)
do -- 3.3.4 (user): the bag stays in a dungeon; its click is for the dungeon card's gold rows
	local oldInst = api.dungeonInstance
	-- (the click starts a new farm and logs the old one: put back after)
	local kept, log = api.goldSession(), {}
	for i, e in ipairs(ns.db.goldLog or {}) do log[i] = e end
	env.IsInInstance = function() return true, "party" end
	api.dungeonInstance = function() return "party", "Gnomeregan", 90 end
	api.placeGoldBag(layer)
	check("bag shown in a dungeon", bag.shown == true)
	ns.db.dungeonBossesHidden = true
	local click = bagScripts.OnClick
	click(bag, "LeftButton")
	check("bag click in a dungeon: the gold rows on, the folded card stays folded", api.goldDungeonOn() and ns.db.dungeonBossesHidden == true)
	ns.db.dungeonBossesHidden = nil
	click(bag, "LeftButton")
	check("again: off", not api.goldDungeonOn())
	api.dungeonInstance = oldInst
	ns.db.goldLog, ns.db.goldDungeons = log, nil
	api.goldMine("goldSessions", kept)
end
env.IsInInstance = function() return false, "none" end
ns.db.goldButton = false
api.placeGoldBag(layer)
check("bag off by setting", bag.shown == false)
ns.db.goldButton = nil

-- Farm rows
ns.goldMobs = {
	[3] = { "Flesh Eater", 24, 25, 1431, 237, 372, 100, "2592:40:60,884:50:50,4306:10:10,790:5:5" },
	[30] = { "Forest Spider", 40, 42, 1429, 392, 701, 100, "4306:90:90" },
}
ns.goldHerbs = { { id = 2447, skill = 1, zones = "Starting zones" }, { id = 3355, skill = 115 } }
local rows = api.goldFarmRows({})
local byId = {}
for _, r in ipairs(rows) do byId[r.id] = r end
do -- (user: "You really would only find 4 black lotus an hour")
	local herbs, ores = ns.goldHerbs, ns.goldOres
	ns.goldOres = { { id = 2775, skill = 1 }, { id = 2776, skill = 1 }, { id = 7911, skill = 1 }, { id = 2770, skill = 1 } }
	ns.goldHerbs = { { id = 13468, skill = 1, zones = "Winterspring" }, { id = 2447, skill = 1, zones = "Westfall" } }
	if api.goldForgetFarm then api.goldForgetFarm() end
	local lotus, common
	local ore = {}
	for _, r in ipairs(api.goldFarmRows({ otherProfs = true })) do
		if r.kind == "ore" then ore[r.id] = r.hour / r.each end
		if r.id == 13468 then lotus = r elseif r.id == 2447 then common = r end
	end
	check("Black Lotus: 2 an hour, a common herb 45", lotus and math.abs(lotus.hour - 2 * lotus.each) < 0.01
		and common and math.abs(common.hour - 45 * common.each) < 0.01)
	local function is(id, n) return ore[id] and math.abs(ore[id] - n) < 0.01 end
	check("silver, gold, truesilver: 10 an hour, copper 45", is(2775, 10) and is(2776, 10) and is(7911, 10) and is(2770, 45))
	ns.goldHerbs, ns.goldOres = herbs, ores
	if api.goldForgetFarm then api.goldForgetFarm() end
end
check("herb row", byId[2447] and byId[2447].kind == "herb" and math.abs(byId[2447].hour - 25 * 1.8 * 100) < 0.01)
check("mob item row", byId[2592] and byId[2592].source == "Flesh Eater")
check("no junk (class 15)", byId[884] == nil)
check("no gear without Rare drops", byId[790] == nil)
check("mob above you left out", byId[4306] and #byId[4306].others == 0 and byId[4306].source == "Flesh Eater")
local all = api.goldFarmRows({ allLevels = true })
local silk
for _, r in ipairs(all) do if r.id == 4306 then silk = r end end
check("All levels: the spider is the best silk", silk and silk.source == "Forest Spider" and #silk.others == 1)
check("sorted by gold an hour", rows[1].hour >= rows[#rows].hour)
local wool = byId[2592]
local pace = 1 + 0.06 * (30 - 25)
check("cautious rate", math.abs(wool.hour - 60 / 102 * 70 * pace * 120) < 0.01)
local rare = api.goldFarmRows({ rare = true })
local gear = false
for _, r in ipairs(rare) do if r.id == 790 then gear = true end end
check("Rare drops: gear shows", gear)
local mob = api.goldFarmRows({ byMob = true })
check("By mob: one row per mob", mob[1].mob ~= nil or mob[2].mob ~= nil)
ns.db.goldOwn = { [3] = { k = 50, i = { [2592] = 30 } } }
api.goldForgetFarm() -- (the kept list: made again in the background in the game)
local function settle() local n = 0 repeat api.goldWarmStep(); n = n + 1 until not api.goldWarmBusy() or n > 5000 end
local own = api.goldFarmRows({})
-- (user: "When I hover my mouse over the Gold Journal on the GPH card, my game lagspikes hard"): the list is kept and
-- made again in the background; a hover only reads it
do
	api.goldForgetFarm()
	api.goldForgetQuality() -- (the kept prices too)
	local asked, oldAP = 0, api.auctionPrice
	api.auctionPrice = function(id) asked = asked + 1; return oldAP(id) end
	local steps = 0
	local cardShown = api.goldCardShown
	api.goldCardShown = function() return true end -- (3.3.1: made only while the card or the journal shows)
	repeat api.goldWarmStep(); steps = steps + 1 until not api.goldWarmBusy() and steps > 1 or steps > 500
	api.goldCardShown = cardShown
	local before = asked
	local again = api.goldFarmRows({})
	check("warm: the background build ran", before > 0 and steps < 500)
	check("warm: a hover reads the kept list (no prices asked)", asked == before and #again > 0)
	again[1] = nil
	check("warm: callers get their own copy", api.goldFarmRows({})[1] ~= nil)
	api.auctionPrice = oldAP
end
for _, r in ipairs(own) do if r.id == 2592 then check("own loot adds to the counts", r.kills == 150) end end
check("gives XP hides grey mobs", #api.goldFarmRows({ givesXP = true }) >= 1)
check("grey level 30", api.goldGrayLevel(30) == 22)

-- 3.2.10: names, kinds and places; the Dungeons box
ns.db.goldOwn = nil
ns.rareSpots = { [1431] = { { 30, "Forest Spider", 40, false, {} } } }
ns.goldMobs = {
	[3] = { "Flesh Eater", 24, 25, 1431, 237, 372, 100, "2592:40:60" },
	[30] = { "Forest Spider", 24, 25, 1431, 392, 701, 100, "4306:90:90" },
	[598] = { "", 0, 0, 0, 0, 0, 100, "2589:60:60" },
	[11947] = { "", 0, 0, 1459, 0, 0, 100, "2318:60:60" },
}
env.C_TooltipInfo = { GetHyperlink = function(link)
	if link:find("%-598%-") then return { lines = { { leftText = "Defias Miner" } } } end
end }
env.C_Map = { GetMapInfo = function(m) return { name = m == 1431 and "Duskwood" or m == 1459 and "Alterac Valley" or "?", mapType = 3 } end }
api.goldForgetMobs()
local function find(list, id) for _, r in ipairs(list) do if r.id == id then return r end end end
local named = api.goldFarmRows({})
check("empty name: the game's name", find(named, 2589) and find(named, 2589).source == "Defias Miner")
check("no map: an instance mob", find(named, 2589).where == "Instance")
check("rare spot mob: Rare", find(named, 4306) and find(named, 4306).where == "Rare")
check("a world mob: World", find(named, 2592) and find(named, 2592).where == "World")
check("Alterac Valley: Battleground", find(named, 2318) and find(named, 2318).where == "Battleground" and find(named, 2318).zone == "Alterac Valley")
check("no level 0", find(named, 2589).lmin == nil)
check("source text", api.goldSourceText("Rare", "Lord Maldazzar"):find("Rare:|r Lord Maldazzar", 1, true) ~= nil)
local noDung = api.goldFarmRows({ hideDungeons = true })
check("Dungeons off: instance and battleground mobs hidden", find(noDung, 2589) == nil and find(noDung, 2318) == nil and find(noDung, 2592) ~= nil)
-- Questie: the dungeon by its area
env.C_TooltipInfo = nil
api.questieOn = function() return true end
api.questieNpc = function(id) if id == 598 then return { name = "Defias Miner", minLevel = 17, maxLevel = 18, rank = 0 } end end
api.questieGet = function(kind, id, field) if id == 598 and field == "zoneID" then return 1581 end end
api.questieIsInstanceArea = function(a) return a == 1581 end
api.questieZoneName = function(a) return a == 1581 and "The Deadmines" or nil end
api.goldForgetMobs()
local q = find(api.goldFarmRows({}), 2589)
check("Questie: the dungeon and its name", q and q.where == "Dungeon" and q.zone == "The Deadmines" and q.lmin == 17)
-- a mob not in the game yet is no farm
do
	local price, cl, own = prices[7082], class[7082], ns.db.goldOwn
	prices[7082], class[7082], ns.db.goldOwn = 1000, 7, nil
	ns.goldMobs[14455] = { "Whirling Invader", 57, 58, 1451, 309, 191, 14, "7082:8:8" }
	api.goldForgetMobs()
	check("not in the game yet: hidden", find(api.goldFarmRows({ allLevels = true }), 7082) == nil)
	ns.db.goldOwn = { [14455] = { k = 1, i = { [7082] = 1 } } }
	api.goldForgetMobs()
	check("looted by you: shown", find(api.goldFarmRows({ allLevels = true }), 7082) ~= nil)
	ns.goldMobs[14455], prices[7082], class[7082], ns.db.goldOwn = nil, price, cl, own
	api.goldForgetMobs()
end
-- a checked drop count replaces the shared one; your own kills add to it
do
	local price, cl, own = prices[2091], class[2091], ns.db.goldOwn
	prices[2091], class[2091] = 1000, 7
	ns.goldMobs[832] = { "Dust Devil", 17, 19, 1436, 428, 460, 460, "2091:128:128" }
	api.goldForgetMobs()
	local dd = find(api.goldFarmRows({}), 2091)
	check("checked drops: 6 of 52, not 128 of 460", dd and dd.kills == 52 and math.abs(dd.chance - 6 / 52) < 1e-9)
	ns.db.goldOwn = { [832] = { k = 8, i = { [2091] = 2 } } }
	api.goldForgetMobs()
	dd = find(api.goldFarmRows({}), 2091)
	check("checked drops: your own kills add", dd and dd.kills == 60 and math.abs(dd.chance - 8 / 60) < 1e-9)
	ns.goldMobs[832], prices[2091], class[2091], ns.db.goldOwn = nil, price, cl, own
	api.goldForgetMobs()
end
-- 3.2.10 (user's tooltip "Where: Kalimdor"): a continent map is no zone
prices[2770], class[2770] = 200, 7
ns.goldMobs[4] = { "Stone Guardian", 24, 25, 1414, 500, 500, 100, "2770:60:60" }
api.goldForgetMobs()
local oldInfo = env.C_Map.GetMapInfo
env.C_Map.GetMapInfo = function(m) if m == 1414 then return { name = "Kalimdor", mapType = 2 } end return oldInfo(m) end
env.Enum = { UIMapType = { Cosmic = 0, World = 1, Continent = 2, Zone = 3, Dungeon = 4 } }
api.questieGet = function(kind, id, field) if id == 4 and field == "zoneID" then return 17 end if id == 598 and field == "zoneID" then return 1581 end end
local oldZone = api.questieZoneName
api.questieZoneName = function(a) if a == 17 then return "The Barrens" end return oldZone(a) end
local sg = find(api.goldFarmRows({}), 2770)
check("continent map: Questie's zone, not Kalimdor", sg and sg.where == "World" and sg.zone == "The Barrens")
api.questieOn = function() return false end
api.goldForgetMobs()
sg = find(api.goldFarmRows({}), 2770)
check("continent map, no Questie: no zone", sg and sg.where == "World" and sg.zone == nil)
api.questieOn = function() return true end
api.questieZoneName = oldZone
ns.goldMobs[4] = nil
-- (user: "Shouldn't these two match, since it's only one source"): a nameless continent-only twin folds into the
-- named mob with a real zone
ns.goldMobs[6560] = { "Stone Guardian", 59, 61, 1449, 621, 457, 2853, "2770:1000:1000" }
ns.goldMobs[272317] = { "", 0, 0, 1414, 0, 0, 263, "2770:150:150" }
env.C_TooltipInfo = { GetHyperlink = function(link)
	if link:find("%-272317%-") then return { lines = { { leftText = "Stone Guardian" } } } end
end }
api.goldForgetMobs()
local gsRow = find(api.goldFarmRows({ allLevels = true }), 2770)
check("twin folded: one source, kills and drops added", gsRow and gsRow.npc == 6560 and gsRow.kills == 2853 + 263
	and #gsRow.others == 0 and math.abs(gsRow.chance - 1150 / 3116) < 1e-9)
ns.goldMobs[6561] = { "Stone Guardian", 50, 52, 1446, 500, 500, 500, "2770:100:100" }
api.goldForgetMobs()
local two = find(api.goldFarmRows({ allLevels = true }), 2770)
check("two named mobs of that name: nothing folded", two and #two.others == 2)
ns.goldMobs[6560], ns.goldMobs[6561], ns.goldMobs[272317] = nil, nil, nil
-- (user: "Check other items for the same duplicate source issue"): named copies on the same map, levels that meet
ns.goldMobs[272307] = { "Legashi Satyr", 55, 55, 1447, 0, 0, 24, "2770:10:10" }
ns.goldMobs[280427] = { "Legashi Satyr", 55, 55, 1447, 0, 0, 76, "2770:30:30" }
ns.goldMobs[6200] = { "Legashi Satyr", 50, 52, 1447, 0, 0, 4569, "2770:50:50" }
api.goldForgetMobs()
local ls = find(api.goldFarmRows({ allLevels = true }), 2770)
local tw = api.goldTwins()
check("same name, same map, levels meet: folded into the most kills", tw.folded[272307] == 280427 and ls and ls.kills ~= nil)
check("same name, same map, levels apart: kept apart", tw.folded[6200] == nil and tw.folded[280427] == nil)
ns.goldMobs[272307], ns.goldMobs[280427], ns.goldMobs[6200] = nil, nil, nil
-- (user: "Check other items for missing zones too"): the dungeon or raid from the data, also without Questie
ns.goldInstances = ns.goldInstances or {}
ns.goldInstances[1581] = "The Deadmines"
ns.goldMobs[90598] = { "Defias Miner", 18, 18, 0, 0, 0, 500, "2770:60:60", 1581 }
api.questieOn = function() return false end
api.goldForgetMobs()
local dm = find(api.goldFarmRows({ allLevels = true }), 2770)
check("data dungeon: Dungeon, The Deadmines", dm and dm.where == "Dungeon" and dm.zone == "The Deadmines")
api.questieOn = function() return true end
ns.goldMobs[90598] = nil
api.goldForgetMobs()
-- (user: "why don't some mobs have a level shown?"): the game's tooltip level
check("level from a tooltip line", api.goldLevelOf("Level 55 Elite") == 55 and api.goldLevelOf("Beast") == nil)
ns.goldMobs[262684] = { "", 0, 0, 1446, 0, 0, 343, "2770:60:60" }
env.C_TooltipInfo = { GetHyperlink = function(link)
	if link:find("%-262684%-") then return { lines = { { leftText = "Emerald Flayer" }, { leftText = "Level 53" } } } end
end }
api.goldForgetMobs()
local ef = find(api.goldFarmRows({ allLevels = true }), 2770)
check("a nameless mob: the game's name and level", ef and ef.source == "Emerald Flayer" and ef.lmin == 53)
ns.goldMobs[262684] = nil
env.C_TooltipInfo = nil
api.goldForgetMobs()
-- 3.2.10 (idea 3): the best farm in your zone
env.C_Map.GetBestMapForUnit = function() return 1431 end
api.goldBestHere(true); settle()
local near, nz = api.goldBestHere(true)
check("best farm here: a Duskwood farm", nz == "Duskwood" and near ~= nil and (near.map == 1431 or near.zone == "Duskwood"))
env.C_Map.GetBestMapForUnit = function() return 9999 end
api.goldBestHere(true); settle()
near = api.goldBestHere(true)
check("best farm here: nothing in an empty zone", near == nil)

-- Craft rows
ns.db.goldRecipes = { ["Me-Realm"] = { [197] = { name = "Tailoring", list = {
	[1] = { n = "Bolt", o = 2996, q = 1, r = { 2589, 2 }, d = 0 },
	[2] = { n = "Old", o = 2589, q = 1, r = { 2447, 1 }, d = 3 },
} } } }
local craft = api.goldCraftRows({})
check("craft row", #craft == 1 and craft[1].id == 2996)
check("craft profit", math.abs(craft[1].profit - (400 * 0.95 - 100)) < 0.01)
check("gray recipes hidden", #craft == 1)
check("gray recipes shown", #api.goldCraftRows({ gray = true }) == 2)
check("has recipes", api.goldHasRecipes())
-- (user: "Winterfall Firewater, Winterfall E'ko, Golden Pearls"): consumables, quest items and clams with a price
class[12820], class[12431], class[7973], class[5000] = 0, 12, 15, 0
prices[12820], prices[12431], prices[7973] = 500, 900, 300
check("farmable: Firewater, E'ko, clam", api.goldFarmable(12820) and api.goldFarmable(12431) and api.goldFarmable(7973))
check("farmable: a consumable with no price is not", not api.goldFarmable(5000))
-- (user: "Add pearl drop rates from clams" / "the underwater clams in STV" / "Any other items"): what a clam holds
prices[13926], prices[4611], prices[7974] = 20000, 1500, 50
class[13926], class[4611], class[7974] = 7, 15, 7
ns.goldOpen = { [7973] = { 1000, false, "7974:990:100,13926:10:100" }, [5759] = { 100, true, "13926:50:100" } }
ns.goldMobs[90001] = { "Clam Murloc", 25, 26, 1446, 500, 500, 1000, "7973:100:100" }
api.goldForgetMobs()
check("open value: 0.99*50 + 0.01*20000", math.abs(api.goldOpenValue(7973) - (0.99 * 50 + 200)) < 0.01)
check("a lockbox is not for a non-rogue", api.goldCanOpen(7973) and not api.goldCanOpen(5759))
local fr = api.goldFarmRows({ allLevels = true })
local pearl, clamRow = find(fr, 13926), find(fr, 7973)
check("a pearl from a murloc, inside the clam", pearl and pearl.via == 7973 and pearl.source == "Clam Murloc"
	and math.abs(pearl.chance - 0.1 * 0.01) < 1e-9)
check("the clam: the better of its price and what it holds", clamRow and math.abs(clamRow.each - math.max(api.goldWorth(7973) or 0, api.goldOpenValue(7973))) < 0.01)
check("chance text", api.goldPct(0.001) == "0.10%" and api.goldPct(0.38) == "38%" and api.goldPct(0.041) == "4.1%")
ns.goldMobs[90001] = nil
-- a world object: the Giant Clam
ns.goldNodes = { { id = 2744, n = "Giant Clam", map = 1434, x = 236, y = 234, spawns = 41, opens = 1000, drops = "4611:996:100" } }
local bp = find(api.goldFarmRows({}), 4611)
check("Giant Clam: Blue Pearl", bp and bp.kind == "node" and bp.where == "Object" and math.abs(bp.hour - 25 * 0.996 * 1500) < 0.01)
ns.goldNodes = nil
-- fishing: needs the skill or Other profs; a fished clam lists its pearl
ns.goldFish = { { map = 1447, spot = 0, n = 1000, skill = 100, drops = "7973:80:80", at = "500:500" } }
check("no Fishing: no fishing rows", find(api.goldFarmRows({}), 7973) == nil)
local fpearl = find(api.goldFarmRows({ otherProfs = true }), 13926)
check("fishing: a pearl inside a fished clam", fpearl and fpearl.kind == "fish" and fpearl.via == 7973
	and math.abs(fpearl.chance - 0.08 * 0.01) < 1e-9)
ns.goldFish, ns.goldOpen = nil, nil
prices[13926], prices[4611], prices[7974] = nil, nil, nil
class[13926], class[4611], class[7974] = nil, nil, nil
-- (user: "Nanaya is in Shaper's Terrace" / "You can't kill a rare 70 times in an hour" / "dungeon bosses at most 5
-- times an hour" / "Defias Enforcer's Chest is missing" / "Advanced Target Dummy")
ns.lootData = { instances = {
	ShapersTerrace = { name = "Shaper's Terrace", content = "Forever Dungeons", lvl = { 55, 58, 60 }, bosses = {
		{ name = "Nanaya", npc = 261809, items = { 280023 } },
		{ name = "Izha'Rel", npc = 253218, items = { 280014 } },
		{ name = "Trash", items = { 287020 } },
	} },
}, drop = { [261809] = { [280023] = 38 }, [253218] = { [280014] = 40 } } }
api.goldForgetLoot(); api.goldForgetMobs()
prices[280023], prices[280014], prices[287020], prices[2771] = 10000, 20000, 50000, 100
class[280023], class[280014], class[287020], class[2771] = 7, 7, 4, 7
ns.goldMobs[261809] = { "Nanaya", 62, 62, 1414, 0, 0, 300, "280023:114:114" }
ns.goldMobs[261770] = { "Azurepetal Trapper", 0, 0, 1414, 0, 0, 100, "2771:50:50" }

ns.goldMobs[90003] = { "The Husky", 30, 30, 1446, 0, 0, 100, "2771:100:100" }
local oldRare = ns.rareSpots
ns.rareSpots = { [1446] = { { 90003, "The Husky", 30, false, {} } } }
api.goldForgetMobs()
local fr2 = api.goldFarmRows({ allLevels = true, rare = true, byMob = true })
local function mobRow(name) for _, r in ipairs(fr2) do if r.mob == name then return r end end end
local na = mobRow("Nanaya")
check("boss: Dungeon in Shaper's Terrace, 5 kills an hour", na and na.where == "Dungeon" and na.zone == "Shaper's Terrace"
	and na.drops[1].kph == 5)
check("new trash mob beside a boss's ID: Shaper's Terrace", api.goldMobMeta(261770, ns.goldMobs[261770]).zone == "Shaper's Terrace")
local hu = mobRow("The Husky")
check("a rare: 2 kills an hour", hu and hu.where == "Rare" and hu.drops[1].kph == 2)
local fr3 = api.goldFarmRows({ allLevels = true, rare = true })
local iz, chest = find(fr3, 280014), find(fr3, 287020)
check("journal boss not in the data: its chance, 5 an hour", iz and iz.journal and math.abs(iz.hour - 0.4 * 5 * 20000) < 0.01)
check("new trash BoE: listed, chance not known", chest and chest.unknown and chest.zone == "Shaper's Terrace")
check("new trash BoE needs Rare drops", find(api.goldFarmRows({ allLevels = true }), 287020) == nil)
check("Dungeons unticked: no journal rows", find(api.goldFarmRows({ allLevels = true, rare = true, hideDungeons = true }), 280014) == nil)
-- (user: "the Advanced Target Dummy is a device you can put down on ground, and then loot"): loot less its cost
ns.goldMobs[2674] = { "Advanced Target Dummy", 37, 37, 1456, 0, 0, 100, "2771:100:100" }
prices[4392] = 40
api.goldForgetMobs()
local dmy
for _, r in ipairs(api.goldFarmRows({ allLevels = true, byMob = true })) do if r.mob == "Advanced Target Dummy" then dmy = r end end
local loot1 = 100 / 102 * 100
check("dummy: profit = loot - cost, 30 an hour", dmy and dmy.dummy == 4392 and math.abs(dmy.each - (loot1 - 40)) < 0.01
	and math.abs(dmy.hour - (loot1 - 40) * 30) < 0.01)
prices[4392] = 500
api.goldForgetMobs()
dmy = nil
for _, r in ipairs(api.goldFarmRows({ allLevels = true, byMob = true })) do if r.mob == "Advanced Target Dummy" then dmy = r end end
check("dummy that loses money: not listed", dmy == nil)
prices[4392], ns.goldMobs[2674] = nil, nil
-- a point on a continent map: the zone under it
ns.goldMobs[218908] = { "Scarlet Crusade Assassin", 40, 40, 1415, 419, 589, 10, "2771:10:10" }
local oldAt, oldGI = env.C_Map.GetMapInfoAtPosition, env.C_Map.GetMapInfo
env.C_Map.GetMapInfo = function(m) if m == 1415 then return { name = "Eastern Kingdoms", mapType = 2 } end return oldGI(m) end
env.C_Map.GetMapInfoAtPosition = function(map, x, y) if map == 1415 and x > 0.4 and y > 0.5 then return { mapID = 1427, name = "Searing Gorge" } end end
api.goldForgetMobs()
local sca = api.goldMobMeta(218908, ns.goldMobs[218908])
check("continent point -> zone under it", sca.zone == "Searing Gorge" and sca.kind == "World")
env.C_Map.GetMapInfoAtPosition, env.C_Map.GetMapInfo, ns.goldMobs[218908] = oldAt, oldGI, nil
api.goldForgetMobs()
ns.goldMobs[261809], ns.goldMobs[261770], ns.goldMobs[90002], ns.goldMobs[90003] = nil, nil, nil, nil
ns.rareSpots, ns.lootData = oldRare, nil
api.goldForgetLoot(); api.goldForgetMobs()
-- (user: "add a new column which shows disenchant value, and if it's profitable"): the average disenchant
local oldInfo2 = env.C_Item.GetItemInfo
env.C_Item.GetItemInfo = function(id)
	if id == 9001 then return "Robe", "|Hitem:9001|h[Robe]|h", 2, 58, 1, "Armor", "", 1, "", "icon", 5, 4 end
	return oldInfo2(id)
end
prices[16204], prices[16203], prices[14344], prices[9001] = 1000, 5000, 20000, 3000
check("disenchant value: green armor, level 58", math.abs((api.goldDisenchantValue(9001) or 0) - 3375) < 0.01)
check("disenchant value: a trade good has none", api.goldDisenchantValue(2996) == nil)
ns.db.goldRecipes["Me-Realm"][197].list[3] = { n = "Robe", o = 9001, q = 1, r = { 2589, 4 }, d = 1 }
local robe
for _, r in ipairs(api.goldCraftRows({})) do if r.id == 9001 then robe = r end end
check("craft row: disenchant beats selling", robe and math.abs(robe.de - 3375) < 0.01 and robe.deProfit == 3375 - 200 and robe.deBest == true)
do
	local v = api.goldJournalView()
	local tab = v.tab
	v.tab = "craft"
	local t = api.goldCellTexts(robe, 60).de
	check("craft row: the column shows the disenchant profit", t:find("+" .. api.goldCoins(3175), 1, true) ~= nil)
	v.tab = tab
end
-- (user: "For disenchanting, show the percentage that the player will make or lose money for each disenchant result." /
-- "Show the enchanting results if player disenchants using an Arcane Salvager."): a green robe, level 58: 1-2 dust 75%,
-- 1-2 essence 22%, 1 shard 3%
do
	local function sum(l) local p = 0 for _, x in ipairs(l) do p = p + x.p end return p end
	local l, b = api.goldDisenchantList(9001), api.goldDisenchantList(9001, true)
	check("disenchant results: 5, their chances make 100%", #l == 5 and math.abs(sum(l) - 1) < 1e-9)
	check("salvager results: a 3 of dust and of essence, still 100%", #b == 7 and math.abs(sum(b) - 1) < 1e-9
		and b[3].n == 3 and b[3].plus and b[6].n == 3 and b[6].plus and b[7].n == 1 and not b[7].plus)
	local v, v2 = api.goldDisenchantValue(9001), api.goldDisenchantValue(9001, true)
	check("salvager: 10-20% more", v2 > v * 1.1 and v2 < v * 1.2)
	local old = env.C_Item.GetItemInfo
	local q, lvl = 3, 50
	env.C_Item.GetItemInfo = function(id) if id == 9001 then return "Robe", "link", q, lvl, 1, "Armor", "", 1, "", "icon", 5, 4 end return old(id) end
	api.goldForgetQuality()
	l = api.goldDisenchantList(9001, true)
	check("salvager: a blue has one sure result, no change", #l == 1 and l[1].p == 1 and l[1].n == 1)
	q = 4
	api.goldForgetQuality()
	l = api.goldDisenchantList(9001, true)
	check("salvager: a purple gives 2-4 shards, no change", #l == 3 and l[3].n == 4 and not l[3].plus)
	env.C_Item.GetItemInfo = old
	api.goldForgetQuality()
	local lines = {}
	local t = setmetatable({ AddLine = function(_, x) lines[#lines + 1] = x end, AddDoubleLine = function(_, x, y) lines[#lines + 1] = x .. " | " .. y end },
		{ __index = function() return function() end end })
	api.goldCraftTip(t, robe)
	local all = table.concat(lines, "\n")
	-- mats 200: one dust (1000) is +800, +400%
	check("tooltip: a result's chance and its profit in %", all:find("38%", 1, true) and all:find("+400%", 1, true) ~= nil)
	check("tooltip: the Salvager part", all:find("With an Arcane Salvager", 1, true) ~= nil and all:find("17%", 1, true) ~= nil)
	check("tooltip: no Salvager price, says so", all:find("not counted", 1, true) ~= nil)
	-- (user: "Count the Arcane Salvager's price in the profit too"): 50s shared by 50 items: 1s each, mats 2s + 1s = 3s
	prices[279985], lines = 5000, {}
	api.goldCraftTip(t, robe)
	all = table.concat(lines, "\n")
	local base, boosted = all:match("^(.-)With an Arcane Salvager(.*)$")
	check("salvager price: one dust is +7s, not +8s", base:find(api.goldCoins(800), 1, true) and boosted:find("+" .. api.goldCoins(700), 1, true) ~= nil
		and not boosted:find("+" .. api.goldCoins(800), 1, true))
	check("salvager price: pays for itself after", boosted:find(("%d items like this"):format(math.ceil(5000 / (v2 - v))), 1, true) ~= nil)
	prices[279985] = nil
	if os.getenv("SHOWTIP") then print(all) end
end
ns.db.goldRecipes["Me-Realm"][197].list[3] = nil
env.C_Item.GetItemInfo = oldInfo2
class[12820], class[12431], class[7973], class[5000] = nil, nil, nil, nil
prices[12820], prices[12431], prices[7973], prices[9001] = nil, nil, nil, nil

-- the journal window opens and draws
api.goldJournalToggle(true)
local win = api.goldJournalFrame()
check("journal made", win ~= nil)
if win and win.s_OnShow then win.s_OnShow() end
api.goldJournalRefresh()
-- sort and filter by the column titles
api.goldSetSort("lvl", true)
api.goldJournalForget()
api.goldJournalRefresh()
-- (user: "Still lagspikes when changing tick boxes, and opening."): a new tick makes no list while you wait
do
	api.goldForgetFarm()
	api.goldJournalForget()
	api.goldJournalRefresh()
	check("tick: no list made while you wait", api.goldWarmBusy() and api.goldFarmRowsReady(ns.db.goldOpts or {}) == nil)
	check("tick: the journal says it is updating", tostring(win.foot and win.foot.text or ""):find("Updating") ~= nil)
	settle()
	check("tick: the background made it and the journal shows it", not tostring(win.foot and win.foot.text or ""):find("Updating")
		and tostring(win.pages and win.pages.text or ""):find("of") ~= nil)
end
-- 3.3.1 (user's StutterAlert report): the list is only made while it is wanted, and items are asked for slowly
do
	local Q, oldShown, oldCard = api.goldItemQueue, api.goldJournalShown, api.goldCardShown
	api.goldJournalShown = function() return false end
	api.goldCardShown = function() return false end
	api.goldForgetFarm()
	api.goldWarmStep()
	check("idle: no list is made while nothing shows it", not api.goldWarmBusy())
	local asked, loaded, realInfo = {}, {}, env.C_Item.GetItemInfo
	env.C_Item.RequestLoadItemDataByID = function(id) asked[#asked + 1] = id end
	env.C_Item.IsItemDataCachedByID = function(id) return loaded[id] == true end
	api.goldForgetQuality()
	for id = 900001, 900030 do api.goldItemText(id) end
	check("items: none asked for at once", #asked == 0 and #Q.queue == 30)
	Q.pump()
	check("items: 10 a step, the last wanted first", #asked == 10 and asked[1] == 900030)
	loaded[900030] = true
	Q.came(900030, true)
	check("items: what came is kept", Q.info[900030] ~= nil)
	Q.came(900029, false)
	api.goldItemText(900029)
	Q.pump(); Q.pump(); Q.pump()
	local n = 0
	for _, id in ipairs(asked) do if id == 900029 then n = n + 1 end end
	check("items: one the game does not have is asked for once", n == 1 and #asked == 30)
	-- one that never comes: twice, then no more
	for _ = 1, 4 do clock = clock + 31; api.goldItemText(900001); Q.pump() end
	n = 0
	for _, id in ipairs(asked) do if id == 900001 then n = n + 1 end end
	check("items: one that never comes is asked for twice", n == 2)
	local list = {}
	for i = 1, 777 do list[i] = { (i * 7919) % 1009 } end
	list = Q.sort(list, function(a, b) return a[1] < b[1] end)
	local sorted = #list == 777
	for i = 2, #list do if list[i][1] < list[i - 1][1] then sorted = false end end
	check("sort: in order", sorted)
	-- with a clock: a step stops near its time, however dear a price is
	env.C_Item.IsItemDataCachedByID, env.C_Item.RequestLoadItemDataByID = nil, nil
	api.goldForgetQuality()
	clock = clock + 400
	local ms, worst, oldAP, steps = 0, 0, api.auctionPrice, 0
	env.debugprofilestop = function() return ms end
	api.auctionPrice = function(id) ms = ms + 1; return oldAP(id) end
	api.goldCardShown = function() return true end
	api.goldForgetFarm()
	repeat
		local t0 = ms
		api.goldWarmStep()
		worst, steps = math.max(worst, ms - t0), steps + 1
	until not api.goldWarmBusy() or steps > 5000
	check("warm: a step never goes far over its time", steps > 1 and steps < 5000 and worst <= 3)
	env.debugprofilestop, api.auctionPrice = nil, oldAP
	api.goldJournalShown, api.goldCardShown = oldShown, oldCard
end
local kinds = {}
for _, v in ipairs(api.goldFilterValues("source")) do kinds[v.v] = v.n end
check("filter values: the source kinds", kinds.Dungeon == 1 and kinds.Rare == 1)
api.goldSetFilter("source", "Rare")
api.goldJournalRefresh()
check("filter: only the rare", win.pages and win.pages.text == "1-1 of 1")
api.goldSetFilter("source", nil)
api.goldJournalRefresh()
check("filter cleared", win.pages.text ~= "1-1 of 1")
-- 3.2.10 (user: the concept drawing, "Yes, build it"): tiles, chips, row bars
check("tiles: three, the first is the best for you now", #win.tiles == 3 and win.tiles[1].label.text == "Best for you now")
check("tiles: this session", win.tiles[2].label.text:find("This session", 1, true) ~= nil)
check("tiles: the best farm in your zone", win.tiles[3].label.text:find("Best farm in", 1, true) == 1)
check("chips: the Farm tab picked", win.farmBtn.on == true and win.craftBtn.on == false and win.logBtn.on == false)
check("chips: By item picked", win.byItem.on == true and win.byMob.on == false)
-- 3.3.4: "Best for you now" was the first row of the list, so a sort by Item or Zone showed another farm
do
	local v = api.goldJournalView()
	local function rowsOf() local l = api.goldFarmRowsReady(ns.db.goldOpts or {}) return l end
	local top
	for _, r in ipairs(rowsOf()) do if not r.unknown and (not top or r.hour > top.hour) then top = r end end
	for _, key in ipairs({ "item", "zone", "lvl", "hour" }) do
		for _, asc in ipairs({ true, false }) do
			api.goldSetSort(key, asc or nil)
			api.goldJournalForget(); api.goldJournalRefresh()
			check("best for you now: right when sorted by " .. key, win.tiles[1].pickRow and win.tiles[1].pickRow.hour == top.hour)
		end
	end
	check("the page: shows the best when nothing is picked", win.farmPage.farm and win.farmPage.farm.hour == top.hour)
	local other
	for _, r in ipairs(win.rows) do if type(r.row) == "table" and r.row.hour ~= top.hour then other = r end end
	other.s_OnClick(other)
	check("a click on a row: its page", win.farmPage.farm == other.row)
	api.goldSetFilter("zone", "no such zone"); api.goldJournalRefresh()
	check("a filter hides the picked farm: its page goes", v.pick == nil)
	api.goldSetFilter("zone", nil); api.goldJournalRefresh()
	-- by craft
	v.tab = "craft"
	local best
	for _, r in ipairs(api.goldCraftRows({ gray = true })) do if r.profit and not r.missing and (not best or r.profit > best) then best = r.profit end end
	local was = ns.db.goldOpts.gray
	for _, key in ipairs({ "item", "prof", "mats" }) do
		api.goldSetSort(key, true)
		api.goldJournalForget(); api.goldJournalRefresh()
		local row = win.tiles[1].pickRow
		local most
		for _, r in ipairs(win.craftRows) do if type(r.row) == "table" and r.row.profit and not r.row.missing and (not most or r.row.profit > most) then most = r.row.profit end end
		check("most profitable craft: right when sorted by " .. key, row and row.profit == most and best ~= nil)
	end
	api.goldSetSort(nil)
	ns.db.goldOpts.gray = was
	v.tab = "farm"
	api.goldSetSort(nil)
	-- the order menu: every column to sort by, and the filters
	local texts = {}
	api.goldSortMenu(win.sort)
	for _, e in ipairs(made.ForeverTrackerPlusGoldFilter.list) do texts[#texts + 1] = e[1] end
	local all = table.concat(texts, "\n")
	for _, name in ipairs({ "Item", "Type", "Best source", "Chance", "Each", "Est. /hour", "Zone" }) do
		check("order menu: sort by " .. name, all:find("Sort: " .. name, 1, true) ~= nil)
	end
	for _, name in ipairs({ "Type", "Best source", "Zone" }) do check("order menu: filter by " .. name, all:find("Only one: " .. name, 1, true) ~= nil) end
	api.goldSortBy("item")
	check("sort: names from A", ns.db.goldOpts.sort_farm == "item" and ns.db.goldOpts.asc_farm == true)
	api.goldSortBy("item")
	check("sort: again, the other way", ns.db.goldOpts.asc_farm == nil)
	api.goldSetSort(nil)
	api.goldJournalForget(); api.goldJournalRefresh()
	-- a page's parts add up to its big number
	local bad = 0
	for _, byMob in ipairs({ false, true }) do
		local o = { byMob = byMob or nil, allLevels = true, otherProfs = true, rare = true }
		for _, r in ipairs(api.goldFarmRows(o)) do
			local sum = 0
			for _, p in ipairs(api.goldPartsOf(r)) do sum = sum + p.hour end
			if not r.unknown and math.abs(sum - (r.hour or 0)) > 1 then bad = bad + 1 end
		end
	end
	check("the page: what one hour gives adds up to the farm's number", bad == 0)
	local lines = {}
	local t = setmetatable({ AddLine = function(_, x) lines[#lines + 1] = x end, AddDoubleLine = function(_, x, y) lines[#lines + 1] = x .. " | " .. y end },
		{ __index = function() return function() end end })
	api.goldFarmTip(t, { id = 2589, journal = true, kills = 10, chance = 0.1, each = 5, hour = 50, kind = "mob", source = "Boss", mob = nil, others = {} })
	local text = table.concat(lines, "\n")
	check("tooltip: names the Gear Finder", text:find("Gear Finder", 1, true) ~= nil and text:lower():find("loot journal", 1, true) == nil)
	-- the log's bars: the oldest first, the one that runs now last, your best always there
	local log = { { now = true, hour = 9 } }
	for i = 1, 20 do log[#log + 1] = { t = 100 - i, hour = i == 20 and 99 or i } end
	local bars, b = api.goldLogBars(log, 7)
	check("log bars: 7, now is last, your best is there", #bars == 7 and bars[7].now and bars[1] == b and b.hour == 99 and bars[2].t < bars[3].t)
	-- Start this farm
	local way, reset, keepW, keepR, keepT = nil, 0, api.addWaypoint, api.goldReset, api.goldCardToggle
	api.goldReset = function() reset = reset + 1 end
	local on
	api.goldCardToggle = function(x) on = x end
	ns.db.goldCollapsed = true
	api.goldStartFarm({ id = 1 })
	check("Start this farm: a new count on the open card", reset == 1 and on == true and ns.db.goldCollapsed == nil and win.shown == false)
	api.goldReset, api.goldCardToggle = keepR, keepT
	api.goldJournalToggle(true)
end
api.goldJournalView().tab = "log"
api.goldJournalRefresh()
check("log tab draws its rows", win.pages.text == "1-2 of 2")
-- 3.2.10 (user: "Add an X to delete logs from log tab in gold journal")
do
	local r1, r2 = win.rows[1], win.rows[2]
	local seen = {}
	for _, r in ipairs({ r1, r2 }) do rawset(r.del, "SetShown", function(self, v) seen[self] = v end) end
	api.goldJournalRefresh()
	local click = r2.del and r2.del.s_OnClick
	check("log X: on the saved farm, not on the running one", r1.row.now and seen[r1.del] == false and seen[r2.del] == true and type(click) == "function")
	r2.del.GetParent = function() return r2 end
	r1.del.GetParent = function() return r1 end
	click(r2.del)
	check("log X: one click deletes nothing", #ns.db.goldLog == 1 and r2.del.armed == r2.row)
	r2.del.s_OnLeave(r2.del)
	click(r2.del)
	check("log X: the mouse left: asks again", #ns.db.goldLog == 1)
	local played
	api.animLogDelete = function(row, refresh, slide) played = row; slide(1); refresh(); slide(0); return true end
	click(r2.del)
	api.animLogDelete = nil
	check("log X: the animation gets its row", played == r2)
	check("log X: the second click deletes it", #ns.db.goldLog == 0 and win.pages.text == "1-1 of 1")
	r1.del.s_OnClick(r1.del); r1.del.s_OnClick(r1.del)
	check("log X: the running farm stays", win.pages.text == "1-1 of 1")
end
-- (user: "junk useless items should not be shown as potential farms."): an Old Skull with a silly auction price
do
	local old, loaded = env.C_Item.GetItemInfo, false
	local SKULL, AXE = 990001, 990002 -- a gray "other" item and a gray weapon
	class[SKULL], class[AXE], prices[SKULL], prices[AXE] = 15, 2, 5033, 9000
	env.C_Item.GetItemInfo = function(id)
		if id ~= SKULL and id ~= AXE then return old(id) end
		if not loaded then return nil end
		return "Old Skull", "link", 0, 10, 1, "Misc", "", 1, "", "icon", 7
	end
	ns.goldMobs[990003] = { "Wind Hollow", 10, 11, 1431, 500, 500, 1000, SKULL .. ":300:300," .. AXE .. ":300:300" }
	api.goldForgetMobs(); api.goldForgetQuality()
	ns.db.goldOpts = { rare = true }
	local function has(id) return find(api.goldFarmRows({ rare = true }), id) ~= nil end
	local cardShown = api.goldCardShown
	api.goldCardShown = function() return true end
	settle()
	check("junk: not loaded yet, left out", not has(SKULL))
	api.goldItemQueue.pump()
	loaded, clock = true, clock + 11
	api.goldItemQueue.came(SKULL, true); api.goldItemQueue.came(AXE, true)
	api.goldWarmStep(); settle()
	api.goldCardShown = cardShown
	check("junk: no gray item once the game loads it", not has(SKULL) and not has(AXE))
	check("junk: worth its vendor price", api.goldWorth(SKULL) == 7)
	-- (user: "Hide white junk items with silly auction prices too.")
	local keep = ns.goldJunk
	class[990004], prices[990004] = 15, 5000
	check("white item: a farm when it has a use", api.goldFarmable(990004, true) == true)
	ns.goldJunk = { [990004] = true }
	api.goldForgetQuality()
	check("white junk: no use, no farm, vendor price", not api.goldFarmable(990004, true) and api.goldWorth(990004) == 5)
	ns.goldJunk, prices[990004] = keep, nil
	check("white junk: Old Skull and vendor food are in the list", loadfile ~= nil and (function()
		local n = {}; assert(loadfile(dir .. "/Tracker/GoldData.lua"))("x", { tracker = n })
		return n.goldJunk[6297] and n.goldJunk[117] and not n.goldJunk[12820] and not n.goldJunk[12431]
	end)() == true)
	ns.goldMobs[990003], prices[SKULL], prices[AXE] = nil, nil, nil
	env.C_Item.GetItemInfo = old
	api.goldForgetMobs(); api.goldForgetQuality()
end
-- (user: "is formula: enchant weapon - crusader being listed as a potential farm?", "Yes, add all 112"): drops under
-- 0.5% a kill are in the data too
do
	local n = {}; assert(loadfile(dir .. "/Tracker/GoldData.lua"))("x", { tracker = n })
	local function rate(npc, item)
		local m = n.goldMobs[npc]
		local d = m and (("," .. m[8]):match("," .. item .. ":(%d+):"))
		return d and tonumber(d) / m[7] or 0
	end
	check("rare recipe: Crusader drops from Scarlet Spellbinders, about 1 in 450", rate(4494, 16252) > 0.0015 and rate(4494, 16252) < 0.0035)
	check("rare recipe: Lionheart Helm is in the data", rate(10184, 12717) > 0 and rate(10184, 12717) < 0.01)
	check("rare gear: Destiny is in the data, very rare", rate(9096, 647) > 0 and rate(9096, 647) < 0.002)
	check("rare mob gear: Lord Sinslayer drops his mace, with a place", rate(7017, 284177) > 0.1 and n.goldMobs[7017][4] == 1439)
	check("rare: a quest boss nobody can farm stays out", n.goldMobs[14457] == nil)
	class[16252], prices[16252] = 9, 3000000
	ns.goldMobs[4494] = n.goldMobs[4494]
	api.goldForgetMobs(); api.goldForgetQuality(); settle()
	check("rare recipe: Crusader is a farm with Rare drops on", find(api.goldFarmRows({ rare = true, allLevels = true }), 16252) ~= nil)
	check("rare recipe: not with Rare drops off", find(api.goldFarmRows({ allLevels = true }), 16252) == nil)
	ns.goldMobs[4494], prices[16252] = nil, nil
	api.goldForgetMobs(); api.goldForgetQuality()
end
-- (user: "Check the other disenchant results for old Classic data too"): blues up to item level 20
do
	local old = env.C_Item.GetItemInfo
	local lvl, cls
	env.C_Item.GetItemInfo = function(id)
		if id == 279896 then return "Deepblaze", "link", 3, lvl, 13, "x", "x", 1, "x", "icon", 1, cls, 1 end
		return old(id)
	end
	local function text(salvager)
		local t = {}
		for _, x in ipairs(api.goldDisenchantList(279896, salvager)) do t[#t + 1] = x.id .. "x" .. x.n .. "@" .. math.floor(x.p * 1000 + 0.5) end
		return table.concat(t, " ")
	end
	lvl, cls = 18, 2
	check("low blue weapon: 2-3 essence, 3-4 dust, rarely a shard", text() == "10940x3@100 10940x4@100 10939x2@375 10939x3@375 10978x1@50")
	check("low blue weapon: a Salvager can give a 4 of essence", text(true):find("10939x4", 1, true) ~= nil)
	lvl, cls = 15, 4
	api.goldForgetQuality()
	check("low blue armor: 2-3 dust or essence, no shard", text() == "10940x2@400 10940x3@400 10938x2@100 10938x3@100")
	lvl = 21
	api.goldForgetQuality()
	check("blue from 21: one shard", text() == "10978x1@1000")
	env.C_Item.GetItemInfo = old
end
-- (user: "Ironfeather Leggings only disenchant into 1 Nexus Crystal.")
do
	local old = env.C_Item.GetItemInfo
	for _, lvl in ipairs({ 56, 61, 76 }) do
		env.C_Item.GetItemInfo = function(id)
			if id == 252486 then return "Ironfeather Leggings", "link", 4, lvl, 56, "Armor", "Leather", 1, "INVTYPE_LEGS", "icon", 1, 4, 2 end
			return old(id)
		end
		api.goldForgetQuality()
		for _, salvager in ipairs({ false, true }) do
			local l = api.goldDisenchantList(252486, salvager)
			check("epic, level " .. lvl .. (salvager and ", Salvager" or "") .. ": always 1 Nexus Crystal", #l == 1 and l[1].id == 20725 and l[1].n == 1 and l[1].p == 1)
		end
	end
	env.C_Item.GetItemInfo = old
end
-- (user: "Add a new tab "World Epic Drops" to show/hide items such as "Plans: Lionheart Helm", "Destiny" etc.")
do
	local old, q = env.C_Item.GetItemInfo, 4
	env.C_Item.GetItemInfo = function(id)
		if id == 647 or id == 12717 then return id == 647 and "Destiny" or "Plans: Lionheart Helm", "link", q, 57, 52, "x", "x", 1, "x", "icon", 1, id == 647 and 2 or 9, 1 end
		return old(id)
	end
	class[647], class[12717], prices[647], prices[12717] = 2, 9, 3000000, 1700000
	ns.goldMobs[990010] = { "Epic Dropper", 10, 11, 1431, 500, 500, 10000, "647:10:10,12717:10:10" }
	local function has(o) api.goldForgetMobs(); return find(api.goldFarmRows(o), 647) ~= nil and find(api.goldFarmRows(o), 12717) ~= nil end
	local function none(o) api.goldForgetMobs(); return find(api.goldFarmRows(o), 647) == nil and find(api.goldFarmRows(o), 12717) == nil end
	api.goldForgetQuality(); settle()
	check("world epics: the tick shows them, without Rare drops", has({ worldEpics = true }))
	check("world epics: Rare drops alone does not", none({ rare = true }))
	q = 3
	api.goldForgetQuality(); settle()
	check("world epics: a blue stays with Rare drops", has({ rare = true }) and none({ worldEpics = true }))
	-- (user: "sometimes names are lost randomly and show as "item N"")
	check("names: kept", api.goldItemText(647):find("Destiny", 1, true) ~= nil)
	env.C_Item.GetItemInfo = function(id) if id == 647 then return nil end return old(id) end
	check("names: still there when the game forgets the item", api.goldItemText(647):find("Destiny", 1, true) ~= nil)
	ns.goldMobs[990010], prices[647], prices[12717] = nil, nil, nil
	env.C_Item.GetItemInfo = old
	api.goldForgetMobs(); api.goldForgetQuality()
	local n = 0
	for _, c in ipairs(api.goldJournalFrame().checks) do if c.tab == "farm" then n = n + 1 end end
	check("world epics: a button in the journal", n == 7)
end
-- 3.3.2 (user: "What is "Instance" for Seeping Wretch?"): every mob of the data has a place
do
	local real = { api = {} }
	assert(loadfile(dir .. "/Tracker/GoldData.lua"))("ForeverTrackerPlus", { tracker = real })
	local oldI = ns.goldInstances
	ns.goldInstances = real.goldInstances
	api.goldForgetMobs(); api.goldForgetLoot()
	local m = api.goldMobMeta(265016, real.goldMobs[265016])
	check("Seeping Wretch: Raid, Hyjal Summit", m.kind == "Raid" and m.zone == "Hyjal Summit" and m.name == "Seeping Wretch")
	local none = 0
	for _, row in pairs(real.goldMobs) do if row[4] == 0 and not row[9] then none = none + 1 end end
	ns.goldInstances = oldI
	api.goldForgetMobs(); api.goldForgetLoot()
	check("no mob without a map or a dungeon", none == 0)
end
-- (user: "Things are showing twice in the Craft section"): the same recipes saved under two professions
do
	local keep, oldT = ns.db.goldRecipes["Me-Realm"], env.C_TradeSkillUI
	local function rec() return { n = "Leggings", o = 2300, q = 1, r = { 2318, 1 }, d = 0 } end
	ns.db.goldRecipes["Me-Realm"] = { [165] = { name = "Leatherworking", list = { [777001] = rec() } }, [333] = { name = "Enchanting", list = { [777001] = rec(), [777002] = { n = "Rod", o = 999998, q = 1, r = { 2318, 1 }, d = 0 } } } }
	local rows = api.goldCraftRows({ gray = true })
	local count, prof = 0, nil
	for _, r in ipairs(rows) do if r.id == 2300 then count = count + 1; prof = r.prof end end
	check("craft: once, under its own profession", count == 1 and prof == "Leatherworking")
	check("craft: a recipe of no known profession stays", #rows == 2)
	-- the window says Enchanting but still gives the Leatherworking recipes
	env.C_TradeSkillUI = { GetAllRecipeIDs = function() return { 777003 } end,
		GetRecipeInfo = function() return { learned = true, name = "Boots", relativeDifficulty = 0 } end,
		GetRecipeSchematic = function() return { outputItemID = 2302, quantityMin = 1, quantityMax = 1, reagentSlotSchematics = {} } end,
		GetBaseProfessionInfo = function() return { professionID = 333, professionName = "Enchanting" } end,
		GetTradeSkillLineForRecipe = function() return 2550, "Leatherworking", 165 end }
	check("craft: recipes of another profession are not saved", api.goldCaptureRecipes() == 0 and ns.db.goldRecipes["Me-Realm"][333].list[777002] ~= nil)
	env.C_TradeSkillUI.GetBaseProfessionInfo = function() return { professionID = 165, professionName = "Leatherworking" } end
	check("craft: saved under their own", api.goldCaptureRecipes() == 1 and ns.db.goldRecipes["Me-Realm"][165].list[777003] ~= nil)
	ns.db.goldRecipes["Me-Realm"], env.C_TradeSkillUI = keep, oldT
end
-- (user: "The gold per hour tracker should be character specific.")
do
	local db, oldName = ns.db, env.UnitName
	local keep = { db.goldSessions, db.goldCards, db.goldDungeons }
	db.goldSessions, db.goldCards, db.goldDungeons = nil, nil, nil
	local function be(name) env.UnitName = function() return name end end
	be("Me")
	api.goldCardToggle(true)
	api.goldOnMoney("You loot 5 Silver")
	local mine = api.goldSession()
	be("Alt")
	check("character: an alt has no farm and no card", api.goldSession() == nil and api.layoutGoldCard({ IsShown = function() return true end }, 0, 1) == 0)
	api.goldOnMoney("You loot 9 Silver")
	api.goldCardToggle(true)
	api.goldOnMoney("You loot 2 Silver")
	check("character: the alt's farm counts its own loot", api.goldSession() ~= mine and api.goldSession().money == 200 and mine.money == 500)
	api.goldReset()
	api.goldCardToggle(false)
	be("Me")
	check("character: the first one keeps its farm and card", api.goldSession() == mine and mine.money == 500 and api.goldMine("goldCards") == true)
	-- a login: the hours away do not count; a paused farm stays as it is
	local before = api.goldElapsed()
	mine.seen = clock
	clock = clock + 36000
	api.goldLoginFarm()
	check("login: the time away does not count", api.goldElapsed() == before)
	clock = clock + 100
	check("login: the time after it does", api.goldElapsed() == before + 100)
	api.goldPause()
	clock = clock + 500
	api.goldLoginFarm()
	api.goldPause()
	check("login: a paused farm adds nothing", api.goldElapsed() == before + 100)
	-- the farm all characters shared before 3.3.3
	db.goldSessions, db.goldCards = nil, nil
	db.goldSession, db.goldCard = { start = clock - 60, money = 7, items = {}, kills = 0 }, true
	api.goldLoginFarm()
	check("old shared farm: the first character to log in gets it", api.goldSession().money == 7 and api.goldMine("goldCards") == true and db.goldSession == nil and db.goldCard == nil)
	be("Alt")
	api.goldLoginFarm()
	check("old shared farm: not the next one", api.goldSession() == nil and api.goldMine("goldCards") == nil)
	env.UnitName = oldName
	db.goldSessions, db.goldCards, db.goldDungeons = keep[1], keep[2], keep[3]
end
-- (user: "If an item barely sells on the auction house ... less than 0.5 daily sale rate; probably not worth to farm.")
do
	local sold = {}
	api.auctionSoldPerDay = function(id) return sold[id] end
	local probe
	for id in pairs(prices) do
		api.goldForgetQuality()
		if api.goldFarmable(id, { rare = true, worldEpics = true }) then probe = id break end
	end
	check("sold per day: a farm to try it on", probe ~= nil)
	sold[probe] = 0.4
	api.goldForgetQuality()
	check("sold per day: 0.4 a day is no farm", not api.goldFarmable(probe, { rare = true, worldEpics = true }))
	sold[probe] = 0.5
	api.goldForgetQuality()
	check("sold per day: 0.5 a day is", api.goldFarmable(probe, { rare = true, worldEpics = true }) and true or false)
	sold[probe] = 0.1
	local keepPrice = prices[probe]
	prices[probe] = 200000
	api.goldForgetQuality()
	check("sold per day: 0.1 a day, but worth 20g: it stays", api.goldFarmable(probe, { rare = true, worldEpics = true }) and true or false)
	prices[probe] = 199999
	api.goldForgetQuality()
	check("sold per day: 0.1 a day, worth less than 20g: no farm", not api.goldFarmable(probe, { rare = true, worldEpics = true }))
	prices[probe] = keepPrice
	sold[probe] = nil
	api.goldForgetQuality()
	check("sold per day: not known: it stays", api.goldFarmable(probe, { rare = true, worldEpics = true }) and true or false)
	api.auctionSoldPerDay = nil
	api.goldForgetQuality()
end
api.goldJournalView().tab = "craft"
api.goldJournalRefresh()
check("journal draws", true)
-- 3.3.4: the clock, crafts with a material of no price, the kept lists
do
	api.goldCardToggle(true); api.goldReset()
	clock = clock + 100
	api.goldCardToggle(false); clock = clock + 5000
	check("clock: a hidden card pauses the farm", api.goldElapsed() == 100)
	api.goldCardToggle(true); clock = clock + 10
	check("clock: shown again, it goes on", api.goldElapsed() == 110)
	api.goldPause(); api.goldCardToggle(false); api.goldCardToggle(true)
	check("clock: your own pause stays", api.goldSession().paused ~= nil)
	api.goldPause()
	local e = api.goldElapsed()
	api.goldClockTick(); env.UnitIsAFK = function() return true end
	clock = clock + 60; api.goldClockTick()
	check("clock: time away (AFK) does not count", api.goldElapsed() == e)
	env.UnitIsAFK = nil
	clock = clock + 5; api.goldClockTick()
	check("clock: back again, it counts", api.goldElapsed() == e + 5)
	local keep = ns.db.goldRecipes["Me-Realm"]
	ns.db.goldRecipes["Me-Realm"] = { [197] = { name = "Tailoring", list = { [1] = { n = "Bolt", o = 2996, q = 1, r = { 2589, 2 }, d = 0 },
		[2] = { n = "Unknown mats", o = 9001, q = 1, r = { 987654, 5 }, d = 0 } } } }
	local oldPrice = prices[9001]
	prices[9001], prices[2996], prices[2589] = 90000, prices[2996] or 400, prices[2589] or 50
	api.goldForgetQuality()
	local rows = api.goldCraftRows({})
	prices[9001] = oldPrice
	check("craft: a material with no price: last, though it looks better", #rows == 2 and rows[1].id == 2996 and rows[2].missing
		and rows[2].profit > rows[1].profit)
	ns.db.goldRecipes["Me-Realm"] = keep
	api.goldForgetFarm()
	api.goldFarmRows({})
	local was = env.UnitLevel
	env.UnitLevel = function() return 33 end
	api.goldFarmRows({})
	local n = 0
	for _ in pairs(api.goldFarmCache()) do n = n + 1 end
	check("lists of another level are let go", n == 1)
	env.UnitLevel = was
end

print(pass and "ALL OK" or "SOME FAILED")
if not pass then os.exit(1) end
