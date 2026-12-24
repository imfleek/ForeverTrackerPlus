-- 3.3.2 (user, image: the world marker said "Waypoint" on the way to a RestedXP step: "give a little summary of what
-- it's bringing you to do"): ns.waypointSummary() gives the marker two short texts for the step the map waypoint leads
-- to ("Kill Samuel", "Samuel's Remains: 0/1"), or nil when the waypoint is not RestedXP's (your own pin keeps
-- "Waypoint"). Read only: nothing of RestedXP's or Shortest Path's is changed.
local _, root = ...; local ns = root.objectives
if not ns.rxp then return end
local RXP = ns.rxp

local NEAR = 30 -- yards: the waypoint is on the step's place (other addons round the place, or move the pin a little)
local LINE, MOST = 36, 72 -- letters in one line of the title, and in all of it (two lines)
local SHORT_FORMS = { Mr = true, Mrs = true, Ms = true, Dr = true, St = true, Lt = true, Sgt = true, Capt = true }

-- no colours, icons, links or NPC IDs
local function plain(text)
	if type(text) ~= "string" or ns.isSecret(text) then return "" end
	text = text:gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("|H.-|h(.-)|h", "%1"):gsub("|cRXP_[%u_]-_", "")
		:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("RXP_%u+_", ""):gsub("::%d+", "")
	return text
end
local function trim(text) return (text:gsub("%s+", " "):gsub("^[%s%-]+", ""):gsub("%s+$", "")) end

-- the first sentence, without its full stop ("Mr. Smith" does not end one)
local function sentence(text)
	local from = 1
	while true do
		local at = text:find("%.%s", from)
		if not at then break end
		if not SHORT_FORMS[text:sub(1, at - 1):match("(%a+)$") or ""] then return text:sub(1, at - 1) end
		from = at + 1
	end
	return (text:gsub("([^%.])%.$", "%1"))
end

-- a long title on two lines, broken at a space; what is longer still ends at a word, with "..."
local function fit(text)
	if #text <= LINE then return text end
	if #text > MOST then
		local cut = text:sub(1, MOST - 3):match("^(.*)%s")
		if cut then text = cut:gsub("[%s,;:]+$", "") .. "..." end
	end
	local half, best = #text / 2, nil
	for at in text:gmatch("() ") do
		if not best or math.abs(at - half) < math.abs(best - half) then best = at end
	end
	return best and (text:sub(1, best - 1) .. "\n" .. text:sub(best + 1)) or text
end

