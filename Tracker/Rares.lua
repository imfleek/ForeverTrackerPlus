-- R106-101: rares near your quests (user picked RareScanner's idea): a rare spotted in your zone, while that zone has
-- tracked quests, shows as a tag at the right end of its zone header: "★ Mother Fang 120 yd" (the nearest; "+N" for
-- more). Hover: its 3D model panel (NpcPanel.lua) and a tooltip with every rare spotted; click: a map waypoint to it
-- (when its place is known). Option: Quest list > "Rares near your quests" (db.rareAlert, on by default).
-- Spotted: the map's vignettes (C_VignetteInfo: a "kill" vignette, with its place on the map) and any unit you see
-- (nameplate, target, mouseover) whose classification is rare or rare elite. Gone: dead, or not seen for 2 minutes.
-- RareScanner keeps its data to itself (no public functions), so this needs no other addon.
-- CONSTRAINT: Forever declares C_VignetteInfo.GetVignettes / GetVignetteInfo / GetVignettePosition, VIGNETTES_UPDATED,
-- VIGNETTE_MINIMAP_UPDATED, NAME_PLATE_UNIT_ADDED, UnitClassification, C_Map.SetUserWaypoint and
-- C_SuperTrack.SetSuperTrackedUserWaypoint (wow-api docs, forever); each is checked before use. A once-a-second ticker
-- runs only while a rare is listed. Deaths: UNIT_DIED (its GUID; skipped when secret), never the combat log: an addon
-- may not register COMBAT_LOG_EVENT_UNFILTERED on Forever (HasRestrictions; ADDON_ACTION_FORBIDDEN, user's error).
-- 3.2.2 (user: "Add a waypoint on rare mobs ... silver, with a star icon", then "Can it be a fake waypoint? Or some
-- way for the user to have both a quest / regular waypoint and a rare waypoint active at same time?", picked A): a
-- fake waypoint; the game's waypoint and super-track are never touched (the game has one navigation point, and an
-- addon cannot put a spot in the world on the screen itself). Far away: a silver star arrow on the screen, pointing at
-- the nearest rare with a place on the map (its vignette), with its name and yards (shift-drag moves it, right-click
-- hides it for that rare). Close, when the rare's nameplate shows: the world marker's silver look with a star
-- (WorldMarker.lua api.newRareMarker) on the rare itself, and the arrow hides. Option: db.rareWaypoint (on).
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api
local db

local FORGET = 120 -- seconds a rare stays listed after it was last seen
local STAR = "|TInterface\\AddOns\\" .. ADDON .. "\\Textures\\SilverStar:0|t"
local RARE = { rare = true, rareelite = true }

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function enabled() return db and db.rareAlert ~= false end
api.rareAlertOn = enabled

local spotted = {} -- [key] = { name, npcId, guid, map, x, y, seen, vignette }
local tag, ticker

local function npcIdOf(guid)
	if type(guid) ~= "string" or isSecret(guid) then return nil end
	local kind, _, _, _, _, id = strsplit("-", guid)
	if kind ~= "Creature" and kind ~= "Vehicle" then return nil end
	return tonumber(id)
end

local function playerZone()
	local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
	local info = map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
	return info and info.name, (GetRealZoneText and GetRealZoneText()), map
end

-- 3.2 (user): a new rare: its tag pulses (Animations.lua) and a raid-warning style message shows in the middle of the
-- screen with its sound (db.rareMessage, on by default; at most one every 10 seconds)
local newRare, lastMessage = false, -100
local function announce(name)
	if not (db and db.rareMessage ~= false) or type(name) ~= "string" or isSecret(name) then return end
	if GetTime() - lastMessage < 10 then return end
	lastMessage = GetTime()
	local text = ("Rare nearby: %s"):format(name)
	local frame = rawget(_G, "RaidWarningFrame")
	local info = ChatTypeInfo and ChatTypeInfo.RAID_WARNING
	if frame and type(RaidNotice_AddMessage) == "function" then
		pcall(RaidNotice_AddMessage, frame, text, info or { r = 1, g = 0.5, b = 0.2 })
	elseif UIErrorsFrame then
		UIErrorsFrame:AddMessage(text, 1, 0.5, 0.2)
	end
	if PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then (root.playSound or pcall)(PlaySound, SOUNDKIT.RAID_WARNING) end
end
api.rareAnnounce = announce -- (tests)
-- (3.2.2 speed) fresh: a rare was added since the last refresh; plateScan: look at the nameplates there are once
local fresh, plateScan = false, false
-- 3.2.2 (user picked idea 1): Forever's known rare spawn spots (RareSpots.lua, from HandyNotes_RaresTreasuresForever,
-- GPL-3.0-or-later). A rare you see with no place on the map (a nameplate, your target) gets its known spot nearest
-- you, so the arrow can point there when it is out of sight; the tag's tooltip lists the zone's known rares.
-- (speed) the NPC index is made the first time it is needed; a zone's list once per zone.
local spotIndex
local function known(npcId)
	if not spotIndex then
		spotIndex = {}
		for map, list in pairs(ns.rareSpots or {}) do
			for _, e in ipairs(list) do if not spotIndex[e[1]] then spotIndex[e[1]] = { map = map, e = e } end end
		end
	end
	return npcId and spotIndex[npcId] or nil
end
api.rareKnown = known
local function spotXY(c) return math.floor(c / 10000) / 10000, (c % 10000) / 10000 end
-- the rare's known spot nearest you (map, x, y); the first spot when you are not on that map
local function nearestSpot(npcId)
	local k = known(npcId)
	if not k then return nil end
	local px, py
	if C_Map.GetPlayerMapPosition then
		local ok, pos = pcall(C_Map.GetPlayerMapPosition, k.map, "player")
		if ok and pos then
			px, py = pos.x, pos.y
			if pos.GetXY then px, py = pos:GetXY() end
			if isSecret(px) or type(px) ~= "number" then px = nil end
		end
	end
	local bx, by, best
	for _, c in ipairs(k.e[5]) do
		local x, y = spotXY(c)
		local d = px and ((x - px) ^ 2 + (y - py) ^ 2) or 0
		if not best or d < best then best, bx, by = d, x, y end
		if not px then break end
	end
	return k.map, bx, by
end
api.rareNearestSpot = nearestSpot -- (tests)
local zoneList, zoneListFor
-- the known rares of a map ({ name, level, elite }), kept for that map
local function knownHere(map)
	if zoneListFor ~= map then
		zoneListFor, zoneList = map, (ns.rareSpots or {})[map] or false
	end
	return zoneList or nil
end
api.rareKnownHere = knownHere

local function remember(key, entry)
	local old = spotted[key]
	if old then
		for k, v in pairs(entry) do old[k] = v end
	else
		entry.key = key
		-- seen with no place: its known spot nearest you
		if not entry.x and entry.npcId then
			local m, x, y = nearestSpot(entry.npcId)
			if m then entry.map, entry.x, entry.y, entry.known = m, x, y, true end
		end
		spotted[key] = entry
		newRare, fresh, plateScan = true, true, true
		announce(entry.name)
	end
end

-- a unit you see: a rare, alive and not a player's
local function onUnit(unit)
	if not (enabled() and unit and UnitExists(unit)) then return end
	if UnitIsPlayer(unit) or UnitIsDead(unit) then return end
	local class = UnitClassification and UnitClassification(unit)
	if isSecret(class) or not RARE[class] then return end
	local guid = UnitGUID(unit)
	local id = npcIdOf(guid)
	local name = UnitName(unit)
	if not id or isSecret(name) then return end
	local _, _, map = playerZone()
	remember("npc:" .. id, { name = name, npcId = id, guid = guid, seen = GetTime(), map = map, near = true })
end

-- the map's vignettes: the "kill" ones are rares, with their place
local seenNow = {}
local function scanVignettes()
	if not (enabled() and C_VignetteInfo and C_VignetteInfo.GetVignettes) then return end
	wipe(seenNow)
	local _, _, map = playerZone()
	local ok, list = pcall(C_VignetteInfo.GetVignettes)
	if not ok or type(list) ~= "table" then return end
	for _, vguid in ipairs(list) do
		local okI, info = pcall(C_VignetteInfo.GetVignetteInfo, vguid)
		local atlas = okI and type(info) == "table" and info.atlasName
		if type(atlas) == "string" and not isSecret(atlas) and atlas:lower():find("kill") and not info.isDead then
			local id = npcIdOf(info.objectGUID)
			local key = id and ("npc:" .. id) or ("v:" .. tostring(info.vignetteID or vguid))
			local entry = { name = info.name, npcId = id, seen = GetTime(), map = map, vignette = vguid, gone = false, known = false }
			local og = info.objectGUID
			if type(og) == "string" and not isSecret(og) then entry.guid = og end
			if map and C_VignetteInfo.GetVignettePosition then
				local okP, pos = pcall(C_VignetteInfo.GetVignettePosition, vguid, map)
				if okP and pos then
					local x, y = pos.x, pos.y
					if pos.GetXY then x, y = pos:GetXY() end
					if type(x) == "number" and not isSecret(x) then entry.x, entry.y = x, y end
				end
			end
			if type(entry.name) == "string" and not isSecret(entry.name) then remember(key, entry); seenNow[key] = true end
		elseif type(atlas) == "string" and not isSecret(atlas) and info.isDead then
			local id = npcIdOf(info.objectGUID)
			local key = id and ("npc:" .. id) or ("v:" .. tostring(info.vignetteID or vguid))
			spotted[key] = nil
		end
	end
	-- a rare from a vignette that is no longer there: its waypoint goes (it stays on the tag until forgotten)
	for key, r in pairs(spotted) do
		if r.vignette and not seenNow[key] then r.gone = true end
	end
end

-- dead or long unseen: off the list
local function forget(guid)
	local now = GetTime()
	for key, r in pairs(spotted) do
		if (guid and r.guid == guid) or now - (r.seen or 0) > FORGET then spotted[key] = nil end
	end
end

-- yards from you to a rare with a known place, and its world angle (atan2 of west over north, as GetPlayerFacing)
local function direction(r)
	if not (r.x and r.map and api.playerWorldPos and C_Map.GetWorldPosFromMapPos) then return nil end
	local me = api.playerWorldPos()
	if not me then return nil end
	-- (3.2.2 speed) the rare's world place is kept on it until its map place changes
	if r.wFor ~= r.x or r.wForY ~= r.y or r.wMap ~= r.map then
		r.wFor, r.wForY, r.wMap, r.wc = r.x, r.y, r.map, false
		local ok, continent, pos = pcall(C_Map.GetWorldPosFromMapPos, r.map, CreateVector2D(r.x, r.y))
		if ok and pos then
			local px, py = pos.x, pos.y
			if pos.GetXY then px, py = pos:GetXY() end
			if not (isSecret(px) or isSecret(py) or isSecret(continent)) then r.wc, r.wx, r.wy = continent, px, py end
		end
	end
	if r.wc == false or r.wc ~= me.continent then return nil end
	local north, west = r.wx - me.x, r.wy - me.y
	return math.sqrt(north * north + west * west), (math.atan2 or math.atan)(west, north)
end
api.rareDirection = direction
local function yards(r) return (direction(r)) end
api.rareYards = yards

-- the rares listed, nearest first ({ entry, yards } pairs)
function api.raresSpotted()
	local list = {}
	for _, r in pairs(spotted) do list[#list + 1] = { r = r, d = yards(r) or (r.near and 0) or nil } end
	table.sort(list, function(a, b)
		if (a.d ~= nil) ~= (b.d ~= nil) then return a.d ~= nil end
		if a.d and b.d and a.d ~= b.d then return a.d < b.d end
		return (a.r.seen or 0) > (b.r.seen or 0)
	end)
	return list
end

local function distanceText(d, r)
	if d and d > 0 then return ("%d yd"):format(math.floor(d + 0.5)) end
	if r.near then return "nearby" end
	return ""
end

local function buildTag()
	if tag then return tag end
	tag = CreateFrame("Button", "ForeverTrackerPlusRareTag", UIParent)
	tag:SetSize(10, 14)
	tag.text = tag:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	tag.text:SetPoint("RIGHT")
	tag.text:SetJustifyH("RIGHT")
	tag:RegisterForClicks("LeftButtonUp")
	tag:SetScript("OnEnter", function(self)
		local first = self.list and self.list[1]
		if first and api.showNpcPanel then
			api.showNpcPanel(first.r.name, { id = first.r.npcId, kind = "enemy", owner = self })
		end
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
		GameTooltip:AddLine("Rares near your quests", 1, 0.82, 0)
		for _, e in ipairs(self.list or {}) do
			GameTooltip:AddDoubleLine(e.r.name, distanceText(e.d, e.r), 1, 1, 1, 0.8, 0.8, 0.8)
		end
		if first and first.r.x then GameTooltip:AddLine("Click: map waypoint to the nearest.", 0.6, 0.6, 0.6) end
		-- the zone's known rares (RareSpots.lua)
		local _, _, map = playerZone()
		local here = knownHere(map)
		if here and #here > 0 then
			GameTooltip:AddLine(" ")
			GameTooltip:AddLine("Known rares in this zone", 0.75, 0.78, 0.85)
			for i, e in ipairs(here) do
				if i > 10 then GameTooltip:AddLine(("+%d more"):format(#here - 10), 0.6, 0.6, 0.6) break end
				GameTooltip:AddDoubleLine(e[2], (e[3] > 0 and ("level %d"):format(e[3]) or "") .. (e[4] and " elite" or ""),
					0.85, 0.85, 0.85, 0.6, 0.6, 0.6)
			end
		end
		GameTooltip:Show()
	end)
	tag:SetScript("OnLeave", function(self)
		GameTooltip:Hide()
		if api.hideNpcPanel then api.hideNpcPanel(self) end
	end)
	tag:SetScript("OnClick", function(self)
		local first = self.list and self.list[1]
		local r = first and first.r
		if not (r and r.x and r.map and C_Map.SetUserWaypoint and UiMapPoint) then return end
		pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(r.map, r.x, r.y))
		if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
			pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
		end
	end)
	tag:Hide()
	return tag
end

-- the fake rare waypoint ----------------------------------------------------------------------------------------------
local TEX = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\"
local SILVER = { 0.84, 0.88, 0.95 }
local dismissed = {} -- [key] = true: right-clicked away
local arrow, plate
local function waypointOn() return enabled() and db.rareWaypoint ~= false end
local function guidKey(guid)
	local id = npcIdOf(guid)
	return id and ("npc:" .. id) or nil
end

local function savePos(f)
	local point, _, _, x, y = f:GetPoint()
	if point then db.rareArrowPos = { point, math.floor(x + 0.5), math.floor(y + 0.5) } end
end
local function buildArrow()
	if arrow then return arrow end
	arrow = CreateFrame("Button", "ForeverTrackerPlusRareArrow", UIParent)
	arrow:SetSize(56, 56)
	arrow:SetFrameStrata("MEDIUM")
	arrow:SetClampedToScreen(true)
	arrow:SetMovable(true)
	local pos = db.rareArrowPos
	if type(pos) == "table" and type(pos[1]) == "string" then
		arrow:SetPoint(pos[1], UIParent, pos[1], tonumber(pos[2]) or 0, tonumber(pos[3]) or 0)
	else
		arrow:SetPoint("TOP", UIParent, "TOP", 0, -140)
	end
	arrow.glow = arrow:CreateTexture(nil, "BACKGROUND")
	arrow.glow:SetTexture(TEX .. "MarkerGlow")
	arrow.glow:SetBlendMode("ADD")
	arrow.glow:SetSize(80, 80)
	arrow.glow:SetPoint("CENTER")
	arrow.glow:SetVertexColor(SILVER[1], SILVER[2], SILVER[3], 0.55)
	arrow.dir = arrow:CreateTexture(nil, "ARTWORK")
	arrow.dir:SetTexture(TEX .. "DirArrow")
	arrow.dir:SetSize(52, 52)
	arrow.dir:SetPoint("CENTER")
	if arrow.dir.SetDesaturated then arrow.dir:SetDesaturated(true) end
	arrow.dir:SetVertexColor(SILVER[1], SILVER[2], SILVER[3], 1)
	arrow.star = arrow:CreateTexture(nil, "OVERLAY")
	arrow.star:SetTexture(TEX .. "SilverStar")
	arrow.star:SetSize(18, 18)
	arrow.star:SetPoint("CENTER")
	arrow.name = arrow:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	arrow.name:SetPoint("TOP", arrow, "BOTTOM", 0, -2)
	arrow.name:SetTextColor(0.9, 0.92, 0.97)
	arrow.name:SetShadowOffset(1, -1)
	arrow.dist = arrow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	arrow.dist:SetPoint("TOP", arrow.name, "BOTTOM", 0, -2)
	arrow.dist:SetTextColor(0.72, 0.72, 0.72)
	arrow.dist:SetShadowOffset(1, -1)
	arrow:RegisterForDrag("LeftButton")
	arrow:RegisterForClicks("RightButtonUp")
	arrow:SetScript("OnDragStart", function(self) if IsShiftKeyDown and IsShiftKeyDown() then self:StartMoving() end end)
	arrow:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); savePos(self) end)
	arrow:SetScript("OnClick", function(self)
		if self.r and self.r.key then dismissed[self.r.key] = true end
		self:Hide()
		if api.refreshRares then api.refreshRares() end
	end)
	arrow:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:AddLine((self.r and self.r.name or "") .. " (rare)", SILVER[1], SILVER[2], SILVER[3])
		GameTooltip:AddLine("Shift-drag: move the arrow.", 0.6, 0.6, 0.6)
		GameTooltip:AddLine("Right-click: hide it for this rare.", 0.6, 0.6, 0.6)
		GameTooltip:Show()
	end)
	arrow:SetScript("OnLeave", function() GameTooltip:Hide() end)
	-- (3.2.2 speed) your place is read 5 times a second (it is a few calls and tables), your facing 20 times (one
	-- call); the arrow turns and the yards change only when they are different
	local since, posAge = 1, 1
	local worldAngle, turned
	arrow:SetScript("OnUpdate", function(self, dt)
		dt = dt or 0
		since, posAge = since + dt, posAge + dt
		if since < 0.05 then return end
		since = 0
		if posAge >= 0.2 or not worldAngle then
			posAge = 0
			local d, angle = nil, nil
			if self.r then d, angle = direction(self.r) end
			if not d then worldAngle = nil; self:Hide() return end
			worldAngle = angle
			local yd = math.floor(d + 0.5)
			if self.distYd ~= yd then self.distYd = yd; self.dist:SetText(yd .. " yd") end
		end
		local facing = GetPlayerFacing and GetPlayerFacing() or nil
		if facing ~= nil and (isSecret(facing) or type(facing) ~= "number") then facing = nil end
		local a = worldAngle - (facing or 0)
		if api.turnTexture and (not turned or math.abs(a - turned) > 0.005) then turned = a; api.turnTexture(self.dir, a) end
	end)
	arrow.resetTurn = function() since, posAge, worldAngle, turned = 1, 1, nil, nil end
	arrow:SetScript("OnShow", arrow.resetTurn)
	arrow:Hide()
	return arrow
