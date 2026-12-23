-- ForeverTrackerPlus: run summary and run history (3.2, user ideas 14 and 16).
-- DungeonPlus.lua keeps the run ({ key, name, start, left, kills }); this file adds to it what the run gave you: gold
-- (GetMoney at the start), experience (PLAYER_XP_UPDATE, also over a level-up), deaths (Dungeon.lua's count, read
-- once a second while inside) and the number of bosses (the Encounter Journal list).
-- When you leave: the run goes into db.dungeonRuns (account wide, the last 200), and a card shows what you did, with a
-- "Copy for Discord" line. A run you go back into within 30 minutes is the same run: its record is updated.
-- Statistics > Dungeon runs: each dungeon's best time, runs and average, then your last runs.
-- Options: Dungeons > "Run summary when you leave" (db.runSummary), "Keep a run history" (db.runHistory).
-- 3.2.6 (user picked, ideas from DungeonJournal's run log): trash killed, your Need rolls (won or not), the gold you
-- looted and the vendor value of the items you looted, and the time outside (stepped out, or a corpse run); all counted
-- by DungeonPlus.lua. The gold at the start is run.moneyStart (run.money is the gold looted, DungeonPlus.lua).
-- 3.2.6 (user: "I liked the loot history a lot. Can you incorporate it and improve our Dungeon runs"): the card shows
-- the run's drops (LootHistory.lua) as icons, hover for the rolls and who got it; Statistics > Dungeon runs lists the
-- last drops and opens the loot history (RunLog.lua).
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api

local MAX = 200
local function clock(sec)
	sec = math.floor((tonumber(sec) or 0) + 0.5)
	if sec >= 3600 then return ("%d:%02d:%02d"):format(math.floor(sec / 3600), math.floor(sec / 60) % 60, sec % 60) end
	return ("%d:%02d"):format(math.floor(sec / 60), sec % 60)
end
local function gold(copper)
	copper = math.floor(tonumber(copper) or 0)
	local sign = copper < 0 and "-" or ""
	copper = math.abs(copper)
	local g, s = math.floor(copper / 10000), math.floor(copper / 100) % 100
	if g > 0 then return ("%s%dg %ds"):format(sign, g, s) end
	return ("%s%ds %dc"):format(sign, s, copper % 100)
end
api.runClock, api.runGold = clock, gold -- (tests)

local function history()
	local db = ns.db
	if not db then return {} end
	db.dungeonRuns = type(db.dungeonRuns) == "table" and db.dungeonRuns or {}
	return db.dungeonRuns
end
local function me()
	local name = api.playerName and api.playerName() or UnitName and UnitName("player") or "?" -- (with the surname)
	local realm = GetRealmName and GetRealmName() or ""
	return tostring(name) .. (realm ~= "" and ("-" .. realm) or "")
end

local function needsWon(run)
	local n = 0
	for _, x in ipairs(type(run.needs) == "table" and run.needs or {}) do if x.won then n = n + 1 end end
	return n
end
-- 3.3.4 (the run summary's trail): each kill { boss, seconds, your best for it before this run }, and when members died
local function splitsOf(run)
	local out = {}
	for i, k in ipairs(run.kills) do
		if i > 40 then break end
		out[i] = { k[1], math.floor(k[2] + 0.5), tonumber(k[3]) }
	end
	return out
end
local function deathTimes(run)
	local out = {}
	for _, x in ipairs(run.wall and api.dungeonDeathList and api.dungeonDeathList() or {}) do
		if tonumber(x.t) and x.t >= run.wall and #out < 30 then out[#out + 1] = x.t - run.wall end
	end
	return out
end
-- 3.3.4: the experience of the quests you finished in the run (they wait for their hand-in)
local function questXPOf(run)
	local b = run.bankStart and api.xpBank and api.xpBank()
	return b and b.xp > run.bankStart and b.xp - run.bankStart or nil
end
-- the run as one record
local function record(run)
	local last = run.kills[#run.kills]
	return {
		splits = splitsOf(run), deathTimes = deathTimes(run), place = run.place,
		char = me(), name = run.name, side = run.side, at = run.epoch or (time and time()) or 0,
		dur = math.floor(((run.left or GetTime()) - run.start) + 0.5),
		lastKill = last and math.floor(last[2] + 0.5) or nil,
		kills = #run.kills, bosses = run.bosses or 0, deaths = run.deaths or 0,
		money = (GetMoney and run.moneyStart) and (GetMoney() - run.moneyStart) or 0, xp = run.xp or 0,
		cleared = run.cleared and true or nil,
		questXP = questXPOf(run), questRate = api.questingRate and api.questingRate() or nil, -- 3.3.4 (Leveling.lua dungeonWorth)
		looted = tonumber(run.money) or 0, itemValue = tonumber(run.itemValue) or 0, trash = tonumber(run.trash) or 0,
		needs = type(run.needs) == "table" and #run.needs or 0, needWon = needsWon(run),
		outside = math.floor((tonumber(run.outside) or 0) + 0.5), corpse = math.floor((tonumber(run.corpse) or 0) + 0.5),
		-- 3.2.6 (user): the looted items' auction value (TradeSkillMaster or Auctionator), at the prices of the run's end
		ahValue = (api.dungeonAuctionValue or function() end)(run), ahSource = api.auctionSource and api.auctionSource() or nil,
	}
end

-- the Discord line: one line, so it fits the copy box
local function discordText(r)
	local parts = { ("%s %s"):format(r.name, r.cleared and "cleared" or "run"), clock(r.cleared and r.lastKill or r.dur) }
	parts[#parts + 1] = ("%d/%d bosses"):format(r.kills, math.max(r.bosses, r.kills))
	parts[#parts + 1] = ("%d death%s"):format(r.deaths, r.deaths == 1 and "" or "s")
	if (r.trash or 0) > 0 then parts[#parts + 1] = ("%d trash"):format(r.trash) end
	-- (the gold looted, as the card shows it; an old record has only the purse's change)
	if (r.looted or r.money or 0) ~= 0 then parts[#parts + 1] = gold(r.looted or r.money) end
	if r.xp > 0 then parts[#parts + 1] = ("%s xp"):format(BreakUpLargeNumbers and BreakUpLargeNumbers(r.xp) or tostring(r.xp)) end
	if r.newBest then parts[#parts + 1] = "new best!" end
	return table.concat(parts, " | ") .. " (ForeverTrackerPlus)"
end
api.runDiscordText = discordText

-- the summary card -----------------------------------------------------------------------------------------------
-- 3.3.4 (the user's picture): the place's picture with the time, the run as a trail over time (each boss at its kill
-- time, your best for it on the dashed line under it, a tombstone where someone died), then the numbers and the loot
local TEX = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\"
local W, PIC_H, PAD = 600, 132, 22
local LINE_Y, BEST_Y = 58, 96 -- the trail and the dashed line, under the band's top
local LOOT_MAX = 10
local BAD = { 1, 0.54, 0.46 }
local card
local function flat(parent, layer, c, a, sub)
	local t = parent:CreateTexture(nil, layer, nil, sub)
	t:SetColorTexture(c[1], c[2], c[3], a or 1)
	return t
end
local function picture(parent, layer, file, size, sub)
	local t = parent:CreateTexture(nil, layer, nil, sub)
	t:SetTexture(TEX .. file)
	t:SetSize(size, size)
	return t
end
local function big(n) return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n) end
local function strW(fs) return tonumber((fs:GetStringWidth())) or 0 end
local function lootButton(f)
	local kit, T = api.themeKit, api.trail
	local b = CreateFrame("Button", nil, f)
	b:SetSize((W - 2 * PAD - 20) / 2, 32)
	b.icon = T.icon(b, 28)
	b.icon:SetPoint("LEFT")
	b.who = kit.text(b, "GameFontHighlightSmall", 1.1, T.C.good)
	b.who:SetPoint("RIGHT")
	b.who:SetWordWrap(false)
	b.name = kit.text(b, "GameFontHighlight", 1)
	b.name:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 8, -1)
	b.name:SetPoint("RIGHT", b.who, "LEFT", -6, 0)
	b.boss = kit.text(b, "GameFontHighlightSmall", 1, T.C.quiet)
	b.boss:SetPoint("BOTTOMLEFT", b.icon, "BOTTOMRIGHT", 8, 1)
	b.boss:SetPoint("RIGHT", b.who, "LEFT", -6, 0)
	for _, t in ipairs({ b.name, b.boss }) do t:SetJustifyH("LEFT"); t:SetWordWrap(false) end
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 0.9, 0.6, 0.06)
	-- hover: where it dropped, the rolls and who got it
	b:SetScript("OnEnter", function(self)
		if not self.x then return end
		self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if GameTooltip.SetItemByID then pcall(GameTooltip.SetItemByID, GameTooltip, self.x.id)
		else pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. self.x.id) end
		if api.lootHistoryTooltip then api.lootHistoryTooltip(GameTooltip, self.x) end
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	b:SetScript("OnClick", function(self)
		if not self.x or not api.lootHistoryItem then return end
		local _, link = api.lootHistoryItem(self.x.id)
		local edit = ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()
		if (edit or (IsShiftKeyDown and IsShiftKeyDown())) and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
	end)
	b:Hide()
	return b
end
local function build()
	local kit, T = api.themeKit, api.trail
	if not (kit and T) then return nil end
	local C = kit.C
	local f = CreateFrame("Frame", "ForeverTrackerPlusRunSummary", UIParent)
	f:SetSize(W, 400)
	f:SetPoint("TOP", 0, -100)
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:EnableMouse(true)
	f:SetMovable(true)
	f:SetClampedToScreen(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	if type(UISpecialFrames) == "table" then tinsert(UISpecialFrames, "ForeverTrackerPlusRunSummary") end
	kit.solid(f, "BACKGROUND", C.window, 0.98):SetAllPoints()
	-- the picture: its fade ends in the window's colour, not the card's
	f.pic = T.picture(f)
	f.pic:SetPoint("TOPLEFT", 4, -4)
	f.pic:SetSize(W - 8, PIC_H)
	local w = C.window
	if f.pic.fade.SetGradient and CreateColor then
		pcall(f.pic.fade.SetGradient, f.pic.fade, "VERTICAL", CreateColor(w[1], w[2], w[3], 1), CreateColor(w[1], w[2], w[3], 0.15))
	end
	local top = CreateFrame("Frame", nil, f) -- (over the picture)
	top:SetAllPoints()
	top:SetFrameLevel((tonumber((f:GetFrameLevel())) or 1) + 5)
	kit.border(top, C.edge, 1, "BORDER")
	local close = CreateFrame("Button", nil, top, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -4, -4)
	close:SetScript("OnClick", function() f:Hide() end)
	local function text(template, scale, c, justify)
		local t = kit.text(top, template, scale, c)
		t:SetJustifyH(justify or "LEFT")
		t:SetWordWrap(false)
		return t
	end
	f.title = text("GameFontNormalLarge", 1.6, T.C.head)
	f.title:SetPoint("TOPLEFT", PAD, -28)
	f.title:SetWidth(330)
	f.check = picture(top, "ARTWORK", "TrailCheck", 18)
	f.check:SetPoint("TOPLEFT", PAD, -62)
	f.state = text("GameFontHighlight", 1.1, T.C.label)
	f.time = text("GameFontNormalLarge", 2.6, T.C.big, "RIGHT")
	f.time:SetPoint("TOPRIGHT", -PAD - 22, -22)
	f.pace = text("GameFontHighlight", 1.15, T.C.good, "RIGHT")
	f.pace:SetPoint("TOPRIGHT", -PAD - 22, -68)
	-- the trail
	local band = CreateFrame("Frame", nil, top)
	band:SetPoint("TOPLEFT", 0, -PIC_H + 14)
	band:SetSize(W, 160)
	f.band = band
	band.head = kit.text(band, "GameFontNormal", 1.15, C.gold)
	band.head:SetPoint("TOPLEFT", PAD, 0)
	band.head:SetText("Your run, boss by boss")
	band.key = kit.text(band, "GameFontHighlightSmall", 1.05, T.C.label)
	band.key:SetPoint("TOPRIGHT", -PAD, -2)
	band.key:SetText("your best for each boss")
	band.gem = picture(band, "ARTWORK", "MarkerDiamond", 11)
	band.gem:SetVertexColor(0.72, 0.68, 0.6)
	band.gem:SetPoint("RIGHT", band.key, "LEFT", -5, 0)
	for x = PAD + 8, W - PAD - 4, 7 do -- the dashed line
		local d = flat(band, "BACKGROUND", { 0.4, 0.37, 0.32 })
		d:SetSize(3, 1)
		d:SetPoint("LEFT", band, "TOPLEFT", x, -BEST_Y)
	end
	band.line = flat(band, "BORDER", T.C.done)
	band.line:SetHeight(3)
	band.line:SetPoint("LEFT", band, "TOPLEFT", PAD + 6, -LINE_Y)
	local from = picture(band, "ARTWORK", "CircleHD", 9)
	from:SetVertexColor(T.C.done[1], T.C.done[2], T.C.done[3])
	from:SetPoint("CENTER", band, "TOPLEFT", PAD + 6, -LINE_Y)
	band.stops, band.dead = {}, {}
	-- the numbers
	local stats = CreateFrame("Frame", nil, top)
	stats:SetSize(W - 8, 84)
	flat(stats, "BACKGROUND", C.panel):SetAllPoints()
	for _, side in ipairs({ "TOP", "BOTTOM" }) do
		local l = flat(stats, "BORDER", C.panelEdge)
		l:SetHeight(1)
		l:SetPoint(side .. "LEFT"); l:SetPoint(side .. "RIGHT")
	end
	f.stats = stats
	stats.big = {}
	for i, d in ipairs({ { "Coins", "gold looted" }, { "Bag", "item value" }, { "Sparkle", "experience" } }) do
		local x = PAD - 4 + (i - 1) * 190
		picture(stats, "ARTWORK", "Icons\\" .. d[1], 26):SetPoint("TOPLEFT", x, -13)
		local v = kit.text(stats, "GameFontNormalLarge", 1.25, T.C.big)
		v:SetPoint("TOPLEFT", x + 34, -8)
		local l = kit.text(stats, "GameFontHighlightSmall", 1.05, T.C.label)
		l:SetPoint("TOPLEFT", x + 34, -32)
		l:SetWidth(152)
		l:SetJustifyH("LEFT")
		l:SetWordWrap(false)
		l:SetText(d[2])
		stats.big[i] = { v, l }
	end
	stats.small = {}
	for i = 1, 4 do stats.small[i] = kit.text(stats, "GameFontHighlightSmall", 1.1, T.C.label) end
	-- the run's drops (LootHistory.lua)
	f.lootLabel = kit.text(top, "GameFontNormal", 1.15, C.gold)
	f.lootLabel:SetText("Loot")
	f.worth = kit.text(top, "GameFontHighlight", 1.1, T.C.label)
	f.lootNone = kit.text(top, "GameFontHighlightSmall", 1.1, T.C.quiet)
	f.loot = {}
	for i = 1, LOOT_MAX do f.loot[i] = lootButton(top) end
	f.copy = kit.makeButton(top, "Copy for Discord", 150, function()
		if f.record and api.showCopyURL then api.showCopyURL(discordText(f.record), "Copy for Discord (Ctrl+C)") end
	end)
	if rawget(f.copy, "setGold") then f.copy.setGold(true) end
	f.copy:SetPoint("BOTTOMLEFT", PAD, 16)
	-- 3.2.6: the run log (RunLog.lua)
	f.all = kit.makeButton(top, "All runs", 90, function() if api.openRunLog then api.openRunLog() end end)
	f.all:SetPoint("LEFT", f.copy, "RIGHT", 8, 0)
	f.ok = kit.makeButton(top, "Close", 90, function() f:Hide() end)
	f.ok:SetPoint("BOTTOMRIGHT", -PAD, 16)
	f:Hide()
	card = f
	return f
end

-- where each stop stands: at its time on the line, but never closer than gap to the one before (from, to: the line's ends)
local function spread(times, from, to, gap, last)
	local n, x = #times, {}
	if n == 0 then return x end
	gap = math.min(gap, (to - from) / n)
	for i, t in ipairs(times) do
		x[i] = from + (last > 0 and t / last or 0) * (to - from)
		x[i] = math.max(x[i], (x[i - 1] or from) + (i == 1 and gap / 2 or gap))
	end
	for i = n, 1, -1 do x[i] = math.min(x[i], i == n and to or x[i + 1] - gap) end
	return x
end
api.runTrailSpread = spread -- (tests)
-- a time's place between the stops (they were moved apart, so it is measured from stop to stop)
local function placeOf(t, times, x, from, to)
	local t0, x0 = 0, from
	for i, ti in ipairs(times) do
		if t <= ti then return x0 + (ti > t0 and (t - t0) / (ti - t0) or 1) * (x[i] - x0) end
		t0, x0 = ti, x[i]
	end
	return math.min(t0 > 0 and x0 + (t - t0) * (x0 - from) / t0 or x0, to)
end
api.runTrailPlace = placeOf -- (tests)
-- the boss's look (its display ID in our loot data), by its name in the run's place
local function displayOf(key, name)
	local e = key and ns.lootData and ns.lootData.instances and ns.lootData.instances[key]
	for _, b in ipairs(e and e.bosses or {}) do if b.name == name then return b.d end end
	return nil
end
local function stop(i)
	local band, kit, T = card.band, api.themeKit, api.trail
	local s = band.stops[i]
	if s then return s end
	s = T.node(band, 34)
	s:EnableMouse(true)
	s.diff = kit.text(band, "GameFontHighlightSmall", 1.1)
	s.time = kit.text(band, "GameFontHighlight", 1.1, T.C.head)
	s.name = kit.text(band, "GameFontHighlightSmall", 1, T.C.label)
	for _, t in ipairs({ s.diff, s.time, s.name }) do t:SetJustifyH("CENTER") end
	s.gem = picture(band, "ARTWORK", "MarkerDiamond", 11, 2)
	s.gem:SetVertexColor(0.72, 0.68, 0.6)
	s.link = band:CreateLine(nil, "BORDER")
	s:SetScript("OnEnter", function(self)
		if not self.k then return end
		self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(self.k[1], 1, 0.82, 0)
		GameTooltip:AddLine("Killed at " .. clock(self.k[2]), 0.85, 0.85, 0.85)
		GameTooltip:AddLine(self.k[3] and "Your best before: " .. clock(self.k[3]) or "Your first time", 0.85, 0.85, 0.85)
		GameTooltip:Show()
	end)
	s:SetScript("OnLeave", function() GameTooltip:Hide() end)
	band.stops[i] = s
	return s
end
local function drawTrail(r)
	local band, T = card.band, api.trail
	local list = r.splits
	local n = #list
	local times, last = {}, 1
	for i, k in ipairs(list) do
		times[i] = tonumber(k[2]) or 0
		last = math.max(last, times[i])
	end
	local many = n > 8 -- (a raid: smaller stops, the names on hover)
	local size, from, far = many and 24 or 34, PAD + 6, W - PAD - 6
	local to = W - PAD - 30
	local x = spread(times, from, to, many and 30 or 62, last)
	local place = api.runPlace(r)
	local anyBest = false
	for i = 1, n do
		local k, s = list[i], stop(i)
		s.k = k
		local final = i == n
		local sz = final and math.floor(size * 1.3) or size
		local d = displayOf(place, k[1])
		s.ftpFile = nil -- (the portrait below was drawn over the picture)
		s:Set({ state = "done", icon = TEX .. "Skull", size = sz, color = final and T.C.next or nil })
		s.glow:SetShown(final)
		if d and SetPortraitTextureFromCreatureDisplayID then
			s.pic:SetSize(sz * 0.9, sz * 0.9)
			s.pic:SetTexCoord(0, 1, 0, 1)
			pcall(SetPortraitTextureFromCreatureDisplayID, s.pic, d)
		end
		s:ClearAllPoints()
		s:SetPoint("CENTER", band, "TOPLEFT", x[i], -LINE_Y)
		local gapHere = math.min(i < n and x[i + 1] - x[i] or 2 * (W - 8 - x[i]), i > 1 and x[i] - x[i - 1] or 200)
		local best = tonumber(k[3])
		local diff = best and times[i] - best
		local c = diff and (diff <= 0 and T.C.good or BAD) or T.C.quiet
		s.diff:SetText(diff and (diff <= 0 and "-" or "+") .. clock(math.abs(diff)) or "first")
		s.diff:SetTextColor(c[1], c[2], c[3])
		s.diff:ClearAllPoints()
		s.diff:SetPoint("BOTTOM", band, "TOPLEFT", x[i], -LINE_Y + sz / 2 + 4)
		s.time:SetText(clock(times[i]))
		local tc = final and T.C.big or T.C.head
		s.time:SetTextColor(tc[1], tc[2], tc[3])
		s.time:ClearAllPoints()
		s.time:SetPoint("TOP", band, "TOPLEFT", x[i], -BEST_Y - 9)
		s.name:SetText(k[1])
		s.name:SetWidth(math.max(math.min(gapHere, 110) - 6, 30))
		s.name:SetWordWrap(true)
		if s.name.SetMaxLines then pcall(s.name.SetMaxLines, s.name, 2) end
		s.name:ClearAllPoints()
		s.name:SetPoint("TOP", s.time, "BOTTOM", 0, -2)
		local fits = final or math.max(strW(s.time), strW(s.diff)) <= gapHere
		s.time:SetShown(fits); s.diff:SetShown(fits); s.name:SetShown(not many)
		-- your best before this run, on the dashed line, and what is between them
		s.gem:SetShown(best ~= nil); s.link:SetShown(best ~= nil)
		if best then
			anyBest = true
			-- (inside its own part of the line, so it is always clear whose it is)
			local gx = placeOf(best, times, x, from, far)
			gx = math.min(math.max(gx, x[i] - gapHere / 2 + 4), x[i] + gapHere / 2 - 4)
			s.gem:ClearAllPoints()
			s.gem:SetPoint("CENTER", band, "TOPLEFT", gx, -BEST_Y)
			s.link:SetThickness(1.5)
			s.link:SetColorTexture(c[1], c[2], c[3], 0.9)
			s.link:SetStartPoint("TOPLEFT", band, x[i], -LINE_Y - sz / 2)
			s.link:SetEndPoint("TOPLEFT", band, gx, -BEST_Y + 5)
		end
		s:Show()
	end
	for i = n + 1, #band.stops do
		local s = band.stops[i]
		for _, key in ipairs({ "diff", "time", "name", "gem", "link" }) do s[key]:Hide() end
		s:Hide()
	end
	band.line:SetWidth(math.max(x[n] - from, 1))
	band.gem:SetShown(anyBest); band.key:SetShown(anyBest)
	-- a tombstone where someone died, between the stops
	local shown, lastX = 0, -100
	for _, t in ipairs(type(r.deathTimes) == "table" and r.deathTimes or {}) do
		local dx = placeOf(tonumber(t) or 0, times, x, from, far)
		for i = 1, n do
			local half = (i == n and size * 1.3 or size) / 2 + 9
			if math.abs(dx - x[i]) < half then dx = x[i] + (dx <= x[i] and -half or half) end
		end
		if dx - lastX >= 12 and dx > from + 6 and dx < W - PAD then
			lastX = dx
			shown = shown + 1
			local g = band.dead[shown]
			if not g then g = picture(band, "ARTWORK", "Tombstone", 15, 3); band.dead[shown] = g end
			g:ClearAllPoints()
			g:SetPoint("BOTTOM", band, "TOPLEFT", dx, -LINE_Y - 1)
			g:Show()
		end
	end
	for i = shown + 1, #band.dead do band.dead[i]:Hide() end
end

local function showSummary(r)
	if not card and not build() then return end
	local T = api.trail
	card.record = r
	card.pic:SetPlace(api.runPlace(r))
	card.title:SetText(r.name)
	card.check:SetShown(r.cleared and true or false)
	card.state:ClearAllPoints()
	card.state:SetPoint("LEFT", card, "TOPLEFT", r.cleared and PAD + 25 or PAD, -71)
	local of = ("%d of %d bosses"):format(r.kills or 0, math.max(r.bosses or 0, r.kills or 0))
	-- (the time shown is the last boss's; the whole time inside when it was longer)
	local total = r.cleared and r.lastKill and (r.dur or 0) - r.lastKill >= 60 and (", %s in all"):format(clock(r.dur)) or ""
	card.state:SetText((r.cleared and "|cff73f273Cleared|r  " or "") .. of .. total)
	card.time:SetText(clock(r.cleared and r.lastKill or r.dur))
	-- against your best (3.3.4: the best before this run is kept with it; an old record has only the best with it)
	local before, col, line = tonumber(r.oldBest), T.C.label, ""
	if r.cleared and r.lastKill and before then
		local d = r.lastKill - before
		col = d <= 0 and T.C.good or BAD
		line = d < 0 and ("New best time, %s faster"):format(clock(-d)) or d == 0 and "Your best time again"
			or ("%s slower than your best"):format(clock(d))
	elseif r.newBest then col, line = T.C.good, "New best time"
	elseif r.best then line = ("Best time %s"):format(clock(r.best))
	end
	card.pace:SetText(line)
	card.pace:SetTextColor(col[1], col[2], col[3])
	-- the trail (3.3.4: runs from before have no kill times: the plain summary)
	local trail = type(r.splits) == "table" and #r.splits > 0
	card.band:SetShown(trail)
	local y = PIC_H - 14
	if trail then drawTrail(r); y = y + (#r.splits > 8 and 128 or 152) else y = y + 6 end
	local stats = card.stats
	stats:ClearAllPoints()
	stats:SetPoint("TOPLEFT", 4, -y)
	y = y + 84 + 10
	-- 3.3.4: was it worth it? (Leveling.lua)
	local worth, better = nil, nil
	if api.dungeonWorth then worth, better = api.dungeonWorth(r) end
	card.worth:SetText(worth or "")
	local wc = better == nil and T.C.label or better and T.C.good or BAD
	card.worth:SetTextColor(wc[1], wc[2], wc[3])
	card.worth:ClearAllPoints()
	card.worth:SetPoint("TOPLEFT", PAD, -y)
	if worth then y = y + 24 end
	local looted = r.looted or r.money or 0
	stats.big[1][1]:SetText(gold(looted))
	stats.big[2][1]:SetText(gold(r.itemValue or 0))
	stats.big[2][2]:SetText("item value" .. (r.ahValue and ("|cffa39a89, auction %s|r"):format(gold(r.ahValue)) or ""))
	stats.big[3][1]:SetText(big(r.xp or 0))
	local outside, corpse = r.outside or 0, r.corpse or 0
	local function white(v) return "|cfff2e6c8" .. v .. "|r" end
	local small = {
		white(tostring(r.trash or 0)) .. " trash killed",
		white(tostring(r.deaths or 0)) .. ((r.deaths or 0) == 1 and " death" or " deaths"),
		(r.needs or 0) > 0 and white(("%d of %d"):format(r.needWon or 0, r.needs)) .. " Need rolls won" or "no Need rolls",
		outside + corpse <= 0 and "" or outside <= 0 and white(clock(corpse)) .. " on corpse runs"
			or white(clock(outside)) .. " outside" .. (corpse > 0 and (", %s on corpse runs"):format(clock(corpse)) or ""),
	}
	local x = PAD - 4
	for i, fs in ipairs(stats.small) do
		fs:SetText(small[i])
		fs:ClearAllPoints()
		fs:SetPoint("BOTTOMLEFT", x, 11)
		x = x + strW(fs) + 26
	end
	-- the run's drops
	local drops = api.lootHistoryForRun and api.lootHistoryForRun(r) or {}
	card.lootLabel:ClearAllPoints()
	card.lootLabel:SetPoint("TOPLEFT", PAD, -y)
	card.lootNone:ClearAllPoints()
	card.lootNone:SetPoint("LEFT", card.lootLabel, "RIGHT", 10, 0)
	card.lootNone:SetText(#drops == 0 and "none" or #drops > LOOT_MAX and ("and %d more"):format(#drops - LOOT_MAX) or "")
	y = y + 22
	local colour = type(ITEM_QUALITY_COLORS) == "table" and ITEM_QUALITY_COLORS or {}
	for i, b in ipairs(card.loot) do
		local d = drops[i]
		b.x = d
		if d then
			local name, _, q, icon = api.lootHistoryItem(d.id)
			local c = q and colour[q]
			b.icon:Set(icon or TEX .. "Icons\\Question", c and { c.r, c.g, c.b } or T.C.todo)
			b.name:SetText(name)
			b.boss:SetText(tostring(d.boss or ""))
			b.who:SetText(api.lootHistoryWinner and api.lootHistoryWinner(d) or "")
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", PAD + ((i - 1) % 2) * ((W - 2 * PAD - 20) / 2 + 20), -(y + math.floor((i - 1) / 2) * 36))
			b:Show()
		else
			b:Hide()
		end
	end
	y = y + math.ceil(math.min(#drops, LOOT_MAX) / 2) * 36
	card:SetHeight(y + 54)
	-- 3.2 (user): gold and experience count up from the numbers the card showed last time (Animations.lua)
	local db = ns.db
	local was = db and type(db.runSummaryLast) == "table" and db.runSummaryLast or {}
	if api.animCountFrom then
		api.animCountFrom(stats.big[1][1], was.money or 0, looted, gold)
		api.animCountFrom(stats.big[3][1], was.xp or 0, r.xp or 0, big)
	end
	if db then db.runSummaryLast = { money = looted, xp = r.xp } end
	card:Show()
	if api.animWindowOpen then pcall(api.animWindowOpen, card) end
end
api.showRunSummary = showSummary -- (tests, /ftp runcard)

-- best time of a dungeon: the cleared runs' time to the last boss
-- (3.3.4: of the same wing or side only: a Graveyard run is no best time for the Cathedral)
local function bestOf(name, except, side)
	local best
	for _, r in ipairs(history()) do
		if r ~= except and r.name == name and r.side == side and r.cleared and r.lastKill and (not best or r.lastKill < best) then best = r.lastKill end
	end
	return best
end
-- the best full clear of this run's dungeon and side before it (Dungeon.lua, all bosses dead)
function api.dungeonBestBefore(run)
	local best
	for _, r in ipairs(history()) do
		if r.at ~= run.epoch and r.name == run.name and r.side == run.side and r.cleared and r.lastKill
			and (not best or r.lastKill < best) then best = r.lastKill end
	end
	return best
end

-- the place (our loot data's key) of a run, for its picture: kept with new runs, else its wing, else by its name; or nil
local function plain(v) return type(v) == "string" and (v:lower():gsub("^the%s+", ""):gsub("[^%w]", "")) or nil end
local byName
function api.runPlace(r)
	local all = ns.lootData and ns.lootData.instances
	if type(all) ~= "table" then return nil end
	if r.place and all[r.place] then return r.place end
	local wing = api.dungeonWingOf and api.dungeonWingOf(r.side)
	if wing and all[wing] then return wing end
	if not byName then
		-- (sorted, so of two places with one name it is always the same)
		byName = {}
		local keys = {}
		for key in pairs(all) do keys[#keys + 1] = key end
		table.sort(keys)
		for _, key in ipairs(keys) do
			for _, n in ipairs({ plain(all[key].name) or false, plain(key) or false }) do
				if n and not byName[n] then byName[n] = key end
			end
		end
	end
	return byName[plain(r.name) or ""]
end

-- DungeonPlus.lua calls these -------------------------------------------------------------------------------------
function api.dungeonRunStarted(run)
	run.moneyStart = GetMoney and GetMoney() or 0
	run.money = tonumber(run.money) or 0
	run.xp, run.deaths, run.bosses = 0, 0, 0
	run.epoch = time and time() or 0
	run.bankStart = api.xpBank and api.xpBank().xp or nil
	run.lastXP = UnitXP and UnitXP("player") or 0
	run.lastXPMax = UnitXPMax and UnitXPMax("player") or 0
end
-- back in after some time outside: what you earned there is not the run's
function api.dungeonRunBack(run)
	run.lastXP = UnitXP and UnitXP("player") or run.lastXP
	run.lastXPMax = UnitXPMax and UnitXPMax("player") or run.lastXPMax
end
-- 3.3.4: the runs older versions added twice (same start, dungeon and character): the last record stays
local function dropDoubles()
	local list, seen = history(), {}
	for i = #list, 1, -1 do
		local x = list[i]
		if type(x) == "table" and (tonumber(x.at) or 0) > 0 then
			local key = tostring(x.at) .. "|" .. tostring(x.name) .. "|" .. tostring(x.char)
			if seen[key] then table.remove(list, i) else seen[key] = true end
		end
	end
end
api.dungeonRunsDropDoubles = dropDoubles -- (tests)
function api.dungeonRunLeft(run)
	local db = ns.db
	if not db or not run or #run.kills == 0 then return end
	local r = record(run)
	if db.runHistory ~= false then
		local list = history()
		-- 3.3.4: left before (stepped out, or a /reload): the same run's record is written over. Found by its start and
		-- character: after a /reload it is another table, and the run was added a second time.
		local at
		for i = #list, 1, -1 do
			local x = list[i]
			if type(x) == "table" and x.at == r.at and x.name == r.name and x.char == r.char then at = i break end
		end
		if at then list[at] = r else list[#list + 1] = r end
		while #list > MAX do table.remove(list, 1) end
		run.histIndex, run.histRecord = nil, nil -- (kept by older versions)
	end
	local before = bestOf(r.name, r, r.side)
	r.best = r.cleared and r.lastKill and (before and math.min(before, r.lastKill) or r.lastKill) or before
	r.newBest = r.cleared and r.lastKill and before and r.lastKill < before or nil
	r.oldBest = before
	if db.runSummary ~= false and C_Timer and C_Timer.After then
		C_Timer.After(2, function()
			if InCombatLockdown and InCombatLockdown() then return end
			showSummary(r)
		end)
	end
end

-- while inside: experience, deaths, bosses
local function current() return api.dungeonRunForTests and api.dungeonRunForTests() end
local events = CreateFrame("Frame")
pcall(events.RegisterEvent, events, "PLAYER_XP_UPDATE")
events:SetScript("OnEvent", ftpTimed("Tracker/DungeonRuns", function()
	local run = current()
	if not run or run.left or not run.lastXP then return end
	local xp, max = UnitXP("player") or 0, UnitXPMax("player") or 0
	local gain = xp - run.lastXP
	if gain < 0 then gain = (run.lastXPMax - run.lastXP) + xp end -- a level-up
	if gain > 0 then run.xp = (run.xp or 0) + gain end
	run.lastXP, run.lastXPMax = xp, max
end))
api.dungeonRunsXPEvent = events:GetScript("OnEvent") -- (tests)
ns.onLogin[#ns.onLogin + 1] = function()
	dropDoubles()
	if C_Timer and C_Timer.NewTicker then
		C_Timer.NewTicker(1, ftpTimed("Tracker/DungeonRuns timer", function()
			local run = current()
			if not run or run.left or not run.lastXP then return end
			if api.dungeonDeaths then
				local n = tonumber(api.dungeonDeaths()) or 0
				if n > (run.deaths or 0) then run.deaths = n end
			end
			run.seen = time and time() or nil -- (DungeonPlus.lua restore)
			-- 3.3.4: our own boss list (the game's journal has none here, so it said "4 of 4" for half a run)
			local n = api.dungeonBossTotal and api.dungeonBossTotal() or 0
			if n > 0 then run.bosses = n end
			run.place = api.lootHere and api.lootHere() or run.place -- (its picture on the summary and in the run log)
		end))
	end
	if api.addSlash then
		api.addSlash("runcard", "show the summary of your last dungeon run", function()
			local list = history()
			local r = list[#list]
			if r then showSummary(r) else DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99ForeverTrackerPlus|r no dungeon run yet.") end
		end)
	end
end

-- Statistics > Dungeon runs -----------------------------------------------------------------------------------------
local function perDungeon()
	local by, order = {}, {}
	for _, r in ipairs(history()) do
		local d = by[r.name]
		if not d then d = { name = r.name, n = 0, sum = 0 }; by[r.name] = d; order[#order + 1] = d end
		d.n = d.n + 1
		d.sum = d.sum + (r.dur or 0)
		if r.cleared and r.lastKill and (not d.best or r.lastKill < d.best) then d.best = r.lastKill end
	end
	table.sort(order, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.name < b.name end)
	local rows = {}
	for _, d in ipairs(order) do
		rows[#rows + 1] = { d.best and clock(d.best) or "-", d.name,
			("%d run%s, average %s"):format(d.n, d.n == 1 and "" or "s", clock(d.sum / d.n)) }
	end
	return rows
end
local function lastRuns()
	local rows, list = {}, history()
	for i = #list, math.max(1, #list - 29), -1 do
		local r = list[i]
		local when = date and date("%d %b", r.at or 0) or ""
		rows[#rows + 1] = { clock(r.dur), r.name, ("%s  %d/%d  %s%s"):format(when, r.kills, math.max(r.bosses or 0, r.kills),
			(tostring(r.char):match("^([^-]+)") or "?"), r.cleared and "  |cff44ff44cleared|r" or "") }
	end
	return rows
end
-- 3.2.6 (user): the last 15 drops of all your runs (LootHistory.lua): when, item, boss and who got it
local function lastDrops()
	local rows = {}
	for i, x in ipairs(api.lootHistory and api.lootHistory() or {}) do
		if i > 15 then break end
		local name = api.lootHistoryItem and api.lootHistoryItem(x.id) or ("Item " .. tostring(x.id))
		local who = api.lootHistoryWinner and api.lootHistoryWinner(x) or ""
		rows[#rows + 1] = { date and date("%d %b", x.at or 0) or "", name,
			("%s%s"):format(tostring(x.boss or "?"), who ~= "" and ("  " .. who) or "") }
	end
	return rows
end
api.dungeonRunRows, api.dungeonLastRunRows, api.dungeonLastDropRows = perDungeon, lastRuns, lastDrops -- (tests)

api.pageDeclarers = api.pageDeclarers or {}
api.pageDeclarers[#api.pageDeclarers + 1] = function(k)
	local db = ns.db
	if not api.statsLines then return end
	k.page("statsdungeons", "stats", "Dungeon runs")
	k.pageByKey.statsdungeons.cardTitle = "Your dungeon runs"
	k.custom("Each dungeon best time runs average", api.statsLines(perDungeon, "Finish a dungeon run: it shows here.", 40), true)
	k.heading("Last runs")
	k.custom("Last runs date bosses cleared", api.statsLines(lastRuns, "No run yet.", 30), true)
	k.buttons("Run log", { { "Open the run log", function() if api.openRunLog then api.openRunLog(false) end end, 160 } })
	k.help("every run with its loot: click one for its summary card, Shift-right-click to delete it, best times only (/ftp runs)")
	-- 3.2.6 (user): the loot history (LootHistory.lua)
	if api.lootHistory then
		k.heading("Last drops")
		k.custom("Last drops loot history item boss dungeon who got it", api.statsLines(lastDrops, "No drops yet: green or better boss drops in your runs show here.", 15), true)
		k.buttons("Loot history", { { "Open the loot history", function() if api.openLootHistory then api.openLootHistory() end end, 160 } })
		k.help("every drop of your runs, newest first: hover for the party's rolls, click with chat open to link it (/ftp loothistory)")
	end
	k.heading("Options")
	k.check("Run summary when you leave", function() return db.runSummary ~= false end,
		function(v) db.runSummary = v and true or false end)
	k.help("a card with your time, bosses, trash, deaths, gold, item value, experience, Need rolls and time outside, and a Copy for Discord line (/ftp runcard: the last one)")
	k.check("Keep a run history", function() return db.runHistory ~= false end, function(v) db.runHistory = v and true or false end)
	k.help("the last 200 runs of all your characters, for this page")
	k.buttons("Forget run history", { { "Forget run history", function() db.dungeonRuns = nil; k.refresh() end, 160 } })
	if api.lootHistoryClear then
		k.buttons("Forget loot history", { { "Forget loot history", function() api.lootHistoryClear(); k.refresh() end, 160 } })
	end
end
