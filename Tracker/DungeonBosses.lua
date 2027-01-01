-- ForeverTrackerPlus 3.2.6: the dungeon card's bosses, time and gold, our own (user: "No DJ, own loot window"; before,
-- DungeonJournal's run tracker window was moved into the card). Drawn by Dungeon.lua under the card's name line:
--   a line with the run's time and the gold gained inside (DungeonPlus.lua's run),
--   the bosses of this instance (LootData.lua, LootCore.lua api.lootHere) as round portraits on a trail (3.3.4, the
--   "Boss trail" look): a 3D portrait (a PlayerModel at portrait zoom; a skull when the data has no look), an orange
--   ring, a check and a dark veil once killed this run, the next boss bigger with a glow, a silver star on a rare
--   (faded until killed); under them "Next: <boss>" and the count.
-- Clicks: click a boss to target it (a protected button: /targetexact, as DungeonJournal's), shift-click for its 3D
-- model, shift-right-click for its page in DungeonJournal. Hover: its level, its drops and chances; with Shift down
-- what each of its abilities does.
-- The click buttons are protected, so they sit on UIParent over the portraits (an addon frame with a protected child
-- can not move in combat): put there again out of combat on each layout and once a second; in combat they stay.
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api

-- 3.3.4: the rows fill the card's width: as many as fit (a place is 40 px wide or more, 60 at most), the rows as even
-- as they can be; a portrait is SIZE or a little smaller, the next boss's is NEXT_MORE bigger
local PAD, SIZE, CELL_MIN, CELL_MAX, NEXT_MORE, ROW_GAP = 10, 38, 40, 60, 8, 6
local TRAIL = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\Trail"
-- the original look (Dungeon.lua api.cardClassic): square portraits with a gold edge, 5 a row
local PER_ROW, GAP, GOLD = 5, 6, { 0.541, 0.416, 0.184 }
-- 3.3.4: the Trail look as in the user's picture (Dungeon.lua api.dungeonTrailLook); without the toolkit the plain rows
local function trailLook() return api.dungeonTrailLook ~= nil and api.dungeonTrailLook() end
local function classicLook() return api.cardClassic ~= nil and api.cardClassic() end
local EMBER, GREY = { 1, 0.616, 0.27 }, { 0.36, 0.37, 0.4 }
local SKULL = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\Skull"
local SILVER_STAR = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\SilverStar"
-- 3.2.6 (user: "Change Trash icon to a loot bag.")
local LOOT_BAG = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\LootBag"
local function isTrash(b) return api.dungeonIsTrash and api.dungeonIsTrash(b) or b.name == "Trash" end
-- 3.2.6 (user: "If a boss is 2 units, select one of them as the boss frame."): "Ravus and Darlissa", "Fel Steed /
-- Shadow Charger", "Sothos and Jarien's Heirlooms - Tier 0.5 Sets": the first unit is the one targeted and named
local function splitName(b)
	local n = tostring(b.name or ""):gsub(" %- .*$", ""):gsub("'s Heirlooms$", "")
	local first, second = n:match("^(.-) and (.+)$")
	if not first then first, second = n:match("^(.-) & (.+)$") end
	if not first then first, second = n:match("^(.-) / (.+)$") end
	if first and first ~= "" then return first, second end
	return n, nil
end
-- 3.2.6 (user: "If a dungeon card boss is 2 units combined, pick one to display as the 3d model and card icon and right
-- click to swap between the unit/model."): each unit's model (display ID); a pair not here (no models known) keeps
-- the boss's own model. db.bossUnitPick[boss name] = 2: the second unit shown (and targeted); nil: the first
local UNIT_DISPLAY = {
	["Fel Steed"] = 1951, ["Shadow Charger"] = 1952, -- (npcs 3864, 3865)
	["Sothos"] = 16003, ["Jarien"] = 16018, -- (npcs 16102, 16101)
	["Izha'Rel"] = 143040, ["Tor'Rel"] = 143039, -- (npcs 253218, 261811)
}
local function picked(b)
	local t = ns.db and type(ns.db.bossUnitPick) == "table" and ns.db.bossUnitPick
	return t and t[b.name] == 2
end
-- the unit shown (and targeted), then the other one
local function unitOf(b)
	local first, second = splitName(b)
	if second and picked(b) then return second, first end
	return first, second
end
api.dungeonBossUnit = unitOf -- (tests)
-- the model to show: the shown unit's, else the boss's own
local function displayOf(b)
	local unit, other = unitOf(b)
	return other and UNIT_DISPLAY[unit] or b.d
end
api.dungeonBossDisplay = displayOf -- (tests)
-- (user: "It doesn't show the 3d models on them"): with no model number, the creature itself (PlayerModel:SetCreature):
-- the shown unit's NPC ID, else the boss's, else one found by name (units you have seen, then Questie; the objectives
-- side's npcIdFor). The game draws it once it knows the creature (seen it once)
local UNIT_NPC = {
	["Fel Steed"] = 3864, ["Shadow Charger"] = 3865, ["Sothos"] = 16102, ["Jarien"] = 16101,
	["Izha'Rel"] = 253218, ["Tor'Rel"] = 261811,
}
local function npcOf(b)
	local unit, other = unitOf(b)
	if other and UNIT_NPC[unit] then return UNIT_NPC[unit] end
	if not other and b.npc then return b.npc end
	local find = type(root.objectives) == "table" and root.objectives.npcIdFor
	if type(find) == "function" and not isTrash(b) then
		local ok, id = pcall(find, unit)
		if ok and tonumber(id) then return tonumber(id) end
	end
	return not other and b.npc or nil
end
api.dungeonBossNpc = npcOf -- (tests)
-- show a boss on a model frame: its model number, else its creature; true when something was set
local function setBossModel(m, b)
	local d = displayOf(b)
	if d then return (pcall(m.SetDisplayInfo, m, d)) end
	local npc = npcOf(b)
	if npc and m.SetCreature then return (pcall(m.SetCreature, m, npc)) end
	return false
end
local function swapUnit(b)
	local _, other = splitName(b)
	if not (other and ns.db) then return false end
	ns.db.bossUnitPick = type(ns.db.bossUnitPick) == "table" and ns.db.bossUnitPick or {}
	ns.db.bossUnitPick[b.name] = not picked(b) and 2 or nil
	return true
end

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function clock(sec)
	if api.statsClock then return api.statsClock(sec) end
	sec = math.max(math.floor(tonumber(sec) or 0), 0)
	if sec >= 3600 then return ("%d:%02d:%02d"):format(math.floor(sec / 3600), math.floor((sec % 3600) / 60), sec % 60) end
	return ("%d:%02d"):format(math.floor(sec / 60), sec % 60)
end
local function inCombat() return InCombatLockdown and InCombatLockdown() end

local holder -- the frame in the card body that holds the line and the portraits
local portraits, clicks = {}, {}
local statLine, statHover
local placed = {} -- [i] = boss for the click button i
local function killedNow(b) return api.dungeonRunKilled and api.dungeonRunKilled(b.name, b.npc) or false end

-- 3D model (shift-click) --------------------------------------------------------------------------------------------
local viewer
local function showModel(b)
	if not b then return end
	if not viewer then
		local kit = api.themeKit
		local f = CreateFrame("Frame", "ForeverTrackerPlusBossModel", UIParent)
		f:SetSize(300, 340)
		f:SetPoint("CENTER", 0, 40)
		f:SetFrameStrata("DIALOG")
		f:SetToplevel(true)
		f:EnableMouse(true)
		f:SetMovable(true)
		f:SetClampedToScreen(true)
		f:RegisterForDrag("LeftButton")
		f:SetScript("OnDragStart", f.StartMoving)
		f:SetScript("OnDragStop", f.StopMovingOrSizing)
		if type(UISpecialFrames) == "table" then tinsert(UISpecialFrames, "ForeverTrackerPlusBossModel") end
		if kit then
			kit.solid(f, "BACKGROUND", kit.C.window, 0.98):SetAllPoints()
			kit.border(f, kit.C.edge, 1, "BORDER")
		end
		f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		f.title:SetPoint("TOP", 0, -10)
		local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
		close:SetPoint("TOPRIGHT", -2, -2)
		f.model = CreateFrame("PlayerModel", nil, f)
		f.model:SetPoint("TOPLEFT", 8, -30)
		f.model:SetPoint("BOTTOMRIGHT", -8, 26)
		f.hint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
		f.hint:SetPoint("BOTTOM", 0, 8)
		f.hint:SetText("Drag to turn it. Mouse wheel to zoom.")
		-- turn by dragging, zoom with the wheel
		f.model:EnableMouse(true)
		f.model:EnableMouseWheel(true)
		f.model:SetScript("OnMouseDown", function(self) self.dragX = GetCursorPosition() end)
		f.model:SetScript("OnMouseUp", function(self) self.dragX = nil end)
		f.model:SetScript("OnUpdate", function(self)
			if not self.dragX then return end
			local x = GetCursorPosition()
			self.facing = (self.facing or 0) + (x - self.dragX) / 80
			self.dragX = x
			pcall(self.SetFacing, self, self.facing)
		end)
		f.model:SetScript("OnMouseWheel", function(self, delta)
			self.zoom = math.min(math.max((self.zoom or 0) + delta * 0.1, 0), 0.9)
			pcall(self.SetPortraitZoom, self, self.zoom)
		end)
		viewer = f
	end
	local unit, other = unitOf(b)
	viewer.title:SetText((other and ("%s  |cffb8a888(%s)|r"):format(unit, b.name) or b.name) .. (b.lvl and b.lvl < 99 and ("  |cffb8a888(level %d)|r"):format(b.lvl) or ""))
	local m = viewer.model
	m.facing, m.zoom = 0, 0
	pcall(m.ClearModel, m)
	setBossModel(m, b)
	viewer.boss = b
	pcall(m.SetPortraitZoom, m, 0)
	pcall(m.SetFacing, m, 0)
	viewer:Show()
end
api.dungeonShowBossModel = showModel

-- the tooltip of a boss ---------------------------------------------------------------------------------------------
-- 3.3.3 (user: "If shift is held, describe each boss ability."): each ability with its icon, cast time and the game's
-- text, in place of the loot (so the tooltip fits the screen). A text the game has not loaded yet is asked for, and the
-- tooltip is drawn again a moment later.
local bossTooltip
local waits = 0
local function abilityLines(owner, b, abil)
	local missing, seen = false, {}
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine("Abilities", 1, 0.82, 0)
	for _, a in ipairs(abil) do
		local k = tostring(a.name) .. tostring(a.desc)
		if not a.tactic and not seen[k] then
			seen[k] = true
			local extra = {}
			if a.cast then extra[#extra + 1] = a.cast end
			if a.tags then extra[#extra + 1] = a.tags end
			GameTooltip:AddDoubleLine((a.icon and ("|T%s:14|t "):format(a.icon) or "") .. a.name, table.concat(extra, ", "),
				0.94, 0.75, 0.38, 0.6, 0.6, 0.6)
			if a.desc then GameTooltip:AddLine(a.desc, 0.85, 0.85, 0.85, true)
			else
				if a.id and C_Spell and C_Spell.RequestLoadSpellData then
					missing = true
					pcall(C_Spell.RequestLoadSpellData, a.id)
				end
				GameTooltip:AddLine("The game has no text for it", 0.6, 0.6, 0.6)
			end
		end
	end
	if missing and waits < 5 and C_Timer and C_Timer.After then
		waits = waits + 1
		C_Timer.After(0.3, function()
			if GameTooltip:IsShown() and GameTooltip:GetOwner() == owner and IsShiftKeyDown() then bossTooltip(owner, b) end
		end)
	end
end
local function dropText(b, id)
	return api.lootDropText and api.lootDropText(b.npc, id, b.drop) or ""
end
-- 3.3.4: the boss card (BossNotes.lua) or the tooltip is up for this portrait
local function tipOn(owner)
	if api.bossCardOwner and api.bossCardOwner() == owner then return true end
	return GameTooltip:IsShown() and GameTooltip:GetOwner() == owner or false
end
bossTooltip = function(owner, b)
	if not b then return end
	-- 3.3.4 (the "Trail" look): our own card beside the portrait; the tooltip below only when the card cannot show
	if api.showBossCard then
		local unit, other = unitOf(b)
		if api.showBossCard(owner, b, { unit = unit, other = other, killed = killedNow(b), trash = isTrash(b) }) then return end
	end
	local abil = api.bossAbilities and api.bossAbilities(b.npc, b.name)
	local hasAbil = false
	for _, a in ipairs(abil or {}) do if not a.tactic then hasAbil = true end end
	local detail = hasAbil and IsShiftKeyDown and IsShiftKeyDown() and true or false
	owner.ftpTip = true; GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
	GameTooltip:SetText(b.name, 1, 0.82, 0)
	local unit, other = unitOf(b)
	if other then
		GameTooltip:AddLine(("Two units: showing %s (%s is the other)"):format(unit, other), 0.75, 0.75, 0.75, true)
		GameTooltip:AddLine(("Right-click: show %s"):format(other), 0.6, 0.85, 1)
	end
	local parts = {}
	-- 3.3.16: 999 in the data is a skull (raid bosses): "Boss", not "Level 999"
	if b.lvl then parts[#parts + 1] = b.lvl >= 99 and "Boss" or ("Level %d"):format(b.lvl) end
	if b.rare then parts[#parts + 1] = "Rare" end
	if #parts > 0 then GameTooltip:AddLine(table.concat(parts, ", "), 0.75, 0.75, 0.75) end
	-- 3.2.6 (user: "summoned bosses"): how it is summoned, or its event (BossNotes.lua)
	local note = api.bossNote and api.bossNote(b)
	if note then
		GameTooltip:AddLine(note.how, 0.69, 0.53, 1, true)
		if note.optional then GameTooltip:AddLine("Not needed for the clear", 0.6, 0.6, 0.6) end
	end
	-- 3.3.11: its item for this week's "In Demand" quest (WeeklyDemand.lua)
	local weekly = api.weeklyDemandLine and api.weeklyDemandLine(b)
	if weekly then GameTooltip:AddLine(weekly, 1, 0.82, 0, true) end
	if killedNow(b) then GameTooltip:AddLine("Killed this run", 0.3, 0.9, 0.3) end
	-- 3.2.6 (user: "Tooltip after killing should show what dropped, who rolled what, and won won it."): once killed, its
	-- drops this run (blue or better, LootHistory.lua), each with the party's rolls and who won it
	local dropped = {}
	if killedNow(b) and api.lootHistoryBossDrops and not detail then
		local run = api.dungeonRunInfo and api.dungeonRunInfo()
		local drops = api.lootHistoryBossDrops(b.name, run and run.wall or 0)
		GameTooltip:AddLine(" ")
		if #drops == 0 then
			GameTooltip:AddLine("Dropped: nothing blue or better seen", 0.6, 0.6, 0.6)
		else
			GameTooltip:AddLine("Dropped", 1, 0.82, 0)
		end
		local KIND = { need = "|cffff8040Need|r", greed = "|cffe0d060Greed|r", de = "|cffc080ffDisenchant|r", pass = "|cff9d9d9dPass|r" }
		for _, x in ipairs(drops) do
			dropped[x.id] = true
			local info, icon = api.lootItemInfo(x.id)
			icon = info and info.icon or icon
			local name = info and info.link or ("|cff9d9d9d(item %d)|r"):format(x.id)
			local who = x.mine and "Won by |cff5fd068You|r" or x.won and ("Won by |cff5fd068%s|r"):format(x.won) or "|cff9d9d9dnot won yet|r"
			GameTooltip:AddDoubleLine((icon and ("|T%s:14|t "):format(icon) or "") .. name
				.. " |cffb3b3b3" .. dropText(b, x.id) .. "|r", who, 1, 1, 1, 0.85, 0.85, 0.85)
			local rolls = {}
			for _, r in ipairs(x.rolls or {}) do rolls[#rolls + 1] = r end
			table.sort(rolls, function(p, q) return (p.r or -1) > (q.r or -1) end)
			for _, r in ipairs(rolls) do
				local won = x.won and r.p == x.won
				GameTooltip:AddDoubleLine("    " .. (won and ("|cff5fd068%s|r"):format(r.p) or tostring(r.p)),
					(KIND[r.k] or tostring(r.k or "?")) .. (r.r and ("  %d"):format(r.r) or ""), 0.85, 0.85, 0.85, 1, 1, 1)
			end
		end
	end
	-- its drops: wanted ones first (favourites, best in slot), then the likeliest; at most 8
	local list = {}
	for _, it in ipairs(b.items or {}) do
		local id = type(it) == "number" and it or nil
		if id and not dropped[id] and not detail then
			local want = api.lootFav(id) or (api.lootVerdict and api.lootVerdict(id))
			list[#list + 1] = { id = id, want = want and true or false, chance = api.lootDropChance(b.npc, id, b.drop) or 0 }
		end
	end
	table.sort(list, function(x, y)
		if x.want ~= y.want then return x.want end
		return x.chance > y.chance
	end)
	if #list > 0 then GameTooltip:AddLine(" ") end
	-- 3.3.3 (user: "when you kill a boss show what could've dropped still"): killed: the rest of its loot
	if #list > 0 and killedNow(b) and api.lootHistoryBossDrops then
		GameTooltip:AddLine(next(dropped) and "Could also have dropped" or "Could have dropped", 1, 0.82, 0)
	end
	for i = 1, math.min(#list, 8) do
		local e = list[i]
		local info, icon = api.lootItemInfo(e.id)
		icon = info and info.icon or icon
		local name = info and info.link or ("|cff9d9d9d(item %d)|r"):format(e.id)
		local star = api.lootFav(e.id) and " |cfff0c060*|r" or ""
		GameTooltip:AddDoubleLine((icon and ("|T%s:14|t "):format(icon) or "") .. name .. star,
			dropText(b, e.id), 1, 1, 1, 0.7, 0.7, 0.7)
	end
	if #list > 8 then GameTooltip:AddLine(("and %d more"):format(#list - 8), 0.6, 0.6, 0.6) end
	-- 3.2.6: its abilities (BossSpells.lua, LootExtras.lua api.bossAbilities)
	-- 3.2.6 (user: "Update + 1, 2"): how the fight goes (BossTactics.lua)
	local how = api.bossTacticsText and api.bossTacticsText(b.name)
	if how then
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(how, 0.85, 0.85, 0.85, true)
	end
	if detail then abilityLines(owner, b, abil)
	elseif abil then
		local names = {}
		for _, a in ipairs(abil) do if not a.tactic and #names < 6 then names[#names + 1] = a.name end end
		GameTooltip:AddLine(" ")
		if #names > 0 then
			GameTooltip:AddLine("|cfff0c060Abilities:|r " .. table.concat(names, ", ") .. (#abil > #names + (how and 1 or 0)
				and ", ..." or ""), 0.85, 0.85, 0.85, true)
		end
	end
	GameTooltip:AddLine(" ")
	if not isTrash(b) then
		GameTooltip:AddLine(ns.db and ns.db.bossSkull == false and "Click: target it" or "Click: target it and mark it with a skull",
			0.56, 0.75, 0.94)
	end
	GameTooltip:AddLine("Shift-click: its 3D model", 0.56, 0.75, 0.94)
	if rawget(_G, "ForeverDungeonJournal_NS") then
		GameTooltip:AddLine("Shift-right-click: its loot in DungeonJournal", 0.56, 0.75, 0.94)
	end
	if hasAbil and not detail then GameTooltip:AddLine("Hold Shift: what its abilities do", 0.56, 0.75, 0.94) end
	GameTooltip:Show()
end

-- 3.2.6 (user picked, an idea from DungeonJournal): a click that targets a boss also marks it with the skull
-- (db.bossSkull, on by default). After the protected click (the target is set by then); not on a dead boss, not when it
-- has the skull already (a second mark would take it off), and in a raid only as its leader or an assistant.
local skulled -- the boss we marked last: run .. "|" .. name
local function markSkull(b)
	if ns.db and ns.db.bossSkull == false then return false end
	if not (UnitExists and UnitExists("target") and SetRaidTarget) then return false end
	local name = UnitName("target")
	if type(name) ~= "string" or isSecret(name) or name ~= (unitOf(b)) then return false end
	if UnitIsDead and UnitIsDead("target") then return false end
	-- 3.3.4: the game can hide which mark it has (a secret value: comparing it is an error). Then what we marked counts.
	local okI, index = pcall(GetRaidTargetIndex or function() end, "target")
	local info = api.dungeonRunInfo and api.dungeonRunInfo()
	local mine = tostring(info and info.wall) .. "|" .. name
	if okI and isSecret(index) then
		if skulled == mine then return false end
	elseif okI and index == 8 then return false end
	if IsInRaid and IsInRaid() and not ((UnitIsGroupLeader and UnitIsGroupLeader("player"))
		or (UnitIsGroupAssistant and UnitIsGroupAssistant("player"))) then return false end
	local done = pcall(SetRaidTarget, "target", 8)
	if done then skulled = mine end
	return done
end
api.dungeonMarkSkull = markSkull -- (tests)

-- the protected click buttons ---------------------------------------------------------------------------------------
local paint -- (below; the right-click swap repaints)
local panelBoss = setmetatable({}, { __mode = "k" })
local function clickButton(i)
	local c = clicks[i]
	if c then return c end
	local ok, btn = pcall(CreateFrame, "Button", "ForeverTrackerPlusBossTarget" .. i, UIParent, "SecureActionButtonTemplate")
	if not ok or not btn then return nil end
	btn:RegisterForClicks("AnyUp", "AnyDown")
	btn:SetFrameStrata("HIGH")
	-- only a plain left click is an action; any other click is ours (an action type the game does not know is none)
	btn:SetAttribute("type1", "macro")
	for _, k in ipairs({ "type2", "shift-type1", "shift-type2", "ctrl-type1", "alt-type1" }) do btn:SetAttribute(k, "ftpnone") end
	btn:HookScript("OnClick", function(self, button, down)
		if down then return end
		local b = placed[i]
		if not b then return end
		if not IsShiftKeyDown() then
			if button == "LeftButton" then markSkull(b)
			elseif button == "RightButton" and swapUnit(b) then
				-- the other unit: its model on the card (and in the model window, if open), targeted out of combat
				if portraits[i] then paint(portraits[i], b) end
				if viewer and viewer:IsShown() and viewer.boss == b then showModel(b) end
				if not inCombat() then self:SetAttribute("macrotext1", "/targetexact " .. (unitOf(b))) end
				if tipOn(self) then bossTooltip(self, b) end
			end
			return
		end
		-- the NPC panel's 3D model left of the card, and its journal click (NpcPanel.lua), as before
		if api.npcPanelBossClick then
			-- (only for the call: a button that keeps a boss is taken for DungeonJournal's, and gets its hint and its
			-- clicks a second time. The same table each time: a second click closes the model)
			panelBoss[b] = panelBoss[b] or { name = b.name, npcID = b.npc }
			self.boss = panelBoss[b]
			api.npcPanelBossClick(self, button)
			self.boss = nil
			return
		end
		if button == "LeftButton" then showModel(b)
		elseif button == "RightButton" and api.openBossInJournal then api.openBossInJournal(b) end
	end)
	btn:SetScript("OnEnter", function(self)
		local p = portraits[i]
		if p and p.hl then p.hl:Show() end
		waits = 0
		bossTooltip(self, placed[i])
	end)
	btn:SetScript("OnLeave", function()
		local p = portraits[i]
		if p and p.hl then p.hl:Hide() end
		if api.hideBossCard then api.hideBossCard() end
		GameTooltip:Hide()
	end)
	btn:Hide()
	clicks[i] = btn
	return btn
end
-- Shift pressed or let go over a boss: its abilities show or hide
local shiftWatch = CreateFrame("Frame")
pcall(shiftWatch.RegisterEvent, shiftWatch, "MODIFIER_STATE_CHANGED")
local function onShift(_, _, key)
	if key ~= "LSHIFT" and key ~= "RSHIFT" then return end
	for i, btn in pairs(clicks) do
		if placed[i] and tipOn(btn) then waits = 0; bossTooltip(btn, placed[i]) return end
	end
end
shiftWatch:SetScript("OnEvent", onShift)
api.dungeonBossShift = function(key) onShift(nil, nil, key) end -- (tests)
-- out of combat: each click button over its portrait (UIParent coordinates), the rest hidden
local function placeClicks()
	if inCombat() then return end
	local ui = UIParent:GetEffectiveScale()
	for i, btn in pairs(clicks) do
		local p = portraits[i]
		local b = placed[i]
		local shown = p and p:IsVisible() and b
		local left, top = shown and p:GetLeft(), shown and p:GetTop()
		if shown and left and top then
			local s = p:GetEffectiveScale() / ui
			btn:ClearAllPoints()
			btn:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left * s, top * s)
			btn:SetSize(p:GetWidth() * s, p:GetHeight() * s)
			btn:SetAttribute("macrotext1", isTrash(b) and "" or ("/targetexact " .. (unitOf(b))))
			btn:Show()
		else
			btn:Hide()
		end
	end
end
api.dungeonPlaceBossClicks = placeClicks

-- 3.2.6: the rares seen in this run: [run start .. ":" .. NPC ID] = true (a new run: new keys)
local seenRares = {}
local function runKey()
	local run = api.dungeonRunInfo and api.dungeonRunInfo()
	return run and tostring(run.wall or run.start) or "none"
end
local function rareSeen(b) return b.npc ~= nil and seenRares[runKey() .. ":" .. b.npc] == true end
-- a unit you see: a rare on the card -> seen, its portrait at full strength
local function noticeUnit(unit)
	local okG, guid = pcall(UnitGUID, unit)
	if not okG or type(guid) ~= "string" or isSecret(guid) then return end
	local kind, _, _, _, _, npc = strsplit("-", guid)
	if kind ~= "Creature" then return end
	npc = tonumber(npc)
	if not npc then return end
	for i, b in pairs(placed) do
		if b.rare and b.npc == npc and not seenRares[runKey() .. ":" .. npc] then
			seenRares[runKey() .. ":" .. npc] = true
			if portraits[i] then paint(portraits[i], b) end
			-- (the Trail look: a rare that is up gets a bigger place and its name)
			if trailLook() and api.applyLayout then api.applyLayout() end
		end
	end
end
api.dungeonNoticeUnit = noticeUnit -- (tests)

-- 3.2.6 (user: "Add option in animation settings to disable 3d boss portrait animation."): GENERAL > Animations >
-- "3D boss portraits move" (kind "bossmodels"; also off with All animations off). Off: each model is frozen on its
-- first standing frame. (Not the combat rule of the other animations: the models do not change in a fight.)
local function modelsMove()
	local db = ns.db
	if not db then return true end
	return not (db.animations == false or (type(db.animOff) == "table" and db.animOff.bossmodels))
end
api.dungeonBossModelsMove = modelsMove -- (tests)
local function applyMotion(m)
	if modelsMove() then
		if m.ftpFrozen then m.ftpFrozen = nil; pcall(m.SetAnimation, m, 0) end
	else
		m.ftpFrozen = true
		pcall(m.FreezeAnimation, m, 0, 0, 0)
	end
end

-- a portrait -------------------------------------------------------------------------------------------------------
local function portrait(i)
	local p = portraits[i]
	if p then return p end
	p = CreateFrame("Frame", nil, holder)
	p:SetSize(SIZE, SIZE)
	local bg = p:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0.05, 0.04, 0.03, 1)
	p.bg = bg
	p.model = CreateFrame("PlayerModel", nil, p)
	p.model:SetPoint("TOPLEFT", 1, -1)
	p.model:SetPoint("BOTTOMRIGHT", -1, 1)
	-- (a model loads after SetDisplayInfo; frozen again once it has)
	pcall(p.model.SetScript, p.model, "OnModelLoaded", function(self)
		if not modelsMove() then self.ftpFrozen = true; pcall(self.FreezeAnimation, self, 0, 0, 0) end
	end)
	-- 3.2.6 (user: "Add an option in /qt settings to swap to 2d boss frames."): a flat portrait instead of the model
	p.flat = p:CreateTexture(nil, "ARTWORK")
	p.flat:SetPoint("TOPLEFT", 1, -1)
	p.flat:SetPoint("BOTTOMRIGHT", -1, 1)
	p.flat:Hide()
	p.skull = p:CreateTexture(nil, "ARTWORK")
	p.skull:SetPoint("CENTER")
	p.skull:SetTexture(SKULL)
	-- the veil and the check sit on their own frame above the model (a model draws over its parent's textures)
	p.over = CreateFrame("Frame", nil, p)
	p.over:SetAllPoints()
	p.over:SetFrameLevel(p.model:GetFrameLevel() + 2)
	p.veil = p.over:CreateTexture(nil, "ARTWORK")
	p.veil:SetAllPoints()
	p.veil:SetColorTexture(0, 0, 0, 0.6)
	-- the corners in the card's colour make the portrait round; the ring on its edge, the next boss's glow round it
	p.cover = p.over:CreateTexture(nil, "ARTWORK", nil, 2)
	p.cover:SetAllPoints()
	p.cover:SetTexture(TRAIL .. "Cover")
	p.glow = p.over:CreateTexture(nil, "ARTWORK", nil, 3)
	p.glow:SetPoint("CENTER")
	p.glow:SetTexture(TRAIL .. "Glow")
	p.glow:SetBlendMode("ADD")
	p.glow:SetVertexColor(EMBER[1], EMBER[2], EMBER[3], 1)
	p.ring = p.over:CreateTexture(nil, "OVERLAY")
	p.ring:SetAllPoints()
	p.ring:SetTexture(TRAIL .. "Ring")
	p.check = p.over:CreateTexture(nil, "OVERLAY", nil, 6)
	p.check:SetSize(15, 15)
	p.check:SetPoint("BOTTOMRIGHT", 3, -2)
	p.check:SetTexture(TRAIL .. "Check")
	p.star = p.over:CreateTexture(nil, "OVERLAY", nil, 7)
	p.star:SetSize(16, 16)
	p.star:SetPoint("TOPRIGHT", 4, 4)
	p.star:SetTexture(SILVER_STAR)
	-- 3.3.11: a gold scroll on a boss of this week's "In Demand" quest whose item you do not have yet
	p.weekly = p.over:CreateTexture(nil, "OVERLAY", nil, 7)
	p.weekly:SetPoint("TOPLEFT", -3, 3)
	p.weekly:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Textures\\Icons\\Scroll")
	p.weekly:SetVertexColor(1, 0.82, 0, 1)
	p.weekly:Hide()
	p.hl = p.over:CreateTexture(nil, "ARTWORK", nil, 1)
	p.hl:SetAllPoints()
	p.hl:SetColorTexture(1, 0.9, 0.6, 0.18)
	p.hl:Hide()
	p.edges = {}
	for _, side in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 },
		{ "TOPLEFT", "BOTTOMLEFT", 1, nil }, { "TOPRIGHT", "BOTTOMRIGHT", 1, nil } }) do
		local t = p.over:CreateTexture(nil, "OVERLAY")
		t:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
		t:SetPoint(side[1]); t:SetPoint(side[2])
		if side[3] then t:SetWidth(side[3]) end
		if side[4] then t:SetHeight(side[4]) end
		t:Hide()
		p.edges[#p.edges + 1] = t
	end
	portraits[i] = p
	return p
end

-- a portrait's parts in the look chosen now (only when it changed)
local function dress(p)
	local classic = classicLook()
	if (p.ftpClassic or false) == classic then return end
	p.ftpClassic = classic
	for _, t in ipairs(p.edges) do t:SetShown(classic) end
	p.cover:SetShown(not classic)
	p.ring:SetShown(not classic)
	p.bg:Show()
	p.check:ClearAllPoints()
	p.star:ClearAllPoints()
	if classic then
		p.check:SetSize(20, 20)
		p.check:SetPoint("CENTER")
		p.check:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
		p.star:SetPoint("BOTTOMRIGHT", 3, -3)
	else
		p.check:SetSize(15, 15)
		p.check:SetPoint("BOTTOMRIGHT", 3, -2)
		p.check:SetTexture(TRAIL .. "Check")
		p.star:SetPoint("TOPRIGHT", 4, 4)
	end
end
paint = function(p, b)
	dress(p)
	local d = displayOf(b)
	local npc = not d and npcOf(b) or nil
	local dead = killedNow(b)
	local size = p.ftpSize or SIZE
	-- (ftpFlat: the folded card's portrait lies on a picture: the flat one is round by itself, a model's corners are not)
	local flat = (ns.db and ns.db.bossPortrait2D == true or p.ftpFlat) and SetPortraitTextureFromCreatureDisplayID ~= nil
	if d and flat then
		-- the 2D look: the game's flat portrait of the boss (as on unit frames)
		p.skull:Hide()
		p.model:Hide()
		p.display = nil
		if p.flatDisplay ~= d then
			p.flatDisplay = d
			pcall(SetPortraitTextureFromCreatureDisplayID, p.flat, d)
		end
		p.flat:Show()
	elseif d or npc then
		-- (no model number: the creature, in 3D also in the 2D look; the game has no flat portrait by NPC ID)
		p.flat:Hide()
		p.skull:Hide()
		p.model:Show()
		local key = d or ("npc:" .. npc)
		if p.display ~= key then
			p.display = key
			pcall(p.model.ClearModel, p.model)
			setBossModel(p.model, b)
			pcall(p.model.SetPortraitZoom, p.model, 1)
			p.model.ftpFrozen = nil
		end
		applyMotion(p.model)
	else
		p.flat:Hide()
		p.model:Hide()
		p.skull:Show()
		-- the Trash: a loot bag (the icon's edge cut off); a boss with no look: the skull
		if isTrash(b) then
			p.skull:SetTexture(LOOT_BAG); p.skull:SetTexCoord(0.08, 0.92, 0.08, 0.92); p.skull:SetSize(size * 0.68, size * 0.68)
		else
			p.skull:SetTexture(SKULL); p.skull:SetTexCoord(0, 1, 0, 1); p.skull:SetSize(size * 0.62, size * 0.62)
		end
	end
	p.veil:SetShown(dead)
	p.check:SetShown(dead)
	local isNext = p.ftpNext and not dead
	local col = (dead or isNext) and EMBER or GREY
	p.ring:SetVertexColor(col[1], col[2], col[3], 1)
	p.glow:SetShown(isNext and true or false)
	p.star:SetShown(b.rare and true or false)
	-- a rare not killed yet: faded (it may not be up)
	-- 3.2.6: a summoned or event boss not killed yet is faded too (it is not there until called)
	-- 3.2.6 (user: "Rares should be 50% opacity until confirmed in instance."): a rare at 50% until it is seen in
	-- this run (your target, the mouse over it or its name plate: rareSeen) or killed
	local note = api.bossNote and api.bossNote(b)
	local faded = ((b.rare and not rareSeen(b)) or (not b.rare and note and note.optional)) and not dead
	p.model:SetAlpha(faded and 0.5 or 1)
	p.skull:SetAlpha(faded and 0.5 or 1)
	p.flat:SetAlpha(faded and 0.5 or 1)
	local wanted, _, have
	if api.weeklyDemandBoss then wanted, _, have = api.weeklyDemandBoss(b) end
	local mark = math.max(math.floor(size * 0.42), 10)
	p.weekly:SetSize(mark, mark)
	local marked = wanted ~= nil and not have and not dead
	p.weekly:SetShown(marked)
	if api.animWeeklyPulse then api.animWeeklyPulse(p.weekly, marked and isNext) end
	p.qtsDead = dead
	if trailLook() then
		-- a boss dead in your raid lock: a lock, not a check; the Trash is no stop: no ring; a rare: its star when it is up
		local locked = dead and api.dungeonRunSaved ~= nil and api.dungeonRunSaved(b.name, b.npc)
		p.check:SetTexture(TRAIL .. (locked and "Lock" or "Check"))
		local badge = math.max(math.floor(size * 0.4), 9)
		p.check:SetSize(badge, badge)
		p.ring:SetShown(not isTrash(b))
		local up = b.rare and rareSeen(b) and not dead
		p.star:SetShown(up and true or false)
		if up then p.ring:SetVertexColor(0.88, 0.89, 0.93, 1) end
		if isNext then p.ring:SetVertexColor(1, 0.75, 0.44, 1) end
		local round = p.ftpFlat and p.flat:IsShown()
		p.cover:SetShown(not round)
		p.bg:SetShown(not round and not isTrash(b))
	end
end

-- the layout ------------------------------------------------------------------------------------------------------
-- under the card's name line: top (px from the body's top), width; returns the height used (0: nothing here)
local lastKey
local segs, foot = {}, nil -- the trail's pieces (piece i: from boss i to the next one in its row), the line under it
-- a boss that counts for "all bosses killed" (no rare, no optional one; BossNotes.lua)
local function counts(b)
	if api.bossCounts then return api.bossCounts(b) end
	return not b.rare
end
-- the list's next boss (its place), how many that count are dead, and how many there are
local function progress(list)
	local nextI, done, total = nil, 0, 0
	for i, b in ipairs(list) do
		if counts(b) and not isTrash(b) then
			total = total + 1
			if killedNow(b) then done = done + 1 elseif not nextI then nextI = i end
		end
	end
	return nextI, done, total
end
api.dungeonTrailProgress = progress -- (tests)
-- the places: how many rows, how many in each, a place's width, a portrait's size
local function grid(n, width)
	local inner = width - 2 * PAD
	local most = math.max(math.floor(inner / CELL_MIN), 1)
	local rows = math.max(math.ceil(n / most), 1)
	local perRow = math.max(math.ceil(n / rows), 1)
	local cell = math.min(inner / perRow, CELL_MAX)
	return rows, perRow, cell, math.min(SIZE, math.floor(cell - NEXT_MORE + 1))
end
api.dungeonTrailGrid = grid -- (tests)
-- the portraits (sizes, paint), the trail and the foot line; y: the trail's top under the holder's top. Again on each
-- kill, so the next boss grows at once
local function placeTrail(list, width, y)
	local n = #list
	if classicLook() then
		local left = math.floor((width - math.min(n, PER_ROW) * (SIZE + GAP) + GAP) / 2)
		for i, b in ipairs(list) do
			local p = portraits[i]
			local col, row = (i - 1) % PER_ROW, math.floor((i - 1) / PER_ROW)
			p.ftpNext, p.ftpSize = false, SIZE
			p:SetSize(SIZE, SIZE)
			p:SetFrameLevel((holder:GetFrameLevel() or 1) + 1)
			p:ClearAllPoints()
			p:SetPoint("TOPLEFT", holder, "TOPLEFT", left + col * (SIZE + GAP), -(y + row * (SIZE + GAP)))
			paint(p, b)
		end
		for _, seg in pairs(segs) do seg:Hide() end
		foot:Hide()
		return
	end
	foot:Show()
	local _, perRow, cell, size = grid(n, width)
	local big = size + NEXT_MORE
	local nextI, done, total = progress(list)
	for i, b in ipairs(list) do
		local p = portraits[i]
		local col, row = (i - 1) % perRow, math.floor((i - 1) / perRow)
		local inRow = math.min(n - row * perRow, perRow)
		local cx = width / 2 + (col - (inRow - 1) / 2) * cell
		local cy = y + row * (big + ROW_GAP) + big / 2
		p.ftpNext = i == nextI
		p.ftpSize = p.ftpNext and big or size
		p:SetSize(p.ftpSize, p.ftpSize)
		-- (the next one over its neighbours, or their corners cut its glow)
		p:SetFrameLevel((holder:GetFrameLevel() or 1) + (p.ftpNext and 8 or 1))
		p.glow:SetSize(p.ftpSize * 1.5, p.ftpSize * 1.5)
		p:ClearAllPoints()
		p:SetPoint("CENTER", holder, "TOPLEFT", cx, -cy)
		paint(p, b)
		local seg = segs[i]
		-- (user: "Trash shouldnt be connected to the last boss.")
		if col < inRow - 1 and not isTrash(list[i + 1]) then
			if not seg then
				seg = holder:CreateTexture(nil, "ARTWORK")
				seg:SetHeight(3)
				segs[i] = seg
			end
			local c = killedNow(b) and EMBER or GREY
			seg:SetColorTexture(c[1], c[2], c[3], 1)
			seg:ClearAllPoints()
			seg:SetPoint("LEFT", holder, "TOPLEFT", cx, -cy)
			seg:SetWidth(cell)
			seg:Show()
		elseif seg then
			seg:Hide()
		end
	end
	for i = n + 1, #segs do if segs[i] then segs[i]:Hide() end end
	-- the foot: "Next: <boss>" at the left (DungeonPlus.lua's entry: the boss just killed, struck through, or the next
	-- one with its abilities on hover), the count at the right
	local e = api.dungeonFootEntry
	local text = e and e.text or nil
	if type(text) == "function" then text = text() end
	if not text then
		local b = nextI and list[nextI]
		text = b and ("Next: |cffffffff%s|r"):format((unitOf(b))) or (total > 0 and "|cffffffffAll bosses killed|r" or "")
	end
	foot.text:SetText(text)
	foot.count:SetText(total > 0 and ("%d of %d"):format(done, total) or "")
	foot.tip = e and e.tip or nil
	foot:EnableMouse(foot.tip ~= nil) -- (else a click there goes to the card)
	if e and e.strike then
		if foot.struck ~= e.strike and api.animStrike then foot.struck = e.strike; api.animStrike(foot) end
	elseif api.animStrikeClear then
		foot.struck = nil
		api.animStrikeClear(foot)
	end
end
local trail -- the last placeTrail's { list, width, y }
local hideTrail -- (the Trail look's own parts, below)
local function makeHolder(body)
	if not holder then
		holder = CreateFrame("Frame", nil, body)
		statLine = holder:CreateFontString(nil, "OVERLAY", "ForeverTrackerPlusFirstFont")
		statLine:SetJustifyH("LEFT")
		statLine:SetShadowOffset(1, -1)
		statLine:SetShadowColor(0, 0, 0, 1)
		statLine:SetTextColor(EMBER[1], EMBER[2], EMBER[3])
		foot = CreateFrame("Frame", nil, holder)
		foot.text = foot:CreateFontString(nil, "OVERLAY", "ForeverTrackerPlusFirstFont")
		foot.text:SetJustifyH("LEFT")
		foot.text:SetWordWrap(false)
		foot.text:SetTextColor(EMBER[1], EMBER[2], EMBER[3])
		foot.count = foot:CreateFontString(nil, "OVERLAY", "ForeverTrackerPlusFirstFont")
		foot.count:SetJustifyH("RIGHT")
		foot.count:SetTextColor(0.71, 0.69, 0.66)
		for _, fs in ipairs({ foot.text, foot.count }) do fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 1) end
		foot.count:SetPoint("RIGHT")
		foot.text:SetPoint("LEFT")
		foot.text:SetPoint("RIGHT", foot.count, "LEFT", -8, 0)
		foot:SetScript("OnEnter", function(self)
			if not self.tip then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			for i, t in ipairs(self.tip()) do
				if type(t) ~= "table" then t = { t, 0.85, 0.85, 0.85 } end
				if i == 1 then GameTooltip:SetText(t[1], t[2], t[3], t[4]) else GameTooltip:AddLine(t[1], t[2], t[3], t[4], true) end
			end
			GameTooltip:Show()
		end)
		foot:SetScript("OnLeave", function() GameTooltip:Hide() end)
		-- 3.2.6 (user: "When you hover the timer it should show only splits, when you hover the currency it should show
		-- only the gold looted info, when you hover the death counter it should show only the death counter info."): one
		-- hover area per part (placed with the parts, api.dungeonBossesTick); the deaths' own is Dungeon.lua's
		statHover = CreateFrame("Frame", nil, holder)
		statHover:EnableMouse(true)
		statHover:SetScript("OnEnter", function(self)
			local tip = api.dungeonSplitsTip and api.dungeonSplitsTip()
			if not tip then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			for i, l in ipairs(tip) do
				if type(l) == "table" then
					if i == 1 then GameTooltip:SetText(l[1], l[2], l[3], l[4]) else GameTooltip:AddLine(l[1], l[2], l[3], l[4], true) end
				elseif i == 1 then GameTooltip:SetText(l) else GameTooltip:AddLine(l, 1, 1, 1, true) end
			end
			GameTooltip:Show()
		end)
		statHover:SetScript("OnLeave", function() GameTooltip:Hide() end)
	end
	if holder:GetParent() ~= body then holder:SetParent(body) end
end
function api.dungeonBossesLayout(body, top, width, fontFile, fontSize, fontFlags)
	local key, e = (api.lootHere or function() end)()
	if not e then api.dungeonBossesHide(); return 0 end
	makeHolder(body)
	hideTrail()
	holder:ClearAllPoints()
	holder:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -top)
	holder:SetWidth(width)
	if fontFile then
		statLine:SetFont(fontFile, fontSize or 12, fontFlags)
		foot.text:SetFont(fontFile, fontSize or 12, fontFlags)
		foot.count:SetFont(fontFile, fontSize or 12, fontFlags)
	end
	-- (the line's parts and their hover areas are placed once a second by api.dungeonBossesTick)
	api.dungeonBossesTick()
	local classic = classicLook()
	local y = (fontSize or 12) + (classic and 8 or 10)
	local list = api.dungeonBossList and api.dungeonBossList() or e.bosses -- (no notBoss entries)
	local fresh = {}
	for i, b in ipairs(list) do
		local p = portrait(i)
		if p.SetAlpha then p:SetAlpha(1) end -- (after the Stratholme side fade)
		if not p:IsShown() or key ~= lastKey then fresh[#fresh + 1] = p end
		p:Show()
		placed[i] = b
		-- (a protected button gets its settings out of combat only; made after combat, placeClicks)
		if not inCombat() then clickButton(i) end
	end
	for i = #list + 1, #portraits do portraits[i]:Hide(); placed[i] = nil end
	trail = { list, width, y }
	placeTrail(list, width, y)
	-- the portraits drop in when they come into view (Animations.lua)
	if #fresh > 0 and api.animDropIn then pcall(api.animDropIn, fresh) end
	lastKey = key
	local rows, _, _, size = grid(#list, width)
	local footY = y + rows * (size + NEXT_MORE + ROW_GAP)
	foot:ClearAllPoints()
	foot:SetPoint("TOPLEFT", holder, "TOPLEFT", PAD, -footY)
	foot:SetSize(width - 2 * PAD, (fontSize or 12) + 4)
	local h = footY + (fontSize or 12) + 4 + 4
	if classic then h = y + math.ceil(#list / PER_ROW) * (SIZE + GAP) - GAP + 4 end
	holder:SetHeight(h)
	holder:Show()
	placeClicks()
	return h
end

---------------------------------------------------------------------------------------------------------------------
-- 3.3.4: the Trail look (the user's picture): the time and pace on the place's picture, the bosses on one path that
-- bends at each row's end, the next boss's own panel, your party's quests, the rares. All in one holder over the body.
---------------------------------------------------------------------------------------------------------------------
local TEX = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\"
local PANEL_TOP, PANEL_BOTTOM, PANEL_EDGE = { 0.165, 0.114, 0.071 }, { 0.09, 0.075, 0.059 }, { 0.541, 0.353, 0.173 }
local FACE, RARE, RARE_UP, ITEM_H = 46, 22, 30, 22
local tr -- the parts, made once
local mode -- "card", "dead" (all bosses dead) or "strip" (folded); nil: the original look
local now -- the last layout: { width, body, timeY, size, ... }
local function strW(fs)
	return tonumber((fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()) or (fs.GetStringWidth and fs:GetStringWidth())) or 0
end
-- the first text that fits the room (the last one when none does)
local function fitText(fs, texts, room)
	for i, t in ipairs(texts) do
		fs:SetText(t)
		if strW(fs) <= room or i == #texts then return t end
	end
end
-- a smaller font until the text fits (lowest: 9)
local function fitFont(fs, file, size, flags, room)
	fs:SetFont(file, size, flags)
	while size > 9 and strW(fs) > room do size = size - 1; fs:SetFont(file, size, flags) end
	return size
end
local function str(parent, color, justify)
	local fs = parent:CreateFontString(nil, "OVERLAY", "ForeverTrackerPlusFirstFont")
	fs:SetShadowOffset(1, -1)
	fs:SetShadowColor(0, 0, 0, 1)
	fs:SetTextColor(color[1], color[2], color[3])
	fs:SetJustifyH(justify or "LEFT")
	fs:SetWordWrap(false)
	return fs
end
local function flat(parent, layer, c, sub)
	local t = parent:CreateTexture(nil, layer, nil, sub)
	t:SetColorTexture(c[1], c[2], c[3], 1)
	return t
end
local function vertical(t, top, bottom)
	if not (t.SetGradient and CreateColor and pcall(t.SetGradient, t, "VERTICAL", CreateColor(bottom[1], bottom[2], bottom[3], 1),
		CreateColor(top[1], top[2], top[3], 1))) then t:SetVertexColor((top[1] + bottom[1]) / 2, (top[2] + bottom[2]) / 2, (top[3] + bottom[3]) / 2) end
end
local function mix(a, b, k) return { a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k } end
-- a click on a part of ours that has a tooltip is still a click on the card (fold, right-click menu)
local function passClick(f)
	f:SetScript("OnMouseUp", function(_, mouse)
		local body = holder and holder:GetParent()
		local fn = body and body.GetScript and body:GetScript("OnMouseUp")
		if fn then fn(body, mouse) end
	end)
end
local function itemTip(self)
	if not self.id then return end
	self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_LEFT")
	if GameTooltip.SetItemByID then pcall(GameTooltip.SetItemByID, GameTooltip, self.id)
	else pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. self.id) end
	GameTooltip:Show()
end
-- a line with a round picture, a name and a short note at the right (loot you want, your quest, you won)
local function itemRow(parent)
	local r = CreateFrame("Frame", nil, parent)
	r:SetHeight(ITEM_H)
	r.icon = api.trail.icon(r, 18)
	r.icon:SetPoint("LEFT")
	r.text = str(r, { 1, 1, 1 })
	r.note = str(r, api.trail.C.quiet, "RIGHT")
	r.note:SetPoint("RIGHT")
	r.text:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
	r.text:SetPoint("RIGHT", r.note, "LEFT", -6, 0)
	r:EnableMouse(true)
	r:SetScript("OnEnter", itemTip)
	r:SetScript("OnLeave", function() GameTooltip:Hide() end)
	passClick(r)
	return r
end
local function makeTrail()
	if tr then return end
	local T = api.trail
	tr = { segs = {}, bends = {}, won = {} }
	passClick(statHover)
	tr.pace = str(holder, T.C.good)
	tr.count = str(holder, T.C.big, "CENTER")
	tr.countSub = str(holder, T.C.quiet, "CENTER")
	tr.countSub:SetText("bosses dead")
	-- the next boss's panel, with a point up to it on the trail
	local p = CreateFrame("Frame", nil, holder)
	p.bg = flat(p, "BACKGROUND", { 1, 1, 1 })
	p.bg:SetAllPoints()
	vertical(p.bg, PANEL_TOP, PANEL_BOTTOM)
	for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 },
		{ "TOPLEFT", "BOTTOMLEFT", 1, nil }, { "TOPRIGHT", "BOTTOMRIGHT", 1, nil } }) do
		local t = flat(p, "BORDER", PANEL_EDGE)
		t:SetPoint(e[1]); t:SetPoint(e[2])
		if e[3] then t:SetWidth(e[3]) end
		if e[4] then t:SetHeight(e[4]) end
	end
	p.point = p:CreateTexture(nil, "ARTWORK", nil, 1)
	p.point:SetTexture(TRAIL .. "Point")
	p.point:SetVertexColor(PANEL_EDGE[1], PANEL_EDGE[2], PANEL_EDGE[3])
	p.point:SetSize(14, 7)
	p.pointIn = p:CreateTexture(nil, "ARTWORK", nil, 2)
	p.pointIn:SetTexture(TRAIL .. "Point")
	p.pointIn:SetVertexColor(PANEL_TOP[1], PANEL_TOP[2], PANEL_TOP[3])
	p.pointIn:SetSize(12, 6)
	p.pointIn:SetPoint("BOTTOM", p.point, "BOTTOM", 0, -1)
	p.label = str(p, EMBER)
	p.label:SetText("Next")
	p.count = str(p, T.C.quiet, "RIGHT")
	p.text = str(p, T.C.head) -- (.text: Animations.lua animStrike draws its line over it)
	p.line = str(p, T.C.label)
	p.line:SetWordWrap(true)
	p.rows = {}
	p:SetScript("OnEnter", function(self)
		if not self.tip then return end
		self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		for i, t in ipairs(self.tip()) do
			if type(t) ~= "table" then t = { t, 0.85, 0.85, 0.85 } end
			if i == 1 then GameTooltip:SetText(t[1], t[2], t[3], t[4]) else GameTooltip:AddLine(t[1], t[2], t[3], t[4], true) end
		end
		GameTooltip:Show()
	end)
	p:SetScript("OnLeave", function() GameTooltip:Hide() end)
	passClick(p)
	tr.panel = p
	tr.rule = flat(holder, "ARTWORK", T.C.line)
	tr.rule:SetHeight(1)
	-- a rare that is up: its name, and an item of it you want
	tr.up = str(holder, T.C.label)
	tr.upItem = str(holder, T.C.label)
	-- what the check and the lock mean (a raid you are saved to)
	tr.legend = {}
	for i, l in ipairs({ { "Check", "Killed today" }, { "Lock", "Dead in your raid lock" } }) do
		local t = holder:CreateTexture(nil, "ARTWORK")
		t:SetTexture(TRAIL .. l[1])
		t:SetSize(13, 13)
		local fs = str(holder, T.C.label)
		tr.legend[i] = { t, fs, l[2] } -- (its words in legend(): text before a font is an error)
	end
	tr.dead = str(holder, T.C.quiet) -- "7 of 7 bosses"
	-- the folded card's dots
	local s = CreateFrame("Frame", nil, holder)
	s.back = flat(s, "BACKGROUND", T.C.todo)
	s.back:SetHeight(2)
	s.front = flat(s, "BORDER", EMBER)
	s.front:SetHeight(2)
	s.dots = T.dots(s)
	s.dots:SetPoint("LEFT")
	s.glow = s:CreateTexture(nil, "ARTWORK")
	s.glow:SetTexture(TEX .. "MarkerGlow")
	s.glow:SetVertexColor(EMBER[1], EMBER[2], EMBER[3])
	s.glow:SetSize(26, 26)
	s.big = CreateFrame("Frame", nil, s)
	s.big:SetSize(12, 12)
	s.big.t = s.big:CreateTexture(nil, "OVERLAY")
	s.big.t:SetAllPoints()
	s.big.t:SetTexture(TEX .. "CircleHD")
	s.big.t:SetVertexColor(1, 0.86, 0.68)
	tr.strip = s
end
hideTrail = function()
	mode = nil
	if not tr then return end
	for _, t in pairs(tr.segs) do t:Hide() end
	for _, t in pairs(tr.bends) do t:Hide() end
	for _, r in ipairs(tr.won) do r:Hide() end
	for _, l in ipairs(tr.legend) do l[1]:Hide(); l[2]:Hide() end
	for _, k in ipairs({ "pace", "count", "countSub", "panel", "rule", "up", "upItem", "dead", "strip" }) do tr[k]:Hide() end
	if portraits[0] then portraits[0]:Hide() end
	placed[0] = nil
	if api.hidePartyQuests then api.hidePartyQuests() end
end

-- a short line that says what to do against this boss: a tactic sentence that is advice and short; nil: none
local ADVICE = { "interrupt", "dispel", "bring ", "kill ", "clear ", "stay ", "spread", "don't", "keep ", "pull ", "move ",
	"save ", "get out", "cleave", "purge", "resistance helps", "pace your" }
local function isAdvice(s)
	s = s:lower()
	if s:find("cannot be interrupted", 1, true) then return true end
	for _, w in ipairs(ADVICE) do if s:find(w, 1, true) then return true end end
	return false
end
local function advice(name)
	local t = api.bossTactics and api.bossTactics(name)
	for _, note in ipairs(t and t.notes or {}) do
		for s in (note .. " "):gmatch("(.-[%.!])%s") do
			if #s <= 75 and isAdvice(s) then
				-- "The clan's elder shaman, a caster: bring interrupts.": the advice is what stands after the colon
				local head, tail = s:match("^(.-): (.+)$")
				if tail and isAdvice(tail) and not isAdvice(head) then
					return head .. ".", tail:sub(1, 1):upper() .. tail:sub(2)
				end
				return nil, s
			end
		end
	end
end
api.dungeonBossAdvice = advice -- (tests)
local lineOf = {} -- [boss name] = its line, once its abilities have names
local function bossLine(b)
	if ns.db and ns.db.dungeonAbilities == false then return "" end
	if lineOf[b.name] then return lineOf[b.name] end
	local unit = unitOf(b)
	local head, tail = advice(b.name)
	if not tail and unit ~= b.name then head, tail = advice(unit) end
	local skull = b.lvl and b.lvl >= 99
	local level = b.lvl and (skull and "Boss" or ("Level %d"):format(b.lvl)) or nil
	local out
	if tail then
		-- (long: the advice alone, so it keeps to two lines)
		local first = head and #head + #tail <= 58 and head or level and not skull and #tail <= 45 and level .. "." or nil
		out = (first and first .. " " or "") .. "|cffffc070" .. tail .. "|r"
	else
		local names = {}
		for _, a in ipairs(api.bossAbilities and api.bossAbilities(b.npc, b.name) or {}) do
			if not a.tactic and #names < 3 then
				names[#names + 1] = a.tags and a.tags:find("Deadly", 1, true) and ("|cffff8a7c%s|r"):format(a.name) or a.name
			end
		end
		out = table.concat(names, ", ")
		if out == "" then return level or "" end -- (asked again: the names may come later)
	end
	lineOf[b.name] = out
	return out
end
api.dungeonBossLine = bossLine -- (tests)

-- the place's stops: the rares apart (they have their own row), the Trash last
local function split(list)
	local main, rares = {}, {}
	for i, b in ipairs(list) do local t = b.rare and rares or main; t[#t + 1] = i end
	return main, rares
end
-- a stop's place: rows run left to right, then back (one path)
local function spot(k, perRow, cell, left)
	local row, col = math.floor((k - 1) / perRow), (k - 1) % perRow
	if row % 2 == 1 then col = perRow - 1 - col end
	return left + (col + 0.5) * cell, row
end
api.dungeonTrailSpot = spot -- (tests)
local function put(p, b, cx, cy, size, level)
	p.ftpSize = size
	p:SetSize(size, size)
	p:SetFrameLevel((holder:GetFrameLevel() or 1) + level)
	p.glow:SetSize(size * 1.5, size * 1.5)
	p:ClearAllPoints()
	p:SetPoint("CENTER", holder, "TOPLEFT", cx, -cy)
	paint(p, b)
	p:Show()
end
-- the path; returns its height, the next boss's x, and whether the count stands in the last row
local function placePath(list, main, width, y, small)
	local n = #main
	if n == 0 then return 0 end
	local rows, perRow, cell, size = grid(n, width)
	if small then -- (all dead: a small path, one row when it can be)
		cell = math.min((width - 2 * PAD) / n, 40)
		if cell >= 24 then rows, perRow = 1, n else cell = (width - 2 * PAD) / perRow end
		size = math.min(math.floor(cell - 3), 30)
	end
	local big = small and size or size + NEXT_MORE
	local pitch = big + ROW_GAP
	local left = (width - perRow * cell) / 2
	local nextI, done, total = progress(list)
	local nextX
	for k, i in ipairs(main) do
		local p, b = portraits[i], list[i]
		local cx, row = spot(k, perRow, cell, left)
		local cy = y + row * pitch + big / 2
		p.ftpNext = i == nextI
		if p.ftpNext then nextX = cx end
		put(p, b, cx, cy, p.ftpNext and big or size, p.ftpNext and 8 or 2)
		-- (user: "Trash shouldnt be connected to the last boss.")
		local after = main[k + 1]
		local seg, bend = tr.segs[k], tr.bends[k]
		if after and not isTrash(list[after]) then
			local nx, nrow = spot(k + 1, perRow, cell, left)
			local c = killedNow(b) and EMBER or GREY
			if nrow == row then
				if not seg then seg = holder:CreateTexture(nil, "ARTWORK"); seg:SetHeight(3); tr.segs[k] = seg end
				seg:SetColorTexture(c[1], c[2], c[3], 1)
				seg:ClearAllPoints()
				seg:SetPoint("LEFT", holder, "TOPLEFT", math.min(cx, nx), -cy)
				seg:SetWidth(cell)
				seg:Show()
			else
				-- the bend: half a ring from this row's end to the next row's start (the texture's line is 0.926 of its half)
				if not bend then bend = holder:CreateTexture(nil, "ARTWORK"); bend:SetTexture(TRAIL .. "Bend"); tr.bends[k] = bend end
				local right = row % 2 == 0
				local out = math.min(size / 2 + 9, right and width - 3 - cx or cx - 3)
				bend:SetVertexColor(c[1], c[2], c[3], 1)
				bend:SetSize(out, pitch / 0.926)
				bend:ClearAllPoints()
				if right then bend:SetTexCoord(0, 1, 0, 1); bend:SetPoint("LEFT", holder, "TOPLEFT", cx, -(cy + pitch / 2))
				else bend:SetTexCoord(1, 0, 0, 1); bend:SetPoint("RIGHT", holder, "TOPLEFT", cx, -(cy + pitch / 2)) end
				bend:Show()
			end
		end
	end
	-- the count in the free places of the last row, when they are wide enough
	local used = n - (rows - 1) * perRow
	local free = (perRow - used) * cell
	local counted = false
	if not small and rows > 1 and free >= 66 and total > 0 then
		counted = true
		local toRight = (rows - 1) % 2 == 0
		local mid = toRight and left + used * cell + free / 2 or left + free / 2
		local cy = y + (rows - 1) * pitch + big / 2
		tr.count:SetText(("%d of %d"):format(done, total))
		fitFont(tr.count, now.head, math.floor(now.size * 1.6 + 0.5), now.headFlags, free - 4)
		tr.count:ClearAllPoints()
		tr.count:SetPoint("BOTTOM", holder, "TOPLEFT", mid, -(cy + 4))
		tr.countSub:SetFont(now.file, math.max(now.size - 2, 8), now.flags)
		tr.countSub:ClearAllPoints()
		tr.countSub:SetPoint("TOP", holder, "TOPLEFT", mid, -(cy + 5))
		tr.count:Show(); tr.countSub:Show()
	end
	return rows * pitch, nextX, counted
end

-- the next boss's panel at y; b: the boss, struck: it just died (its name is struck through for a moment)
local function placePanel(b, y, width, atX, loot, count)
	local T, p, L = api.trail, tr.panel, now
	local w = width - 12
	local foot = api.dungeonFootEntry
	p:ClearAllPoints()
	p:SetPoint("TOPLEFT", holder, "TOPLEFT", 6, -y)
	p:SetFrameLevel((holder:GetFrameLevel() or 1) + 1)
	p.point:ClearAllPoints()
	p.point:SetPoint("BOTTOM", p, "TOPLEFT", math.min(math.max((atX or width / 2) - 6, 14), w - 14), -1)
	local tx = 8 + FACE + 10
	local tw = w - tx - 8
	p.label:SetFont(L.file, math.max(L.size - 1, 8), L.flags)
	p.label:ClearAllPoints()
	p.label:SetPoint("TOPLEFT", tx, -7)
	p.count:SetFont(L.file, math.max(L.size - 1, 8), L.flags)
	p.count:SetText(count or "")
	p.count:ClearAllPoints()
	p.count:SetPoint("TOPRIGHT", -8, -7)
	p.text:SetText((unitOf(b)))
	local ns1 = fitFont(p.text, L.head, L.size + 3, L.headFlags, tw)
	p.text:ClearAllPoints()
	p.text:SetPoint("TOPLEFT", tx, -(7 + L.size + 2))
	p.text:SetWidth(tw)
	p.line:SetFont(L.file, math.max(L.size - 1, 8), L.flags)
	p.line:ClearAllPoints()
	p.line:SetPoint("TOPLEFT", tx, -(7 + L.size + 2 + ns1 + 4))
	p.line:SetWidth(tw)
	local line = bossLine(b)
	p.line:SetText(line)
	local lh = line ~= "" and math.max(tonumber(p.line.GetStringHeight and p.line:GetStringHeight()) or 0, L.size) or 0
	local h = math.max(7 + L.size + 2 + ns1 + 4 + lh + 7, 7 + FACE + 7)
	-- what it means for you: the loot you want from it (3 at most), your quest that names it
	local lines = {}
	for _, it in ipairs(loot or {}) do
		if it.boss == b.name and #lines < 3 then lines[#lines + 1] = { id = it.id, note = "loot you want" } end
	end
	local weekly, _, have
	if api.weeklyDemandBoss then weekly, _, have = api.weeklyDemandBoss(b) end
	if weekly and not have then lines[#lines + 1] = { id = weekly[1], note = "weekly quest" } end
	local questID, quest
	if api.dungeonBossQuest then questID, quest = api.dungeonBossQuest((unitOf(b))) end
	if questID then lines[#lines + 1] = { quest = quest, note = "your quest" } end
	for i = 1, math.max(#lines, #p.rows) do
		local d, r = lines[i], p.rows[i]
		if d and not r then r = itemRow(p); p.rows[i] = r end
		if d then
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", 9, -(h - 2))
			r:SetWidth(w - 18)
			r.text:SetFont(L.file, L.size, L.flags)
			r.note:SetFont(L.file, math.max(L.size - 2, 8), L.flags)
			r.note:SetText(d.note)
			r.id = d.id
			if d.id then
				local name, _, q, icon = d.id, nil, nil, nil
				if api.lootHistoryItem then name, _, q, icon = api.lootHistoryItem(d.id) end
				local col = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
				r.text:SetText(tostring(name))
				r.icon:Set(icon or TEX .. "Icons\\Chest", col and { col.r, col.g, col.b } or T.C.todo)
			else
				r.text:SetText("|cffffd100" .. tostring(d.quest) .. "|r")
				r.icon:Set(TEX .. "Icons\\Scroll", { 1, 0.82, 0 })
			end
			-- (a narrow tracker: a shorter note, so the name keeps its room)
			if strW(r.text) + strW(r.note) + 30 > w - 18 then r.note:SetText(d.id and "wanted" or "quest") end
			r:Show()
			h = h + ITEM_H
		elseif r then
			r:Hide()
		end
	end
	if #lines > 0 then h = h + 3 end
	p:SetSize(w, h)
	p.tip = foot and foot.tip or nil
	p:EnableMouse(p.tip ~= nil) -- (else a click there goes to the card)
	p:Show()
	-- its portrait: the corners in the panel's own colour at that height
	local face = portrait(0)
	face.ftpNext, face.ftpFlat = true, nil
	face.cover:SetTexture(TRAIL .. "Hole")
	vertical(face.cover, mix(PANEL_TOP, PANEL_BOTTOM, 7 / h), mix(PANEL_TOP, PANEL_BOTTOM, (7 + FACE) / h))
	put(face, b, 6 + 8 + FACE / 2, y + 7 + FACE / 2, FACE, 5)
	placed[0] = b
	if not inCombat() then clickButton(0) end
	if foot and foot.strike then
		if p.struck ~= foot.strike and api.animStrike then p.struck = foot.strike; api.animStrike(p) end
	elseif api.animStrikeClear then
		p.struck = nil
		api.animStrikeClear(p)
	end
	return h
end

-- the rares: small and grey; one that is up is bigger, with its name
local function placeRares(list, rares, y, width, loot)
	if #rares == 0 then return 0 end
	local L = now
	local x, rowH, up = PAD, RARE + 6, nil
	for _, i in ipairs(rares) do if rareSeen(list[i]) and not killedNow(list[i]) then up = up or i; rowH = RARE_UP + 6 end end
	local cy = y + rowH / 2
	for _, i in ipairs(rares) do
		local b = list[i]
		local size = (rareSeen(b) and not killedNow(b)) and RARE_UP or RARE
		if x + size > width - PAD then x = PAD; cy = cy + rowH end
		portraits[i].ftpNext = false
		put(portraits[i], b, x + size / 2, cy, size, 2)
		x = x + size + 5
	end
	local bottom = cy + rowH / 2
	if up then
		local b = list[up]
		local item
		for _, it in ipairs(loot or {}) do if it.boss == b.name and not item then item = it.id end end
		tr.up:SetFont(L.file, L.size, L.flags)
		tr.upItem:SetFont(L.file, math.max(L.size - 1, 8), L.flags)
		tr.up:SetWidth(0)
		tr.up:SetText(("|cffffffff%s|r is up"):format((unitOf(b))))
		tr.upItem:SetText(item and api.lootHistoryItem and (api.lootHistoryItem(item)) or "")
		-- beside the portraits when there is room, else under them
		local beside = strW(tr.up) <= width - PAD - x - 4
		local tx, ty = beside and x + 4 or PAD, beside and cy - (item and L.size + 1 or L.size / 2) or bottom
		tr.up:ClearAllPoints()
		tr.up:SetPoint("TOPLEFT", holder, "TOPLEFT", tx, -ty)
		fitFont(tr.up, L.file, L.size, L.flags, width - PAD - tx)
		tr.up:SetWidth(width - PAD - tx)
		tr.upItem:ClearAllPoints()
		tr.upItem:SetPoint("TOPLEFT", holder, "TOPLEFT", tx, -(ty + L.size + 2))
		tr.upItem:SetWidth(width - PAD - tx)
		tr.up:Show()
		tr.upItem:SetShown(item ~= nil)
		if not beside then bottom = bottom + (item and 2 or 1) * (L.size + 3) end
	end
	return bottom - y
end
local function rule(y, width)
	tr.rule:ClearAllPoints()
	tr.rule:SetPoint("TOPLEFT", holder, "TOPLEFT", PAD, -y)
	tr.rule:SetWidth(width - 2 * PAD)
	tr.rule:Show()
end
local function legend(y, width)
	local L, x, h = now, PAD, 16
	for _, l in ipairs(tr.legend) do
		l[2]:SetFont(L.file, math.max(L.size - 1, 8), L.flags)
		l[2]:SetText(l[3])
		local w = 13 + 5 + strW(l[2])
		if x > PAD and x + w > width - PAD then x = PAD; h = h + 16 end
		l[1]:ClearAllPoints()
		l[1]:SetPoint("TOPLEFT", holder, "TOPLEFT", x, -(y + h - 15))
		l[2]:ClearAllPoints()
		l[2]:SetPoint("LEFT", l[1], "RIGHT", 5, 0)
		l[1]:Show(); l[2]:Show()
		x = x + w + 14
	end
	return h + 4
end
-- all bosses dead: what you won this run (3 at most), then the count
local function placeWon(y, width, done, total)
	local L, run = now, api.dungeonRunInfo and api.dungeonRunInfo()
	local n, at = 0, run and (run.epoch or run.wall)
	if at and time and api.lootHistoryForRun then
		local me = api.playerName and api.playerName() or UnitName and UnitName("player")
		for _, x in ipairs(api.lootHistoryForRun({ char = me, at = at, dur = time() - at })) do
			if x.mine and n < 3 then
				n = n + 1
				local r = tr.won[n]
				if not r then r = itemRow(holder); tr.won[n] = r end
				local name, _, q, icon = api.lootHistoryItem(x.id)
				local col = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
				r.id = x.id
				r.text:SetFont(L.file, L.size, L.flags)
				r.note:SetFont(L.file, L.size, L.flags)
				r.text:SetText(name)
				r.icon:Set(icon or TEX .. "Icons\\Chest", col and { col.r, col.g, col.b } or api.trail.C.todo)
				r.note:SetText("|cff73f273you won|r")
				r:ClearAllPoints()
				r:SetPoint("TOPLEFT", holder, "TOPLEFT", PAD, -(y + 5 + (n - 1) * ITEM_H))
				r:SetWidth(width - 2 * PAD)
				r:Show()
			end
		end
	end
	rule(y, width)
	local h = 5 + n * ITEM_H + 2
	tr.dead:SetFont(L.file, L.size, L.flags)
	tr.dead:SetText(("%d of %d bosses"):format(done, total))
	tr.dead:ClearAllPoints()
	tr.dead:SetPoint("LEFT", holder, "TOPLEFT", PAD, -(y + h + L.size / 2 + 2))
	tr.dead:Show()
	L.marksY = y + h + L.size / 2 + 2
	return h + L.size + 6
end

-- all bosses that count are dead
function api.dungeonAllDead()
	if not (api.lootHere and select(2, api.lootHere())) then return false end
	local _, done, total = progress(api.dungeonBossList and api.dungeonBossList() or {})
	return total > 0 and done == total
end
-- the fonts and places of this layout. o: { file, size, flags (the lines), head, headFlags (names, numbers), timeY (the
-- time's middle under the body's top), paceY (all dead: the pace's middle), name (the instance), raid }
local function begin(body, width, o, how)
	makeHolder(body)
	makeTrail()
	hideTrail()
	foot:Hide()
	for _, seg in pairs(segs) do seg:Hide() end
	mode, now = how, o
	o.width, o.marksY = width, o.timeY
	trail = nil
	holder:ClearAllPoints()
	holder:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
	holder:SetWidth(width)
	holder:Show()
	statLine:SetFont(o.head, math.floor(o.size * (how == "dead" and 2.7 or how == "strip" and 1.5 or 1.75) + 0.5), o.headFlags)
	statLine:SetTextColor(0.957, 0.776, 0.329)
	tr.pace:SetFont(o.file, how == "dead" and o.size + 1 or o.size, o.flags)
	tr.pace:Show()
end
function api.dungeonTrailLayout(body, top, width, o)
	local key, e = (api.lootHere or function() end)()
	local list = e and (api.dungeonBossList and api.dungeonBossList() or e.bosses) or {}
	local nextI, done, total = progress(list)
	local allDead = total > 0 and done == total
	begin(body, width, o, allDead and "dead" or "card")
	local fresh = {}
	for i, b in ipairs(list) do
		local p = portrait(i)
		if p.SetAlpha then p:SetAlpha(1) end -- (after the Stratholme side fade)
		if not p:IsShown() or key ~= lastKey then fresh[#fresh + 1] = p end
		placed[i] = b
		if not inCombat() then clickButton(i) end
	end
	for i = #list + 1, #portraits do portraits[i]:Hide(); placed[i] = nil end
	lastKey = key
	local lines = api.dungeonTrailEntries and api.dungeonTrailEntries(o.name) or {}
	local loot
	for i = #lines, 1, -1 do
		if lines[i].loot then
			loot = lines[i].loot
			-- (all of it is on the next boss's panel: no line for it too)
			local there, b = 0, nextI and list[nextI]
			for _, it in ipairs(loot) do if b and it.boss == b.name then there = there + 1 end end
			-- (nor when nothing is left to kill)
			if allDead or there == #loot and there <= 3 then table.remove(lines, i) end
		end
	end
	local main, rares = split(list)
	local y = top
	local h, nextX, counted = placePath(list, main, width, y, allDead)
	y = y + h
	if not allDead and nextI then
		-- (the boss just killed: struck through for a moment, DungeonPlus.lua)
		local b, struck = list[nextI], api.dungeonFootEntry and api.dungeonFootEntry.strike
		for _, x in ipairs(struck and list or {}) do if x.name == struck.name then b = x end end
		y = y + 4
		y = y + placePanel(b, y, width, nextX, loot, not counted and ("%d of %d"):format(done, total) or nil) + 6
	end
	if api.layoutDungeonExtras then
		local okX, xh = pcall(api.layoutDungeonExtras, body, PAD, y, width - 2 * PAD, o.size, o.name, lines)
		if okX and type(xh) == "number" and xh > 0 then y = y + xh + 4 end
	end
	if allDead then
		for _, i in ipairs(rares) do portraits[i]:Hide(); placed[i] = nil end
		y = y + placeWon(y + 2, width, done, total) + 2
	else
		if api.layoutPartyQuests then
			local okQ, qh = pcall(api.layoutPartyQuests, holder, PAD, y, width - 2 * PAD, o)
			if okQ and type(qh) == "number" and qh > 0 then y = y + qh + 4 end
			if not okQ and api.dungeonCardError then api.dungeonCardError(qh, "draw the party quests") end
		end
		if #rares > 0 then
			rule(y, width)
			y = y + 4 + placeRares(list, rares, y + 4, width, loot)
		end
		local saved = false
		for _, b in ipairs(o.raid and list or {}) do if api.dungeonRunSaved and api.dungeonRunSaved(b.name, b.npc) then saved = true end end
		if saved then y = y + 3 + legend(y + 3, width) end
	end
	if #fresh > 0 and api.animDropIn then pcall(api.animDropIn, fresh) end
	y = y + 4
	holder:SetHeight(y)
	api.dungeonBossesTick()
	placeClicks()
	return y
end
-- how clear the bosses are while the card slides open (Dungeon.lua)
function api.dungeonBossesAlpha(a) if holder then holder:SetAlpha(a) end end
-- folded: the time, the pace, a dot for each boss and the next one's face
function api.dungeonStripLayout(body, width, height, o)
	local _, e = (api.lootHere or function() end)()
	local list = e and (api.dungeonBossList and api.dungeonBossList() or e.bosses) or {}
	begin(body, width, o, "strip")
	for i = 1, #portraits do portraits[i]:Hide(); placed[i] = nil end
	local nextI, done, total = progress(list)
	local s = tr.strip
	local right = PAD
	if nextI then
		local face = portrait(0)
		face.ftpNext, face.ftpFlat = true, true
		face.cover:SetTexture(TRAIL .. "Cover")
		face.cover:SetVertexColor(1, 1, 1, 1)
		local size = math.min(height - 22, 44)
		put(face, list[nextI], width - PAD - 3 - size / 2, height / 2, size, 5)
		placed[0] = list[nextI]
		if not inCombat() then clickButton(0) end
		right = PAD + size + 12
	end
	o.right = right
	if total > 0 then
		local w = math.min(width - PAD - right, total * 18)
		s:ClearAllPoints()
		s:SetPoint("LEFT", holder, "TOPLEFT", PAD, -o.dotsY)
		s:SetSize(w, 12)
		s.dots:Set(done, total, w)
		local size = math.min(8, w / total * 0.8)
		local step = total > 1 and (w - size) / (total - 1) or 0
		s.back:ClearAllPoints()
		s.back:SetPoint("LEFT", s, "LEFT", size / 2, 0)
		s.back:SetWidth(math.max(w - size, 0.01))
		s.front:ClearAllPoints()
		s.front:SetPoint("LEFT", s, "LEFT", size / 2, 0)
		s.front:SetWidth(math.max(step * math.min(done, total - 1), 0.01))
		s.front:SetShown(done > 0)
		local at = done < total and size / 2 + done * step or nil
		s.big:SetShown(at ~= nil); s.glow:SetShown(at ~= nil)
		if at then
			s.big:ClearAllPoints(); s.big:SetPoint("CENTER", s, "LEFT", at, 0)
			s.glow:ClearAllPoints(); s.glow:SetPoint("CENTER", s, "LEFT", at, 0)
		end
		s:Show()
	end
	holder:SetHeight(height)
	api.dungeonBossesTick()
	placeClicks()
	return height
end
-- the time, the pace, the deaths and the players in the Trail look; false: the original look places them
local function paceTexts(sec, dead)
	local t = clock(math.abs(sec) + 0.5)
	if dead then return { sec < 0 and ("New best, %s faster"):format(t) or ("%s slower than your best"):format(t) } end
	if sec <= 0 then return { t .. " ahead of your best", t .. " ahead", "-" .. t } end
	return { t .. " behind your best", t .. " behind", "+" .. t }
end
api.dungeonPaceTexts = paceTexts -- (tests)
function api.dungeonTrailTick()
	if not (mode and now and tr) then return false end
	local T, width = api.trail, now.width
	local run = api.dungeonRunInfo and api.dungeonRunInfo()
	local dead = mode == "dead"
	local last = run and run.kills and run.kills[#run.kills]
	local at = run and (run.left or GetTime()) - (run.start or GetTime()) or 0
	-- (cleared: the time of the last boss, it stands still)
	local over = run and last and (dead or run.cleared) and last[2] or nil
	statLine:SetText(run and clock(math.max(over or at, 0)) or "")
	local pace = run and api.dungeonPace and api.dungeonPace() or nil
	if over and run.cleared and api.dungeonBestBefore then
		if now.bestRun ~= run then now.bestRun, now.best = run, api.dungeonBestBefore(run) end
		if now.best then pace = over - now.best end
	end
	local mark, people = api.dungeonDeathMark, api.dungeonPlayersMark
	local marks = mode ~= "strip"
	for _, m in ipairs({ mark or {}, people or {} }) do
		if m.icon then m.icon:SetShown(marks) end
		if m.text then m.text:SetShown(marks) end
		if m.hit then
			m.hit:SetShown(marks)
			if m.hit.SetFrameLevel then m.hit:SetFrameLevel((holder:GetFrameLevel() or 1) + 10) end
		end
	end
	local rightW = now.right or PAD
	if marks and mark and people then
		local y = -now.marksY
		people.text:ClearAllPoints()
		people.text:SetPoint("RIGHT", holder, "TOPLEFT", width - PAD, y)
		people.icon:ClearAllPoints()
		people.icon:SetPoint("RIGHT", people.text, "LEFT", -3, 0)
		mark.text:ClearAllPoints()
		mark.text:SetPoint("RIGHT", people.icon, "LEFT", -8, 0)
		mark.icon:ClearAllPoints()
		mark.icon:SetPoint("RIGHT", mark.text, "LEFT", -3, mark.icon.ftpBumpY or 0)
		rightW = PAD + strW(people.text) + strW(mark.text) + 14 + 2 * now.size + 4
	end
	statLine:ClearAllPoints()
	tr.pace:ClearAllPoints()
	if dead then
		statLine:SetPoint("CENTER", holder, "TOPLEFT", width / 2, -now.timeY)
		tr.pace:SetPoint("CENTER", holder, "TOPLEFT", width / 2, -now.paceY)
	else
		statLine:SetPoint("LEFT", holder, "TOPLEFT", PAD + (mode == "strip" and 0 or 13), -now.timeY)
		tr.pace:SetPoint("LEFT", statLine, "RIGHT", 7, -1)
	end
	if pace then
		local c = pace <= 0 and T.C.good or { 1, 0.48, 0.42 }
		tr.pace:SetTextColor(c[1], c[2], c[3])
		local texts = paceTexts(pace, dead)
		if mode == "strip" then texts = { texts[#texts] } end
		if not dead then texts[#texts + 1] = "" end -- (no room at all: the time's tooltip has it)
		fitText(tr.pace, texts, dead and width - 2 * PAD or width - (PAD + 13) - strW(statLine) - 7 - rightW - 4)
	else
		tr.pace:SetText("")
	end
	if statHover then
		statHover:ClearAllPoints()
		statHover:SetPoint("TOPLEFT", statLine, "TOPLEFT", -4, 2)
		statHover:SetPoint("BOTTOMRIGHT", dead and statLine or tr.pace, "BOTTOMRIGHT", 6, -2)
	end
	local dot = api.dungeonRunDot
	if dot then
		dot:ClearAllPoints()
		dot:SetPoint("CENTER", statLine, "LEFT", -8, 0)
	end
	return true
end

-- the portraits painted again (the 2D / 3D setting changed)
function api.dungeonBossesRepaint()
	for i, b in pairs(placed) do
		if portraits[i] then paint(portraits[i], b) end
	end
end
api.dungeonStatParts = function() return statLine end -- (tests)
function api.dungeonBossesHide()
	if holder then holder:Hide() end
	for i in pairs(placed) do placed[i] = nil end
	placeClicks()
end

-- the time line (once a second; text only)
function api.dungeonBossesTick()
	if not (statLine and holder and holder:IsShown()) then return end
	if api.dungeonTrailTick and api.dungeonTrailTick() then return end
	local run = api.dungeonRunInfo and api.dungeonRunInfo()
	-- 3.2.6 (user: "Move the blinding red dot to left of timer, replacing the clock icon."): no clock icon; the run's
	-- red dot (Dungeon.lua, api.dungeonRunDot) sits just left of the text
	-- 3.2.6 (user: "Remove the "5/8" boss kill counter text. ... Move the death counter where the boss kill counter text
	-- was."): no kill count; the tombstone and the deaths (Dungeon.lua, api.dungeonDeathMark) sit right of the text,
	-- and the line moves left by half their width so all of it stays centred
	-- 3.3.4 (the Boss trail look): the dot, time, tombstone, deaths and players from the left
	-- 3.3.4 (user: "Remove this gold tracker from dungeon card. Use our GPH tracker built into the dungeon card
	-- instead."): no gold here; GoldFarm.lua's gold per hour rows show it
	local now = run and (run.left or GetTime()) or 0
	statLine:SetText(run and clock(math.max(now - (run.start or now), 0)) or "")
	local mark, people = api.dungeonDeathMark, api.dungeonPlayersMark
	statLine:ClearAllPoints()
	if classicLook() then
		-- (the time and the deaths in the card's middle)
		local w = statLine.GetStringWidth and tonumber((statLine:GetStringWidth())) or 0
		if mark and mark.icon and mark.text then
			w = w + 10 + (mark.icon.GetHeight and tonumber((mark.icon:GetHeight())) or 14) + 3
				+ (mark.text.GetStringWidth and tonumber((mark.text:GetStringWidth())) or 8)
		end
		statLine:SetTextColor(0.94, 0.89, 0.78)
		statLine:SetPoint("TOPLEFT", holder, "TOP", -math.floor(w / 2 + 0.5), 0)
	else
		statLine:SetTextColor(EMBER[1], EMBER[2], EMBER[3])
		statLine:SetPoint("TOPLEFT", holder, "TOPLEFT", PAD + 13, 0)
	end
	if mark and mark.icon and mark.text then
		local tombW = mark.icon.GetHeight and tonumber((mark.icon:GetHeight())) or 14
		-- (the text on the line itself, not on the icon, so the tombstone's bump moves only the tombstone)
		mark.icon:ClearAllPoints()
		mark.icon:SetPoint("LEFT", statLine, "RIGHT", 10, mark.icon.ftpBumpY or 0)
		mark.text:ClearAllPoints()
		mark.text:SetPoint("LEFT", statLine, "RIGHT", 10 + tombW + 3, 0)
		if people then
			people.icon:ClearAllPoints()
			people.icon:SetPoint("LEFT", mark.text, "RIGHT", 10, 0)
			people.text:ClearAllPoints()
			people.text:SetPoint("LEFT", people.icon, "RIGHT", 3, 0)
		end
	end
	-- each part's own hover area: the time; the deaths' (Dungeon.lua) above them
	if statHover then
		statHover:ClearAllPoints()
		statHover:SetPoint("TOPLEFT", statLine, "TOPLEFT", -4, 2)
		statHover:SetPoint("BOTTOMRIGHT", statLine, "BOTTOMRIGHT", 6, -2)
	end
	for _, m in ipairs({ mark or {}, people or {} }) do
		if m.hit and m.hit.SetFrameLevel and holder.GetFrameLevel then m.hit:SetFrameLevel((holder:GetFrameLevel() or 1) + 10) end
	end
	local dot = api.dungeonRunDot
	if dot then
		dot:ClearAllPoints()
		dot:SetPoint("RIGHT", statLine, "LEFT", -3, 0)
	end
end

-- a boss killed (DungeonPlus.lua): its portrait shows the check at once, with the kill animation
function api.dungeonBossesKill(bossName)
	-- (the Trail look lays the whole card out again right after, DungeonPlus.lua onEncounterEnd)
	if not trailLook() and trail and holder and holder:IsShown() and #trail[1] > 0 and placed[1] == trail[1][1] then
		placeTrail(trail[1], trail[2], trail[3])
		placeClicks()
	end
	for i, b in pairs(placed) do
		local p = portraits[i]
		if p and b.name == bossName then
			paint(p, b)
			if api.animBossKill then pcall(api.animBossKill, p) end
		end
	end
end

-- 3.2.6: the shown portraits of these bosses (by name), for the Stratholme side fade (DungeonPlus.lua)
function api.dungeonBossPortraits(names)
	local out = {}
	for i, b in pairs(placed) do
		local p = portraits[i]
		if p and p:IsShown() and names[b.name] then out[#out + 1] = p end
	end
	return out
end

-- 3.2.6: a rare is seen when it is your target, under the mouse or gets a name plate
local seer = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED" }) do pcall(seer.RegisterEvent, seer, e) end
seer:SetScript("OnEvent", function(_, event, unit)
	if not next(placed) then return end
	if event == "PLAYER_TARGET_CHANGED" then pcall(noticeUnit, "target")
	elseif event == "UPDATE_MOUSEOVER_UNIT" then pcall(noticeUnit, "mouseover")
	elseif type(unit) == "string" and not isSecret(unit) then pcall(noticeUnit, unit) end
end)

-- once a second: the clock, and the click buttons follow the portraits (the tracker may have scrolled or moved)
local ticker = CreateFrame("Frame")
local acc = 0
ticker:SetScript("OnUpdate", function(_, elapsed)
	acc = acc + elapsed
	if acc < 1 then return end
	acc = 0
	if holder and holder:IsVisible() then api.dungeonBossesTick() end
	if next(clicks) then placeClicks() end
end)
local ev = CreateFrame("Frame")
pcall(ev.RegisterEvent, ev, "PLAYER_REGEN_ENABLED")
ev:SetScript("OnEvent", function()
	for i in pairs(placed) do clickButton(i) end
	placeClicks()
end)
if api.onLootChanged then
	api.onLootChanged(function()
		for i, b in pairs(placed) do if portraits[i] then paint(portraits[i], b) end end
	end)
end
