-- Talent presets (3.3.2, user: "to the left of the searchbar, add a dropdown to select a talent preset ... As you level,
-- it should automatically fill in the next talent point, and ask the user to confirm every level").
-- A dropdown in the game's talent window, left of its search box, lists the builds for your class from Wowhead,
-- wowtbc.gg and WoWSims (Tracker/TalentBuilds.lua).
--   In the talent window: the points you have go into the preset's next talents, not learned yet: the game's own
--     "Apply Changes" button learns them, its undo button takes them back. Points placed here and not applied are
--     taken back when the window closes.
--   On a new level: a popup names the next talent. "Apply Changes" learns it, "Not now" leaves the point.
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
-- that shows the next talent being took"): a blue ring and the planned rank on each talent the preset still takes, a gold
-- ring and an arrow on the next one. Our own frames over the game's buttons; they take no clicks.
local marks, arrow = {}, nil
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
	m.rank = m:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
	m.rank:SetPoint("CENTER", m, "TOPRIGHT", -2, -3)
	marks[i] = m
	return m
end
local function nextArrow(parent)
	if arrow then return arrow end
	arrow = CreateFrame("Frame", nil, parent)
	arrow:EnableMouse(false)
	arrow:SetSize(24, 24)
	local t = arrow:CreateTexture(nil, "OVERLAY")
	t:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Textures\\DirArrow") -- it points up
	t:SetRotation(math.pi)
	t:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 1)
	t:SetAllPoints()
	return arrow
end
local function arrowMoves(yes)
	if yes and not arrow.bob then
		arrow.bob = arrow:CreateAnimationGroup()
		arrow.bob:SetLooping("BOUNCE")
		local a = arrow.bob:CreateAnimation("Translation")
		a:SetOffset(0, 5); a:SetDuration(0.6); a:SetSmoothing("IN_OUT")
	end
	if arrow.bob then if yes then arrow.bob:Play() else arrow.bob:Stop() end end
end
local function hidePlan()
	for _, m in ipairs(marks) do m:Hide() end
	if arrow then arrowMoves(false); arrow:Hide() end
end
local function plan()
	hidePlan()
	if not on() or ns.db.talentPlan == false or not showsActive() then return end
	local preset, config = api.talentPreset(), configID()
	local list = preset and config and missing(config, preset)
	if not list or #list == 0 then return end
	local f = talentsFrame()
	local parent = f.ButtonsParent or f
	local rank, ids = {}, {}
	for _, e in ipairs(list) do
		local id = e[1][1]
		if not rank[id] then ids[#ids + 1] = id end
		rank[id] = e[2]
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
			m.rank:SetText(tostring(rank[id]))
			m.rank:SetTextColor(c[1], c[2], c[3])
			m:Show()
			if i == 1 then
				local a = nextArrow(parent)
				a:SetFrameLevel(level + 50) -- over the talent in the row above
				a:ClearAllPoints()
				a:SetPoint("BOTTOM", b, "TOP", 0, -3)
				a:Show()
				arrowMoves(api.animOn ~= nil and api.animOn("talentarrow") and true or false)
			end
		end
	end
end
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
-- Legacy ranks can give the first point before level 10: the game's button knows
local function firstLevel()
	local b = rawget(_G, "PlayerSpellsMicroButton")
	local ok, level = pcall(b and b.GetTalentUnlockLevel or function() end, b)
	return ok and tonumber(level) or FIRST_LEVEL
end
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
	f:HookScript("OnHide", function() hideGlows(); hidePlan(); takeBack() end)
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
function hidePopup()
	asked = nil
	if StaticPopup_Hide then StaticPopup_Hide(POPUP) end
end
local checkWaits = false
local function checkPopup() -- your talents changed: is the open popup still right?
	if checkWaits or not asked or not StaticPopup_Visible or not StaticPopup_Visible(POPUP) then return end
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
		C_Timer.After(0, function() ask() end) -- not now: the game closes the popup after this click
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

-- a new level and no preset (user: "add a prompt with a dropdown to select a preset; or to hide this reminder")
local function buildPrompt()
	local kit = api.themeKit
	if prompt or not kit then return prompt end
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
