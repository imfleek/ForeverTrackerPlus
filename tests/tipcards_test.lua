-- 3.3.4 (the "Trail" look): our own cards at the tooltips: the best in slot card (GearSources.lua) and the boss card
-- (BossNotes.lua), drawn by TooltipSkin.lua api.tipCard: the right rows, no text cut or over another, docked at the
-- tooltip, hidden with it; and the 3D model panel's name plate (NpcPanel.lua)
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c and true or false end
local function clean(l, list) check(l, #list == 0); if #list > 0 then print("  " .. table.concat(list, "\n  ")) end end
local W, H = 1365, 768
local ui = dofile("uimock.lua")(W, H)
local env = ui.env
local level, shift, class = 60, false, "ROGUE"
env.UnitLevel = function() return level end
env.UnitClass = function() return "Rogue", class, 4 end
env.IsShiftKeyDown = function() return shift end
env.GetInventoryItemID = function() return nil end
local NAMES = { [1] = "Eskhandar's Collar", [2] = "Onyxia Tooth Pendant", [3] = "Prestor's Talisman of Connivery", [4] = "Mark of Fordring" }
env.GetItemInfoInstant = function(id) return id, nil, nil, NAMES[id] and "INVTYPE_NECK" or "" end
env.RAID_CLASS_COLORS = { ROGUE = { r = 1, g = 0.96, b = 0.41 }, WARRIOR = { r = 0.78, g = 0.61, b = 0.43 }, HUNTER = { r = 0.67, g = 0.83, b = 0.45 } }
local ns = { api = {}, onLogin = {}, db = {} }
local api = ns.api
ns.lootData = { instances = {}, bis = { ROGUE = { Subtlety = { neck = { -1, 2 } }, Combat = { neck = { 1 } } }, WARRIOR = { Arms = { neck = { 1 } } },
	HUNTER = { Marksmanship = { neck = { -1 } } } }, bossTypes = { [10184] = "Dragonkin" } }
local function item(id) if NAMES[id] then return { name = NAMES[id], link = "|cffa335ee[" .. NAMES[id] .. "]|r", quality = 4, minLevel = 60 } end end
api.lootItemInfo = item
api.ourBisSpec = function() return "ROGUE", "Subtlety" end
api.ourBisSpecs = function() return { "Assassination", "Combat", "Subtlety" } end
api.ourBisSpecsOf = function(c) return c == "WARRIOR" and { "Arms", "Fury" } or c == "HUNTER" and { "Marksmanship" } or {} end
api.ourBisFor = function(slot) if slot == 2 then return { 1 }, "list" end end
api.ourPreRaidTiers = function(slot) if slot == 2 then return { 2 }, { 3, 4 } end end
local root = { tracker = ns }
for _, f in ipairs({ "Trail", "LevelBanner", "GearSources", "BossNotes", "NpcPanel", "TooltipSkin" }) do
	assert(loadfile(dir .. "/Tracker/" .. f .. ".lua", "t", env))("ForeverTrackerPlus", root)
end
api.placeArt = function(tex, key) if key then tex:SetTexture("art:" .. key) return true end return false end
local reals
api.lootSourceRows = function(id)
	if id == 1 then return { { s = { boss = "Onyxia", inst = "Onyxia's Lair", key = "Ony" }, chance = 29 } } end
	if id == 9 then return { { s = { reals = 75 }, chance = 0 } }, "4500 Honor" end
	if id == 8 then
		local t = {}
		for i = 1, 5 do t[i] = { s = { boss = "Boss number " .. i, inst = "Blackrock Depths", key = "BRD" }, chance = 6 - i } end
		return t
	end
	return {}
end
api.lootSources = function(id) return id == 1 and { { boss = "Onyxia", inst = "Onyxia's Lair", key = "Ony", npc = 10184 } } or nil end
api.lootDropChance = function() return 29 end

-- a tooltip, 250 wide, at a place on the screen (left, top from the top left)
local tip = env.CreateFrame("GameTooltip", "GameTooltip")
tip:SetSize(250, 200)
tip.GetOwner = function(self) return self.owner end
local function at(l, t) tip:ClearAllPoints(); tip:SetPoint("TOPLEFT", ui.UIParent, "TOPLEFT", l, -t); tip:Show() end
at(400, 100)
-- the short card (user: "the bis tooltips are abit "too much"")
api.gearCardShow(tip, 1); ui.run()
local st = ui.texts(api.gearCard(tip))
print("  short: " .. st)
check("short: the verdict, who drops it, the Shift hint", st:find("^#1|Best in slot|#1 of 4 for Neck, Subtlety") and st:find("Onyxia, Onyxia's Lair", 1, true)
	and st:find("29%", 1, true) and st:find("Hold Shift: more", 1, true) ~= nil)
check("short: nothing else", not st:find("You have", 1, true) and not st:find("Also", 1, true))
clean("short: nothing cut or covered", ui.cut(api.gearCard(tip)))
api.gearCardShow(tip, 3); ui.run()
st = ui.texts(api.gearCard(tip))
check("short, an alternative: its word, not the slot's best", st:find("^#3|Alternative") and not st:find("Eskhandar", 1, true))
api.gearCardShow(tip, 3, 2, true); ui.run()
st = ui.texts(api.gearCard(tip))
check("short, on the character sheet: the one item to get", st:find("Best in slot for Neck", 1, true) and st:find("Eskhandar's Collar", 1, true) ~= nil)
api.gearCardShow(tip, 8); ui.run()
st = ui.texts(api.gearCard(tip))
check("short, many bosses: the best one", st:find("Boss number 1", 1, true) and not st:find("Boss number 2", 1, true) and st:find("Hold Shift: more", 1, true) ~= nil)
api.gearCardShow(tip, 9); ui.run()
st = ui.texts(api.gearCard(tip))
check("short, Reals and a cost", st:find("75 Undermine Reals", 1, true) and st:find("4500 Honor", 1, true) and not st:find("Shift", 1, true))
shift = true
api.gearCardShow(tip, 1); ui.run()
st = ui.texts(api.gearCard(tip))
check("short, with Shift: the whole card", st:find("You have 0 of 1", 1, true) and st:find("Also good for", 1, true) ~= nil)
shift = false
tip:Hide(); ui.clock = (ui.clock or 0) + 1; at(400, 100)
-- the whole card without Shift (the switch)
ns.db.gearTipFull = true
check("a listed item: the card shows", api.gearCardShow(tip, 1) == true and api.gearCard(tip).shown)
local card = api.gearCard(tip)
check("not seen before it is in place", card.alpha == 0)
ui.run()
check("then it is", card.alpha == 1)
local t = ui.texts(card)
check("the verdict on top: #1, Best in slot, place and spec", t:find("^#1|Best in slot|#1 of 4 for Neck, Subtlety") ~= nil)
check("how many you have", t:find("You have 0 of 1 best in slot", 1, true) ~= nil)
check("who drops it", t:find("29%", 1, true) and t:find("Drops from|Onyxia|Onyxia's Lair", 1, true) ~= nil)
check("no Shift: a hint, no lists", t:find("Hold Shift: other specs and classes", 1, true) and not t:find("Also good for", 1, true))
clean("nothing cut or covered", ui.cut(card))
local l, top, r, b = ui.rect(card)
local _, _, _, tb = ui.rect(tip)
check("docked under the tooltip", l == 400 and top >= tb and top - tb < 6)
-- Shift
shift = true
api.gearCardShow(tip, 1); ui.run()
t = ui.texts(card)
check("Shift: your class's other specs first, then other classes, the words", t:find("Also good for", 1, true) and t:find("Combat", 1, true)
	and t:find("Arms", 1, true) and t:find("Marksmanship", 1, true) and t:find("Best in slot", 1, true) and not t:find("Hold Shift", 1, true))
clean("Shift: nothing cut or covered", ui.cut(card))
shift = false
-- not drawn again when nothing changed
local draws = 0
local real = card.drawCard
card.drawCard = function(...) draws = draws + 1 return real(...) end
api.gearCardShow(tip, 1); ui.run()
check("back without Shift: drawn once", draws == 1)
for _ = 1, 5 do api.gearCardShow(tip, 1); ui.run() end
check("the same item again and again: not drawn again", draws == 1)
-- an alternative
api.gearCardShow(tip, 3); ui.run()
t = ui.texts(card)
check("an alternative: its word, its place, the slot's best with its source", t:find("^#3|Alternative|#3 of 4 for Neck") and t:find("Best in slot for Neck", 1, true)
	and t:find("Eskhandar's Collar", 1, true) and t:find("Onyxia (Onyxia's Lair) 29%", 1, true) ~= nil)
clean("alternative: nothing cut or covered", ui.cut(card))
ns.db.gearTipListPlace = false
api.gearCardShow(tip, 3); ui.run()
check("list place off: no number", not ui.texts(card):find("#3", 1, true))
ns.db.gearTipListPlace = nil
-- many bosses
api.gearCardShow(tip, 8); ui.run()
t = ui.texts(card)
check("no gear, many bosses: three and how many more", t:find("Boss number 1", 1, true) and t:find("Boss number 3", 1, true) and not t:find("Boss number 4", 1, true) and t:find("and 2 more", 1, true) ~= nil)
api.gearCardShow(tip, 9); ui.run()
t = ui.texts(card)
check("Reals and a cost", t:find("Undermine Reals", 1, true) and t:find("75", 1, true) and t:find("Costs: 4500 Honor", 1, true) ~= nil)
clean("Reals: nothing cut or covered", ui.cut(card))
-- nothing to say: no card, and no lines
check("an item with nothing: no card", api.gearCardShow(tip, 77) == true and not card.shown)
ns.db.gearItemTip = false
api.gearCardShow(tip, 1); ui.run()
t = ui.texts(card)
check("item tooltips off: only who drops it", t:find("Onyxia", 1, true) and not t:find("Best in slot", 1, true))
ns.db.gearItemTip = nil
-- the places
at(400, 560); api.gearCardShow(tip, 1); ui.run()
l, top, r, b = ui.rect(card)
check("no room below: over the tooltip", b <= 560 and top >= 0)
tip:SetSize(250, 600)
at(400, 100); api.gearCardShow(tip, 1); ui.run()
l, top, r, b = ui.rect(card)
check("no room below or above: beside it", l >= 650 and top == 100)
at(1100, 100); api.gearCardShow(tip, 1); ui.run()
l, top, r, b = ui.rect(card)
check("at the right edge: on its left", r <= 1100)
tip:SetSize(250, 200)
at(1110, 100); api.gearCardShow(tip, 1); ui.run()
l, top, r = ui.rect(card)
check("near the right edge: inside the screen", r <= W)
-- the game fills the shown tooltip again and again, its size wrong in the middle (user: "keeps growing and shrinking")
do
	tip:Hide(); ui.clock = (ui.clock or 0) + 1
	tip:SetSize(320, 200); at(400, 100)
	api.gearCardShow(tip, 1); ui.run()
	local cl, ct = ui.rect(card)
	local n, wide, moved, unseen = 0, card:GetWidth(), false, false
	local was = card.drawCard
	card.drawCard = function(...) n = n + 1 return was(...) end
	local function look()
		local a, b2 = ui.rect(card)
		if a ~= cl or b2 ~= ct then moved = true end
		if card.alpha ~= 1 or not card.shown then unseen = true end
	end
	for i = 1, 6 do
		ui.clock = ui.clock + 0.2
		tip.scripts.OnTooltipCleared(tip)
		if i > 3 then tip:Hide(); tip:Show() end -- (a bag addon sets the owner again)
		tip:SetSize(40, 200)
		api.gearCardShow(tip, 1); look()
		tip:SetSize(320, 200)
		ui.run(); look()
	end
	check("filled again, too narrow for a moment: the same width, never drawn again", wide == 320 and card:GetWidth() == 320 and n == 0)
	check("and it stays in its place, always seen", not moved and not unseen)
	tip:SetSize(280, 200); api.gearCardShow(tip, 1); ui.run()
	check("the same item, a narrower tooltip: the card does not shrink", card:GetWidth() == 320)
	api.gearCardShow(tip, 3); ui.run()
	check("another item: its tooltip's own width", card:GetWidth() == 280)
	card.drawCard = was
	tip:SetSize(250, 200); at(400, 100)
end
-- comes and goes with the tooltip
tip.scripts.OnTooltipCleared(tip)
api.gearCardShow(tip, 1); ui.run()
check("the tooltip filled again in the same frame: the card stays", card.shown)
tip.scripts.OnTooltipCleared(tip); ui.run()
check("the tooltip shows something else: the card goes", not card.shown)
api.gearCardShow(tip, 1); ui.run(); tip:Hide()
check("the tooltip hides: the card too", not card.shown)
-- the character sheet
tip:Show(); tip.owner = { GetName = function() return "CharacterNeckSlot" end }
api.gearCardShow(tip, nil); ui.run()
t = ui.texts(card)
check("an empty slot on the sheet: how many you have and the best for it", t:find("You have 0 of 1", 1, true) and t:find("Best in slot for Neck", 1, true) ~= nil)
tip.owner = nil
-- under 60: the better drops
level = 30
api.gearSourcesFor = function() return { { id = 2, link = "[Onyxia Tooth Pendant]", gain = 12, boss = "Arugal", inst = "Shadowfang Keep" } }, false end
api.gearCardShow(tip, 4); ui.run()
t = ui.texts(card)
check("under 60: the better drops and their gain", t:find("Better drops for Neck", 1, true) and t:find("+12", 1, true) and t:find("Arugal, Shadowfang Keep", 1, true) ~= nil)
clean("under 60: nothing cut or covered", ui.cut(card))
level = 60
-- an error in the card: the old lines
local sf = api.lootSourceRows
api.lootSourceRows = function() error("x") end
check("an error: no card, the lines in the tooltip", api.gearCardShow(tip, 1) == false and not card.shown)
api.lootSourceRows = sf

-- the boss card ----------------------------------------------------------------------------------------------------
api.lootHere = function() return "Ony" end
local LONG = ("She takes a deep breath and burns a lane through the whole cave. "):rep(6)
api.bossAbilities = function() return {
	{ name = "How the fight goes", desc = "x", tactic = true },
	{ id = 1, name = "Bellowing Roar", desc = "You flee in fear.", cast = "1.5 sec cast" },
	{ id = 2, name = "Tail Sweep", desc = "Knocks you back.", tags = "Important, Tank" },
	{ id = 3, name = "Flame Breath", desc = LONG, tags = "Deadly" },
	{ id = 4, name = "Wing Buffet", desc = "Wind." }, { id = 5, name = "Cleave", desc = "Hits two." } } end
api.bossTacticsText = function() return "She flies up at 65%." end
api.lootFav = function(id) return id == 4 end
api.lootVerdict = function(id) return id == 1 and "bis" or nil end
api.lootDropText = function(_, id) return ({ "29%", "35%", "8.4%", "2%" })[id] end
api.lootDropChance = function(_, id) return ({ 29, 35, 8.4, 2 })[id] end
local owner = env.CreateFrame("Button")
owner:SetSize(40, 40); owner:SetPoint("TOPLEFT", ui.UIParent, "TOPLEFT", 1100, -200)
local ony = { name = "Onyxia", npc = 10184, lvl = 63, items = { 1, 2, 3, 4 } }
check("the boss card shows", api.showBossCard(owner, ony, { unit = "Onyxia" }) and api.bossCardOwner() == owner)
local bc = api.bossCard()
t = ui.texts(bc)
check("its name, level and type", t:find("Level 63, Dragonkin", 1, true) and t:find("Onyxia", 1, true) ~= nil)
local d, im, n = t:find("Flame Breath", 1, true), t:find("Tail Sweep", 1, true), t:find("Bellowing Roar", 1, true)
check("the deadly one first, then the important one, then the rest", d and im and n and d < im and im < n and t:find("Deadly", 1, true) and t:find("Important", 1, true) ~= nil)
check("a long text is short, the rest is named", not t:find(LONG:sub(1, 200), 1, true) and t:find("Also: Cleave", 1, true) ~= nil)
check("no row for the tactic, but the fight", not t:find("How the fight goes", 1, true) and t:find("The fight|She flies up at 65%.", 1, true) ~= nil)
local a1, a2, a3 = t:find("Eskhandar", 1, true), t:find("Mark of Fordring", 1, true), t:find("Onyxia Tooth", 1, true)
check("the loot you want first, then the likeliest", a1 and a2 and a3 and a1 < a3 and a2 < a3 and t:find("best in slot", 1, true) and t:find("4 items", 1, true) ~= nil)
check("the clicks", t:find("target, skull", 1, true) and t:find("3D model", 1, true) and t:find("all abilities", 1, true) ~= nil)
clean("boss: nothing cut or covered", ui.cut(bc))
l, top, r = ui.rect(bc)
check("left of the portrait", r <= 1100 and top == 200)
shift = true
api.showBossCard(owner, ony, { unit = "Onyxia" })
t = ui.texts(bc)
check("Shift: every ability in full, no loot", t:find("Cleave", 1, true) and t:find(LONG:sub(1, 200), 1, true) and t:find("1.5 sec cast", 1, true) and not t:find("Could drop", 1, true))
clean("Shift: nothing cut or covered", ui.cut(bc))
l, top, r, b = ui.rect(bc)
check("never taller than the screen", b - top <= H - 19)
shift = false
api.lootHistoryBossDrops = function() return { { id = 1, won = "Ana", rolls = { { p = "Bob", k = "greed", r = 90 }, { p = "Ana", k = "need", r = 12 } } } } end
api.showBossCard(owner, ony, { unit = "Onyxia", killed = true })
t = ui.texts(bc)
check("killed: what dropped, who won and rolled, what else could have", t:find("Killed this run", 1, true) and t:find("Dropped", 1, true) and t:find("Won by Ana", 1, true)
	and t:find("Need  12", 1, true) and t:find("Could also have dropped", 1, true) and t:find("3 items", 1, true) ~= nil)
clean("killed: nothing cut or covered", ui.cut(bc))
api.showBossCard(owner, { name = "Sothos and Jarien", items = {} }, { unit = "Sothos", other = "Jarien", trash = false })
t = ui.texts(bc)
check("two units: both named, the right-click", t:find("Sothos and Jarien: two units", 1, true) and t:find("show Jarien", 1, true) ~= nil)
clean("two units: nothing cut or covered", ui.cut(bc))
api.hideBossCard()
check("hidden: no owner", api.bossCardOwner() == nil and not bc.shown)
check("short text: whole sentences", api.bossShortText("One. Two.") == "One. Two." and #api.bossShortText(LONG) <= 130 and api.bossShortText(LONG):sub(-1) == ".")
check("short text: no colours left", api.bossShortText("|cffff0000Red|r text") == "Red text")

-- the model panel ---------------------------------------------------------------------------------------------------
root.objectives = { npcIdFor = function() return 10184 end }
api.questieNpc = function() return { minLevel = 63, maxLevel = 63, rank = 3 } end
for _, f in ipairs(ns.onLogin) do pcall(f) end
owner.IsMouseOver = function() return true end
env.CreateFrame = (function(old) return function(kind, ...)
	local f = old(kind, ...)
	if kind == "PlayerModel" then f.SetCreature = function() end; f.SetLight = function(self, on, light) self.light = light end end
	return f
end end)(env.CreateFrame)
env.CreateVector3D = function(x, y, z) return { x = x, y = y, z = z } end
api.showNpcPanel("Onyxia", { kind = "enemy", owner = owner })
local panel = env.ForeverTrackerPlusNpcPanel
t = ui.texts(panel)
check("the name plate: the level in the seal, name, rank and type", panel.shown and t:find("63", 1, true) and t:find("Onyxia", 1, true) and t:find("Boss, Dragonkin", 1, true) ~= nil)
clean("model panel: nothing cut or covered", ui.cut(panel))
if arg[2] then dofile(arg[2])(ui, { gear = card, boss = bc, panel = panel }, { api = api, tip = tip, owner = owner, ony = ony, at = at }) end
print(pass and "ALL OK" or "SOME FAILED")
