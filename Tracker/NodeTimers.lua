-- ForeverTrackerPlus: respawn timers on the database's unit pins (3.2.10, user: "When you kill a pinned unit, grey out
-- the pin and add a respawn timer"). Journal.lua tells the kills; Database.lua and
-- MinimapPins.lua draw the grey pins and the time.
--
-- Which pin: the nearest one of that unit within 80 yards of you that is not grey yet (the game does not say where a
-- unit stood). The game gives no respawn times: 5 minutes, shown with "~". A rare counts up ("+") for 2 hours, or until
-- a living one is seen near its pin. 3.3.8 (user: "Add it"): some rares have known times (RareMore.lua ns.rareBack: least
-- and most seconds): down to the least, then "soon" until the most.
-- Nothing is read from a unit's GUID but its NPC ID: this client gives every creature its own made-up server number,
-- zone number and spawn number (checked: 750 saved GUIDs, 750 server numbers), so neither the layer nor the spawn time
-- is in it. (The first version read both, and each kill reset the other timers: user, "They're separate units".)
-- (user: "If you change layers, reset the respawn timers"): the game's own SHARD_TRANSFER event; the timers of the map
-- you are on go.
-- Kills are kept in db.nodeKills (server time), so a /reload keeps the timers. Switch: db.respawnTimers (on).
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local _, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api

local REACH = 80 -- yards: a kill's or a rare's pin
local GUESS, LONGEST = 300, 7200 -- seconds
local STYLES = { unit = true, objective = true }

local function now() return GetServerTime and GetServerTime() or time() end
function api.nodeTimersOn() return ns.db ~= nil and ns.db.respawnTimers ~= false end
local on = api.nodeTimersOn
local function kills()
	local db = ns.db
	if not db then return {} end
	db.nodeKills = type(db.nodeKills) == "table" and db.nodeKills or {}
	return db.nodeKills
end
local function keyOf(d)
	if not (d and d.npc and STYLES[d[4]]) then return nil end
	return ("%d:%d:%d:%d"):format(d.npc, d[1], math.floor(d[2] * 10000 + 0.5), math.floor(d[3] * 10000 + 0.5))
end

-- a rare's { least, most } seconds, or nil
local function windowOf(npc) return ns.rareBack and ns.rareBack[npc] or nil end
-- seconds, or nil (a rare: not known)
local function respawnOf(npc)
	if windowOf(npc) then return windowOf(npc)[2] end
	local rank = api.questieGet and api.questieGet("Npc", npc, "rank")
	if rank == 2 or rank == 4 then return nil end -- (rare elite, rare)
	return GUESS
end
local function over(npc, t)
	local age = now() - t
	return age < 0 or age >= (respawnOf(npc) or LONGEST)
end

-- the kill time of a pin's unit while it is grey, or nil
function api.nodeDead(d)
	if not on() then return nil end
	local key = keyOf(d)
	local t = key and kills()[key]
	if type(t) ~= "number" or over(d.npc, t) then return nil end
	return t
end
local function clockText(s)
	s = math.max(math.floor(s), 0)
	if s >= 3600 then return ("%d:%02d:%02d"):format(math.floor(s / 3600), math.floor(s / 60) % 60, s % 60) end
	return ("%d:%02d"):format(math.floor(s / 60), s % 60)
end
-- the time on the pin
function api.nodeTimeText(d)
	local t = api.nodeDead(d)
	if not t then return "" end
	local window = windowOf(d.npc)
	if window then
		local left = t + window[1] - now()
		return left > 0 and "~" .. clockText(left) or "soon"
	end
	local back = respawnOf(d.npc)
	if not back then return "+" .. clockText(now() - t) end
	return "~" .. clockText(t + back - now())
end
-- the tooltip's big line: "~3:12 until it is back (a guess)"; nil for a rare (its time is not known)
function api.nodeBackText(d)
	local t = api.nodeDead(d)
	if not t or not respawnOf(d.npc) then return nil end
	local window = windowOf(d.npc)
	if window then
		if t + window[1] > now() then return api.nodeTimeText(d) .. " until it can be back" end
		return "It can be back any time now"
	end
	return api.nodeTimeText(d) .. " until it is back (a guess)"
end
-- the tooltip's line (short: nodeBackText is above it)
function api.nodeTip(d, short)
	local t = api.nodeDead(d)
	if not t then return nil end
	local back = respawnOf(d.npc)
	local text = "Killed " .. clockText(now() - t) .. " ago. "
	local window = windowOf(d.npc)
	if window then
		return text .. ("It comes back after %d to %d minutes"):format(math.floor(window[1] / 60 + 0.5), math.ceil(window[2] / 60))
	end
	if short then return (text:gsub("%. $", "")) end
	if not back then return text .. "Respawn time not known yet" end
	return text .. "Back in about " .. clockText(t + back - now()) .. " (a guess: the game does not tell)"
end

