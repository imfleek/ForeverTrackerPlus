-- ForeverTrackerPlus: our own tracker (OWN_TRACKER_PLAN.md). Since 3.2 the only tracker: the old one (Blizzard's
-- tracker in our scroll window) was removed (user: "Delete the old tracker's code").
--
-- Why: moving, sizing and writing fields on Blizzard's ObjectiveTrackerFrame tainted Blizzard's own layout in
-- battlegrounds ("GetAuraDataByIndex(): Auras cannot be accessed when secret while tainted"). Here we draw our own list
-- in our own frame and only READ quest data. Blizzard's tracker stays shown at opacity 0 with its mouse off (never
-- Hide: see "Blizzard's tracker" below). Nothing else of ours moves, sizes or hooks Blizzard's tracker.
--
-- LAYOUT (phase 2), inside frame.inner (scaled by db.scale):
--   main header    "All Objectives" with Blizzard's header art (Look.lua api.ownMirror) and a collapse button
--   quests header  "Quests", the quest log count (db.questCount), a collapse button; db.questsPadY below it
--   scroll         the quest list (Data.lua api.ownBuild); mouse wheel (db.step), scrollbar (db.scrollbar, width,
--                  mouseover only, on the left when the right side is off screen), background (db.background)
--   3.3.4 (the picked concept art, Trail.lua): the nearest quest is a card with a bar for each goal (drawCard); a
--                  finished quest's line names who takes it in
-- Settings: db.pos, db.height, db.scale, db.widthExtra, db.layer, the opacities and the combat and raid fades (Core's
-- api.trackerAlpha, db.questAlpha), db.spacing, db.zoneHeaderPadY, db.zoneHeaderY, fonts (Look.lua). A setting
-- changed in the settings window reaches us through Core's api setters (hooked below).
--
-- RULE (tests/own_tracker_rules_test.lua): on Blizzard's tracker, its modules, blocks and headers this file calls
-- only SetAlpha, EnableMouse(false), hooksecurefunc and reads. No Hide, Show, SetPoint, SetSize, SetScale, SetParent,
-- field writes, Update or MarkDirty.
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ftpTimedCall = (type((select(2, ...))) == "table" and (select(2, ...)).timedCall) or function(_, f, ...) return f(...) end
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api
local blizz = _G.ObjectiveTrackerFrame
local T = api.trail -- nil only in tests that load this file alone: the plain rows then

local db
local frame, inner, mainHeader, questsHeader, scroll, child, handle, bar, thumb, background
local guideHost, guideH = nil, 0 -- phase 4: the RestedXP guide section's slot, under the main header (Objectives/tracker/Tracker.lua)
local cardHost, cardH = nil, 0 -- phase 4b: the dungeon card's slot, above the guide (Dungeon.lua)
local repHeader -- the "Reputation" header over the tracked reputation bar in that slot (user)
local GUIDE_GAP, QUESTS_MIN = 4, 80
-- CONSTRAINT: the guide's rows carry secure buttons (the circles), so our frame and the guide's slot are protected
-- in combat while the guide shows: no move, size or hide of them then; it waits for the fight to end.
local pendingLayout = false -- a layout that waited for the end of combat
local function lockedNow() return InCombatLockdown and InCombatLockdown() and frame and frame:IsProtected() end
local rows = {} -- pooled FontStrings
local marks = {} -- pooled left-column markers: { icon = Texture, text = FontString }
local MARK_W, SUPER_W = 20, 10 -- the marker column left of the titles, and the focus arrow left of it
local dirty = false
local PAD, ROW_GAP, OBJ_INDENT = 6, 2, 10
-- the quest list reaches this far left of the header bars (user: room for titles and their icons moved left); the
-- list's x 0 is there, so every x below adds it
local LEFT_ROOM = 40
local HEADER_H, QUESTS_H = 26, 24

function api.ownTrackerFrame() return frame end
local function clamp(v, lo, hi, d) v = tonumber(v) or d; return math.min(math.max(v, lo), hi) end

