-- ForeverTrackerPlus: corpse run helper (3.2, user idea 31).
-- While you are a ghost, a small window shows an arrow to your corpse, the yards and about how long the run takes at
-- your speed now; when you are close, how long until you can come back (GetCorpseRecoveryDelay); and what the spirit
-- healer costs (resurrection sickness from level 11: 1 minute for each level over 10, at most 10; 25 % durability).
-- The corpse: C_DeathInfo.GetCorpseMapPosition on the map you are on; turned to world yards as the quest arrows are
-- (ZoneSort.lua api.mapToWorld, Extras.lua api.turnTexture, the same DirArrow image).
-- Option: Helpers > Corpse run (db.corpseRun, on by default).
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api

local ARROW = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\DirArrow"
local GHOST_SPEED = 7 * 1.25 -- (yards a second, when the game gives none)
local frame

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end

local function xy(pos)
	if type(pos) ~= "table" then return nil end
	local x, y = pos.x, pos.y
	if pos.GetXY then x, y = pos:GetXY() end
	if isSecret(x) or isSecret(y) or type(x) ~= "number" or type(y) ~= "number" or (x == 0 and y == 0) then return nil end
	return x, y
end

-- where the corpse is from you: yards, world angle (atan2 of west over north, as GetPlayerFacing); nil and why
-- ("you": the game gives no position for you here, "corpse": none for the corpse on your map)
-- 3.2 (user: "it says my corpse is not on the map, but it is", Warsong Gulch): both read on the map you are on and
-- measured with the map's size in yards (C_Map.GetMapWorldSize), which also works in battlegrounds and instances;
-- the world position (ZoneSort.lua api.mapToWorld) only when the size is not known
local function corpseDirection()
	local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
	if not map or isSecret(map) then return nil, "you" end
	local okP, ppos = pcall(C_Map.GetPlayerMapPosition, map, "player")
	local px, py = xy(okP and ppos)
	if not px then return nil, "you" end
	if not (C_DeathInfo and C_DeathInfo.GetCorpseMapPosition) then return nil, "corpse" end
	local okC, cpos = pcall(C_DeathInfo.GetCorpseMapPosition, map)
	local cx, cy = xy(okC and cpos)
	if not cx then return nil, "corpse" end
	local north, west
	local okS, w, h = pcall(function() return C_Map.GetMapWorldSize(map) end)
	if okS and type(w) == "number" and type(h) == "number" and w > 0 and h > 0 and not isSecret(w) then
		north, west = (py - cy) * h, (px - cx) * w -- map x grows east, map y grows south
	elseif api.mapToWorld then
		local c1, x1, y1 = api.mapToWorld(map, px, py)
		local c2, x2, y2 = api.mapToWorld(map, cx, cy)
		if not c1 or c1 ~= c2 then return nil, "corpse" end
		north, west = x2 - x1, y2 - y1
	else
		return nil, "corpse"
	end
	return math.sqrt(north * north + west * west), (math.atan2 or math.atan)(west, north)
end
api.corpseDirection = corpseDirection -- (tests)

-- what the spirit healer costs at your level (one line)
local function healerText(level)
	level = tonumber(level) or 1
	if level < 11 then return "Spirit healer: no sickness below level 11, 25% durability" end
	local minutes = math.min(level - 10, 10)
	return ("Spirit healer: %d min sick, 25%% durability"):format(minutes)
end
api.corpseHealerText = healerText -- (tests)

local function runText(yards, speed)
	speed = (type(speed) == "number" and speed > 0) and speed or GHOST_SPEED
	return ("Your corpse: |cffffffff%d yds|r  (about %d s)"):format(math.floor(yards + 0.5), math.ceil(yards / speed))
end
api.corpseRunText = runText -- (tests)

-- 3.3.4 (the "Trail" look the user picked): a slim strip of the alerts family (LevelBanner.lua api.alertStrip): the arrow
-- in the round seal, what to do on top in its colour, the yards large in gold, the trail to your tombstone (full = you
-- are there; its length is the farthest you were this death), the spirit healer and about how long under it, and a thin
-- gold bar at the bottom that runs down while you wait to come back.
local GREEN, WAIT = { 0.4, 0.9, 0.45 }, { 1, 0.7, 0.3 }
local TEX = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\"
local WIDTH = 340

