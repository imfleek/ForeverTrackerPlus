-- R106-74: the tracked (watched) reputation at the top of the quest list, and the game's reputation bar hidden while
-- it is shown there (user). Quest list > "Tracked reputation at the top" (db.repTrack, on by default).
--
-- The row: the faction's name and its standing, and under them a progress bar (the objectives' bar, Extras.lua) with
-- the points in this standing. It sits in our tracker's top slot (Own/Frame.lua, under its "Reputation" header).
-- Clicking it opens the reputation window.
--
-- CONSTRAINT: the game's bar is only made see-through and deaf to the mouse (alpha 0, EnableMouse false), never hidden
-- or moved: the status bars sit in Blizzard's own layout (StatusTrackingBarManager in Retail-style clients,
-- ReputationWatchBar in Classic-style ones), and hiding them from an addon fights that layout.
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api
local db

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function num(v) return type(v) == "number" and not isSecret(v) and v or nil end
local function str(v) return type(v) == "string" and not isSecret(v) and v ~= "" and v or nil end

local function enabled() return db and db.repTrack ~= false end

-- the watched faction: name, standing label, reaction (1 hated .. 8 exalted), points in this standing and its size;
-- nil when none is watched
local function watched()
	local name, reaction, low, high, value, id
	if C_Reputation and C_Reputation.GetWatchedFactionData then
		local ok, d = pcall(C_Reputation.GetWatchedFactionData)
		if ok and type(d) == "table" then
			name, reaction, id = str(d.name), num(d.reaction), num(d.factionID)
			low, high, value = num(d.currentReactionThreshold), num(d.nextReactionThreshold), num(d.currentStanding)
		end
	end
	if not name and GetWatchedFactionInfo then
		local ok, n, r, mn, mx, v, fid = pcall(GetWatchedFactionInfo)
		if ok then name, reaction, low, high, value, id = str(n), num(r), num(mn), num(mx), num(v), num(fid) end
	end
	if not name then return nil end
	local label = reaction and str(_G["FACTION_STANDING_LABEL" .. reaction]) or nil
	if reaction and GetText then -- the gendered form where the language has one
		local ok, text = pcall(GetText, "FACTION_STANDING_LABEL" .. reaction, UnitSex and UnitSex("player"))
		if ok and str(text) then label = text end
	end
	local paragon, friend = false, false
	-- friendships (their own ranks) and paragon (points past exalted), where the client has them
	if id and C_GossipInfo and C_GossipInfo.GetFriendshipReputation then
		local ok, f = pcall(C_GossipInfo.GetFriendshipReputation, id)
		if ok and type(f) == "table" and num(f.friendshipFactionID) and f.friendshipFactionID > 0 then
			label, friend = str(f.reaction) or label, true
			low, value = num(f.reactionThreshold) or low, num(f.standing) or value
			high = num(f.nextThreshold) or value
		end
	end
	if id and C_Reputation and C_Reputation.IsFactionParagon and C_Reputation.GetFactionParagonInfo then
		local okP, isP = pcall(C_Reputation.IsFactionParagon, id)
		if okP and isP then
			local ok, cur, threshold = pcall(C_Reputation.GetFactionParagonInfo, id)
			cur, threshold = ok and num(cur), ok and num(threshold)
			if cur and threshold and threshold > 0 then
				low, value, high, paragon = 0, cur % threshold, threshold, true
			end
		end
	end
	local have, need = 0, 0
	if low and high and value then have, need = value - low, high - low end
	return { name = name, label = label or "", reaction = reaction or 4, have = have, need = need, paragon = paragon,
		friend = friend, value = value }
end
api.watchedReputation = watched

-- the game's reputation bar ---------------------------------------------------------------------------------------
local function isRepBar(bar)
	local mixin = _G.ReputationStatusBarMixin
	return type(bar) == "table" and mixin ~= nil and bar.Update ~= nil and bar.Update == mixin.Update
end

