-- R106-101: rares near your quests (user picked the idea): a rare spotted in your zone, while that zone has
-- tracked quests, shows as a tag at the right end of its zone header: "★ Mother Fang 120 yds" (the nearest; "+N" for
-- more). Hover: its 3D model panel (NpcPanel.lua) and a tooltip with every rare spotted; click: a map waypoint to it
-- (when its place is known). Option: Quest list > "Rares near your quests" (db.rareAlert, on by default).
-- Spotted: the map's vignettes (C_VignetteInfo: a "kill" vignette, with its place on the map) and any unit you see
-- (nameplate, target, mouseover) whose classification is rare or rare elite. Gone: dead, or not seen for 2 minutes.
-- This needs no other addon.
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
local TEX = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\"
local SILVER = { 0.84, 0.88, 0.95 }
local RARE = { rare = true, rareelite = true }

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function enabled() return db and db.rareAlert ~= false end
api.rareAlertOn = enabled

local spotted = {} -- [key] = { name, npcId, guid, map, x, y, live, seen, vignette, vmap }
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
-- 3.2.2 (user picked idea 1): Forever's known rares (RareSpots.lua): the tag's tooltip lists the zone's.
-- 3.3.3 (user: "The rare arrow should point to the rare's unit location, not the spawn location"): a rare's place is
-- never a spawn spot any more. It is its vignette's place, read again each time it is used, so it follows a walking
-- rare (r.live). The game gives addons no place for a nameplate or a target (UnitPosition: you and your group only):
-- a rare with no vignette gets the place where you last saw it, which is where you stood ("(last seen)").
local function readXY(pos)
	if not pos then return nil end
	local x, y = pos.x, pos.y
	if pos.GetXY then x, y = pos:GetXY() end
	if isSecret(x) or isSecret(y) or type(x) ~= "number" or type(y) ~= "number" then return nil end
	return x, y
end
-- the vignette's place now; false when the game does not tell it
local function readLive(r)
	if not (r.vignette and not r.gone and r.vmap and C_VignetteInfo and C_VignetteInfo.GetVignettePosition) then return false end
	local ok, pos = pcall(C_VignetteInfo.GetVignettePosition, r.vignette, r.vmap)
	local x, y = readXY(ok and pos)
	if not x then return false end
	r.map, r.x, r.y, r.seen = r.vmap, x, y, GetTime()
	return true
end
-- you see it now, and no vignette tells its place: where you stand
local function placeHere(r)
	r.live = readLive(r)
	if r.live then return end
	local _, _, map = playerZone()
	if not (map and C_Map.GetPlayerMapPosition) then return end
	local ok, pos = pcall(C_Map.GetPlayerMapPosition, map, "player")
	local x, y = readXY(ok and pos)
	if x then r.map, r.x, r.y = map, x, y end