---------------------------------------------------------------------------------------------------------------------
-- Blizzard's tracker: opacity 0 and click-through, never hidden.
-- CONSTRAINT (user: the secret-aura error came back with Hide): Hide() from our code runs Blizzard's hide handlers,
-- which mark the tracker's container for a new layout under our taint; that layout reaches the scenario module and
-- the secret aura read is blocked. EllesmereUI's notes (its Forever custom tracker) found the same and use alpha plus
-- mouse off. So: SetAlpha(0), kept at 0 by a post-hook (Edit Mode and managed frames set it back), and the mouse
-- off on the named click parts of each block (EnableMouse runs no script and writes no Lua field). The scenario and
-- UI widget sections share the game's widget pool with tooltips: only their fixed blocks, never pooled widgets.
local muted = false
local mouseOff = setmetatable({}, { __mode = "k" }) -- frames we switched off (never switched back: a reload is needed)
local laterOff = {} -- protected frames met in combat: switched off after it
local function noMouse(f)
	if type(f) ~= "table" or not f.EnableMouse or not f.IsMouseEnabled or mouseOff[f] then return end
	if not f:IsMouseEnabled() then return end
	if InCombatLockdown() and f.IsProtected and f:IsProtected() then laterOff[#laterOff + 1] = f return end
	mouseOff[f] = true
	f:EnableMouse(false)
end
local function blockNoMouse(block)
	if type(block) ~= "table" then return end
	noMouse(block)
	noMouse(block.HeaderButton)
	noMouse(block.ItemButton)
	noMouse(block.poiButton)
	if type(block.usedLines) == "table" then
		for _, line in pairs(block.usedLines) do noMouse(line) end
	end
	if type(block.addedRegions) == "table" then
		for region in pairs(block.addedRegions) do
			noMouse(region)
			if type(region) == "table" then noMouse(region.Bar) end
		end
	end
end
local MODULES = { "ScenarioObjectiveTracker", "UIWidgetObjectiveTracker", "CampaignQuestObjectiveTracker",
	"QuestObjectiveTracker", "AdventureObjectiveTracker", "AchievementObjectiveTracker",
	"MonthlyActivitiesObjectiveTracker", "ProfessionsRecipeTracker", "BonusObjectiveTracker",
	"WorldQuestObjectiveTracker", "InitiativeTasksObjectiveTracker" }
local function sharesWidgets(module)
	return module == _G.ScenarioObjectiveTracker or module == _G.UIWidgetObjectiveTracker
end
local function eachModule(fn)
	local seen = {}
	local list = blizz and (blizz.modules or blizz.MODULES)
	for _, m in ipairs(type(list) == "table" and list or {}) do
		if type(m) == "table" and not seen[m] then seen[m] = true; fn(m) end
	end
	for _, name in ipairs(MODULES) do
		local m = _G[name]
		if type(m) == "table" and not seen[m] then seen[m] = true; fn(m) end
	end
end
-- Phase 5 starts with a check in game (plan): which of Blizzard's sections Forever's tracker has, and which hold
-- something now. Reads only (fields and Get/Is calls), nothing is changed on Blizzard's tracker.
local function moduleName(m)
	for _, name in ipairs(MODULES) do if _G[name] == m then return name end end
	local ok, n = pcall(m.GetName, m)
	return ok and n or tostring(m)
end
local function blockCount(m)
	local n = 0
	if type(m.usedBlocks) == "table" then
		for _, byTemplate in pairs(m.usedBlocks) do
			if type(byTemplate) == "table" then for _ in pairs(byTemplate) do n = n + 1 end end
		end
	end
	return n
end
function api.ownSectionsReport(say)
	local n = 0
	eachModule(function(m)
		n = n + 1
		local okS, shown = pcall(m.IsShown, m)
		local okH, h = pcall(m.GetHeight, m)
		local header = m.Header and m.Header.Text
		local okT, title = header and pcall(header.GetText, header)
		say(("%s: title %s; blocks %d; has contents %s; shown %s; height %d"):format(moduleName(m),
			okT and tostring(title) or "-", blockCount(m), tostring(m.hasContents),
			okS and tostring(shown) or "?", okH and math.floor(tonumber(h) or 0) or 0))
	end)
	if n == 0 then say("no Blizzard tracker sections found") end
	for _, name in ipairs(MODULES) do
		if _G[name] == nil then say(name .. ": not in this client") end
	end
end
if api.addSlash then
	api.addSlash("sections", "list Blizzard's tracker sections in this client and what they hold now",
		function(_, say) api.ownSectionsReport(say) end)
end
local addHooked = setmetatable({}, { __mode = "k" })
local function moduleNoMouse(m)
	if m.Header then noMouse(m.Header.MinimizeButton) end
	if sharesWidgets(m) then
		if m == _G.ScenarioObjectiveTracker then
			blockNoMouse(m.ObjectivesBlock)
			if m.StageBlock then noMouse(m.StageBlock); noMouse(m.StageBlock.findGroupButton) end
			noMouse(m.ProvingGroundsBlock)
			if m.MawBuffsBlock then noMouse(m.MawBuffsBlock.Container) end
		end
		return
	end
	if type(m.usedBlocks) == "table" then
		for _, byTemplate in pairs(m.usedBlocks) do
			if type(byTemplate) == "table" then
				for _, block in pairs(byTemplate) do blockNoMouse(block) end
			end
		end
	end
	if not addHooked[m] and type(m.AddBlock) == "function" then
		addHooked[m] = true
		hooksecurefunc(m, "AddBlock", function(_, block) if muted then blockNoMouse(block) end end)
	end
end
local function sweep()
	if not muted then return end
	if blizz and blizz.Header then noMouse(blizz.Header.MinimizeButton); noMouse(blizz.Header.FilterButton) end
	eachModule(moduleNoMouse)
end
api.ownMouseOffCount = function() local n = 0 for _ in pairs(mouseOff) do n = n + 1 end return n end -- for tests
local sweepQueued = false
local function sweepSoon()
	if sweepQueued then return end
	sweepQueued = true
	C_Timer.After(0, function() sweepQueued = false; sweep() end)
end
local regen = CreateFrame("Frame")
regen:SetScript("OnEvent", ftpTimed("Tracker/Own/Frame", function()
	local list = laterOff
	laterOff = {}
	for _, f in ipairs(list) do noMouse(f) end
	sweep()
end))
-- 3.3.14 (user: "Fix them all"; "Auras cannot be accessed when secret while tainted by 'ForeverTrackerPlus'"): the game
-- sends QUEST_WATCH_LIST_CHANGED at once, inside AddQuestWatch and RemoveQuestWatch. Its hidden tracker then marked itself
-- for a redraw in our name, and a redraw in our name may not read auras in a fight. So its sections do not hear this
-- event while we change the list (they are hidden, and QUEST_LOG_UPDATE still refreshes them). Only event calls on them.
local WATCH_EVENT = "QUEST_WATCH_LIST_CHANGED"
function api.quietWatch(fn, ...)
	if not muted then return fn(...) end
	local off = {}
	eachModule(function(m)
		if m.IsEventRegistered and m.UnregisterEvent and m:IsEventRegistered(WATCH_EVENT) then
			m:UnregisterEvent(WATCH_EVENT)
			off[#off + 1] = m
		end
	end)
	local ok, r = pcall(fn, ...)
	for _, m in ipairs(off) do m:RegisterEvent(WATCH_EVENT) end
	if not ok then error(r, 0) end
	return r
end
local function startHiding()
	if muted or not blizz then return end
	muted = true
	blizz:SetAlpha(0)
	hooksecurefunc(blizz, "SetAlpha", function(self, a) if muted and a ~= 0 then self:SetAlpha(0) end end)
	sweep()
	-- blocks Blizzard hands out later: the AddBlock hooks, and a sweep after each of its updates (next frame)
	if ObjectiveTrackerContainerMixin and ObjectiveTrackerContainerMixin.Update then
		hooksecurefunc(ObjectiveTrackerContainerMixin, "Update", function(container)
			if container == blizz then sweepSoon() end
		end)
	end
	pcall(regen.RegisterEvent, regen, "PLAYER_REGEN_ENABLED")
end

---------------------------------------------------------------------------------------------------------------------
-- Sizes and look values
local function width()
	local w = blizz and blizz:GetWidth() or 0
	if not w or w < 50 then w = 260 end
	return math.max(w, 150) + (tonumber(db.widthExtra) or 0)
end
local function barWidth() return clamp(db.scrollbarWidth, 2, 30, 10) end
-- the gap between two quests: Blizzard's own (read) changed by "Space between quests" (db.spacing), as Extras did
local function questGap()
	local module = _G.QuestObjectiveTracker
	local base = module and tonumber(module.fromBlockOffsetY) or -10
	return math.max(base * -1 + (tonumber(db.spacing) or 0), 0)
end
api.ownQuestGap = function() return questGap() end -- for tests
local function zoneColor()
	-- 3.2.6: gold by default (the beautified concepts); a colour the user picked stays
	local c = type(db.zoneHeaderColor) == "table" and db.zoneHeaderColor or { 0.94, 0.75, 0.38 }
	return c[1] or 0.94, c[2] or 0.75, c[3] or 0.38, tonumber(c[4]) or 1
end
local function questAlpha() return clamp(db.questAlpha, 0.1, 1, 1) end
local function frameAlpha() return api.trackerAlpha and api.trackerAlpha() or 1 end

-- the classifier's marker (Extras.lua): a string ("[+3]") or an icon { atlas, file, scale } -> inline text (used for
-- tests and text markers; the list draws icons as textures in their own column, user: "they shouldn't push quest
-- titles over to be misaligned with others")
local function markerText(m)
	if type(m) == "string" then return m ~= "" and m or nil end
	if type(m) ~= "table" then return nil end
	local size = math.floor(14 * (tonumber(m.scale) or 1) + 0.5)
	if m.atlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(m.atlas) then
		return ("|A:%s:%d:%d|a"):format(m.atlas, size, size)
	end
	if m.file then return ("|T%s:%d:%d|t"):format(m.file, size, size) end
	return nil
end
api.ownMarkerText = markerText -- for tests

-- the quest log count on the Quests header, coloured by how full the log is (as MoreQuests' count)
local function countColor(count, max)
	if count >= max then return 1, 0.2, 0.2 end
	if count >= math.floor(max * 37 / 40 + 0.5) then return 1, 0.55, 0.1 end
	if count >= math.floor(max * 27 / 40 + 0.5) then return 1, 0.9, 0.2 end
	return 0.45, 0.95, 0.45
end
local function updateCount()
	local text = questsHeader and questsHeader.count
	if not text then return end
	local ok, _, quests = pcall(C_QuestLog.GetNumQuestLogEntries)
	local max = C_QuestLog.GetMaxNumQuestsCanAccept and C_QuestLog.GetMaxNumQuestsCanAccept() or 40
	if db.questCount == false or not ok or type(quests) ~= "number" or type(max) ~= "number" or max <= 0
		or (issecretvalue and issecretvalue(quests)) then
		text:SetText("")
		return
	end
	local file, size, flags = api.ownFontSpec("header")
	local own = tonumber(db.questCountSize) or 0
	pcall(text.SetFont, text, file, own > 0 and own or size, flags)
	text:SetText(("%d/%d"):format(quests, max))
	local saved = type(db.questCountColor) == "table" and db.questCountColor or nil
	local alpha = saved and saved[4] or 1
	if db.questCountCustom and saved then text:SetTextColor(saved[1], saved[2], saved[3], alpha)
	else local r, g, b = countColor(quests, max); text:SetTextColor(r, g, b, alpha) end
	if api.animCount then api.animCount(text, quests, max) end
end

-- 3.3.4: a small text at the right of a section's header ("4 of 5", "6,240 / 9,000"); key: the header's collapse setting
local headers = {} -- collapse setting -> our header
function api.ownHeaderNote(key, text)
	local h = headers[key]
	if not h or not h.count or h == questsHeader then return end
	h.count:SetFontObject(api.ownFont("line"))
	h.count:SetText(type(text) == "string" and text or "")
	h.count:SetTextColor(0.86, 0.83, 0.77)
end
-- the gold line of a header starts after its name and the small buttons behind it (the gold bag, the layer button)
local function placeHeaderLine(h)
	if not (h and h.line) then return end
	local x = 8
	if h == questsHeader then
		local bag, layer = api.goldBagFrame and api.goldBagFrame(), rawget(_G, "ForeverTrackerPlusLayerSwap")
		for _, b in ipairs({ bag or false, layer or false }) do
			if b and b:IsShown() then x = x + (b:GetWidth() or 0) + 5 end
		end
	end
	if h.lineX == x then return end
	h.lineX = x
	h.line:ClearAllPoints()
	h.line:SetPoint("LEFT", h.text, "RIGHT", x, 0)
	h.line:SetPoint("RIGHT", h.count, "LEFT", -8, 0)
end

---------------------------------------------------------------------------------------------------------------------
-- Drawing the list
-- a title's extras live on the list, not on the row: icons, the check and the distance hide with the row (user: icons,
-- checks and distances stayed on screen with the quests collapsed)
local function clearExtras(fs)
	if api.hideTitleIcons then api.hideTitleIcons(fs) end
	if api.hideQuestDistance then api.hideQuestDistance(fs) end
	if fs.qtsCheck then fs.qtsCheck:Hide() end
	local hair = rawget(fs, "qtsHair")
	if hair then hair:Hide() end
	fs.qtsReserve, fs.qtsRing, fs.ftpTagRoom, fs.ftpTagLine = nil, nil, nil, nil
end
local function row(i)
	local fs = rows[i]
	if not fs then
		fs = child:CreateFontString(nil, "OVERLAY", "ForeverTrackerPlusFirstFont")
		fs:SetJustifyH("LEFT")
		rows[i] = fs
	end
	fs:SetWordWrap(db.wordWrap ~= false)
	fs:SetJustifyH("LEFT")
	fs:ClearAllPoints()
	-- pooled: a row was a title before (icons, check, distance) or an objective (none of those)
	clearExtras(fs)
	fs:SetAlpha(1) -- an animation (Animations.lua) may have faded this row for another quest
	fs:Show()
	return fs
end

-- 3.2.6: timed quests (Data.lua q.timer): a "Time left" line under the objectives, as on Blizzard's tracker. A ticker
-- (once a second, only while a timed quest shows) writes the time and its colour into those lines; no layout.
local timers, timerUsed, timerTick = {}, 0, nil
local function clockText(sec)
	sec = math.max(math.floor(sec + 0.5), 0)
	if sec >= 3600 then return ("%d:%02d:%02d"):format(math.floor(sec / 3600), math.floor((sec % 3600) / 60), sec % 60) end
	return ("%d:%02d"):format(math.floor(sec / 60), sec % 60)
end
local function timerColour(left)
	if left < 20 then return 1, 0.2, 0.2 elseif left < 60 then return 1, 0.82, 0 end
	return 1, 1, 1
end
local function drawTimers()
	local now = GetTime()
	for i = 1, timerUsed do
		local t = timers[i]
		local left = t.ends - now
		local txt = (T and "" or "- ") .. (TIME_REMAINING or "Time left:") .. " " .. clockText(left)
		if t.fs:GetText() ~= txt then t.fs:SetText(txt) end
		t.fs:SetTextColor(timerColour(left))
		-- (user: yes to an animation) the last 20 seconds pulse red (Animations.lua animTimerPulse, "questtimer")
		if api.animTimerPulse then api.animTimerPulse(t.fs, left > 0 and left < 20) end
	end
end
api.ownTimersForTests = function() return timers, timerUsed, drawTimers end
local pulsing = {} -- the lines that may pulse: stopped when a pooled row is no longer a time line
local function timersDone()
	for i = timerUsed + 1, #timers do timers[i].fs = nil end
	local now = {}
	for i = 1, timerUsed do now[timers[i].fs] = true end
	for fs in pairs(pulsing) do
		if not now[fs] then pulsing[fs] = nil; if api.animTimerPulse then api.animTimerPulse(fs, false) end end
	end
	for fs in pairs(now) do pulsing[fs] = true end
	if timerUsed > 0 then drawTimers() end
	if timerUsed > 0 and not timerTick and C_Timer and C_Timer.NewTicker then
		timerTick = C_Timer.NewTicker(1, ftpTimed("Tracker/Own/Frame timer", drawTimers))
	elseif timerUsed == 0 and timerTick then
		timerTick:Cancel()
		timerTick = nil
	end
end

-- progress bars on objectives (Extras.lua's bar, as on Blizzard's quests and More quests)
local bars, barUsed = {}, 0
local BAR_GAP = 6
local function progressBar()
	barUsed = barUsed + 1
	local b = bars[barUsed]
	if not b then
		b = api.newProgressBar(child)
		bars[barUsed] = b
	end
	return b
end
api.ownBarsForTests = function() return bars, barUsed end
-- 3.3.4: the thin bars of the look: gold, green when done (or blue: Quest list > "Blue bars")
local goalBars, goalUsed = {}, 0
local GOAL_H, BLUE = 3, { 0.3, 0.6, 1 }
local function goalBar(q, index, have, need, w, countFs)
	goalUsed = goalUsed + 1
	local b = goalBars[goalUsed]
	if not b then b = T.bar(child, GOAL_H); goalBars[goalUsed] = b end
	b:ClearAllPoints()
	b:SetSize(math.max(w, 1), GOAL_H)
	b:Set(have / need, db.progressBarBlue and BLUE or have >= need and T.C.good or T.C.big)
	b.text = countFs -- (its count bounces when the bar grows)
	b:Show()
	if api.animBar then api.animBar(q.id, index, b, have, need) end
	return b
end
api.ownGoalBarsForTests = function() return goalBars, goalUsed end

-- the room the title icons take left of a title (Extras.lua placeTitleIcons: 2 px gap, icons 3 px apart)
local function iconsWidth(n)
	if n <= 0 then return 0 end
	local size = math.floor(14 * (tonumber(db.iconScale) or 1) + 0.5)
	return 2 + n * size + (n - 1) * 3
end

local updateScrollbar, layoutBackground -- below
local listLeft = 0 -- how far the drawn list reaches left of the headers (rebuild), for the background
-- phase 5 (user: "Yes, start"): our zone headers by zone name, for the tags on them (Rares.lua's rare, Chains.lua's
-- "Explored 7/12"); ZoneSort.lua api.zoneLabelFor asks here with our own tracker
local zoneLabels = {}
function api.ownZoneLabelFor(zone)
	local fs = type(zone) == "string" and zoneLabels[zone]
	if fs and fs:IsShown() then return fs end
end
local markDirty, styleButton, makeHeader -- below
-- 3.2.2 (performance, user: a stutter every ~30 s while moving): the zone groups and quest order as one string, so the
-- 15 s move check (moveCheck) lays the list out again only when the distance sort really changed it
local lastOrder
local function orderKey(data)
	local parts = {}
	for _, g in ipairs(data.groups or {}) do
		parts[#parts + 1] = tostring(g.zone) .. (g.folded and "-" or "+")
		for _, q in ipairs(g.quests or {}) do parts[#parts + 1] = tostring(q.id) .. (q.nearest and "*" or "") end
	end
	return table.concat(parts, ",")
end
api.ownOrderKey = orderKey -- for tests
-- 3.2.2 (user's stutter report: 53-74 ms stutters on QUEST_LOG_UPDATE): that event comes many times a minute,
-- most often with nothing new in it. For it (and the other quest-log events) the list's facts are read first; when
-- they are the same as at the last layout, the layout (the costly part) is skipped. Any other cause (settings, zone,
-- super-tracking, an animation) lays out in full; a full layout also runs at least every FULL_EVERY seconds.
local FULL_EVERY = 10
local needFull, lastSig, lastFull = true, false, -math.huge
local function sigOf(data)
	local out, seen = {}, {}
	local function walk(v, depth)
		local t = type(v)
		if t == "table" then
			if seen[v] or depth > 5 then out[#out + 1] = "~" return end
			seen[v] = true
			out[#out + 1] = "{"
			for k, x in pairs(v) do
				out[#out + 1] = tostring(k)
				out[#out + 1] = "="
				walk(x, depth + 1)
			end
			out[#out + 1] = "}"
		elseif t == "string" or t == "number" or t == "boolean" then
			out[#out + 1] = tostring(v)
			out[#out + 1] = ";"
		end
	end
	walk(data, 0)
	return table.concat(out)
end
api.ownSigOf = sigOf -- (tests)
---------------------------------------------------------------------------------------------------------------------
-- 3.3.4 (the picked concept art): the card of the nearest quest, and what the zone headers and finished quests say
local READY = QUEST_WATCH_QUEST_READY or "Ready for turn-in"
local FOLD_W = 20 -- the room of a folded zone's round "+"
local CARD_PAD, ITEM_ROOM = 9, 28
local TEX = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\"
-- the quests that may have the card, and the one that has it: nearCheck asks whether another one is nearer now
local openQuests, nearestShown = {}, nil
local function noteOpen(data)
	openQuests, nearestShown = {}, nil
	for _, g in ipairs(data.groups or {}) do
		if not g.folded then
			for _, q in ipairs(g.quests or {}) do
				openQuests[q.id] = true
				if q.nearest then nearestShown = q.id end
			end
		end
	end
end
-- who takes a finished quest in and where (Questie.lua); the zone only when it is not the group's own
local function turnInText(q, g)
	if not api.turnInPlace then return nil end
	local ok, who, where = pcall(api.turnInPlace, q.id)
	if not ok or not who then return nil end
	if g and where == g.zone then where = nil end
	return who, where
end
local ruler
local function widthOf(text, file, size, flags)
	if not ruler then ruler = child:CreateFontString(nil, "OVERLAY", "ForeverTrackerPlusFirstFont"); ruler:Hide() end
	ruler:SetWordWrap(false)
	ruler:SetWidth(0)
	if file then ruler:SetFont(file, size, flags) end
	ruler:SetText(text)
	return tonumber(ruler:GetStringWidth()) or 0
end

-- The tags on a zone's header are "Explored 7/12" (Chains.lua, right after its text; as wide as api.zoneTagRoom says) and
-- the rare nearby (Rares.lua, at the right end). They never lie over each other: when both do not fit, the rare goes on a
-- line of its own under the header. Answers that line's height (0: not needed) and leaves on the header what they read.
local explored, exploredAt
local function exploredWidth(zone, file, size, flags)
	if db.zoneExplored == false or not api.zoneExploration then return 0 end
	local now = GetTime and GetTime() or 0
	if not explored or now - exploredAt > 3 then
		local ok, d, t, _, _, _, name = pcall(api.zoneExploration)
		explored, exploredAt = ok and d and t and { d = d, t = t, zone = name } or {}, now
	end
	if not explored.d then return 0 end
	local real = GetRealZoneText and GetRealZoneText()
	-- (the tag goes on the zone the game names, else on the one you stand in: Chains.lua refreshTag)
	local on = explored.zone and zoneLabels[explored.zone] and explored.zone or real
	if zone ~= on then return 0 end
	local text, px = ("Explored %d/%d"):format(explored.d, explored.t), math.max((size or 12) - 1, 8)
	return math.max(widthOf(text, file, px, flags), #text * px * 0.55 + 1) -- (Chains.lua counts 0.55 a letter)
end
local function layoutZoneTags(fs, g, room, file, size, flags)
	local left = math.max(room - (tonumber(fs:GetStringWidth()) or 0) - 8, 0)
	local ex = exploredWidth(g.zone, file, size, flags)
	local rare = api.rareTagWidth and api.rareTagWidth(g.zone, file, size, flags) or 0
	local below = rare > 0 and rare + (ex > 0 and ex + 8 or 0) > left
	fs.ftpFoldW, fs.ftpRareBelow = g.folded and FOLD_W or nil, below or nil
	fs.ftpRareRoom = below and room or math.max(left - (ex > 0 and ex + 8 or 0), 0)
	fs.ftpTagRoom = math.max(left - (rare > 0 and not below and rare + 8 or 0), 0)
	return below and math.ceil((tonumber(size) or 12) + 3) or 0
end
-- (Chains.lua) the free width right of a zone header's text for "Explored 7/12"; 0: none, nil: not a header of ours
function api.zoneTagRoom(label)
	local room = type(label) == "table" and rawget(label, "ftpTagRoom")
	return type(room) == "number" and room or nil
end

local card
local function hideCard() if card then card:Hide() end end
local function cardFrame()
	if card then return card end
	card = CreateFrame("Frame", nil, child)
	local setBack = T.card(card)
	local setEdge, edges = T.card(card)
	for _, t in ipairs(edges) do t:SetTexture(TEX .. "TrailEdge"); t:SetDrawLayer("BACKGROUND", -7) end
	card.glow = card:CreateTexture(nil, "BACKGROUND", nil, -5)
	card.glow:SetTexture(TEX .. "TrailGlow")
	card.glow:SetVertexColor(1, 0.616, 0.27, 0.8)
	card.check = card:CreateTexture(nil, "ARTWORK")
	card.check:SetTexture(TEX .. "TrailCheck", "CLAMP", "CLAMP", "TRILINEAR")
	card.glow:SetPoint("CENTER", card.check, "CENTER")
	card.rule = card:CreateTexture(nil, "ARTWORK")
	card.rule:SetColorTexture(0.24, 0.25, 0.27, 1)
	card.rule:SetHeight(1)
	-- behind the texts and hover buttons, hung on the title (so it moves with it); x, y: from the title's corner
	function card:Place(fs, x, y, w, h, done)
		self:SetFrameLevel(math.max((child:GetFrameLevel() or 1) - 1, 0))
		self:ClearAllPoints()
		self:SetPoint("TOPLEFT", fs, "TOPLEFT", x, y)
		self:SetSize(w, h)
		setBack(w, h)
		setEdge(w, h)
		local c = done and T.C.done or { 0.54, 0.42, 0.18 }
		for _, t in ipairs(edges) do t:SetVertexColor(c[1], c[2], c[3], 1) end
		self:Show()
	end
	return card
end
api.ownCardForTests = function() return card end

-- the goals of the card: the name at the left, the count at the right and a bar for each: under them, or between them
-- when the card is wide
local function drawGoals(ctx, q, x, right, title, firstLine)
	local lineFont = api.ownFont("line")
	local file, size, flags = api.ownFontSpec("line")
	local room, goals, wide = right - x, {}, true
	local nameW, countW = 0, 0
	for i, o in ipairs(q.objectives) do
		local name, have, need
		if api.progressParts then name, have, need = api.progressParts(o.text) end
		goals[i] = { name = name, have = have, need = need }
		if name then
			nameW = math.max(nameW, widthOf(name, file, size, flags))
			countW = math.max(countW, widthOf(have .. "/" .. need, file, size, flags))
		end
	end
	wide = db.progressBars ~= false and room >= 230 and nameW + countW + 24 <= room * 0.65
	for i, o in ipairs(q.objectives) do
		local p = goals[i]
		local r, g, b = 0.86, 0.83, 0.77
		if o.done then r, g, b = 0.45, 0.95, 0.45 end
		local top = ctx.y()
		local fs
		if not p.name then
			fs = ctx.line(lineFont, x, o.text, r, g, b, nil, ctx.listW - right)
		else
			fs = ctx.line(lineFont, x, p.name, r, g, b, nil, ctx.listW - right + countW + 8)
			local count = ctx.text(lineFont, p.have .. "/" .. p.need)
			count:SetPoint("TOPRIGHT", fs, "TOPLEFT", right - x, 0)
			if o.done then count:SetTextColor(r, g, b, 1) else count:SetTextColor(0.95, 0.9, 0.78, 1) end
			if db.progressBars ~= false then
				if wide then
					local at = nameW + 12
					goalBar(q, i, p.have, p.need, room - at - countW - 12, count):SetPoint("LEFT", fs, "TOPLEFT", at, -(tonumber(size) or 12) / 2)
				else
					goalBar(q, i, p.have, p.need, room, count):SetPoint("TOPLEFT", fs, "BOTTOMLEFT", 0, -2)
					ctx.y(ctx.y() + GOAL_H + 3)
				end
				fs.qtsHasBar = true
			end
		end
		if not p.name or db.progressBars == false then fs.qtsHasBar = nil end
		firstLine(fs)
		if api.animLine then api.animLine(q, i, o.done, fs, o.text) end
		if api.ownClicker then
			-- (the count and the bar belong to the line: the button reaches to the right end)
			local b2 = api.ownClicker(child, fs, q.id, title, o.text)
			if b2 and p.name then
				b2:ClearAllPoints()
				b2:SetPoint("TOPLEFT", fs, "TOPLEFT")
				b2:SetSize(room, math.max(ctx.y() - top - ROW_GAP, 1))
			end
		end
	end
end

local function drawCard(ctx, q, g)
	local C = T.C
	local f = cardFrame()
	local titleFont, lineFont = api.ownFont("title"), api.ownFont("line")
	local _, tSize = api.ownFontSpec("title")
	local _, lSize = api.ownFontSpec("line")
	tSize, lSize = tonumber(tSize) or 12, tonumber(lSize) or 12
	local title = q.level and ("[%d] %s"):format(q.level, q.title) or q.title
	local x, w = LEFT_ROOM - 4, ctx.listW - 1 - (LEFT_ROOM - 4)
	local top = ctx.y() + 3
	local left, right = x + CARD_PAD, x + w - CARD_PAD
	-- the ring in the column of all rings, its middle at the card's; the texts end left of it
	local ring = api.questHasDistance and api.questHasDistance(q.id) and api.distanceColumnMiddle and true or false
	local reach, middle = 0, 0
	if ring then
		reach, middle = api.distanceRingReach(tSize, true), ctx.listW - api.distanceColumnMiddle(tSize)
	end
	local textRight = ring and middle - reach - 4 or right
	local item = api.ownItemFor and api.ownItemFor(q.id)
	if item and not (api.itemSide and api.itemSide() == "right") then left = left + ITEM_ROOM end
	local itemPlace
	local function firstLine(fs)
		if type(itemPlace) == "table" and not itemPlace.anchor then itemPlace.anchor = fs end
	end
	local iconsW = iconsWidth(#q.icons)
	local marker = db.condense ~= false and q.marker or nil
	local ownCheck = type(db.completeCheckColor) == "table" -- a check in your own colour: the small one at the title
	local showCheck = q.complete and db.completeCheck ~= false
	local big = showCheck and not ownCheck
	if showCheck and ownCheck and iconsW == 0 then iconsW = 2 + (api.checkSize and api.checkSize() or 14) end
	local before = iconsW + (type(marker) == "string" and marker ~= "" and MARK_W + 2 or 0) + (q.superTracked and SUPER_W or 0)
	if before > 0 then before = before + 2 end
	local suffix = ""
	if api.rewardSuffix then
		local ok, text = pcall(api.rewardSuffix, q.id, lSize)
		if ok and type(text) == "string" then suffix = text:gsub("^%s+", "") end
	end

	ctx.y(top + CARD_PAD)
	local checkSize = 0
	if big then
		checkSize = math.floor(tSize * 3 * math.min(math.max(tonumber(db.completeCheckScale) or 1, 0.5), 2) + 0.5)
		ctx.y(ctx.y() + checkSize + 8)
	end
	local titleY, titleX = ctx.y(), left + before
	-- a finished quest: everything in the middle, the ring beside who takes it in
	local titleRight = q.complete and right or textRight
	local fs
	if q.complete then fs = ctx.line(titleFont, titleX, title, C.gold[1], C.gold[2], C.gold[3], nil, ctx.listW - titleRight)
	else fs = ctx.line(titleFont, titleX, title, q.r, q.g, q.b, nil, ctx.listW - titleRight) end
	if q.complete and not (showCheck and ownCheck) then
		local tw, room = math.ceil(tonumber(fs:GetStringWidth()) or 0) + 2, titleRight - titleX
		if tw < room then
			titleX = titleX + math.floor((room - tw) / 2)
			fs:SetWidth(tw)
			fs:ClearAllPoints()
			fs:SetPoint("TOPLEFT", child, "TOPLEFT", titleX, -titleY)
		else
			fs:SetJustifyH("CENTER")
		end
	end
	local fsRight = titleX + (tonumber(fs:GetWidth()) or 0)
	if #q.icons > 0 and api.placeTitleIcons then api.placeTitleIcons(fs, q.icons) end
	if api.placeCheck then api.placeCheck(fs, showCheck and ownCheck) end
	ctx.mark(fs, marker, q.superTracked, tSize, iconsW)
	if api.animTitle then api.animTitle(q, fs) end
	if api.ownClicker then api.ownClicker(child, fs, q.id, title) end
	itemPlace = item and api.ownItemAdd and api.ownItemAdd(fs, item)

	local ringTop = top -- where the ring's room starts
	f.rule:Hide()
	if q.complete then
		local ready = ctx.line(lineFont, left, READY, C.good[1], C.good[2], C.good[3], nil, ctx.listW - right)
		if not (showCheck and ownCheck) then ready:SetJustifyH("CENTER") end
		if api.ownClicker then api.ownClicker(child, ready, q.id, title) end
		firstLine(ready)
		local who, where = turnInText(q)
		if ring or who or suffix ~= "" then
			local ruleY = ctx.y() + 5
			f.rule:ClearAllPoints()
			f.rule:SetPoint("TOPLEFT", fs, "TOPLEFT", x + CARD_PAD - titleX, titleY - ruleY)
			f.rule:SetWidth(w - 2 * CARD_PAD)
			f.rule:Show()
			ringTop = ruleY + 1
			ctx.y(ruleY + 8)
			local function say(text, c)
				local l = ctx.line(lineFont, left, text, c[1], c[2], c[3], nil, ctx.listW - textRight)
				if api.ownClicker then api.ownClicker(child, l, q.id, title) end
			end
			if who then say(who, C.head) end
			if where then say(where, C.quiet) end
			if suffix ~= "" then ctx.y(ctx.y() + 2); say(suffix, C.label) end
		end
	else
		if #q.objectives > 0 then ctx.y(ctx.y() + 3) end
		drawGoals(ctx, q, left, textRight, title, firstLine)
		if type(q.timer) == "table" and q.timer.ends then
			local sec = q.timer.ends - GetTime()
			local r, gr, b = timerColour(sec)
			local fsT = ctx.line(lineFont, left, (TIME_REMAINING or "Time left:") .. " " .. clockText(sec), r, gr, b, nil, ctx.listW - textRight)
			firstLine(fsT)
			timerUsed = timerUsed + 1
			timers[timerUsed] = timers[timerUsed] or {}
			timers[timerUsed].fs, timers[timerUsed].ends = fsT, q.timer.ends
			if api.ownClicker then api.ownClicker(child, fsT, q.id, title) end
		end
		if suffix ~= "" then
			ctx.y(ctx.y() + 2)
			local l = ctx.line(lineFont, left, suffix, C.label[1], C.label[2], C.label[3], nil, ctx.listW - textRight)
			if api.ownClicker then api.ownClicker(child, l, q.id, title) end
		end
	end
	local bottom = ctx.y() - ROW_GAP + CARD_PAD
	if ring then bottom = math.max(bottom, ringTop + 2 * reach + 6) end
	f:Place(fs, x - titleX, titleY - top, w, bottom - top, q.complete)
	f.check:SetShown(big and true or false)
	f.glow:SetShown(big and true or false)
	if big then
		f.check:SetSize(checkSize, checkSize)
		f.check:ClearAllPoints()
		f.check:SetPoint("TOP", f, "TOP", 0, -CARD_PAD)
		f.check:SetAlpha(math.min(math.max(tonumber(db.completeCheckAlpha) or 1, 0.1), 1))
		f.glow:SetSize(checkSize * 1.5, checkSize * 1.5)
	end
	-- the ring hangs on the title too; a quest without a place now is still watched for one
	if ring then
		fs.qtsReserve = math.max(ctx.listW - textRight, 1)
		fs.qtsRing = { middle - fsRight, titleY - (ringTop + bottom) / 2 }
	end
	if api.attachQuestDistance then api.attachQuestDistance(fs, q.id) end
	if api.ownBlockDone then api.ownBlockDone(nil, nil) end
	ctx.y(bottom + 2)
end

local function rebuild()
	dirty = false
	if not frame then return end
	local data = api.ownBuild and api.ownBuild() or { groups = {}, count = 0 }
	local okSig, sig = pcall(sigOf, data)
	if not okSig then sig = false end
	local now = GetTime and GetTime() or 0
	if not needFull and sig and sig == lastSig and now - lastFull < FULL_EVERY then
		api.ownSkipped = (api.ownSkipped or 0) + 1 -- (tests)
		return
	end
	needFull, lastSig, lastFull = false, sig, now
	local listW = width() - PAD * 2 + LEFT_ROOM
	child:SetWidth(listW)
	local n, y = 0, 0
	local markN = 0
	barUsed, timerUsed, goalUsed = 0, 0, 0
	hideCard()
	if api.animBegin then api.animBegin() end
	if api.ownClickersReset then api.ownClickersReset() end
	if api.ownItemsReset then api.ownItemsReset(child, scroll) end
	for k in pairs(zoneLabels) do zoneLabels[k] = nil end
	-- a quest's text marker ("[+3]") and focus arrow in the column left of its title (left of its icons, iconsW),
	-- centred on the title's first line; icon markers are drawn with the title icons (placeTitleIcons)
	local function drawMark(fs, m, super, lineH, iconsW, bang)
		iconsW = iconsW or 0
		if type(m) == "table" then m = nil end
		if not m and not super and not bang then return end
		markN = markN + 1
		local k = marks[markN]
		if not k then
			k = { icon = child:CreateTexture(nil, "OVERLAY"), text = child:CreateFontString(nil, "OVERLAY", "ForeverTrackerPlusFirstFont"),
				super = child:CreateFontString(nil, "OVERLAY", "ForeverTrackerPlusFirstFont") }
			k.text:SetJustifyH("RIGHT")
			marks[markN] = k
		end
		k.icon:Hide(); k.text:Hide(); k.super:Hide()
		if type(m) == "string" and m ~= "" then
			k.text:SetFontObject(api.ownFont("line"))
			k.text:SetText(m)
			k.text:ClearAllPoints()
			k.text:SetPoint("RIGHT", fs, "TOPLEFT", -2 - iconsW, -lineH / 2)
			k.text:Show()
		elseif bang then
			k.text:SetFontObject(api.ownFont("title"))
			k.text:SetText("|cfff0c060!|r")
			k.text:ClearAllPoints()
			k.text:SetPoint("CENTER", fs, "TOPLEFT", -iconsWidth(1) / 2 - 1, -lineH / 2)
			k.text:Show()
		end
		if super then
			k.super:SetFontObject(api.ownFont("title"))
			k.super:SetText(">")
			k.super:SetTextColor(1, 0.82, 0)
			k.super:ClearAllPoints()
			k.super:SetPoint("RIGHT", fs, "TOPLEFT", -2 - iconsW - (m and MARK_W + 2 or 0), -lineH / 2)
			k.super:Show()
		end
		api.ownLastMark = k -- for tests
	end
	local function line(font, x, text, r, g, b, a, rightPad)
		n = n + 1
		local fs = row(n)
		fs:SetFontObject(font)
		fs:SetWidth(math.max(listW - x - (rightPad or 0), 20))
		fs:SetPoint("TOPLEFT", child, "TOPLEFT", x, -y)
		-- a coin amount whose coin would wrap without its number starts the next line (Extras.lua)
		if api.keepCoinsTogether then text = api.keepCoinsTogether(fs, text) end
		fs:SetText(text)
		fs:SetTextColor(r or 1, g or 0.82, b or 0, a or 1)
		y = y + fs:GetStringHeight() + ROW_GAP
		return fs
	end
	lastOrder = orderKey(data)
	noteOpen(data)
	updateCount()
	placeHeaderLine(questsHeader)
	-- what the card needs of this layout (drawCard)
	local ctx = T and { line = line, mark = drawMark, listW = listW,
		y = function(v) if v then y = v end return y end,
		text = function(font, text) -- a text of its own size, placed by the caller
			n = n + 1
			local fs = row(n)
			fs:SetFontObject(font)
			fs:SetWordWrap(false)
			fs:SetWidth(0)
			fs:SetText(text)
			return fs
		end }
	local titleFont, lineFont, zoneFont = api.ownFont("title"), api.ownFont("line"), api.ownFont("zone")
	local zx = tonumber(db.zoneHeaderX) or 4
	local qx = (tonumber(db.questTitleX) or 0) + (data.groups[1] and data.groups[1].zone and 8 or 0)
	-- a negative offset (zoneHeaderX -9, user setting) had room left of Blizzard's blocks; our scroll area clips at 0,
	-- so the whole list moves right until nothing starts left of the edge (user: zone headers cut off on the left)
	-- the column left of the titles: the type marker (skull, dungeon, [+3]) and the focus arrow, so every title starts
	-- at the same x whether it has a marker or not
	-- per quest: its title icons (the Forever infinity furthest out, the attunement star, the type icon next to the
	-- title, as Extras.lua) and the slots they take (a finished quest's check takes one when it has no icon)
	local leftNeed = 0
	for _, g in ipairs(data.groups) do
		for _, q in ipairs(g.quests) do
			local icons = {}
			local forever = api.foreverIcon and api.foreverIcon(q.id)
			if forever then icons[#icons + 1] = forever end
			local star = api.attunementIcon and api.attunementIcon(q.id)
			if star then icons[#icons + 1] = star end
			if db.condense ~= false and type(q.marker) == "table" then icons[#icons + 1] = q.marker end
			-- 3.2 (user idea 35): a crossed icon on a dead-end quest (DeadEnd.lua)
			local dead = db.condense ~= false and api.deadEndIcon and api.deadEndIcon(q.id)
			if dead then icons[#icons + 1] = dead end
			q.icons = icons
			local slots = #icons
			if slots == 0 and q.complete and db.completeCheck ~= false then slots = 1 end
			-- 3.3.4: an open quest without an icon gets a gold "!" in that place
			q.bang = T and slots == 0 and not q.complete and db.condense ~= false
				and not (type(q.marker) == "string" and q.marker ~= "") or nil
			if q.bang then slots = 1 end
			q.iconsW = iconsWidth(slots)
			if q.complete and #icons == 0 and slots == 1 and api.checkSize then q.iconsW = math.max(q.iconsW, 2 + api.checkSize()) end
			local textMark = db.condense ~= false and type(q.marker) == "string" and q.marker ~= ""
			local need = q.iconsW + (textMark and MARK_W + 2 or 0) + (q.superTracked and SUPER_W or 0)
			if need > leftNeed then leftNeed = need end
		end
	end
	-- the objective lines start from where the titles would be with the title slider at 0 (user: the title slider moved
	-- the objectives once the title passed the icon column)
	-- a negative zone header X moves the whole list right; the icon column moves only the titles and lines (user: the
	-- title slider moved the zone headers below -14 px)
	-- the list starts LEFT_ROOM left of the headers: a title can go that far left with its icons (user). Past that the
	-- titles stop, a zone header X past it moves the whole list right.
	local indent = data.groups[1] and data.groups[1].zone and 8 or 0
	local base = LEFT_ROOM + math.max(0, -(zx + LEFT_ROOM))
	local ox = math.max(indent + base, leftNeed)
	zx, qx = zx + base, math.max(qx + base, leftNeed)
	-- how far the drawing reaches left of the headers: the background reaches as far
	local objIndent, dash = T and 0 or OBJ_INDENT, T and "" or "- "
	local leftmost = math.min(zx, qx - leftNeed, ox + objIndent + math.min(tonumber(db.objectiveX) or 0, 0))
	listLeft = math.max(0, LEFT_ROOM - math.max(leftmost, 0))
	api.ownOffsets = { zone = zx - LEFT_ROOM, quest = qx - LEFT_ROOM, left = listLeft } -- for tests, from the headers' edge
	local gap, zonePad, zoneY = questGap(), tonumber(db.zoneHeaderPadY) or 6, tonumber(db.zoneHeaderY) or 0

	-- 3.2 (user idea 34): "N turn-ins" on a zone where two or more of your finished quests are taken in
	local turnins = api.turnInBundles and api.turnInBundles(data.groups) or {}
	for _, g in ipairs(data.groups) do
		if g.zone then
			if y > 0 then y = y + zonePad end
			local zr, zg, zb, za = zoneColor()
			y = y - zoneY
			if T then
				-- 3.3.4: the turn-ins; a click folds the zone (user, 2026-12-23: the dot for each quest removed)
				local zFile, zSize, zFlags = api.ownFontSpec("zone")
				local bundle = turnins[g.zone] and ("  |cff73f273%d turn-ins|r"):format(turnins[g.zone]) or ""
				local name = g.zone
				-- (no room for the words on one line: left out)
				if bundle ~= "" and widthOf(name .. bundle, zFile, zSize, zFlags) > listW - zx - (g.folded and FOLD_W or 0) then bundle = "" end
				local fs = line(zoneFont, zx, name .. bundle, zr, zg, zb, za,
					g.folded and FOLD_W or nil)
				zoneLabels[g.zone] = fs
				if api.ownZoneClicker then api.ownZoneClicker(child, fs, g.zone, g.folded) end
				local extra = layoutZoneTags(fs, g, listW - zx - 4 - (g.folded and FOLD_W or 0), zFile, zSize, zFlags)
				fs.ftpTagLine = extra
				y = y + extra
			else
				local bundle = turnins[g.zone] and ("  |cff44ff44(%d turn-ins)|r"):format(turnins[g.zone]) or ""
				zoneLabels[g.zone] = line(zoneFont, zx, (g.folded and "+ " or "") .. g.zone .. ((g.folded and (" (%d)"):format(#g.quests)) or "") .. bundle, zr, zg, zb, za)
			end
			-- 3.2.6: a thin line under the zone header in its colour (the beautified concepts; db.zoneHairline)
			if db.zoneHairline ~= false then
				local zfs = zoneLabels[g.zone]
				local hair = rawget(zfs, "qtsHair")
				if not hair then hair = child:CreateTexture(nil, "ARTWORK"); zfs.qtsHair = hair end
				hair:ClearAllPoints()
				local down = -1 - (tonumber(rawget(zfs, "ftpTagLine")) or 0)
				hair:SetPoint("TOPLEFT", zfs, "BOTTOMLEFT", 0, down)
				hair:SetPoint("TOPRIGHT", zfs, "BOTTOMRIGHT", g.folded and T and FOLD_W or 0, down)
				hair:SetHeight(1)
				hair:SetColorTexture(zr, zg, zb, 0.42 * (za or 1))
				hair:Show()
			end
			y = y + zoneY + 2
		end
		if g.zone and api.animZone then api.animZone(g.zone, g.folded, g.quests) end
		if not g.folded then
			for _, q in ipairs(g.quests) do
			if ctx and q.nearest then
				drawCard(ctx, q, g)
				y = y + gap
			else
				local tFile, tSize, tFlags = api.ownFontSpec("title")
				local text = q.level and ("[%d] %s"):format(q.level, q.title) or q.title
				-- rewards after the title (XP, gold, items: Extras.lua, "Quest titles" settings)
				if api.rewardSuffix then
					local ok, suffix = pcall(api.rewardSuffix, q.id, tSize)
					if ok and type(suffix) == "string" then text = text .. suffix end
				end
				-- room at the right edge for the distance and arrow, only on a quest that shows a distance
				local reserve = api.questHasDistance and api.questHasDistance(q.id) and api.questDistanceReserve
					and api.questDistanceReserve(tFile, tSize, tFlags) or nil
				local titleY = y
				local fs = line(titleFont, qx, text, q.r, q.g, q.b, nil, reserve and (4 + reserve) or nil)
				local lineH = tonumber(tSize) or 12
				if #q.icons > 0 and api.placeTitleIcons then api.placeTitleIcons(fs, q.icons) end
				if api.placeCheck then api.placeCheck(fs, q.complete) end
				drawMark(fs, db.condense ~= false and q.marker or nil, q.superTracked, lineH, q.iconsW, q.bang)
				local lastFs = fs
				if api.animTitle then api.animTitle(q, fs) end
				fs.qtsReserve = reserve
				if api.attachQuestDistance then api.attachQuestDistance(fs, q.id) end
				-- the distance column reaches below the title: the lines beside it keep its room
				local distBottom = reserve and (titleY + (api.distanceColumnHeight and api.distanceColumnHeight(tSize) or lineH)) or nil
				if api.ownClicker then api.ownClicker(child, fs, q.id, text) end
				-- Objectives horizontal position (db.objectiveX, user): its own slider, not the title's; never left of the
				-- list's edge
				local lx = math.max(ox + objIndent + (tonumber(db.objectiveX) or 0), 0)
				-- the item button (user): always left of the quest's first objective line (under the title when it has none)
				local item = api.ownItemFor and api.ownItemFor(q.id)
				local itemPlace = item and api.ownItemAdd and api.ownItemAdd(fs, item)
				local function firstLine(lfs)
					lastFs = lfs
					if type(itemPlace) == "table" and not itemPlace.anchor then itemPlace.anchor = lfs end
				end
				local lFile, lSize, lFlags = api.ownFontSpec("line")
				local curIndex, curDone -- the objective being drawn, for the animations
				local function objective(textLine, r, g, b, objectiveText)
					local pad = (distBottom and y < distBottom) and (4 + reserve) or nil
					local name, have, need
					if db.progressBars ~= false and api.progressParts and api.drawProgressBar then
						name, have, need = api.progressParts(textLine)
					end
					local lineFs
					if T then
						-- the words with their count; a thin bar under them with "Under the objective"
						lineFs = line(lineFont, lx, textLine, r, g, b, nil, pad)
						local under = name and need > 0 and not q.complete and api.progressBarUnder and api.progressBarUnder()
						if under then
							goalBar(q, curIndex, have, need, listW - lx - (pad or 4)):SetPoint("TOPLEFT", lineFs, "BOTTOMLEFT", 0, -2)
							y = y + GOAL_H + 3
						end
						name = under
					elseif name then
						local bar = progressBar()
						if api.progressBarUnder and api.progressBarUnder() then
							-- under the objective: the bar on its own line, from the text's left to the right edge
							lineFs = line(lineFont, lx, dash .. name, r, g, b, nil, pad)
							local top, bottom = api.progressUnderGaps()
							local bh = api.progressUnderBarHeight(lSize)
							y = y - ROW_GAP
							api.drawProgressBar(bar, child, lx, lFile, lSize, lFlags, have, need, "TOPLEFT",
								math.max(listW - lx - 4, 20), bh, -(y + top))
							if api.animBar then api.animBar(q.id, curIndex, bar, have, need) end
							y = y + top + bh + bottom + ROW_GAP
						else
							local room = api.progressBarSize(lSize) + BAR_GAP
							lineFs = line(lineFont, lx, dash .. name, r, g, b, nil, (pad or 0) + 4 + room)
							api.drawProgressBar(bar, lineFs, BAR_GAP, lFile, lSize, lFlags, have, need)
							if api.animBar then api.animBar(q.id, curIndex, bar, have, need) end
						end
					else
						lineFs = line(lineFont, lx, dash .. textLine, r, g, b, nil, pad)
					end
					firstLine(lineFs)
					lineFs.qtsHasBar = name and true or nil
					if api.animLine and curIndex then api.animLine(q, curIndex, curDone, lineFs, objectiveText) end
					if api.ownClicker then api.ownClicker(child, lineFs, q.id, text, objectiveText) end
				end
				if q.complete and (T or #q.objectives == 0) then
					-- 3.3.4: who takes it in, when known, and where when that is another zone
					local pad = (distBottom and y < distBottom) and (4 + reserve) or nil
					local who, where = turnInText(q, g)
					local fsDone
					if who then fsDone = line(lineFont, lx, "Turn in to " .. who .. (where and (", " .. where) or ""), 0.86, 0.83, 0.77, nil, pad)
					else fsDone = line(lineFont, lx, READY, 0.45, 0.95, 0.45, nil, pad) end
					firstLine(fsDone)
					if api.ownClicker then api.ownClicker(child, fsDone, q.id, text) end
				end
				for i, o in ipairs(q.objectives) do
					curIndex, curDone = i, o.done
					if T and q.complete then
						if o.striking then objective(o.text, 0.45, 0.95, 0.45, o.text) end -- (the turn-in line says it)
					elseif o.done then
						if T then objective(o.text, 0.45, 0.95, 0.45, o.text) else objective(o.text, 0.6, 0.6, 0.6, o.text) end
					else objective(o.text, 0.85, 0.85, 0.85, o.text) end
				end
				if type(q.timer) == "table" and q.timer.ends then
					local left = q.timer.ends - GetTime()
					local r, g, b = timerColour(left)
					local fsT = line(lineFont, lx, dash .. (TIME_REMAINING or "Time left:") .. " " .. clockText(left), r, g, b)
					firstLine(fsT)
					timerUsed = timerUsed + 1
					timers[timerUsed] = timers[timerUsed] or {}
					timers[timerUsed].fs, timers[timerUsed].ends = fsT, q.timer.ends
					if api.ownClicker then api.ownClicker(child, fsT, q.id, text) end
				end
				if T then
					-- the next title starts under the ring; its pointer may reach a little lower
					local low = reserve and api.distanceRowHeight and titleY + api.distanceRowHeight(tSize)
					if low and y < low then y = low end
				elseif distBottom and y < distBottom then y = distBottom + ROW_GAP end
				if api.ownBlockDone then api.ownBlockDone(fs, lastFs) end
				y = y + gap
			end
			end
		end
	end
	for i = n + 1, #rows do rows[i]:Hide(); clearExtras(rows[i]) end
	for i = markN + 1, #marks do marks[i].icon:Hide(); marks[i].text:Hide(); marks[i].super:Hide() end
	for i = barUsed + 1, #bars do if api.hideProgressBar then api.hideProgressBar(bars[i]) end end
	for i = goalUsed + 1, #goalBars do goalBars[i]:Hide() end
	timersDone()
	if api.ownClickersDone then api.ownClickersDone() end
	if api.animEnd then api.animEnd() end
	child:SetHeight(math.max(y, 1))
	api.ownContentHeight = y -- for tests and the background
	local max = math.max(y - scroll:GetHeight(), 0)
	if scroll:GetVerticalScroll() > max then scroll:SetVerticalScroll(max) end
	updateScrollbar()
	layoutBackground()
	if api.ownPlaceItems then api.ownPlaceItems() end
	-- the tags on our zone headers follow the new rows (a pooled row may now be a quest title)
	if api.refreshExploredTag then pcall(api.refreshExploredTag) end
	if api.refreshRares then pcall(api.refreshRares) end
end
api.ownRebuild = function() needFull = true; rebuild() end -- (tests: always a full layout)
api.ownRebuildQuiet = rebuild -- (tests: as a quest-log event)
api.ownRowsForTests = function() return rows end

-- quiet: only a quest-log event (the layout is skipped when the list's facts did not change)
function markDirty(quiet)
	if not quiet then needFull = true end
	if dirty or not frame then return end
	dirty = true
	C_Timer.After(0, function() ftpTimedCall("Tracker/Own/Frame layout", rebuild) end) -- one rebuild per frame, however many events came
end
api.ownMarkDirty = function() markDirty() end -- 3.2.1 (Animations.lua: a strike-out is done)

---------------------------------------------------------------------------------------------------------------------
-- Scrolling
local function scrollMax() return math.max((child and child:GetHeight() or 0) - (scroll and scroll:GetHeight() or 0), 0) end
local lastActive = 0
local function setOffset(v)
	lastActive = GetTime and GetTime() or 0
	scroll:SetVerticalScroll(math.min(math.max(v, 0), scrollMax()))
	updateScrollbar()
end
-- 3.2 (user): with animations on, the wheel glides to its new place (Animations.lua animScrollStep)
local glider, glideTo
local function onWheel(_, delta)
	local from = glideTo or scroll:GetVerticalScroll()
	local to = math.min(math.max(from - delta * (tonumber(db.step) or 40), 0), scrollMax())
	if not (api.animOn and api.animOn("scroll")) then glideTo = nil; setOffset(to) return end
	glideTo = to
	if not glider then
		glider = CreateFrame("Frame", nil, scroll)
		glider:SetScript("OnUpdate", function(self, elapsed)
			if not glideTo then self:Hide() return end
			local v = api.animScrollStep(scroll:GetVerticalScroll(), glideTo, elapsed)
			setOffset(v)
			if v == glideTo then glideTo = nil; self:Hide() end
		end)
	end
	glider:Show()
end
api.ownScrollBy = function(delta) onWheel(nil, delta) end -- for tests
api.ownScrollState = function() return scroll:GetVerticalScroll(), scrollMax(), scroll:IsShown(), questsHeader:IsShown() end -- for tests

local function barOnLeft()
	local right = frame and frame:GetRight()
	return right ~= nil and (right + barWidth() + 4 > (UIParent:GetWidth() or 0))
end
local function layoutBar()
	if not bar then return end
	bar:ClearAllPoints()
	if barOnLeft() then
		bar:SetPoint("TOPRIGHT", scroll, "TOPLEFT", -2 - PAD, 0)
		bar:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMLEFT", -2 - PAD, 0)
	else
		bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 2 + PAD, 0)
		bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 2 + PAD, 0)
	end
	bar:SetWidth(barWidth())
	thumb:SetWidth(barWidth())
end
function updateScrollbar()
	if not bar then return end
	local max = scrollMax()
	local show = db.scrollbar ~= false and max > 0 and scroll:IsShown()
	bar:SetShown(show and true or false)
	if not show then return end
	local trackH, viewH = bar:GetHeight(), scroll:GetHeight()
	if not trackH or trackH <= 0 then return end
	local thumbH = math.min(math.max(viewH / (viewH + max) * trackH, 24), trackH)
	thumb:SetHeight(thumbH)
	thumb:ClearAllPoints()
	thumb:SetPoint("TOP", bar, "TOP", 0, -(scroll:GetVerticalScroll() / max) * (trackH - thumbH))
end
-- "Show on mouseover only": visible while the mouse is over the list or the bar, or while scrolling, then fades
local FADE_DELAY, FADE_TIME = 2, 0.4
local dragging
local function fadeStep(_, elapsed)
	if not bar then return end
	-- (performance) this runs each frame: the alpha is set only when it changes
	if not db.scrollbarMouseover then if bar:GetAlpha() ~= 1 then bar:SetAlpha(1) end return end
	local now = GetTime()
	if dragging or bar:IsMouseOver() or (frame and frame:IsMouseOver()) then lastActive = now end
	local target = (now - lastActive < FADE_DELAY) and 1 or 0
	local alpha = bar:GetAlpha()
	if alpha == target then return end
	local step = (elapsed or 0) / FADE_TIME
	if alpha < target then alpha = math.min(target, alpha + step) elseif alpha > target then alpha = math.max(target, alpha - step) end
	bar:SetAlpha(alpha)
end
local function cursorY()
	local _, y = GetCursorPosition()
	return y / UIParent:GetEffectiveScale()
end
local function makeScrollbar()
	bar = CreateFrame("Frame", nil, inner)
	bar:EnableMouse(true)
	bar:EnableMouseWheel(true)
	bar:SetScript("OnMouseWheel", onWheel)
	thumb = CreateFrame("Frame", nil, bar)
	thumb:EnableMouse(true)
	if root.scrollSkin and root.scrollSkin.bar then root.scrollSkin.bar(bar, thumb, function(dir) onWheel(nil, -dir) end) end
	bar:SetScript("OnMouseDown", function()
		local max, trackH, thumbH = scrollMax(), bar:GetHeight(), thumb:GetHeight()
		if max <= 0 or trackH <= thumbH then return end
		local s = bar:GetEffectiveScale() / UIParent:GetEffectiveScale()
		local fraction = ((bar:GetTop() * s - cursorY()) / s - thumbH / 2) / (trackH - thumbH)
		setOffset(math.min(math.max(fraction, 0), 1) * max)
	end)
	thumb:SetScript("OnMouseDown", function()
		dragging = { y = cursorY(), offset = scroll:GetVerticalScroll() }
		thumb:SetScript("OnUpdate", function()
			local max, trackH, thumbH = scrollMax(), bar:GetHeight(), thumb:GetHeight()
			if not dragging or max <= 0 or trackH <= thumbH then return end
			local s = bar:GetEffectiveScale() / UIParent:GetEffectiveScale()
			setOffset(dragging.offset + (dragging.y - cursorY()) / s * max / (trackH - thumbH))
		end)
	end)
	thumb:SetScript("OnMouseUp", function() dragging = nil; thumb:SetScript("OnUpdate", nil) end)
	bar:SetScript("OnUpdate", fadeStep)
	bar:Hide()
end

-- the background ("Background behind the tracker"): from the top of the headers to the end of the list (at most the
-- bottom of the window), db.backgroundPad around it
function layoutBackground()
	if not background then return end
	if not db.background then background:Hide() return end
	local pad = tonumber(db.backgroundPad) or 6
	local listH = math.min(api.ownContentHeight or 0, scroll:GetHeight() or 0)
	if not scroll:IsShown() then listH = 0 end
	local top = (mainHeader:IsShown() and mainHeader:GetHeight() or 0)
	local h = top + (questsHeader:IsShown() and (questsHeader:GetHeight() + (tonumber(db.questsPadY) or 0)) or 0) + listH
	local c = type(db.backgroundColor) == "table" and db.backgroundColor or { 0, 0, 0, 0.4 }
	background:SetColorTexture(c[1] or 0, c[2] or 0, c[3] or 0, tonumber(c[4]) or 0.4)
	background:ClearAllPoints()
	background:SetPoint("TOPLEFT", inner, "TOPLEFT", -pad - listLeft, pad)
	background:SetPoint("TOPRIGHT", inner, "TOPRIGHT", pad, pad)
	background:SetHeight(h + 2 * pad)
	background:Show()
end

---------------------------------------------------------------------------------------------------------------------
-- Headers: Blizzard's art, our text and buttons
local function headerText(src, fallback)
	local t = src and src.Text and src.Text.GetText and src.Text:GetText()
	if type(t) == "string" and t ~= "" and not (issecretvalue and issecretvalue(t)) then return t end
	return fallback
end
local applyCollapse -- below
function makeHeader(src, height, fallback, key, parent, textSrc)
	local h = CreateFrame("Frame", nil, parent or inner)
	local sh = src and src.GetHeight and src:GetHeight()
	h:SetHeight(sh and sh > 4 and sh or height)
	local skip = {}
	if src and src.Text then skip[src.Text] = true end
	-- 3.3.4: every section but "All Objectives" (which keeps the game's art) has our own header: its name, a gold line
	-- that fades, a round button
	local own = T and api.ownRoundButton and key ~= "ownAllCollapsed"
	if not own then h.art = api.ownMirror and api.ownMirror(src, h, skip) end
	h.srcHeader = src
	h.text = h:CreateFontString(nil, "OVERLAY", "ForeverTrackerPlusFirstFont")
	h.text:SetFontObject(api.ownFont(own and "section" or "header"))
	h.text:SetPoint("LEFT", h, "LEFT", 6, 0)
	h.text:SetText(headerText(textSrc or src, fallback))
	local button = CreateFrame("Button", nil, h)
	button:SetPoint("RIGHT", h, "RIGHT", -2, 0)
	button:SetSize(16, 16)
	h.button, h.src, h.key = button, src and src.MinimizeButton, key
	button:SetScript("OnClick", function()
		-- 3.2 (user): the part folds up from its top edge, and rolls down when it opens (Animations.lua animRoll)
		local closing = not db[key]
		local parts = key == "ownQuestsCollapsed" and { scroll } or { questsHeader, scroll, guideHost }
		if key ~= "ownQuestsCollapsed" and api.ownBlocksForTests then
			for _, b in ipairs(api.ownBlocksForTests()) do parts[#parts + 1] = b.host end
		end
		if closing and api.animRoll and api.animOn and api.animOn("roll") then
			api.animRoll(parts, false, function()
				for _, f in ipairs(parts) do if f.qtsRoll then f.qtsRoll:Stop() end end
				db[key] = true
				applyCollapse()
			end)
			return
		end
		db[key] = not db[key] or nil
		applyCollapse()
		if not closing and api.animRoll then api.animRoll(parts, true) end
	end)
	h.count = h:CreateFontString(nil, "OVERLAY", "ForeverTrackerPlusFirstFont")
	h.count:SetJustifyH("RIGHT")
	h.count:SetPoint("RIGHT", button, "LEFT", -6, 0)
	headers[key] = h
	h.title = h.text:GetText()
	if own then
		h.round = api.ownRoundButton(button, 16)
		h.line = h:CreateTexture(nil, "ARTWORK")
		h.line:SetHeight(1)
		placeHeaderLine(h)
	end
	return h
end
-- phase 6: the "Quests" header's colours (Settings > Tracker look: db.questsHeaderColor, db.questsLineColor) on our
-- Quests header, as Extras.lua does on Blizzard's: the line is the header's art (not the Shine / Glow flashes), the
-- colour is the text's and the collapse button's
local function tintTexture(t, c)
	if not t then return end
	if c then
		if not t.qtsTinted then t.qtsAlpha = t:GetAlpha() end
		t:SetVertexColor(c[1], c[2], c[3])
		t:SetAlpha(c[4] or 1)
		t.qtsTinted = true
	elseif t.qtsTinted then
		t:SetVertexColor(1, 1, 1)
		t:SetAlpha(t.qtsAlpha or 1)
		t.qtsTinted = nil
	end
end
local function headerLook(h)
	if not (h and db) then return end
	local line = type(db.questsLineColor) == "table" and db.questsLineColor or nil
	local text = type(db.questsHeaderColor) == "table" and db.questsHeaderColor or nil
	if h.round then
		api.ownFadeLine(h.line, line)
		h.round:Look(db[h.key], text)
		if text then h.text:SetTextColor(text[1], text[2], text[3], text[4] or 1) else h.text:SetTextColor(0.95, 0.9, 0.78, 1) end
		return
	end
	local src = h.srcHeader
	local flash = {}
	if src and h.art and h.art.map then
		if src.Shine and h.art.map[src.Shine] then flash[h.art.map[src.Shine]] = true end
		if src.Glow and h.art.map[src.Glow] then flash[h.art.map[src.Glow]] = true end
	end
	for _, t in ipairs(h.art and h.art.textures or {}) do
		if not flash[t] then tintTexture(t, line) end
	end
	if text then
		h.text:SetTextColor(text[1], text[2], text[3], text[4] or 1)
		h.qtsTextTinted = true
	elseif h.qtsTextTinted then
		h.qtsTextTinted = nil
		local fo = h.text:GetFontObject()
		if fo and fo.GetTextColor then h.text:SetTextColor(fo:GetTextColor()) end
	end
	tintTexture(h.button:GetNormalTexture(), text)
	tintTexture(h.button:GetPushedTexture(), text)
end
function api.ownApplyHeaderLook() if questsHeader then headerLook(questsHeader) end end
function styleButton(h)
	local collapsed = db[h.key] and true or false
	if h.round then
		if h == questsHeader then headerLook(h) else
			api.ownFadeLine(h.line)
			h.round:Look(collapsed)
		end
		placeHeaderLine(h)
		return
	end
	if not (api.ownMirrorButton and api.ownMirrorButton(h.src, h.button, collapsed)) then
		h.button:SetNormalFontObject(GameFontNormal)
		h.button:SetText(collapsed and "+" or "-")
	end
	if h == questsHeader then headerLook(h) end
end
-- Phase 5: blocks above the Quests header, each with its own header and collapse button, not in the quest list
-- (collapsing Quests leaves them alone):
--   Professions (Recipes.lua): tracked recipes and their reagents (user: "the tracked recipes should show above the
--     questlist separately")
--   Legacy Challenges (Legacy.lua): the ones you track from the Guides > Legacy page (user: Forever has Legacy
--     Challenges, not achievements, and no way to track them)
-- A block: { key, name, read = fn() -> entries, clicker, reset, done, host, header, rows, h }. An entry: { title,
-- item = what its clicker gets, lines = { { text, dim, more, extra = the clicker's extra argument } } }.
local function professionEntries()
	local out = {}
	for _, r in ipairs(api.ownRecipes and api.ownRecipes() or {}) do
		local e = { title = r.recraft and (r.name .. " (" .. (PROFESSIONS_RECRAFTING or "Recrafting") .. ")") or r.name,
			item = r, lines = {}, color = r.difficulty and r.difficulty.color } -- 3.2.2: its colour for your skill (Recipes.lua)
		for _, g in ipairs(r.reagents) do
			e.lines[#e.lines + 1] = { text = ("%d/%d %s"):format(math.min(g.have, g.need), g.need, g.name),
				dim = g.have >= g.need, extra = g.itemID }
		end
		out[#out + 1] = e
	end
	return out
end
local function legacyEntries()
	local out = {}
	for _, a in ipairs(api.ownLegacy and api.ownLegacy() or {}) do
		local e = { title = a.need > 0 and ("%s (%d/%d)"):format(a.name, a.have, a.need) or a.name, item = a, lines = {},
			icon = a.icon } -- 3.2 (user): the challenge's icon left of its name
		for _, l in ipairs(a.lines) do e.lines[#e.lines + 1] = { text = l.text, more = l.more, extra = l.spot } end -- 3.2.2: a click: its waypoint
		out[#out + 1] = e
	end
	return out
end
local blocks = {
	{ key = "ownProfCollapsed", frameName = "ForeverTrackerPlusOwnProfessions", textSrc = "ProfessionsRecipeTracker",
		name = PROFESSIONS_TRACKER_HEADER_PROFESSION or "Professions", read = professionEntries,
		clicker = function(...) if api.ownRecipeClicker then api.ownRecipeClicker(...) end end,
		reset = function() if api.ownRecipeClickersReset then api.ownRecipeClickersReset() end end,
		done = function() if api.ownRecipeClickersDone then api.ownRecipeClickersDone() end end },
	{ key = "ownLegacyCollapsed", frameName = "ForeverTrackerPlusOwnLegacy", name = "Legacy Challenges", read = legacyEntries,
		clicker = function(parent, fs, item, spot) if api.ownLegacyClicker then api.ownLegacyClicker(parent, fs, item, spot) end end,
		reset = function() if api.ownLegacyClickersReset then api.ownLegacyClickersReset() end end,
		done = function() if api.ownLegacyClickersDone then api.ownLegacyClickersDone() end end },
	-- Battlegrounds (Battleground.lua, user): in a battleground, its timer bars (start, nodes, flags)
	{ key = "ownBgCollapsed", frameName = "ForeverTrackerPlusOwnBattlegrounds", name = "Battleground",
		read = function() return api.ownBattleground and api.ownBattleground() or {} end,
		clicker = function(...) if api.ownBgClicker then api.ownBgClicker(...) end end,
		reset = function() if api.ownBgClickersReset then api.ownBgClickersReset() end end,
		done = function() if api.ownBgClickersDone then api.ownBgClickersDone() end end },
	-- 3.2.6 To Train (Reminders.lua, user): the spells waiting at your class trainer, an X on each skips it
	{ key = "ownTrainCollapsed", frameName = "ForeverTrackerPlusOwnTrain", name = "To Train",
		read = function() return api.ownTrainEntries and api.ownTrainEntries() or {} end,
		clicker = function(...) if api.ownTrainClicker then api.ownTrainClicker(...) end end,
		reset = function() if api.ownTrainClickersReset then api.ownTrainClickersReset() end end,
		done = function() if api.ownTrainClickersDone then api.ownTrainClickersDone() end end },
}
for _, b in ipairs(blocks) do b.rows, b.h = {}, 0 end
local profBlock = blocks[1]
local function blocksHeight()
	local h = 0
	for _, b in ipairs(blocks) do if b.h > 0 then h = h + b.h + GUIDE_GAP end end
	return h
end
local function drawBlock(b, show)
	local entries = show and b.read() or {}
	b.reset()
	local n, y, ic = 0, 0, 0
	local host, header, rowsB = b.host, b.header, b.rows
	b.icons = b.icons or {}
	-- 3.3.4: a section that draws itself (Recipes.lua says how); no answer: the plain rows
	local drawer = T and api.sectionDrawers and api.sectionDrawers[b.key]
	local drawn, title, note = nil, nil, nil
	if drawer and (#entries == 0 or db[b.key]) then pcall(drawer) end
	if #entries > 0 then
		host:Show()
		styleButton(header)
		y = (header:GetHeight() or QUESTS_H) + 2
		if not db[b.key] then
			local hw = host:GetWidth()
			if not hw or hw <= 0 then hw = width() end
			if drawer then
				local ok, h, n1, t1 = pcall(drawer, host, hw, y, entries)
				if ok and type(h) == "number" then drawn, note, title = h, n1, t1 else pcall(drawer) end
				if not ok and api.ownSectionError then api.ownSectionError(b.key, h) end -- (tests)
			end
			local titleFont, lineFont = api.ownFont("title"), api.ownFont("line")
			local function line(font, x, text, r, g, bl)
				n = n + 1
				local fs = rowsB[n]
				if not fs then
					fs = host:CreateFontString(nil, "OVERLAY", "ForeverTrackerPlusFirstFont")
					fs:SetJustifyH("LEFT")
					rowsB[n] = fs
				end
				fs:SetFontObject(font)
				fs:SetWordWrap(db.wordWrap ~= false)
				fs:ClearAllPoints()
				fs:SetWidth(math.max(hw - x - PAD, 20))
				fs:SetPoint("TOPLEFT", host, "TOPLEFT", x, -y)
				fs:SetText(text)
				fs:SetTextColor(r, g, bl, 1)
				fs:SetAlpha(1) -- a timer bar hides its row's own text (Battleground.lua)
				fs:Show()
				y = y + fs:GetStringHeight() + ROW_GAP
				return fs
			end
			for i, e in ipairs(drawn and {} or entries) do
				if i > 1 then y = y + questGap() end
				-- an entry's icon (a Legacy Challenge's, user) left of its title, as the quest title icons: the title stays
				-- where it is (user: "shouldn't push the name to the right"); the icon sits in the room left of it
				local icon = e.icon
				if icon ~= nil and (type(icon) ~= "number" and type(icon) ~= "string" or (issecretvalue and issecretvalue(icon))) then icon = nil end
				local iconW = math.floor(14 * (tonumber(db.iconScale) or 1) + 0.5)
				local tc = e.color
				local fs = line(titleFont, PAD, e.title, tc and tc[1] or 1, tc and tc[2] or 0.82, tc and tc[3] or 0)
				if icon then
					ic = ic + 1
					local t = b.icons[ic]
					if not t then t = host:CreateTexture(nil, "ARTWORK"); b.icons[ic] = t end
					t:SetSize(iconW, iconW)
					t:ClearAllPoints()
					t:SetPoint("TOPRIGHT", fs, "TOPLEFT", -2, 1)
					if api.softIcon then api.softIcon(t, icon) else t:SetTexture(icon) end
					t:SetTexCoord(0.07, 0.93, 0.07, 0.93)
					t:Show()
				end
				b.clicker(host, fs, e.item)
				for _, l in ipairs(e.lines) do
					local c = (l.dim or l.more) and 0.6 or 0.85
					local lineFs = line(lineFont, math.max(PAD + OBJ_INDENT + (tonumber(db.objectiveX) or 0), 0), (l.more and "" or "- ") .. l.text, c, c, c)
					b.clicker(host, lineFs, e.item, l.extra)
					if l.bar then y = y + 6 end -- a timer bar (the reputation bar's look) is taller than its line
				end
			end
			y = y + (drawn or 0) + 2
		end
		if header.round then
			header.text:SetText(type(title) == "string" and title ~= "" and title or header.title or b.name)
			api.ownHeaderNote(b.key, note)
		end
	else
		host:Hide()
	end
	for i = n + 1, #rowsB do rowsB[i]:Hide() end
	for i = ic + 1, #b.icons do b.icons[i]:Hide() end
	b.done()
	b.h = y
	host:SetHeight(math.max(y, 1))
	return y
end
api.ownProfRowsForTests = function() return profBlock.rows, profBlock.host, profBlock.header end
api.ownBlocksForTests = function() return blocks end
api.ownRepHeaderForTests = function() return repHeader end

function applyCollapse()
	if not frame then return end
	local all, quests = db.ownAllCollapsed and true or false, db.ownQuestsCollapsed and true or false
	-- Phase 4b: the dungeon card (Dungeon.lua) at the very top, in a dungeon or raid (WoW Forever has no scenarios: the
	-- card is its instance section). The card sits on UIParent at our slot's place and holds nothing protected, so it
	-- is drawn in combat too; only our slot's height waits for the end of a fight (the guide's slot hangs under it).
	-- Phase 5: the tracked reputation bar (Reputation.lua) and the reminders row (Reminders.lua) under the card, in the
	-- same slot, as on the classic tracker. Each takes the room above it as its base (UIParent units).
	local base = 0
	local s = (cardHost:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
	if s <= 0 then s = 1 end
	-- 3.2.10: the Gold per Hour card (GoldFarm.lua) under the dungeon card (it shows only out in the world)
	for _, name in ipairs({ "layoutDungeonCard", "layoutGoldCard", "layoutTrackedReputation", "layoutReminders" }) do
		local layout = api[name]
		local anchor = (not all) and cardHost or nil
		-- the tracked reputation under its own "Reputation" header, which folds it away (user)
		if name == "layoutTrackedReputation" and repHeader then
			local shows = anchor and api.trackedReputationShown and api.trackedReputationShown()
			repHeader:SetShown(shows and true or false)
			if shows then
				repHeader:ClearAllPoints()
				repHeader:SetPoint("TOPLEFT", cardHost, "TOPLEFT", 0, -base / s)
				repHeader:SetPoint("TOPRIGHT", cardHost, "TOPRIGHT", 0, -base / s)
				styleButton(repHeader)
				if db.ownRepCollapsed then api.ownHeaderNote("ownRepCollapsed", "") end
				base = base + ((repHeader:GetHeight() or QUESTS_H) + 4) * s
				if db.ownRepCollapsed then anchor = nil end
			end
		end
		if layout then
			local ok, r = pcall(layout, anchor, base, frameAlpha())
			if ok and type(r) == "number" and r > 0 then base = base + r end
			-- 3.3.4 (user report: "now card wont show; no errors tho"): the dungeon card's error is said once in the chat
			if not ok and name == "layoutDungeonCard" and api.dungeonCardError then api.dungeonCardError(r, "be drawn") end
		end
	end
	local room = base > 0 and base / s or 0
	if lockedNow() then pendingLayout = true return end
	cardH = room
	cardHost:SetHeight(math.max(room, 1))
	local top, topGap = room > 0 and cardHost or mainHeader, room > 0 and -GUIDE_GAP or -2
	questsHeader:SetShown(not all)
	scroll:SetShown(not all and not quests)
	-- the guide's slot: as tall as the guide (it tells us), nothing when collapsed or without a guide
	local showGuide = not all and guideH > 0
	guideHost:SetShown(showGuide)
	guideHost:SetHeight(showGuide and guideH or 1)
	guideHost:ClearAllPoints()
	guideHost:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, topGap)
	guideHost:SetPoint("TOPRIGHT", top, "BOTTOMRIGHT", 0, topGap)
	questsHeader:ClearAllPoints()
	local above, gap = top, topGap
	if showGuide then above, gap = guideHost, -GUIDE_GAP end
	for _, b in ipairs(blocks) do
		b.host:ClearAllPoints()
		b.host:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, gap)
		b.host:SetPoint("TOPRIGHT", above, "BOTTOMRIGHT", 0, gap)
		if drawBlock(b, not all) > 0 then above, gap = b.host, -GUIDE_GAP end
	end
	questsHeader:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, gap)
	questsHeader:SetPoint("TOPRIGHT", above, "BOTTOMRIGHT", 0, gap)
	styleButton(mainHeader)
	styleButton(questsHeader)
	scroll:ClearAllPoints()
	scroll:SetPoint("TOPLEFT", questsHeader, "BOTTOMLEFT", PAD - LEFT_ROOM, -(tonumber(db.questsPadY) or 0) - 2)
	scroll:SetPoint("BOTTOMRIGHT", inner, "BOTTOMRIGHT", -PAD, PAD)
	updateScrollbar()
	layoutBackground()
	-- 3.3.3 (user: "Upcoming steps is hidden sometimes?"): a card or a block above the quests (Gold per Hour, To Train)
	-- grew, shrank, came or went: the guide has more or less room, so it lays itself out again. Nobody told it before:
	-- steps that did not fit stayed away after the room was back.
	local guideRoom = api.ownGuideRoom()
	if math.abs(guideRoom - (api.ownLastGuideRoom or guideRoom)) >= 0.5 and api.ownGuideChanged then api.ownGuideChanged() end
	api.ownLastGuideRoom = guideRoom
end
api.ownApplyCollapse = function() if frame then applyCollapse() end end

-- Phase 4: the guide section (Objectives/tracker/Tracker.lua) lives in guideHost. The guide asks how much room it has
-- (the frame less the headers and QUESTS_MIN for the quests) and says how tall it drew itself.
function api.ownGuideHost() return guideHost end
api.ownHeadersForTests = function() return mainHeader, questsHeader end
function api.ownGuideRoom()
	if not inner then return 0 end
	return math.max((inner:GetHeight() or 0) - HEADER_H - cardH - blocksHeight() - QUESTS_H - GUIDE_GAP - QUESTS_MIN, 0)
end
-- what the first upcoming step may take of the room kept for the quests (they scroll): one quest line stays
function api.ownGuideSpare() return QUESTS_MIN - 20 end
function api.ownCardHost() return cardHost end
-- the Quests header, for the dungeon card's header (same width, height and line: Dungeon.lua)
function api.ownQuestsHeaderFrame() return questsHeader end
function api.ownGuideCollapsed() return db and db.ownAllCollapsed and true or false end
function api.ownSetGuideHeight(h)
	h = math.max(tonumber(h) or 0, 0)
	if math.abs(h - guideH) < 0.5 then return end
	guideH = h
	if frame then applyCollapse() end
end
-- the main header's parts, for the guide's buttons (settings, guides) and its paused indicator (Header.lua)
function api.ownMainHeader()
	if not mainHeader then return nil end
	return { frame = mainHeader, Text = mainHeader.text, MinimizeButton = mainHeader.button }
end

---------------------------------------------------------------------------------------------------------------------
-- Frame: at the saved spot (db.pos), with the saved height, scale, layer, opacity and lock.
local function place()
	frame:ClearAllPoints()
	local pos = type(db.pos) == "table" and db.pos or { "CENTER", "CENTER", 0, 0 }
	frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
	local s = clamp(db.scale, 0.3, 3, 1)
	local h = (tonumber(db.height) and db.height > 0) and db.height or 500
	h = math.min(h, UIParent:GetHeight() or h)
	frame:SetSize(width() * s, h)
	inner:SetScale(s)
	inner:SetSize(width(), h / s)
	layoutBar()
end
local function applyLevel()
	local strata, level = "LOW", 1
	if api.layerFromValue and db.layer then strata, level = api.layerFromValue(db.layer) end
	frame:SetFrameStrata(strata)
	frame:SetFrameLevel(level)
end
local function applyAlpha()
	frame:SetAlpha(frameAlpha())
	child:SetAlpha(questAlpha())
end
-- 3.2.1: the combat fade (Core.lua) sets only the frame's alpha each frame
api.fadeTick = function() if frame then frame:SetAlpha(frameAlpha()) end end
-- every setting at once (fonts, place, layer, opacity, collapse, list)
local function refresh()
	if not frame then return end
	if api.ownApplyFonts then api.ownApplyFonts() end
	if lockedNow() then
		-- in combat with the guide's secure buttons inside: opacity and the list now, the rest after the fight
		pendingLayout = true
	else
		pendingLayout = false
		place()
		applyLevel()
		applyCollapse()
	end
	applyAlpha()
	markDirty()
	-- the guide section lays itself out again in its slot (its width and room may have changed)
	if api.ownGuideChanged then api.ownGuideChanged() end
end
api.ownRefresh = refresh
api.ownPlace = refresh

local function makeHandle()
	handle = CreateFrame("Frame", nil, frame)
	handle:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 0, 2)
	handle:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", 0, 2)
	handle:SetHeight(18)
	local bg = handle:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0.1, 0.5, 0.9, 0.5)
	local label = handle:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	label:SetPoint("CENTER")
	label:SetText("Quest tracker")
	handle:EnableMouse(true)
	handle:SetScript("OnEnter", function(self)
		self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
		GameTooltip:SetText("Quest tracker", 1, 0.82, 0)
		GameTooltip:AddLine("Drag to move. Right-click to lock it in place.", 1, 1, 1, true)
		GameTooltip:Show()
	end)
	handle:SetScript("OnLeave", function(self) if GameTooltip:GetOwner() == self then GameTooltip:Hide() end end)
	-- the frame follows the cursor through SetPoint (StartMoving is restricted in Forever, see Core.lua)
	local offset
	local function cursor()
		local s = UIParent:GetEffectiveScale()
		local x, y = GetCursorPosition()
		return x / s, y / s
	end
	handle:SetScript("OnMouseDown", function(_, button)
		if button == "RightButton" then if api.setLocked then api.setLocked(true) end return end
		if button ~= "LeftButton" or InCombatLockdown() then return end
		local left, top = frame:GetLeft(), frame:GetTop()
		if not (left and top) then return end
		local cx, cy = cursor()
		offset = { left - cx, top - cy }
		handle:SetScript("OnUpdate", function()
			local x, y = cursor()
			frame:ClearAllPoints()
			frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x + offset[1], y + offset[2])
		end)
	end)
	handle:SetScript("OnMouseUp", function()
		if not handle:GetScript("OnUpdate") then return end
		handle:SetScript("OnUpdate", nil)
		local left, top = frame:GetLeft(), frame:GetTop()
		if left and top then db.pos = { "TOPLEFT", "BOTTOMLEFT", left, top } end
		layoutBar()
	end)
	handle:SetShown(not db.locked)
end
function api.ownLockChanged() if handle then handle:SetShown(not db.locked) end end

local function build()
	if api.ownApplyFonts then api.ownApplyFonts() end
	frame = CreateFrame("Frame", "ForeverTrackerPlusOwn", UIParent)
	frame:SetClampedToScreen(false)
	inner = CreateFrame("Frame", nil, frame)
	inner:SetPoint("TOPLEFT")
	frame.inner = inner
	background = inner:CreateTexture(nil, "BACKGROUND", nil, -8)
	background:Hide()

	mainHeader = makeHeader(blizz and blizz.Header, HEADER_H, "All Objectives", "ownAllCollapsed")
	mainHeader:SetPoint("TOPLEFT", inner, "TOPLEFT", 0, 0)
	mainHeader:SetPoint("TOPRIGHT", inner, "TOPRIGHT", 0, 0)
	local qmod = _G.QuestObjectiveTracker
	questsHeader = makeHeader(qmod and qmod.Header, QUESTS_H, "Quests", "ownQuestsCollapsed")
	questsHeader:SetPoint("TOPLEFT", mainHeader, "BOTTOMLEFT", 0, -2)
	questsHeader:SetPoint("TOPRIGHT", mainHeader, "BOTTOMRIGHT", 0, -2)
	-- phase 4: the guide's slot between the main header and the Quests header (as Blizzard's tracker had it: the
	-- guide module right after the scenario, above the quests)
	-- phase 4b: the dungeon card's slot at the very top (as on the classic tracker: the card above the guide)
	cardHost = CreateFrame("Frame", "ForeverTrackerPlusOwnCard", inner)
	cardHost:SetPoint("TOPLEFT", mainHeader, "BOTTOMLEFT", 0, -2)
	cardHost:SetPoint("TOPRIGHT", mainHeader, "BOTTOMRIGHT", 0, -2)
	cardHost:SetHeight(1)
	-- the "Reputation" header over the tracked reputation bar (user), the Quests header's art, its own collapse
	repHeader = makeHeader(qmod and qmod.Header, QUESTS_H, REPUTATION or "Reputation", "ownRepCollapsed", cardHost, {})
	repHeader:Hide()
	guideHost = CreateFrame("Frame", "ForeverTrackerPlusOwnGuide", inner)
	guideHost:SetPoint("TOPLEFT", mainHeader, "BOTTOMLEFT", 0, -2)
	guideHost:SetPoint("TOPRIGHT", mainHeader, "BOTTOMRIGHT", 0, -2)
	guideHost:SetHeight(1)
	guideHost:Hide()
	-- phase 5 blocks: the Quests header's art (user: the line under Professions to match the other headers; Blizzard's
	-- Professions header art is narrower), each section's own header text when Blizzard has one
	for _, b in ipairs(blocks) do
		b.host = CreateFrame("Frame", b.frameName, inner)
		b.host:SetPoint("TOPLEFT", mainHeader, "BOTTOMLEFT", 0, -2)
		b.host:SetPoint("TOPRIGHT", mainHeader, "BOTTOMRIGHT", 0, -2)
		b.host:SetHeight(1)
		b.host:Hide()
		local src = b.textSrc and _G[b.textSrc]
		b.header = makeHeader(qmod and qmod.Header, QUESTS_H, b.name, b.key, b.host, src and src.Header or {})
		b.header:SetPoint("TOPLEFT", b.host, "TOPLEFT", 0, 0)
		b.header:SetPoint("TOPRIGHT", b.host, "TOPRIGHT", 0, 0)
	end

	scroll = CreateFrame("ScrollFrame", nil, inner)
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", onWheel)
	child = CreateFrame("Frame", nil, scroll)
	child:SetSize(1, 1)
	scroll:SetScrollChild(child)

	makeScrollbar()
	makeHandle()
	refresh()
end

---------------------------------------------------------------------------------------------------------------------
-- Events and settings
local EVENTS = { "QUEST_LOG_UPDATE", "QUEST_WATCH_LIST_CHANGED", "QUEST_ACCEPTED", "QUEST_REMOVED",
	"QUEST_TURNED_IN", "UNIT_QUEST_LOG_CHANGED", "ZONE_CHANGED", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD",
	"SUPER_TRACKING_CHANGED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED", "PLAYER_REGEN_ENABLED",
	"TRACKED_RECIPE_UPDATE", "BAG_UPDATE_DELAYED", "GET_ITEM_INFO_RECEIVED", -- Professions (phase 5)
	"CRITERIA_UPDATE", "CRITERIA_COMPLETE", "ACHIEVEMENT_EARNED" } -- Legacy Challenges (phase 5)
-- "by zone" sorts by distance: re-read every 15 s while you move (as ZoneSort does), not while standing still
-- 3.3.4: is another quest the nearest now (Extras.lua: only after a clear difference)? A look every 3 s, no layout
local MOVE_CHECK, NEAR_CHECK = 15, 3
local lastX, lastY
local function nearCheck()
	if not (T and frame and frame:IsShown() and scroll:IsShown()) or dirty then return end
	if not (api.nearestQuest and api.nearCardOn and api.nearCardOn()) then return end
	local ok, id = pcall(api.nearestQuest, openQuests)
	if ok and id ~= nearestShown then markDirty() end
end
api.ownNearCheck = nearCheck -- (tests)
local function moveCheck()
	if not (frame and db and db.zoneSort) or not frame:IsShown() then return end
	local x, y = api.playerWorldPos and api.playerWorldPos()
	if type(x) == "table" then x, y = x.x, x.y end
	if x and lastX and (x - lastX) ^ 2 + (y - lastY) ^ 2 < 400 then return end
	lastX, lastY = x, y
	-- only the order can change here: skip the full layout (the costly part) when it did not
	if dirty or not api.ownBuild then return end
	local ok, data = pcall(api.ownBuild)
	if ok and type(data) == "table" and orderKey(data) == lastOrder then return end
	markDirty()
end
local profQueued = false
-- the blocks above the quests, laid out again once on the next frame (in combat after it, as the rest)
local function blocksSoon()
	if profQueued then return end
	profQueued = true
	C_Timer.After(0, function()
		profQueued = false
		if lockedNow() then pendingLayout = true elseif frame then applyCollapse() end
	end)
end
api.ownLegacyChanged = blocksSoon -- Legacy.lua: tracked or untracked
api.ownTrainChanged = blocksSoon -- Reminders.lua: a trainer visit, a level, a spell learned or skipped
api.ownBgChanged = blocksSoon -- Battleground.lua: into or out of a battleground, a timer started or ended
local events = CreateFrame("Frame")
events:SetScript("OnEvent", ftpTimed("Tracker/Own/Frame", function(_, event)
	if event == "PLAYER_REGEN_ENABLED" then
		if pendingLayout then refresh() end
		return
	end
	-- Professions (phase 5): its own block, laid out on its own (item names arrive one by one: only while it shows)
	if event == "TRACKED_RECIPE_UPDATE" or event == "BAG_UPDATE_DELAYED" or event == "GET_ITEM_INFO_RECEIVED" then
		-- (performance) bag and item events only matter while the Professions block shows
		if event ~= "TRACKED_RECIPE_UPDATE" and profBlock.h <= 0 then return end
		blocksSoon()
		return
	end
	-- Legacy Challenges (phase 5): progress and finished ones (criteria change often: once per frame at most)
	if event == "CRITERIA_UPDATE" or event == "ACHIEVEMENT_EARNED" or event == "CRITERIA_COMPLETE" then
		if event == "CRITERIA_UPDATE" and blocks[2].h <= 0 then return end
		blocksSoon()
		return
	end
	if event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then
		if lockedNow() then pendingLayout = true else place() end
	end
	-- a new zone (into or out of a battleground): the guide checks whether it pauses
	if (event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA") and api.ownGuideChanged then
		api.ownGuideChanged()
	end
	-- 3.2.2 (third stutter report: stutters in Undercity): ZONE_CHANGED (a new sub-zone: many in a city) is
	-- quiet too; the zone filter and the folded zones are in the list's facts, so a real change still lays out
	markDirty(event == "QUEST_LOG_UPDATE" or event == "UNIT_QUEST_LOG_CHANGED" or event == "QUEST_WATCH_LIST_CHANGED"
		or event == "ZONE_CHANGED")
end))

-- Core's setters the settings window calls: after each, our frame takes the new values
local SETTERS = { "applyLayout", "applyExtras", "applyZoneHeaders", "applyProgressBars", "setTrackerAlpha",
	"applySituationAlpha", "applyBackground", "applyFont", "setFont", "setScrollbarWidth", "setScrollbarShown",
	"setScrollbarMouseover", "applyWrap", "applyWidth", "applyScale", "applyQuestsPad", "applyQuestScale", "applyLevel",
	"setMode", "setZoneFilter", "setZoneOrder", "sortNow", "resetPosition", "refreshQuests", "resetDefaults",
	"loadProfile" }
api.ownSetters = SETTERS -- for tests
local function hookSetters()
	for _, name in ipairs(SETTERS) do
		if type(api[name]) == "function" then hooksecurefunc(api, name, function() refresh() end) end
	end
end

ns.onLogin[#ns.onLogin + 1] = function()
	db = ns.db
	startHiding()
	build()
	hookSetters()
	for _, e in ipairs(EVENTS) do pcall(events.RegisterEvent, events, e) end
	if C_Timer.NewTicker then C_Timer.NewTicker(MOVE_CHECK, ftpTimed("Tracker/Own/Frame timer", moveCheck)) end
	if C_Timer.NewTicker then C_Timer.NewTicker(NEAR_CHECK, ftpTimed("Tracker/Own/Frame nearest", nearCheck)) end
	markDirty()
end
