-- 3.2.1 (user: "Beautify the dots that show on the world-map while you travel"): round beads with a dark edge, a thin
-- thread between near points (none across a jump), old points small and faint, the newest bright with a glow.
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end

local function region()
	local r = { shown = false }
	return setmetatable(r, { __index = function(t, k)
		if k == "Show" then return function(s) s.shown = true end end
		if k == "Hide" then return function(s) s.shown = false end end
		if k == "SetSize" then return function(s, w, h) s.w, s.h = w, h end end
		if k == "SetVertexColor" then return function(s, r_, g, b, a) s.color = { r_, g, b, a } end end
		if k == "SetTexture" then return function(s, p) s.tex = p end end
		if k == "SetStartPoint" then return function(s, _, _, x, y) s.from = { x, y } end end
		if k == "SetEndPoint" then return function(s, _, _, x, y) s.to = { x, y } end end
		return function() end
	end })
end
local function frame()
	local f = region()
	rawset(f, "CreateTexture", function() return region() end)
	rawset(f, "CreateLine", function() return region() end)
	rawset(f, "GetFrameLevel", function() return 1 end)
	return f
end
local canvas = frame()
rawset(canvas, "GetWidth", function() return 1000 end)
rawset(canvas, "GetHeight", function() return 700 end)
local map = frame()
map.ScrollContainer = { Child = canvas }
rawset(map, "GetMapID", function() return 10 end)

local ns = { api = {}, onLogin = {}, db = {} }
local env = setmetatable({
	CreateFrame = function() return frame() end,
	WorldMapFrame = map,
	UnitName = function() return "Tester" end, GetRealmName = function() return "Realm" end,
	UnitLevel = function() return 12 end,
	C_Timer = { After = function() end },
}, { __index = _G })
env._G = env
assert(loadfile(dir .. "/Tracker/Journal.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
for _, fn in ipairs(ns.onLogin) do pcall(fn) end
local api = ns.api

-- the saved path for this level: three near points, then a far jump
ns.db.pathLog = ns.db.pathLog or {}
api.clearPath()
local function setPath(list)
	ns.db.pathLog = {}
	for _, k in ipairs({ "Tester", "Tester-Realm", "Tester - Realm" }) do ns.db.pathLog[k] = { [12] = list } end
end
setPath({ { 10, 0.10, 0.10 }, { 10, 0.11, 0.10 }, { 10, 0.12, 0.11 }, { 10, 0.80, 0.80 } })
api.journalDrawPath()
local dots, threads, glow = api.journalPathParts()
check("four beads", #dots == 4 and dots[4].core.shown and dots[4].shade.shown)
check("round, our own texture", dots[1].core.tex:find("CircleHD", 1, true) ~= nil)
check("old small, new big", dots[1].core.w < dots[4].core.w)
check("old faint, new bright", dots[1].core.color[4] < dots[4].core.color[4])
check("a dark edge under each", dots[2].shade.w > dots[2].core.w and dots[2].shade.color[1] == 0)
check("no thread before the first", not threads[1].shown)
check("a thread between near points", threads[2].shown and threads[3].shown and threads[2].to[1] == 110)
check("no thread across a jump", not threads[4].shown)
check("the newest glows", glow and glow.shown)

setPath({ { 10, 0.5, 0.5 } })
api.journalDrawPath()
check("fewer points: the rest hidden", dots[1].core.shown and not dots[2].core.shown and not threads[3].shown)

-- 3.2.1: zoomed in, the beads do not grow with the map (Database.lua's zoom factor), and the threads stay
local before = dots[1].core.w
api.dbScreenSize = function(px, fallback) return fallback * 0.25 end
api.journalDrawPath()
check("zoomed in: beads keep their size on screen", math.abs(dots[1].core.w - before * 0.25) < 1e-9)
setPath({ { 10, 0.10, 0.10 }, { 10, 0.11, 0.10 } })
api.journalDrawPath()
check("zoomed in: near points still joined", threads[2].shown)
api.dbScreenSize = nil

-- clutter: beads that would touch the one before are left out; the newest always shows
setPath({ { 10, 0.100, 0.10 }, { 10, 0.101, 0.10 }, { 10, 0.102, 0.10 }, { 10, 0.103, 0.10 }, { 10, 0.30, 0.30 } })
api.journalDrawPath()
local n = 0
for _, d in ipairs(dots) do if d.core.shown then n = n + 1 end end
check("touching beads thinned out", n == 2)
-- 3.2.2 (user: "Make the beads smooth too"): zoom in: only the layout runs, and the left out beads come back
api.dbScreenSize = function(px, fallback) return fallback * 0.1 end
api.journalLayout()
n = 0
for _, d in ipairs(dots) do if d.core.shown then n = n + 1 end end
check("zoomed in (layout only): the beads come back", n == 5)
api.dbScreenSize = nil
api.journalLayout()
n = 0
for _, d in ipairs(dots) do if d.core.shown then n = n + 1 end end
check("zoomed out again: thinned again", n == 2)

ns.db.pathMap = false
api.journalDrawPath()
check("switched off: nothing", not dots[1].core.shown and not glow.shown)

print(pass and "ALL OK" or "SOME FAILED")
