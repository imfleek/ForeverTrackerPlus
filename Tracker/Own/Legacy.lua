-- ForeverTrackerPlus: our own tracker, phase 5 (OWN_TRACKER_PLAN.md): tracked Legacy Challenges.
--
-- WoW Forever has Legacy Challenges, not achievements (user), and the game has no way to track one (user: "No track
-- option. Can we add option to?"). So we keep our own list: click a challenge on the Guides > Legacy page to track
-- it (Guides.lua), and Frame.lua draws the tracked ones in their own block above the quests: the name and its open
-- steps, with counts.
--
--   store     db.legacyTracked[<name-realm>] = { id, id, ... } (per character, in the order you tracked them), at
--             most MAX. A challenge you finish leaves the list by itself.
--   data      GetAchievementInfo / GetAchievementNumCriteria / GetAchievementCriteriaInfo (a Legacy Challenge is an
--             achievement with the legacy flag underneath; Guides.lua reads them the same way).
--   clicks    left: the Guides > Legacy page. Shift+left: stop tracking. Right: a menu with both.
--
-- RULE (tests/own_tracker_rules_test.lua): nothing here touches Blizzard's tracker; reads only.
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
-- 3.2: the character key with the surname (Core.lua api.playerKey); without it (tests) "Name-Realm"
local function playerKey(...)
	if ns.api.playerKey then return ns.api.playerKey(...) end
	local name, realm = UnitName and UnitName("player"), GetRealmName and GetRealmName()
	if type(name) ~= "string" or (issecretvalue and (issecretvalue(name) or issecretvalue(realm))) then return nil end
	return name .. "-" .. tostring(realm or "")
end
local api = ns.api

local MAX, MAX_LINES = 10, 6
local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function who() return playerKey() or "?" end -- 3.2: with the surname
local function store()
	local db = ns.db
	if not db then return {} end
	db.legacyTracked = type(db.legacyTracked) == "table" and db.legacyTracked or {}
	local k = who()
	if type(db.legacyTracked[k]) ~= "table" then db.legacyTracked[k] = {} end
	return db.legacyTracked[k]
end
local function changed()
	if api.ownLegacyChanged then api.ownLegacyChanged() end
	if api.legacyRefreshBoxes then api.legacyRefreshBoxes() end -- the Track boxes in Blizzard's window (below)
end

function api.legacyIsTracked(id)
	for _, v in ipairs(store()) do if v == id then return true end end
	return false
end
-- on: true / false; answers false (and says why) when the list is full
function api.legacySetTracked(id, on)
	local list = store()
	for i, v in ipairs(list) do
		if v == id then
			if on then return true end
			table.remove(list, i)
			changed()
			return true
		end
	end
	if not on then return true end
	if #list >= MAX then
		if DEFAULT_CHAT_FRAME then
			DEFAULT_CHAT_FRAME:AddMessage(("|cff33ff99ForeverTrackerPlus|r: you can track %d Legacy Challenges at once. Stop tracking one first."):format(MAX))
		end
		return false
	end
	list[#list + 1] = id
	changed()
	return true
end

local function try(fn, ...)
	if type(fn) ~= "function" then return false end
	return pcall(fn, ...)
end

-- 3.2.2 (user picked idea 8): where a step is, from LegacyForever's data (Tracker/LegacySpots.lua, GPL-3.0-or-later,
-- cjber). An open step with a place: the steps in your zone first, "(here)" after them; a click sets a waypoint to it.
-- (speed) a step's place is found once (string.find) and kept; your map is read once per draw.
local spotCache = {}
local function spotOf(aid, cid)
	if type(aid) ~= "number" or type(cid) ~= "number" or isSecret(cid) then return nil end
	local key = aid * 1000000 + cid
	local s = spotCache[key]
	if s ~= nil then return s or nil end
	s = false
	local data = ns.legacySpots
	if type(data) == "string" then
		local m, x, y = data:match(";" .. aid .. ":" .. cid .. ":(%d+):(%d+):(%d+);")
		if m then s = { map = tonumber(m), x = tonumber(x) / 1000, y = tonumber(y) / 1000 } end
	end
	spotCache[key] = s
	return s or nil
end
api.legacySpotOf = spotOf -- (tests)
local function playerMap()
	local ok, m = try(C_Map and C_Map.GetBestMapForUnit, "player")
	if ok and type(m) == "number" and not isSecret(m) then return m end
end

-- 3.3.4: yards from you (me: api.playerWorldPos) to a step's place; its place in the world is kept on it
local function yardsTo(me, spot)
	if not me then return nil end
	if spot.continent == nil then
		spot.continent = false
		if C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D then
			local ok, continent, pos = pcall(C_Map.GetWorldPosFromMapPos, spot.map, CreateVector2D(spot.x, spot.y))
			if ok and pos then
				local wx, wy = pos.x, pos.y
				if pos.GetXY then wx, wy = pos:GetXY() end
				if not (isSecret(continent) or isSecret(wx) or isSecret(wy)) and type(wx) == "number" and type(wy) == "number" then
					spot.continent, spot.wx, spot.wy = continent, wx, wy
				end
			end
		end
	end
	if not spot.continent or spot.continent ~= me.continent then return nil end
	return math.sqrt((spot.wx - me.x) ^ 2 + (spot.wy - me.y) ^ 2)
end
-- the steps in your zone first, the nearest first, else in their own order
local function stepBefore(p, q)
	if p.near ~= q.near then return p.near == true end
	if (p.yards ~= nil) ~= (q.yards ~= nil) then return p.yards ~= nil end
	if p.yards and q.yards and p.yards ~= q.yards then return p.yards < q.yards end
	return p.k < q.k
end

-- { { id, name, desc, icon, have, need, lines = { { text, spot, qty, req, step } }, steps = the open steps
-- with a place, the first first } }; finished ones leave the list
function api.ownLegacy()
	local out = {}
	local list = store()
	local me = #list > 0 and api.playerWorldPos and api.playerWorldPos() or nil
	local i = 1
	while i <= #list do
		local id = list[i]
		local ok, aid, name, _, done, _, _, _, desc, _, icon = try(GetAchievementInfo, id)
		if ok and aid and done then
			table.remove(list, i)
		else
			i = i + 1
			if ok and aid and type(name) == "string" and not isSecret(name) then
				local a = { id = id, name = name, desc = type(desc) == "string" and desc or nil, icon = icon,
					have = 0, need = 0, lines = {} }
				local okN, n = try(GetAchievementNumCriteria, id)
				local open, steps = 0, {}
				local here = playerMap()
				for k = 1, okN and tonumber(n) or 0 do
					local okC, cname, _, cdone, qty, req, _, _, _, _, cid = try(GetAchievementCriteriaInfo, id, k)
					if okC then
						a.need = a.need + 1
						if cdone then
							a.have = a.have + 1
						else
							open = open + 1
							local text = (type(cname) == "string" and cname ~= "" and not isSecret(cname)) and cname or a.desc or "?"
							qty, req = tonumber(qty), tonumber(req)
							if req and req > 1 and qty then text = ("%d/%d %s"):format(math.min(qty, req), req, text) end
							local spot = spotOf(id, cid)
							local near = (spot and here and spot.map == here) and true or false
							steps[#steps + 1] = { text = near and (text .. " |cff999999(here)|r") or text, name = text, spot = spot,
								near = near, k = k, yards = spot and yardsTo(me, spot) or nil,
								qty = req and qty and math.min(qty, req), req = req and req > 1 and qty and req or nil }
						end
					end
				end
				table.sort(steps, stepBefore)
				a.steps = {}
				for _, s in ipairs(steps) do if s.spot then a.steps[#a.steps + 1] = s end end
				for s = 1, math.min(#steps, MAX_LINES) do
					a.lines[s] = { text = steps[s].text, spot = steps[s].spot, qty = steps[s].qty, req = steps[s].req, step = steps[s] }
				end
				if open > MAX_LINES then a.lines[#a.lines + 1] = { text = ("and %d more"):format(open - MAX_LINES), more = true } end
				if a.need == 0 and a.desc then a.lines[1] = { text = a.desc } end
				out[#out + 1] = a
			end
		end
	end
	return out
end

---------------------------------------------------------------------------------------------------------------------
-- Clicks and tooltips
local function openPage()
	if api.openConfigTab then api.openConfigTab("legacy") end
end
local function onClick(self, button)
	if not self.legacyID then return end
	if button == "LeftButton" then
		if IsShiftKeyDown and IsShiftKeyDown() then api.legacySetTracked(self.legacyID, false)
		elseif self.spot and api.guideWaypoint then api.guideWaypoint(self.spot.map, self.spot.x, self.spot.y, self.title)
		else openPage() end
		return
	end
	if button == "RightButton" and api.contextMenu then
		local id, title = self.legacyID, self.title
		api.contextMenu(self, function(_, menu) -- our own menu (Menu.lua)
			menu:CreateTitle(title or "")
			menu:CreateButton("Open Legacy Challenges", openPage)
			menu:CreateButton("Stop tracking", function() api.legacySetTracked(id, false) end)
		end)
	end
end
api.ownLegacyClick = onClick -- for tests
local function onEnter(self)
	self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_LEFT")
	GameTooltip:SetText(self.title or "", 1, 1, 1, 1, true)
	if self.desc then GameTooltip:AddLine(self.desc, 1, 0.82, 0, true) end
	if self.need and self.need > 0 then
		GameTooltip:AddLine(("%d of %d steps done."):format(self.have or 0, self.need), 0.85, 0.85, 0.85, true)
	end
	GameTooltip:AddLine(self.spot and "Click: a waypoint to this step. Shift-click: stop tracking. Right-click: its menu."
		or "Click: open Legacy Challenges. Shift-click: stop tracking. Right-click: its menu.", 0.6, 0.6, 0.6, true)
	GameTooltip:Show()
end
local function onLeave(self)
	if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
end

local clickers, used = {}, 0
function api.ownLegacyClicker(parent, fs, a, spot)
	used = used + 1
	local b = clickers[used]
	if not b then
		b = CreateFrame("Button", nil, parent)
		b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		b:SetScript("OnClick", onClick)
		b:SetScript("OnEnter", onEnter)
		b:SetScript("OnLeave", onLeave)
		clickers[used] = b
	end
	if b.ftpParent ~= parent then b.ftpParent = parent; b:SetParent(parent) end -- (the section's own frame, or its block)
	b.legacyID, b.title, b.desc, b.have, b.need, b.spot = a.id, a.name, a.desc, a.have, a.need, spot
	b:ClearAllPoints()
	b:SetPoint("TOPLEFT", fs, "TOPLEFT")
	b:SetPoint("BOTTOMRIGHT", fs, "BOTTOMRIGHT")
	b:Show()
	return b
end
function api.ownLegacyClickersReset() used = 0 end
function api.ownLegacyClickersDone() for i = used + 1, #clickers do clickers[i]:Hide() end end

---------------------------------------------------------------------------------------------------------------------
-- 3.3.4: the section as in the concept art: the challenge's picture and name, the steps done as a big number, its steps
-- as a trail to the star, and the open steps, the nearest first with its yards
local MOST_STOPS = 16 -- more steps than this do not fit as stops: a bar
local view, lastPos
local shownSteps, shownMap = {}, nil -- the steps with a distance on screen; the map they were drawn on
local yardTicker
local function yardText(s)
	if s.yards then return ("%d yds"):format(math.floor(s.yards + 0.5)) end
	if s.near then return "in this zone" end
	local ok, info = try(C_Map and C_Map.GetMapInfo, s.spot.map)
	local name = ok and type(info) == "table" and info.name
	return type(name) == "string" and not isSecret(name) and name or ""
end
-- every 2 s, only while steps with a place show: the yards; another step is the nearest now, or another map: drawn again
local function yardTick()
	local me = view and view:IsVisible() and api.playerWorldPos and api.playerWorldPos()
	if not me then return end
	if lastPos and lastPos.continent == me.continent and (lastPos.x - me.x) ^ 2 + (lastPos.y - me.y) ^ 2 < 9 then return end
	lastPos = me
	if playerMap() ~= shownMap then changed() return end
	for _, a in ipairs(shownSteps) do
		for _, s in ipairs(a.steps) do s.yards = yardsTo(me, s.spot) end
		local first = a.steps[1]
		for _, s in ipairs(a.steps) do
			if s ~= first and stepBefore(s, first) and (not first.yards or s.yards and first.yards - s.yards > 10) then changed() return end
		end
		for _, s in ipairs(a.steps) do
			if s.fs then
				local text = yardText(s)
				if s.fs:GetText() ~= text then s.fs:SetText(text) end
			end
		end
	end
end
api.legacyYardTick = yardTick -- (tests)
local function yardsOn(on)
	if on and not yardTicker and C_Timer and C_Timer.NewTicker then
		yardTicker = C_Timer.NewTicker(2, ftpTimed("Tracker/Own/Legacy yards", yardTick))
	elseif not on and yardTicker then
		yardTicker:Cancel()
		yardTicker = nil
	end
end

api.sectionDrawers = api.sectionDrawers or {}
api.sectionDrawers.ownLegacyCollapsed = function(host, width, top, entries)
	local T, K = api.trail, api.sectionKit
	for i = #shownSteps, 1, -1 do shownSteps[i] = nil end
	if not host or not T or not K or not entries or #entries == 0 then
		if view then view:Hide() end
		yardsOn(false)
		return nil
	end
	view = view or K.view(host)
	view:Place(host, width, top)
	shownMap = playerMap()
	local p, u, C = view.pool, K.unit(), T.C
	local x, w = K.PAD, width - 2 * K.PAD
	local gap = api.ownQuestGap and api.ownQuestGap() or 10
	local y = 4 * u
	for i, e in ipairs(entries) do
		local a = e.item
		if i > 1 then y = y + gap end
		local start, size = y, 26 * u
		local icon = a.icon
		if type(icon) ~= "number" and type(icon) ~= "string" or isSecret(icon) then icon = K.ICONS .. "Map" end
		p:ring(size, x, y):Look({ size = size, icon = icon, ring = C.gold })
		-- one step with a count ("34/100 boars"): the count is the number
		local have, need = a.have, a.need
		local one = a.need == 1 and a.lines[1]
		if one and one.req then have, need = one.qty, one.req end
		local countW, right = 0, x + w
		if need > 1 then
			local small, sw = p:text("title", 0.95, " / " .. need, C.label)
			small:SetPoint("BOTTOMRIGHT", view, "TOPLEFT", right, -(y + size - 2 * u))
			local big, bw = p:text("title", need >= 1000 and 1.3 or 1.9, tostring(have), C.big)
			big:SetPoint("BOTTOMRIGHT", small, "BOTTOMLEFT", 0, -2 * u)
			countW = sw + bw + 8 * u
		end
		local tx = x + size + 7 * u
		local _, line = K.font("title")
		local h, fs = K.name(p, a.name, { 1, 0.82, 0 }, right - tx - countW, tx, y)
		if h <= line * 1.5 then -- one line: beside the middle of the picture
			fs:ClearAllPoints()
			fs:SetPoint("LEFT", view, "TOPLEFT", tx, -(y + size / 2))
		end
		y = y + math.max(size, h) + 6 * u
		if need > 1 then
			local star = 17 * u
			local len = w - star - 4 * u
			if need == a.need and need <= MOST_STOPS then
				local list = {}
				for k = 1, need do list[k] = { state = k <= have and "done" or k == have + 1 and "next" or "todo" } end
				local stop = math.min(12 * u, len / need * 0.72)
				local row = p:take("trail", T.row)
				row:Set(list, len, { size = stop, nextSize = math.min(stop * 1.4, 17 * u) })
				row:SetPoint("LEFT", view, "TOPLEFT", x, -(y + star / 2))
				p:rect(x + len - 1, y + star / 2 - 1, 6 * u, 2, C.line)
			else
				local bar = p:take("bar", T.bar)
				bar:SetSize(len, 4 * u)
				bar:SetPoint("LEFT", view, "TOPLEFT", x, -(y + star / 2))
				bar:Set(have / need)
			end
			p:picture(K.ICONS .. "Star", star, x + w - star, y)
			y = y + star + 5 * u
		end
		if api.ownLegacyClicker then api.ownLegacyClicker(view, p:area(x, start, w, y - start), a) end
		-- the open steps: those with a place side by side, then the rest
		local places, others, first = {}, {}, true
		for _, l in ipairs(a.lines) do
			local s = l.step
			if s and s.spot then
				local pin = 15 * u
				local fs1, w1 = p:text("line", 0.95, s.name, first and C.head or C.label, w - pin - 4 * u)
				local fs2, w2 = p:text("line", 0.88, yardText(s), first and C.big or C.quiet, w - pin - 4 * u)
				s.fs, first = fs2, false
				local iw = pin + 4 * u + math.max(w1, w2, 34 * u)
				places[#places + 1] = { w = iw, h = 26 * u, place = function(ix, iy)
					p:picture(K.TEX .. "MapPin", pin, ix, iy + 5 * u)
					fs1:SetPoint("LEFT", view, "TOPLEFT", ix + pin + 4 * u, -(iy + 7 * u))
					fs2:SetPoint("LEFT", view, "TOPLEFT", ix + pin + 4 * u, -(iy + 19 * u))
					if api.ownLegacyClicker then api.ownLegacyClicker(view, p:area(ix, iy, iw, 26 * u), a, s.spot) end
				end }
			elseif not (one and l == one and s and s.name == a.name) then
				others[#others + 1] = l
			end
		end
		if #places > 0 then
			y = K.flow(places, x, y, w, 10 * u, 4 * u) + 3 * u
			shownSteps[#shownSteps + 1] = a
		end
		for _, l in ipairs(others) do
			local text = l.step and l.step.text or l.text
			local fsL = p:text("line", 0.95, text, l.more and C.quiet or C.label, nil, x + 2 * u, y)
			local lh = 13 * u
			if K.textWidth(fsL) > w - 2 * u then
				if (ns.db or {}).wordWrap ~= false then
					fsL:SetWordWrap(true)
					fsL:SetWidth(w - 2 * u)
					lh = math.max(tonumber(fsL:GetStringHeight()) or 0, lh)
				else
					K.fit(fsL, "line", 0.95, text, w - 2 * u)
				end
			end
			if api.ownLegacyClicker then api.ownLegacyClicker(view, p:area(x, y, w, lh), a) end
			y = y + lh + 2 * u
		end
	end
	p:done()
	yardsOn(#shownSteps > 0)
	view:SetHeight(y)
	return y
end

---------------------------------------------------------------------------------------------------------------------
-- 3.2 (user: "Add a checkboxes to challenges on blizzard's legacy challenges window to be able track them"): a
-- "Track" box on each open challenge card in Blizzard's Legacy Challenges window (LegacySystemFrame, from the
-- load-on-demand Blizzard_LegacySystem). Its cards use LegacyChallengeTemplateMixin; their Init sets card.id (the
-- challenge) and card.completed, as achievement buttons do. We post-hook that Init (hooksecurefunc, before any card
-- is made: the cards copy the mixin when the window first shows) and give the card our own box, a child of the card.
-- Nothing of Blizzard's is changed; Blizzard's own Tracked box (it feeds Blizzard's tracker, which ours replaces) is
-- left alone.
local cards = {}
local function refreshBox(card)
	local box = card.ftpTrack
	if not box then return end
	local id = card.id
	local open = type(id) == "number" and not isSecret(id) and not card.completed
	box:SetShown(open and true or false)
	if open then box:SetChecked(api.legacyIsTracked(id)) end
end
local function boxClick(self)
	local card = self:GetParent()
	local id = card and card.id
	if type(id) ~= "number" or isSecret(id) then return end
	local want = self:GetChecked() and true or false
	if not api.legacySetTracked(id, want) then self:SetChecked(false) end
	if PlaySound and SOUNDKIT then
		local _ = (root.playSound or pcall)(PlaySound, want and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
	end
end
local function boxEnter(self)
	self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:SetText("Track in ForeverTrackerPlus", 1, 1, 1, 1, true)
	GameTooltip:AddLine("Shows this challenge and its open steps above your quests.", 1, 0.82, 0, true)
	GameTooltip:Show()
end
local function decorate(card)
	if type(card) ~= "table" or type(card.GetObjectType) ~= "function" then return end
	if not card.ftpTrack then
		local box = CreateFrame("CheckButton", nil, card, "UICheckButtonTemplate")
		box:SetSize(24, 24)
		box:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -16, 10)
		box:SetFrameLevel(card:GetFrameLevel() + 12)
		local label = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		label:SetPoint("RIGHT", box, "LEFT", -2, 1)
		label:SetText("Track")
		box.ftpLabel = label
		box:SetHitRectInsets(-((label:GetStringWidth() or 30) + 4), 0, 0, 0) -- the word clicks too
		box:SetScript("OnClick", boxClick)
		box:SetScript("OnEnter", boxEnter)
		box:SetScript("OnLeave", onLeave)
		card.ftpTrack = box
		cards[#cards + 1] = card
	end
	refreshBox(card)
end
api.legacyDecorateCard = decorate -- for tests
function api.legacyRefreshBoxes() for _, card in ipairs(cards) do refreshBox(card) end end

local hooked = false
local function hookLegacyWindow()
	if hooked then return true end
	local mixin = rawget(_G, "LegacyChallengeTemplateMixin")
	if type(mixin) ~= "table" or type(mixin.Init) ~= "function" then return false end
	hooked = true
	hooksecurefunc(mixin, "Init", function(card) pcall(decorate, card) end)
	return true
end
api.legacyHookWindow = hookLegacyWindow -- for tests
if not hookLegacyWindow() and CreateFrame then
	local f = CreateFrame("Frame")
	f:RegisterEvent("ADDON_LOADED")
	f:SetScript("OnEvent", ftpTimed("Tracker/Own/Legacy", function(self, _, name)
		if name == "Blizzard_LegacySystem" and hookLegacyWindow() then self:UnregisterEvent("ADDON_LOADED") end
	end))
end
