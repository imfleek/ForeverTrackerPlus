-- Prerequisite Journal (the book icon before the guide name, or Ctrl+right-click the RXP Tracker): the quests ahead in the current RestedXP guide that
-- cannot be accepted yet because a prerequisite quest is not done, and step by step how to do those prerequisites.
-- Data from Questie (Questie.lua api.prereqPlan); the look is the /qt window's (Config.lua api.themeKit).
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local _, root = ...; local ns = root.tracker
-- (Bootstrap.lua's root.centreIcon; tests load this file without it)
local centreIcon = root.centreIcon or function(t, p) t:SetTexture(p) end
local iconShift = root.iconShift or function() return 0, 0 end
if not ns then return end
local api = ns.api

-- R106-96: wider, for the list of quests on the left and the chosen quest's page on the right
local WIDTH, HEIGHT, MIN_W, MIN_H, MAX_W, MAX_H = 860, 600, 640, 360, 1400, 1100
local MAX_QUESTS = 250 -- accept steps checked per refresh
local PAD, BAR_H, FOOT_H = 14, 40, 44 -- the title bar and the bottom row

-- a step's icon instead of a dash: ! accept, ? turn in, sword kill, bag buy, hand collect, cog use
local ICON_SIZE = 16
local STEP_ICONS = {
	accept = "Interface\\GossipFrame\\AvailableQuestIcon",
	turnin = "Interface\\GossipFrame\\ActiveQuestIcon",
	kill = "Interface\\CURSOR\\Attack",
	buy = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Bag",
	collect = "Interface\\CURSOR\\Pickup",
	use = "Interface\\CURSOR\\Interact",
	reputation = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Note",
}

local frame, scroll, content, subtitle, scrollbar, prevGuideButton, nextGuideButton, guideMenuButton, guideMenu
local listScroll, listContent, listLabel, listBar -- R106-96: the list of quests on the left
local pool, used = {}, 0

local function rxp()
	local ace = LibStub and LibStub("AceAddon-3.0", true)
	return ace and ace:GetAddon("RXPGuides", true)
end

local function kit() return api.themeKit end

-- the /qt window's text size and font (Settings Window > Text and font) apply here too
local function textScale()
	local k = (ns.db and tonumber(ns.db.configTextSize)) or 1
	return math.min(math.max(k, 0.8), 1.25) -- as the /ftp slider (80-125 %)
end
local function chosenFont() return api.fontPath and api.fontPath() or nil end
-- a font string at its font object's size times the text size, in the chosen font
-- CONSTRAINT: the base size comes from the game's font object itself, never from the font string: after a SetFont,
-- the font string reports that size, so scaling it again on every redraw made the text grow without end.
local function styleText(fs, fontObject, extra)
	fs:SetFontObject(fontObject)
	local object = type(fontObject) == "string" and _G[fontObject] or fontObject
	local font, size, flags
	if object and object.GetFont then font, size, flags = object:GetFont() end
	if not size then -- no such font object: the string's own first size, kept (reading it again would grow it)
		if not fs.ftpBase then fs.ftpBase = { fs:GetFont() } end
		font, size, flags = fs.ftpBase[1], fs.ftpBase[2], fs.ftpBase[3]
	end
	if size then pcall(fs.SetFont, fs, chosenFont() or font, size * textScale() * (extra or 1), flags) end
end
local staticTexts = {} -- title, subtitle and hint: { fs, fontObject }
local applyStaticFonts -- below build, which uses it

local function done(id)
	return C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(id)
end
local function inLog(id) return C_QuestLog.GetLogIndexForQuestID(id) ~= nil end

local function guideName(guide)
	local addon = rxp()
	local ok, name = pcall(addon.GetGuideName, guide)
	return ok and name or guide.name or "this guide"
end

---------------------------------------------------------------------------------------------------------------------
-- Data
---------------------------------------------------------------------------------------------------------------------
-- The guide's accept and turn-in steps per quest: quest -> sorted step indices
local function guideIndex(steps)
	local at = {}
	for index, step in ipairs(steps) do
		for _, element in ipairs(type(step.elements) == "table" and step.elements or {}) do
			local id = tonumber(element.questId)
			if id and (element.tag == "accept" or element.tag == "turnin") then
				at[id] = at[id] or {}
				local list = at[id]
				if list[#list] ~= index then list[#list + 1] = index end
			end
		end
	end
	return at
end

-- the guide step in [from, to) that accepts or turns in this quest, if any
local function coveredAt(at, id, from, to)
	for _, index in ipairs(at[id] or {}) do
		if index >= from and index < to then return index end
	end
end

-- { { quest, name, step, plan = { ... }, covered = { [quest] = step } } }, or nil and a reason
---------------------------------------------------------------------------------------------------------------------
-- Which guide the journal shows: the current one, or another reached with < and > (only browsed here: RestedXP keeps
-- its own guide). > follows the guide's own "next" (RestedXP's #next: "Group\\Name" or "Name", several split by ";",
-- the first used); < goes back the way > came, else to a guide whose next is this one. Guides are read with
-- RestedXP's FetchGuide, which parses one without loading it.
---------------------------------------------------------------------------------------------------------------------
local stepGuide -- below
local viewGuide -- nil: the current guide
local history = {} -- guides left with >, for <

local function shownGuide()
	local addon = rxp()
	local guide = viewGuide or (addon and addon.currentGuide)
	if guide and guide.empty then return nil end
	return guide
end

local function fetch(group, name)
	local addon = rxp()
	if not (addon and addon.FetchGuide and name) then return nil end
	local ok, guide = pcall(addon.FetchGuide, addon, group, name)
	return ok and type(guide) == "table" and not guide.empty and guide or nil
end

-- "Group\\Name" or "Name" (in the guide's own group), the first of several
local function nextTarget(guide)
	local spec = type(guide.next) == "string" and guide.next:match("^%s*([^;]+)")
	if not spec then return nil end
	spec = spec:gsub("%s+$", "")
	local group, name = spec:match("^(.-)\\(.+)$")
	return group or guide.group, name or spec
end

local function sameGuide(a, b)
	return a and b and (a == b or (a.name == b.name and a.group == b.group))
end

-- The guides the journal browses: RestedXP Forever's "Dungeon Guide" and "Open World Guide" groups (your faction's),
-- each in level order and holding only the guides RestedXP would offer this character. < > step through the shown
-- guide's list and the Guides dropdown shows both, so neither depends on a guide's next-guide line resolving.
-- Matched by words in RestedXP's group names (not whole names), so a renamed group still lands in the right list:
-- Dungeon Guide = a Forever group with "Dungeon Guide"; Open World = a Forever guide group with neither "Dungeon" nor
-- "Quests" (RestedXP Forever Guide (A), or an "Open World" / "Speedrun" name). Class groups have no "Forever".
local SECTIONS = {
	{ label = "Dungeon Guide", match = function(name) return name:find("Forever", 1, true) and name:find("Dungeon Guide", 1, true) end },
	{ label = "Open World Guide", match = function(name)
		return name:find("Forever", 1, true) and name:find("Guide", 1, true) and not name:find("Dungeon", 1, true)
			and not name:find("Quests", 1, true)
	end },
}
local routes -- { { label, list = { { group, name } }, at = { ["group\\name"] = index } } }, rebuilt on a fresh render
local function routeKey(group, name) return tostring(group):gsub("^%*", "") .. "\\" .. tostring(name) end

local function levelsOf(name)
	local low, high = tostring(name):match("^%s*(%d+)%s*%-%s*(%d+)")
	return tonumber(low) or 999, tonumber(high) or 999
end

local function buildRoutes()
	local addon = rxp()
	local lists = addon and addon.guideList
	local out = {}
	local faction = UnitFactionGroup and UnitFactionGroup("player")
	local side = faction == "Alliance" and "A" or faction == "Horde" and "H" or nil
	for _, section in ipairs(SECTIONS) do
		local route = { label = section.label, list = {}, at = {} }
		for key, group in pairs(type(lists) == "table" and lists or {}) do
			local plain = type(key) == "string" and key:gsub("^%*", "") or ""
			local mark = plain:match("%((%a)%)%s*$")
			if section.match(plain) and not (side and mark and mark ~= side)
				and type(group) == "table" and type(group.names_) == "table" then
				for _, entry in ipairs(group.names_) do
					local name, g = type(entry) == "table" and entry.name, type(entry) == "table" and entry.group or plain
					local id = name and routeKey(g, name)
					if id and not route.at[id] then
						local raw = addon.GetGuideTable and addon.GetGuideTable(g, name)
						local ok, active = true, true
						if raw and addon.IsGuideActive then ok, active = pcall(addon.IsGuideActive, raw) end
						if not (raw and raw.chapter) and (not ok or active) then
							route.at[id] = true
							route.list[#route.list + 1] = { group = g, name = name, label = raw and raw.displayname or nil }
						end
					end
				end
			end
		end
		table.sort(route.list, function(a, b)
			local al, ah = levelsOf(a.name)
			local bl, bh = levelsOf(b.name)
			if al ~= bl then return al < bl end
			if ah ~= bh then return ah < bh end
			return a.name < b.name
		end)
		for i, entry in ipairs(route.list) do route.at[routeKey(entry.group, entry.name)] = i end
		out[#out + 1] = route
	end
	-- neither list found (RestedXP named its groups some other way): the current guide's own group, as before
	local empty = true
	for _, route in ipairs(out) do if #route.list > 0 then empty = false end end
	local current = addon and addon.currentGuide
	if empty and type(current) == "table" and type(lists) == "table" and current.group then
		local own = lists[current.groupdisplayname or current.group] or lists["*" .. tostring(current.group)]
		local route = { label = tostring(current.groupdisplayname or current.group):gsub("^%*", ""), list = {}, at = {} }
		for _, entry in ipairs(type(own) == "table" and type(own.names_) == "table" and own.names_ or {}) do
			if type(entry) == "table" and entry.name then
				local g = entry.group or current.group
				local raw = addon.GetGuideTable and addon.GetGuideTable(g, entry.name)
				route.list[#route.list + 1] = { group = g, name = entry.name, label = type(raw) == "table" and raw.displayname or nil }
			end
		end
		for i, entry in ipairs(route.list) do route.at[routeKey(entry.group, entry.name)] = i end
		if #route.list > 0 then out = { route } end
	end
	return out
end

local function getRoutes(fresh)
	if fresh or not routes then routes = buildRoutes() end
	return routes
end

-- the shown guide's place: its route and index there (nil when it is in neither group)
local function routeOf(guide)
	if not guide then return nil end
	local id = routeKey(guide.group, guide.name)
	for _, route in ipairs(getRoutes()) do
		local i = route.at[id]
		if i then return route, i end
	end
	-- a guide RestedXP lists under another group name: match on the name alone
	for _, route in ipairs(getRoutes()) do
		for i, entry in ipairs(route.list) do
			if entry.name == guide.name then return route, i end
		end
	end
end

local function routeStep(guide, delta)
	local route, i = routeOf(guide)
	local entry = route and route.list[i + delta]
	return entry and fetch(entry.group, entry.name) or nil, route ~= nil
end

local function nextGuide(guide)
	local target, routed = routeStep(guide, 1)
	if routed then return target end
	local group, name = nextTarget(guide)
	return name and fetch(group, name) or nil
end

local function previousGuide(guide)
	local target, routed = routeStep(guide, -1)
	if routed then return target end
	local last = history[#history]
	if last then return last end
	local addon = rxp()
	for key, other in pairs(addon and addon.guides or {}) do
		if type(key) == "string" and type(other) == "table" and type(other.next) == "string" and not sameGuide(other, guide) then
			local group, name = nextTarget(other)
			if name == guide.name and (group == guide.group or not group) then return fetch(other.group, other.name) end
		end
	end
end

local render, listWidth -- below
-- < (delta -1) or > (+1): show the guide before / after the shown one; back at the current guide, the view resets
function stepGuide(delta)
	local shown = shownGuide()
	if not shown then return end
	local target
	if delta > 0 then
		target = nextGuide(shown)
		if not target then return end
		history[#history + 1] = shown
	else
		target = previousGuide(shown)
		if not target then return end
		if history[#history] == target then history[#history] = nil end
	end
	local addon = rxp()
	if sameGuide(target, addon and addon.currentGuide) then
		viewGuide = nil
		wipe(history)
	else
		viewGuide = target
	end
	if scroll then scroll:SetVerticalScroll(0) end
	render()
end

-- Does this guide come after your current RestedXP guide (later, at a higher level)? By RestedXP's guide menu order
-- when both are in one group, else along the next-guide chain from the current guide (raw guide data, not parsed).
local LATER_ALPHA = 0.6
local function isLater(guide)
	local addon = rxp()
	local current = addon and addon.currentGuide
	if not (guide and current) or sameGuide(guide, current) then return false end
	local route, here = routeOf(current)
	local other, there = routeOf(guide)
	if route and route == other then return there > here end
	local g, seen = current, 0
	while g and seen < 80 do
		seen = seen + 1
		local group, name = nextTarget(g)
		if not name then return false end
		if name == guide.name then return true end
		g = addon.GetGuideTable and addon.GetGuideTable(group, name) or nil
	end
	return false
end

-- the dropdown's choice: show that guide (back at the current one, the view resets)
local function chooseGuide(group, name)
	local addon = rxp()
	local current = addon and addon.currentGuide
	if current and current.name == name and (current.group == group or not group) then
		viewGuide = nil
	else
		local target = fetch(group, name)
		if not target then return false end
		viewGuide = target
	end
	wipe(history)
	if scroll then scroll:SetVerticalScroll(0) end
	render()
	return true
end

-- A later guide: which zone guide on the way to it (from your place in the current guide, through each guide between)
-- hands in a prerequisite it is missing. Hand-ins per guide are read once (weak keys: a guide RestedXP drops goes).
local turninsOf = setmetatable({}, { __mode = "k" })
local function turnins(steps)
	local known = turninsOf[steps]
	if known then return known end
	known = {}
	for index, step in ipairs(steps) do
		for _, element in ipairs(type(step.elements) == "table" and step.elements or {}) do
			local id = tonumber(element.questId)
			if id and element.tag == "turnin" and not known[id] then known[id] = index end
			for _, other in ipairs(element.tag == "turnin" and type(element.ids) == "table" and element.ids or {}) do
				other = tonumber(other)
				if other and not known[other] then known[other] = index end
			end
		end
	end
	turninsOf[steps] = known
	return known
end
-- { { name, turnins, from } } for the guides from the current one (at your step) up to the shown later guide
local function guidesBefore(shown)
	local addon = rxp()
	local current = addon and addon.currentGuide
	if not (shown and current) or sameGuide(shown, current) then return nil end
	local route, here = routeOf(current)
	local other, there = routeOf(shown)
	if not (route and route == other and there > here) then return nil end
	local okProgress, p = pcall(addon.GetGuideProgress)
	local out = {}
	for i = here, there - 1 do
		local entry = route.list[i]
		local g = i == here and current or fetch(entry.group, entry.name)
		if g and type(g.steps) == "table" then
			out[#out + 1] = { name = guideName(g), turnins = turnins(g.steps), from = i == here and (okProgress and tonumber(p) or 1) or 1 }
		end
	end
	return out
end
-- the guide before the shown one that hands in this quest (the first on the way), or nil
local function doneOnTheWay(before, id)
	for _, g in ipairs(before or {}) do
		local at = g.turnins[id]
		if at and at >= g.from then return g.name, at end
	end
end

local function collect()
	if not (api.prereqDataReady and api.prereqDataReady()) then
		return nil, "Questie is needed for this window: it knows each quest's prerequisites. Install or enable Questie and /reload."
	end
	local addon = rxp()
	local guide = shownGuide()
	if guide and not guide.steps then guide = fetch(guide.group, guide.name) end
	local steps = guide and guide.steps
	if type(steps) ~= "table" then return nil, "No RestedXP guide is loaded." end
	-- the current guide from your step; another guide from its start
	local progress = 1
	if not viewGuide or sameGuide(viewGuide, addon.currentGuide) then
		local okProgress, p = pcall(addon.GetGuideProgress)
		progress = okProgress and tonumber(p) or 1
	end
	local at = guideIndex(steps)
	local list, checked, seen = {}, 0, {}
	local before -- the guides on the way to a later guide (worked out once, when needed)
	for index = progress, #steps do
		for _, element in ipairs(type(steps[index].elements) == "table" and steps[index].elements or {}) do
			local id = tonumber(element.questId)
			if element.tag == "accept" and id and not seen[id] and checked < MAX_QUESTS then
				seen[id] = true
				checked = checked + 1
				if not done(id) and not inLog(id) then
					local plan, direct = api.prereqPlan(id)
					if plan and #plan > 0 then
						-- blocked when a direct prerequisite is not taken care of by the guide before this step
						local blocked, covered = false, {}
						for _, entry in ipairs(plan) do
							covered[entry.quest] = coveredAt(at, entry.quest, progress, index)
						end
						for pre in pairs(direct) do
							if not covered[pre] then blocked = true end
						end
						if blocked then
							-- a later guide: the guides before it that hand in its missing prerequisites
							before = before == nil and (guidesBefore(guide) or false) or before
							local doneBy, missing = {}, 0
							for _, pre in ipairs(plan) do
								if not covered[pre.quest] then
									local by, at = doneOnTheWay(before or nil, pre.quest)
									if by then doneBy[pre.quest] = { guide = by, step = at } else missing = missing + 1 end
								end
							end
							list[#list + 1] = { quest = id, name = api.prereqQuestName(id), step = index, plan = plan,
								covered = covered, doneBy = before and doneBy or nil, notOnTheWay = before and missing or nil }
						end
					end
				end
			end
		end
	end
	return list, nil, guideName(guide), progress
end

---------------------------------------------------------------------------------------------------------------------
-- Waypoints (a click on a step with a place)
---------------------------------------------------------------------------------------------------------------------
local function say(text)
	DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99ForeverTrackerPlus|r " .. text)
end

local function mapName(map)
	local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
	return info and info.name or ("map " .. map)
end

local function setWaypoint(map, x, y)
	if C_Map.CanSetUserWaypointOnMap and C_Map.CanSetUserWaypointOnMap(map) and UiMapPoint then
		local now = root.setPin(map, x, y) -- (false: in a fight, it waits)
		say(("waypoint set: %s %.1f, %.1f%s"):format(mapName(map), x * 100, y * 100, now and "" or " (when the fight ends)"))
	else
		say(("go to %s %.1f, %.1f (the game cannot pin that map)"):format(mapName(map), x * 100, y * 100))
	end
end

---------------------------------------------------------------------------------------------------------------------
-- Drawing. 3.3.4 (the user's concept art): the chain is a trail (Trail.lua): orange behind you, the next stop a
-- bright card with everything to do there, grey ahead, the guide's own quest at the end. Everything is pooled.
---------------------------------------------------------------------------------------------------------------------
local TEX = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\"
local ORANGE, HEAD, QUIET, BIG, DIM = { 1, 0.616, 0.27 }, { 0.949, 0.902, 0.784 }, { 0.72, 0.686, 0.62 }, { 0.957, 0.776, 0.329 }, { 0.86, 0.83, 0.77 }
local STYLE = { -- font object, colour, size factor
	kicker = { "GameFontNormal", ORANGE },
	quest = { "GameFontNormalLarge", HEAD, 1.35 },
	info = { "GameFontHighlightSmall", QUIET },
	body = { "GameFontHighlight", QUIET },
	step = { "GameFontHighlight", DIM },
	note = { "GameFontHighlight", { 0.69, 0.663, 0.612 } },
}
local DOT = "  \194\183  "
local NODE_X, TEXT_X = 34, 72 -- the trail's line, and where the words start

-- a flat button in the look of the concept: gold for the one thing to do, else dark (Talents.lua uses it too)
function api.trailTextButton(parent, label, gold)
	local k = kit()
	local b = CreateFrame("Button", nil, parent)
	local bg = b:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	if gold then k.gradient(bg, { 0.957, 0.776, 0.329 }, { 0.7, 0.51, 0.17 })
	else k.gradient(bg, { 0.14, 0.145, 0.165 }, { 0.095, 0.1, 0.115 }) end
	k.border(b, gold and { 1, 0.87, 0.52 } or { 0.3, 0.31, 0.34 })
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.14)
	b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	b.label:SetPoint("CENTER")
	b.label:SetText(label)
	if gold then
		b.label:SetTextColor(0.1, 0.07, 0.035)
		b.label:SetShadowColor(0, 0, 0, 0)
	else
		b.label:SetTextColor(0.86, 0.83, 0.77)
	end
	return b
end

local function hideTip(self) if GameTooltip:GetOwner() == self then GameTooltip:Hide() end end
local function lineEnter(self)
	self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:SetText(mapName(self.map), 1, 0.82, 0)
	GameTooltip:AddLine(("Click: waypoint to %.1f, %.1f."):format(self.x * 100, self.y * 100), 1, 1, 1, true)
	GameTooltip:Show()
end
local function pinClick(self) if self.map then setWaypoint(self.map, self.x, self.y) end end

local function acquire()
	used = used + 1
	local line = pool[used]
	if not line then
		line = CreateFrame("Button", nil, content)
		line:SetFrameLevel((content:GetFrameLevel() or 1) + 5) -- over the next stop's card
		line.text = line:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		line.text:SetJustifyH("LEFT")
		line.text:SetJustifyV("TOP")
		line.icon = line:CreateTexture(nil, "ARTWORK")
		line.icon:SetSize(ICON_SIZE, ICON_SIZE)
		line.icon:SetPoint("TOPLEFT", 0, 1)
		line.highlight = line:CreateTexture(nil, "HIGHLIGHT")
		line.highlight:SetAllPoints()
		line.highlight:SetColorTexture(1, 0.9, 0.6, 0.08)
		line.pin = line:CreateTexture(nil, "OVERLAY")
		line.pin:SetTexture(TEX .. "MapPin")
		line.pin:SetSize(14, 14)
		line.pin:SetPoint("TOPRIGHT", 0, 0)
		line:SetScript("OnClick", pinClick)
		line:SetScript("OnLeave", hideTip)
		pool[used] = line
	end
	return line
end

local y
-- right: room kept free at the right edge
local function addLine(style, text, indent, map, px, py, gap, icon, right)
	local line = acquire()
	local font, color = STYLE[style][1], STYLE[style][2]
	styleText(line.text, font, STYLE[style][3])
	line.text:SetTextColor(color[1], color[2], color[3])
	local iconSize = math.floor(ICON_SIZE * textScale() + 0.5)
	line.icon:SetShown(icon ~= nil)
	line.icon:SetSize(iconSize, iconSize)
	if icon then centreIcon(line.icon, icon) end -- 3.2.2: the "!" and "?" centred
	local iconRoom = icon and iconSize + 4 or 0
	right = right or 0
	line.text:ClearAllPoints()
	line.text:SetPoint("TOPLEFT", iconRoom, 0)
	local width = content:GetWidth() - indent - iconRoom - right - (map and 18 or 0)
	line.text:SetWidth(math.max(width, 50))
	line.text:SetText(text)
	local height = math.max(math.ceil(line.text:GetStringHeight()), icon and iconSize or 0) + 2
	y = y - (gap or 2)
	line:ClearAllPoints()
	line:SetPoint("TOPLEFT", content, "TOPLEFT", indent, y)
	line.top = y
	line:SetPoint("RIGHT", content, "RIGHT", -right, 0)
	line:SetHeight(height)
	line.map, line.x, line.y = map, px, py
	local clickable = map and px and py and true or false
	line:EnableMouse(clickable)
	line.highlight:SetShown(clickable)
	line.pin:SetShown(clickable)
	line:SetScript("OnEnter", clickable and lineEnter or nil)
	line:Show()
	y = y - height
	return line
end

-- what to do at a stop, in Questie's words: its first task, else who to talk to; nil when the data has neither
-- (the stop then shows the quest's name). Also the task's kind, for the stop's picture.
local function taskOf(pre)
	local first, more
	for _, s in ipairs(pre.steps) do
		if s.kind ~= "accept" and s.kind ~= "turnin" then
			if first then more = (more or 0) + 1 else first = s end
		end
	end
	if first then
		local text = first.text:gsub("%s*%b()%s*$", ""):gsub(" slain$", "")
		return text .. (more and (", and %d more"):format(more) or ""), first.kind
	end
	local last = pre.steps[#pre.steps]
	if not last or last.kind ~= "turnin" then return nil, "turnin" end
	for _, way in ipairs({ { " to ", "Talk to " }, { " at ", "Go to " } }) do
		local start = "Turn in " .. pre.name .. way[1]
		if last.text:sub(1, #start) == start then
			local who = last.text:sub(#start + 1):gsub("%s*%b()%s*$", "")
			if who ~= "" and who ~= "?" then return way[2] .. who, "turnin" end
		end
	end
	return nil, "turnin"
end
api.prereqTask = taskOf -- (tests)
-- the first step with a place on the map
local function placeOf(pre)
	for _, s in ipairs(pre.steps) do if s.map and s.x and s.y then return s end end
end

-- the parts of the chain you have done, earliest first (walked back from the quests still to do; Questie's data)
local function doneParts(entry)
	local get = api.questieGet
	local out, seen = {}, {}
	if not get then return out end
	local function list(id, field)
		local ok, v = pcall(get, "Quest", id, field)
		return ok and type(v) == "table" and v or {}
	end
	local function back(id, depth)
		if depth > 20 or #out >= 40 then return end
		local function take(pre)
			if seen[pre] or not done(pre) then return end
			seen[pre] = true
			back(pre, depth + 1)
			out[#out + 1] = pre
		end
		for _, pre in ipairs(list(id, "preQuestSingle")) do if done(pre) then take(pre) break end end -- (one is enough)
		for _, pre in ipairs(list(id, "preQuestGroup")) do take(pre) end
	end
	for _, pre in ipairs(entry.plan) do back(pre.quest, 1) end
	back(entry.quest, 1)
	return out
end

-- a stop on the trail
local stops, stopsUsed = {}, 0
local opened = {} -- a later stop you opened: its steps show
local STOP_ICONS = { kill = "Icons\\Swords", collect = "Icons\\Bag", buy = "Icons\\Coins", use = "Icons\\Gear",
	reputation = "Icons\\BannerBlue", turnin = "Icons\\Scroll", accept = "Icons\\Scroll" }
local function stopEnter(self)
	if not self.quest then return end
	self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:SetText(self.questName, 1, 0.82, 0)
	GameTooltip:AddLine(opened[self.quest] and "Click: hide its steps." or "Click: show each step.", 1, 1, 1, true)
	GameTooltip:Show()
end
local function acquireStop()
	stopsUsed = stopsUsed + 1
	local s = stops[stopsUsed]
	if s then return s end
	local T, k = api.trail, kit()
	s = CreateFrame("Button", nil, content)
	s:SetFrameLevel((content:GetFrameLevel() or 1) + 1)
	-- the piece of the trail up to the stop before it
	s.line = content:CreateTexture(nil, "BACKGROUND")
	s.card = s:CreateTexture(nil, "BACKGROUND")
	s.cardEdges = {}
	k.gradient(s.card, { 0.2, 0.15, 0.1 }, { 0.12, 0.095, 0.07 })
	for i = 1, 4 do s.cardEdges[i] = s:CreateTexture(nil, "BORDER") end
	for i, e in ipairs(s.cardEdges) do
		local c = kit().C.edge
		e:SetColorTexture(c[1], c[2], c[3], 1)
		e:SetPoint(i == 2 and "BOTTOMLEFT" or i == 4 and "TOPRIGHT" or "TOPLEFT", s.card)
		e:SetPoint(i == 1 and "TOPRIGHT" or i == 3 and "BOTTOMLEFT" or "BOTTOMRIGHT", s.card)
		if i < 3 then e:SetHeight(1) else e:SetWidth(1) end
	end
	s.hl = s:CreateTexture(nil, "HIGHLIGHT")
	s.hl:SetPoint("TOPLEFT", TEXT_X - 8, 0)
	s.hl:SetPoint("BOTTOMRIGHT")
	s.hl:SetColorTexture(1, 0.9, 0.6, 0.06)
	s.node = T.node(s, 26)
	s.title = s:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	s.title:SetJustifyH("LEFT")
	s.title:SetWordWrap(false)
	s.info = s:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	s.info:SetJustifyH("LEFT")
	s.info:SetTextColor(QUIET[1], QUIET[2], QUIET[3])
	s.right = s:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	s.right:SetJustifyH("RIGHT")
	s.pin = CreateFrame("Button", nil, s)
	s.pin:SetSize(24, 24)
	s.pin.icon = T.icon(s.pin, 24)
	s.pin.icon:SetAllPoints()
	s.pin.icon:Set(TEX .. "MapPin", kit().C.ctrlEdge)
	s.way = api.trailTextButton(s, "Waypoint", true)
	for _, b in ipairs({ s.pin, s.way }) do
		b:SetFrameLevel((content:GetFrameLevel() or 1) + 7)
		b:SetScript("OnClick", pinClick)
		b:SetScript("OnEnter", lineEnter)
		b:SetScript("OnLeave", hideTip)
	end
	s:SetScript("OnEnter", stopEnter)
	s:SetScript("OnLeave", hideTip)
	s:SetScript("OnClick", function(self)
		if not self.quest then return end
		opened[self.quest] = not opened[self.quest] or nil
		hideTip(self)
		render()
	end)
	stops[stopsUsed] = s
	return s
end
local lastNodeY -- the stop before: its middle
local function stopNode(s, o, at)
	s.node:Set(o)
	s.node:ClearAllPoints()
	s.node:SetPoint("CENTER", content, "TOPLEFT", NODE_X, at)
	s.line:SetShown(lastNodeY ~= nil)
	if lastNodeY then
		local c = (o.state == "done" or o.state == "next") and api.trail.C.done or api.trail.C.line
		s.line:SetColorTexture(c[1], c[2], c[3], 1)
		s.line:ClearAllPoints()
		s.line:SetPoint("TOP", content, "TOPLEFT", NODE_X, lastNodeY)
		s.line:SetSize(3, math.max(lastNodeY - at, 1))
	end
	lastNodeY = at
end
-- kind "done", "todo" or "goal" (the guide's quest). o: title, info, right, icon, quest, place
local function addStop(kind, o)
	local s = acquireStop()
	local k = textScale()
	local room = content:GetWidth()
	s.quest, s.questName = o.quest, o.name
	s:EnableMouse(o.quest ~= nil)
	s.hl:SetShown(o.quest ~= nil)
	s.way:Hide()
	s.pin:SetShown(o.place ~= nil)
	if o.place then s.pin.map, s.pin.x, s.pin.y = o.place.map, o.place.x, o.place.y end
	local goal = kind == "goal"
	s.card:SetShown(goal)
	for _, e in ipairs(s.cardEdges) do e:SetShown(goal) end
	styleText(s.title, goal and "GameFontNormalLarge" or "GameFontHighlight")
	styleText(s.info, "GameFontHighlightSmall")
	styleText(s.right, goal and "GameFontNormalLarge" or "GameFontHighlight")
	s.right:SetText(o.right or "")
	local rc = kind == "done" and { 1, 0.69, 0.42 } or BIG
	s.right:SetTextColor(rc[1], rc[2], rc[3])
	local rightRoom = math.ceil(s.right:GetStringWidth() or 0) + (o.place and 32 or 0) + 10
	s.title:SetText(o.title)
	local tc = goal and kit().C.gold or kind == "done" and QUIET or DIM
	s.title:SetTextColor(tc[1], tc[2], tc[3])
	s.title:SetWidth(math.max(room - TEXT_X - rightRoom - 8, 60))
	s.info:SetWidth(math.max(room - TEXT_X - rightRoom - 8, 60))
	s.info:SetText(o.info or "")
	local pad = goal and 10 or 5
	local th = math.ceil(s.title:GetStringHeight() or 12)
	local ih = o.info and o.info ~= "" and math.ceil(s.info:GetStringHeight() or 10) + 3 or 0
	local h = math.max(pad * 2 + th + ih, goal and 58 or kind == "done" and math.floor(26 * k) or 42)
	y = y - (goal and 10 or 2)
	s:ClearAllPoints()
	s:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
	s:SetSize(room, h)
	s.card:ClearAllPoints()
	s.card:SetAllPoints(s)
	local top = -(h - th - ih) / 2
	s.title:ClearAllPoints()
	s.title:SetPoint("TOPLEFT", TEXT_X, top)
	s.info:ClearAllPoints()
	s.info:SetPoint("TOPLEFT", TEXT_X, top - th - 3)
	s.right:ClearAllPoints()
	s.right:SetPoint("RIGHT", s, "RIGHT", o.place and -40 or -8, 0)
	s.pin:ClearAllPoints()
	s.pin:SetPoint("RIGHT", s, "RIGHT", -8, 0)
	stopNode(s, { state = kind == "done" and "done" or "todo", icon = kind ~= "done" and TEX .. (goal and "TrailGoal" or o.icon) or nil,
		size = kind == "done" and 18 or goal and 40 or 28, color = goal and kit().C.gold or nil }, y - h / 2)
	if goal then s.node.pic:SetAlpha(1) end
	s:Show()
	y = y - h
end
-- the next stop: a card with every step of it
local function addNextStop(o, steps)
	local s = acquireStop()
	s.quest = nil
	s:EnableMouse(false)
	s.hl:Hide()
	s.pin:Hide()
	s.card:Show()
	for _, e in ipairs(s.cardEdges) do e:Show() end
	local room, k = content:GetWidth(), textScale()
	y = y - 8
	local top = y
	styleText(s.right, "GameFontNormal")
	s.right:SetText(o.right or "")
	s.right:SetTextColor(BIG[1], BIG[2], BIG[3])
	local buttonW, buttonH = 0, math.floor(24 * k + 0.5)
	s.way:SetShown(o.place ~= nil)
	if o.place then
		styleText(s.way.label, "GameFontNormalSmall")
		s.way.label:SetTextColor(0.1, 0.07, 0.035)
		s.way.map, s.way.x, s.way.y = o.place.map, o.place.x, o.place.y
		buttonW = math.ceil(s.way.label:GetStringWidth() or 60) + 26
		s.way:SetSize(buttonW, buttonH)
	end
	local rightRoom = math.max(math.ceil(s.right:GetStringWidth() or 0), buttonW) + 22
	addLine("kicker", o.kicker, TEXT_X, nil, nil, nil, 10, nil, rightRoom)
	styleText(s.title, "GameFontNormalLarge", 1.1)
	s.title:SetTextColor(1, 0.953, 0.839)
	s.title:SetWidth(math.max(room - TEXT_X - rightRoom, 60))
	s.title:SetText(o.title)
	s.title:ClearAllPoints()
	s.title:SetPoint("TOPLEFT", content, "TOPLEFT", TEXT_X, y - 2)
	y = y - 2 - math.ceil(s.title:GetStringHeight() or 16)
	if o.info ~= "" then addLine("info", o.info, TEXT_X, nil, nil, nil, 4, nil, rightRoom) end
	s.info:SetText("")
	y = math.min(y, top - 10 - math.floor(18 * k) - buttonH - 4) -- the button's room
	for i, step in ipairs(steps) do
		addLine("step", step.text, TEXT_X, step.map, step.x, step.y, i == 1 and 6 or nil, STEP_ICONS[step.kind], 12)
	end
	y = math.min(y - 10, top - 64)
	s:ClearAllPoints()
	s:SetPoint("TOPLEFT", content, "TOPLEFT", 0, top)
	s:SetSize(room, top - y)
	s.card:ClearAllPoints()
	s.card:SetPoint("TOPLEFT", NODE_X + 6, 0)
	s.card:SetPoint("BOTTOMRIGHT")
	s.right:ClearAllPoints()
	s.right:SetPoint("TOPRIGHT", -12, -11)
	s.way:ClearAllPoints()
	s.way:SetPoint("TOPRIGHT", -12, -12 - math.floor(18 * k))
	stopNode(s, { state = "next", icon = TEX .. o.icon, size = 46 }, top - 38)
	s:Show()
	y = y - 4
end

-- The chain's reward items: a row each (picture, name, what it is), or a small picture when there is no room for
-- more rows; the game's item tooltip on hover.
local iconPool, iconsUsed = {}, 0
local function itemEnter(self)
	self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	if GameTooltip.SetItemByID then GameTooltip:SetItemByID(self.item) else GameTooltip:SetHyperlink("item:" .. self.item) end
	GameTooltip:Show()
end
local function itemIcon(item)
	local icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(item)
	if not icon and GetItemIcon then icon = GetItemIcon(item) end
	return icon or "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Question"
end
-- name, quality colour, "Leather, Chest" (the game's words; nil until the item is loaded)
local function itemWords(item)
	local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
	if not getInfo then return nil end
	local name, _, quality, _, _, _, sub, _, loc = getInfo(item)
	if not name then return nil end
	local c = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
	local slot = type(loc) == "string" and loc ~= "" and _G[loc] or nil
	local what = {}
	if type(sub) == "string" and sub ~= "" then what[1] = sub end
	if type(slot) == "string" and slot ~= sub then what[#what + 1] = slot end
	return name, c and { c.r, c.g, c.b } or DIM, table.concat(what, ", ")
end
local function acquireItem()
	iconsUsed = iconsUsed + 1
	local b = iconPool[iconsUsed]
	if b then return b end
	b = CreateFrame("Button", nil, frame.rewardBox)
	b.pic = api.trail.icon(b, 32)
	b.pic:SetPoint("LEFT")
	b.name = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	b.name:SetJustifyH("LEFT")
	b.name:SetWordWrap(false)
	b.what = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.what:SetJustifyH("LEFT")
	b.what:SetWordWrap(false)
	b.what:SetTextColor(QUIET[1], QUIET[2], QUIET[3])
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 0.9, 0.6, 0.08)
	b:SetScript("OnEnter", itemEnter)
	b:SetScript("OnLeave", hideTip)
	iconPool[iconsUsed] = b
	return b
end
-- the box under the list of quests; it takes at most about half the column. money: "2g 30s" or ""
local function drawRewards(items, money)
	local box = frame.rewardBox
	if #items == 0 and money == "" then box:SetHeight(1); box:Hide() return end
	box:Show()
	local k, width = textScale(), listWidth() - 28
	styleText(box.title, "GameFontNormalLarge", 0.95)
	box.title:SetWidth(width)
	box.title:SetWordWrap(false)
	box.title:SetJustifyH("LEFT")
	styleText(box.note, "GameFontHighlightSmall")
	local top = 10
	box.title:SetPoint("TOPLEFT", 14, -top)
	top = top + math.ceil(box.title:GetStringHeight() or 16) + 6
	local rowH = math.floor(38 * k + 0.5)
	-- (the list above keeps room for a quest and a half, the note below needs up to four lines)
	local column = (frame:GetHeight() or HEIGHT) - 90
	local room = math.min(column * 0.55, column - 34 - 100 * k) - top - 56 * k
	local rows = math.min(#items, math.max(math.floor(room / rowH), 0), 4)
	for i = 1, rows do
		local b = acquireItem()
		local name, color, what = itemWords(items[i])
		b.item = items[i]
		b.pic:SetSize(rowH - 6, rowH - 6)
		b.pic:Set(itemIcon(items[i]), color or api.trail.C.todo)
		styleText(b.name, "GameFontNormal")
		styleText(b.what, "GameFontHighlightSmall")
		b.name:SetText(name or "Loading ...")
		b.name:SetTextColor((color or QUIET)[1], (color or QUIET)[2], (color or QUIET)[3])
		b.what:SetText(what or "")
		b.name:SetWidth(width - rowH - 4)
		b.what:SetWidth(width - rowH - 4)
		b.name:ClearAllPoints()
		b.name:SetPoint(what and what ~= "" and "BOTTOMLEFT" or "LEFT", b, "LEFT", rowH + 4, what and what ~= "" and 1 or 0)
		b.what:ClearAllPoints()
		b.what:SetPoint("TOPLEFT", b, "LEFT", rowH + 4, -2)
		b.name:Show(); b.what:Show()
		b:SetSize(width, rowH)
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", box, "TOPLEFT", 14, -top)
		b:Show()
		top = top + rowH
	end
	-- the others: small pictures
	local size, gap = math.floor(24 * k + 0.5), 4
	local perLine = math.max(math.floor((width + gap) / (size + gap)), 1)
	for i = rows + 1, #items do
		local n = i - rows - 1
		local b = acquireItem()
		local _, color = itemWords(items[i])
		b.item = items[i]
		b.pic:SetSize(size, size)
		b.pic:Set(itemIcon(items[i]), color or api.trail.C.todo)
		b.name:Hide(); b.what:Hide()
		b:SetSize(size, size)
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", box, "TOPLEFT", 14 + (n % perLine) * (size + gap), -(top + 4 + math.floor(n / perLine) * (size + gap)))
		b:Show()
	end
	if #items > rows then top = top + 4 + math.ceil((#items - rows) / perLine) * (size + gap) end
	box.note:SetWidth(width)
	box.note:SetText((money ~= "" and (money .. "  with the best reward of each quest sold.\n") or "") .. "Skip the chain: you miss all of it.")
	box.note:SetPoint("TOPLEFT", 14, -(top + 6))
	box:SetHeight(top + 6 + math.ceil(box.note:GetStringHeight() or 12) + 8)
end

-- Vendor value of an item (the game's item data; nil until the client has loaded it, which is then requested)
local waitingItems = false
local function sellPrice(item)
	local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
	if not getInfo then return 0 end
	local name, _, _, _, _, _, _, _, _, _, price = getInfo(item)
	if not name then
		waitingItems = true
		if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, item) end
		return nil
	end
	return tonumber(price) or 0
end

-- The reward items of these quests (each once) and the vendor money they add: per quest the highest vendor value among
-- its reward items (the option worth most when sold)
local function rewardItemsOf(ids)
	local items, seen, extra = {}, {}, 0
	for _, id in ipairs(ids) do
		local list = api.questRewardItems and api.questRewardItems(id)
		local best = 0
		for _, item in ipairs(list or {}) do
			if not seen[item] then seen[item] = true; items[#items + 1] = item end
			local price = sellPrice(item)
			if price and price > best then best = price end
		end
		extra = extra + best
	end
	return items, extra
end

-- Whether < and > lead anywhere, and whether the Guides list has entries. A guide in the Dungeon / Open World lists
-- answers from its place there (no parsing); any other guide by RestedXP's next chain, worked out once per guide
-- until the next fresh render.
local neighbours = {}
local function guideKey(guide) return guide and (tostring(guide.group) .. "\\" .. tostring(guide.name)) or "" end
local function neighboursOf(guide)
	local menu = false
	for _, route in ipairs(getRoutes()) do if #route.list > 0 then menu = true end end
	local route, i = routeOf(guide)
	if route then return { prev = i > 1, nxt = i < #route.list, menu = menu } end
	local key = guideKey(guide)
	local known = neighbours[key]
	if not known then
		known = { prev = guide ~= nil and previousGuide(guide) ~= nil, nxt = guide ~= nil and nextGuide(guide) ~= nil }
		neighbours[key] = known
	end
	return { prev = known.prev, nxt = known.nxt, menu = menu }
end

-- The list (every accept step's prerequisite plan) for one guide at one step. Redraws for item data, fonts or a new
-- window size use it again; opening, Refresh, another guide or a quest accepted / turned in build it anew.
local cached -- { key, list, reason, guide, progress }
local function cachedCollect(fresh)
	local shown = shownGuide()
	local progress = 1
	local addon = rxp()
	if shown and (not viewGuide or sameGuide(viewGuide, addon and addon.currentGuide)) then
		local ok, p = pcall(addon.GetGuideProgress)
		progress = ok and tonumber(p) or 1
	end
	local key = guideKey(shown) .. "#" .. progress .. (api.prereqDataReady and api.prereqDataReady() and "" or "#noquestie")
	if fresh or not cached or cached.key ~= key then
		local list, reason, guide, p = collect()
		cached = { key = key, list = list, reason = reason, guide = guide, progress = p }
	end
	return cached.list, cached.reason, cached.guide, cached.progress
end

-- R106-96: the left list (user's reference, "Missing Prerequisites"): one row per quest you cannot pick up, with its
-- name (coloured by its level against yours), the whole chain's experience, and "Level - Step - N missing". A click
-- shows that quest's page on the right; the chosen row is gold.
local selected -- the quest whose page is shown
local listRows = {}
function listWidth()
	local w = frame and frame:GetWidth() or WIDTH
	return math.floor(math.min(math.max(w * 0.31, 225), 330))
end
local function difficultyColor(level)
	if api.questDifficultyRGB then
		local r, g, b = api.questDifficultyRGB(level)
		if r then return r, g, b end
	end
	if level and GetQuestDifficultyColor then
		local ok, c = pcall(GetQuestDifficultyColor, level)
		if ok and type(c) == "table" and c.r then return c.r, c.g, c.b end
	end
	return 1, 0.82, 0
end
-- experience: the whole chain, the quests before it, the quest itself
local function entryXP(entry)
	if not api.questRewardTotals then return 0, 0, 0 end
	local pre = {}
	for _, p in ipairs(entry.plan) do pre[#pre + 1] = p.quest end
	local before = (api.questRewardTotals(pre)) or 0
	local own = (api.questRewardTotals({ entry.quest })) or 0
	return before + own, before, own
end
-- the quests before it that neither this guide nor a guide on the way does
local function missingCount(entry)
	local n = 0
	for _, p in ipairs(entry.plan) do
		if not entry.covered[p.quest] and not (entry.doneBy and entry.doneBy[p.quest]) then n = n + 1 end
	end
	return n
end
local function formatXP(xp)
	if FormatLargeNumber then
		local ok, s = pcall(FormatLargeNumber, xp)
		if ok and type(s) == "string" then return s .. " XP" end
	end
	return tostring(xp) .. " XP"
end
local function questLevel(id) return api.prereqQuestLevel and api.prereqQuestLevel(id) or nil end

-- the same quests stand before both: doing them opens both
local function samePlan(a, b)
	if #a.plan ~= #b.plan then return false end
	local set = {}
	for _, p in ipairs(a.plan) do set[p.quest] = true end
	for _, p in ipairs(b.plan) do if not set[p.quest] then return false end end
	return true
end

local function drawList(list)
	local k = kit()
	local C = k.C
	local width = math.max((listScroll:GetWidth() or listWidth()) - 2, 100)
	listContent:SetWidth(width)
	local rowH = math.floor(64 * textScale() + 0.5)
	local TEXT = 58
	local top, chosen, twins = 0, nil, 0
	for i, entry in ipairs(list or {}) do
		local row = listRows[i]
		if not row then
			row = CreateFrame("Button", nil, listContent)
			row.sel = row:CreateTexture(nil, "BACKGROUND")
			row.sel:SetAllPoints()
			if k.hGradient then k.hGradient(row.sel, C.on, 0.32, 0.08) else row.sel:SetColorTexture(1, 0.82, 0, 0.14) end
			row.edges = {}
			for e = 1, 2 do
				local t = row:CreateTexture(nil, "BORDER")
				t:SetPoint(e == 1 and "TOPLEFT" or "BOTTOMLEFT")
				t:SetPoint(e == 1 and "TOPRIGHT" or "BOTTOMRIGHT")
				t:SetHeight(1)
				row.edges[e] = t
			end
			row.hl = row:CreateTexture(nil, "HIGHLIGHT")
			row.hl:SetAllPoints()
			row.hl:SetColorTexture(1, 0.9, 0.6, 0.08)
			row.node = api.trail.node(row, 34)
			row.node:SetPoint("CENTER", row, "LEFT", 31, 0)
			row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
			row.xp = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
			row.info = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			for _, fs in ipairs({ row.name, row.xp, row.info }) do fs:SetJustifyH("LEFT"); fs:SetWordWrap(false) end
			row:SetScript("OnClick", function(self)
				if not self.quest or self.quest == selected then return end
				selected = self.quest
				if scroll then scroll:SetVerticalScroll(0) end
				render()
			end)
			listRows[i] = row
		end
		styleText(row.name, "GameFontNormal")
		styleText(row.xp, "GameFontNormal")
		styleText(row.info, "GameFontHighlightSmall")
		local isSel = entry.quest == selected
		if isSel then chosen = entry end
		local level = questLevel(entry.quest)
		local total = entryXP(entry)
		local missing = missingCount(entry)
		row.quest = entry.quest
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", listContent, "TOPLEFT", 0, -top)
		row:SetSize(width, rowH)
		-- the number: the quests before it
		row.node:Set({ state = missing > 0 and "todo" or "done", text = tostring(#entry.plan), color = isSel and C.gold or nil })
		row.node.text:SetTextColor(HEAD[1], HEAD[2], HEAD[3])
		for n, fs in ipairs({ row.name, row.info, row.xp }) do
			fs:ClearAllPoints()
			fs:SetPoint("LEFT", row, "LEFT", TEXT, (2 - n) * 17 * textScale())
			fs:SetWidth(width - TEXT - 6)
		end
		row.xp:SetText(total > 0 and formatXP(total) or "")
		row.xp:SetTextColor(BIG[1], BIG[2], BIG[3])
		row.name:SetText(entry.name)
		if isSel then row.name:SetTextColor(1, 0.82, 0) else row.name:SetTextColor(difficultyColor(level)) end
		row.info:SetText((level and ("Level " .. level .. DOT) or "") .. "guide step " .. entry.step
			.. (missing == 0 and (DOT .. "done on the way") or missing < #entry.plan and (DOT .. missing .. " missing") or ""))
		row.info:SetTextColor(QUIET[1], QUIET[2], QUIET[3])
		row.sel:SetShown(isSel)
		local ec = isSel and C.gold or C.panelEdge
		for _, t in ipairs(row.edges) do t:SetColorTexture(ec[1], ec[2], ec[3], isSel and 0.6 or 1) end
		row.edges[1]:SetShown(isSel)
		row:Show()
		top = top + rowH
	end
	for i = #(list or {}) + 1, #listRows do listRows[i]:Hide() end
	for _, entry in ipairs(chosen and list or {}) do
		if entry ~= chosen and samePlan(entry, chosen) then twins = twins + 1 end
	end
	local both = listContent.both
	if not both then
		both = listContent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		both:SetJustifyH("LEFT")
		listContent.both = both
	end
	both:SetShown(twins > 0)
	if twins > 0 then
		styleText(both, "GameFontHighlightSmall")
		local n = #chosen.plan
		both:SetText(("|cfff2e6c8Do the same %s|r\nand you open %s."):format(n == 1 and "quest" or (n .. " quests"),
			twins == 1 and "both" or ("all " .. (twins + 1))))
		both:SetTextColor(DIM[1], DIM[2], DIM[3])
		both:ClearAllPoints()
		both:SetPoint("TOPLEFT", listContent, "TOPLEFT", 14, -(top + 8))
		both:SetWidth(width - 20)
		top = top + 16 + math.ceil(both:GetStringHeight() or 24)
	end
	listContent:SetHeight(math.max(top, 1))
	if listScroll.UpdateScrollChildRect then listScroll:UpdateScrollChildRect() end
	if listBar then listBar:SetShown((listScroll:GetVerticalScrollRange() or 0) > 0.5) end
end

-- nothing is missing: a finished trail
local clearView
local function drawClear()
	local width = content:GetWidth()
	if not clearView then
		clearView = CreateFrame("Frame", nil, content)
		clearView.row = api.trail.row(clearView)
		clearView.row:SetPoint("TOP", 0, -10)
		clearView.title = clearView:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
		clearView.text = clearView:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	end
	local v = clearView
	v:ClearAllPoints()
	v:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -math.max(((scroll:GetHeight() or 0) - 190) / 2, 10))
	v:SetSize(width, 190)
	v.row:Set({ { state = "done", size = 14 }, { state = "done", size = 14 }, { state = "done", size = 64 }, { state = "done", size = 14 },
		{ state = "done", size = 14 } }, math.min(width - 20, 300), { size = 14, nextSize = 64, thick = 3 })
	v.row.nodes[3].glow:Show()
	styleText(v.title, "GameFontNormalLarge", 1.35)
	v.title:SetTextColor(kit().C.gold[1], kit().C.gold[2], kit().C.gold[3])
	v.title:SetText("The way is clear")
	v.title:SetPoint("TOP", 0, -100)
	styleText(v.text, "GameFontHighlight")
	v.text:SetTextColor(DIM[1], DIM[2], DIM[3])
	v.text:SetWidth(math.min(width - 20, 330))
	v.text:SetText("Every quest still ahead in this guide is open to you, or the guide does the quests before it first.")
	v.text:SetPoint("TOP", v.title, "BOTTOM", 0, -8)
	v:Show()
	y = -(math.max(((scroll:GetHeight() or 0) - 190) / 2, 10) + 190)
end

-- the chosen quest's page: what it is worth, then the trail
local function drawPage(entry)
	local total, _, own = entryXP(entry)
	local level = questLevel(entry.quest)
	local missing = missingCount(entry)
	local parts = doneParts(entry)
	-- the headline number, at the right
	local big, bigLabel = content.big, content.bigLabel
	styleText(big, "GameFontNormalLarge", 2)
	styleText(bigLabel, "GameFontHighlightSmall")
	big:SetText(total > 0 and (formatXP(total):gsub(" XP$", "")) or "")
	bigLabel:SetText(total > 0 and "XP still to earn" or "")
	local room = total > 0 and math.max(math.ceil(big:GetStringWidth() or 0), math.ceil(bigLabel:GetStringWidth() or 0)) + 20 or 0
	local n = #entry.plan
	addLine("kicker", (n == 1 and "1 quest to go" or (n .. " quests to go")) .. (#parts > 0 and (", " .. #parts .. " done") or ""),
		8, nil, nil, nil, 0, nil, room)
	addLine("quest", entry.name, 8, nil, nil, nil, 2, nil, room)
	y = math.min(y, -math.ceil((big:GetStringHeight() or 0) + (bigLabel:GetStringHeight() or 0)) - 4)
	-- where the guide wants it, and what is missing before it
	local text = ("The guide picks this quest up in step %d."):format(entry.step)
	local names, seenName = {}, {}
	for _, pre in ipairs(entry.plan) do
		local by = entry.doneBy and entry.doneBy[pre.quest]
		if by and not seenName[by.guide] then seenName[by.guide] = true; names[#names + 1] = by.guide end
	end
	if missing > 0 then
		text = text .. (" %d %s before it %s not done, and %s does not do %s."):format(missing,
			missing == 1 and "quest" or "quests", missing == 1 and "is" or "are",
			entry.doneBy and "no guide before it" or "this guide", missing == 1 and "it" or "them")
	end
	if #names > 0 then
		text = text .. " |cffffd100" .. table.concat(names, "|r, |cffffd100") .. "|r " .. (#names == 1 and "does" or "do")
			.. (missing > 0 and " the others" or " the quests before it") .. " on the way."
	elseif missing == 0 then
		text = text .. " The guide does the quests before it first."
	end
	addLine("body", text, 8, nil, nil, nil, 4)
	y = y - 10
	content.rule:SetPoint("TOPLEFT", 0, y)
	content.rule:SetPoint("TOPRIGHT", 0, y)
	content.rule:Show()
	y = y - 8

	lastNodeY = nil
	-- the last three done parts; the ones before them as one stop
	local from = #parts > 4 and #parts - 2 or 1
	if from > 1 then addStop("done", { title = (from - 1) .. " quests before these", right = "Done" }) end
	for i = from, #parts do addStop("done", { title = api.prereqQuestName(parts[i]), right = "Done" }) end
	for i, pre in ipairs(entry.plan) do
		local task, kind = taskOf(pre)
		local pXP = api.questRewardTotals and (api.questRewardTotals({ pre.quest })) or 0
		local facts = {}
		local part = "part " .. (#parts + i)
		if i > 1 then facts[1] = "Part " .. (#parts + i) end
		if task then facts[#facts + 1] = pre.name end
		local pLevel = questLevel(pre.quest)
		if pLevel then facts[#facts + 1] = "Level " .. pLevel end
		if pre.inLog and i > 1 then facts[#facts + 1] = "in your quest log" end
		if entry.covered[pre.quest] then facts[#facts + 1] = "the guide does it at step " .. entry.covered[pre.quest] end
		local by = entry.doneBy and entry.doneBy[pre.quest]
		if by then facts[#facts + 1] = ("done in %s, step %d"):format(by.guide, by.step) end
		if pre.alternatives then
			facts[#facts + 1] = pre.alternatives == 1 and "or 1 other quest" or ("or one of " .. pre.alternatives .. " other quests")
		end
		local o = { title = task or pre.name, name = pre.name, info = table.concat(facts, DOT), right = pXP > 0 and formatXP(pXP) or "",
			icon = STOP_ICONS[kind] or STOP_ICONS.turnin, quest = pre.quest, place = placeOf(pre) }
		if i == 1 then
			o.kicker = "Next stop" .. DOT .. part .. (pre.inLog and (DOT .. "in your quest log") or "")
			if kind == "turnin" then o.icon = "Icons\\Letter" end
			addNextStop(o, pre.steps)
		else
			addStop("todo", o)
			if opened[pre.quest] then
				for _, step in ipairs(pre.steps) do
					addLine("step", step.text, TEXT_X, step.map, step.x, step.y, nil, STEP_ICONS[step.kind], 12)
				end
				y = y - 4
			end
		end
	end
	addStop("goal", { title = entry.name, right = own > 0 and formatXP(own) or "",
		info = ("Part %d, the guide's quest"):format(#parts + n + 1) .. (level and (DOT .. "Level " .. level) or "") .. DOT .. "guide step " .. entry.step })
end

-- fresh: build the list again (otherwise the cached one for the same guide and step is drawn)
function render(fresh)
	if not frame then return end
	for index = 1, used do pool[index]:Hide() end
	used = 0
	for index = 1, stopsUsed do stops[index]:Hide(); stops[index].line:Hide() end
	stopsUsed = 0
	for index = 1, iconsUsed do iconPool[index]:Hide() end
	iconsUsed = 0
	if clearView then clearView:Hide() end
	content.rule:Hide()
	content.big:SetText("")
	content.bigLabel:SetText("")
	waitingItems = false
	y = 0
	content:SetWidth(math.max(scroll:GetWidth() - 4, 100))
	if fresh then getRoutes(true); wipe(neighbours) end
	local list, reason, guide, progress = cachedCollect(fresh)
	-- < > : the guide before / after this one in its Dungeon / Open World list
	if prevGuideButton then
		local known = neighboursOf(shownGuide())
		for b, on in pairs({ [prevGuideButton] = known.prev, [nextGuideButton] = known.nxt }) do
			b:SetEnabled(on)
			b:SetAlpha(on and 1 or 0.35)
		end
		guideMenuButton:SetEnabled(known.menu)
	end
	local later = viewGuide ~= nil and isLater(viewGuide)
	if frame.listPanel then frame.listPanel:SetWidth(listWidth()) end
	if not list then
		subtitle:SetText("")
		listLabel:SetText("")
		drawRewards({}, "")
		drawList(nil)
		addLine("note", reason, 8, nil, nil, nil, 8)
	else
		local addon = rxp()
		local current = not viewGuide or sameGuide(viewGuide, addon and addon.currentGuide)
		later = not current and later
		subtitle:SetText(guide .. (current and "  |cff9a9285(current guide)|r"
			or later and "  |cff9a9285(later guide, higher level)|r" or "  |cff9a9285(previous guide)|r"))
		-- R106-96: the chosen quest (kept while it is in the list), else the first
		local entry
		for _, e in ipairs(list) do if e.quest == selected then entry = e end end
		if not entry then entry = list[1]; selected = entry and entry.quest or nil end
		listLabel:SetText(#list == 0 and "No quests you cannot pick up"
			or ("|cfff2e6c8%d %s|r you cannot pick up"):format(#list, #list == 1 and "quest" or "quests"))
		-- what skipping the chain costs: this quest and every prerequisite in its plan
		local items, money = {}, ""
		if entry then
			local ids = { entry.quest }
			for _, pre in ipairs(entry.plan) do ids[#ids + 1] = pre.quest end
			local vendorMoney
			items, vendorMoney = rewardItemsOf(ids)
			if api.questRewardTotals and api.formatRewardTotals then
				local _, own = api.questRewardTotals(ids)
				money = api.formatRewardTotals(0, own + vendorMoney, true) -- a space before each coin icon
			end
		end
		drawRewards(items, money)
		drawList(list)
		if entry then drawPage(entry) else drawClear() end
	end
	content:SetHeight(math.max(-y + 8, 1))
	if subtitle.fitWidth then subtitle.fitWidth() end
	-- a later guide (higher level) is slightly greyed out, still readable and clickable
	content:SetAlpha(later and LATER_ALPHA or 1)
	listContent:SetAlpha(later and LATER_ALPHA or 1)
	frame.rewardBox:SetAlpha(later and LATER_ALPHA or 1)
	-- no scrollbar when everything fits (the template re-checks its range a frame later)
	if scroll.UpdateScrollChildRect then scroll:UpdateScrollChildRect() end
	if scrollbar then
		scrollbar:SetShown((scroll:GetVerticalScrollRange() or 0) > 0.5)
		C_Timer.After(0, function()
			if scrollbar and scroll then scrollbar:SetShown((scroll:GetVerticalScrollRange() or 0) > 0.5) end
		end)
	end
end

---------------------------------------------------------------------------------------------------------------------
-- Window (the /qt shell: dark body, bronze edge, title bar, panel, red buttons)
---------------------------------------------------------------------------------------------------------------------
local function build()
	local k = kit()
	local C = k.C
	local f = k.create("Frame", "ForeverTrackerPlusPrereqs", UIParent)
	frame = f
	f:SetSize(WIDTH, HEIGHT)
	f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:SetMovable(true)
	f:SetResizable(true)
	if f.SetResizeBounds then f:SetResizeBounds(MIN_W, MIN_H, MAX_W, MAX_H)
	elseif f.SetMinResize then f:SetMinResize(MIN_W, MIN_H) end
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	tinsert(UISpecialFrames, "ForeverTrackerPlusPrereqs")

	local body = k.solid(f, "BACKGROUND", C.window, 0.98, -7)
	body:SetAllPoints()
	k.border(f, C.edge, 2, "BORDER")
	local inner = CreateFrame("Frame", nil, f)
	inner:SetPoint("TOPLEFT", 2, -2)
	inner:SetPoint("BOTTOMRIGHT", -2, 2)
	k.border(inner, { 0, 0, 0 }, 1, "BORDER")

	local bar = CreateFrame("Frame", nil, f)
	bar:SetPoint("TOPLEFT", 2, -2)
	bar:SetPoint("TOPRIGHT", -2, -2)
	bar:SetHeight(BAR_H)
	local barBg = bar:CreateTexture(nil, "BACKGROUND")
	barBg:SetAllPoints()
	k.gradient(barBg, C.titleTop, C.titleBottom)
	local barLine = k.solid(bar, "BORDER", C.titleLine)
	barLine:SetPoint("BOTTOMLEFT")
	barLine:SetPoint("BOTTOMRIGHT")
	barLine:SetHeight(1)
	local title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	local book = bar:CreateTexture(nil, "ARTWORK")
	book:SetTexture(TEX .. "Book")
	book:SetSize(26, 26)
	book:SetPoint("LEFT", PAD - 2, 0)
	title:SetPoint("LEFT", book, "RIGHT", 8, 0)
	title:SetText("Prerequisite Journal")
	title:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
	staticTexts[#staticTexts + 1] = { title, "GameFontNormalLarge" }
	local close = k.create("Button", nil, f, "UIPanelCloseButton")
	close:SetSize(28, 28)
	close:SetPoint("TOPRIGHT", -5, -8)
	close:SetFrameLevel(bar:GetFrameLevel() + 5)
	close:HookScript("OnClick", function() f:Hide() end)

	-- the journal's own opacity (10-100 %), at the left of the bottom row; only this window
	do
		local MIN_ALPHA = 0.1
		local function journalAlpha()
			local v = tonumber(ns.db and ns.db.journalAlpha) or 1
			return math.min(math.max(v, MIN_ALPHA), 1)
		end
		local holder = CreateFrame("Frame", nil, f)
		holder:SetPoint("BOTTOMLEFT", PAD, 13)
		holder:SetHeight(20)
		holder:SetFrameLevel(bar:GetFrameLevel() + 4)
		local label = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		label:SetTextColor(C.subLabel[1], C.subLabel[2], C.subLabel[3])
		label:SetText("Opacity")
		label:SetPoint("LEFT", holder, "LEFT", 0, 0)
		staticTexts[#staticTexts + 1] = { label, "GameFontHighlightSmall" }
		local slider = CreateFrame("Slider", nil, holder)
		slider:SetOrientation("HORIZONTAL")
		slider:SetMinMaxValues(MIN_ALPHA * 100, 100)
		slider:SetValueStep(5)
		if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
		slider:SetSize(90, 18)
		local trackBg = slider:CreateTexture(nil, "BACKGROUND")
		trackBg:SetPoint("LEFT"); trackBg:SetPoint("RIGHT"); trackBg:SetHeight(6)
		trackBg:SetColorTexture(C.trackEdge[1], C.trackEdge[2], C.trackEdge[3], 1)
		local track = slider:CreateTexture(nil, "BORDER")
		track:SetPoint("LEFT", 1, 0); track:SetPoint("RIGHT", -1, 0); track:SetHeight(4)
		track:SetColorTexture(C.track[1], C.track[2], C.track[3], 1)
		local thumb = slider:CreateTexture(nil, "OVERLAY")
		thumb:SetSize(11, 11)
		thumb:SetColorTexture(C.thumb[1], C.thumb[2], C.thumb[3], 1)
		if thumb.SetRotation then pcall(thumb.SetRotation, thumb, math.rad(45)) end
		slider:SetThumbTexture(thumb)
		local value = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		value:SetTextColor(C.value[1], C.value[2], C.value[3])
		value:SetJustifyH("LEFT")
		staticTexts[#staticTexts + 1] = { value, "GameFontHighlightSmall" }
		local function arrange()
			local labelW = math.ceil(label:GetStringWidth() or 40)
			slider:ClearAllPoints()
			slider:SetPoint("LEFT", holder, "LEFT", labelW + 6, 0)
			value:ClearAllPoints()
			value:SetPoint("LEFT", slider, "RIGHT", 6, 0)
			value:SetWidth(math.ceil(36 * textScale()))
			holder:SetWidth(labelW + 6 + slider:GetWidth() + 6 + value:GetWidth())
		end
		local loading = false
		slider:SetScript("OnValueChanged", function(_, v)
			v = math.floor(v / 5 + 0.5) * 5
			value:SetText(v .. "%")
			f:SetAlpha(v / 100)
			if not loading and ns.db then ns.db.journalAlpha = v / 100 end
		end)
		slider:EnableMouseWheel(true)
		slider:SetScript("OnMouseWheel", function(self, delta) self:SetValue(self:GetValue() + delta * 5) end)
		loading = true
		slider:SetValue(math.floor(journalAlpha() * 100 / 5 + 0.5) * 5)
		loading = false
		f:SetAlpha(journalAlpha())
		f.arrangeOpacity, f.opacityHolder = arrange, holder
		arrange()
	end

	-- in the title bar, at the right: < [the shown guide] >. The middle one opens the list of guides
	local function control(w)
		local b = CreateFrame("Button", nil, bar)
		b:SetSize(w, 26)
		if k.controlBg then k.controlBg(b) end
		return b
	end
	local function guideArrow(delta, tip)
		local b = control(26)
		if k.arrow then k.arrow(b, delta < 0, 14):SetPoint("CENTER") end
		b:SetScript("OnClick", function() stepGuide(delta) end)
		b:SetScript("OnEnter", function(self)
			self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(tip, 1, 0.82, 0)
			GameTooltip:AddLine("Shows that guide's missing prerequisites here; your RestedXP guide stays as it is.", 1, 1, 1, true)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", hideTip)
		return b
	end
	prevGuideButton = guideArrow(-1, "Previous guide")
	nextGuideButton = guideArrow(1, "Next guide")
	guideMenuButton = control(240)
	subtitle = guideMenuButton:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	subtitle:SetTextColor(C.headText[1], C.headText[2], C.headText[3])
	subtitle:SetPoint("LEFT", 10, 0)
	subtitle:SetJustifyH("LEFT")
	subtitle:SetWordWrap(false)
	staticTexts[#staticTexts + 1] = { subtitle, "GameFontHighlight" }
	if k.arrow then
		local down = k.arrow(guideMenuButton, false, 14)
		down:SetPoint("RIGHT", -8, 0)
		if down.SetRotation then down:SetRotation(-math.pi / 2) end
	end

	-- "Guides": a list of the group's guides (RestedXP's guide menu order) to pick the one shown
	local MENU_ROWS, ROW_H = 14, 20
	guideMenu = CreateFrame("Frame", nil, UIParent)
	guideMenu:SetFrameStrata("FULLSCREEN_DIALOG")
	guideMenu:SetClampedToScreen(true)
	guideMenu:EnableMouse(true)
	guideMenu:Hide()
	local menuBg = k.solid(guideMenu, "BACKGROUND", C.list, 0.97)
	menuBg:SetAllPoints()
	k.border(guideMenu, C.ctrlEdge)
	local menuScroll = CreateFrame("ScrollFrame", nil, guideMenu)
	menuScroll:SetPoint("TOPLEFT", 1, -2)
	menuScroll:SetPoint("BOTTOMRIGHT", -1, 2)
	local menuChild = CreateFrame("Frame", nil, menuScroll)
	menuChild:SetSize(1, 1)
	menuScroll:SetScrollChild(menuChild)
	-- a thin scrollbar on the right, shown when the list is longer than the box: drag its thumb, or use the wheel
	local BAR_W = 6
	local menuBar = CreateFrame("Frame", nil, guideMenu)
	-- (Forever look, ScrollSkin.lua; inset so its arrows fit above and below)
	menuBar:SetPoint("TOPRIGHT", -2, -10)
	menuBar:SetPoint("BOTTOMRIGHT", -2, 10)
	menuBar:SetWidth(BAR_W)
	menuBar:SetFrameLevel(menuScroll:GetFrameLevel() + 5)
	local menuThumb = CreateFrame("Frame", nil, menuBar)
	menuThumb:SetWidth(BAR_W)
	menuThumb:EnableMouse(true)
	local function contentHeight() return menuChild:GetHeight() or 0 end
	local function viewHeight() return menuScroll:GetHeight() or 0 end
	local scrollTo
	root.scrollSkin.bar(menuBar, menuThumb, function(dir)
		scrollTo((menuScroll:GetVerticalScroll() or 0) + dir * ROW_H * 3)
	end)
	local function updateMenuBar()
		local childH, viewH = contentHeight(), viewHeight()
		local range = math.max(childH - viewH, 0)
		if range <= 0.5 or viewH <= 0 then menuBar:Hide() return end
		menuBar:Show()
		local trackH = menuBar:GetHeight() or viewH
		local thumbH = math.max(16, trackH * viewH / childH)
		menuThumb:SetHeight(thumbH)
		menuThumb:ClearAllPoints()
		menuThumb:SetPoint("TOP", menuBar, "TOP", 0, -((menuScroll:GetVerticalScroll() or 0) / range) * (trackH - thumbH))
	end
	function scrollTo(value)
		local range = math.max(contentHeight() - viewHeight(), 0)
		menuScroll:SetVerticalScroll(math.min(math.max(value, 0), range))
		updateMenuBar()
	end
	menuThumb:SetScript("OnMouseDown", function(self, button)
		if button ~= "LeftButton" then return end
		local scale = self:GetEffectiveScale()
		local startY, startScroll = select(2, GetCursorPosition()) / scale, menuScroll:GetVerticalScroll() or 0
		self:SetScript("OnUpdate", function()
			if not IsMouseButtonDown("LeftButton") then self:SetScript("OnUpdate", nil) return end
			local trackH, thumbH = menuBar:GetHeight() or 1, self:GetHeight() or 1
			local range = math.max(contentHeight() - viewHeight(), 0)
			local moved = startY - select(2, GetCursorPosition()) / scale
			scrollTo(startScroll + moved * range / math.max(trackH - thumbH, 1))
		end)
	end)
	menuThumb:SetScript("OnMouseUp", function(self) self:SetScript("OnUpdate", nil) end)
	menuThumb:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
	guideMenu:EnableMouseWheel(true)
	guideMenu:SetScript("OnMouseWheel", function(_, delta)
		scrollTo((menuScroll:GetVerticalScroll() or 0) - delta * ROW_H * 3)
	end)
	local menuRows = {}
	guideMenu.open = function()
		local shown = shownGuide()
		local addon = rxp()
		local current = addon and addon.currentGuide
		-- only the list your current guide is in (Open World Guide or Dungeon Guide), under its heading; the shown
		-- guide's list when your current guide is in neither, and both only when neither guide is in one
		local list = {}
		local currentRoute, currentAt = routeOf(current)
		local only = currentRoute or routeOf(shown)
		for _, route in ipairs(getRoutes()) do
			if #route.list > 0 and (not only or route == only) then
				list[#list + 1] = { header = route.label }
				local hidePrevious = ns.db and ns.db.journalHidePrevious
				for i, entry in ipairs(route.list) do
					-- how far past your current guide: 1-2 yellow, 3-4 orange, 5+ red
					local ahead = route == currentRoute and i - currentAt or 0
					-- the switch left of <: guides before your current one hidden
					if not (hidePrevious and route == currentRoute and ahead < 0) then
						list[#list + 1] = { group = entry.group, name = entry.name, label = entry.label, ahead = ahead }
					end
				end
			end
		end
		local shownId = shown and routeKey(shown.group, shown.name)
		local currentId = current and routeKey(current.group, current.name)
		local rowH = math.floor(ROW_H * textScale() + 0.5)
		local width = math.max(guideMenuButton:GetWidth(), 260)
		local top, at = 0, nil
		for i, entry in ipairs(list) do
			local row = menuRows[i]
			if not row then
				row = CreateFrame("Button", nil, menuChild)
				row.sel = row:CreateTexture(nil, "BACKGROUND")
				row.sel:SetAllPoints()
				row.sel:SetColorTexture(1, 0.82, 0, 0.16)
				row.hl = row:CreateTexture(nil, "HIGHLIGHT")
				row.hl:SetAllPoints()
				row.hl:SetColorTexture(1, 0.9, 0.6, 0.1)
				row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
				row.text:SetPoint("LEFT", 10, 0)
				row.text:SetPoint("RIGHT", -10, 0)
				row.text:SetJustifyH("LEFT")
				row.text:SetWordWrap(false)
				menuRows[i] = row
			end
			if entry.header then
				styleText(row.text, "GameFontNormal")
				row.text:SetText(entry.header)
				row.text:SetTextColor(1, 0.82, 0)
				row.text:SetPoint("LEFT", 6, 0)
				row.sel:Hide()
				row.hl:Hide()
				row:SetScript("OnClick", nil)
				row:EnableMouse(false)
				row:ClearAllPoints()
				row:SetPoint("TOPLEFT", menuChild, "TOPLEFT", 0, -top)
				row:SetSize(width - 2, rowH)
				row:Show()
				top = top + rowH
			else
			row:EnableMouse(true)
			row.hl:Show()
			row.text:SetPoint("LEFT", 16, 0)
			styleText(row.text, "GameFontHighlight")
			local id = routeKey(entry.group, entry.name)
			local isShown = id == shownId
			local isCurrent = id == currentId
			local ahead = entry.ahead or 0
			-- the guide's display name, as RestedXP's own menu shows it (some guides have an internal name such as
			-- "41-400_41-41 Swamp of Sorrows" for "41-41 Swamp of Sorrows")
			row.text:SetText(tostring(entry.label or entry.name) .. (isCurrent and "  |cff9a9285(current)|r" or ""))
			local tc = ahead >= 5 and { 1, 0.3, 0.25 } or ahead >= 3 and { 1, 0.55, 0.15 } or ahead >= 1 and { 1, 0.88, 0.2 }
				or isShown and { 1, 1, 1 } or C.listText
			row.text:SetTextColor(tc[1], tc[2], tc[3])
			row.sel:SetShown(isShown and true or false)
			row:SetScript("OnClick", function()
				guideMenu:Hide()
				if not chooseGuide(entry.group, entry.name) then say("that guide could not be read.") end
			end)
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", menuChild, "TOPLEFT", 0, -top)
			row:SetSize(width - 2, rowH)
			row:Show()
			if isShown then at = top end
			top = top + rowH
			end
		end
		for i = #list + 1, #menuRows do menuRows[i]:Hide() end
		if #list == 0 then return end
		local height = math.min(top, MENU_ROWS * rowH) + 4
		menuChild:SetSize(width, top)
		guideMenu:SetSize(width, height)
		guideMenu:ClearAllPoints()
		guideMenu:SetPoint("TOPRIGHT", guideMenuButton, "BOTTOMRIGHT", 0, -2)
		guideMenu:Show()
		if menuScroll.UpdateScrollChildRect then menuScroll:UpdateScrollChildRect() end
		-- open on the guide shown now
		local range = math.max(top - (height - 4), 0)
		menuScroll:SetVerticalScroll(at and math.min(math.max(at - (height - 4) / 2, 0), range) or 0)
		updateMenuBar()
		C_Timer.After(0, updateMenuBar) -- once the box has its new size
	end
	guideMenuButton:SetScript("OnClick", function()
		if guideMenu:IsShown() then guideMenu:Hide() else guideMenu.open() end
	end)
	nextGuideButton:SetPoint("RIGHT", close, "LEFT", -6, 0)
	guideMenuButton:SetPoint("RIGHT", nextGuideButton, "LEFT", -4, 0)
	prevGuideButton:SetPoint("RIGHT", guideMenuButton, "LEFT", -4, 0)
	-- in the bottom row: show or hide the guides before your current one in the list of guides
	local previousSwitch
	if k.makeSwitch then
		previousSwitch = k.makeSwitch(f, 16, function() return not (ns.db and ns.db.journalHidePrevious) end, function(on)
			if ns.db then ns.db.journalHidePrevious = not on end
			if guideMenu:IsShown() then guideMenu.open() end
		end)
		previousSwitch:SetPoint("LEFT", f.opacityHolder, "RIGHT", 14, 0)
		local label = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		label:SetPoint("LEFT", previousSwitch, "RIGHT", 6, 0)
		label:SetTextColor(C.label[1], C.label[2], C.label[3])
		label:SetText("Earlier guides")
		staticTexts[#staticTexts + 1] = { label, "GameFontHighlightSmall" }
		previousSwitch:HookScript("OnEnter", function(self)
			self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:SetText("Earlier guides", 1, 0.82, 0)
			GameTooltip:AddLine("On: the list of guides shows the guides before your current one too. Off: only your current guide and those after it.", 1, 1, 1, true)
			GameTooltip:Show()
		end)
		previousSwitch:HookScript("OnLeave", function(self) if GameTooltip:GetOwner() == self then GameTooltip:Hide() end end)
	end
	f:HookScript("OnHide", function() guideMenu:Hide() end)
	-- the button is as wide as the guide's name, up to the room beside the title (cut with "..." when it is longer)
	subtitle.fitWidth = function()
		subtitle:SetWidth(0)
		local most = f:GetWidth() - 2 * PAD - 26 - 8 - math.ceil(title:GetStringWidth() or 150) - 16 - 28 - 2 * 30 - 12
		local w = math.max(math.min(math.ceil(subtitle:GetStringWidth() or 0) + 44, most, 380), 120)
		guideMenuButton:SetWidth(w)
		subtitle:SetWidth(w - 36)
	end

	-- R106-96: left, the quests you cannot pick up (a row each); right, the chosen quest's page
	local listPanel = CreateFrame("Frame", nil, f)
	listPanel:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -(BAR_H + 3))
	listPanel:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 4, FOOT_H)
	k.solid(listPanel, "BACKGROUND", C.panel):SetAllPoints()
	local divider = k.solid(listPanel, "BORDER", C.panelEdge)
	divider:SetPoint("TOPRIGHT")
	divider:SetPoint("BOTTOMRIGHT")
	divider:SetWidth(1)
	local footLine = k.solid(f, "BORDER", C.panelEdge)
	footLine:SetPoint("BOTTOMLEFT", 4, FOOT_H)
	footLine:SetPoint("BOTTOMRIGHT", -4, FOOT_H)
	footLine:SetHeight(1)
	listPanel:SetWidth(listWidth())
	f.listPanel = listPanel
	listLabel = listPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	listLabel:SetPoint("TOPLEFT", listPanel, "TOPLEFT", 14, -10)
	listLabel:SetPoint("RIGHT", listPanel, "RIGHT", -4, 0)
	listLabel:SetWordWrap(false)
	listLabel:SetJustifyH("LEFT")
	listLabel:SetTextColor(C.label[1], C.label[2], C.label[3])
	staticTexts[#staticTexts + 1] = { listLabel, "GameFontHighlight" }
	-- under the list: what the chain gives
	local box = CreateFrame("Frame", nil, listPanel)
	box:SetPoint("BOTTOMLEFT")
	box:SetPoint("BOTTOMRIGHT", -1, 0)
	box:SetHeight(1)
	local boxLine = k.solid(box, "BORDER", C.panelEdge)
	boxLine:SetPoint("TOPLEFT", 14, 0)
	boxLine:SetPoint("TOPRIGHT", -14, 0)
	boxLine:SetHeight(1)
	box.title = box:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	box.title:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
	box.title:SetText("Rewards of the chain")
	box.note = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	box.note:SetTextColor(C.label[1], C.label[2], C.label[3])
	box.note:SetJustifyH("LEFT")
	f.rewardBox = box
	local listNative
	listScroll, listNative = k.create("ScrollFrame", "ForeverTrackerPlusPrereqsList", listPanel, "UIPanelScrollFrameTemplate")
	if listNative then
		listBar = listScroll.ScrollBar or _G.ForeverTrackerPlusPrereqsListScrollBar
		listScroll.scrollBarHideable = true
		if listBar then root.scrollSkin.native(listBar) end
	end
	listScroll:SetPoint("TOPLEFT", listPanel, "TOPLEFT", 0, -34)
	listScroll:SetPoint("BOTTOMRIGHT", box, "TOPRIGHT", -16, 4)
	listScroll:EnableMouseWheel(true)
	listScroll:SetScript("OnMouseWheel", function(self, delta)
		local range = self:GetVerticalScrollRange()
		self:SetVerticalScroll(math.min(math.max(self:GetVerticalScroll() - delta * 48, 0), range))
	end)
	listContent = CreateFrame("Frame", nil, listScroll)
	listContent:SetSize(listWidth() - 20, 1)
	listScroll:SetScrollChild(listContent)

	local panel = CreateFrame("Frame", nil, f)
	panel:SetPoint("TOPLEFT", listPanel, "TOPRIGHT", 0, 0)
	panel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -4, FOOT_H)

	local native
	scroll, native = k.create("ScrollFrame", "ForeverTrackerPlusPrereqsScroll", panel, "UIPanelScrollFrameTemplate")
	if native then
		scrollbar = scroll.ScrollBar or _G.ForeverTrackerPlusPrereqsScrollScrollBar
		scroll.scrollBarHideable = true -- the template hides its bar itself when the range is zero
		if scrollbar and scrollbar.HookScript then
			scrollbar:HookScript("OnShow", function(self)
				if (scroll:GetVerticalScrollRange() or 0) <= 0.5 then self:Hide() end
			end)
		end
		root.scrollSkin.native(scrollbar) -- Forever look (ScrollSkin.lua)
	end
	scroll:SetPoint("TOPLEFT", 12, -12)
	scroll:SetPoint("BOTTOMRIGHT", -30, 12)
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(self, delta)
		local range = self:GetVerticalScrollRange()
		self:SetVerticalScroll(math.min(math.max(self:GetVerticalScroll() - delta * 48, 0), range))
	end)
	content = CreateFrame("Frame", nil, scroll)
	content:SetSize(WIDTH - 2 * PAD - 46, 1)
	scroll:SetScrollChild(content)
	content.big = content:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	content.big:SetPoint("TOPRIGHT", -8, 0)
	content.big:SetTextColor(BIG[1], BIG[2], BIG[3])
	content.bigLabel = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	content.bigLabel:SetPoint("TOPRIGHT", content.big, "BOTTOMRIGHT", 0, -2)
	content.bigLabel:SetTextColor(C.label[1], C.label[2], C.label[3])
	content.rule = k.solid(content, "BORDER", C.inner)
	content.rule:SetHeight(1)

	local closeButton = k.makeButton(f, "Close", 96, function() f:Hide() end)
	closeButton:SetPoint("BOTTOMRIGHT", -PAD - 8, 11)
	local refresh = k.makeButton(f, "Refresh", 96, function() render(true) end)
	refresh:SetPoint("RIGHT", closeButton, "LEFT", -8, 0)
	f.buttons = { closeButton, refresh }

	local grip = CreateFrame("Button", nil, f)
	grip:SetSize(16, 16)
	grip:SetPoint("BOTTOMRIGHT", -3, 3)
	grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
	grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
	-- follows the cursor while the button is held, top-left corner pinned (the game's StartSizing snaps about in
	-- Forever; see the settings window); the list is drawn again when the button is let go
	local sizing
	local function cursor()
		local scale = f:GetEffectiveScale()
		local x, y = GetCursorPosition()
		return x / scale, y / scale
	end
	local function stopSizing()
		if not sizing then return end
		sizing = nil
		grip:SetScript("OnUpdate", nil)
		grip:SetButtonState("NORMAL")
		render()
	end
	grip:SetScript("OnMouseDown", function(self, button)
		if button ~= "LeftButton" then return end
		local left, top = f:GetLeft(), f:GetTop()
		if not (left and top) then return end
		local k = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left * k, top * k)
		local cx, cy = cursor()
		sizing = { x = cx, y = cy, w = f:GetWidth(), h = f:GetHeight() }
		self:SetButtonState("PUSHED", true)
		self:SetScript("OnUpdate", function()
			if not IsMouseButtonDown("LeftButton") then stopSizing() return end
			local x, y = cursor()
			local w = math.min(math.max(sizing.w + (x - sizing.x), MIN_W), MAX_W)
			local h = math.min(math.max(sizing.h - (y - sizing.y), MIN_H), MAX_H)
			if math.abs(w - f:GetWidth()) >= 1 or math.abs(h - f:GetHeight()) >= 1 then
				f:SetSize(math.floor(w + 0.5), math.floor(h + 0.5))
			end
		end)
	end)
	grip:SetScript("OnMouseUp", stopSizing)
	grip:SetScript("OnHide", stopSizing)
	-- each opening starts at your current guide
	-- events only while open: item data arriving (vendor values, names) redraws it; a quest accepted or turned in builds
	-- the list again
	local EVENTS = { "GET_ITEM_INFO_RECEIVED", "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED" }
	f:SetScript("OnShow", function()
		viewGuide = nil
		selected = nil
		wipe(opened)
		wipe(history)
		for _, e in ipairs(EVENTS) do pcall(f.RegisterEvent, f, e) end
		applyStaticFonts()
		render(true)
	end)
	-- HookScript, not SetScript: SetScript would drop the earlier OnHide hook that closes the Guides dropdown (it
	-- stayed open after the journal closed)
	f:HookScript("OnHide", function() for _, e in ipairs(EVENTS) do pcall(f.UnregisterEvent, f, e) end end)
	f:SetScript("OnEvent", ftpTimed("Tracker/Prereqs", function(_, event)
		if event == "GET_ITEM_INFO_RECEIVED" then
			if waitingItems then api.refreshPrereqs() end
		else
			cached = nil
			api.refreshPrereqs()
		end
	end))
	f:Hide()
end

function applyStaticFonts()
	for _, entry in ipairs(staticTexts) do styleText(entry[1], entry[2]) end
	if frame and frame.arrangeOpacity then frame.arrangeOpacity() end
	for _, button in ipairs(frame and frame.buttons or {}) do
		local fs = button.GetFontString and button:GetFontString()
		if fs then styleText(fs, "GameFontNormal") end
		local textW = fs and fs:GetStringWidth() or 0
		button:SetSize(math.max(96, math.ceil(textW + 28)), math.floor(24 * textScale() + 0.5))
	end
end

-- Questie's reward list became ready, or item data arrived: draw again (at most every half second)
local redrawQueued = false
function api.refreshPrereqs()
	if not (frame and frame:IsShown()) or redrawQueued then return end
	redrawQueued = true
	C_Timer.After(0.5, function() redrawQueued = false; if frame and frame:IsShown() then render() end end)
end

-- /qt Text size or font changed (Config.lua applyFonts)
function api.refreshPrereqsFonts()
	if not frame then return end
	applyStaticFonts()
	if frame:IsShown() then render() end
end

-- Ctrl+right-click on the RXP Tracker (Core.lua): open, or close when open
function api.togglePrereqs()
	if not (api.themeKit and api.trail) then return end
	if not frame then build() end
	if frame:IsShown() then frame:Hide() else frame:Show() end
end
