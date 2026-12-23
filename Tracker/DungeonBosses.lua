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
	viewer.title:SetText((other and ("%s  |cffb8a888(%s)|r"):format(unit, b.name) or b.name) .. (b.lvl and ("  |cffb8a888(level %d)|r"):format(b.lvl) or ""))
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
bossTooltip = function(owner, b)
	if not b then return end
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
	if b.lvl then parts[#parts + 1] = ("Level %d"):format(b.lvl) end
	if b.rare then parts[#parts + 1] = "Rare" end
	if #parts > 0 then GameTooltip:AddLine(table.concat(parts, ", "), 0.75, 0.75, 0.75) end
	-- 3.2.6 (user: "summoned bosses"): how it is summoned, or its event (BossNotes.lua)
	local note = api.bossNote and api.bossNote(b)
	if note then
		GameTooltip:AddLine(note.how, 0.69, 0.53, 1, true)
		if note.optional then GameTooltip:AddLine("Not needed for the clear", 0.6, 0.6, 0.6) end
	end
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
				if GameTooltip:GetOwner() == self then bossTooltip(self, b) end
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
	if not GameTooltip:IsShown() then return end
	local owner = GameTooltip:GetOwner()
	for i, btn in pairs(clicks) do
		if owner == btn and placed[i] then waits = 0; bossTooltip(btn, placed[i]) return end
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
	local flat = ns.db and ns.db.bossPortrait2D == true and SetPortraitTextureFromCreatureDisplayID ~= nil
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
	p.qtsDead = dead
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
function api.dungeonBossesLayout(body, top, width, fontFile, fontSize, fontFlags)
	local key, e = (api.lootHere or function() end)()
	if not e then api.dungeonBossesHide(); return 0 end
	if not holder then
		holder = CreateFrame("Frame", nil, body)
		statLine = holder:CreateFontString(nil, "OVERLAY")
		statLine:SetJustifyH("LEFT")
		statLine:SetShadowOffset(1, -1)
		statLine:SetShadowColor(0, 0, 0, 1)
		statLine:SetTextColor(EMBER[1], EMBER[2], EMBER[3])
		foot = CreateFrame("Frame", nil, holder)
		foot.text = foot:CreateFontString(nil, "OVERLAY")
		foot.text:SetJustifyH("LEFT")
		foot.text:SetWordWrap(false)
		foot.text:SetTextColor(EMBER[1], EMBER[2], EMBER[3])
		foot.count = foot:CreateFontString(nil, "OVERLAY")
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
	if trail and holder and holder:IsShown() and #trail[1] > 0 and placed[1] == trail[1][1] then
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