end

-- the rare's nameplate: the silver marker on it
local function dropPlate()
	if plate then plate.frame:Hide(); plate.unit, plate.key = nil, nil end
end
local function onPlate(unit)
	if next(spotted) == nil then return end
	if not (waypointOn() and type(unit) == "string" and C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return end
	local guid = UnitGUID(unit)
	if isSecret(guid) then return end
	local key = guidKey(guid)
	local r = key and spotted[key]
	if not r or dismissed[key] or (UnitIsDead and UnitIsDead(unit)) then return end
	local ok, np = pcall(C_NamePlate.GetNamePlateForUnit, unit)
	if not ok or type(np) ~= "table" or (np.IsForbidden and np:IsForbidden()) then return end
	if not plate then
		if not api.newRareMarker then return end
		plate = { frame = api.newRareMarker() }
	end
	if plate.unit == unit and plate.frame:IsShown() then return end
	local f = plate.frame
	f:ClearAllPoints()
	if not pcall(f.SetPoint, f, "BOTTOM", np, "TOP", 0, 18) then return end
	plate.unit, plate.key = unit, key
	f:Show()
	if f.pop then pcall(f.pop.Stop, f.pop); pcall(f.pop.Play, f.pop) end
end
api.rarePlateUnit = function() return plate and plate.frame:IsShown() and plate.unit or nil end -- (tests)
-- a rare spotted after its nameplate came: look at the nameplates there are
local function scanPlates()
	if not plateScan then return end
	plateScan = false
	if plate and plate.unit or not (C_NamePlate and C_NamePlate.GetNamePlates) then return end
	local ok, list = pcall(C_NamePlate.GetNamePlates)
	if not ok or type(list) ~= "table" then return end
	for _, np in ipairs(list) do
		local unit = type(np) == "table" and (np.namePlateUnitToken or (np.UnitFrame and np.UnitFrame.unit))
		if type(unit) == "string" and not isSecret(unit) then onPlate(unit) end
		if plate and plate.unit then return end
	end
end

-- each refresh: the marker on the nameplate, else the arrow to the nearest rare with a place
local lastMM = false
local function guide(list)
	if not waypointOn() then
		dropPlate()
		if arrow then arrow:Hide() end
		if lastMM and api.minimapPinsSet then lastMM = false; api.minimapPinsSet("rare", nil) end
		return
	end
	if plate and plate.key and (not spotted[plate.key] or dismissed[plate.key]) then dropPlate() end
	scanPlates()
	local target
	for _, e in ipairs(list) do
		local r = e.r
		if r.x and not r.gone and not dismissed[r.key] and e.d then target = r break end
	end
	-- 3.2.2 (idea 9, MinimapPins.lua): the rare on the minimap, a silver star (on the edge when far); set again
	-- only when the rare or its place changes
	local mmFor = target and target.wc and (target.key .. ":" .. tostring(target.wx) .. ":" .. tostring(target.wy)) or false
	if mmFor ~= lastMM and api.minimapPinsSet then
		lastMM = mmFor
		if mmFor then
			target.mm = target.mm or {}
			local e = target.mm
			e.c, e.x, e.y, e.tex, e.size, e.float, e.tip = target.wc, target.wx, target.wy, TEX .. "SilverStar", 16, true,
				(target.name or "") .. " (rare)"
			e.pulse = "raremm" -- 3.2.2 (user): a soft pulse, its own switch (Animations.lua)
			api.minimapPinsSet("rare", { e })
		else
			api.minimapPinsSet("rare", nil)
		end
	end
	if not target or (plate and plate.key == target.key and plate.frame:IsShown()) then
		if arrow then arrow:Hide(); arrow.r = nil end
		return
	end
	buildArrow()
	if arrow.r ~= target or arrow.rKnown ~= target.known then
		arrow.rKnown = target.known
		arrow.r = target
		arrow.name:SetText((target.name or "") .. (target.known and " |cff999999(spawn spot)|r" or ""))
		arrow.distYd = nil
		arrow.resetTurn()
	end
	arrow:Show()
end
api.rareArrow = function() return arrow end -- (tests)

-- the tag on your zone's header (only a zone with tracked quests has one)
local function refresh()
	fresh = false
	forget()
	local list = enabled() and api.raresSpotted() or {}
	pcall(guide, list)
	local label
	if #list > 0 and api.zoneLabelFor then
		local mapName, realName = playerZone()
		label = api.zoneLabelFor(mapName) or api.zoneLabelFor(realName)
	end
	if not label then
		if tag then
			tag:Hide()
			tag.list = nil
		end
	else
		buildTag()
		tag.list = list
		local first = list[1]
		local more = #list > 1 and (" |cffaaaaaa+%d|r"):format(#list - 1) or ""
		local dist = distanceText(first.d, first.r)
		local font, fsize, flags = label:GetFont()
		if tag.font ~= font or tag.fsize ~= fsize or tag.flags ~= flags then
			tag.font, tag.fsize, tag.flags = font, fsize, flags
			tag.text:SetFont(font, fsize, flags)
		end
		local text = ("%s |cffff5722%s|r%s%s"):format(STAR, first.r.name, dist ~= "" and (" |cffcccccc" .. dist .. "|r") or "", more)
		if tag.shownText ~= text then tag.shownText = text; tag.text:SetText(text) end
		tag:SetParent(label:GetParent())
		tag:SetFrameLevel((label:GetParent():GetFrameLevel() or 1) + 5)
		tag:ClearAllPoints()
		-- at the right edge of our list
		tag:SetPoint("BOTTOM", label, "BOTTOM", 0, 0)
		tag:SetPoint("RIGHT", label:GetParent(), "RIGHT", -4, 0)
		tag:SetSize(math.max(tag.text:GetStringWidth() or 10, 10), math.max(tag.text:GetStringHeight() or 12, 12))
		tag:Show()
		if newRare then
			newRare = false
			if api.animPulse then api.animPulse(tag) end
		end
	end
	if ticker and next(spotted) == nil then
		ticker:Cancel()
		ticker = nil
	elseif not ticker and next(spotted) ~= nil and C_Timer and C_Timer.NewTicker then
		ticker = C_Timer.NewTicker(1, refresh)
	end
end
api.refreshRares = refresh

function api.setRareAlert(on)
	db.rareAlert = on and true or false
	if not db.rareAlert then wipe(spotted); dropPlate(); if arrow then arrow:Hide() end end
	refresh()
end
function api.setRareWaypoint(on)
	db.rareWaypoint = on and true or false
	refresh()
end

ns.onLogin[#ns.onLogin + 1] = function()
	db = ns.db
	local f = CreateFrame("Frame")
	for _, e in ipairs({ "VIGNETTES_UPDATED", "VIGNETTE_MINIMAP_UPDATED", "NAME_PLATE_UNIT_ADDED", "PLAYER_TARGET_CHANGED",
		"UPDATE_MOUSEOVER_UNIT", "UNIT_DIED", "ZONE_CHANGED_NEW_AREA", "NAME_PLATE_UNIT_REMOVED" }) do
		pcall(f.RegisterEvent, f, e)
	end
	f:SetScript("OnEvent", ftpTimed("Tracker/Rares", function(_, event, arg)
		if not enabled() then return end
		if event == "VIGNETTES_UPDATED" or event == "VIGNETTE_MINIMAP_UPDATED" then
			scanVignettes()
		elseif event == "NAME_PLATE_UNIT_ADDED" then
			-- (3.2.2 speed) many of these in a city: only a new rare or its nameplate does more than a look
			onUnit(arg)
			if next(spotted) == nil then return end
			local had = plate and plate.unit
			pcall(onPlate, arg)
			if not fresh and (plate and plate.unit) == had then return end
		elseif event == "NAME_PLATE_UNIT_REMOVED" then
			if not (plate and plate.unit == arg) then return end
			dropPlate()
		elseif event == "PLAYER_TARGET_CHANGED" or event == "UPDATE_MOUSEOVER_UNIT" then
			onUnit(event == "PLAYER_TARGET_CHANGED" and "target" or "mouseover")
			if not fresh then return end
		elseif event == "UNIT_DIED" then
			if not next(spotted) or isSecret(arg) then return end
			forget(arg)
		elseif event == "ZONE_CHANGED_NEW_AREA" then
			wipe(spotted)
		end
		refresh()
	end))
end
