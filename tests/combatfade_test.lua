-- 3.2.1 (user: "The tracker should smoothly fade in and out when enter combat. Not instantly."): the combat fade
-- goes over half a second, frame by frame; with its animation switch off it is at once, as before.
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end

local frames = {}
local function mock()
	local o = { scripts = {} }
	return setmetatable(o, { __index = function(t, k)
		if k == "SetScript" then return function(s, name, fn) s.scripts[name] = fn end end
		if k == "GetScript" then return function(s, name) return s.scripts[name] end end
		if k:match("^Create") then return function() return mock() end end
		return function() end
	end })
end
local now = 100
local ns = { api = {}, onLogin = {}, db = {} }
local env = setmetatable({
	CreateFrame = function() local f = mock(); frames[#frames + 1] = f; return f end,
	GetTime = function() return now end,
	InCombatLockdown = function() return false end,
	IsInRaid = function() return false end,
	DEFAULT_CHAT_FRAME = { AddMessage = function() end },
	UIParent = mock(),
	ObjectiveTrackerFrame = mock(), SlashCmdList = {}, hooksecurefunc = function() end,
	ForeverTrackerPlusDB = { combatFade = "fade", combatFadeAlpha = 0.3, trackerAlpha = 1, wrapDefaulted = true },
	geterrorhandler = function() return print end,
}, { __index = _G })
env._G = env
local chunk = assert(loadfile(dir .. "/Tracker/Core.lua", "t", env))
local ok, err = pcall(chunk, "ForeverTrackerPlus", { tracker = ns, objectives = {} })
if not ok then print("load: " .. tostring(err)) end
local api = ns.api

-- find the event watcher (the frame whose OnEvent handles PLAYER_REGEN_DISABLED)
local watch
for _, f in ipairs(frames) do
	local fn = f.scripts.OnEvent
	if fn then
		local ok2 = pcall(fn, f, "PLAYER_REGEN_ENABLED")
		if ok2 then watch = watch or f end
	end
end
check("Core loads", ok and api.situationAlpha ~= nil and api.fadeSituation ~= nil)

-- log in: Core reads its saved settings (fade to 30% in combat)
for _, f in ipairs(frames) do if f.scripts.OnEvent then pcall(f.scripts.OnEvent, f, "PLAYER_LOGIN") end end
local db = env.ForeverTrackerPlusDB
local ticks = 0
api.fadeTick = function() ticks = ticks + 1 end

local function driverTick()
	for _, f in ipairs(frames) do if f.scripts.OnUpdate then f.scripts.OnUpdate(f, 0.016) end end
end

local function enterCombat()
	for _, f in ipairs(frames) do
		if f.scripts.OnEvent then pcall(f.scripts.OnEvent, f, "PLAYER_REGEN_DISABLED") end
	end
end
local function leaveCombat()
	for _, f in ipairs(frames) do
		if f.scripts.OnEvent then pcall(f.scripts.OnEvent, f, "PLAYER_REGEN_ENABLED") end
	end
end

check("out of combat: full", api.situationAlpha() == 1)
enterCombat()
check("just in combat: still nearly full", api.situationAlpha() > 0.95)
now = now + 0.25; driverTick()
local mid = api.situationAlpha()
check("half way: between", mid < 0.9 and mid > 0.4)
check("each frame sets the alpha", ticks > 0)
now = now + 0.3; driverTick()
check("after half a second: faded", math.abs(api.situationAlpha() - 0.3) < 1e-9)
-- 3.2.6 (user: "Dungeon Card should not fade in combat. Only other parts.")
check("in combat: the dungeon card stays at full strength", api.cardAlpha() == 1)
leaveCombat()
now = now + 0.1; driverTick()
check("leaving combat: it fades back in", api.situationAlpha() > 0.3 and api.situationAlpha() < 1)
now = now + 0.5; driverTick()
check("then full again", api.situationAlpha() == 1)

db.animOff = { combatfade = true }
enterCombat()
check("switch off: at once", math.abs(api.situationAlpha() - 0.3) < 1e-9)
leaveCombat()
db.animOff = nil
db.animations = false
enterCombat()
check("all animations off: at once", math.abs(api.situationAlpha() - 0.3) < 1e-9)

local anim = io.open(dir .. "/Tracker/Animations.lua"):read("a")
check("its switch on the Animations page", anim:find('key = "combatfade"', 1, true) ~= nil)

print(pass and "ALL OK" or "SOME FAILED")