end
local zoneList, zoneListFor
-- the known rares of a map ({ name, level, elite }), kept for that map
local function knownHere(map)
	if zoneListFor ~= map then
		zoneListFor, zoneList = map, false
		local seen = {} -- (the data can have a rare in two rows: listed once)
		for _, r in ipairs((ns.rareSpots or {})[map] or {}) do
			if not seen[r[1]] then
				seen[r[1]] = true
				zoneList = zoneList or {}
				zoneList[#zoneList + 1] = r
			end
		end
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
		spotted[key] = entry
		newRare, fresh, plateScan = true, true, true
		announce(entry.name)
	end
	return spotted[key]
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
	placeHere(remember("npc:" .. id, { name = name, npcId = id, guid = guid, seen = GetTime(), near = true, gone = false }))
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
			local entry = { name = info.name, npcId = id, seen = GetTime(), vmap = map, vignette = vguid, gone = false }
			local og = info.objectGUID
			if type(og) == "string" and not isSecret(og) then entry.guid = og end
			if type(entry.name) == "string" and not isSecret(entry.name) then
				local r = remember(key, entry)
				r.live = readLive(r)
				seenNow[key] = true
			end
		elseif type(atlas) == "string" and not isSecret(atlas) and info.isDead then
			local id = npcIdOf(info.objectGUID)
			local key = id and ("npc:" .. id) or ("v:" .. tostring(info.vignetteID or vguid))
			spotted[key] = nil
		end
	end
	-- a rare from a vignette that is no longer there: its waypoint goes (it stays on the tag until forgotten)
	for key, r in pairs(spotted) do
		if r.vignette and not seenNow[key] then r.gone, r.live, r.vignette = true, false, nil end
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
	if r.vignette then r.live = readLive(r) end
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
	if d and d > 0 then return ("%d yds"):format(math.floor(d + 0.5)) end
	if r.near then return "nearby" end
	return ""
end

-- 3.3.4: the zone header line can be too full for the tag (the turn-ins, "Explored 7/12"): our tracker
-- then keeps a line under the header for it (Own/Frame.lua). The room it asks for: the longest name listed and four
-- digits of yards, so walking does not lay the list out again; nil when the zone has no rare
local SUFFIX = " 9999 yds"
local ruler
local function widthOf(text, font, size, flags)
	if not ruler then ruler = UIParent:CreateFontString(nil, "OVERLAY", "ForeverTrackerPlusFirstFont"); ruler:Hide() end
	if font then ruler:SetFont(font, size, flags) end
	ruler:SetText(text)
	return ruler:GetStringWidth() or 0
end
local tagFor, tagName, tagMore -- the zone, the longest name and "+N or not" the list was last laid out with
function api.rareTagWidth(zone, font, size, flags)
	if not tagName or (zone ~= tagFor[1] and zone ~= tagFor[2]) then return nil end
	return widthOf(STAR .. " " .. tagName .. SUFFIX .. (tagMore and " +9" or ""), font, size, flags)
end
-- the list changed in a way that needs other room: our tracker lays itself out again (next frame)
local function noteRoom(list)
	local name
	for _, e in ipairs(list) do
		local n = e.r.name
		if type(n) == "string" and (not name or #n > #name or (#n == #name and n < name)) then name = n end
	end
	local mapName, realName = playerZone()
	local more = #list > 1
	if name == tagName and more == (tagMore or false) and (not name or (tagFor[1] == mapName and tagFor[2] == realName)) then return end
	tagFor, tagName, tagMore = { mapName, realName }, name, more
	if api.ownMarkDirty then api.ownMarkDirty() end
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
		self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
		local list = self.list or {}
		local decor = first and api.tipDecor and api.tipDecor(GameTooltip)
		if decor then
			-- the nearest one: its star in a round picture, its name and yards; then the others
			local room = decor:room(38, 1)
			GameTooltip:AddDoubleLine(room .. first.r.name, distanceText(first.d, first.r), 0.95, 0.9, 0.78, 0.96, 0.78, 0.33)
			decor:icon(TEX .. "SilverStar", 32, SILVER, 1)
			if first.r.x then GameTooltip:AddLine(room .. "Click: map waypoint", 0.56, 0.75, 0.94)
			else GameTooltip:AddLine(room .. "Rares near your quests", 0.64, 0.6, 0.54) end
		else
			GameTooltip:AddLine("Rares near your quests", 1, 0.82, 0)
		end
		for i = decor and 2 or 1, #list do
			local e = list[i]
			GameTooltip:AddDoubleLine(e.r.name, distanceText(e.d, e.r), 1, 1, 1, 0.8, 0.8, 0.8)
		end
		if not decor and first and first.r.x then GameTooltip:AddLine("Click: map waypoint to the nearest.", 0.6, 0.6, 0.6) end
		-- the zone's known rares (RareSpots.lua)
		local _, _, map = playerZone()
		local here = knownHere(map)
		if here and #here > 0 then
			GameTooltip:AddLine(" ")
			if decor then decor:rule() end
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
		pcall(root.setPin, r.map, r.x, r.y) -- (3.3.4: in a fight the game blocks it: it waits for the end)
	end)
	tag:Hide()
	return tag
end

-- the fake rare waypoint ----------------------------------------------------------------------------------------------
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
		self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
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
			if self.distYd ~= yd then self.distYd = yd; self.dist:SetText(yd .. " yds") end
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

-- the rare whose nameplate or target you have: still in sight, so its place is new; dead: off the list
local function look(unit)
	if not (unit and UnitExists(unit)) then return end
	local key = guidKey(UnitGUID(unit))
	local r = key and spotted[key]
	if not r then return end
	local dead = UnitIsDead(unit)
	if isSecret(dead) then return end
	if dead then spotted[key] = nil return end
	r.seen, r.gone = GetTime(), false
	placeHere(r)
end
local function inSight()
	if next(spotted) == nil then return end
	pcall(look, plate and plate.unit)
	pcall(look, "target")
end

-- each refresh: the marker on the nameplate, else the arrow to the nearest rare with a place
local lastMM = false
local BESIDE = 20 -- yards: a last seen place this close says nothing (it is where you stand)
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
		if r.x and not r.gone and not dismissed[r.key] and e.d then
			if r.live or e.d >= BESIDE then target = r break end
			if plate and plate.key == r.key then break end -- (you are with it: no arrow to another one)
		end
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
	if arrow.r ~= target or arrow.rLive ~= target.live then
		arrow.rLive = target.live
		arrow.r = target
		arrow.name:SetText((target.name or "") .. (target.live and "" or " |cff999999(last seen)|r"))
		arrow.distYd = nil
		arrow.resetTurn()
	end
	arrow:Show()
end
api.rareArrow = function() return arrow end -- (tests)

-- the tag on your zone's header (only a zone with tracked quests has one)
local function refresh()
	fresh = false
	inSight()
	forget()
	local list = enabled() and api.raresSpotted() or {}
	pcall(guide, list)
	noteRoom(list)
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
		local more = #list > 1 and (" |cffb0a898+%d|r"):format(#list - 1) or ""
		local dist = distanceText(first.d, first.r)
		local font, fsize, flags = label:GetFont()
		if tag.font ~= font or tag.fsize ~= fsize or tag.flags ~= flags then
			tag.font, tag.fsize, tag.flags = font, fsize, flags
			tag.text:SetFont(font, fsize, flags)
		end
		dist = dist ~= "" and (" |cfff2e6c8" .. dist .. "|r") or ""
		local text = ("%s |cffff8a5c%s|r%s%s"):format(STAR, first.r.name, dist, more)
		-- never over the header's other texts: without the name when it does not fit, else the star alone (all of it is in
		-- the tooltip; Own/Frame.lua says how much room there is and whether the tag has its own line)
		local room, below, fold = rawget(label, "ftpRareRoom"), rawget(label, "ftpRareBelow"), rawget(label, "ftpFoldW")
		if type(room) == "number" and widthOf(text, font, fsize, flags) > room then
			text = STAR .. dist .. more
			if widthOf(text, font, fsize, flags) > room then text = STAR end
		end
		if tag.shownText ~= text then tag.shownText = text; tag.text:SetText(text) end
		tag:SetParent(label:GetParent())
		tag:SetFrameLevel((label:GetParent():GetFrameLevel() or 1) + 5)
		tag:ClearAllPoints()
		-- at the right edge of our list (left of a folded zone's "+")
		if below then tag:SetPoint("TOP", label, "BOTTOM", 0, -1) else tag:SetPoint("BOTTOM", label, "BOTTOM", 0, 0) end
		tag:SetPoint("RIGHT", label:GetParent(), "RIGHT", -4 - (tonumber(fold) or 0), 0)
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
		ticker = C_Timer.NewTicker(1, ftpTimed("Tracker/Rares timer", refresh))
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
			inSight()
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
