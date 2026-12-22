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

-- 3.3.4 (the user's picture): two tabs, round place pictures, dots for the bosses, the time against your best; a drop
-- opens to bars of the party's rolls (click it), the newest one with rolls is open at first
local W, H, ROW_H, TOP = 500, 484, 46, 70
local BAR_H, BARS = 19, 8 -- (a roll's line, the most of them in one open drop)
local TEX = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\"
local win
local offset = 0
local open -- the drop whose rolls show; nil: not chosen yet, false: closed by a click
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

-- the fastest clear of each dungeon and side (a Graveyard run is no best time for the Cathedral): [name|side] = record.
-- Always counted anew: a run was "best" for ever in its record, also after a faster one
local function placeKey(r) return tostring(r.name) .. "|" .. tostring(r.side) end
local function bests()
	local best = {}
	for _, r in ipairs(runs()) do
		if r.cleared and r.lastKill then
			local key = placeKey(r)
			if not best[key] or r.lastKill < best[key].lastKill then best[key] = r end
		end
	end
	return best
end
-- a run against your best: "best time", "+2:05" or "4 of 7", and its colour
local GOOD, BAD, QUIET = { 0.45, 0.95, 0.45 }, { 1, 0.48, 0.42 }, { 0.64, 0.604, 0.537 }
local function standing(r, best)
	if not (r.cleared and r.lastKill) then return ("%d of %d"):format(r.kills or 0, math.max(r.bosses or 0, r.kills or 0)), QUIET end
	local b = best[placeKey(r)]
	if not b or r.lastKill <= b.lastKill then return "best time", GOOD end
	return "+" .. clock(r.lastKill - b.lastKill), BAD
end
api.runLogStanding = function(r) return (standing(r, bests())) end -- (tests)

-- the runs to show, newest first
local function build()
	local db = ns.db or {}
	local all = runs()
	local best = db.runLogBest and bests()
	local mine = db.runLogMine and me()
	local out = {}
	for i = #all, 1, -1 do
		local r = all[i]
		if (not best or best[placeKey(r)] == r) and (not mine or r.char == mine) then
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

-- "today 21:14" or "18 Dec 20:31"
local function when(at)
	if not date then return "" end
	at = tonumber(at) or 0
	if time and date("%d %b %Y", at) == date("%d %b %Y", time()) then return "today " .. date("%H:%M", at) end
	return date("%d %b %H:%M", at)
end
-- a drop's rolls, the highest first
local function rollsOf(x)
	local out = {}
	for _, r in ipairs(type(x.rolls) == "table" and x.rolls or {}) do out[#out + 1] = r end
	table.sort(out, function(a, b) return (tonumber(a.r) or -1) > (tonumber(b.r) or -1) end)
	return out
end
local KIND = { need = "Need", greed = "Greed", de = "Disenchant", pass = "Pass" }

local refresh
local function row(i)
	local r = win.rows[i]
	if r then return r end
	local kit = api.themeKit
	r = CreateFrame("Button", nil, win.body)
	r:SetSize(W - 20, ROW_H)
	r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	r.back = r:CreateTexture(nil, "BACKGROUND")
	r.back:SetAllPoints()
	r.back:SetColorTexture(0.18, 0.145, 0.094, 1)
	r.back:Hide()
	local hl = r:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 0.9, 0.6, 0.08)
	local function col(template, scale, colour, justify)
		local t = kit.text(r, template, scale, colour)
		t:SetWordWrap(false)
		t:SetJustifyH(justify or "LEFT")
		return t
	end
	local T = api.trail
	if T then
		r.icon = T.icon(r, 36) -- (a drop's item)
		r.icon:SetPoint("TOPLEFT", 6, -5)
		r.place = T.icon(r, 36) -- (a run's place: its picture fills the round)
		r.place:SetPoint("TOPLEFT", 6, -5)
		r.dots = T.dots(r)
		r.dots:SetPoint("TOPRIGHT", -88, -28)
	end
	r.time = col("GameFontNormalLarge", 1.1, kit.C.gold, "RIGHT")
	r.time:SetPoint("TOPRIGHT", -8, -5)
	r.stand = col("GameFontHighlightSmall", 1, nil, "RIGHT")
	r.stand:SetPoint("TOPRIGHT", -8, -27)
	r.who = col("GameFontHighlight", 1, nil, "RIGHT")
	r.who:SetPoint("TOPRIGHT", -8, -15)
	r.loot = col("GameFontHighlightSmall", 1.05, nil, "RIGHT")
	r.loot:SetPoint("TOPRIGHT", -88, -8)
	r.bag = r:CreateTexture(nil, "ARTWORK")
	r.bag:SetTexture(TEX .. "LootBag")
	r.bag:SetSize(14, 14)
	r.bag:SetPoint("RIGHT", r.loot, "LEFT", -4, 0)
	r.name = col("GameFontHighlight", 1.05)
	r.name:SetPoint("TOPLEFT", 50, -7)
	r.sub = col("GameFontHighlightSmall", 1, kit.C.subLabel)
	r.sub:SetPoint("TOPLEFT", 50, -25)
	r.bars = {}
	r:SetScript("OnClick", function(self, button)
		local x = self.e and self.e.x
		if x then
			local _, link = item(x.id)
			local edit = ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()
			if (edit or (IsShiftKeyDown and IsShiftKeyDown())) and ChatEdit_InsertLink then ChatEdit_InsertLink(link) return end
			-- a plain click: its rolls open or close
			if #rollsOf(x) > 0 then
				if open == x then open = false else open = x end
				refresh()
			end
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
			GameTooltip:AddLine("Click: the party's rolls. Shift-click, or a click with chat open: link it.", 0.56, 0.75, 0.94, true)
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

-- a line of an open drop: name, Need or Greed, a bar as long as the roll, the number
local function rollBar(r, i)
	local b = r.bars[i]
	if b then return b end
	local kit = api.themeKit
	b = CreateFrame("Frame", nil, r)
	b:SetSize(W - 20 - 60, BAR_H)
	b:SetPoint("TOPLEFT", 50, -(ROW_H - 3 + (i - 1) * BAR_H))
	b.who = kit.text(b, "GameFontHighlightSmall", 1.05)
	b.who:SetPoint("LEFT")
	b.what = kit.text(b, "GameFontHighlightSmall", 1.05, kit.C.label)
	b.what:SetPoint("LEFT", 118, 0)
	b.num = kit.text(b, "GameFontHighlight", 1)
	b.num:SetPoint("RIGHT")
	for _, t in ipairs({ b.who, b.what, b.num }) do t:SetWordWrap(false); t:SetJustifyH("LEFT") end
	b.who:SetWidth(112)
	b.num:SetJustifyH("RIGHT")
	if api.trail then
		b.bar = api.trail.bar(b, 6)
		b.bar:SetPoint("LEFT", 190, 0)
		b.bar:SetWidth(W - 20 - 60 - 190 - 34)
	end
	r.bars[i] = b
	return b
end
local GREY, WHITE = { 0.53, 0.5, 0.45 }, { 0.95, 0.9, 0.78 }
local function drawRolls(r, x)
	local rolls = x and rollsOf(x) or {}
	local n = math.min(#rolls, BARS)
	for i = 1, n do
		local roll, b = rolls[i], rollBar(r, i)
		local won = x.won ~= nil and roll.p == x.won
		local c = won and GOOD or WHITE
		b.who:SetText(tostring(roll.p))
		b.who:SetTextColor(c[1], c[2], c[3])
		b.what:SetText(KIND[roll.k] or tostring(roll.k or ""))
		local v = tonumber(roll.r)
		b.num:SetText(v and tostring(v) or "")
		b.num:SetTextColor(c[1], c[2], c[3])
		if b.bar then b.bar:SetShown(v ~= nil); b.bar:Set((v or 0) / 100, won and GOOD or GREY) end
		b:Show()
	end
	for i = n + 1, #r.bars do r.bars[i]:Hide() end
end
local function drawPlace(r, x)
	if not api.trail then return end
	local p, T = r.place, api.trail
	local key = api.runPlace and api.runPlace(x) or "none"
	if p.ftpKey ~= key then
		p.ftpKey = key
		p.pic:ClearAllPoints()
		p.pic:SetPoint("CENTER")
		local ok = api.placeArt and api.placeArt(p.pic, key, 1, 1)
		p.pic:SetSize(ok and 32 or 20, ok and 32 or 20)
		if not ok then p.pic:SetTexCoord(0, 1, 0, 1); p.pic:SetTexture(TEX .. "Icons\\Gate") end
	end
	local c = x.cleared and T.C.done or T.C.todo
	p.ring:SetVertexColor(c[1], c[2], c[3], 1)
end
local function drawDrop(r, x)
	local name, _, q, icon = item(x.id)
	if api.trail then
		local c = q and type(ITEM_QUALITY_COLORS) == "table" and ITEM_QUALITY_COLORS[q]
		r.icon:Set(icon or TEX .. "Icons\\Question", c and { c.r, c.g, c.b } or api.trail.C.todo)
	end
	r.name:SetText(name)
	-- (whose run: only when it was another character's)
	local whose = short(x.char) ~= short(me()) and ", " .. short(x.char) or ""
	r.sub:SetText(("%s, %s, %s%s"):format(tostring(x.boss or "?"), tostring(x.dn or "?"), when(x.at), whose))
	r.who:SetText(api.lootHistoryWinner and api.lootHistoryWinner(x) or "")
end
local function drawRun(r, x, best)
	drawPlace(r, x)
	r.name:SetText(x.name)
	r.sub:SetText(short(x.char) .. ", " .. when(x.at))
	r.time:SetText(clock(x.cleared and x.lastKill or x.dur))
	local text, c = standing(x, best)
	r.stand:SetText(text)
	r.stand:SetTextColor(c[1], c[2], c[3])
	local tc = c == GOOD and { 0.957, 0.776, 0.329 } or WHITE
	r.time:SetTextColor(tc[1], tc[2], tc[3])
	local total = math.max(x.bosses or 0, x.kills or 0)
	if api.trail then r.dots:Set(x.kills or 0, total, math.max(math.min(total * 9, 90), 8)) end
	-- the run's drops: how many, and how many you got (green)
	local drops = api.lootHistoryForRun and api.lootHistoryForRun(x) or {}
	local got = 0
	for _, d in ipairs(drops) do if d.mine then got = got + 1 end end
	r.loot:SetText(#drops == 0 and "|cff6060600|r" or got > 0 and ("%d |cff5fd068(%d)|r"):format(#drops, got) or tostring(#drops))
end
local RUN_PARTS, DROP_PARTS = { "time", "stand", "loot", "bag" }, { "who" }
refresh = function()
	if not win then return end
	local loot = lootMode() and true or false
	list = loot and buildLoot() or build()
	-- the newest drop with rolls is open until you click one
	if loot and open == nil then
		for _, e in ipairs(list) do if #rollsOf(e.x) > 0 then open = e.x break end end
	end
	local function heightOf(e)
		if e.x and e.x == open then return ROW_H + math.min(#rollsOf(e.x), BARS) * BAR_H + 4 end
		return ROW_H
	end
	-- the last place to scroll to: the end of the list fills the window
	local room = H - TOP - 34
	local most, h = #list, 0
	while most > 0 and h + heightOf(list[most]) <= room do h = h + heightOf(list[most]); most = most - 1 end
	offset = math.max(math.min(offset, most), 0)
	local best = not loot and bests() or nil
	local y, i = 0, 0
	while list[offset + i + 1] do
		local e = list[offset + i + 1]
		h = heightOf(e)
		if y + h > room then break end
		i = i + 1
		local r = row(i)
		r.e = e
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", 0, -y)
		r:SetHeight(h)
		y = y + h
		local isOpen = e.x ~= nil and e.x == open
		r.back:SetShown(isOpen)
		for _, key in ipairs(RUN_PARTS) do r[key]:SetShown(not loot) end
		for _, key in ipairs(DROP_PARTS) do r[key]:SetShown(loot) end
		if api.trail then r.place:SetShown(not loot); r.dots:SetShown(not loot); r.icon:SetShown(loot) end
		r.name:SetWidth(W - 20 - 50 - (loot and 100 or 175))
		r.sub:SetWidth(W - 20 - 50 - (loot and 100 or 190))
		if loot then drawDrop(r, e.x) else drawRun(r, e.r, best) end
		drawRolls(r, isOpen and e.x or nil)
		r:Show()
	end
	for k = i + 1, #win.rows do win.rows[k]:Hide() end
	win.title:SetText(loot and "Loot history" or "Dungeon run log")
	win.setBest(not loot)
	win.setMine(true)
	win.tabLoot:SetShown(api.lootHistory ~= nil)
	if rawget(win.tabRuns, "setGold") then win.tabRuns.setGold(not loot); win.tabLoot.setGold(loot) end
	win.empty:SetText(loot and "No drops yet. Green or better boss drops in your runs show here."
		or "No run yet. Finish a dungeon run: it shows here.")
	win.empty:SetShown(#list == 0)
	win.footer:SetText(loot and ("%d drop%s shown. Click one: the party's rolls. Mouse wheel: scroll."):format(#list, #list == 1 and "" or "s")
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
	kit.border(f, C.edge, 1, "BORDER")
	local bar = CreateFrame("Frame", nil, f)
	bar:SetPoint("TOPLEFT", 2, -2)
	bar:SetPoint("TOPRIGHT", -2, -2)
	bar:SetHeight(30)
	local barBg = bar:CreateTexture(nil, "BACKGROUND")
	barBg:SetAllPoints()
	kit.gradient(barBg, C.titleTop, C.titleBottom)
	f.title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	f.title:SetPoint("LEFT", 12, 0)
	f.title:SetText("Dungeon run log")
	local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -3, -3)
	close:SetScript("OnClick", function() f:Hide() end)
	-- the two views (LootHistory.lua: every drop)
	local function tab(label, width, loot)
		return kit.makeButton(f, label, width, function()
			if ns.db then ns.db.runLogLoot = loot or nil end
			offset = 0
			refresh()
		end)
	end
	f.tabRuns = tab("Runs", 60, false)
	f.tabRuns:SetPoint("TOPLEFT", 12, -38)
	f.tabLoot = tab("Loot history", 100, true)
	f.tabLoot:SetPoint("LEFT", f.tabRuns, "RIGHT", 2, 0)
	-- a switch with its words on its left; returns fn(shown) that draws it, and the words
	local function choice(key, label, ...)
		local function get() return ns.db and ns.db[key] and true or false end
		local sw = kit.makeSwitch(f, 16, get, function(v)
			if ns.db then ns.db[key] = v and true or nil end
			offset = 0
			refresh()
		end)
		sw:SetPoint(...)
		local t = kit.text(f, "GameFontHighlightSmall", 1.05, C.label)
		t:SetPoint("RIGHT", sw, "LEFT", -6, 0)
		t:SetText(label)
		return function(shown) sw.redraw(); sw:SetShown(shown); t:SetShown(shown) end, t
	end
	local mineText
	f.setMine, mineText = choice("runLogMine", "This character", "TOPRIGHT", -14, -42)
	f.setBest = choice("runLogBest", "Best times only", "RIGHT", mineText, "LEFT", -14, 0)
	f.body = CreateFrame("Frame", nil, f)
	f.body:SetPoint("TOPLEFT", 10, -TOP)
	f.body:SetPoint("BOTTOMRIGHT", -10, 34)
	f.body:EnableMouseWheel(true)
	f.body:SetScript("OnMouseWheel", function(_, d) offset = offset - d * 2; refresh() end)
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
	open = nil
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
