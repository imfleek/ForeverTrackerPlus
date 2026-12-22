-- 3.2 Journal: kill counts for each mob (in its tooltip) and your path on the world map for this level.
--
-- Kill counts (db.killCounts, on by default): ForeverTrackerPlusDB.killLog["Name-Realm"][npcID] = kills.
--   CONSTRAINT: COMBAT_LOG_EVENT_UNFILTERED is forbidden on Forever (Rares.lua, forever_test). A kill is a mob we saw
--   fight us (target, focus, mouseover or a nameplate in combat, tapped by us or our group) that then shows as dead,
--   or whose GUID comes with UNIT_DIED. A GUID or name that is secret is skipped.
-- Path map (db.pathMap, on by default): ForeverTrackerPlusDB.pathLog["Name-Realm"][level] = { { map, x, y }, ... },
--   a point when you moved far enough (every 3 s at most, at most 1500 points a level). The world map shows the
--   points of this level on the map it shows, as small dots.
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api
local db
-- 3.2: the character key with the surname (Core.lua api.playerKey); without it (tests) "Name-Realm"
local function playerKey(...)
	if api.playerKey then return api.playerKey(...) end
	local name, realm = UnitName and UnitName("player"), GetRealmName and GetRealmName()
	if type(name) ~= "string" or (issecretvalue and (issecretvalue(name) or issecretvalue(realm))) then return nil end
	return name .. "-" .. tostring(realm or "")
end

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function charKey() -- 3.2: with the surname; logs saved under the first name move over
	if db then playerKey(db.killLog); playerKey(db.pathLog) end
	return playerKey()
end

---------------------------------------------------------------------------------------------------------------------
-- Kill counts
---------------------------------------------------------------------------------------------------------------------
local fought, counted = {}, {} -- guid -> npcID ; guid -> true
local sessionKills = 0
local function npcIdOf(guid)
	if type(guid) ~= "string" or isSecret(guid) then return nil end
	local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)")
	if kind ~= "Creature" and kind ~= "Vehicle" then return nil end
	return tonumber(id)
end
api.journalNpcId = npcIdOf
local function killBook()
	if not db then return nil end
	local key = charKey()
	if not key then return nil end
	db.killLog = type(db.killLog) == "table" and db.killLog or {}
	db.killLog[key] = type(db.killLog[key]) == "table" and db.killLog[key] or {}
	return db.killLog[key]
end
function api.killCount(npcID)
	local book = killBook()
	return book and tonumber(book[npcID]) or 0
