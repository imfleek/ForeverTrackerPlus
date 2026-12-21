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
-- the run as one record
local function record(run)
	local last = run.kills[#run.kills]
	return {
		char = me(), name = run.name, side = run.side, at = run.epoch or (time and time()) or 0,
		dur = math.floor(((run.left or GetTime()) - run.start) + 0.5),
		lastKill = last and math.floor(last[2] + 0.5) or nil,
		kills = #run.kills, bosses = run.bosses or 0, deaths = run.deaths or 0,
		money = (GetMoney and run.moneyStart) and (GetMoney() - run.moneyStart) or 0, xp = run.xp or 0,
		cleared = run.cleared and true or nil,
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
	if r.money ~= 0 then parts[#parts + 1] = gold(r.money) end
	if r.xp > 0 then parts[#parts + 1] = ("%s xp"):format(BreakUpLargeNumbers and BreakUpLargeNumbers(r.xp) or tostring(r.xp)) end
	if r.newBest then parts[#parts + 1] = "new best!" end
	return table.concat(parts, " | ") .. " (ForeverTrackerPlus)"
end
api.runDiscordText = discordText

-- the summary card -----------------------------------------------------------------------------------------------
local card
local function build()
	local kit = api.themeKit
	if not kit then return nil end
	local C = kit.C
	local f = CreateFrame("Frame", "ForeverTrackerPlusRunSummary", UIParent)
	f:SetSize(360, 360)
	f:SetPoint("TOP", 0, -140)
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:EnableMouse(true)
	f:SetMovable(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	if type(UISpecialFrames) == "table" then tinsert(UISpecialFrames, "ForeverTrackerPlusRunSummary") end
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
	local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -3, -3)
	f.rows = {}
	for i = 1, 10 do
		local l = kit.text(f, "GameFontHighlight", 1.05, C.label)
		l:SetPoint("TOPLEFT", 22, -42 - (i - 1) * 22)
		l:SetJustifyH("LEFT")
		local v = kit.text(f, "GameFontHighlight", 1.05, C.value)
		v:SetPoint("TOPRIGHT", -22, -42 - (i - 1) * 22)
		v:SetJustifyH("RIGHT")
		f.rows[i] = { l, v }
	end
	-- the run's drops (LootHistory.lua): an icon each, hover for where it dropped, the rolls and who got it
	f.lootLabel = kit.text(f, "GameFontHighlight", 1.05, C.label)
	f.lootLabel:SetPoint("TOPLEFT", 22, -42 - 10 * 22 - 6)
	f.lootLabel:SetText("Loot")
	f.lootNone = kit.text(f, "GameFontHighlight", 1.05, C.value)
	f.lootNone:SetPoint("TOPRIGHT", -22, -42 - 10 * 22 - 6)
	f.loot = {}
	for i = 1, 10 do
		local b = CreateFrame("Button", nil, f)
		b:SetSize(24, 24)
		b:SetPoint("TOPLEFT", 74 + (i - 1) * 26, -42 - 10 * 22 - 2)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetAllPoints()
		b.got = b:CreateTexture(nil, "OVERLAY")
		b.got:SetPoint("TOPLEFT", -1, 1)
		b.got:SetPoint("BOTTOMRIGHT", 1, -1)
		b.got:SetColorTexture(0.37, 0.82, 0.41, 0.35)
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
		f.loot[i] = b
	end
	f.copy = kit.makeButton(f, "Copy for Discord", 150, function()
		if f.record and api.showCopyURL then api.showCopyURL(discordText(f.record), "Copy for Discord (Ctrl+C)") end
	end)
	f.copy:SetPoint("BOTTOMLEFT", 20, 14)
	-- 3.2.6: the run log (RunLog.lua)
	f.all = kit.makeButton(f, "All runs", 70, function() if api.openRunLog then api.openRunLog() end end)
	f.all:SetPoint("LEFT", f.copy, "RIGHT", 6, 0)
	f.ok = kit.makeButton(f, "Close", 90, function() f:Hide() end)
	f.ok:SetPoint("BOTTOMRIGHT", -20, 14)
	close:SetScript("OnClick", function() f:Hide() end)
	f:Hide()
	card = f
	return f
end

local function showSummary(r)
	if not card and not build() then return end
	card.record = r
	card.title:SetText(("%s  %s"):format(r.name, r.cleared and "|cff44ff44cleared|r" or "run"))
	local away = (r.outside or 0) + (r.corpse or 0)
	local rows = {
		{ "Time", clock(r.dur) .. (r.cleared and r.lastKill and ("  (last boss %s)"):format(clock(r.lastKill)) or "") },
		{ "Bosses", ("%d of %d"):format(r.kills, math.max(r.bosses, r.kills)) },
		{ "Trash killed", tostring(r.trash or 0) },
		{ "Deaths", tostring(r.deaths) },
		{ "Gold", gold(r.looted or r.money) },
		{ "Item value", gold(r.itemValue or 0) .. (r.ahValue and ("  |cff9d9d9d(auction %s)|r"):format(gold(r.ahValue)) or "") },
		{ "Experience", BreakUpLargeNumbers and BreakUpLargeNumbers(r.xp) or tostring(r.xp) },
		{ "Need rolls", (r.needs or 0) > 0 and ("%d won of %d"):format(r.needWon or 0, r.needs) or "none" },
		{ "Time outside", away > 0 and (clock(r.outside or 0) .. ((r.corpse or 0) > 0 and ("  (corpse runs %s)"):format(clock(r.corpse)) or ""))
			or "none" },
		{ r.newBest and "|cffffd100New best time|r" or "Best time", r.best and clock(r.best) or "-" },
	}
	for i, row in ipairs(card.rows) do
		row[1]:SetText(rows[i][1]); row[2]:SetText(rows[i][2])
	end
	-- the run's drops
	local drops = api.lootHistoryForRun and api.lootHistoryForRun(r) or {}
	for i, b in ipairs(card.loot) do
		local x = drops[i]
		b.x = x
		if x then
			local _, _, _, icon = api.lootHistoryItem(x.id)
			icon = icon or "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Question"
			if api.softIcon then api.softIcon(b.icon, icon) else b.icon:SetTexture(icon) end
			b.got:SetShown(x.mine and true or false)
			b:Show()
		else
			b:Hide()
		end
	end
	card.lootNone:SetText(#drops == 0 and "none" or #drops > #card.loot and ("+%d"):format(#drops - #card.loot) or "")
	-- 3.2 (user): gold and experience count up from the numbers the card showed last time (Animations.lua)
	local db = ns.db
	local last = db and type(db.runSummaryLast) == "table" and db.runSummaryLast or {}
	if api.animCountFrom then
		api.animCountFrom(card.rows[5][2], last.money or 0, r.looted or r.money, gold)
		api.animCountFrom(card.rows[7][2], last.xp or 0, r.xp, function(v)
			return BreakUpLargeNumbers and BreakUpLargeNumbers(v) or tostring(v)
		end)
	end
	if db then db.runSummaryLast = { money = r.looted or r.money, xp = r.xp } end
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

-- DungeonPlus.lua calls these -------------------------------------------------------------------------------------
function api.dungeonRunStarted(run)
	run.moneyStart = GetMoney and GetMoney() or 0
	run.money = tonumber(run.money) or 0
	run.xp, run.deaths, run.bosses = 0, 0, 0
	run.epoch = time and time() or 0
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
