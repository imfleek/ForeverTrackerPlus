-- 3.3.4 (user: "The character model in the gear finder section looks out of place"): your character on the Gear Finder's
-- sheet. A ModelScene tells the character's height, so the camera stands exactly where the feet are on the floor (FEET
-- above the frame's lower edge) and the head is under the score, for every race. Warm light, as the window's colours.
-- The game's dressing model (DressUpModel, its feet at an unknown height) only when the scene cannot show you.
local _, root = ...
local ns = root.tracker
local api = ns.api
local FEET, HEAD = 26, 6 -- the room under the feet and over the head
local FOV, PROBE, WAIT = 0.6, 6, 3 -- the camera's angle, the distance it measures at, seconds before the old model
api.dollFeet = FEET

local function num(v) return type(v) == "number" and v == v and not (issecretvalue and issecretvalue(v)) end
-- the camera: dist yards in front of you at height z, looking straight at you
local function camera(sc, dist, z)
	sc:SetCameraPosition(dist, 0, z)
	sc:SetCameraOrientationByAxisVectors(-1, 0, 0, 0, 1, 0, 0, 0, 1)
	if sc.SetCameraNearClip then sc:SetCameraNearClip(math.max(dist - 3, 0.2)) end
	if sc.SetCameraFarClip then sc:SetCameraFarClip(dist + 12) end
end
-- how many pixels a yard has at one yard's distance, in a frame h high (measured: the game's angle may be the
-- frame's height or its diagonal); the camera must stand at PROBE yards and 1 yard high
local function measure(sc, h)
	local plain = h / 2 / math.tan(FOV / 2)
	if type(sc.Project3DPointTo2D) ~= "function" then return plain end
	local ok, _, mid = pcall(sc.Project3DPointTo2D, sc, 0, 0, 1)
	local ok2, _, low = pcall(sc.Project3DPointTo2D, sc, 0, 0, 0)
	if not (ok and ok2 and num(mid) and num(low)) or mid <= 0 then return plain end
	local k = math.abs(mid - low) * (h / 2 / mid) * PROBE
	return k > plain * 0.3 and k < plain * 3 and k or plain
end
-- the distance and height of the camera for a character tall yards high; k: measure()
function api.dollCamera(k, h, tall)
	local px = math.max(h - FEET - HEAD, 40) / tall -- (pixels a yard)
	return k / px, (h / 2 - FEET) / px
end

-- 3.3.6 (user: "The character model skin texture looks messed up": the mouth hung open, no eyes): the body stays in its raw
-- pose until it is told to stand (animation 0), as the game's own scenes do (ModelSceneActorMixin). load: with the form
-- and the weapon as on the game's character sheet (ModelSceneUtil.SetPlayerActor)
local function stand(actor)
	if actor.SetAnimation then pcall(actor.SetAnimation, actor, 0, 0, 1) end
end
local function load(actor)
	local sheathed, native = false, true
	if GetSheathState then
		local ok, s = pcall(GetSheathState)
		sheathed = ok and num(s) and s == 1 or false
	end
	if C_PlayerInfo and C_PlayerInfo.GetAlternateFormInfo then
		local ok, _, other = pcall(C_PlayerInfo.GetAlternateFormInfo)
		if ok and not (issecretvalue and issecretvalue(other)) and other then native = false end
	end
	local ok, good = pcall(actor.SetModelByUnit, actor, "player", sheathed, true, false, native)
	if not ok or good == false then return false end
	if actor.SetAnimationBlendOperation and Enum and Enum.ModelBlendOperation then
		pcall(actor.SetAnimationBlendOperation, actor, Enum.ModelBlendOperation.None)
	end
	stand(actor)
	return true
end

local function turnable(m, turn)
	m:EnableMouse(true)
	-- (turning runs only while the mouse is held)
	m:SetScript("OnMouseDown", function(self)
		self.lastX = GetCursorPosition and GetCursorPosition() or 0
		self.turning = true
	end)
	m:SetScript("OnMouseUp", function(self) self.turning = nil end)
	return function(self)
		if not self.turning then return end
		local x = GetCursorPosition and GetCursorPosition() or self.lastX
		self.facing = (self.facing or 0) + (x - self.lastX) / 90
		self.lastX = x
		pcall(turn, self, self.facing)
	end