end
function api.killSessionCount() return sessionKills end
local function countKill(guid)
	if counted[guid] then return end
	local id = fought[guid]
	if not id then return end
	counted[guid] = true
	fought[guid] = nil
	if api.goldOnKill then api.goldOnKill(guid) end -- (3.2.10: the Gold per Hour card's kills)
	if api.nodeKill then api.nodeKill(guid, id) end -- (3.2.10: the respawn timers on the map pins)
	if db and db.killCounts == false then return end
	local book = killBook()
	if not book then return end
	book[id] = (tonumber(book[id]) or 0) + 1
	sessionKills = sessionKills + 1
end
api.journalCountKill = countKill -- (tests)

local function flag(fn, ...)
	if type(fn) ~= "function" then return false end
	local ok, v = pcall(fn, ...)
	return ok and not isSecret(v) and v and true or false
end
local function look(unit)
	if not flag(UnitExists, unit) then return end
	local ok, guid = pcall(UnitGUID, unit)
	if not ok or type(guid) ~= "string" or isSecret(guid) then return end
	local id = npcIdOf(guid)
	if not id then return end
	if flag(UnitIsDead, unit) then
		countKill(guid)
		return
	end
	if counted[guid] then return end
	if flag(UnitIsTapDenied, unit) then return end -- another player's mob
	if flag(UnitAffectingCombat, unit) and flag(UnitCanAttack, "player", unit) then fought[guid] = id end
end
api.journalLook = look -- (tests)
local UNITS = { "target", "focus", "mouseover" }
for i = 1, 40 do UNITS[#UNITS + 1] = "nameplate" .. i end
local sinceScan = 0
local function scan()
	if not (db and (db.killCounts ~= false or (api.nodeTimersOn and api.nodeTimersOn()))) then return end
	for _, unit in ipairs(UNITS) do look(unit) end
end
local fightCount = 0
local function trimFought()
	fightCount = fightCount + 1
	if fightCount < 50 then return end
	fightCount = 0
	local n = 0
	for _ in pairs(fought) do n = n + 1 end
	if n > 300 then wipe(fought) end
	n = 0
	for _ in pairs(counted) do n = n + 1 end
	if n > 2000 then wipe(counted) end
end

-- the unit tooltip: "Killed: 12"
local tipHooked = false
local function addKillLine(tip, unit)
	if not (db and db.killCounts ~= false) then return end
	if type(unit) ~= "string" and tip.GetUnit then
		local ok, _, u = pcall(tip.GetUnit, tip)
		unit = ok and u or nil
	end
	if type(unit) ~= "string" or isSecret(unit) then return end
	local ok, guid = pcall(UnitGUID, unit)
	if not ok then return end
	local id = npcIdOf(guid)
	if not id then return end
	local n = api.killCount(id)
	if n > 0 then tip:AddLine(("Killed: |cfff0c060%d|r"):format(n), 0.75, 0.75, 0.75) end
end
local function hookTooltip()
	if tipHooked then return end
	tipHooked = true
	local proc = rawget(_G, "TooltipDataProcessor")
	local kind = Enum and Enum.TooltipDataType and Enum.TooltipDataType.Unit
	if type(proc) == "table" and type(proc.AddTooltipPostCall) == "function" and kind then
		pcall(proc.AddTooltipPostCall, kind, function(tip)
			if tip == GameTooltip then pcall(addKillLine, tip) end
		end)
	elseif GameTooltip and GameTooltip.HookScript then
		pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetUnit", function(tip) pcall(addKillLine, tip) end)
	end
end

---------------------------------------------------------------------------------------------------------------------
-- Path map
---------------------------------------------------------------------------------------------------------------------
local MAX_POINTS, STEP = 1500, 0.004 -- map coordinates (0-1): about 15-30 yards in a zone
local function pathBook(level)
	if not db then return nil end
	local key = charKey()
	if not key then return nil end
	db.pathLog = type(db.pathLog) == "table" and db.pathLog or {}
	local mine = type(db.pathLog[key]) == "table" and db.pathLog[key] or {}
	db.pathLog[key] = mine
	-- only this level and the one before are kept (the map shows this level)
	for l in pairs(mine) do if type(l) == "number" and level and l < level - 1 then mine[l] = nil end end
	mine[level] = type(mine[level]) == "table" and mine[level] or {}
	return mine[level]
end
local lastMap, lastX, lastY
local function where()
	if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return nil end
	local okM, map = pcall(C_Map.GetBestMapForUnit, "player")
	if not okM or type(map) ~= "number" or isSecret(map) then return nil end
	local okP, pos = pcall(C_Map.GetPlayerMapPosition, map, "player")
	if not okP or not pos then return nil end
	local okX, x, y = pcall(pos.GetXY, pos)
	if not okX or type(x) ~= "number" or isSecret(x) or isSecret(y) or (x == 0 and y == 0) then return nil end
	return map, x, y
end
local function record()
	if not (db and db.pathMap ~= false) then return end
	if flag(UnitOnTaxi, "player") then return end
	local map, x, y = where()
	if not map then return end
	if map == lastMap and math.abs(x - lastX) < STEP and math.abs(y - lastY) < STEP then return end
	lastMap, lastX, lastY = map, x, y
	local list = pathBook(UnitLevel("player") or 1)
	if not list then return end
	if #list >= MAX_POINTS then table.remove(list, 1) end
	list[#list + 1] = { map, math.floor(x * 10000 + 0.5) / 10000, math.floor(y * 10000 + 0.5) / 10000 }
end
api.journalRecord = record -- (tests)
function api.journalPath(level)
	local key = charKey()
	local mine = db and type(db.pathLog) == "table" and key and db.pathLog[key]
	return type(mine) == "table" and type(mine[level or UnitLevel("player") or 1]) == "table"
		and mine[level or UnitLevel("player") or 1] or {}
end

-- 3.2 (user: "I dont see gold dots of where I've went"): a point is drawn on whatever map is shown, not only the
-- exact map it was taken on (the zone's parent, the continent): through its place in the world (C_Map world
-- positions). With OpenMap's stitched map up (OpenMapAPI, MIT, read when loaded): through its own world space onto
-- the map its view sits on (WorldFromMap, then MapFromWorld; points past that map's edges show too).
local function openMap()
	local om = rawget(_G, "OpenMapAPI")
	if type(om) ~= "table" or type(om.IsStitched) ~= "function" then return nil end
	local ok, on = pcall(om.IsStitched)
	return ok and on and om or nil
end
local function project(src, x, y, shownId, om)
	if om then
		local okU, u, v = pcall(om.WorldFromMap, src, x, y)
		if not okU or not u then return nil end
		local okM, px, py = pcall(om.MapFromWorld, shownId, u, v)
		if okM and type(px) == "number" and type(py) == "number" then return px, py end
		return nil
	end
	if src == shownId then return x, y end
	if not (C_Map and C_Map.GetWorldPosFromMapPos and C_Map.GetMapPosFromWorldPos and CreateVector2D) then return nil end
	local okW, continent, world = pcall(C_Map.GetWorldPosFromMapPos, src, CreateVector2D(x, y))
	if not okW or not world then return nil end
	local okP, _, pos = pcall(C_Map.GetMapPosFromWorldPos, continent, world, shownId)
	if not okP or not pos then return nil end
	local px, py = pos:GetXY()
	if type(px) ~= "number" or isSecret(px) or isSecret(py) or px < 0 or px > 1 or py < 0 or py > 1 then return nil end
	return px, py
end
api.journalProject = project -- (tests)
api.journalOpenMap = openMap -- (Database.lua map pins)

-- 3.2.1 (user: "Beautify the dots that show on the world-map while you travel"): round gold beads with a soft dark
-- edge, joined by a thin gold thread where two points are near (a jump, a hearth or a new session leaves a gap).
-- Old points are small and faint, new ones bigger and brighter; the newest has a soft glow. Our own textures.
local TEX = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\"
local GOLD_OLD, GOLD_NEW = { 0.78, 0.55, 0.16 }, { 1, 0.86, 0.36 }
local layer, dots, threads, glow = nil, {}, {}, nil
local function bead(i)
	local d = dots[i]
	if d then return d end
	d = { shade = layer:CreateTexture(nil, "ARTWORK"), core = layer:CreateTexture(nil, "OVERLAY") }
	d.shade:SetTexture(TEX .. "CircleShadow")
	d.shade:SetVertexColor(0, 0, 0, 0.7)
	d.core:SetTexture(TEX .. "CircleHD")
	function d:Hide() self.ftpOn = false; self.shade:Hide(); self.core:Hide() end
	dots[i] = d
	return d
end
local function thread(i)
	local t = threads[i]
	if t ~= nil then return t or nil end
	t = layer.CreateLine and layer:CreateLine(nil, "BORDER") or false
	if t then t:SetColorTexture(1, 1, 1, 1); t.ftpOn, t.ftpThick = 0, false end
	threads[i] = t
	return t or nil
end
local function mix(a, b, f) return a + (b - a) * f end
-- 3.2.1 (user: the map pins grew as big as the map when zooming with OpenMap): the beads are on the canvas, which is
-- scaled up when you zoom; Database.lua's api.dbScreenSize gives a size in screen pixels (up to 1.5x zoomed in).
local BEAD_PX = 7
local function beadSize(fallback)
	local size = api.dbScreenSize and api.dbScreenSize(BEAD_PX, fallback) or fallback
	return size * (api.dbMapFactor and api.dbMapFactor() or 1) -- smaller on a continent or the world
end
-- the canvas's real (effective) scale: it changes when you zoom, also with OpenMap
local function canvasScale(sc)
	local c = api.mapCanvas and api.mapCanvas() or sc.Child
	if not c or type(c.GetEffectiveScale) ~= "function" then return nil end
	local ok, v = pcall(c.GetEffectiveScale, c)
	return ok and v or nil
end
-- the sizes, the left out beads and the threads, from the places drawPath put down: run each frame the zoom moves
local placed, placedN, gapNow = {}, 0, 3.5
local function layout()
	if not layer then return end
	local size = beadSize(gapNow)
	local lx, ly, last
	for i = 1, placedN do
		local q = placed[i]
		local d = bead(i)
		-- (user: "reduce clutter when so many pins or beads are near eachother"): a bead that would touch the one
		-- shown before it is left out (the newest always shows); zoom in and they come back
		local keep = not lx or i == placedN or (q.x - lx) ^ 2 + (q.y - ly) ^ 2 >= (size * 1.6) ^ 2
		local t = thread(i)
		-- (3.2.2 speed) each call only when its value changes: up to 1500 beads, each zoom frame
		if keep then
			local s = size * (0.65 + 0.45 * q.f)
			if d.ftpSize ~= s then d.ftpSize = s; d.shade:SetSize(s * 1.9, s * 1.9); d.core:SetSize(s, s) end
			if d.ftpOn ~= true then d.ftpOn = true; d.shade:Show(); d.core:Show() end
			if t then
				-- the thread back to the bead shown before, when it is near
				if lx and math.abs(q.x - lx) + math.abs(q.y - ly) < gapNow * 8 then
					if t.ftpFrom ~= last then t:SetStartPoint("TOPLEFT", layer, lx, ly); t.ftpFrom = last end
					local th = math.max(s * 0.3, 1)
					if t.ftpThick ~= th then t.ftpThick = th; t:SetThickness(th) end
					if t.ftpOn ~= true then t.ftpOn = true; t:Show() end
				elseif t.ftpOn ~= false then
					t.ftpOn = false; t:Hide()
				end
			end
			lx, ly, last = q.x, q.y, i
		else
			if d.ftpOn ~= false then d.ftpOn = false; d.shade:Hide(); d.core:Hide() end
			if t and t.ftpOn ~= false then t.ftpOn = false; t:Hide() end
		end
	end
	-- the newest point: a soft glow round it
	if last then
		if not glow then
			glow = layer:CreateTexture(nil, "BACKGROUND")
			glow:SetTexture(TEX .. "MarkerGlow")
			glow:SetBlendMode("ADD")
			glow:SetVertexColor(1, 0.8, 0.3, 0.8)
		end
		glow:SetSize(size * 5, size * 5)
		glow:ClearAllPoints()
		glow:SetPoint("CENTER", layer, "TOPLEFT", lx, ly)
		glow:Show()
	elseif glow then
		glow:Hide()
	end
end
local drawPath
local lastScale
function drawPath()
	local map = _G.WorldMapFrame
	if not (map and map.ScrollContainer and map.ScrollContainer.Child) then return end
	local canvas, isOwn = map.ScrollContainer.Child, false
	if api.mapCanvas then canvas, isOwn = api.mapCanvas() end -- (OpenMap's own in a fight: MapSafe.lua)
	if not layer then
		-- 3.2.2 (MapSafe.lua, ForeverCore's rules): made with no parent; no script on the map's show or close: the
		-- layer's OnUpdate (only while the map shows) puts the path down when the map opens or changes
		layer = api.mapFrameUnder and api.mapFrameUnder("Frame", canvas) or CreateFrame("Frame", nil, canvas)
		layer:SetAllPoints(canvas)
		-- the zoom changes the canvas scale over a few frames: each of those frames only the sizes and the left out
		-- beads change (layout); the canvas moves the beads. Nothing is put down again.
		local function tick(what)
			if what ~= "frame" then drawPath() return end
			local v = canvasScale(map.ScrollContainer)
			if v ~= lastScale then lastScale = v; layout() end
		end
		if api.mapWatch then api.mapWatch(layer, map, tick) else layer:SetScript("OnUpdate", function() tick("frame") end) end
		if api.mapFollow then api.mapFollow(layer, drawPath) end
	end
	local om = openMap()
	local top = om and type(om.ArtTopLevel) == "function" and tonumber((select(2, pcall(om.ArtTopLevel)))) or 0
	layer:SetFrameLevel(isOwn and (canvas:GetFrameLevel() or 1) + 5 or math.max((canvas:GetFrameLevel() or 1) + 5, top + 1))
	-- 3.2.2 (user: "Make the beads smooth too"): each point is put on the canvas once here (its place, its colour, its
	-- thread's end); while you zoom only layout() runs: the sizes, which beads are left out and the threads' starts
	placedN = 0
	local id = map.GetMapID and map:GetMapID()
	if db and db.pathMap ~= false and type(id) == "number" then
		local w, h = canvas:GetWidth() or 0, canvas:GetHeight() or 0
		gapNow = math.max(w / 200, 3.5) -- the thread's "near" test: in map units, the same at every zoom
		local path = api.journalPath()
		local n = #path
		for i, p in ipairs(path) do
			local px, py
			if w > 0 then px, py = project(p[1], p[2], p[3], id, om) end
			if px then
				placedN = placedN + 1
				local f = n > 1 and (i - 1) / (n - 1) or 1 -- 0 the oldest, 1 the newest
				local x, y = px * w, -py * h
				local q = placed[placedN] or {}
				placed[placedN] = q
				q.x, q.y, q.f = x, y, f
				local d = bead(placedN)
				d.shade:ClearAllPoints()
				d.shade:SetPoint("CENTER", layer, "TOPLEFT", x, y)
				d.core:SetVertexColor(mix(GOLD_OLD[1], GOLD_NEW[1], f), mix(GOLD_OLD[2], GOLD_NEW[2], f),
					mix(GOLD_OLD[3], GOLD_NEW[3], f), 0.45 + 0.5 * f)
				d.core:ClearAllPoints()
				d.core:SetPoint("CENTER", layer, "TOPLEFT", x, y)
				local t = thread(placedN)
				if t then
					t:SetVertexColor(1, 0.82, 0.3, 0.2 + 0.35 * f)
					t:SetEndPoint("TOPLEFT", layer, x, y)
					t.ftpFrom = false
				end
			end
		end
	end
	for i = placedN + 1, #dots do dots[i]:Hide() end
	for i = placedN + 1, #threads do if threads[i] then threads[i].ftpOn = false; threads[i]:Hide() end end
	layout()
end
api.journalPathParts = function() return dots, threads, glow end -- (tests)
api.journalDrawPath = drawPath
api.journalLayout = layout -- (tests: the zoom)
local mapHooked = false
local function hookMap()
	local map = _G.WorldMapFrame
	if mapHooked or not map then return end
	mapHooked = true
	-- (3.2.2, MapSafe.lua) no OnShow or OnMapChanged hook: the layer is made now, while the map is closed
	drawPath()
	-- OpenMap switched between its stitched map and Blizzard's own: drawn again
	local om = rawget(_G, "OpenMapAPI")
	if type(om) == "table" and type(om.RegisterCallback) == "function" then
		pcall(om.RegisterCallback, ADDON .. "Path", "OpenMap_StitchedChanged", function()
			if map:IsShown() then drawPath() end
		end)
	end
end
function api.clearPath()
	local key = charKey()
	if db and type(db.pathLog) == "table" and key then db.pathLog[key] = nil end
	lastMap = nil
	drawPath()
end

---------------------------------------------------------------------------------------------------------------------
-- Events, ticker
---------------------------------------------------------------------------------------------------------------------
local events = CreateFrame("Frame")
events:SetScript("OnEvent", ftpTimed("Tracker/Journal", function(_, event, a)
	if event == "UNIT_DIED" then
		if type(a) == "string" and not isSecret(a) then countKill(a) end
	elseif event == "PLAYER_TARGET_CHANGED" then look("target")
	elseif event == "UPDATE_MOUSEOVER_UNIT" then look("mouseover")
	elseif event == "PLAYER_LEVEL_UP" then lastMap = nil; if WorldMapFrame and WorldMapFrame:IsShown() then drawPath() end
	end
end))

ns.onLogin[#ns.onLogin + 1] = function()
	db = ns.db
	for _, e in ipairs({ "UNIT_DIED", "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "PLAYER_LEVEL_UP" }) do
		pcall(events.RegisterEvent, events, e)
	end
	hookTooltip()
	hookMap()
	if C_Timer and C_Timer.NewTicker then
		C_Timer.NewTicker(0.5, ftpTimed("Tracker/Journal timer", function()
			sinceScan = sinceScan + 0.5
			if flag(UnitAffectingCombat, "player") then scan(); trimFought() end
			if sinceScan >= 3 then sinceScan = 0; record() end
		end))
	end
end

---------------------------------------------------------------------------------------------------------------------
-- Settings: Helpers > Reminders (the page itself is Reminders.lua's; these rows are added there)
---------------------------------------------------------------------------------------------------------------------
-- (3.2.8: the kill count row is on Tooltips > General, Config.lua api.tooltipRows)
api.tooltipRows = api.tooltipRows or {}
api.tooltipRows[#api.tooltipRows + 1] = { tab = "general", declare = function(k)
	k.check("Kill count in mob tooltips", function() return db.killCounts ~= false end,
		function(v) db.killCounts = v and true or false end)
	k.help("hover a mob to see how many this character has killed (counted since 3.2)")
end }
function api.declareJournalRows(k)
	k.heading("Path")
	k.check("Your path on the world map", function() return db.pathMap ~= false end,
		function(v) db.pathMap = v and true or false; drawPath() end)
	k.help("a trail of gold beads where you went during this level")
	k.buttons("Clear path", { { "Clear path", function() api.clearPath() end, 120 } })
end
