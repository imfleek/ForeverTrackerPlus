-- 3.3.4 (user: "The character model in the gear finder section looks out of place"): Doll.lua: the camera puts the feet
-- on the floor and the head under the score, for every height and frame; the old model when the scene cannot show you
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c and true or false end
local now, tall, loaded, good, diagonal = 100, 2, true, true, false
local made = {}
local function frame(kind)
	local f = { kind = kind, scripts = {}, w = 320, h = 400, shown = true }
	function f:SetScript(k, fn) self.scripts[k] = fn end
	function f:GetHeight() return self.h end
	function f:GetWidth() return self.w end
	function f:SetAlpha(a) self.alpha = a end
	function f:Hide() self.shown = false end
	function f:EnableMouse() end
	if kind == "ModelScene" then
		function f:SetCameraPosition(x, _, z) self.cx, self.cz = x, z end
		function f:SetCameraOrientationByAxisVectors() end
		function f:SetCameraFieldOfView(v) self.fov = v end
		-- the game's camera; diagonal: the angle over the frame's diagonal
		function f:Pixel(z)
			local half = diagonal and math.sqrt(self.w ^ 2 + self.h ^ 2) / 2 or self.h / 2
			return self.h / 2 + (z - self.cz) * half / math.tan(self.fov / 2) / self.cx
		end
		function f:Project3DPointTo2D(_, _, z) return self.w, self:Pixel(z) * 1.7, 1 end -- (screen pixels, another scale)
		function f:CreateActor()
			self.actor = { SetModelByUnit = function(a, ...) a.with = { ... }; a.anim = nil; return good end, SetAnimation = function(a, id, _, speed) a.anim = id * 10 + speed end, IsLoaded = function() return loaded end,
				GetActiveBoundingBox = function() return { x = -1, y = -1, z = 0 }, { x = 1, y = 1, z = tall } end,
				SetYaw = function(a, y) a.yaw = y end }
			return self.actor
		end
	else
		for _, k in ipairs({ "SetUnit", "SetFacing", "SetPortraitZoom", "SetCamDistanceScale" }) do f[k] = function() end end
	end
	made[#made + 1] = f
	return f
end
local cursor = 0
local env = setmetatable({ CreateFrame = frame, GetTime = function() return now end, GetCursorPosition = function() return cursor end }, { __index = _G })
local ns = { api = {} }
assert(loadfile(dir .. "/Tracker/Doll.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
local api = ns.api
local function near(a, b) return math.abs(a - b) < 1 end
local function run(m, n) for _ = 1, n or 6 do m.scripts.OnUpdate(m) end end
for _, diag in ipairs({ false, true }) do
	diagonal = diag
	for _, t in ipairs({ 1.1, 2, 2.9 }) do
		tall = t
		local m = api.makeDoll({})
		check("not seen before it stands", m.alpha < 0.1)
		run(m)
		check(("%s yards%s: feet on the floor, head under the score"):format(t, diag and ", diagonal angle" or ""), m.alpha == 1 and near(m:Pixel(0), api.dollFeet) and near(m:Pixel(t), 394))
		m.w, m.h = 210, 300
		m.scripts.OnSizeChanged(m); run(m)
		check("  another size: the same", near(m:Pixel(0), api.dollFeet) and near(m:Pixel(t), 294))
	end
end
local m = api.makeDoll({})
run(m)
-- 3.3.6 (user: "The character model skin texture looks messed up"): told to stand, dressed, its weapon shown
check("it stands (the game's standing animation), dressed, in its own form", m.actor.anim == 1 and m.actor.with[1] == "player"
	and m.actor.with[3] == true and m.actor.with[4] == false and m.actor.with[5] == true)
m.scripts.OnMouseDown(m); cursor = 90; run(m, 1); m.scripts.OnMouseUp(m); cursor = 500; run(m, 1)
check("drag turns it, only while the mouse is held", near(m.actor.yaw * 100, 100))
-- the scene cannot show you
good = false
local got
m = api.makeDoll({}, function(x) got = x end)
run(m); check("waits first", got == nil)
now = now + 4; run(m, 1)
check("then the game's dressing model, without a floor", got and got.kind == "DressUpModel" and got.old and not m.shown)
print(pass and "ALL OK" or "FAILED")
