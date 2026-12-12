-- ForeverTrackerPlus 3.2.6: the run log window (user picked it, an idea from DungeonJournal's run log; nothing copied).
-- Every dungeon run in db.dungeonRuns (DungeonRuns.lua), newest first: date, dungeon, time, bosses, loot, character.
-- Click a run: its summary card. Shift-right-click: delete it. "Best times only": each dungeon's fastest clear.
-- "Only this character". Open: /ftp runs, Statistics > Dungeon runs "Run log", the summary card's "All runs".
-- 3.2.6 (user: "I liked the loot history a lot. Can you incorporate it and improve our Dungeon runs"): a run's
-- tooltip lists its drops (LootHistory.lua), and the "Loot history" button shows every drop of your runs, newest
-- first (db.runLogLoot): item, boss and dungeon, character, who got it. Hover: the party's rolls. Click with chat
-- open (or Shift-click): link it. Open it at once: /ftp loothistory, Statistics > Dungeon runs.
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api

local W, H, ROW_H, TOP = 600, 460, 22, 66
local win
local offset = 0
local list = {} -- the shown rows: runs { r = record, index = index in db.dungeonRuns } or drops { x = history entry }

local function runs()
	local db = ns.db
	return db and type(db.dungeonRuns) == "table" and db.dungeonRuns or {}
end
local function me()
	local n = api.playerName and api.playerName() or UnitName and UnitName("player") or "?" -- (with the surname)
	local realm = GetRealmName and GetRealmName() or ""
	return realm ~= "" and (n .. "-" .. realm) or n
end
local function short(n) return type(n) == "string" and (n:match("^([^%-]+)") or n) or "?" end
local function clock(sec)
	if api.runClock then return api.runClock(sec) end
	sec = math.floor(tonumber(sec) or 0)
	return ("%d:%02d"):format(math.floor(sec / 60), sec % 60)
end
local function lootMode() return ns.db and ns.db.runLogLoot and api.lootHistory ~= nil end
local function item(id)
	if api.lootHistoryItem then return api.lootHistoryItem(id) end
	return "Item " .. tostring(id), "item:" .. tostring(id)
end

-- the runs to show, newest first
local function build()
	local db = ns.db or {}
	local all = runs()
	local best = {}
	if db.runLogBest then
		for i, r in ipairs(all) do
			if r.cleared and r.lastKill then
				local b = best[r.name]
				if not b or r.lastKill < all[b].lastKill then best[r.name] = i end
			end
		end
	end
	local mine = db.runLogMine and me()
	local out = {}
	for i = #all, 1, -1 do
		local r = all[i]
		if (not db.runLogBest or best[r.name] == i) and (not mine or r.char == mine) then
			out[#out + 1] = { r = r, index = i }
		end
	end
	return out
end
api.runLogRows = build -- (tests)
-- the drops to show, newest first ("This character": only its drops)
local function buildLoot()
	local db = ns.db or {}
	local mine = db.runLogMine and short(me())
	local out = {}
	for _, x in ipairs(api.lootHistory and api.lootHistory() or {}) do
		if not mine or short(x.char) == mine then out[#out + 1] = { x = x } end
	end
	return out
end
api.runLogLootRows = buildLoot -- (tests)

local function deleteRun(e)
	local all = runs()
	if all[e.index] == e.r then table.remove(all, e.index) end
end

-- the columns: { x, width, justify } for each mode
local COLS = {
	runs = { when = { 8, 70 }, name = { 82, 214 }, time = { 300, 56, "RIGHT" }, bosses = { 360, 48, "RIGHT" },
		loot = { 412, 48, "RIGHT" }, char = { 470, 106 } },
	loot = { when = { 8, 70 }, name = { 82, 164 }, time = { 250, 128 }, char = { 382, 98 }, loot = { 484, 98 } },
}
local HEADS = {
	runs = { when = "When", name = "Dungeon", time = "Time", bosses = "Bosses", loot = "Loot", char = "Who" },
	loot = { when = "When", name = "Item", time = "Dropped by", loot = "Got it", char = "Who" },
}
local function layout(r, mode)
	for key, c in pairs(COLS[mode]) do
		local t = r[key]
		t:ClearAllPoints()
		t:SetPoint("LEFT", c[1], 0)
		t:SetWidth(c[2])
		t:SetJustifyH(c[3] or "LEFT")
	end
	r.bosses:SetShown(mode == "runs")
	r.mode = mode
end

local refresh
local function row(i)
	local r = win.rows[i]
	if r then return r end
	local kit = api.themeKit
	r = CreateFrame("Button", nil, win.body)
	r:SetHeight(ROW_H)
	r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
	r:SetPoint("TOPRIGHT", 0, -(i - 1) * ROW_H)
	r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	local hl = r:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 0.9, 0.6, 0.08)
	local function col(colour)
		local t = kit.text(r, "GameFontHighlightSmall", 1, colour)
		t:SetWordWrap(false)
		return t
	end
	r.when = col(kit.C.label)
	r.name = col()
	r.time = col(kit.C.value)
	r.bosses = col()
	r.loot = col()
	r.char = col(kit.C.label)
	r:SetScript("OnClick", function(self, button)
		local x = self.e and self.e.x
		if x then
			local _, link = item(x.id)
			local edit = ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()
			if (edit or (IsShiftKeyDown and IsShiftKeyDown())) and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
			return
		end
		if not self.e then return end
		if button == "RightButton" and IsShiftKeyDown and IsShiftKeyDown() then
			deleteRun(self.e)
			refresh()
			return
		end
		if button == "LeftButton" and api.showRunSummary then api.showRunSummary(self.e.r) end
	end)
	r:SetScript("OnEnter", function(self)
		if not self.e then return end
		self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		local h = self.e.x
		if h then
			if GameTooltip.SetItemByID then pcall(GameTooltip.SetItemByID, GameTooltip, h.id)
			else pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. h.id) end
			if api.lootHistoryTooltip then api.lootHistoryTooltip(GameTooltip, h) end
			GameTooltip:AddLine("Click with chat open, or Shift-click: link it.", 0.56, 0.75, 0.94, true)
			GameTooltip:Show()
			return
		end
		local x = self.e.r
		GameTooltip:SetText(x.name, 1, 0.82, 0)
		GameTooltip:AddLine(("Trash %d, deaths %d, gold %s"):format(x.trash or 0, x.deaths or 0,
			api.runGold and api.runGold(x.looted or x.money or 0) or tostring(x.looted or 0)), 0.85, 0.85, 0.85)
		-- 3.2.6 (user): the items' vendor value, and their auction value (TradeSkillMaster or Auctionator)
		local g = api.runGold or tostring
		GameTooltip:AddLine(("Items: vendor %s%s"):format(g(x.itemValue or 0),
			x.ahValue and (", auction %s (%s)"):format(g(x.ahValue), tostring(x.ahSource or "?")) or ""), 0.85, 0.85, 0.85)
		if x.cleared and x.lastKill then GameTooltip:AddLine("Last boss at " .. clock(x.lastKill), 0.3, 0.9, 0.3) end
		-- the run's drops (LootHistory.lua)
		local drops = api.lootHistoryForRun and api.lootHistoryForRun(x) or {}
		if #drops > 0 then
			GameTooltip:AddLine(" ")
			GameTooltip:AddLine(("Loot (%d)"):format(#drops), 1, 0.82, 0)
			for i, d in ipairs(drops) do
				if i > 12 then GameTooltip:AddLine(("and %d more"):format(#drops - 12), 0.6, 0.6, 0.6); break end
				GameTooltip:AddDoubleLine(item(d.id), tostring(d.boss or "?") ..
					(api.lootHistoryWinner and api.lootHistoryWinner(d) ~= "" and ("  " .. api.lootHistoryWinner(d)) or ""),
					1, 1, 1, 0.7, 0.7, 0.7)
			end
		end
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine("Click: its summary card. Shift-right-click: delete it.", 0.56, 0.75, 0.94, true)
		GameTooltip:Show()
	end)
	r:SetScript("OnLeave", function() GameTooltip:Hide() end)
	win.rows[i] = r
	return r
end

refresh = function()
	if not win then return end
	local loot = lootMode()
	local mode = loot and "loot" or "runs"
	list = loot and buildLoot() or build()
	local n = math.max(math.floor((H - TOP - 40) / ROW_H), 1)
	offset = math.max(math.min(offset, #list - n), 0)
	local kit = api.themeKit
	for i = 1, n do
		local r = row(i)
		if r.mode ~= mode then layout(r, mode) end
		local e = list[i + offset]
		r.e = e
		if e and e.x then
			local x = e.x
			local name, _, _, icon = item(x.id)
			r.when:SetText(date and date("%d %b %H:%M", x.at or 0) or "")
			r.name:SetText((icon and ("|T%s:14:14|t "):format(tostring(icon)) or "") .. name)
			r.time:SetText(("%s, %s"):format(tostring(x.boss or "?"), tostring(x.dn or "?")))
			if kit then r.time:SetTextColor(kit.C.label[1], kit.C.label[2], kit.C.label[3]) end
			r.char:SetText(short(x.char))
			r.loot:SetText(api.lootHistoryWinner and api.lootHistoryWinner(x) or "")
			r:Show()
		elseif e then
			local x = e.r
			r.when:SetText(date and date("%d %b %H:%M", x.at or 0) or "")
			r.name:SetText(x.name .. (x.cleared and "  |cff44ff44cleared|r" or "") .. (x.newBest and "  |cffffd100best|r" or ""))
			r.time:SetText(clock(x.cleared and x.lastKill or x.dur))
			if kit then r.time:SetTextColor(kit.C.value[1], kit.C.value[2], kit.C.value[3]) end
			r.bosses:SetText(("%d/%d"):format(x.kills or 0, math.max(x.bosses or 0, x.kills or 0)))
			-- the run's drops: how many, and how many you got (green)
			local drops = api.lootHistoryForRun and api.lootHistoryForRun(x) or {}
			local got = 0
			for _, d in ipairs(drops) do if d.mine then got = got + 1 end end
			r.loot:SetText(#drops == 0 and "|cff6060600|r" or got > 0 and ("%d |cff5fd068(%d)|r"):format(#drops, got) or tostring(#drops))
			r.char:SetText(short(x.char))
			r:Show()
		else
			r:Hide()
		end
	end
	for i = n + 1, #win.rows do win.rows[i]:Hide() end
	local db = ns.db or {}
	win.title:SetText(loot and "Loot history" or "Dungeon run log")
	win.best:SetText(db.runLogBest and "Best times only" or "All runs")
	win.best:SetShown(not loot)
	win.mine:SetText(db.runLogMine and "This character" or "All characters")
	if win.mode then win.mode:SetText(loot and "Runs" or "Loot history"); win.mode:SetShown(api.lootHistory ~= nil) end
	-- the column headings
	local hd = win.head
	if hd.mode ~= mode then layout(hd, mode) end
	for key, t in pairs(HEADS[mode]) do hd[key]:SetText(t) end
	win.empty:SetText(loot and "No drops yet. Green or better boss drops in your runs show here."
		or "No run yet. Finish a dungeon run: it shows here.")
	win.empty:SetShown(#list == 0)
	win.footer:SetText(loot and ("%d drop%s shown. Hover: the party's rolls. Mouse wheel: scroll."):format(#list, #list == 1 and "" or "s")
		or ("%d run%s shown. Loot: drops (yours in green). Mouse wheel: scroll."):format(#list, #list == 1 and "" or "s"))
end
api.runLogRefresh = function() refresh() end

local function make()
	local kit = api.themeKit
	if not kit then return nil end
	local C = kit.C
	local f = CreateFrame("Frame", "ForeverTrackerPlusRunLog", UIParent)
	f:SetSize(W, H)
	f:SetPoint("CENTER")
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:EnableMouse(true)
	f:SetMovable(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	if type(UISpecialFrames) == "table" then tinsert(UISpecialFrames, "ForeverTrackerPlusRunLog") end
	kit.solid(f, "BACKGROUND", C.window, 0.98):SetAllPoints()
	kit.border(f, C.edge, 2, "BORDER")
	local bar = CreateFrame("Frame", nil, f)
	bar:SetPoint("TOPLEFT", 2, -2)
	bar:SetPoint("TOPRIGHT", -2, -2)
	bar:SetHeight(30)
	local barBg = bar:CreateTexture(nil, "BACKGROUND")
	barBg:SetAllPoints()
	kit.gradient(barBg, C.titleTop, C.titleBottom)
	f.title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	f.title:SetPoint("CENTER")
	f.title:SetText("Dungeon run log")
	local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -3, -3)
	close:SetScript("OnClick", function() f:Hide() end)
	f.best = kit.makeButton(f, "All runs", 130, function()
		if ns.db then ns.db.runLogBest = not ns.db.runLogBest or nil end
		offset = 0
		refresh()
	end)
	f.best:SetPoint("TOPLEFT", 12, -38)
	f.mine = kit.makeButton(f, "All characters", 130, function()
		if ns.db then ns.db.runLogMine = not ns.db.runLogMine or nil end
		offset = 0
		refresh()
	end)
	f.mine:SetPoint("LEFT", f.best, "RIGHT", 8, 0)
	-- the loot history view (LootHistory.lua)
	f.mode = kit.makeButton(f, "Loot history", 130, function()
		if ns.db then ns.db.runLogLoot = not ns.db.runLogLoot or nil end
		offset = 0
		refresh()
	end)
	f.mode:SetPoint("TOPRIGHT", -12, -38)
	f.head = CreateFrame("Frame", nil, f)
	f.head:SetHeight(14)
	f.head:SetPoint("TOPLEFT", 10, -TOP)
	f.head:SetPoint("TOPRIGHT", -10, -TOP)
	for _, key in ipairs({ "when", "name", "time", "bosses", "loot", "char" }) do
		f.head[key] = kit.text(f.head, "GameFontNormalSmall", 0.95)
	end
	f.body = CreateFrame("Frame", nil, f)
	f.body:SetPoint("TOPLEFT", 10, -TOP - 14)
	f.body:SetPoint("BOTTOMRIGHT", -10, 34)
	f.body:EnableMouseWheel(true)
	f.body:SetScript("OnMouseWheel", function(_, d) offset = offset - d * 3; refresh() end)
	f.empty = kit.text(f.body, "GameFontHighlight", 1, C.label)
	f.empty:SetPoint("CENTER")
	f.empty:SetText("No run yet. Finish a dungeon run: it shows here.")
	f.footer = kit.text(f, "GameFontHighlightSmall", 1, C.label)
	f.footer:SetPoint("BOTTOMLEFT", 14, 12)
	f.rows = {}
	-- item names that come in late: drawn again (at most twice a second)
	local pending = false
	f:RegisterEvent("GET_ITEM_INFO_RECEIVED")
	f:SetScript("OnEvent", function()
		if pending or not f:IsShown() or not C_Timer then return end
		pending = true
		C_Timer.After(0.5, function() pending = false; refresh() end)
	end)
	f:Hide()
	win = f
	return f
end

function api.openRunLog(loot)
	if not win and not make() then return end
	if loot ~= nil and ns.db then ns.db.runLogLoot = loot and true or nil end
	offset = 0
	win:Show()
	refresh()
	if api.animWindowOpen then pcall(api.animWindowOpen, win) end
end
function api.openLootHistory() api.openRunLog(true) end
function api.toggleRunLog(loot)
	if win and win:IsShown() and (loot == nil or (lootMode() and true or false) == loot) then win:Hide() else api.openRunLog(loot) end
end

ns.onLogin[#ns.onLogin + 1] = function()
	if api.addSlash then
		api.addSlash("runs", "open the dungeon run log", function() api.toggleRunLog(false) end)
		api.addSlash("loothistory", "open the loot history: every drop of your dungeon runs", function() api.toggleRunLog(true) end)
	end
end
