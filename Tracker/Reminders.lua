-- 3.2 Reminders: a row at the top of the tracker (under the tracked reputation) with
-- 3.2.6 (user: "It should have it's own section in the tracker "To Train" ... show the available spells in a
--   collapsible dropdown. Add an X icon next to each spell so the user can skip training that spell"):
--   the "To Train" section (Own/Frame.lua blocks, db.ownTrainCollapsed folds it; db.trainerReminder): read from the
--     class trainer's window each visit (every spell it lists that you have not learned, with its level and cost) and
--     where you stood; counted against your level. Its title: the trainer and the total cost (click: a waypoint to
--     the trainer). A line for each spell (name, rank, cost); its X skips that spell (that rank) for this character
--     (trainerLog[char].skip["name|rank"]). Settings > Helpers > Reminders: "Show skipped spells again".
--   "2 talent points to spend" (db.talentReminder): UnitCharacterPoints or GetUnspentTalentPoints, when the client
--     has them. Click: the talent window (not in combat).
-- and an alert when an item in your bags starts a quest you do not have (db.questItemAlert): C_Container's quest
-- info for each slot, after the bags change; once for each item a session.
-- CONSTRAINT: the trainer functions (GetNumTrainerServices, GetTrainerServiceInfo, ...) are not in the Forever API
-- ledger; each is checked at run time and a missing one means no trainer line. The trainer's filters are not changed.
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api
-- 3.2: the character key with the surname (Core.lua api.playerKey); without it (tests) "Name-Realm"
local function playerKey(...)
	if api.playerKey then return api.playerKey(...) end
	local name, realm = UnitName and UnitName("player"), GetRealmName and GetRealmName()
	if type(name) ~= "string" or (issecretvalue and (issecretvalue(name) or issecretvalue(realm))) then return nil end
	return name .. "-" .. tostring(realm or "")
end
local db

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function say(text) DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99ForeverTrackerPlus|r " .. text) end
local unpackFn = table.unpack or unpack
local function pack(...) return { n = select("#", ...), ... } end
-- fn(...) in pcall; nil when it fails, is missing or gives a secret value
local function call(fn, ...)
	if type(fn) ~= "function" then return nil end
	local r = pack(pcall(fn, ...))
	if not r[1] then return nil end
	for i = 2, r.n do if isSecret(r[i]) then return nil end end
	return unpackFn(r, 2, r.n)
end
api.safeCall = api.safeCall or call
local function charKey() return playerKey(ns.db and ns.db.trainerLog) or "?" end -- 3.2: with the surname
local function myLevel() return tonumber(call(UnitLevel, "player")) or 1 end
-- the To Train section (Own/Frame.lua) and the row: laid out again
local function changed()
	if api.ownTrainChanged then api.ownTrainChanged() end
	if api.applyLayout then api.applyLayout() end
end

---------------------------------------------------------------------------------------------------------------------
-- Trainer
---------------------------------------------------------------------------------------------------------------------
local function trainerBook()
	if not db then return nil end
	db.trainerLog = type(db.trainerLog) == "table" and db.trainerLog or {}
	local key = charKey()
	db.trainerLog[key] = type(db.trainerLog[key]) == "table" and db.trainerLog[key] or {}
	return db.trainerLog[key]
end
local function playerSpot()
	if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
	local map = call(C_Map.GetBestMapForUnit, "player")
	local pos = map and call(C_Map.GetPlayerMapPosition, map, "player")
	if not pos then return nil end
	local x, y = call(pos.GetXY, pos)
	if not (x and y) then return nil end
	return map, x, y
end
-- a service's name, rank, category, level. 3.3.3: Forever answers name, category, icon, level, rank; the older
-- clients name, rank, category. The icon (a number in third place) or the category in second place tells which.
local CATEGORY = { available = true, unavailable = true, used = true, header = true }
local function serviceInfo(i)
	local name, b, c, level, rank = call(GetTrainerServiceInfo, i)
	if type(c) == "number" or CATEGORY[b] then return name, rank, b, tonumber(level) end
	return name, b, c
end
-- 3.3.3: lists saved before that fix have the category as the rank: known spells go, the word goes. A skipped spell
-- stays skipped until the next visit to the trainer gives its real rank.
local function healBook(book)
	if type(book) ~= "table" then return end
	if type(book.spells) == "table" then
		local kept = {}
		for _, s in ipairs(book.spells) do
			if s.rank ~= "used" and s.rank ~= "header" then
				if CATEGORY[s.rank] then s.rank = nil end
				kept[#kept + 1] = s
			end
		end
		book.spells = kept
	end
	if type(book.skip) == "table" then
		local fixed = {}
		for key, v in pairs(book.skip) do
			local name, rank = tostring(key):match("^(.*)|(.-)$")
			fixed[name and CATEGORY[rank] and (name .. "|") or key] = v
		end
		book.skip = fixed
	end
end
local function scanTrainer()
	if not (db and db.trainerReminder ~= false) then return end
	if call(IsTradeskillTrainer) then return end -- a profession trainer: not the class's spells
	local n = tonumber(call(GetNumTrainerServices))
	if not n or n <= 0 then return end
	local spells = {}
	for i = 1, n do
		local name, rank, category, infoLevel = serviceInfo(i)
		if type(name) == "string" and category ~= "used" and category ~= "header" then
			local level = tonumber(call(GetTrainerServiceLevelReq, i)) or infoLevel or 0
			local cost = tonumber((call(GetTrainerServiceCost, i))) or 0
			spells[#spells + 1] = { name = name, rank = type(rank) == "string" and rank ~= "" and rank or nil, level = level, cost = cost }
		end
	end
	local book = trainerBook()
	if not book then return end
	book.spells = spells
	local map, x, y = playerSpot()
	local npc = call(UnitName, "npc")
	if map then book.trainer = { map = map, x = x, y = y, name = type(npc) == "string" and npc or "Trainer" } end
	book.at = time and time() or nil
	changed()
end
api.remindersScanTrainer = scanTrainer -- (tests)
local function skipKey(s) return tostring(s.name) .. "|" .. tostring(s.rank or "") end
-- the spells you can learn now and did not skip: { list, totalCost }
function api.trainerDue()
	local book = trainerBook()
	if not (book and type(book.spells) == "table") then return {}, 0 end
	local skip = type(book.skip) == "table" and book.skip or {}
	local level, out, cost = myLevel(), {}, 0
	for _, s in ipairs(book.spells) do
		if (tonumber(s.level) or 0) > 0 and s.level <= level and not skip[skipKey(s)] then
			out[#out + 1] = s; cost = cost + (tonumber(s.cost) or 0)
		end
	end
	return out, cost
end
-- skip a spell (that rank) for this character; nil: show all skipped ones again
function api.trainerSkip(spell)
	local book = trainerBook()
	if not book then return end
	if spell == nil then book.skip = nil
	else
		book.skip = type(book.skip) == "table" and book.skip or {}
		book.skip[skipKey(spell)] = true
	end
	changed()
end
function api.trainerSkippedCount()
	local book = trainerBook()
	local n = 0
	for _ in pairs(book and type(book.skip) == "table" and book.skip or {}) do n = n + 1 end
	return n
end

---------------------------------------------------------------------------------------------------------------------
-- Talents
---------------------------------------------------------------------------------------------------------------------
function api.unspentTalents()
	-- 3.3.4: Forever has neither of the old functions below, so this line never showed: its talents are a trait tree
	if api.talentUnspent then
		local free = tonumber(api.talentUnspent())
		if free then return free end
	end
	local n = call(rawget(_G, "GetUnspentTalentPoints"))
	if type(n) ~= "number" then n = call(rawget(_G, "UnitCharacterPoints"), "player") end
	n = tonumber(n)
	return n and n > 0 and n or 0
end
local function openTalents()
	if InCombatLockdown and InCombatLockdown() then return end
	if type(rawget(_G, "TogglePlayerSpellsFrame")) == "function" then pcall(TogglePlayerSpellsFrame)
	elseif type(rawget(_G, "ToggleTalentFrame")) == "function" then pcall(ToggleTalentFrame)
	elseif type(rawget(_G, "PlayerTalentFrame_Toggle")) == "function" then pcall(PlayerTalentFrame_Toggle) end
end

---------------------------------------------------------------------------------------------------------------------
-- The row at the top of the tracker
---------------------------------------------------------------------------------------------------------------------
local row, lines = nil, {}
local function fontOf(objectName, fallback)
	local object = _G[objectName]
	if object and object.GetFont then
		local file, size, flags = object:GetFont()
		if file and size then return file, size, flags end
	end
	return STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", fallback, ""
end
local function money(c)
	if api.statsMoney then return api.statsMoney(c) end
	return tostring(math.floor((tonumber(c) or 0) / 100)) .. "s"
end
local function goTrainer(t)
	if not t then return end
	if api.guideWaypoint then api.guideWaypoint(t.map, t.x, t.y, t.name)
	elseif C_Map and C_Map.SetUserWaypoint and UiMapPoint then
		pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(t.map, t.x, t.y))
	end
end
-- 3.2.6: the "To Train" section (Own/Frame.lua): one entry, the trainer, with a line for each spell
function api.ownTrainEntries()
	if not (db and db.trainerReminder ~= false) then return {} end
	local due, cost = api.trainerDue()
	if #due == 0 then return {} end
	local book = trainerBook()
	local t = book and book.trainer
	local e = { title = ("%s  |cffaaaaaa%s|r"):format(t and tostring(t.name) or "Your class trainer", money(cost)),
		item = { trainer = t, cost = cost, count = #due }, lines = {} }
	for _, s in ipairs(due) do
		e.lines[#e.lines + 1] = { text = s.name .. (s.rank and (" |cffaaaaaa(" .. s.rank .. ")|r") or "")
			.. "  |cffaaaaaa" .. money(s.cost) .. "|r", extra = s }
	end
	return { e }
end
-- the section's clicks: the text (a waypoint to the trainer, a tooltip) and an X at the right of each spell
local clickers, xs, usedC, usedX = {}, {}, 0, 0
local function tipOn(self)
	local d = self.ftpTrain
	if not d then return end
	self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_LEFT")
	local t = d.item and d.item.trainer
	if d.spell then
		GameTooltip:SetText(tostring(d.spell.name) .. (d.spell.rank and (" (" .. d.spell.rank .. ")") or ""), 1, 1, 1)
		GameTooltip:AddLine("Cost: " .. money(d.spell.cost), 0.85, 0.85, 0.85)
	else
		GameTooltip:SetText(("%d spell%s to train"):format(d.item.count, d.item.count == 1 and "" or "s"), 1, 1, 1)
		GameTooltip:AddLine("Total: " .. money(d.item.cost), 0.85, 0.85, 0.85)
	end
	if t then GameTooltip:AddLine("Click: waypoint to " .. tostring(t.name), 0.6, 0.8, 1) end
	GameTooltip:Show()
end
local function tipOff() GameTooltip:Hide() end
function api.ownTrainClicker(parent, fs, item, spell)
	usedC = usedC + 1
	local b = clickers[usedC]
	if not b then
		b = CreateFrame("Button", nil, parent)
		b:SetScript("OnClick", function(self) local d = self.ftpTrain; goTrainer(d and d.item and d.item.trainer) end)
		b:SetScript("OnEnter", tipOn)
		b:SetScript("OnLeave", tipOff)
		clickers[usedC] = b
	end
	b.ftpTrain = { item = item, spell = spell }
	b:ClearAllPoints()
	b:SetPoint("TOPLEFT", fs, "TOPLEFT")
	b:SetPoint("BOTTOMRIGHT", fs, "BOTTOMRIGHT", spell and -16 or 0, 0)
	b:Show()
	if not spell then return b end
	usedX = usedX + 1
	local x = xs[usedX]
	if not x then
		x = CreateFrame("Button", nil, parent)
		x:SetSize(12, 12)
		x.icon = x:CreateTexture(nil, "ARTWORK")
		x.icon:SetAllPoints()
		x.icon:SetTexture("Interface\\Buttons\\UI-StopButton")
		x.icon:SetAlpha(0.6)
		-- 3.2.6 (user: yes to an animation): the spell's line swipes right and fades, then the list closes up
		x:SetScript("OnClick", function(self)
			local spell, fs = self.spell, self.fs
			if not spell then return end
			self.spell = nil
			self:Hide()
			GameTooltip:Hide()
			if api.animSwipe then api.animSwipe(fs, function() api.trainerSkip(spell) end, "trainskip")
			else api.trainerSkip(spell) end
		end)
		x:SetScript("OnEnter", function(self)
			self.icon:SetAlpha(1)
			self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_LEFT")
			GameTooltip:SetText("Skip this spell", 1, 1, 1)
			GameTooltip:AddLine("It is not shown again (this rank). Settings > Helpers > Reminders shows skipped spells again.",
				0.85, 0.85, 0.85, true)
			GameTooltip:Show()
		end)
		x:SetScript("OnLeave", function(self) self.icon:SetAlpha(0.6); GameTooltip:Hide() end)
		xs[usedX] = x
	end
	x.spell, x.fs = spell, fs
	x:ClearAllPoints()
	x:SetPoint("TOPRIGHT", fs, "TOPRIGHT", 0, 0)
	x:Show()
	return b
end
function api.ownTrainClickersReset() usedC, usedX = 0, 0 end
api.ownTrainXForTests = function(i) return xs[i] end -- (tests)
function api.ownTrainClickersDone()
	for i = usedC + 1, #clickers do clickers[i]:Hide() end
	for i = usedX + 1, #xs do xs[i]:Hide() end
end
-- what the row shows: { { text, onClick, tip = { lines } }, ... } (3.2.6: the trainer has its own section)
local function entries()
	local out = {}
	if not db then return out end
	if db.talentReminder ~= false then
		local n = api.unspentTalents()
		if n > 0 then
			out[#out + 1] = { ("|cff66ccff%d talent point%s|r to spend"):format(n, n == 1 and "" or "s"), openTalents,
				num = n, title = ("%d talent point%s to spend"):format(n, n == 1 and "" or "s"), hint = "Click: the talent window",
				tip = { "Click: the talent window" } }
		end
	end
	-- 3.3.4: the experience your finished quests wait with (Leveling.lua)
	local bank = api.xpBankEntry and api.xpBankEntry()
	if bank then out[#out + 1] = bank end
	-- 3.3.4: the quest your hand-in opened (WhatNext.lua)
	local nextQuest = api.nextQuestEntry and api.nextQuestEntry()
	if nextQuest then out[#out + 1] = nextQuest end
	return out
end
api.remindersEntries = entries -- (tests)
local function line(i)
	if lines[i] then return lines[i] end
	local b = CreateFrame("Button", nil, row)
	b.text = b:CreateFontString(nil, "OVERLAY", "ForeverTrackerPlusFirstFont")
	b.text:SetJustifyH("LEFT")
	b.text:SetWordWrap(false)
	b.text:SetShadowOffset(1, -1)
	b.text:SetShadowColor(0, 0, 0, 1)
	b.text:SetPoint("TOPLEFT")
	b.text:SetPoint("BOTTOMRIGHT")
	-- 3.3.4 (the "Trail" look): a slim strip of the alerts family (LevelBanner.lua api.alertStrip): the number in the seal
	if api.alertStrip then
		api.alertStrip(b, { width = 240, height = 44, rows = 2, sealText = 18 })
		b.sub:SetTextColor(api.trail.C.hint[1], api.trail.C.hint[2], api.trail.C.hint[3])
		b.text:Hide()
	end
	b:SetScript("OnClick", function(self) if self.data and self.data[2] then pcall(self.data[2]) end end)
	b:SetScript("OnEnter", function(self)
		local d = self.data
		if self.over then self.over:Show() end
		if not (d and d.tip) then return end
		self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		for i2, t in ipairs(d.tip) do
			if i2 == 1 then GameTooltip:SetText(t, 1, 1, 1) else GameTooltip:AddLine(t, 0.85, 0.85, 0.85) end
		end
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function(self) if self.over then self.over:Hide() end; GameTooltip:Hide() end)
	lines[i] = b
	return b
end
local BOTTOM = 6
function api.layoutReminders(anchor, base, alpha)
	local list = entries()
	if #list == 0 or not anchor or not (anchor.IsShown and anchor:IsShown()) then
		if row then row:Hide() end
		return 0
	end
	if not row then
		row = CreateFrame("Frame", "ForeverTrackerPlusReminders", UIParent)
	end
	-- our tracker's top slot (Own/Frame.lua api.ownCardHost)
	local module = anchor
	local ui = UIParent:GetEffectiveScale()
	local s = (module and module.GetEffectiveScale and module:GetEffectiveScale() or anchor:GetEffectiveScale()) / ui
	local width = module and module.GetWidth and module:GetWidth() or (anchor:GetWidth() * anchor:GetEffectiveScale() / ui / s)
	local mLeft, aLeft = module and module.GetLeft and module:GetLeft(), anchor:GetLeft()
	local dx = (mLeft and aLeft) and ((mLeft * module:GetEffectiveScale() - aLeft * anchor:GetEffectiveScale()) / ui) or 0
	local file, size, flags = fontOf("ObjectiveTrackerLineFont", 12)
	local strip = api.alertStrip ~= nil
	local lh = strip and math.max(44, math.ceil(size * 2 + 16)) + 4 or math.ceil(size + 4)
	row:SetScale(s)
	row:SetFrameStrata(anchor:GetFrameStrata())
	row:SetFrameLevel(anchor:GetFrameLevel() + 5)
	row:SetAlpha(alpha or 1)
	row:ClearAllPoints()
	row:SetPoint("TOPLEFT", anchor, "TOPLEFT", dx / s, -base / s)
	local h = lh * #list + BOTTOM
	row:SetSize(width, h)
	for i, d in ipairs(list) do
		local b = line(i)
		b.data = d
		b.text:SetFont(file, size, flags)
		b.text:SetText(d[1])
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -(i - 1) * lh)
		if strip then
			-- the tracker's own font and size, as its other lines
			b.title:SetFont(file, size, flags)
			b.sub:SetFont(file, math.max(size - 2, 8), flags)
			b:Dress(width, lh - 4)
			b.seal:Look({ text = tostring(d.num or ""), color = api.trail.C.gold })
			api.alertPut(b.title, d.title or d[1])
			api.alertPut(b.sub, d.hint)
			local room = math.max(width - b.textLeft - 8, 1)
			b.title:SetWidth(room)
			b.sub:SetWidth(room)
		else
			b:SetSize(width, lh)
		end
		b:Show()
	end
	for i = #list + 1, #lines do lines[i]:Hide() end
	row:Show()
	return h * s
end

---------------------------------------------------------------------------------------------------------------------
-- Quest-start items
---------------------------------------------------------------------------------------------------------------------
local alerted = {}
local function questTitle(id)
	local t = C_QuestLog and call(C_QuestLog.GetTitleForQuestID, id)
	if type(t) == "string" and t ~= "" then return t end
	if api.questieGet then
		local ok, name = pcall(api.questieGet, "quest", id, "name")
		if ok and type(name) == "string" then return name end
	end
	return "a quest"
end
local function questDone(id)
	return C_QuestLog and call(C_QuestLog.IsQuestFlaggedCompleted, id) and true or false
end
local function scanBags(quiet)
	if not (db and db.questItemAlert ~= false) then return end
	local info = C_Container and C_Container.GetContainerItemQuestInfo
	local slots = C_Container and C_Container.GetContainerNumSlots
	if type(info) ~= "function" or type(slots) ~= "function" then return end
	for bag = 0, (NUM_BAG_SLOTS or 4) do
		for slot = 1, tonumber(call(slots, bag)) or 0 do
			local q = call(info, bag, slot)
			local qid = type(q) == "table" and tonumber(q.questID or q.questId)
			if qid and not q.isActive and not alerted[qid] and not questDone(qid) then
				alerted[qid] = true
				local link = C_Container.GetContainerItemLink and call(C_Container.GetContainerItemLink, bag, slot)
				local text = ("%s starts a quest: |cffffd100%s|r"):format(type(link) == "string" and link or "An item", questTitle(qid))
				say(text)
				if not quiet then
					if UIErrorsFrame and UIErrorsFrame.AddMessage then pcall(UIErrorsFrame.AddMessage, UIErrorsFrame, text, 1, 0.82, 0) end
					if PlaySound and SOUNDKIT and SOUNDKIT.UI_QUEST_ROLLING_FORWARD_01 then (root.playSound or pcall)(PlaySound, SOUNDKIT.UI_QUEST_ROLLING_FORWARD_01) end
				end
			end
		end
	end
end
api.remindersScanBags = scanBags -- (tests)

---------------------------------------------------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------------------------------------------------
local events = CreateFrame("Frame")
local bagsDirty = false
events:SetScript("OnEvent", ftpTimed("Tracker/Reminders", function(_, event)
	if event == "TRAINER_SHOW" or event == "TRAINER_UPDATE" then
		scanTrainer()
	elseif event == "BAG_UPDATE_DELAYED" then
		if not bagsDirty then
			bagsDirty = true
			C_Timer.After(0.5, function() bagsDirty = false; scanBags(false) end)
		end
	elseif event == "QUEST_ACCEPTED" then
		-- the quest you took from an item: its alert may come again for a second copy only next session
	else -- level, talents, spells learned: the row and the To Train section may change
		changed()
	end
end))
ns.onLogin[#ns.onLogin + 1] = function()
	db = ns.db
	if type(db.trainerLog) == "table" then for _, book in pairs(db.trainerLog) do healBook(book) end end
	for _, e in ipairs({ "TRAINER_SHOW", "TRAINER_UPDATE", "BAG_UPDATE_DELAYED", "PLAYER_LEVEL_UP",
		"CHARACTER_POINTS_CHANGED", "PLAYER_TALENT_UPDATE", "LEARNED_SPELL_IN_TAB", "SPELLS_CHANGED",
		"TRAIT_CONFIG_UPDATED", "TRAIT_TREE_CURRENCY_INFO_UPDATED" }) do
		pcall(events.RegisterEvent, events, e)
	end
	C_Timer.After(10, function() scanBags(true) end)
end

---------------------------------------------------------------------------------------------------------------------
-- Settings: Helpers > Reminders
---------------------------------------------------------------------------------------------------------------------
api.pageDeclarers = api.pageDeclarers or {}
api.pageDeclarers[#api.pageDeclarers + 1] = function(k)
	local function relayout() if api.applyLayout then api.applyLayout() end end
	k.page("reminders", "quests", "Reminders")
	k.pageByKey.reminders.cardTitle = "Little nudges while you level"
	k.heading("In the tracker")
	k.check("To Train: new spells at your trainer", function() return db.trainerReminder ~= false end,
		function(v) db.trainerReminder = v and true or false; changed() end)
	k.help("after one visit to your class trainer, a To Train section lists the spells waiting there; click it for a waypoint, the X skips a spell")
	k.buttons("Show skipped spells again", { { "Show skipped spells again", function() api.trainerSkip(nil) end, 180 } })
	k.check("Unspent talent points", function() return db.talentReminder ~= false end,
		function(v) db.talentReminder = v and true or false; relayout() end)
	k.help("a line while you have talent points to spend; click it to open the talent window")
	k.check("Experience of your turn-ins", function() return db.xpBank ~= false end,
		function(v) db.xpBank = v and true or false; relayout() end)
	k.help("a line with the experience your finished quests wait with, and whether that is a new level. It shows with two or more finished quests, or when one gives you the level")
	k.check("The next quest after a hand-in", function() return db.nextQuest ~= false end,
		function(v) db.nextQuest = v and true or false; relayout() end)
	k.help("a line with the quest your hand-in opened and who gives it, for 90 seconds. Click it for a marker on the map (needs Questie)")
	k.check("Race your other characters", function() return db.ghostLine ~= false end,
		function(v) db.ghostLine = v and true or false end)
	k.help("at a new level, a line in chat: how far you are ahead of or behind another character of yours, in time played")
	k.heading("Bags")
	k.check("Alert for items that start a quest", function() return db.questItemAlert ~= false end,
		function(v) db.questItemAlert = v and true or false end)
	k.help("when you loot an item that starts a quest you do not have: a message on screen and in chat")
	if api.declareJournalRows then api.declareJournalRows(k) end
	k.pageByKey.reminders.reset = k.reset
end
