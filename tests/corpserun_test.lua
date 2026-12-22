-- 3.2.4 (user: "Beautify the corpse helper, and don't show it in battlegrounds"): Tracker/CorpseRun.lua's new window
-- (built and drawn with no error: yards, time, status colours, the wait bar) and no window in battlegrounds or arenas.
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end

local function mock(kind)
	local o = { shown = true, text = "", scripts = {}, points = {}, kind = kind or "Frame", w = 100, h = 20 }
	return setmetatable(o, { __index = function(_, k)
		if k == "Show" then return function(s) s.shown = true end end
		if k == "Hide" then return function(s) s.shown = false end end
		if k == "SetShown" then return function(s, v) s.shown = v and true or false end end
		if k == "IsShown" then return function(s) return s.shown end end
		if k == "SetText" then return function(s, v) s.text = v end end
		if k == "GetText" then return function(s) return s.text end end
		if k == "SetTextColor" then return function(s, r, g, b) s.color = { r, g, b } end end
		if k == "SetScript" then return function(s, n, fn) s.scripts[n] = fn end end
		if k == "SetSize" then return function(s, w, h) s.w, s.h = w, h end end
		if k == "SetWidth" then return function(s, v) s.w = v end end
		if k == "SetHeight" then return function(s, v) s.h = v end end
		if k == "GetWidth" then return function(s) return s.w end end
		if k == "GetHeight" then return function(s) return s.h end end
		if k == "GetStringWidth" then return function(s) return #(s.text or "") * 6 end end
		if k == "SetPoint" then return function(s, ...) s.points[#s.points + 1] = { ... } end end
		if k == "ClearAllPoints" then return function(s) s.points = {} end end
		if k:match("^Create") then return function() return mock() end end
		if type(k) == "string" and k:match("^%u") then return function() end end
	end })
end

local ghost, where, delay = true, "none", 0
local made
local ns = { api = {}, onLogin = {}, db = {} }
local env = setmetatable({
	CreateFrame = function(kind, name)
		local f = mock(kind)
		if name == "ForeverTrackerPlusCorpseRun" then made = f end
		return f
	end,
	UIParent = mock(),
	UnitIsGhost = function() return ghost end,
	UnitLevel = function() return 30 end,
	IsInInstance = function() return where ~= "none", where end,
	GetCorpseRecoveryDelay = function() return delay end,
	GetPlayerFacing = function() return 0 end,
	GetUnitSpeed = function() return 7 end,
	C_Map = { GetBestMapForUnit = function() return 1 end, GetPlayerMapPosition = function() return { x = 0.5, y = 0.5 } end,
		GetMapWorldSize = function() return 1000, 1000 end },
	C_DeathInfo = { GetCorpseMapPosition = function() return { x = 0.5, y = 0.4 } end },
	C_Timer = { After = function(_, fn) fn() end },
}, { __index = _G })
env._G = env
for _, f in ipairs({ "Trail", "LevelBanner" }) do assert(loadfile(dir .. "/Tracker/" .. f .. ".lua", "t", env))("ForeverTrackerPlus", { tracker = ns }) end
assert(loadfile(dir .. "/Tracker/CorpseRun.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
local api = ns.api
api.turnTexture = function() end
for _, fn in ipairs(ns.onLogin) do fn() end

check("a ghost outside a battleground: the window shows", made and made.shown)
made.scripts.OnUpdate(made, 1)
check("the yards large, the time apart", made.yards.text == "100 yds" and made.eta.text:find("15 s", 1, true) ~= nil)
check("far: run to your corpse", made.line2.text:find("Run to your corpse", 1, true) ~= nil)
check("the spirit healer line", made.line3.text:find("Spirit healer", 1, true) ~= nil)
check("the trail starts empty: the farthest you were", made.trail.share == 0)
env.C_DeathInfo.GetCorpseMapPosition = function() return { x = 0.5, y = 0.425 } end
made.scripts.OnUpdate(made, 1)
check("a quarter of the way: the trail follows", math.abs(made.trail.share - 0.25) < 0.001 and made.yards.text == "75 yds")
check("as wide as its texts need, not under 340", made.w >= 340 and made.w >= 72 + #made.line3.text * 6 + #made.eta.text * 6)
delay = 20; made.scripts.OnUpdate(made, 1)
check("waiting: the countdown in orange, the gold bar shows", made.line2.text:find("20 s", 1, true) and made.line2.color[1] == 1
	and made.bar.shown and made.h == 64)
delay = 10; made.scripts.OnUpdate(made, 1)
check("the bar runs down (half of the longest wait)", made.bar.share == 0.5 and math.abs(made.fill.w - made.bar.w / 2) < 0.01)
delay = 0
env.C_DeathInfo.GetCorpseMapPosition = function() return { x = 0.5, y = 0.49 } end
made.scripts.OnUpdate(made, 1)
check("close: green, no bar", made.line2.text:find("Close enough", 1, true) and made.line2.color[2] > 0.8 and not made.bar.shown)
env.C_DeathInfo.GetCorpseMapPosition = function() end
made.scripts.OnUpdate(made, 1)
check("no corpse on this map: no arrow, no way known", not made.arrow.shown and made.eta.text:find("not on this map", 1, true) and made.trail.share == nil and not made.trail.dot.shown)
where = "pvp"; api.updateCorpseRun()
check("in a battleground: hidden", made.shown == false)
where = "arena"; api.updateCorpseRun()
check("in an arena: hidden", made.shown == false)
where = "none"; api.updateCorpseRun()
check("out again: shown", made.shown == true)
ghost = false; api.updateCorpseRun()
check("alive: hidden", made.shown == false)
print(pass and "ALL OK" or "SOME FAILED")
