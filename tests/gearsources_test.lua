-- 3.2.6: gear sources on the character sheet (GearSources.lua; user: "Gear sources on the character sheet (disabled
-- at level 60)"): hover a slot: the better dungeon drops for it, best first, with the boss and dungeon; off at 60.
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end

local level = 30
local clock, timers, missing = 0, {}, {}
local loaded = true
local LOC = { [1] = "INVTYPE_HEAD", [2] = "INVTYPE_HEAD", [3] = "INVTYPE_HEAD", [4] = "INVTYPE_HEAD", [5] = "INVTYPE_CHEST",
	[6] = "INVTYPE_HEAD", [7] = "INVTYPE_HEAD", [8] = "INVTYPE_HEAD" }
local MINL = { [1] = 25, [2] = 28, [3] = 50, [4] = 30, [5] = 30, [6] = 26, [7] = 27, [8] = 60 }
local GAIN = { [1] = 10, [2] = 30, [3] = 99, [4] = 0, [5] = 20, [6] = 5, [7] = 2, [8] = 40 }
local hooks = {}
local tip
local function button(name)
	return { HookScript = function(self, s, fn) hooks[name] = function() tip.owner = self; fn(self) end end }
end
local lines = {}
tip = {
	AddLine = function(_, t) lines[#lines + 1] = t end,
	AddDoubleLine = function(_, a, b) lines[#lines + 1] = a .. " | " .. b end,
	Show = function() end, GetOwner = function(self) return self.owner end,
}
local db = { gearTipFull = true } -- (the whole lines; the short ones: "short:" below)
local ns = { api = {}, onLogin = {}, db = db }
local api = ns.api
ns.lootData = { instances = {
	SFK = { name = "Shadowfang Keep", lvl = { 22, 24, 30 }, bosses = {
		{ name = "Arugal", items = { 1, 2, 5 } }, { name = "Rethilgore", items = { 4, 6, 7, 1 } } } },
	Strat = { name = "Stratholme", lvl = { 58, 60, 60 }, bosses = { { name = "Baron", items = { 3 } } } },
	MC = { name = "Molten Core", bosses = { { name = "Rag", items = { 8 } } } },
} }
api.lootItemInfo = function(id) if loaded then return { name = "Item" .. id, link = "[Item" .. id .. "]", minLevel = MINL[id] } end end
api.itemUpgradeGain = function(link) return GAIN[tonumber(link:match("Item(%d+)"))] end
local env = setmetatable({
	IsShiftKeyDown = function() return true end,
	CreateFrame = function() return setmetatable({}, { __index = function() return function() end end }) end,
	UnitLevel = function() return level end, GetTime = function() return clock end,
	C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end },
	GetItemInfoInstant = function(id) return id, nil, nil, LOC[id] end,
	GameTooltip = tip,
	CharacterHeadSlot = button("CharacterHeadSlot"), CharacterChestSlot = button("CharacterChestSlot"),
}, { __index = _G })
env._G = env
assert(loadfile(dir .. "/Tracker/GearSources.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
for _, fn in ipairs(ns.onLogin) do fn() end

local list = api.gearSourcesFor(1)
check("head: better drops only, best first (no gain, too high level, a raid: left out)", #list == 4
	and list[1].id == 2 and list[2].id == 1 and list[3].id == 6 and list[4].id == 7)
check("each with its boss and dungeon", list[1].boss == "Arugal" and list[1].inst == "Shadowfang Keep")
check("an item two bosses drop: once", (function() local n = 0 for _, x in ipairs(list) do if x.id == 1 then n = n + 1 end end return n == 1 end)())
check("chest: its own items", #api.gearSourcesFor(5) == 1 and api.gearSourcesFor(5)[1].id == 5)
hooks.CharacterHeadSlot()
local t = table.concat(lines, "\n")
check("hover the head slot: the heading, the top 3 and the gain", t:find("Better dungeon drops", 1, true)
	and t:find("+30", 1, true) and t:find("Arugal (Shadowfang Keep)", 1, true) and t:find("and 1 more", 1, true) ~= nil)
check("3 at most", select(2, t:gsub("|cff5fd068", "")) == 3)
lines = {}
db.gearSourcesTip = false
hooks.CharacterHeadSlot()
check("switched off: no lines", #lines == 0)
db.gearSourcesTip = nil
-- level 60: your spec's best items from our lists
level = 60
api.gearSourcesForget()
check("level 60, no list: the better drops, raids too", (function()
	for _, x in ipairs(api.gearSourcesFor(1)) do if x.inst == "Molten Core" then return true end end end)() == true)
local worn = { [1] = 7 }
env.GetInventoryItemID = function(_, slot) return worn[slot] end
local oldOurBis = api.ourBisFor
api.ourBisFor = function() return { 3, 7, 99 }, "level-60 list" end
api.lootSources = function(id) if id == 3 then return { { boss = "Baron", inst = "Stratholme" } } end end
lines = {}
hooks.CharacterHeadSlot()
t = table.concat(lines, "\n")
check("level 60: your spec's best items, where they drop, what you wear", t:find("Best in slot for your spec", 1, true)
	and t:find("[Item3] | Source - Baron (Stratholme)", 1, true) and not t:find("(SpecBisTooltip)", 1, true) and t:find("[Item7] |TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:12:12:0:0|t | |cff5fd068You wear it", 1, true)
	and t:find("source not known", 1, true) and not t:find("Better dungeon drops", 1, true) ~= nil)
worn = {}
api.ourBisFor = oldOurBis
lines = {}
level = 30
api.gearSourcesForget()
loaded = false
MINL[10], GAIN[10], LOC[10] = 25, 0, "INVTYPE_HEAD" -- (an item not read before)
table.insert(ns.lootData.instances.SFK.bosses[1].items, 10)
local _, pending = api.gearSourcesFor(1)
check("item data still loading: says so, not kept", pending == true)
hooks.CharacterHeadSlot()
check("the loading line", table.concat(lines, "\n"):find("Reading items", 1, true) ~= nil)
-- 3.3.2 (user: "The better dungeon loot line is constantly updating")
local realInfo, redraws = api.lootItemInfo, 0
tip.IsShown = function() return true end
tip.RefreshData = function() redraws = redraws + 1 end
tip.owner = nil
local function tick() clock = clock + 0.6; local l = timers; timers = {}; for _, fn in ipairs(l) do fn() end end
loaded = true
api.lootItemInfo = function(id) if id ~= 10 then return realInfo(id) end end
clock = clock + 1
lines = {}
api.gearSourcesLines(tip, 1, 1)
t = table.concat(lines, "\n")
check("part of the list read: no items shown yet", t:find("Reading items", 1, true) and not t:find("+10", 1, true))
tick()
check("still reading: no redraw", redraws == 0)
api.lootItemInfo = realInfo
tick(); tick(); tick()
check("all read: drawn again once", redraws == 1)
check("loaded later: the list comes", #api.gearSourcesFor(1) == 4)
table.remove(ns.lootData.instances.SFK.bosses[1].items)
loaded = false
clock = clock + 31
local again, wait2 = api.gearSourcesFor(1)
check("the game drops the items' data: the list stays", #again == 4 and not wait2)
loaded = true
api.gearSourcesForget()
MINL[9], GAIN[9], LOC[9] = 25, 1, "INVTYPE_HEAD"
table.insert(ns.lootData.instances.SFK.bosses[1].items, 9)
api.lootItemInfo = function(id) if id ~= 9 then return realInfo(id) end end
api.lootItemMissing = function(id) return missing[id] end
check("an unread item: waits", select(2, api.gearSourcesFor(1)) == true)
missing[9] = true
clock = clock + 1
check("an item the game does not have: not waited for", select(2, api.gearSourcesFor(1)) == false and #api.gearSourcesFor(1) == 4)
missing[9] = nil
api.gearSourcesForget()
api.gearSourcesFor(1)
clock = clock + 13
check("an item that never comes: waits 12 seconds at most", select(2, api.gearSourcesFor(1)) == false)
table.remove(ns.lootData.instances.SFK.bosses[1].items)
api.lootItemInfo, api.lootItemMissing = realInfo, nil
api.gearSourcesForget()
tip.IsShown, tip.RefreshData = nil, nil
-- (user: "The gear finder should source upgrades from our bis lists, then our bis alternative lists; not stat weights.")
api.ourPreRaidTiers = function(slot) if slot == 1 then return { 2 }, { 6, 3, 2 } end end
level = 40
local gl, from = api.gearListFor(1)
check("gear list under 60: our pre-raid pick is the best in slot, then its alternatives, no repeats", #gl == 3
	and gl[1].id == 2 and gl[1].tier == "bis" and gl[2].id == 6 and gl[2].tier == "alt" and gl[3].id == 3
	and from == "pre-raid list")
level = 60
api.ourBisFor = function() return { 3, 7 }, "level-60 list" end
gl, from = api.gearListFor(1)
check("gear list at 60: the best in slot, then our pre-raid pick and list as alternatives", #gl == 4
	and gl[1].id == 3 and gl[1].tier == "bis" and gl[2].id == 7 and gl[3].id == 2 and gl[3].tier == "alt"
	and gl[4].id == 6 and from == "level-60 list")
-- 3.2.10 (user: "Add a checkbox to show/hide pvp items, and items that require a reputation. If theyre BIS, show the
-- next option as BIS now."): 3 and 7 are PvP, 2 needs a reputation
do
	local oldP, oldR = api.lootItemPvp, api.lootItemNeedsRep
	api.lootItemPvp = function(id) return id == 3 or id == 7 end
	api.lootItemNeedsRep = function(id) return id == 2 end
	ns.db.gearHidePvp = true
	gl = api.gearListFor(1)
	check("PvP items off: both best in slot leave; the next two stand in as best in slot", #gl == 2
		and gl[1].id == 2 and gl[1].tier == "bis" and gl[1].standIn and gl[2].id == 6 and gl[2].tier == "bis")
	-- (user: "BIS Tooltips still show pvp or reputation items when the gearfinder has them disabled.")
	local tb = api.gearTipBis(1)
	check("PvP items off: the tooltip's best in slot follows (no PvP item, the stand-ins)", tb and #tb == 2
		and tb[1].id == 2 and tb[2].id == 6)
	ns.db.gearHideRep = true
	gl = api.gearListFor(1)
	check("PvP and reputation items off: only 6 is left, as best in slot", #gl == 1 and gl[1].id == 6 and gl[1].tier == "bis"
		and api.gearHideKey() == "pr")
	ns.db.gearHidePvp, ns.db.gearHideRep = nil, nil
	check("both on: the whole list", #api.gearListFor(1) == 4 and api.gearHideKey() == "")
	tb = api.gearTipBis(1)
	check("both on: the tooltip shows the list's own best in slot", tb and #tb == 2 and tb[1].id == 3 and tb[2].id == 7)
	api.lootItemPvp, api.lootItemNeedsRep = oldP, oldR
end
api.ourBisFor, api.ourPreRaidTiers = oldOurBis, nil
check("gear list: no lists: empty", #api.gearListFor(1) == 0)
-- 3.2.6 (user: "These should be in all gear tooltips, not just in the character pane.")
do
	local seen
	local old = api.gearSourcesLines
	api.gearSourcesLines = function(_, slot) seen = slot end
	tip.owner = { GetName = function() return "ContainerFrame1Item3" end }
	seen = nil; api.gearItemTipLines(tip, 5)
	check("any gear tooltip: the lines of its slot (a bag item: chest)", seen == 5)
	tip.owner = { GetName = function() return "CharacterChestSlot" end }
	seen = nil; api.gearItemTipLines(tip, 5)
	check("the character pane's slot: not twice (its own hook adds them)", seen == nil)
	tip.owner = nil
	seen = nil; api.gearItemTipLines(tip, 999)
	check("not gear: nothing", seen == nil)
	db.gearItemTip = false
	tip.owner = nil
	seen = nil; api.gearItemTipLines(tip, 5)
	check("item tooltips off (Keep theirs): nothing", seen == nil)
	db.gearItemTip = nil
	api.gearSourcesLines = old
end
-- 3.2.6 (user: spec icons, other specs and classes, "Source - ", drop %, Tier 0.5 quest, Reals vendor)
do
	ns.lootData.bis = {
		DRUID = { ["Feral DPS"] = { trinket1 = { -50, 51 } }, ["Feral Tank"] = { trinket1 = { -52, 50 } }, Balance = { trinket1 = { 53 } } },
		ROGUE = { Combat = { trinket1 = { -50 } }, Subtlety = { trinket1 = { 50 } } },
		WARRIOR = { Fury = { trinket1 = { -50 } } },
	}
	api.ourBisSpecsOf = function(c)
		return ({ DRUID = { "Balance", "Restoration", "Feral DPS", "Feral Tank" }, ROGUE = { "Assassination", "Combat", "Subtlety" },
			WARRIOR = { "Arms", "Fury", "Protection" } })[c] or {}
	end
	api.ourBisSpecs = function() return api.ourBisSpecsOf("DRUID") end
	env.UnitClass = function() return "Druid", "DRUID", 11 end
	api.ourBisSpec = function() return "DRUID", "Feral DPS" end
	api.ourBisFor = function() return { 50, 61, 62 }, "level-60 list" end
	level = 60
	api.gearSourcesForget()
	env.GetInventoryItemID = function(_, slot) return slot == 13 and 70 or nil end
	api.lootSources = function(id)
		if id == 50 then return { { boss = "Drakk", inst = "UBRS", npc = 9, key = "UBRS" } } end
		if id == 62 then return { { reals = 30 } } end
	end
	api.lootDropChance = function(npc, id) if npc == 9 and id == 50 then return 12.5 end end
	ns.t05Prereq = { [61] = { 1, 1, "DRUID" } }
	api.lootOwned = function() return false end
	lines = {}
	api.gearSourcesLines(tip, 13, 50)
	local t = table.concat(lines, "\n")
	check("tooltip: your spec's icon left of each item; Source - with the drop %", t:find("|T132115:16:16:0:0|t [Item50]", 1, true) and t:find("0:0|t | Source - Drakk (UBRS) 13%", 1, true) ~= nil)
	check("tooltip: Tier 0.5 piece: Source - Quest: 0.5 Dungeon Chain", t:find("[Item61] | Source - Quest: 0.5 Dungeon Chain", 1, true) ~= nil)
	check("tooltip: Reals: Source - Pix Xizzix: Tarnished Undermine Reals, the amount and an icon",
		t:find("[Item62] | Source - Pix Xizzix: Tarnished Undermine Reals 30 |T", 1, true) ~= nil)
	local a, b = t:find("Other specs that use this:", 1, true), t:find("Other classes that use this:", 1, true)
	check("tooltip: other specs (Feral Tank - Alternative), then other classes, one line per spec with BIS or Alternative", a and b and a < b
		and t:find("|T132276:16:16:0:0|t Feral Tank | Alternative", 1, true) and t:find("|T132282:16:16:0:0|t Rogue | Combat - BIS", 1, true)
		and t:find("|T132320:16:16:0:0|t Rogue | Subtlety - Alternative", 1, true)
		and t:find("|T132347:16:16:0:0|t Warrior | Fury - BIS", 1, true) ~= nil)
	check("tooltip: a blank line before each part", t:find(" \nOther specs", 1, true) and t:find(" \nOther classes", 1, true) ~= nil)
	api.ourBisSpec = function() return "DRUID", "Feral DPS + Feral Tank" end
	lines = {}
	api.gearSourcesLines(tip, 13, 50)
	t = table.concat(lines, "\n")
	check("Feral DPS + Feral Tank: only the icon of the list it is best in slot on (an alternative on Feral Tank: no bear icon)",
		t:find("|T132115:16:16:0:0|t [Item50]", 1, true) and not t:find("|T132276:16:16:0:0|t [Item50]", 1, true)
		and not t:find("Feral Tank |", 1, true) ~= nil)
	-- (user: "On rings and trinkets, keep the specs together.")
	local g = api.gearGroupBySpec({ { id = 52 }, { id = 50 }, { id = 53 } }, "DRUID", "Feral DPS + Feral Tank")
	check("two specs: the Feral DPS items first, then the Feral Tank ones", g[1].id == 50 and g[2].id == 52 and g[3].id == 53)
	-- (user: "Why does it say this sometimes on tooltip?" - "item 252484")
	loaded = false
	lines = {}
	api.gearSourcesLines(tip, 13, nil)
	t = table.concat(lines, "|")
	check("an item not loaded yet: Loading item ..., not item 50; redrawn when it arrives", t:find("Loading item ...", 1, true)
		and not t:find("item 50", 1, true) and api.gearLoadingOn[50] == tip)
	loaded = true
	-- 3.2.7 (user's error: UnitPlayerControlled "Secret values"): a tooltip that shows a unit by now is not redrawn
	local refreshed = 0
	local rt = { IsShown = function() return true end, RefreshData = function() refreshed = refreshed + 1 end,
		GetUnit = function() return "Someone", "mouseover" end, GetItem = function() return nil end }
	api.gearRedraw(rt)
	check("redraw: a unit tooltip is left alone", refreshed == 0)
	rt.GetUnit = function() return nil end
	api.gearRedraw(rt)
	check("redraw: a tooltip with no item is left alone", refreshed == 0)
	rt.GetItem = function() return "Item50", "[Item50]" end
	api.gearRedraw(rt)
	check("redraw: an item tooltip is drawn again", refreshed == 1)
end
-- 3.2.6 (user: "1, 2, 3, 4, 6(show as N / 75)")
do
	local oldGain = api.itemUpgradeGain
	api.itemUpgradeGain = function(link) local id = tonumber(tostring(link):match("Item(%d+)")); return id == 50 and 12 or id == 52 and -8 or 0 end
	-- (user: "Remove upgrade arrow.")
	check("no upgrade arrow any more", api.gearUpgradeText == nil)
	-- (user: "Yes, preload.")
	local ids = api.gearPreloadIds()
	local asked, runs = {}, 0
	local oldItem, oldTimer = env.C_Item, env.C_Timer
	env.C_Item = { RequestLoadItemDataByID = function(id) asked[#asked + 1] = id end, GetItemInfo = function(id) if id == 51 then return "Loaded" end end }
	env.C_Timer = { NewTicker = function(_, fn, n) for _ = 1, n do runs = runs + 1; fn() end end, After = function() end }
	api.gearPreload()
	check("preload: your class's list items, the ones not loaded yet asked for, 10 per tick", #ids == 4 and ids[1] == 50 and ids[4] == 53
		and #asked == 3 and asked[1] == 50 and asked[2] == 52 and runs == 1)
	env.C_Item, env.C_Timer = oldItem, oldTimer
	env.C_CurrencyInfo = { GetCurrencyInfo = function(id) if id == 3469 then return { quantity = 40, iconFileID = 1 } end end }
	check("Reals: N / cost", api.gearTipSource(62):find("Tarnished Undermine Reals |cffffffff40 / 30|r", 1, true) == nil
		and api.gearTipSource(62):find("40 / 30", 1, true) ~= nil)
	env.IsShiftKeyDown = function() return false end
	lines = {}
	api.gearSourcesLines(tip, 13, 50)
	local t = table.concat(lines, "|")
	check("no Shift: other specs and classes hidden, with a hint", t:find("Hold Shift: other specs and classes", 1, true)
		and not t:find("Other specs that use this", 1, true) and not t:find("Upgrade", 1, true) ~= nil)
	check("the item hovered: a star on its line, no \"this\"", t:find("[Item50] |TInterface", 1, true) ~= nil and not t:find("this|r", 1, true))
	db.gearTipFull = nil -- short: (user: "the bis tooltips are abit "too much"")
	lines = {}
	api.gearSourcesLines(tip, 13, 50)
	local st = table.concat(lines, "|")
	check("short: the place on your list and the Shift hint only", st:find("Your spec:", 1, true) and st:find("Hold Shift: more", 1, true) and not st:find("Best in slot for", 1, true))
	db.gearTipFull = true
	env.IsShiftKeyDown = function() return true end
	api.lootOwned = function(id) return id == 50 end
	api.gearBisOwnedForget()
	lines = {}
	api.gearSourcesLines(tip, 13, 50, true)
	t = table.concat(lines, "|")
	local have, total = api.gearBisOwned()
	check("character sheet: You have N of M best in slot", t:find(("You have %d of %d best in slot"):format(have, total), 1, true)
		and total > 0 and have >= 1)
	lines = {}
	api.gearSourcesLines(tip, 13, 50)
	check("item tooltips: no owned count", not table.concat(lines, "|"):find("best in slot|", 1, true) and not table.concat(lines, "|"):find(" of %d+ best in slot"))
	api.itemUpgradeGain = oldGain
	api.lootOwned = function() return false end
end
-- 3.2.8 (user: "Reals should show amount of reals needed to buy. Remove "Tarnished""; "Dungeon drops should show the
-- boss they drop from, and the drop %")
do
	local oldS, oldO, oldDrop = api.lootSources, api.lootOwned, api.lootDropChance
	api.lootOwned = function() return false end
	api.lootSources = function(id) if id == 1 then return { { reals = 75 } } end return { { boss = "Golem Lord", inst = "Blackrock Depths", npc = 5 } } end
	api.lootDropChance = function() return 4 end
	check("sheet: Reals with their cost, no \"Tarnished\"", api.gearWhereShort(1) == "Pix Xizzix: 75 Undermine Reals")
	local w = api.gearWhereShort(2)
	check("sheet: a drop says its boss and drop chance", w:find("Golem Lord (Blackrock Depths)", 1, true) and w:find("4%", 1, true))
	local oldVC, oldVS = api.vendorCost, api.vendorCostShort
	api.lootSources = function() return nil end
	api.vendorCost = function() return { r = 3, c = { { n = 4500 } } } end
	api.vendorCostShort = function() return "4500 H  rank 3" end
	check("sheet: PvP gear says its rank and cost", api.gearWhereShort(3):find("Rank 3", 1, true) and api.gearWhereShort(3):find("4500 H", 1, true)
		and not api.gearWhereShort(3):find("rank 3", 1, true))
	api.vendorCost = function() return { st = 8, rep = "Argent Dawn" } end
	local oldStd = api.vendorStanding
	api.vendorStanding = api.vendorStanding or function() return "Exalted" end
	check("sheet: a reputation item says the standing it needs", api.gearWhereShort(3) == "Exalted with Argent Dawn")
	-- (user: "on sheet, show only your factions classifier")
	local oldFac, oldBy = UnitFactionGroup, api.lootRepSideByName
	UnitFactionGroup = function() return "Horde" end
	api.lootRepSideByName = function(n) return n == "Silverwing Sentinels" and "Alliance" or n == "Warsong Outriders" and "Horde" or nil end
	api.vendorCost = function() return { st = 8, rep = "Silverwing Sentinels / Warsong Outriders" } end
	check("sheet: a reputation of both sides: only yours", api.gearWhereShort(3) == "Exalted with Warsong Outriders")
	UnitFactionGroup, api.lootRepSideByName = oldFac, oldBy
	api.vendorCost, api.vendorCostShort, api.vendorStanding = oldVC, oldVS, oldStd
	api.lootSources, api.lootOwned, api.lootDropChance = oldS, oldO, oldDrop
end
-- 3.2.8 (user: "4, but with option to show/hide list place")
do
	local oldList, oldRank = api.gearListFor, api.ourBisRank
	api.gearListFor = function() return { { id = 7, tier = "bis" }, { id = 8, tier = "alt" }, { id = 9, tier = "alt" } } end
	api.ourBisRank = function(id) return id == 8 and "Great" or nil end
	check("list place: \"Your spec: Great, #2 of 3 for Back\"", api.gearListPlaceText(15, 8) == "Your spec: Great, #2 of 3 for Back")
	ns.db.gearTipListPlace = false
	check("list place off: only the word", api.gearListPlaceText(15, 8) == "Your spec: Great")
	ns.db.gearTipListPlace = nil
	check("not on the list: no line", api.gearListPlaceText(15, 99) == nil)
	api.gearListFor, api.ourBisRank = oldList, oldRank
end
-- 3.2.9 (user: "This should say "Exalted with Alterac Valley"")
do
	local oldC, oldUFG = ns.lootData.collections, env.UnitFactionGroup
	ns.lootData.collections = { pvpAV = { name = "Alterac Valley", groups = {
		{ name = "Exalted", side = "Horde", items = { 19309, 17348 } },
		{ name = "Honored", side = "Horde", items = { 17348 } },
		{ name = "Exalted", side = "Alliance", items = { 19030 } } } } }
	env.UnitFactionGroup = function() return "Horde" end
	api.gearBgForget()
	check("battleground reward: \"Exalted with Alterac Valley\"", api.gearBgStanding(19309) == "Exalted with Alterac Valley")
	check("battleground reward in two groups: the lower standing", api.gearBgStanding(17348) == "Honored with Alterac Valley")
	check("not a battleground reward: nil", api.gearBgStanding(1) == nil)
	ns.lootData.collections, env.UnitFactionGroup = oldC, oldUFG
	api.gearBgForget()
end
print(pass and "PASS" or "FAILED")