local function build()
	if not api.alertStrip then return nil end -- (no toolkit)
	local T = api.trail
	local put, C = api.alertPut, T.C
	local f = CreateFrame("Frame", "ForeverTrackerPlusCorpseRun", UIParent)
	f:SetPoint("TOP", 0, -170)
	f:SetFrameStrata("MEDIUM")
	f:EnableMouse(true)
	f:SetMovable(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	api.alertStrip(f, { width = WIDTH, trail = true, goal = TEX .. "Tombstone" })
	f.line2, f.yards, f.line3, f.eta = f.title, f.big, f.sub, f.right
	f.seal:Look({ color = C.gold, glow = 0.3 })
	-- 3.2 (user): close enough to come back: a gold glow pulses behind the arrow (Animations.lua animCorpseGlow)
	f.glow = f.seal:CreateTexture(nil, "ARTWORK", nil, 1)
	f.glow:SetTexture(TEX .. "MarkerGlow")
	f.glow:SetBlendMode("ADD")
	f.glow:SetVertexColor(1, 0.82, 0.25, 1)
	f.glow:SetSize(76, 76)
	f.glow:SetPoint("CENTER")
	f.glow:Hide()
	f.arrow = f.seal:CreateTexture(nil, "OVERLAY")
	f.arrow:SetSize(40, 40)
	f.arrow:SetPoint("CENTER")
	f.arrow:SetTexture(ARROW)
	f.bar = T.bar(f.content, 2)
	f.bar:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 72, 3)
	f.bar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 3)
	f.fill = f.bar.fill
	f.bar:Hide()
	local function colour(fs, c) fs:SetTextColor(c[1], c[2], c[3]) end
	local since, longest, farthest = 1, 0, 0
	f:SetScript("OnShow", function() since, longest, farthest = 1, 0, 0 end) -- (a new death: a new trail)
	f:SetScript("OnUpdate", function(self, dt)
		since = since + (dt or 0)
		if since < 0.1 then return end
		since = 0
		local yards, angle = corpseDirection()
		local why, changed = angle, false
		if yards then
			local facing = GetPlayerFacing and GetPlayerFacing() or nil
			if facing ~= nil and (isSecret(facing) or type(facing) ~= "number") then facing = nil end
			if api.turnTexture then api.turnTexture(self.arrow, angle - (facing or 0)) end
			self.arrow:Show()
			local speed = GetUnitSpeed and GetUnitSpeed("player")
			speed = (type(speed) == "number" and not isSecret(speed) and speed > 0) and speed or GHOST_SPEED
			changed = put(self.yards, ("%d yds"):format(math.floor(yards + 0.5)))
			changed = put(self.eta, ("about %d s"):format(math.ceil(yards / speed))) or changed
			if yards > farthest then farthest = yards end
		else
			self.arrow:Hide()
			changed = put(self.yards, "")
			changed = put(self.eta, why == "you" and "no position here" or "corpse not on this map") or changed
		end
		if api.animCorpseGlow then api.animCorpseGlow(self.glow, yards ~= nil and yards < 40) end
		local delay = GetCorpseRecoveryDelay and GetCorpseRecoveryDelay() or 0
		if type(delay) ~= "number" or isSecret(delay) then delay = 0 end
		if delay > 0 then
			-- the gold bar runs down from the longest wait seen this death
			if delay > longest then longest = delay end
			changed = put(self.line2, ("You can come back in %d s"):format(math.ceil(delay))) or changed
			colour(self.line2, WAIT)
			self.bar:Show()
			self.bar:Set(delay / longest, C.big)
		else
			longest = 0
			self.bar:Hide()
			if yards and yards < 40 then
				changed = put(self.line2, "Close enough: come back to life") or changed
				colour(self.line2, GREEN)
			else
				changed = put(self.line2, "Run to your corpse") or changed
				colour(self.line2, C.head)
			end
		end
		changed = put(self.line3, healerText(UnitLevel and UnitLevel("player"))) or changed
		-- 3.2 (user: "text also exceeds the box"): the strip is as wide as its longest line
		if changed then self:Fit(WIDTH) end
		self.trail:Set(yards and farthest > 0 and 1 - yards / farthest or nil)
	end)
	f:Hide()
	frame = f
	return f
end

-- 3.2.4 (user: "don't show it in battlegrounds"): a battleground or an arena has its own spirit healers and timers
local function inPvp()
	if not IsInInstance then return false end
	local _, kind = IsInInstance()
	return kind == "pvp" or kind == "arena"
end
api.corpseInPvp = inPvp -- (tests)

local function update()
	local db = ns.db
	local ghost = UnitIsGhost and UnitIsGhost("player")
	if isSecret(ghost) then ghost = false end
	-- 3.3.4: a Hardcore character cannot come back, so there is no run
	local want = db and db.corpseRun ~= false and ghost and not inPvp() and not (api.hardcore and api.hardcore()) and true or false
	if want and not frame then build() end -- (3.3.4: a strip of the alerts family)
	if frame then frame:SetShown(want) end
end
api.updateCorpseRun = update

local events = CreateFrame("Frame")
events:SetScript("OnEvent", ftpTimed("Tracker/CorpseRun", function()
	if C_Timer and C_Timer.After then C_Timer.After(0.2, update) else update() end
end))
ns.onLogin[#ns.onLogin + 1] = function()
	for _, e in ipairs({ "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" }) do
		pcall(events.RegisterEvent, events, e)
	end
	update()
end

-- /ftp corpse: what the game gives here (to learn why no arrow shows)
if api.addSlash then
	api.addSlash("corpse", "what the game reports for the corpse arrow here", function(_, say)
		local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
		local function show(v) return isSecret(v) and "secret" or tostring(v) end
		local okP, p = pcall(C_Map.GetPlayerMapPosition, map, "player")
		local okC, c = pcall(function() return C_DeathInfo.GetCorpseMapPosition(map) end)
		local okS, w, h = pcall(function() return C_Map.GetMapWorldSize(map) end)
		say(("map %s; you %s; corpse %s; map size %s x %s"):format(show(map),
			okP and type(p) == "table" and (show(p.x) .. ", " .. show(p.y)) or "none",
			okC and type(c) == "table" and (show(c.x) .. ", " .. show(c.y)) or "none",
			okS and show(w) or "?", okS and show(h) or "?"))
		local yards, why = corpseDirection()
		say(yards and ("corpse %d yards away"):format(yards) or ("no arrow: " .. tostring(why)))
	end)
end

api.pageDeclarers = api.pageDeclarers or {}
api.pageDeclarers[#api.pageDeclarers + 1] = function(k)
	local db = ns.db
	k.page("corpserun", "quests", "Corpse run")
	k.pageByKey.corpserun.cardTitle = "When you die"
	k.check("Corpse run helper", function() return db.corpseRun ~= false end,
		function(v) db.corpseRun = v and true or false; update() end)
	k.help("as a ghost: an arrow to your corpse with the yards and the time, when you can come back, and what the spirit healer costs. Not in battlegrounds and arenas, and not for Hardcore characters")
end