-- every frame to make see-through: Classic's ReputationWatchBar; in Retail-style clients the reputation bar, and its
-- whole container while the reputation bar is the only bar shown in it
local function gameRepFrames()
	local list = {}
	if _G.ReputationWatchBar then list[#list + 1] = _G.ReputationWatchBar end
	local manager = _G.StatusTrackingBarManager
	for _, container in ipairs(manager and type(manager.barContainers) == "table" and manager.barContainers or {}) do
		local rep, others = nil, false
		for _, bar in pairs(type(container.bars) == "table" and container.bars or {}) do
			if isRepBar(bar) then rep = bar
			elseif type(bar) == "table" and bar.IsShown and bar:IsShown() then others = true end
		end
		if rep then
			list[#list + 1] = rep
			if not others then list[#list + 1] = container end
		end
	end
	return list
end

local hidden = {}  -- [frame] = true while we keep it see-through
local hooked = {}
local busy = false
local function keepHidden(frame)
	if busy or not hidden[frame] then return end
	busy = true
	pcall(frame.SetAlpha, frame, 0)
	busy = false
end
local function hideGameBar(on)
	local now = {}
	if on then
		for _, f in ipairs(gameRepFrames()) do now[f] = true end
	end
	for f in pairs(hidden) do
		if not now[f] then
			hidden[f] = nil
			busy = true
			pcall(f.SetAlpha, f, 1)
			if f.EnableMouse and not InCombatLockdown() then pcall(f.EnableMouse, f, true) end
			busy = false
		end
	end
	for f in pairs(now) do
		hidden[f] = true
		if not hooked[f] then
			hooked[f] = true
			hooksecurefunc(f, "SetAlpha", keepHidden)
			if f.Show then hooksecurefunc(f, "Show", keepHidden) end
		end
		keepHidden(f)
		if f.EnableMouse and not InCombatLockdown() then pcall(f.EnableMouse, f, false) end
	end
end

-- the row -----------------------------------------------------------------------------------------------------------
local row, bar, nameText, standingText
local function createRow()
	row = CreateFrame("Frame", "ForeverTrackerPlusReputation", UIParent)
	row:EnableMouse(true)
	row:SetScript("OnMouseUp", function()
		if InCombatLockdown() then return end
		if ToggleCharacter then pcall(ToggleCharacter, "ReputationFrame") end
	end)
	row:SetScript("OnEnter", function(self)
		local w = watched()
		if not w then return end
		self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:AddLine(w.name, 1, 1, 1)
		GameTooltip:AddLine(w.label .. (w.need > 0 and ("  %d / %d"):format(w.have, w.need) or ""), 0.8, 0.8, 0.8)
		GameTooltip:AddLine("Click: the reputation window", 0.6, 0.6, 0.6)
		GameTooltip:Show()
	end)
	row:SetScript("OnLeave", function() GameTooltip:Hide() end)
	nameText = row:CreateFontString(nil, "OVERLAY", "ForeverTrackerPlusFirstFont")
	nameText:SetJustifyH("LEFT")
	nameText:SetWordWrap(false)
	standingText = row:CreateFontString(nil, "OVERLAY", "ForeverTrackerPlusFirstFont")
	standingText:SetJustifyH("RIGHT")
	for _, fs in ipairs({ nameText, standingText }) do
		fs:SetShadowOffset(1, -1)
		fs:SetShadowColor(0, 0, 0, 1)
	end
	bar = api.newProgressBar and api.newProgressBar(row)
end

local function fontOf(objectName, fallbackSize)
	local object = _G[objectName]
	if object and object.GetFont then
		local file, size, flags = object:GetFont()
		if file and size then return file, size, flags end
	end
	return STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", fallbackSize, ""
end

local newLook, newSizes -- (below)
local GAP = 3     -- between the name line and the bar
local BOTTOM = 8  -- under the bar, before the quests
local function rowHeight()
	if newLook() then
		local u, head, trailH, names = newSizes()
		return math.ceil(2 * u + head + 2 * u + trailH + u + names + BOTTOM)
	end
	local _, hSize = fontOf("ObjectiveTrackerHeaderFont", 14)
	local _, lSize = fontOf("ObjectiveTrackerLineFont", 12)
	local barH = api.progressBarSize and select(2, api.progressBarSize(lSize)) or (lSize + 3)
	return math.ceil(hSize + GAP + barH + BOTTOM), hSize, lSize, barH
end

-- 3.3.4: the row as in the concept art: the points still missing as a big number ("2,760 to Honored"), and the
-- standings as a trail: checks behind you, a ring that fills with the points at yours, the star at Exalted. A friendship
-- or a paragon chest has no such ranks: a bar. The points of this standing stand at the right of the "Reputation" header
-- (Frame.lua api.ownHeaderNote). Without the toolkits (api.trail, api.sectionKit) the row below draws as before.
local new -- { big, to, name, gain, trail, arc, half, bar, labels }
local STOPS = 5
function newLook() return api.trail and api.sectionKit and true or false end
local function newRow()
	local T, K = api.trail, api.sectionKit
	new = { labels = {} }
	for _, key in ipairs({ "big", "to", "name", "gain" }) do new[key] = K.newText(row) end
	new.trail = T.row(row)
	new.arc = T.arc(row, 30)
	new.pct = K.newText(new.arc)
	new.pct:SetPoint("CENTER")
	new.half = new.trail:CreateTexture(nil, "BORDER")
	new.bar = T.bar(row, 6)
	for i = 1, STOPS do new.labels[i] = K.newText(row) end
end
-- the room of the new row's parts: headline, trail, names
function newSizes()
	local K = api.sectionKit
	local u = K.unit()
	local _, title = K.font("title")
	local head = math.max(title * 2.3, title + 12 * u + 6 * u)
	return u, head, 30 * u, 13 * u
end
local function standingName(i, w)
	if i == w.reaction and w.label ~= "" then return w.label end
	local s = str(_G["FACTION_STANDING_LABEL" .. i])
	if GetText then
		local ok, text = pcall(GetText, "FACTION_STANDING_LABEL" .. i, UnitSex and UnitSex("player"))
		if ok and str(text) then s = text end
	end
	return s or ""
end
local function fillNew(w)
	local T, K = api.trail, api.sectionKit
	if not new then newRow() end
	local C = T.C
	local u, head, trailH = newSizes()
	local width, pad = row:GetWidth() or 200, K.PAD
	local top = 2 * u
	local missing = math.max(w.need - w.have, 0)
	local last = w.need <= 0 or (w.reaction >= 8 and not w.friend and not w.paragon)
	local fc = _G.FACTION_BAR_COLORS and _G.FACTION_BAR_COLORS[w.reaction]
	local own = fc and { fc.r, fc.g, fc.b } or C.label
	-- the headline
	local bigW = K.fit(new.big, "title", last and 1.7 or 2.3, last and w.label or K.number(missing), width * 0.5)
	K.color(new.big, C.big)
	new.big:ClearAllPoints()
	new.big:SetPoint("LEFT", row, "TOPLEFT", pad, -(top + head / 2))
	local tx = pad + bigW + 9 * u
	local room = width - pad - tx
	local to = last and "" or w.paragon and "to the next reward" or w.friend and "to the next rank"
		or ("to " .. standingName(w.reaction + 1, w))
	K.fit(new.to, "title", 1, to, room)
	K.color(new.to, C.head)
	K.fit(new.name, "line", 1, w.name, room)
	K.color(new.name, { 1, 0.82, 0 })
	for _, key in ipairs({ "to", "name" }) do new[key]:ClearAllPoints() end
	new.to:SetPoint("LEFT", row, "TOPLEFT", tx, -(top + head / 2 - 8 * u))
	new.name:SetPoint("LEFT", row, "TOPLEFT", tx, -(top + head / 2 + (last and 0 or 8 * u)))
	-- (where "+250" rises: the right end, under the headline)
	new.gain:ClearAllPoints()
	new.gain:SetPoint("TOPRIGHT", row, "TOPLEFT", width - pad, -(top + head / 2 + 6 * u))
	new.gain:SetText(" ")
	local y = top + head + 2 * u
	local share = w.need > 0 and math.min(math.max(w.have / w.need, 0), 1) or 1
	local ranks = not w.friend and not w.paragon
	new.trail:SetShown(ranks); new.half:SetShown(ranks and not last and share > 0)
	new.arc:SetShown(ranks and not last)
	new.bar:SetShown(not ranks)
	local mark, markText = new.bar, new.name
	if ranks then
		-- five of the eight standings: yours among them
		local from = w.reaction >= 4 and 4 or w.reaction == 3 and 2 or 1
		local list, at = {}, w.reaction - from + 1
		for i = 1, STOPS do
			list[i] = { state = (last or i < at) and "done" or i == at and "next" or "todo" }
		end
		if from + STOPS - 1 == 8 then list[STOPS].icon = K.ICONS .. "Star" end
		if last then list[STOPS].state, list[STOPS].color = "next", C.done end
		local inset, big, small = pad + 7 * u, 30 * u, 19 * u
		local len = width - 2 * inset
		new.trail:Set(list, len, { size = small, nextSize = big })
		new.trail:ClearAllPoints()
		new.trail:SetPoint("TOPLEFT", row, "TOPLEFT", inset, -y)
		local step = (len - big) / (STOPS - 1)
		if not last then
			new.arc:SetSize(big, big)
			new.arc:ClearAllPoints()
			new.arc:SetPoint("CENTER", new.trail.nodes[at], "CENTER")
			local level = new.trail.nodes[at]:GetFrameLevel() or 1 -- (over the stop, with its text)
			new.arc:SetFrameLevel(level + 2)
			new.arc.cd:SetFrameLevel(level + 3)
			new.arc:Set(share, C.done)
			K.fit(new.pct, "line", 0.8, ("%d%%"):format(math.floor(share * 100)), big - 8 * u)
			K.color(new.pct, C.big)
			-- the line to the next standing, as far as you are
			local seg = new.trail.lines[at]
			if seg then
				new.half:SetColorTexture(C.done[1], C.done[2], C.done[3], 1)
				new.half:ClearAllPoints()
				new.half:SetPoint("LEFT", seg, "LEFT")
				new.half:SetSize(math.max((seg:GetWidth() or 0) * share, 0.01), 2)
			end
		end
		for i = 1, STOPS do
			local fs = new.labels[i]
			local edge = (i == 1 or i == STOPS) and 2 * (inset + big / 2) - 2 or step + 6 * u
			K.fit(fs, "line", 0.8, standingName(from + i - 1, w), math.min(edge, step + 6 * u) - 4 * u)
			K.color(fs, i == at and own or C.label)
			fs:ClearAllPoints()
			fs:SetPoint("TOP", row, "TOPLEFT", inset + big / 2 + (i - 1) * step, -(y + trailH + u))
			fs:Show()
		end
		mark, markText = new.trail, new.labels[at]
	else
		new.bar:SetSize(width - 2 * pad, 6 * u)
		new.bar:ClearAllPoints()
		new.bar:SetPoint("TOPLEFT", row, "TOPLEFT", pad, -(y + trailH / 2 - 3 * u))
		new.bar:Set(share, w.paragon and C.hint or C.done)
		for i = 1, STOPS do new.labels[i]:SetShown(i == 1) end
		K.fit(new.labels[1], "line", 0.9, w.label, width - 2 * pad)
		K.color(new.labels[1], own)
		new.labels[1]:ClearAllPoints()
		new.labels[1]:SetPoint("TOPLEFT", row, "TOPLEFT", pad, -(y + trailH / 2 + 5 * u))
		markText = new.labels[1]
	end
	if api.ownHeaderNote then
		api.ownHeaderNote("ownRepCollapsed", w.need > 0 and (K.number(w.have) .. " / " .. K.number(w.need)) or "")
	end
	return mark, new.gain, markText
end

-- 3.2 (user): points gained on the same faction: "+250" rises from the bar (Animations.lua animFloat)
-- 3.2.1 (user): the standing went up (Friendly to Honored, or a friendship's next rank): a light runs along the bar
-- and the new standing's name pops (Animations.lua animStandingUp)
local lastRep -- 3.2: the faction and points shown last (the gain float)
local function moved(w, mark, gainAt, standing)
	local last = lastRep
	lastRep = { name = w.name, value = w.value, reaction = w.reaction, label = w.label }
	if not last or last.name ~= w.name then return end
	local gain = type(w.value) == "number" and type(last.value) == "number" and w.value - last.value or 0
	if gain > 0 and api.animFloat then api.animFloat(row, gainAt, ("+%d"):format(gain)) end
	local up = (type(w.reaction) == "number" and type(last.reaction) == "number" and w.reaction > last.reaction)
		or (last.label ~= w.label and gain > 0)
	if up and api.animStandingUp then api.animStandingUp(row, mark, standing) end
end
-- the texts and the bar from the watched faction (no layout: also safe in combat)
local function fill(w)
	if not row or not w then return end
	if newLook() then moved(w, fillNew(w)) return end
	local hFile, hSize, hFlags = fontOf("ObjectiveTrackerHeaderFont", 14)
	local lFile, lSize, lFlags = fontOf("ObjectiveTrackerLineFont", 12)
	nameText:SetFont(hFile, hSize, hFlags)
	standingText:SetFont(lFile, lSize, lFlags)
	nameText:SetText(w.name)
	nameText:SetTextColor(1, 0.82, 0)
	standingText:SetText(w.label)
	local c = _G.FACTION_BAR_COLORS and _G.FACTION_BAR_COLORS[w.reaction]
	if c then standingText:SetTextColor(c.r, c.g, c.b) else standingText:SetTextColor(0.8, 0.8, 0.8) end
	if bar and api.drawProgressBar then
		local width = row:GetWidth() or 200
		local _, _, _, barH = rowHeight()
		local have, need = w.have, w.need
		if need <= 0 then have, need = 1, 1 end -- the last standing: a full bar
		-- the fill in the standing's colour: red while hostile, yellow neutral, green friendly and up, blue past exalted
		local colour = w.paragon and "Blue" or (w.reaction <= 3 and "Red") or (w.reaction == 4 and "Yellow") or "Green"
		local file = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\BarFill" .. colour
		api.drawProgressBar(bar, nameText, 0, lFile, lSize, lFlags, have, need, "BOTTOMLEFT", width, barH, -GAP, "TOPLEFT",
			file)
		bar.text:SetText(w.need > 0 and ("%d / %d"):format(w.have, w.need) or w.label)
		moved(w, bar, bar.text, standingText)
	end
end

local shownFor -- the faction the row was laid out for (a change of shown / not shown lays the tracker out again)

-- Own/Frame.lua: the row's place in our top slot. anchor: the slot, base: the room above it in the slot (UIParent units),
-- alpha: the opacity. Returns the room it takes (UIParent units).
function api.layoutTrackedReputation(anchor, base, alpha)
	local w = enabled() and watched() or nil
	hideGameBar(w ~= nil)
	shownFor = w and w.name or false
	if not w or not anchor or not (anchor.IsShown and anchor:IsShown()) then
		if row then row:Hide() end
		return 0
	end
	if not row then createRow() end
	-- our tracker's top slot (Own/Frame.lua api.ownCardHost)
	local module = anchor
	local ui = UIParent:GetEffectiveScale()
	local s = (module and module.GetEffectiveScale and module:GetEffectiveScale() or anchor:GetEffectiveScale()) / ui
	local width = module and module.GetWidth and module:GetWidth() or (anchor:GetWidth() * anchor:GetEffectiveScale() / ui / s)
	local mLeft, aLeft = module and module.GetLeft and module:GetLeft(), anchor:GetLeft()
	local dx = (mLeft and aLeft) and ((mLeft * module:GetEffectiveScale() - aLeft * anchor:GetEffectiveScale()) / ui) or 0
	local h = rowHeight()
	row:SetScale(s)
	row:SetFrameStrata(anchor:GetFrameStrata())
	row:SetFrameLevel(anchor:GetFrameLevel() + 5)
	row:SetAlpha(alpha or 1)
	row:ClearAllPoints()
	row:SetPoint("TOPLEFT", anchor, "TOPLEFT", dx / s, -base / s)
	row:SetSize(width, h)
	if not newLook() then
		-- the standing at the right, level with the bottom of the name; the name up to it
		local _, hSize, lSize = rowHeight()
		standingText:ClearAllPoints()
		standingText:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, -math.max(hSize - lSize, 0))
		nameText:ClearAllPoints()
		nameText:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
		nameText:SetPoint("RIGHT", standingText, "LEFT", -6, 0)
	end
	row:Show()
	fill(w)
	return h * s
end

-- our own tracker: whether the row would show (its "Reputation" header shows with it, also while folded away)
function api.trackedReputationShown() return enabled() and watched() ~= nil end

function api.setRepTrack(on)
	db.repTrack = on and true or false
	if not db.repTrack then hideGameBar(false) end
	if api.applyLayout then api.applyLayout() end
end

ns.onLogin[#ns.onLogin + 1] = function()
	db = ns.db
	local frame = CreateFrame("Frame")
	for _, e in ipairs({ "UPDATE_FACTION", "PLAYER_ENTERING_WORLD" }) do pcall(frame.RegisterEvent, frame, e) end
	frame:SetScript("OnEvent", ftpTimed("Tracker/Reputation", function()
		local w = enabled() and watched() or nil
		if (w and w.name or false) ~= shownFor then
			-- a faction watched or unwatched: the strip's height changes
			if api.applyLayout then api.applyLayout() end
		else
			fill(w)
			hideGameBar(w ~= nil)
		end
	end))
	-- the game's bars laid out again: the reputation bar (or its container) see-through again if need be
	local manager = _G.StatusTrackingBarManager
	if manager and type(manager.UpdateBarsShown) == "function" then
		hooksecurefunc(manager, "UpdateBarsShown", function() if shownFor then hideGameBar(true) end end)
	end
end
