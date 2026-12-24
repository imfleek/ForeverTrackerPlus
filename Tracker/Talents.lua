-- Talent presets (3.3.2, user: "to the left of the searchbar, add a dropdown to select a talent preset ... As you level,
-- it should automatically fill in the next talent point, and ask the user to confirm every level").
-- A dropdown in the game's talent window, left of its search box, lists the builds for your class from Wowhead,
-- wowtbc.gg and WoWSims (Tracker/TalentBuilds.lua).
--   In the talent window: the points you have go into the preset's next talents, not learned yet: the game's own
--     "Apply Changes" button learns them, its undo button takes them back. Points placed here and not applied are
--     taken back when the window closes.
--   On a new level: a card names the next talent. "Apply Changes" learns it, "Not now" leaves the point.
--   3.3.4 (the user's concept art): under the talent window your build as a trail, the level on each planned talent, and
--     a list of the builds with their points in the three trees when you have none yet.
-- Nothing is ever learned without one of those two clicks.
-- WoW Forever keeps talents in the trait system: a talent is a node; C_Traits.PurchaseRank places a point and
-- C_ClassTalents.CommitConfig learns the placed ones (both refuse in combat).
-- db.talentPreset[character][talent group] = the build's key; each of the two dual spec groups has its own.
-- db.talentAsk == false: no popup on a new level. db.talentPresets == false: no dropdown and no popup.
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api

local POPUP = "FOREVERTRACKERPLUS_TALENTS"
local FIRST_LEVEL = 10 -- the first talent point
local SOURCES = { { "wowhead", "Wowhead" }, { "wowtbc", "wowtbc.gg" }, { "wowsims", "WoWSims" } }
local ALPHABET = "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"

local function say(msg) if ns.say then ns.say(msg) end end
local function on() return ns.db and ns.db.talentPresets ~= false end

local function classData()
	local _, class = UnitClass("player")
	return class and ns.talentBuilds and ns.talentBuilds[class]
end

-- the build with this key: { key, source, spec, name, order, guess = the guide gives no order }
local function buildByKey(key)
	local data = classData()
	for _, b in ipairs(data and data.builds or {}) do if b[1] == key then return b end end
end

-- a build's points in order, as talents { node ID, spell ID, ranks, name }
local function pointsOf(build)
	local data, out = classData(), {}
	for i = 1, #build[5] do
		local at = ALPHABET:find(build[5]:sub(i, i), 1, true)
		out[i] = at and data.talents[at] or nil
	end
	return out
end
api.talentBuildPoints = pointsOf

-- what is picked -------------------------------------------------------------------------------------------------
local function group()
	local f = C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup
	local ok, n = pcall(f or function() end)
	return ok and type(n) == "number" and n or 1
end

local function store(create)
	local db = ns.db
	if not db then return nil end
	if type(db.talentPreset) ~= "table" then
		if not create then return nil end
		db.talentPreset = {}
	end
	local key = api.playerKey and api.playerKey(db.talentPreset)
	if not key then return nil end
	if create and type(db.talentPreset[key]) ~= "table" then db.talentPreset[key] = {} end
	return db.talentPreset[key]
end

function api.talentPreset()
	local s = store()
	return type(s) == "table" and s[group()] and buildByKey(s[group()]) or nil
end

-- the trait system -----------------------------------------------------------------------------------------------
local function configID()
	local f = C_ClassTalents and C_ClassTalents.GetActiveConfigID
	local ok, id = pcall(f or function() end)
	return ok and id or nil
end

local function unspent(config)
	local ok, info = pcall(C_Traits.GetConfigInfo, config)
	local tree = ok and info and info.treeIDs and info.treeIDs[1]
	if not tree then return 0 end
	local ok2, list = pcall(C_Traits.GetTreeCurrencyInfo, config, tree, false)
	local c = ok2 and type(list) == "table" and list[1]
	return c and tonumber(c.quantity) or 0
end

-- free points of the talents in use; nil when the game gives no talents (Reminders.lua)
function api.talentUnspent()
	local config = C_Traits and configID()
	return config and unspent(config) or nil
end

local function node(config, id)
	local ok, info = pcall(C_Traits.GetNodeInfo, config, id)
	return ok and type(info) == "table" and info.ID ~= 0 and info or nil
end

local function canEdit()
	if InCombatLockdown() then return false end
	local f = C_ClassTalents and C_ClassTalents.CanEditTalents
	if not f then return true end
	local ok, can = pcall(f)
	return not ok or can and true or false
end

-- the preset's points you do not have yet, in order: { { talent, rank }, ... }; nil when the talents cannot be read
local function missing(config, build)
	local left, need, out = {}, {}, {}
	for _, t in ipairs(pointsOf(build)) do
		local id = t[1]
		if left[id] == nil then
			local info = node(config, id)
			if not info then return nil end
			left[id] = tonumber(info.ranksPurchased) or 0
		end
		need[id] = (need[id] or 0) + 1
		if need[id] > left[id] then out[#out + 1] = { t, need[id] } end
	end
	return out
end
api.talentMissing = function()
	local build, config = api.talentPreset(), configID()
	return build and config and missing(config, build) or nil
end

-- points you spent that the preset does not have
local function strayPoints(config, build)
	local want, stray = {}, 0
	for _, t in ipairs(pointsOf(build)) do want[t[1]] = (want[t[1]] or 0) + 1 end
	for _, t in ipairs(classData().talents) do
		local info = node(config, t[1])
		stray = stray + math.max(0, (info and tonumber(info.ranksPurchased) or 0) - (want[t[1]] or 0))
	end
	return stray
end

-- points placed by us and not learned yet: node IDs in order, and the config they are in
local placed, placedIn = {}, nil
local base = {} -- a node's points before ours: the game's undo button may have taken ours back already
local committing = false

-- put the points you have into the preset's next talents (not learned yet). Returns what was placed.
local function place()
	local build, config = api.talentPreset(), configID()
	if not (build and config) or committing or not canEdit() then return {} end
	if placedIn ~= config then placed, base, placedIn = {}, {}, config end
	local out, points = {}, unspent(config)
	if points < 1 then return out end
	local list = missing(config, build)
	-- a point whose talent is still closed (you spent points elsewhere) waits; the next ones may open its row
	local moved = true
	while points > 0 and moved and list and #list > 0 do
		moved = false
		for i, e in ipairs(list) do
			local before = node(config, e[1][1])
			local ok, done = pcall(C_Traits.PurchaseRank, config, e[1][1])
			if ok and done then
				table.remove(list, i)
				if base[e[1][1]] == nil then base[e[1][1]] = before and tonumber(before.ranksPurchased) or 0 end
				placed[#placed + 1], out[#out + 1] = e[1][1], e
				points, moved = points - 1, true
				break
			end
		end
	end
	return out
end

-- take back the points we placed and that were not learned (points you placed yourself stay)
-- 3.3.4: a point the game did not give back (a fight began) stays in the list and is taken back after the fight.
-- Forgotten, it stayed placed, and the next "Apply Changes" learned it too, also from another preset.
local function takeBack()
	if committing then return end
	local list, config, was = placed, placedIn, base
	placed, base = {}, {}
	if not config or #list == 0 or config ~= configID() then return end
	local stuck = {}
	for i = #list, 1, -1 do
		local id = list[i]
		local info = node(config, id)
		if info and (tonumber(info.ranksPurchased) or 0) > (was[id] or 0) then
			local ok, done = false, false
			if not InCombatLockdown() then ok, done = pcall(C_Traits.RefundRank, config, id) end
			if not (ok and done) then table.insert(stuck, 1, id); base[id] = was[id] end
		end
	end
	placed = stuck
end
api.talentPlace, api.talentTakeBack = place, takeBack

-- Legacy ranks can give the first point before level 10: the game's button knows
local function firstLevel()
	local b = rawget(_G, "PlayerSpellsMicroButton")
	local ok, level = pcall(b and b.GetTalentUnlockLevel or function() end, b)
	return ok and tonumber(level) or FIRST_LEVEL
end

-- The preset as a trail: every point not learned yet, in order, with the level you take it at. The points we placed
-- count as not learned. A point you could already spend belongs to a level behind you. Returns nil, or
-- { points = { { talent, rank, level } ... }, free = points to spend now, placed = ours, learned = the preset's points you have }
local function trailOf(config, build)
	local ours, staged, left, need, points, learned = {}, 0, {}, {}, {}, 0
	if placedIn == config then for _, id in ipairs(placed) do ours[id] = (ours[id] or 0) + 1 end end
	for _, t in ipairs(pointsOf(build)) do
		local id = t[1]
		if left[id] == nil then
			local info = node(config, id)
			if not info then return nil end
			local have = tonumber(info.ranksPurchased) or 0
			-- (the game's undo button may have taken ours back already)
			local mine = math.max(math.min(ours[id] or 0, have - (base[id] or 0)), 0)
			staged = staged + mine
			left[id] = have - mine
		end
		need[id] = (need[id] or 0) + 1
		if need[id] > left[id] then points[#points + 1] = { t, need[id] } else learned = learned + 1 end
	end
	local free = unspent(config) + staged
	local level = math.max(UnitLevel("player") or 0, firstLevel() - 1)
	for i, e in ipairs(points) do e[3] = level + i - free end
	return { points = points, free = free, placed = staged, learned = learned }
end
api.talentTrail = trailOf -- (tests)

-- the saved loadout the game's window has picked (a commit writes into it too), or nil
local function savedConfig(config)
	local S = C_SpecializationInfo
	local ok, id = pcall(function()
		local spec = S.GetSpecialization()
		return C_ClassTalents.GetLastSelectedSavedConfigID((S.GetSpecializationInfo(spec)))
	end)
	local starter = Constants and Constants.TraitConsts and Constants.TraitConsts.STARTER_BUILD_TRAIT_CONFIG_ID
	if not ok or id == config or id == starter then return nil end
	return id
end

local function spellIcon(id)
	local f = C_Spell and C_Spell.GetSpellTexture
	local ok, icon = pcall(f or function() end, id)
	return ok and icon and ("|T%s:16:16:0:0:64:64:5:59:5:59|t "):format(icon) or ""
end
local function spellPicture(id)
	local f = C_Spell and C_Spell.GetSpellTexture
	local ok, icon = pcall(f or function() end, id)
	return ok and icon or nil
end
-- the talent's name in the game's language
local function spellName(t)
	local f = C_Spell and C_Spell.GetSpellName
	local ok, name = pcall(f or function() end, t[2])
	return ok and type(name) == "string" and name ~= "" and name or t[4]
end
-- "Frostbite 2/3", one line per talent (two points in the same talent: its last rank)
local function names(list)
	local lines, at = {}, {}
	for _, e in ipairs(list) do
		local t = e[1]
		local text = ("%s|cffffffff%s|r %d/%d"):format(spellIcon(t[2]), spellName(t), e[2], t[3])
		if at[t[1]] then lines[at[t[1]]] = text else lines[#lines + 1] = text; at[t[1]] = #lines end
	end
	return lines
end

local function title(b) return ("%s - %s"):format(b[3], b[4]) end
local function sourceName(b) for _, s in ipairs(SOURCES) do if s[1] == b[2] then return s[2] end end return b[2] end

local LAST_LEVEL = 60
-- "21-23, 30" from sorted levels
local function ranges(levels)
	local out, i = {}, 1
	while i <= #levels do
		local j = i
		while levels[j + 1] == levels[j] + 1 do j = j + 1 end
		out[#out + 1] = j > i and ("%d-%d"):format(levels[i], levels[j]) or tostring(levels[i])
		i = j + 1
	end
	return table.concat(out, ", ")
end

-- the dropdown in the talent window --------------------------------------------------------------------------------
local dropdown
local function talentsFrame() local p = rawget(_G, "PlayerSpellsFrame"); return p and p.TalentsFrame end

local function inspecting(f)
	if not f.IsInspecting then return false end
	local ok, yes = pcall(f.IsInspecting, f)
	return ok and yes and true or false
end

local planSoon -- draws the planned talents again, below
local function refresh()
	if not dropdown then return end
	planSoon()
	local f = talentsFrame()
	dropdown:SetShown(on() and classData() ~= nil and not inspecting(f))
	local b = api.talentPreset()
	dropdown:OverrideText(b and title(b) or "Talent presets")
end
api.talentPresetRefresh = refresh

local function windowOpen() local f = talentsFrame(); return dropdown ~= nil and f ~= nil and f:IsVisible() and not inspecting(f) end

-- the window can show your other dual spec's talents: the preset's marks and tooltip lines are only for the active one
local function showsActive()
	if not windowOpen() then return false end
	local f = talentsFrame()
	if not f.GetConfigID then return true end
	local ok, id = pcall(f.GetConfigID, f)
	return not ok or id == nil or id == configID()
end

-- the plan (user: "Show a preview overlay over talents that are planned to be taken in the future. Add a little arrow
-- that shows the next talent being took"): a blue ring on each talent the preset still takes, with the level you take it
-- at under it (3.3.4, the concept art; was its rank), a gold ring and an arrow on the next one, an orange check on the
-- ones you have. Our own frames over the game's buttons; they take no clicks.
local marks, checks, arrow = {}, {}, nil
local BLUE, GOLD = { 0.38, 0.72, 1 }, { 1, 0.82, 0.3 }
local function markFrame(i, parent)
	if marks[i] then return marks[i] end
	local m = CreateFrame("Frame", nil, parent)
	m:EnableMouse(false)
	m.tint = m:CreateTexture(nil, "BACKGROUND")
	m.tint:SetPoint("CENTER")
	m.tint:SetSize(58, 58)
	m.tint:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Textures\\MarkerGlow")
	m.tint:SetBlendMode("ADD")
	m.ring = m:CreateTexture(nil, "ARTWORK")
	-- the level on a round dark plate at the talent's foot
	m.plate = {}
	for p = 1, 3 do m.plate[p] = m:CreateTexture(nil, "ARTWORK", nil, 7) end
	m.rank = m:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
	m.rank:SetPoint("CENTER", m, "BOTTOM", 0, -1)
	marks[i] = m
	return m
end
local PLATE_H = 16
local function setPlate(m, text, c, dark)
	m.rank:SetText(text)
	local w = math.max(math.ceil(m.rank.GetStringWidth and m.rank:GetStringWidth() or 0) + 2, 4)
	for p, t in ipairs(m.plate) do
		t:SetShown(text ~= "")
		t:ClearAllPoints()
		if p == 2 then
			t:SetColorTexture(1, 1, 1, 1)
			t:SetSize(w, PLATE_H)
			t:SetPoint("CENTER", m.rank, "CENTER")
		else -- half a circle at each end
			t:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Textures\\CircleHD")
			t:SetTexCoord(p == 1 and 0 or 0.5, p == 1 and 0.5 or 1, 0, 1)
			t:SetSize(PLATE_H / 2, PLATE_H)
			t:SetPoint(p == 1 and "RIGHT" or "LEFT", m.plate[2], p == 1 and "LEFT" or "RIGHT")
		end
		if dark then t:SetVertexColor(0.055, 0.059, 0.071, 0.95) else t:SetVertexColor(c[1], c[2], c[3], 1) end
	end
	if dark then m.rank:SetTextColor(c[1], c[2], c[3]) else m.rank:SetTextColor(0.1, 0.07, 0.035) end
end
local function checkMark(i, parent)
	if checks[i] then return checks[i] end
	local c = CreateFrame("Frame", nil, parent)
	c:EnableMouse(false)
	c:SetSize(16, 16)
	local t = c:CreateTexture(nil, "OVERLAY")
	t:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Textures\\TrailCheck")
	t:SetAllPoints()
	checks[i] = c
	return c
end
local function nextArrow(parent)
	if arrow then return arrow end
	arrow = CreateFrame("Frame", nil, parent)
	arrow:EnableMouse(false)
	arrow:SetSize(24, 24)
	local t = arrow:CreateTexture(nil, "OVERLAY")
	t:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Textures\\DirArrow") -- it points up
	t:SetRotation(math.pi / 2) -- (now left: it stands at the talent's right side)
	t:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 1)
	t:SetAllPoints()
	return arrow
end
local function arrowMoves(yes)
	if yes and not arrow.bob then
		arrow.bob = arrow:CreateAnimationGroup()
		arrow.bob:SetLooping("BOUNCE")
		local a = arrow.bob:CreateAnimation("Translation")
		a:SetOffset(5, 0); a:SetDuration(0.6); a:SetSmoothing("IN_OUT")
	end
	if arrow.bob then if yes then arrow.bob:Play() else arrow.bob:Stop() end end
end
local function hidePlan()
	for _, m in ipairs(marks) do m:Hide() end
	for _, c in ipairs(checks) do c:Hide() end
	if arrow then arrowMoves(false); arrow:Hide() end
end
local drawStrip, hideStrip -- the trail under the window, below
local function plan()
	hidePlan()
	hideStrip()
	if not on() or ns.db.talentPlan == false or not showsActive() then return end
	local preset, config = api.talentPreset(), configID()
	local list = preset and config and missing(config, preset)
	local trail = list and trailOf(config, preset)
	if not trail then return end
	drawStrip(trail)
	local f = talentsFrame()
	local parent = f.ButtonsParent or f
	local levels, waits, ids = {}, {}, {}
	for _, e in ipairs(trail.points) do
		local id = e[1][1]
		waits[id] = true
		levels[id] = levels[id] or {}
		if e[3] <= LAST_LEVEL then table.insert(levels[id], e[3]) end
	end
	local n = 0
	for _, t in ipairs(pointsOf(preset)) do
		local id = t[1]
		local b = not waits[id] and f.nodeIDToButton and f.nodeIDToButton[id]
		if b then -- learned, as far as the build wants it
			waits[id] = true
			n = n + 1
			local c = checkMark(n, parent)
			c:SetFrameLevel(b:GetFrameLevel() + 6)
			c:ClearAllPoints()
			c:SetPoint("CENTER", b, "BOTTOMRIGHT", -3, 3)
			c:Show()
		end
	end
	local seen = {}
	for _, e in ipairs(list) do
		local id = e[1][1]
		if not seen[id] then seen[id] = true; ids[#ids + 1] = id end
	end
	for i, id in ipairs(ids) do
		local b = f.nodeIDToButton and f.nodeIDToButton[id]
		if b then
			local m, c = markFrame(i, parent), i == 1 and GOLD or BLUE
			local level = b:GetFrameLevel() + 5
			m:SetFrameLevel(level)
			m:ClearAllPoints()
			m:SetAllPoints(b)
			-- the button's own border in our colour: it has the talent's shape (square or round)
			local border = b.StateBorder
			local atlas = border and border.GetAtlas and border:GetAtlas()
			m.ring:SetShown(atlas ~= nil)
			if atlas then
				m.ring:SetAtlas(atlas:find("circle", 1, true) and "talents-node-circle-gray" or "talents-node-square-gray")
				m.ring:ClearAllPoints()
				m.ring:SetAllPoints(border)
				m.ring:SetVertexColor(c[1], c[2], c[3], 1)
			end
			m.tint:SetVertexColor(c[1], c[2], c[3], 0.35)
			-- taken in two goes: the first levels and a "+" (the tooltip has them all), so it stays off its neighbour
			setPlate(m, (ranges(levels[id] or {}):gsub(",.*", "+")), c, i > 1)
			m:Show()
			if i == 1 then
				local a = nextArrow(parent)
				a:SetFrameLevel(level + 50) -- over the talent in the row above
				a:ClearAllPoints()
				a:SetPoint("LEFT", b, "RIGHT", 4, 0)
				a:Show()
				arrowMoves(api.animOn ~= nil and api.animOn("talentarrow") and true or false)
			end
		end
	end
end

-- the build as a trail under the talent window (the concept art): what you have, the next talent with a glow, the ones
-- after it with their levels. Our own frame, a child of the talents page so it comes and goes with it; nothing of the
-- game's window is moved. It never covers the window (its "Apply Changes" is at the bottom): under it when there is
-- room, else above it, else a low row without names, else not at all.
local STRIP_W, STRIP_H, STRIP_LOW, STOP_W = 800, 132, 60, 88
local strip
-- texts in the player's font (Settings > Text and font); restyle: the font was changed since
local ownTexts, ownFont = {}, nil
local function ownText(parent, object, scale, c)
	local fs = parent:CreateFontString(nil, "OVERLAY", object)
	local file, size, flags = fs:GetFont()
	if size then
		ownTexts[#ownTexts + 1] = { fs, file, size * (scale or 1), flags or "" }
		fs:SetFont(ownFont or file, size * (scale or 1), flags or "")
	end
	if c then fs:SetTextColor(c[1], c[2], c[3]) end
	return fs
end
local function restyle()
	local now = api.fontPath and api.fontPath() or nil
	if now == ownFont then return end
	ownFont = now
	for _, e in ipairs(ownTexts) do e[1]:SetFont(now or e[2], e[3], e[4]) end
end
local function stopEnter(self)
	if not self.talent then return end
	GameTooltip:SetOwner(self, "ANCHOR_TOP")
	if not (GameTooltip.SetSpellByID and pcall(GameTooltip.SetSpellByID, GameTooltip, self.talent[2])) then
		GameTooltip:SetText(spellName(self.talent))
	end
	GameTooltip:Show()
end
-- consecutive points in one talent are one stop: { talent, rank from, rank to, levels }
local function stopsOf(trail)
	local out = {}
	for _, e in ipairs(trail.points) do
		local last = out[#out]
		if not last or last.talent ~= e[1] then
			last = { talent = e[1], levels = {} }
			out[#out + 1] = last
		end
		if e[3] <= LAST_LEVEL then last.levels[#last.levels + 1] = e[3] end
	end
	return out
end
api.talentStops = stopsOf -- (tests)
local function buildStrip(f)
	local T = api.trail
	strip = CreateFrame("Frame", nil, f)
	strip:SetFrameLevel((f:GetFrameLevel() or 1) + 20)
	strip:EnableMouse(true) -- (clicks do not go through to the world)
	strip.card = T.card(strip)
	strip.row = T.row(strip)
	strip.top, strip.names = {}, {}
	strip.line = ownText(strip, "GameFontHighlightSmall", 1, T.C.label)
	strip.line:SetPoint("BOTTOM", 0, 8)
	return strip
end
function hideStrip() if strip then strip:Hide() end end
-- where it stands: "below" or "above", and its height; nil: no room
local function stripPlace(window)
	local k = window:GetEffectiveScale() or 1
	local bottom, top = window:GetBottom(), window:GetTop()
	if not (bottom and top) then return "below", STRIP_H end
	local above = (UIParent:GetHeight() or 0) * (UIParent:GetEffectiveScale() or 1) / k - top
	for _, h in ipairs({ STRIP_H, STRIP_LOW }) do
		if bottom >= h + 4 then return "below", h end
		if above >= h + 4 then return "above", h end
	end
end
api.talentStripPlace = stripPlace -- (tests)
function drawStrip(trail)
	local T, f = api.trail, talentsFrame()
	local window = rawget(_G, "PlayerSpellsFrame")
	if not T or not f or not window or not window.GetBottom then return end
	local side, h = stripPlace(window)
	if not side then return end
	restyle()
	local s = strip or buildStrip(f)
	local w = math.min(STRIP_W, window:GetWidth() or STRIP_W)
	s:ClearAllPoints()
	if side == "below" then s:SetPoint("TOP", window, "BOTTOM", 0, -4) else s:SetPoint("BOTTOM", window, "TOP", 0, 4) end
	s:SetSize(w, h)
	s.card(w, h)
	-- the stops: what you have, then as many talents as fit, then how many more
	local all, nodes, tops, names, talents = stopsOf(trail), {}, {}, {}, {}
	local function add(state, icon, text, top, name, talent)
		local i = #nodes + 1
		nodes[i] = { state = state, icon = icon, text = text, color = state == "next" and T.C.big or nil }
		tops[i], names[i], talents[i] = top, name, talent or false
	end
	if trail.learned > 0 then
		local to = trail.points[1] and trail.points[1][3] - 1 or math.min(UnitLevel("player") or LAST_LEVEL, LAST_LEVEL)
		local from = firstLevel()
		add("done", nil, nil, to > from and ("%d-%d"):format(from, to) or to == from and tostring(to) or "",
			("%d point%s learned"):format(trail.learned, trail.learned == 1 and "" or "s"))
	end
	local fit = math.max(math.floor(w / STOP_W) - #nodes, 2)
	local shown = #all > fit and fit - 1 or #all
	for i = 1, shown do
		local stop = all[i]
		add(i == 1 and "next" or "todo", spellPicture(stop.talent[2]), nil, ranges(stop.levels), spellName(stop.talent), stop.talent)
	end
	if shown < #all then
		local first, last = all[shown + 1].levels[1], nil
		for i = shown + 1, #all do last = all[i].levels[#all[i].levels] or last end
		add("todo", nil, "+" .. (#all - shown), first and last and (first < last and ("%d-%d"):format(first, last) or tostring(first)) or "",
			(#all - shown) .. " more stop" .. (#all - shown == 1 and "" or "s"))
	end
	local full = h == STRIP_H
	local each = w / math.max(#nodes, 1)
	local size, nextSize = full and 34 or 26, full and 46 or 34
	-- the row's ends are half of its biggest stop in from its sides (Trail.lua)
	s.row:Set(nodes, math.max(w - each + nextSize, nextSize), { size = size, nextSize = nextSize, thick = 3 })
	s.row:ClearAllPoints()
	s.row:SetPoint("CENTER", s, "TOP", 0, full and -50 or -36)
	for i, stop in ipairs(s.row.nodes) do
		local top, name = s.top[i], s.names[i]
		if not top then
			top, name = ownText(s, "GameFontHighlightSmall", 1.05), ownText(s, "GameFontHighlightSmall")
			s.top[i], s.names[i] = top, name
			stop:EnableMouse(true)
			stop:SetScript("OnEnter", stopEnter)
			stop:SetScript("OnLeave", function() GameTooltip:Hide() end)
			top:SetWordWrap(false)
			if name.SetMaxLines then name:SetMaxLines(2) end
		end
		local node = nodes[i]
		top:SetShown(node ~= nil)
		name:SetShown(node ~= nil and full)
		if node then
			stop.talent = talents[i] or nil
			if node.state ~= "done" then stop.pic:SetAlpha(1) end -- (planned talents stay easy to tell apart)
			local c = node.state == "next" and T.C.big or node.state == "done" and T.C.done or talents[i] and BLUE or T.C.quiet
			top:SetText(tops[i])
			top:SetTextColor(c[1], c[2], c[3])
			top:ClearAllPoints()
			top:SetPoint("BOTTOM", stop, "CENTER", 0, nextSize / 2 + 3)
			local nc = node.state == "next" and T.C.head or T.C.label
			name:SetText(names[i])
			name:SetTextColor(nc[1], nc[2], nc[3])
			name:SetWidth(math.max(each - 6, 40))
			name:ClearAllPoints()
			name:SetPoint("TOP", stop, "CENTER", 0, -(nextSize / 2 + 4))
		end
	end
	s.line:SetShown(full)
	if #all == 0 then
		s.line:SetText("|cff73f273You have every talent of this build.|r")
	elseif trail.placed > 0 then
		s.line:SetText(("|cfff4c654%d point%s placed.|r Nothing is learned until you click \"Apply Changes\"."):format(trail.placed,
			trail.placed == 1 and "" or "s"))
	else
		s.line:SetText("")
	end
	s:Show()
end
api.talentStrip = function() return strip end -- (tests)

local planWaits = false
function planSoon() -- many talents can change at once: draw once
	if planWaits or not dropdown then return end
	planWaits = true
	C_Timer.After(0.05, function() planWaits = false; plan() end)
end

-- a gold glow on each talent the preset just filled in (user: "Yes, add the glow"; Animations: "talentglow"). Our own
-- frames over the game's talent buttons: they swell and fade once, then wait for the next time.
local glows = {}
local function glowFrame(i, f)
	if glows[i] then return glows[i] end
	local g = CreateFrame("Frame", nil, f)
	g:EnableMouse(false)
	g:SetFrameLevel(f.SearchBox:GetFrameLevel())
	local t = g:CreateTexture(nil, "OVERLAY")
	t:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Textures\\MarkerGlow")
	t:SetBlendMode("ADD")
	t:SetVertexColor(1, 0.82, 0.3, 1)
	t:SetAllPoints()
	g:Hide()
	g.anim = g:CreateAnimationGroup()
	local function alpha(order, from, to, duration)
		local a = g.anim:CreateAnimation("Alpha")
		a:SetOrder(order); a:SetFromAlpha(from); a:SetToAlpha(to); a:SetDuration(duration)
	end
	alpha(1, 0, 1, 0.25)
	alpha(2, 1, 0, 0.9)
	g.anim:SetScript("OnFinished", function() g:Hide() end)
	glows[i] = g
	return g
end
local function hideGlows() for _, g in ipairs(glows) do g.anim:Stop(); g:Hide() end end
local function glow(list)
	if #list == 0 or not api.animOn or not api.animOn("talentglow") then return end
	-- a moment later: the window may still be making its talent buttons
	C_Timer.After(0.1, function()
		if not showsActive() then return end
		hideGlows()
		local f, seen, n = talentsFrame(), {}, 0
		for _, e in ipairs(list) do
			local id = e[1][1]
			local b = not seen[id] and f.nodeIDToButton and f.nodeIDToButton[id]
			seen[id] = true
			if b then
				n = n + 1
				local g = glowFrame(n, f)
				g:ClearAllPoints()
				g:SetPoint("TOPLEFT", b, "TOPLEFT", -20, 20)
				g:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 20, -20)
				g:Show()
				g.anim:Play()
			end
		end
	end)
end

local prompt -- the level-up window with the preset menu, below
local ask, hidePopup
local function pick(key)
	takeBack() -- the last preset's points that were not learned
	local s = store(true)
	if not s then return end
	s[group()] = key
	hidePopup() -- it names the last preset's talents
	refresh()
	local build = api.talentPreset()
	if not build then return end
	if prompt then prompt:Hide() end
	if not windowOpen() then -- picked in the level-up window: ask for its talents now
		if not ask() then say(("Talent preset: %s (%s)."):format(title(build), sourceName(build))) end
		return
	end
	local done = place()
	glow(done)
	if #done > 0 then
		say(("%s (%s): %d point%s placed. Click \"Apply Changes\" to learn %s."):format(title(build), sourceName(build), #done,
			#done == 1 and "" or "s", #done == 1 and "it" or "them"))
	end
end
api.talentPick = pick

local function menu(_, rootMenu)
	if rootMenu.SetTag then rootMenu:SetTag("MENU_FOREVERTRACKERPLUS_TALENTS") end
	local data = classData()
	if not data then return end
	local function picked(key)
		local b = api.talentPreset()
		return (b and b[1] or nil) == key
	end
	rootMenu:CreateRadio("No preset", function() return picked(nil) end, function() pick(nil) end)
	for _, s in ipairs(SOURCES) do
		local sub, spec
		for _, b in ipairs(data.builds) do
			if b[2] == s[1] then
				sub = sub or rootMenu:CreateButton(s[2])
				if b[3] ~= spec then spec = b[3]; sub:CreateTitle(spec) end
				local key = b[1]
				sub:CreateRadio(b[4], function() return picked(key) end, function() pick(key) end)
			end
		end
	end
	rootMenu:CreateDivider()
	rootMenu:CreateCheckbox("Show planned talents", function() return ns.db.talentPlan ~= false end,
		function() ns.db.talentPlan = ns.db.talentPlan == false; refresh() end)
	rootMenu:CreateCheckbox("Ask at each new level", function() return ns.db.talentAsk ~= false end,
		function() ns.db.talentAsk = ns.db.talentAsk == false end)
end

local function tooltip(self)
	GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
	local b, config = api.talentPreset(), configID()
	if not b or not config then
		GameTooltip:SetText("Talent presets")
		GameTooltip:AddLine("Pick a build from a guide. Your points go into its next talents. You click \"Apply Changes\" to learn them.", 1, 1, 1, true)
	else
		GameTooltip:SetText(title(b))
		GameTooltip:AddLine("From " .. sourceName(b), 0.7, 0.7, 0.7)
		local list = missing(config, b)
		if list and #list == 0 then
			GameTooltip:AddLine("You have every talent of this build.", 0.3, 1, 0.3, true)
		elseif list then
			GameTooltip:AddLine("Next talents:")
			local next5 = {}
			for i = 1, math.min(5, #list) do next5[i] = list[i] end
			for _, line in ipairs(names(next5)) do GameTooltip:AddLine(line) end
		end
		local stray = strayPoints(config, b)
		if stray > 0 then
			GameTooltip:AddLine(("%d of your points %s not in this build. A class trainer can reset your talents."):format(stray,
				stray == 1 and "is" or "are"), 1, 0.6, 0.2, true)
		end
		if b[6] then GameTooltip:AddLine("The guide gives no order for this build. The main tree comes first.", 0.7, 0.7, 0.7, true) end
	end
	GameTooltip:Show()
end

-- the preset on the talents' own tooltips (user: "Add relevant tooltips to talents or spells in the talent tree that fit
-- this new feature"): the game tells us when a talent's tooltip is made, and we add our lines under it
local function talentTip(button, tip)
	if not on() or ns.db.talentTip == false or not tip or not button.GetNodeID or not showsActive() then return end
	if button.GetTalentFrame and button:GetTalentFrame() ~= talentsFrame() then return end
	local id, preset, config = button:GetNodeID(), api.talentPreset(), configID()
	local info = id and preset and config and node(config, id)
	local list = info and missing(config, preset)
	if not list then return end
	local have, want, ranks = tonumber(info.ranksPurchased) or 0, 0, nil
	for _, t in ipairs(classData().talents) do if t[1] == id then ranks = t[3] end end
	if not ranks then return end
	for _, t in ipairs(pointsOf(preset)) do if t[1] == id then want = want + 1 end end
	tip:AddLine(" ")
	tip:AddLine(title(preset), 1, 0.82, 0)
	if want == 0 then
		tip:AddLine("Not in this build.", 0.6, 0.6, 0.6)
	else
		tip:AddLine(("This build puts %d of %d points here."):format(want, ranks), 1, 1, 1)
	end
	if have > want then
		tip:AddLine(("You have %d point%s here that the build does not use."):format(have - want, have - want == 1 and "" or "s"), 1, 0.6, 0.2, true)
	end
	local staged = 0
	if placedIn == config then for _, p in ipairs(placed) do if p == id then staged = staged + 1 end end end
	if staged > 0 and have > (base[id] or 0) then
		tip:AddLine("Filled in, not learned yet. Click \"Apply Changes\".", 1, 0.82, 0.3, true)
	end
	if want > 0 and have >= want then
		if staged == 0 then tip:AddLine("Done.", 0.3, 1, 0.3) end
	elseif want > 0 then
		if list[1][1][1] == id then tip:AddLine("This is your next talent.", 1, 0.82, 0.3) end
		-- free points first, then one point at each level from 10
		local free, level = unspent(config), math.max(UnitLevel("player") or 0, firstLevel() - 1)
		local now, levels, late = 0, {}, 0
		for i, e in ipairs(list) do
			if e[1][1] == id then
				local at = level + i - free
				if i <= free then now = now + 1 elseif at <= LAST_LEVEL then levels[#levels + 1] = at else late = late + 1 end
			end
		end
		if now > 0 then tip:AddLine(("You can put %d free point%s here now."):format(now, now == 1 and "" or "s"), 0.3, 1, 0.3) end
		if #levels > 0 then tip:AddLine(("Take it at level %s."):format(ranges(levels)), 0.38, 0.72, 1) end
		if late > 0 then
			tip:AddLine(("No points are left for %d of these. A class trainer can reset your talents."):format(late), 1, 0.6, 0.2, true)
		end
		if preset[6] and #levels > 0 then tip:AddLine("The guide gives no order, so the level is our own.", 0.6, 0.6, 0.6, true) end
	end
	tip:Show()
end
if EventRegistry and EventRegistry.RegisterCallback then
	EventRegistry:RegisterCallback("TalentDisplay.TooltipCreated", function(_, button, tip) talentTip(button, tip) end, "ForeverTrackerPlusTalents")
end
api.tooltipRows = api.tooltipRows or {}
api.tooltipRows[#api.tooltipRows + 1] = { tab = "general", declare = function(k)
	k.check("Talent preset on talent tooltips", function() return ns.db.talentTip ~= false end,
		function(v) ns.db.talentTip = v and true or false end)
	k.help("hover a talent in the talent window: how many points your preset puts there, and at which levels")
end }

local function build()
	local f = talentsFrame()
	if dropdown or not f or not f.SearchBox then return end
	local ok, d = pcall(CreateFrame, "DropdownButton", nil, f, "WowStyle1DropdownTemplate")
	if not ok or not d or not d.SetupMenu then return end
	dropdown = d
	d:SetWidth(210)
	d:SetPoint("RIGHT", f.SearchBox, "LEFT", -12, 0)
	d:SetFrameLevel(f.SearchBox:GetFrameLevel())
	d:SetupMenu(menu)
	d:HookScript("OnEnter", tooltip)
	d:HookScript("OnLeave", function() GameTooltip:Hide() end)
	f:HookScript("OnShow", function()
		refresh()
		-- after the game's own OnShow work; once each time the window opens
		C_Timer.After(0, function() if on() and windowOpen() then glow(place()) end end)
	end)
	f:HookScript("OnHide", function() hideGlows(); hidePlan(); hideStrip(); takeBack() end)
	if f.UpdateInspecting then hooksecurefunc(f, "UpdateInspecting", refresh) end
	if f.SetConfigID then hooksecurefunc(f, "SetConfigID", function() planSoon() end) end -- the other spec's tab
	refresh()
	if on() and windowOpen() then glow(place()) end
end

-- a new level ------------------------------------------------------------------------------------------------------
local waiting = false -- a popup that waits for the end of combat
local learning = false -- our popup's commit is under way

-- the level popup must name what "Apply Changes" learns. You can change your talents while it is open, so it keeps the
-- ranks it was made for (asked): when they are no longer right it closes, or asks again with the right names.
local asked
local function rankList(config)
	local out = {}
	for i, t in ipairs(classData().talents) do
		local info = node(config, t[1])
		out[i] = info and tonumber(info.ranksPurchased) or 0
	end
	return table.concat(out, ",")
end
-- node ID -> true for each talent with a point that is not learned yet, ours or yours
local function stagedTalents(config)
	local f, out = C_Traits.GetStagedChanges, {}
	local ok, list = pcall(f or function() end, config)
	for _, id in ipairs(ok and type(list) == "table" and list or placed) do out[id] = true end
	return out
end
local card -- the level-up card, below (without the Trail toolkit: the game's popup)
local function popupShown()
	if card and card:IsShown() then return true end
	return StaticPopup_Visible and StaticPopup_Visible(POPUP) and true or false
end
function hidePopup()
	asked = nil
	if card then card:Hide() end
	if StaticPopup_Hide then StaticPopup_Hide(POPUP) end
end
local checkWaits = false
local function checkPopup() -- your talents changed: is the open popup still right?
	if checkWaits or not asked or not popupShown() then return end
	checkWaits = true
	C_Timer.After(0.1, function()
		checkWaits = false
		local config = configID()
		if not asked or not config or committing or InCombatLockdown() then return end
		if windowOpen() then -- the window has its own "Apply Changes"
			if next(stagedTalents(config)) == nil or rankList(config) ~= asked then hidePopup() end
		elseif unspent(config) < 1 then
			hidePopup()
		end
	end)
end

local function learn()
	if InCombatLockdown() then waiting = true; return end
	local config = configID()
	if #place() == 0 and next(stagedTalents(config)) == nil then say("The talent could not be placed. Open the talent window (N).") return end
	if asked and rankList(config) ~= asked then
		if not windowOpen() then takeBack() end
		C_Timer.After(0, function() ask() end) -- not now: the popup closes with this click
		return
	end
	learning = true
	local ok, done = pcall(C_ClassTalents.CommitConfig, savedConfig(config))
	if not (ok and done) then
		learning, committing = false, false
		if not windowOpen() then takeBack() end
		say("The game did not learn the talent. Open the talent window (N) and click \"Apply Changes\".")
	end
end
api.talentLearn = learn

-- our own cards (the level-up card, the list of builds): near black, moved by dragging, closed with Escape
local function ownCard(name, w, top)
	local f = CreateFrame("Frame", name, UIParent)
	f:SetWidth(w)
	f:SetPoint("TOP", 0, top)
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:SetClampedToScreen(true)
	f:EnableMouse(true)
	f:SetMovable(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	if type(UISpecialFrames) == "table" then tinsert(UISpecialFrames, name) end
	f.back = api.trail.card(f)
	f:Hide()
	return f
end
local function ownButton(parent, label, gold, onClick)
	local b = api.trailTextButton(parent, label, gold)
	b:SetScript("OnClick", onClick)
	return b
end
-- a button's label in the player's font; returns the width it needs
local function fitButton(b)
	local file, size, flags = b.label:GetFont()
	if size and (ownFont or file) ~= file then b.label:SetFont(ownFont, size, flags or "") end
	return math.ceil(b.label:GetStringWidth() or 0) + 28
end
local function hasCards() return api.trail and api.themeKit and api.trailTextButton and true or false end

-- The level-up card (the concept art): the level, the talent with its rank, and the build's next points as a trail. No
-- animation here (user). Every talent "Apply Changes" would learn is named, also the ones you placed yourself.
local CARD_W, TRAIL_STOPS, LIST_ROW = 338, 5, 24
local function buildCard()
	local T = api.trail
	local f = ownCard("ForeverTrackerPlusTalentCard", CARD_W, -150)
	f.icon = T.node(f, 72)
	f.icon:SetPoint("TOPLEFT", 20, -20)
	f.level = ownText(f, "GameFontNormalLarge", 2, T.C.big)
	f.level:SetPoint("TOPLEFT", 112, -18)
	f.talent = ownText(f, "GameFontNormalLarge", 1.1, T.C.head)
	f.build = ownText(f, "GameFontHighlightSmall", 1, T.C.quiet)
	for _, fs in ipairs({ f.level, f.talent, f.build }) do
		fs:SetJustifyH("LEFT")
		fs:SetWidth(CARD_W - 112 - 14)
	end
	f.talent:SetPoint("TOPLEFT", f.level, "BOTTOMLEFT", 0, -3)
	f.build:SetPoint("TOPLEFT", f.talent, "BOTTOMLEFT", 0, -4)
	f.rows, f.levels = {}, {}
	f.row = T.row(f)
	f.apply = ownButton(f, "Apply Changes", true, function() f:Hide(); learn() end)
	f.later = ownButton(f, "Not now", false, function() f:Hide() end)
	return f
end
local function rowOf(f, i)
	local r = f.rows[i]
	if r then return r end
	r = { icon = api.trail.icon(f, 20), text = ownText(f, "GameFontHighlight", 1, api.trail.C.head) }
	r.text:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
	r.text:SetWidth(CARD_W - 60)
	r.text:SetJustifyH("LEFT")
	r.text:SetWordWrap(false)
	f.rows[i] = r
	return r
end
-- the next points as stops, one a level; nil when the card's talents are not the preset's next ones (your own points)
local function cardTrail(list, trail)
	if not trail or #trail.points == 0 then return nil end
	local free = math.min(math.max(trail.free, 1), #trail.points)
	local ours, n = {}, 0
	for i = 1, free do ours[trail.points[i][1][1]] = true end
	for _, e in ipairs(list) do if not ours[e[1][1]] then return nil end ours[e[1][1]] = false end
	for _, open in pairs(ours) do if open then return nil end end
	local stops, levels = {}, {}
	if trail.learned > 0 then stops[1], levels[1] = { state = "done" }, trail.points[1][3] - 1 end
	for i, e in ipairs(trail.points) do
		if #stops >= TRAIL_STOPS or e[3] > LAST_LEVEL then break end
		stops[#stops + 1] = { state = i <= free and "next" or "todo", icon = spellPicture(e[1][2]), color = i <= free and api.trail.C.big or nil }
		levels[#stops] = e[3]
	end
	return #stops > 1 and stops or nil, levels
end
api.talentCardTrail = cardTrail -- (tests)
local function showCard(list, preset, config)
	restyle()
	card = card or buildCard()
	local f, T = card, api.trail
	local first = list[1]
	local many = #list > 1
	f.icon:Set({ state = "next", icon = spellPicture(first[1][2]), color = T.C.big })
	f.level:SetText(("Level %d"):format(UnitLevel("player") or 0))
	f.talent:SetText(many and "Apply these talents?" or ("%s %d/%d"):format(spellName(first[1]), first[2], first[1][3]))
	f.build:SetText(("%s (%s)"):format(title(preset), sourceName(preset)))
	local y = 18 + math.ceil((f.level:GetStringHeight() or 0) + (f.talent:GetStringHeight() or 0) + (f.build:GetStringHeight() or 0)) + 7
	y = math.max(y, 100) + 12
	for i, r in ipairs(f.rows) do r.icon:Hide(); r.text:Hide() end
	if many then
		for i, e in ipairs(list) do
			local r = rowOf(f, i)
			r.icon:Set(spellPicture(e[1][2]), T.C.big)
			r.icon:ClearAllPoints()
			r.icon:SetPoint("TOPLEFT", 24, -y)
			r.text:SetText(("%s %d/%d"):format(spellName(e[1]), e[2], e[1][3]))
			r.icon:Show(); r.text:Show()
			y = y + LIST_ROW
		end
		y = y + 6
	end
	local stops, levels = cardTrail(list, trailOf(config, preset))
	f.row:SetShown(stops ~= nil)
	for _, fs in ipairs(f.levels) do fs:Hide() end
	if stops then
		f.row:Set(stops, CARD_W - 60, { size = 26, nextSize = 36, thick = 3 })
		f.row:ClearAllPoints()
		f.row:SetPoint("TOP", 0, -y)
		for i in ipairs(stops) do
			local fs = f.levels[i] or ownText(f, "GameFontHighlightSmall")
			f.levels[i] = fs
			local c = stops[i].state == "next" and T.C.big or T.C.quiet
			fs:SetText(tostring(levels[i]))
			fs:SetTextColor(c[1], c[2], c[3])
			fs:ClearAllPoints()
			fs:SetPoint("TOP", f.row.nodes[i], "CENTER", 0, -22)
			fs:Show()
		end
		y = y + 36 + 26
	end
	local laterW = math.max(fitButton(f.later), 100)
	f.later:SetSize(laterW, 32)
	f.apply:SetSize(math.max(CARD_W - 32 - 10 - laterW, fitButton(f.apply)), 32)
	f.later:ClearAllPoints()
	f.later:SetPoint("BOTTOMRIGHT", -16, 16)
	f.apply:ClearAllPoints()
	f.apply:SetPoint("BOTTOMLEFT", 16, 16)
	local h = y + 8 + 32 + 16
	f:SetHeight(h)
	f.back(CARD_W, h)
	f:Show()
end
api.talentCard = function() return card end -- (tests)

-- The builds of your class to compare (the concept art): a tab for each spec, a row for each build with its points in
-- the three trees. A click picks it.
local TREE = { { 0.655, 0.545, 0.855 }, { 0.812, 0.31, 0.22 }, { 0.384, 0.682, 0.902 } }
local PICK_W, PICK_ROW, PICK_FEW = 380, 40, 4
-- a build's points in the first, second and third tree
local function splitOf(b)
	local ends, out = classData().trees or {}, { 0, 0, 0 }
	for i = 1, #b[5] do
		local at = ALPHABET:find(b[5]:sub(i, i), 1, true) or 0
		local tree = at <= (ends[1] or 0) and 1 or at <= (ends[2] or 0) and 2 or 3
		out[tree] = out[tree] + 1
	end
	return out
end
api.talentSplit = splitOf -- (tests)
local function mainTree(split) return split[1] >= split[2] and split[1] >= split[3] and 1 or split[2] >= split[3] and 2 or 3 end
-- the specs in tree order: { name, tree, builds = { { build, split } ... } }
local function specsOf()
	local out, at = {}, {}
	for _, b in ipairs(classData().builds) do
		local split = splitOf(b)
		local spec = at[b[3]]
		if not spec then
			spec = { name = b[3], tree = mainTree(split), builds = {}, n = #out + 1 }
			at[b[3]], out[#out + 1] = spec, spec
		end
		spec.builds[#spec.builds + 1] = { b, split }
	end
	table.sort(out, function(a, b) if a.tree ~= b.tree then return a.tree < b.tree end return a.n < b.n end)
	return out
end
api.talentSpecs = specsOf -- (tests)
local function buildPicker()
	local T = api.trail
	local f = ownCard("ForeverTrackerPlusTalentPrompt", PICK_W, -110)
	f.title = ownText(f, "GameFontNormalLarge", 1.35, T.C.big)
	f.title:SetPoint("TOPLEFT", 18, -16)
	f.text = ownText(f, "GameFontHighlightSmall", 1, T.C.quiet)
	f.text:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -4)
	f.text:SetWidth(PICK_W - 36)
	f.text:SetJustifyH("LEFT")
	f.text:SetText("Pick a build. At each new level it shows your next talent and asks you before it is learned.")
	f.count = ownText(f, "GameFontHighlightSmall", 1, T.C.quiet)
	f.rule = f:CreateTexture(nil, "BORDER")
	f.rule:SetHeight(1)
	f.rule:SetColorTexture(T.C.edge[1], T.C.edge[2], T.C.edge[3], 1)
	f.tabs, f.rows = {}, {}
	f.more = CreateFrame("Button", nil, f)
	f.more.label = ownText(f.more, "GameFontHighlight", 1, T.C.hint)
	f.more.label:SetPoint("LEFT")
	f.more:SetScript("OnClick", function() f.all = true; f:Draw() end)
	f.later = ownButton(f, "Not now", false, function() f:Hide() end)
	f.never = ownButton(f, "Do not remind me again", false, function()
		ns.db.talentPickAsk = false
		if api.refreshConfig then pcall(api.refreshConfig) end
		f:Hide()
		say("No more talent preset reminders. Turn them on again on /qt > Main.")
	end)
	local function tabOf(i)
		local b = f.tabs[i]
		if b then return b end
		b = CreateFrame("Button", nil, f)
		b.dot = b:CreateTexture(nil, "ARTWORK")
		b.dot:SetSize(9, 9)
		b.dot:SetPoint("LEFT", 2, 1)
		b.name = ownText(b, "GameFontHighlight")
		b.name:SetPoint("LEFT", b.dot, "RIGHT", 6, 0)
		b.mark = b:CreateTexture(nil, "OVERLAY")
		b.mark:SetHeight(3)
		b.mark:SetPoint("BOTTOMLEFT")
		b.mark:SetPoint("BOTTOMRIGHT")
		b.mark:SetColorTexture(T.C.big[1], T.C.big[2], T.C.big[3], 1)
		b:SetScript("OnClick", function(self) f.spec, f.all = self.spec, false; f:Draw() end)
		f.tabs[i] = b
		return b
	end
	local function pickRow(i)
		local b = f.rows[i]
		if b then return b end
		b = CreateFrame("Button", nil, f)
		local hl = b:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		hl:SetColorTexture(1, 1, 1, 0.08)
		b.name = ownText(b, "GameFontHighlight", 1, T.C.head)
		b.name:SetPoint("TOPLEFT", 8, -7)
		b.from = ownText(b, "GameFontHighlightSmall", 1, T.C.quiet)
		b.from:SetPoint("BOTTOMLEFT", b.name, "BOTTOMRIGHT", 7, 0)
		b.split = ownText(b, "GameFontHighlight", 1, T.C.label)
		b.split:SetPoint("TOPRIGHT", -8, -7)
		for _, fs in ipairs({ b.name, b.from }) do fs:SetJustifyH("LEFT"); fs:SetWordWrap(false) end
		b.bars = {}
		for t = 1, 3 do
			b.bars[t] = b:CreateTexture(nil, "ARTWORK")
			b.bars[t]:SetHeight(5)
			b.bars[t]:SetColorTexture(TREE[t][1], TREE[t][2], TREE[t][3], 1)
		end
		b:SetScript("OnClick", function(self) if self.key then pick(self.key) end end)
		f.rows[i] = b
		return b
	end
	function f:Draw()
		local specs = specsOf()
		local now = specs[1]
		for _, s in ipairs(specs) do if s.name == self.spec then now = s end end
		self.spec = now.name
		self.count:SetText(("%d build%s"):format(#now.builds, #now.builds == 1 and "" or "s"))
		-- the tabs; a class with many specs (Druid) gets a second line
		local x, y = 16, 16 + math.ceil((self.title:GetStringHeight() or 0) + (self.text:GetStringHeight() or 0)) + 12
		for i, s in ipairs(specs) do
			local b = tabOf(i)
			local on = s.name == now.name
			local c = on and T.C.head or T.C.quiet
			b.spec = s.name
			b.name:SetText(s.name)
			b.name:SetTextColor(c[1], c[2], c[3])
			b.dot:SetColorTexture(TREE[s.tree][1], TREE[s.tree][2], TREE[s.tree][3], 1)
			b.mark:SetShown(on)
			local w = math.ceil(b.name:GetStringWidth() or 0) + 21
			if x > 16 and x + w > PICK_W - 16 then x, y = 16, y + 27 end
			b:SetSize(w, 26)
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", x, -y)
			b:Show()
			x = x + w + 12
		end
		for i = #specs + 1, #self.tabs do self.tabs[i]:Hide() end
		self.count:ClearAllPoints()
		if x + math.ceil(self.count:GetStringWidth() or 0) > PICK_W - 16 then y = y + 20 end
		self.count:SetPoint("TOPRIGHT", -18, -(y + 7))
		y = y + 26
		self.rule:ClearAllPoints()
		self.rule:SetPoint("TOPLEFT", 16, -y)
		self.rule:SetPoint("TOPRIGHT", -16, -y)
		y = y + 5
		local few = not self.all and #now.builds > PICK_FEW + 1
		local n = few and PICK_FEW or #now.builds
		for i = 1, n do
			local b, build, split = pickRow(i), now.builds[i][1], now.builds[i][2]
			b.key = build[1]
			b.name:SetWidth(0)
			b.name:SetText(build[4])
			b.from:SetText(sourceName(build))
			b.split:SetText(("%d / %d / %d"):format(split[1], split[2], split[3]))
			local room = PICK_W - 20 - 16 - 14 - math.ceil((b.from:GetStringWidth() or 0) + (b.split:GetStringWidth() or 0))
			if (b.name:GetStringWidth() or 0) > room then b.name:SetWidth(math.max(room, 40)) end
			b:SetSize(PICK_W - 20, PICK_ROW)
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", 10, -y)
			-- the points as one bar in three colours
			local at, total, wide = 8, math.max(split[1] + split[2] + split[3], 1), PICK_W - 20 - 16
			for t = 1, 3 do
				local w = wide * split[t] / total
				b.bars[t]:SetShown(split[t] > 0)
				b.bars[t]:ClearAllPoints()
				b.bars[t]:SetPoint("BOTTOMLEFT", at, 6)
				b.bars[t]:SetWidth(math.max(w - 2, 1))
				at = at + w
			end
			b:Show()
			y = y + PICK_ROW
		end
		for i = n + 1, #self.rows do self.rows[i]:Hide() end
		self.more:SetShown(few)
		if few then
			self.more.label:SetText(("Show %d more"):format(#now.builds - n))
			self.more:SetSize(math.ceil(self.more.label:GetStringWidth() or 60) + 6, 22)
			self.more:ClearAllPoints()
			self.more:SetPoint("TOPLEFT", 18, -(y + 3))
			y = y + 26
		end
		local w = math.max(fitButton(self.later), 96)
		self.later:SetSize(w, 30)
		self.never:SetSize(math.max(PICK_W - 32 - 10 - w, fitButton(self.never)), 30)
		self.later:ClearAllPoints()
		self.later:SetPoint("BOTTOMRIGHT", -16, 14)
		self.never:ClearAllPoints()
		self.never:SetPoint("BOTTOMLEFT", 16, 14)
		local h = y + 12 + 30 + 14
		self:SetHeight(h)
		self.back(PICK_W, h)
	end
	-- opens on the tree with most of your points
	function f:Open(config)
		restyle()
		local have, ends = { 0, 0, 0 }, classData().trees or {}
		for i, t in ipairs(classData().talents) do
			local info = node(config, t[1])
			local tree = i <= (ends[1] or 0) and 1 or i <= (ends[2] or 0) and 2 or 3
			have[tree] = have[tree] + (info and tonumber(info.ranksPurchased) or 0)
		end
		self.spec, self.all = nil, false
		if have[1] + have[2] + have[3] > 0 then
			local tree = mainTree(have)
			for _, s in ipairs(specsOf()) do if s.tree == tree then self.spec = s.name break end end
		end
		self:Draw()
	end
	return f
end

-- a new level and no preset (user: "add a prompt with a dropdown to select a preset; or to hide this reminder")
local function buildPrompt()
	local kit = api.themeKit
	if prompt or not kit then return prompt end
	if hasCards() then prompt = buildPicker() return prompt end
	local C = kit.C
	local f = CreateFrame("Frame", "ForeverTrackerPlusTalentPrompt", UIParent)
	f:SetSize(400, 186)
	f:SetPoint("TOP", 0, -160)
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:EnableMouse(true)
	f:SetMovable(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	if type(UISpecialFrames) == "table" then tinsert(UISpecialFrames, "ForeverTrackerPlusTalentPrompt") end
	kit.solid(f, "BACKGROUND", C.window, 0.98):SetAllPoints()
	kit.border(f, C.edge, 2, "BORDER")
	f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	f.title:SetPoint("TOP", 0, -16)
	f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	f.text:SetPoint("TOP", 0, -44)
	f.text:SetWidth(350)
	f.text:SetText("Pick a talent preset. At each new level it shows your next talent and asks you before it is learned.")
	local ok, d = pcall(CreateFrame, "DropdownButton", nil, f, "WowStyle1DropdownTemplate")
	if ok and d and d.SetupMenu then
		d:SetWidth(250)
		d:SetPoint("TOP", 0, -92)
		d:SetupMenu(menu)
		d:OverrideText("Talent presets")
	end
	f.later = kit.makeButton(f, "Not now", 110, function() f:Hide() end)
	f.later:SetPoint("BOTTOMRIGHT", -18, 16)
	f.never = kit.makeButton(f, "Do not remind me again", 200, function()
		ns.db.talentPickAsk = false
		if api.refreshConfig then pcall(api.refreshConfig) end
		f:Hide()
		say("No more talent preset reminders. Turn them on again on /qt > Main.")
	end)
	f.never:SetPoint("BOTTOMLEFT", 18, 16)
	f:Hide()
	prompt = f
	return f
end
local function askPreset(byHand)
	local config = configID()
	if not on() or not config or not classData() or api.talentPreset() then return false end
	if not byHand and (ns.db.talentAsk == false or ns.db.talentPickAsk == false) then return false end
	local n = unspent(config)
	if n < 1 and not byHand then return false end
	if InCombatLockdown() then waiting = true return false end
	waiting = false
	local f = buildPrompt()
	if not f then return false end
	f.title:SetText(n < 1 and "Talent presets" or ("You have %d talent point%s"):format(n, n == 1 and "" or "s"))
	if f.Open then f:Open(config) end
	f:Show()
	return true
end
api.talentAskPreset = askPreset

-- what your free points would go into: placed, read and taken back at once, so the popup is right also when your own
-- points changed which rows are open
function ask()
	local db = ns.db
	if not on() or db.talentAsk == false then return false end
	local preset, config = api.talentPreset(), configID()
	if not preset then return askPreset() end
	if not config then return false end
	if InCombatLockdown() then waiting = true return false end
	waiting = false
	local open, list = windowOpen(), {}
	if not open then takeBack() end -- (points a fight kept from being taken back)
	local ours = place()
	if open then glow(ours) end -- they show in the window
	-- also the points you placed yourself: "Apply Changes" learns them too (3.3.4: also with the window closed)
	local have = stagedTalents(config)
	for _, t in ipairs(classData().talents) do
		if have[t[1]] then
			local info = node(config, t[1])
			list[#list + 1] = { t, info and tonumber(info.ranksPurchased) or 1 }
		end
	end
	asked = rankList(config)
	if not open then takeBack() end
	if #list == 0 then
		if unspent(config) > 0 then
			local left = missing(config, preset)
			if left and #left == 0 then
				say(("%s ends here. Pick another talent preset in the talent window (N), or place your points yourself."):format(title(preset)))
			end
		end
		return false
	end
	if hasCards() then showCard(list, preset, config) return true end
	StaticPopupDialogs[POPUP] = {
		text = "%s",
		button1 = "Apply Changes",
		button2 = "Not now",
		OnAccept = function() learn() end,
		timeout = 0,
		whileDead = true,
		hideOnEscape = true,
		preferredIndex = 3,
	}
	StaticPopup_Show(POPUP, ("Level %d: %s\n\n%s\n\n|cffb0b0b0%s (%s)|r"):format(UnitLevel("player") or 0,
		math.max(#list, #ours) == 1 and "apply this talent?" or "apply these talents?", table.concat(names(list), "\n"), title(preset), sourceName(preset)))
	return true
end
api.talentAskNow = ask

-- the point can come a moment after the level: look again a few times
local function askSoon(tries)
	C_Timer.After(1.5, function()
		local config = configID()
		if config and unspent(config) < 1 and #placed == 0 and tries > 1 then askSoon(tries - 1) return end
		ask()
	end)
end

-- the game's "You have unspent Talent points." bubble (user: "Stop this talent notification from showing"): made
-- see-through, not closed. Closing it runs the game's micro button code in our name, and that could block the talent
-- window in combat. The game uses the same frames again for other bubbles, so those get their look back.
local dimmed = {}
local function bubbles()
	local H = rawget(_G, "HelpTip")
	if not H or not H.framePool then return end
	local text = rawget(_G, "TALENT_MICRO_BUTTON_UNSPENT_TALENTS")
	for f in H.framePool:EnumerateActive() do
		local hide = ns.db ~= nil and ns.db.talentBubble ~= true and text ~= nil and f.info ~= nil and f.info.text == text
		if hide ~= (dimmed[f] or false) then
			dimmed[f] = hide or nil
			f:SetAlpha(hide and 0 or 1)
			f:EnableMouse(not hide)
			if f.CloseButton then f.CloseButton:EnableMouse(not hide) end
		end
	end
end
api.talentBubbles = bubbles
if hooksecurefunc and rawget(_G, "HelpTip") and HelpTip.Show then hooksecurefunc(HelpTip, "Show", bubbles) end

local events = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "PLAYER_LEVEL_UP", "PLAYER_REGEN_ENABLED", "TRAIT_CONFIG_UPDATED",
	"CONFIG_COMMIT_FAILED", "ACTIVE_COMBAT_CONFIG_CHANGED", "TRAIT_NODE_CHANGED", "TRAIT_NODE_CHANGED_PARTIAL",
	"TRAIT_TREE_CURRENCY_INFO_UPDATED" }) do pcall(events.RegisterEvent, events, e) end
events:SetScript("OnEvent", ftpTimed("Tracker/Talents", function(_, event, arg1)
	if event ~= "ADDON_LOADED" and windowOpen() then planSoon() end
	if event ~= "ADDON_LOADED" and event ~= "PLAYER_LEVEL_UP" then checkPopup() end
	if event == "TRAIT_NODE_CHANGED" or event == "TRAIT_NODE_CHANGED_PARTIAL" or event == "TRAIT_TREE_CURRENCY_INFO_UPDATED" then
		return -- only the plan
	elseif event == "ADDON_LOADED" then
		if arg1 == "Blizzard_PlayerSpells" then build() end
	elseif event == "PLAYER_LEVEL_UP" then
		if on() then askSoon(4) end -- (a Legacy rank can give points before level 10)
	elseif event == "PLAYER_REGEN_ENABLED" then
		if #placed > 0 and not windowOpen() then takeBack() end
		if waiting then ask() end
	elseif event == "TRAIT_CONFIG_UPDATED" then
		if committing then -- learned
			committing, learning, placed, base = false, false, {}, {}
		end
		local config = configID()
		if prompt and config and unspent(config) < 1 then prompt:Hide() end -- you spent the point yourself
	elseif event == "CONFIG_COMMIT_FAILED" then
		if committing then
			committing = false
			local ours = learning
			learning = false
			if not windowOpen() then takeBack() end
			if ours then -- ask again: you need not open the talent window
				say("The talent was not learned (you moved, or the game was busy). Click \"Apply Changes\" again.")
				askSoon(1)
			end
		end
	else -- the other dual spec group
		committing, learning, placed, base = false, false, {}, {}
		hidePopup() -- it names the other group's talents
		refresh()
	end
end))

-- any commit (also the game's "Apply Changes") has our points in it: they must not be taken back while it runs
local commitNo = 0
local function commitStarted()
	local config = configID()
	local ok, staged = pcall(C_Traits.ConfigHasStagedChanges, config)
	if ok and not staged then -- learned at once
		committing, learning, placed, base = false, false, {}, {}
		return
	end
	committing = true
	commitNo = commitNo + 1
	local n = commitNo
	-- a commit the game refused sends no event: do not wait for it for ever
	C_Timer.After(10, function() if n == commitNo then committing, learning = false, false end end)
end
if hooksecurefunc and C_ClassTalents and C_ClassTalents.CommitConfig then
	pcall(hooksecurefunc, C_ClassTalents, "CommitConfig", commitStarted)
end

ns.onLogin[#ns.onLogin + 1] = function()
	bubbles()
	if talentsFrame() then build() end -- the talent window was loaded before us
end

if api.addSlash then
	api.addSlash("talents", "ask to learn the talent preset's next talents", function()
		if not api.talentPreset() then
			if not askPreset(true) then say("Pick a talent preset in the talent window (N) first.") end
		elseif not ask() then say("No talent to learn now.") end
	end)
end