-- a line's own parts: RestedXP puts an instruction and its counts in one text, one under the other
local function partsOf(text)
	local parts = {}
	for part in plain(text):gmatch("[^\r\n]+") do
		part = trim(part)
		if part ~= "" then parts[#parts + 1] = part end
	end
	return parts
end
-- the first count that is not full ("Samuel's Remains: 0/1"), from part `first` on
local function openCount(parts, first)
	for i = first, #parts do
		local have, need = parts[i]:match("(%d+)%s*/%s*(%d+)")
		if have and tonumber(have) < tonumber(need) then return parts[i] end
	end
end

local lines = {}
local function readStep(step)
	local count = ns.readLines(lines, step)
	if count > 0 then return count end
	-- RestedXP has not drawn the step: its own texts
	for _, element in ipairs(type(step.elements) == "table" and step.elements or {}) do
		if type(element.text) == "string" and trim(plain(element.text)) ~= "" then
			count = count + 1
			ns.setLine(lines, count, nil, element, element.text, element.textOnly or false,
				not element.textOnly and (element.completed or element.skip) or false)
		end
	end
	ns.truncate(lines, count)
	return count
end

-- What a step wants now: its first action that is not done, under the instruction written above it.
local function summarize(step)
	local count = readStep(step)
	local action
	for i = 1, count do
		if not lines[i].note and not lines[i].done then action = i break end
	end
	local title, goal
	if action then
		local parts = partsOf(lines[action].text)
		-- the instruction: the first of the notes right above this action (and the actions it shares them with)
		local at = action - 1
		while at >= 1 and not lines[at].note do at = at - 1 end
		while at > 1 and lines[at - 1].note do at = at - 1 end
		local note = at >= 1 and partsOf(lines[at].text)[1]
		if note and #parts <= 1 then
			title, goal = note, parts[1]
		else
			title, goal = parts[1], openCount(parts, 2)
		end
	else
		for i = 1, count do
			if lines[i].note then title = partsOf(lines[i].text)[1] break end
		end
	end
	title = title or partsOf(step.arrowtext or step.title)[1]
	if not title and step.index then title = ns.L("Step %d"):format(step.index) end
	ns.truncate(lines, 0) -- (RestedXP's frames and elements are not held)
	if not title then return nil end
	title = sentence(title)
	goal = goal and sentence(goal) or ""
	if goal == title then goal = "" end
	return fit(title), fit(goal)
end
ns.summarizeStep = summarize -- (tests)

-- One line for a step that is not on screen (behind you): its own first text. Not from its frame: RestedXP uses the
-- frames again for the steps after it.
local words = setmetatable({}, { __mode = "k" })
function ns.stepWords(step)
	if type(step) ~= "table" then return nil end
	if words[step] then return words[step] end
	for _, element in ipairs(type(step.elements) == "table" and step.elements or {}) do
		local text = type(element) == "table" and element.text
		local first = type(text) == "string" and not text:find("*quest*", 1, true) and partsOf(text)[1]
		first = first and trim((first:gsub("^[%s>%+]+", "")))
		if first and first ~= "" then
			first = fit(sentence(first)):gsub("\n", " ")
			words[step] = first
			return first
		end
	end
	return nil
end

local function world(map, x, y)
	local api = root.tracker and root.tracker.api
	if not (api and api.mapToWorld and type(map) == "number" and type(x) == "number" and type(y) == "number") then return nil end
	return api.mapToWorld(map, x, y)
end
local function near(point, map, x, y)
	local c1, x1, y1 = world(point.map, point.x, point.y)
	local c2, x2, y2 = world(map, x, y)
	return c1 ~= nil and c1 == c2 and (x1 - x2) ^ 2 + (y1 - y2) ^ 2 <= NEAR * NEAR
end

local function userWaypoint()
	if not (C_Map and C_Map.GetUserWaypoint) then return nil end
	local ok, way = pcall(C_Map.GetUserWaypoint)
	local pos = ok and type(way) == "table" and way.position
	if not pos or ns.isSecret(pos.x) or ns.isSecret(way.uiMapID) then return nil end
	return { map = way.uiMapID, x = pos.x, y = pos.y }
end

-- Shortest Path leads to the RestedXP step by a pin of its own, also one on the way (a turn, a flight master)
-- Its answer holds every turn of the route, so it is asked only for a pin that moved, else every 5 seconds.
local LEADS_KEEP = 5
local led = {}
local shortestPathAsk
local function shortestPathLeads(point)
	local now = GetTime()
	if led.map ~= point.map or led.x ~= point.x or led.y ~= point.y or now - led.at > LEADS_KEEP then
		led.map, led.x, led.y, led.at, led.yes = point.map, point.x, point.y, now, shortestPathAsk(point)
	end
	return led.yes
end
function shortestPathAsk(point)
	local sp = rawget(_G, "ShortestPathForever")
	local spApi = type(sp) == "table" and sp.API
	if type(spApi) ~= "table" or type(spApi.Guidance) ~= "function" then return false end
	local ok, guide = pcall(spApi.Guidance)
	if not ok or type(guide) ~= "table" or guide.owner ~= "RestedXP" or type(guide.point) ~= "table" then return false end
	return near(point, guide.point.map, guide.point.x, guide.point.y)
end

-- the step the waypoint leads to, or nil when the waypoint is not RestedXP's
-- Second answer: true when the pin is late (user: "When rxp goes to it's next step, there's a noticeable delay it takes
-- for the waypoint marker to update"): it still stands where the step before was. RestedXP rebuilds its waypoints a
-- moment after the step, Shortest Path then plans the way before it moves the pin, and in combat it waits for the end.
local LATE = 3 -- seconds; after that a pin that did not move counts as meant so
local pin = {} -- the pin that led to a step: { map, x, y, step, late = since when it is late }
local function leadsTo(point, step)
	pin.map, pin.x, pin.y, pin.step, pin.late = point.map, point.x, point.y, step, nil
	return step
end
local function isLate(point, step)
	if not pin.step or pin.map ~= point.map or pin.x ~= point.x or pin.y ~= point.y then return false end
	if pin.step.active and (step == pin.step or type(step) ~= "table") then return false end
	pin.late = pin.late or GetTime()
	return GetTime() - pin.late < LATE or InCombatLockdown and InCombatLockdown() or false
end
local function waypointStep()
	local point = userWaypoint()
	if not point then pin.step = nil return nil end
	for _, step in ipairs(type(RXP.RXPFrame.activeSteps) == "table" and RXP.RXPFrame.activeSteps or {}) do
		for _, element in ipairs(type(step.elements) == "table" and step.elements or {}) do
			-- a guide's own game waypoint (.ingamewaypoint keeps its place as 0-1 in zx, zy)
			if element.waypointSet == true and type(element.zx) == "number"
				and near(point, element.zone, element.zx, element.zy) then return leadsTo(point, step) end
		end
	end
	local element = type(RXP.arrowFrame) == "table" and RXP.arrowFrame.element
	local step = type(element) == "table" and element.step
	if type(step) ~= "table" or not step.active then return nil, isLate(point, step) end
	if type(element.x) == "number" and type(element.y) == "number"
		and near(point, element.zone, element.x / 100, element.y / 100) then return leadsTo(point, step) end
	if isLate(point, step) then return nil, true end
	return shortestPathLeads(point) and leadsTo(point, step) or nil
end

ns.waypointStep = waypointStep -- (Tracker/StepMarkers.lua)

function ns.waypointSummary()
	local step, late = waypointStep()
	if step then return summarize(step) end
	return nil, nil, late
end