-- pins whose unit is back (not a layer change): drawn in colour again, then they glow (Animations.lua "nodeback")
local function back(keys)
	if api.dbRebuildPins then api.dbRebuildPins() end
	local function is(d) local key = keyOf(d) return key ~= nil and keys[key] == true end
	if api.dbPinsBack then api.dbPinsBack(is) end
	if api.minimapPinsBack then api.minimapPinsBack(is) end
end

-- each second while a pin is grey: the units in sight, the times, and the pins whose time is over
local driver
local UNITS = { "target", "mouseover" }
for i = 1, 40 do UNITS[#UNITS + 1] = "nameplate" .. i end
local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function alive(unit)
	local ok, exists = pcall(UnitExists, unit)
	if not ok or isSecret(exists) or not exists then return false end
	local okD, dead = pcall(UnitIsDead, unit)
	return okD and not isSecret(dead) and not dead
end
local function lookAround()
	if not (UnitExists and UnitGUID and UnitIsDead and api.journalNpcId) then return end
	for _, unit in ipairs(UNITS) do
		if alive(unit) then
			local ok, guid = pcall(UnitGUID, unit)
			local npc = ok and api.journalNpcId(guid) -- (nil for a secret GUID)
			if npc then api.nodeSeen(npc) end
		end
	end
end
local function tick()
	if on() then lookAround() end
	local book, left, gone = kills(), false, nil
	for key, t in pairs(book) do
		local npc = tonumber(tostring(key):match("^(%d+):"))
		if not npc or type(t) ~= "number" or over(npc, t) then book[key] = nil; gone = gone or {}; gone[key] = true else left = true end
	end
	if not (left and on()) then driver:Hide() end
	if gone then back(gone)
	elseif on() then
		if api.dbPinTimers then api.dbPinTimers() end
		if api.minimapPinTimers then api.minimapPinTimers() end
	end
end
api.nodeTick = tick -- (tests)
local function wake()
	if not driver then
		driver = CreateFrame("Frame")
		local wait = 0
		driver:SetScript("OnUpdate", ftpTimed("Tracker/NodeTimers", function(_, el)
			wait = wait + (el or 0)
			if wait < 1 then return end
			wait = 0
			tick()
		end))
	end
	driver:Show()
end

-- the pins of an NPC on your continent: fn(key, distance in yards, its point)
local function around(npc, fn)
	local me = api.playerWorldPos and api.playerWorldPos()
	local shown = api.dbPinsShown and api.dbPinsShown()
	if not (me and shown) then return end
	for _, d in ipairs(shown.points) do
		local key = d.npc == npc and keyOf(d)
		if key then
			local c, x, y
			if d.mm then c, x, y = d.mm.c, d.mm.x, d.mm.y
			elseif api.minimapWorld then c, x, y = api.minimapWorld(d[1], d[2], d[3]) end
			if c and c == me.continent then fn(key, math.sqrt((x - me.x) ^ 2 + (y - me.y) ^ 2), d) end
		end
	end
end
-- you killed a unit (Journal.lua countKill)
function api.nodeKill(_, npc)
	if not (on() and npc) then return end
	local best, bd
	around(npc, function(key, dist, d)
		if dist <= REACH and (not bd or dist < bd) and not api.nodeDead(d) then best, bd = key, dist end
	end)
	if not best then return end
	kills()[best] = now()
	wake()
	if api.dbRebuildPins then api.dbRebuildPins() end
end

-- a living unit is in sight: a rare is back (there is one of it). Of other units there are many: one in sight may be
-- another one, so their pins wait for the time
function api.nodeSeen(npc)
	if not (driver and driver:IsShown() and on()) or respawnOf(npc) and not windowOf(npc) then return end
	local best, bd
	around(npc, function(key, dist, d)
		if dist <= REACH and api.nodeDead(d) and (not bd or dist < bd) then best, bd = key, dist end
	end)
	if not best then return end
	kills()[best] = nil
	back({ [best] = true })
end
-- you are on another layer now: the timers of this map go
function api.nodeLayerChanged()
	local me = api.playerWorldPos and api.playerWorldPos()
	local map = me and me.map
	local book, gone = kills(), false
	for key in pairs(book) do
		if not map or tonumber(tostring(key):match("^%d+:(%d+):")) == map then book[key] = nil; gone = true end
	end
	if gone and api.dbRebuildPins then api.dbRebuildPins() end
end
function api.setNodeTimers(v)
	if not ns.db then return end
	ns.db.respawnTimers = v and true or false
	if v and next(kills()) then wake() end
	if api.dbRebuildPins then api.dbRebuildPins() end
end

ns.onLogin[#ns.onLogin + 1] = function()
	if ns.db then ns.db.respawns, ns.db.nodeLayers = nil, nil end -- (read from made-up GUID parts: wrong)
	local ev = CreateFrame("Frame")
	pcall(ev.RegisterEvent, ev, "SHARD_TRANSFER")
	ev:SetScript("OnEvent", ftpTimed("Tracker/NodeTimers layer", function() api.nodeLayerChanged() end))
	if on() and next(kills()) then wake() end
end