end
local function oldModel(parent)
	local ok, m = pcall(CreateFrame, "DressUpModel", nil, parent)
	if not ok or not m then return nil end
	local function dress(self)
		pcall(self.SetUnit, self, "player")
		pcall(self.SetFacing, self, self.facing or 0)
		if self.SetPortraitZoom then pcall(self.SetPortraitZoom, self, 0) end
		if self.SetCamDistanceScale then pcall(self.SetCamDistanceScale, self, 1.35) end
		if api.warmLight then api.warmLight(self) end
	end
	m:SetScript("OnShow", dress)
	m:SetScript("OnHide", function(self) self.turning = nil end)
	m:SetScript("OnUpdate", turnable(m, m.SetFacing))
	dress(m)
	m.old = true
	return m
end
-- your character in parent. swapped(m): called with the game's dressing model when the scene could not show you.
-- m.old: no known floor (hide what is drawn under the feet). nil: neither works
function api.makeDoll(parent, swapped)
	local ok, sc = pcall(CreateFrame, "ModelScene", nil, parent)
	local okA, actor
	if ok and type(sc) == "table" and type(sc.CreateActor) == "function" then okA, actor = pcall(sc.CreateActor, sc) end
	if not (okA and type(actor) == "table" and type(actor.SetModelByUnit) == "function" and type(actor.IsLoaded) == "function"
		and type(sc.SetCameraPosition) == "function" and type(sc.SetCameraOrientationByAxisVectors) == "function") then
		if ok and sc and sc.Hide then sc:Hide() end
		return oldModel(parent)
	end
	pcall(function()
		sc:SetCameraFieldOfView(FOV)
		sc:SetLightVisible(true)
		sc:SetLightType(Enum and Enum.ModelLightType and Enum.ModelLightType.Directional or 1)
		sc:SetLightDirection(-0.6, 0.55, -0.6)
		-- (3.3.6: nearly white, only a little warm: a strong orange light made the skin dark and muddy)
		sc:SetLightAmbientColor(0.72, 0.69, 0.65)
		sc:SetLightDiffuseColor(0.8, 0.77, 0.72)
	end)
	local perYard = {} -- [size] = measure()
	local function start(self)
		self.fitted, self.since, self.probe, self.set = false, GetTime(), nil, false
		if not self.seen then self:SetAlpha(0.01) end -- (seen once it stands on its place)
	end
	local function fit(self)
		local h = self:GetHeight() or 0
		if h < 60 then return false end
		if not self.set then
			if not load(actor) then return false end
			self.set = true
			pcall(actor.SetYaw, actor, self.facing or 0)
			if not self.seen then camera(self, PROBE, 1) end
			return false
		end
		local okL, loaded = pcall(actor.IsLoaded, actor)
		if not (okL and loaded) then return false end
		local key = math.floor((self:GetWidth() or 0) + 0.5) .. "x" .. math.floor(h + 0.5)
		if not perYard[key] then
			-- (the camera set in one frame, measured in the next)
			if self.probe ~= key then self.probe = key; camera(self, PROBE, 1) return false end
			perYard[key] = measure(self, h)
		end
		local tall = 2
		local okB, a, b, _, _, _, f = pcall(actor.GetActiveBoundingBox, actor)
		local top = okB and (type(b) == "table" and b.z or f) or nil
		if num(top) and top > 0.6 and top < 6 then tall = top end
		camera(self, api.dollCamera(perYard[key], h, tall))
		stand(actor) -- (again: the body is there now)
		return true
	end
	local turn = turnable(sc, function(_, facing) actor:SetYaw(facing) end)
	sc:SetScript("OnUpdate", function(self)
		turn(self)
		if self.fitted then return end
		local okF, done = pcall(fit, self)
		if okF and done then
			self.fitted, self.seen = true, true
			self:SetAlpha(1)
		elseif not self.seen and GetTime() - self.since > WAIT then
			self.fitted = true
			local m = oldModel(parent)
			if m then
				self:SetScript("OnShow", nil)
				self:Hide()
				if swapped then swapped(m) end
			end
		end
	end)
	sc:SetScript("OnShow", start)
	sc:SetScript("OnHide", function(self) self.turning = nil end)
	sc:SetScript("OnSizeChanged", function(self) self.fitted, self.since = false, GetTime() end)
	start(sc)
	return sc
end
