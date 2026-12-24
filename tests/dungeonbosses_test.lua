-- 3.2.6 (user: "No DJ, own loot window"): the dungeon card's own bosses (DungeonBosses.lua), in place of DungeonJournal's
-- run window: on a trail (3.3.4), a rare with a silver star (faded until killed), a check and a veil once killed, the time/gold/kills
-- line, protected target buttons made and moved out of combat only, shift-clicks for the model and the loot.
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end

local all, named = {}, {}
local combat = false
local function frame(kind, name, parent, template)
	local f = { kind = kind, name = name, parent = parent, template = template, points = {}, shown = true, alpha = 1,
		w = 10, h = 10, scripts = {}, hooks = {}, attrs = {}, level = 1 }
	local m = {
		ClearAllPoints = function(self) self.points = {} end,
		SetPoint = function(self, ...) self.points[#self.points + 1] = { ... } end,
		SetAllPoints = function() end,
		Show = function(self) self.shown = true end, Hide = function(self) self.shown = false end,
		SetShown = function(self, v) self.shown = v and true or false end,
		IsShown = function(self) return self.shown end,
		IsVisible = function(self) return self.shown and (not self.parent or type(self.parent) ~= "table" or self.parent.IsVisible == nil
			or self.parent:IsVisible()) end,
		SetAlpha = function(self, a) self.alpha = a end,
		SetSize = function(self, w, h) self.w, self.h = w, h end, SetWidth = function(self, w) self.w = w end,
		SetHeight = function(self, h) self.h = h end, GetWidth = function(self) return self.w end,
		GetHeight = function(self) return self.h end,
		SetParent = function(self, p) self.parent = p end, GetParent = function(self) return self.parent end,
		SetScript = function(self, k, fn) self.scripts[k] = fn end,
		HookScript = function(self, k, fn) self.hooks[k] = fn end,
		SetAttribute = function(self, k, v)
			if combat and self.template then error("protected in combat") end
			self.attrs[k] = v
		end,
		SetTexture = function(self, t) self.texture = t end,
		SetText = function(self, t) self.text = t end, GetText = function(self) return self.text end,
		SetFrameLevel = function(self, l) self.level = l end, GetFrameLevel = function(self) return self.level end,
		GetLeft = function() return 100 end, GetTop = function() return 500 end, GetEffectiveScale = function() return 1 end,
		CreateTexture = function(self) return frame("tex", nil, self) end,
		CreateFontString = function(self) return frame("text", nil, self) end,
		SetDisplayInfo = function(self, d) self.display = d end,
		SetCreature = function(self, id) self.creature = id end,
	}
	all[#all + 1] = f
	if name then named[name] = f end
	return setmetatable(f, { __index = function(_, k)
		if type(k) == "string" and k:find("^ftp") then return nil end -- (our own fields: nil until set)
		return m[k] or function() end
	end })
end

local killed = {}
local favs = { [5191] = true }
local opened, modelShown, panelClick
local ns = { api = {}, onLogin = {}, db = {} }
local api = ns.api
local entry = { name = "The Deadmines", bosses = {
	{ name = "Rhahk'Zor", npc = 644, d = 6011, lvl = 19, items = { 5187, 872 } },
	{ name = "Miner Johnson", npc = 3586, d = 556, rare = true, items = { 5443 } },
	{ name = "Sneed", npc = 643, items = { 5194, 5195 } },
	{ name = "Gilnid", npc = 1763, d = 7125, items = { 5199 } },
	{ name = "Mr. Smite", npc = 646, d = 2026, items = { 5192, 5196 } },
	{ name = "Van Cleef", npc = 639, d = 2029, items = { 5191, 5193 } },
} }
api.lootHere = function() return "deadmines", entry end
api.dungeonRunKilled = function(name) return killed[name] or false end
api.dungeonRunInfo = function() return { start = 100, left = 100 + 754, money = 12345, itemValue = 655 } end
api.dungeonBossList = function() return entry.bosses end
api.lootFav = function(id) return favs[id] or false end
api.lootDropChance = function(_, id) return id == 5193 and 25 or 3 end
api.lootItemInfo = function(id) return { link = "[item " .. id .. "]", icon = "icon" } end
api.openLootWindow = function(key, boss) opened = { key, boss } end

local tipLines = {}
local tooltip = frame("tip")
tooltip.AddLine = function(_, t) tipLines[#tipLines + 1] = t end
tooltip.AddDoubleLine = function(_, t) tipLines[#tipLines + 1] = t end
tooltip.SetText = function(_, t) tipLines = { t } end
local shift = false
local target, mark, marks, raid, lead = nil, nil, 0, false, false
local env = setmetatable({
	CreateFrame = function(kind, name, parent, template) return frame(kind, name, parent, template) end,
	UIParent = frame("Frame", "UIParent"), GameTooltip = tooltip,
	InCombatLockdown = function() return combat end, IsShiftKeyDown = function() return shift end,
	GetTime = function() return 900 end, issecretvalue = function() return false end,
	UnitExists = function(u) return u == "target" and target ~= nil end, UnitName = function() return target end,
	UnitIsDead = function() return false end, GetRaidTargetIndex = function() return mark end,
	SetRaidTarget = function(_, i) mark = i; marks = marks + 1 end, IsInRaid = function() return raid end,
	UnitIsGroupLeader = function() return lead end, UnitIsGroupAssistant = function() return false end,
}, { __index = _G })
env._G = env
local rootT = { tracker = ns }
assert(loadfile(dir .. "/Tracker/DungeonBosses.lua", "t", env))("ForeverTrackerPlus", rootT)

local body = frame("Frame", "body")
local h = api.dungeonBossesLayout(body, 30, 240, "font", 12, "")
-- (12 + 10) + 2 rows * (38 + 8 + 6) + the foot line 16 + 4 = 146
check("the bosses take room under the name line (" .. tostring(h) .. ")", h == 146)
local portraits = {}
for _, f in ipairs(all) do
	if f.kind == "Frame" and rawget(f, "veil") then portraits[#portraits + 1] = f end
end
check("one portrait for each boss, rares in the data's order (6)", #portraits == 6)
local function x(p) return p.points[1][4] end
local function y(p) return p.points[1][5] end
check("6 at 240 px: two even rows of 3, 60 px apart, the middle one in the card's middle", x(portraits[1]) == 60
	and x(portraits[2]) == 120 and x(portraits[4]) == 60 and y(portraits[1]) == -45 and y(portraits[4]) == -97)
check("the next boss bigger with the glow", portraits[1].w == 46 and portraits[1].glow.shown and portraits[2].w == 38
	and not portraits[2].glow.shown)
do
	local rows, per, cell, size = api.dungeonTrailGrid(6, 260)
	check("6 at 260 px: one row", rows == 1 and per == 6 and cell == 40 and size == 33)
	rows, per = api.dungeonTrailGrid(11, 260)
	check("11: two rows of 6 and 5", rows == 2 and per == 6)
	rows, per = api.dungeonTrailGrid(0, 260)
	check("no bosses: no error", rows == 1 and per == 1)
	local nextI, done, total = api.dungeonTrailProgress(entry.bosses)
	check("the count leaves the rare out (0 of 5, the first is next)", nextI == 1 and done == 0 and total == 5)
	local foot, count
	for _, f in ipairs(all) do
		if f.kind == "text" and f.text == "Next: |cffffffffRhahk'Zor|r" then foot = f end
		if f.kind == "text" and f.text == "0 of 5" then count = f end
	end
	check("the foot line: the next boss and the count", foot ~= nil and count ~= nil)
	killed["Rhahk'Zor"] = true
	api.dungeonBossesKill("Rhahk'Zor")
	check("a kill: the next boss grows at once, the rare is left out", portraits[1].w == 38 and not portraits[1].glow.shown
		and portraits[3].w == 46 and foot.text == "Next: |cffffffffSneed|r" and count.text == "1 of 5")
	killed["Rhahk'Zor"] = nil
	api.dungeonBossesLayout(body, 30, 240, "font", 12, "")
end
check("a 3D portrait from the data's look, zoomed to the face", portraits[1].model.display == 6011)
-- (user: "It doesn't show the 3d models on them")
check("no look in the data, an NPC ID: the creature in 3D", portraits[3].model.shown == true
	and portraits[3].model.creature == 643 and portraits[3].skull.shown == false)
check("no look, no NPC ID, none found by name: none (a skull)", api.dungeonBossNpc({ name = "Nobody" }) == nil)
rootT.objectives = { npcIdFor = function(n) return ({ Ravus = 999, Darlissa = 998 })[n] end }
check("no look, no NPC ID: found by the shown unit's name", api.dungeonBossNpc({ name = "Ravus and Darlissa" }) == 999
	and api.dungeonBossNpc({ name = "Sothos and Jarien's Heirlooms - Tier 0.5 Sets" }) == 16102)
rootT.objectives = nil
check("the silver star on the rare only", portraits[2].star.shown == true and portraits[1].star.shown == false
	and portraits[2].star.texture:find("SilverStar", 1, true) ~= nil)
check("the rare at 50% until seen or killed", portraits[2].model.alpha == 0.5 and portraits[1].model.alpha == 1)
-- 3.2.6 (user: "Rares should be 50% opacity until confirmed in instance.")
env.UnitGUID = function() return "Creature-0-1-2-3-3586-0000" end
env.strsplit = function(sep, s)
	local out = {}
	for part in (s .. sep):gmatch("(.-)%" .. sep) do out[#out + 1] = part end
	return table.unpack(out)
end
api.dungeonNoticeUnit("target")
check("the rare seen (target, mouse over, name plate): full strength", portraits[2].model.alpha == 1)
check("alive: no veil, no check", portraits[1].veil.shown == false and portraits[1].check.shown == false)
local stat
for _, f in ipairs(all) do if f.kind == "text" and type(f.text) == "string" and f.text:find("12:34", 1, true) then stat = f end end
check("3.2.6: no clock icon on the line (the red dot takes its place)", stat and not stat.text:find("PocketWatch", 1, true))
-- 3.3.4 (user: "Remove this gold tracker from dungeon card."): the time only, no kill count and no gold
check("the line: the time only", stat and stat.text == "12:34" and select("#", api.dungeonStatParts()) == 1)
-- 3.2.6 (user: "When you hover the timer it should show only splits, when you hover the currency it should show only
-- the gold looted info, when you hover the death counter it should show only the death counter info.")
api.dungeonSplitsTip = function() return { { "Splits: The Deadmines", 1, 0.82, 0 }, "Rhahk'Zor  1:02" } end
local timeHit
for _, f in ipairs(all) do
	local p = f.points and f.points[1]
	if p and f.scripts and f.scripts.OnEnter then
		if p[2] == stat then timeHit = f end
	end
end
timeHit.scripts.OnEnter(timeHit)
local tt = table.concat(tipLines, "\n")
check("hover the timer: only the splits", tt:find("Splits", 1, true) and not tt:find("Gold looted", 1, true) ~= nil)
-- 3.2.6 (user): the 2D boss portraits option
local flatSet
env.SetPortraitTextureFromCreatureDisplayID = function(tex, d) flatSet = d; tex.texture = "portrait" .. d end
ns.db.bossPortrait2D = true
api.dungeonBossesRepaint()
check("2D on: a flat portrait, no model", flatSet ~= nil and portraits[1].flat.texture == "portrait6011" and portraits[1].flat.shown and portraits[1].model.shown == false)
ns.db.bossPortrait2D = nil
api.dungeonBossesRepaint()
check("2D off: the 3D model again", portraits[1].flat.shown == false and portraits[1].model.shown == true)
-- 3.2.6 (user): GENERAL > Animations > "3D boss portraits move" off: the models stand still
local froze, moved = 0, 0
portraits[1].model.FreezeAnimation = function(self, a, v, f) froze = froze + 1; self.frozenAt = { a, v, f } end
portraits[1].model.SetAnimation = function(self, a) moved = moved + 1 end
ns.db.animOff = { bossmodels = true }
api.dungeonBossesRepaint()
check("models still: frozen on the first standing frame", froze == 1 and portraits[1].model.frozenAt[1] == 0
	and api.dungeonBossModelsMove() == false)
ns.db.animOff = nil
api.dungeonBossesRepaint()
check("models move again", moved == 1 and api.dungeonBossModelsMove() == true)
ns.db.animations = false
check("all animations off: the models stand still too", api.dungeonBossModelsMove() == false)
ns.db.animations = nil
killed["Rhahk'Zor"] = true
api.dungeonBossesKill("Rhahk'Zor")
check("killed: the veil and the check", portraits[1].veil.shown == true and portraits[1].check.shown == true)
api.dungeonBossesTick()
check("a kill: still no kill count on the line", stat.text:find("/") == nil)

-- 3.3.4 (user: "Trash shouldnt be connected to the last boss.")
check("no trail line to Trash", io.open(dir .. "/Tracker/DungeonBosses.lua", "rb"):read("a"):find("not isTrash(list[i + 1])", 1, true) ~= nil)

-- the protected target buttons
local b1 = named.ForeverTrackerPlusBossTarget1
check("a protected target button for each boss, on UIParent", b1 and b1.template == "SecureActionButtonTemplate"
	and b1.parent == env.UIParent and named.ForeverTrackerPlusBossTarget6 ~= nil)
check("left click targets the boss (/targetexact)", b1.attrs.type1 == "macro" and b1.attrs.macrotext1 == "/targetexact Rhahk'Zor")
check("other clicks are no action", b1.attrs.type2 == "ftpnone" and b1.attrs["shift-type1"] == "ftpnone")
check("the button over its portrait", b1.shown and b1.points[1][2] == env.UIParent and b1.w == portraits[1].w)
-- 3.2.6: a click targets and marks with the skull
target = "Rhahk'Zor"
b1.hooks.OnClick(b1, "LeftButton", false)
check("a click on a boss: the skull on it", mark == 8 and marks == 1)
b1.hooks.OnClick(b1, "LeftButton", false)
check("clicked again: not marked again (that would take it off)", marks == 1)
mark, target = nil, "Someone else"
b1.hooks.OnClick(b1, "LeftButton", false)
check("the target is not that boss (out of range): no mark", marks == 1)
target, raid = "Rhahk'Zor", true
b1.hooks.OnClick(b1, "LeftButton", false)
check("in a raid, not its leader: no mark", marks == 1)
lead = true
b1.hooks.OnClick(b1, "LeftButton", false)
check("in a raid as its leader: marked", marks == 2)
raid, lead, mark = false, false, nil
ns.db.bossSkull = false
b1.hooks.OnClick(b1, "LeftButton", false)
check("switched off: no mark", marks == 2)
ns.db.bossSkull = nil
target = nil
-- shift-clicks: the model, the loot
shift = true
b1.hooks.OnClick(b1, "RightButton", false)
check("shift-right-click without DungeonJournal: nothing opens", opened == nil)
local askedB
api.openBossInJournal = function(b) askedB = b end
b1.hooks.OnClick(b1, "RightButton", false)
check("shift-right-click: DungeonJournal at that boss", askedB == entry.bosses[1])
api.openBossInJournal = nil
b1.hooks.OnClick(b1, "LeftButton", false)
local viewer = named.ForeverTrackerPlusBossModel
check("shift-click: its own 3D model window", viewer and viewer.shown and viewer.title.text:find("Rhahk'Zor", 1, true)
	and viewer.model.display == 6011)
api.npcPanelBossClick = function(self, button) panelClick = { self.boss, button } end
b1.hooks.OnClick(b1, "LeftButton", false)
check("with the NPC panel: its model left of the card, as before", panelClick and panelClick[1].name == "Rhahk'Zor"
	and panelClick[1].npcID == 644 and rawget(b1, "boss") == nil)
shift = false
-- the tooltip: the favourite first
local b6 = named.ForeverTrackerPlusBossTarget6
b6.scripts.OnEnter(b6)
check("the tooltip: the favourite first, then the likeliest", tipLines[1] == "Van Cleef"
	and (tipLines[3] or ""):find("[item 5191]", 1, true) and (tipLines[4] or ""):find("[item 5193]", 1, true))
check("no spell list: no abilities line", not table.concat(tipLines, "\n"):find("Abilities:", 1, true))
api.bossAbilities = function() return { { name = "Thrash" }, { name = "Summon Pirates" } } end
b6.scripts.OnEnter(b6)
check("a spell list: the abilities in the tooltip", table.concat(tipLines, "\n"):find("Abilities:|r Thrash, Summon Pirates", 1, true) ~= nil)
api.bossAbilities = nil
-- 3.2.6 (user: "Tooltip after killing should show what dropped, who rolled what, and won won it.")
local dropsSince
api.lootHistoryBossDrops = function(boss, since) dropsSince = since
	if boss == "Van Cleef" then return { { id = 5191, won = "Bob", rolls = { { p = "Ann", k = "greed", r = 40 }, { p = "Bob", k = "need", r = 88 } } },
		{ id = 5193, mine = true, rolls = {} } } end
	return {} end
b6.scripts.OnEnter(b6)
check("not killed: no drops section", not table.concat(tipLines, "\n"):find("Dropped", 1, true))
killed["Van Cleef"] = true
b6.scripts.OnEnter(b6)
local tipK = table.concat(tipLines, "\n")
local iB, iA = tipK:find("    |cff5fd068Bob|r", 1, true), tipK:find("    Ann", 1, true)
check("killed: what dropped, who won, the rolls highest first (the winner green)", tipK:find("Dropped", 1, true)
	and tipK:find("[item 5191]", 1, true) and iB and iA and iB < iA and tipK:find("[item 5193]", 1, true) ~= nil)
check("killed, all of it dropped: no list of the rest", not tipK:find("ave dropped", 1, true))
api.lootDropText = function(_, id) return id == 5193 and "25%" or "3%" end
api.lootHistoryBossDrops = function() return { { id = 5193 } } end
b6.scripts.OnEnter(b6)
local tipR = table.concat(tipLines, "\n")
local iD, iC = tipR:find("[item 5193] |cffb3b3b325%", 1, true), tipR:find("Could also have dropped", 1, true)
check("killed: its chance on the drop, then what else could have dropped", iD and iC and iD < iC
	and (tipR:find("[item 5191]", 1, true) or 0) > iC and select(2, tipR:gsub("item 5193", "")) == 1)
-- 3.3.3 (user: "If shift is held, describe each boss ability.")
api.bossAbilities = function() return { { name = "How", desc = "x", tactic = true }, { id = 1, name = "Cleave", desc = "Hits three.", cast = "Instant" } } end
tooltip.GetOwner = function() return b6 end
b6.scripts.OnEnter(b6)
tipR = table.concat(tipLines, "\n")
check("no shift: the names and the hint", tipR:find("Abilities:|r Cleave", 1, true) and tipR:find("Hold Shift", 1, true)
	and not tipR:find("Hits three.", 1, true))
shift = true
api.dungeonBossShift("LSHIFT")
tipR = table.concat(tipLines, "\n")
check("shift down: each ability's text in place of the loot", tipR:find("Cleave\nHits three.", 1, true)
	and not tipR:find("item 519", 1, true) and not tipR:find("Hold Shift", 1, true))
shift = false
api.dungeonBossShift("LSHIFT")
check("shift up: the loot again", table.concat(tipLines, "\n"):find("[item 5191]", 1, true) ~= nil)
tooltip.GetOwner, api.bossAbilities = nil, nil
api.lootHistoryBossDrops = function() return {} end
b6.scripts.OnEnter(b6)
check("killed, nothing seen: says so", table.concat(tipLines, "\n"):find("nothing blue or better seen", 1, true) ~= nil)
killed["Van Cleef"], api.lootHistoryBossDrops = nil, nil
-- 3.2.6 (user: "summoned bosses"): how it is summoned in the tooltip; not counted for the clear (BossNotes.lua)
api.bossNote = function(b) if b.npc == 639 then return { how = "Summoned with a test bell", optional = true } end end
api.bossCounts = function(b) return not b.rare and b.npc ~= 639 end
b6.scripts.OnEnter(b6)
local tipAll = table.concat(tipLines, " | ")
check("summoned boss: how, and not needed for the clear, in the tooltip", tipAll:find("Summoned with a test bell", 1, true)
	and tipAll:find("Not needed for the clear", 1, true) ~= nil)
api.dungeonBossesTick()
-- (3.2.6: the line has no boss count any more)
api.bossNote, api.bossCounts = nil, nil
api.dungeonBossesTick()
-- in combat: no protected changes (no error), and none made
combat = true
local okC = pcall(api.dungeonBossesLayout, body, 30, 240, "font", 12, "")
check("in combat: a layout makes no protected change", okC)
combat = false
-- not in our data: nothing
api.lootHere = function() return nil end
check("an instance not in our data: no room", api.dungeonBossesLayout(body, 30, 240) == 0)
check("its buttons hidden", b1.shown == false)
-- 3.2.6 (user: "If a boss is 2 units, select one of them as the boss frame."; "Change Trash icon to a loot bag.")
check("two units: the first is the boss frame", api.dungeonBossUnit({ name = "Ravus and Darlissa" }) == "Ravus"
	and select(2, api.dungeonBossUnit({ name = "Ravus and Darlissa" })) == "Darlissa"
	and api.dungeonBossUnit({ name = "Sothos and Jarien's Heirlooms - Tier 0.5 Sets" }) == "Sothos"
	and api.dungeonBossUnit({ name = "Van Cleef" }) == "Van Cleef")
api.lootHere = function() return "deadmines", entry end
entry.bosses[#entry.bosses + 1] = { name = "Trash", items = { 1 } }
api.dungeonBossesLayout(body, 30, 240, "font", 12, "")
-- 3.2.6 (user: "If a dungeon card boss is 2 units combined, pick one to display as the 3d model and card icon and right
-- click to swap between the unit/model.")
check("two units: the first unit's own model; one boss: its own", api.dungeonBossDisplay({ name = "Fel Steed / Shadow Charger", d = 1952 }) == 1951
	and api.dungeonBossDisplay({ name = "Ravus and Darlissa", d = 7 }) == 7 and api.dungeonBossDisplay({ name = "Van Cleef", d = 2029 }) == 2029)
local rb = named.ForeverTrackerPlusBossTarget1
local rBoss = entry.bosses[1]
local oldName, oldPanel = rBoss.name, api.npcPanelBossClick
rBoss.name, api.npcPanelBossClick = "Fel Steed / Shadow Charger", nil
rb.hooks.OnClick(rb, "RightButton", false)
check("right-click a two-unit boss: the other unit shown and targeted, kept", ns.db.bossUnitPick
	and ns.db.bossUnitPick["Fel Steed / Shadow Charger"] == 2 and api.dungeonBossUnit(rBoss) == "Shadow Charger"
	and api.dungeonBossDisplay(rBoss) == 1952 and rb.attrs.macrotext1 == "/targetexact Shadow Charger")
shift = true
rb.hooks.OnClick(rb, "LeftButton", false)
shift = false
check("its 3D model window: the shown unit's model", named.ForeverTrackerPlusBossModel.model.display == 1952
	and named.ForeverTrackerPlusBossModel.title.text:find("Shadow Charger", 1, true) ~= nil)
rb.hooks.OnClick(rb, "RightButton", false)
check("right-click again: back to the first", ns.db.bossUnitPick["Fel Steed / Shadow Charger"] == nil
	and api.dungeonBossDisplay(rBoss) == 1951 and named.ForeverTrackerPlusBossModel.model.display == 1951)
rBoss.name = oldName
rb.hooks.OnClick(rb, "RightButton", false)
check("right-click a one-unit boss: nothing changes", next(ns.db.bossUnitPick) == nil)
api.npcPanelBossClick = oldPanel
local bag
for _, f in ipairs(all) do
	if f.kind == "Frame" and f.w == 38 and f.skull and f.skull.shown and tostring(f.skull.texture):find("LootBag", 1, true) then bag = f end
end
check("Trash: a loot bag, not the skull", bag ~= nil)
local b7 = named.ForeverTrackerPlusBossTarget7
check("Trash: a click targets nothing", b7 and b7.attrs.macrotext1 == "")
local toc = io.open(dir .. "/ForeverTrackerPlus.toc"):read("a")
check("in the toc after the card", toc:find("Tracker/Dungeon.lua", 1, true) < (toc:find("Tracker/DungeonBosses.lua", 1, true) or 0))
-- (user: "add an option to change the theme of the cards back to the original artstyle we had.")
do
	local classic = true
	api.cardClassic = function() return classic end
	local hNew
	local hOld = api.dungeonBossesLayout(body, 30, 240, "font", 12, "")
	local p1, p2, p6 = portraits[1], portraits[2], portraits[6]
	check("original look: 5 square portraits a row, 44 px apart, all one size", x(p2) - x(p1) == 44 and p1.w == 38 and p2.w == 38
		and x(p6) == x(p1) and y(p6) == y(p1) - 44)
	check("original look: a gold edge, no ring, glow or round corners", p1.edges[1].shown and not p1.ring.shown
		and not p1.glow.shown and not p1.cover.shown)
	check("original look: its height", hOld == 12 + 8 + 2 * 44 - 6 + 4)
	classic = false
	hNew = api.dungeonBossesLayout(body, 30, 240, "font", 12, "")
	check("back to the new look", not p1.edges[1].shown and p1.ring.shown and p1.cover.shown and hNew > hOld)
	api.cardClassic = nil
end
-- 3.3.4: the boss card (BossNotes.lua) in place of the tooltip; the tooltip when the card cannot show
do
	local owner, got, calls, works = nil, nil, 0, true
	api.showBossCard = function(o, b, how)
		calls = calls + 1
		if not works then return false end
		owner, got = o, { b = b, how = how }
		return true
	end
	api.hideBossCard = function() owner = nil end
	api.bossCardOwner = function() return owner end
	api.lootHere = function() return "deadmines", entry end
	api.dungeonBossesLayout(body, 30, 240, "font", 12, "")
	local boss = entry.bosses[1]
	local was = boss.name
	boss.name = "Fel Steed / Shadow Charger"
	ns.db.bossUnitPick = nil
	killed[boss.name] = true
	tipLines = {}
	rb.scripts.OnEnter(rb)
	check("the boss card: shown for the portrait, with the unit, the other one and the kill, no tooltip", owner == rb and got.b == boss
		and got.how.unit == "Fel Steed" and got.how.other == "Shadow Charger" and got.how.killed and not got.how.trash and #tipLines == 0)
	killed[boss.name] = nil
	rb.hooks.OnClick(rb, "RightButton", false)
	check("right-click with the card up: drawn again with the other unit", owner == rb and got.how.unit == "Shadow Charger" and not got.how.killed)
	local n = calls
	api.dungeonBossShift("LSHIFT")
	check("Shift: the card is drawn again, once", calls == n + 1)
	rb.scripts.OnLeave(rb)
	check("leaving the portrait hides the card", owner == nil)
	tooltip.IsShown = function() return false end
	n = calls
	rb.hooks.OnClick(rb, "RightButton", false)
	api.dungeonBossShift("LSHIFT")
	check("no card and no tooltip up: nothing is opened", calls == n)
	works = false
	rb.scripts.OnEnter(rb)
	check("the card cannot show: the old tooltip", tipLines[1] == "Fel Steed / Shadow Charger")
	boss.name, ns.db.bossUnitPick, tooltip.IsShown = was, nil, nil
	api.showBossCard, api.hideBossCard, api.bossCardOwner = nil, nil, nil
end
print(pass and "PASS" or "FAILED")
