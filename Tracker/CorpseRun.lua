-- ForeverTrackerPlus: corpse run helper (3.2, user idea 31).
-- While you are a ghost, a small window (3.2.4: in the settings window's look) shows an arrow to your corpse, the yards and about how long the run takes at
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
	if level < 11 then return "Spirit healer: no sickness below level 11; 25 % durability" end
	local minutes = math.min(level - 10, 10)
	return ("Spirit healer: %d min of resurrection sickness and 25 %% durability"):format(minutes)
end
api.corpseHealerText = healerText -- (tests)

local function runText(yards, speed)
	speed = (type(speed) == "number" and speed > 0) and speed or GHOST_SPEED
	return ("Your corpse: |cffffffff%d yd|r  (about %d s)"):format(math.floor(yards + 0.5), math.ceil(yards / speed))
end
api.corpseRunText = runText -- (tests)

-- 3.2.4 (user: "Beautify the corpse helper"): the settings window's look (api.themeKit): a dark brown window with a
-- bronze edge, a title strip with the skull, the arrow in a round dark dial with a bronze ring, the
-- yards large, the status in colour, and a gold bar that runs down while you wait to come back.
local FALLBACK = { window = { 0.086, 0.071, 0.055 }, edge = { 0.29, 0.243, 0.184 }, titleTop = { 0.176, 0.153, 0.122 },
	titleBottom = { 0.102, 0.082, 0.067 }, titleLine = { 0.247, 0.204, 0.157 }, headText = { 0.949, 0.902, 0.784 },
	panel = { 0.059, 0.047, 0.039 }, subLabel = { 0.6, 0.573, 0.522 }, label = { 0.86, 0.83, 0.77 },
	on = { 0.788, 0.635, 0.29 }, track = { 0.082, 0.067, 0.051 }, trackEdge = { 0.302, 0.255, 0.2 } }
local GREEN, WAIT = { 0.4, 0.9, 0.45 }, { 1, 0.7, 0.3 }
local TEX = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\"
local TITLE_H, DIAL, LEFT = 20, 54, 78

-- a round texture, trilinear (CircleHD as the settings window's circles)
local function disc(f, layer, sub, file, size, c, a)
	local t = f:CreateTexture(nil, layer, nil, sub)
	if not pcall(t.SetTexture, t, TEX .. file, "CLAMP", "CLAMP", "TRILINEAR") then t:SetTexture(TEX .. file) end
	t:SetSize(size, size)
	if c then t:SetVertexColor(c[1], c[2], c[3], a or 1) end
	return t
end

local function build()
	local kit = api.themeKit
	local C = kit and kit.C or FALLBACK
	local f = CreateFrame("Frame", "ForeverTrackerPlusCorpseRun", UIParent)
	f:SetSize(260, 96)
	f:SetPoint("TOP", 0, -170)
	f:SetFrameStrata("MEDIUM")
	f:EnableMouse(true)
	f:SetMovable(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	-- the window: the dark body, a bronze edge (3.2.4, user: no soft shadow)
	local body = f:CreateTexture(nil, "BACKGROUND", nil, -7)
	body:SetAllPoints()
	body:SetColorTexture(C.window[1], C.window[2], C.window[3], 0.94)
	if kit and kit.border then kit.border(f, C.edge, 1, "BORDER") end
	-- the title strip: a soft gradient, the skull, "Corpse run", a thin line under it
	local strip = f:CreateTexture(nil, "BACKGROUND", nil, -6)
	strip:SetPoint("TOPLEFT", 1, -1)
	strip:SetPoint("TOPRIGHT", -1, -1)
	strip:SetHeight(TITLE_H)
	if kit and kit.gradient then kit.gradient(strip, C.titleTop, C.titleBottom)
	else strip:SetColorTexture(C.titleTop[1], C.titleTop[2], C.titleTop[3], 1) end
	local line = f:CreateTexture(nil, "BORDER")
	line:SetPoint("TOPLEFT", strip, "BOTTOMLEFT")
	line:SetPoint("TOPRIGHT", strip, "BOTTOMRIGHT")
	line:SetHeight(1)
	line:SetColorTexture(C.titleLine[1], C.titleLine[2], C.titleLine[3], 1)
	f.skull = f:CreateTexture(nil, "ARTWORK")
	f.skull:SetTexture(TEX .. "Skull")
	f.skull:SetSize(13, 13)
	f.skull:SetPoint("LEFT", strip, "LEFT", 7, 0)
	f.skull:SetVertexColor(C.headText[1], C.headText[2], C.headText[3], 0.9)
	f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	f.title:SetPoint("LEFT", f.skull, "RIGHT", 5, 0)
	f.title:SetText("Corpse run")
	f.title:SetTextColor(C.headText[1], C.headText[2], C.headText[3])
	-- the dial: a gold ring, a bronze ring, the dark face, the arrow on it (no shadow)
	local dialAt = { "TOPLEFT", f, "TOPLEFT", 12, -(TITLE_H + 10) }
	f.dial = CreateFrame("Frame", nil, f)
	f.dial:SetSize(DIAL, DIAL)
	f.dial:SetPoint(unpack(dialAt))
	disc(f.dial, "BORDER", 0, "CircleHD", DIAL, C.on, 0.85):SetPoint("CENTER")
	disc(f.dial, "BORDER", 1, "CircleHD", DIAL - 3, C.edge, 1):SetPoint("CENTER")
	disc(f.dial, "ARTWORK", 0, "CircleHD", DIAL - 5, C.panel, 1):SetPoint("CENTER")
	-- 3.2 (user): close enough to come back: a gold glow pulses behind the arrow (Animations.lua animCorpseGlow)
	f.glow = f.dial:CreateTexture(nil, "ARTWORK", nil, 1)
	f.glow:SetTexture(TEX .. "MarkerGlow")
	f.glow:SetBlendMode("ADD")
	f.glow:SetVertexColor(1, 0.82, 0.25, 1)
	f.glow:SetSize(DIAL + 22, DIAL + 22)
	f.glow:SetPoint("CENTER")
	f.glow:Hide()
	f.arrow = f.dial:CreateTexture(nil, "OVERLAY")
	f.arrow:SetSize(DIAL - 14, DIAL - 14)
	f.arrow:SetPoint("CENTER")
	f.arrow:SetTexture(ARROW)
	-- the text: the yards large, about how long in grey; the status; the bar; the spirit healer in grey
	f.yards = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
	f.yards:SetPoint("TOPLEFT", f, "TOPLEFT", LEFT, -(TITLE_H + 10))
	f.yards:SetJustifyH("LEFT")
	f.eta = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	f.eta:SetPoint("BOTTOMLEFT", f.yards, "BOTTOMRIGHT", 6, 1)
	f.eta:SetTextColor(C.subLabel[1], C.subLabel[2], C.subLabel[3])
	f.line2 = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	f.line2:SetPoint("TOPLEFT", f.yards, "BOTTOMLEFT", 0, -5)
	f.line2:SetJustifyH("LEFT")
	f.bar = CreateFrame("Frame", nil, f)
	f.bar:SetHeight(5)
	f.bar:SetPoint("TOPLEFT", f.line2, "BOTTOMLEFT", 0, -5)
	f.bar:SetPoint("RIGHT", f, "RIGHT", -14, 0)
	local track = f.bar:CreateTexture(nil, "BACKGROUND")
	track:SetAllPoints()
	track:SetColorTexture(C.track[1], C.track[2], C.track[3], 1)
	if kit and kit.border then kit.border(f.bar, C.trackEdge, 1, "BORDER") end
	f.fill = f.bar:CreateTexture(nil, "ARTWORK")
	f.fill:SetPoint("TOPLEFT")
	f.fill:SetPoint("BOTTOMLEFT")
	f.fill:SetWidth(1)
	f.fill:SetColorTexture(C.on[1], C.on[2], C.on[3], 1)
	f.bar:Hide()
	f.line3 = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	f.line3:SetJustifyH("LEFT")
	f.line3:SetTextColor(C.subLabel[1], C.subLabel[2], C.subLabel[3])
	local function colour(fs, c) fs:SetTextColor(c[1], c[2], c[3]) end
	local since, longest = 1, 0
	f:SetScript("OnUpdate", function(self, dt)
		since = since + (dt or 0)
		if since < 0.1 then return end
		since = 0
		local yards, angle = corpseDirection()
		local why = angle
		if yards then
			local facing = GetPlayerFacing and GetPlayerFacing() or nil
			if facing ~= nil and (isSecret(facing) or type(facing) ~= "number") then facing = nil end
			if api.turnTexture then api.turnTexture(self.arrow, angle - (facing or 0)) end
			self.arrow:Show()
			local speed = GetUnitSpeed and GetUnitSpeed("player")
			speed = (type(speed) == "number" and not isSecret(speed) and speed > 0) and speed or GHOST_SPEED
			self.yards:SetText(("%d yd"):format(math.floor(yards + 0.5)))
			self.eta:SetText(("about %d s"):format(math.ceil(yards / speed)))
		else
			self.arrow:Hide()
			self.yards:SetText(why == "you" and "No position here" or "Corpse not on this map")
			self.eta:SetText("")
		end
		if api.animCorpseGlow then api.animCorpseGlow(self.glow, yards ~= nil and yards < 40) end
		local delay = GetCorpseRecoveryDelay and GetCorpseRecoveryDelay() or 0
		if type(delay) ~= "number" or isSecret(delay) then delay = 0 end
		if delay > 0 then
			-- the gold bar runs down from the longest wait seen this death
			if delay > longest then longest = delay end
			self.line2:SetText(("You can come back in %d s"):format(math.ceil(delay)))
			colour(self.line2, WAIT)
			local w = (self.bar:GetWidth() or 0) * delay / longest
			self.fill:SetWidth(math.max(1, w))
			self.bar:Show()
		else
			longest = 0
			self.bar:Hide()
			if yards and yards < 40 then
				self.line2:SetText("Close enough: come back to life")
				colour(self.line2, GREEN)
			else
				self.line2:SetText("Run to your corpse to come back to life")
				colour(self.line2, C.label)
			end
		end
		self.line3:ClearAllPoints()
		self.line3:SetPoint("TOPLEFT", self.bar:IsShown() and self.bar or self.line2, "BOTTOMLEFT", 0, -6)
		self.line3:SetText(healerText(UnitLevel and UnitLevel("player")))
		-- 3.2 (user: "text also exceeds the box"): the box is as wide as its longest line
		local function sw(fs) local v = fs.GetStringWidth and fs:GetStringWidth(); return type(v) == "number" and v or 0 end
		local widest = math.max(sw(self.yards) + 6 + sw(self.eta), sw(self.line2), sw(self.line3))
		local want = math.max(240, math.ceil(widest) + LEFT + 16)
		if math.abs((self:GetWidth() or 0) - want) > 1 then self:SetWidth(want) end
		local height = self.bar:IsShown() and 106 or 96
		if math.abs((self:GetHeight() or 0) - height) > 0.5 then self:SetHeight(height) end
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
	local want = db and db.corpseRun ~= false and ghost and not inPvp() and true or false
	if want and not frame then build() end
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
	k.help("as a ghost: an arrow to your corpse with the yards and the time, when you can come back, and what the spirit healer costs. Not in battlegrounds and arenas")
end
