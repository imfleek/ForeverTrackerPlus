-- 3.2.2 (user picked ForeverCore idea 2): Tracker/MapSafe.lua, gamepad-safe map frames (from ForeverCore's MapCanvas)
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end

local made = {}
local function frame(kind, parent)
	local f = { kind = kind, parent = parent, scripts = {}, events = {}, shown = true, over = false, madeParent = parent or false }
	return setmetatable(f, { __index = function(_, k)
		local m = {
			SetParent = function(s, p) s.parent = p end,
			SetScript = function(s, n, fn) s.scripts[n] = fn end,
			RegisterEvent = function(s, e) s.events[e] = true end,
			UnregisterEvent = function(s, e) s.events[e] = nil end,
			IsVisible = function(s) return s.shown end, IsMouseOver = function(s) return s.over end,
			EnableMouse = function(s, v) s.mouse = v end,
		}
		return m[k] or function() end
	end })
end
local now = 0
local callbacks = {}
local ns = { api = {}, onLogin = {}, db = {} }
local env = setmetatable({
	CreateFrame = function(kind, _, parent) local f = frame(kind, parent); made[#made + 1] = f; return f end,
	GetTime = function() return now end,
	EventRegistry = { RegisterCallback = function(_, name, fn) callbacks[name] = fn end },
}, { __index = _G })
env._G = env
assert(loadfile(dir .. "/Tracker/MapSafe.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
local api = ns.api
local map = frame("Frame"); env.WorldMapFrame = map
map.GetMapID = function() return map.id end
map.id = 1429

local f = api.mapFrameUnder("Frame", map)
check("made with no parent, then moved under the map", f.madeParent == false and f.parent == map)

local closedN = 0
check("the close: through the panel manager", api.mapOnClose(function() closedN = closedN + 1 end) == true
	and callbacks["UIParentPanelManager.HideUIPanel"] and callbacks["UIParentPanelManager.ForcePanelHide"])
callbacks["UIParentPanelManager.HideUIPanel"](nil, frame("Frame"))
check("another window closes: nothing", closedN == 0)
callbacks["UIParentPanelManager.HideUIPanel"](nil, map)
check("the map closes: told", closedN == 1)
check("no script on the map itself", next(map.scripts) == nil)

local seen = {}
api.mapWatch(f, map, function(what) seen[#seen + 1] = what end)
local up = f.scripts.OnUpdate
now = 5; up(f, 0.016)
now = 5.016; up(f, 0.016)
map.id = 1411; now = 5.032; up(f, 0.016)
now = 9; up(f, 0.016) -- the map was closed (no frames for 4 s), then opened
check("watch: show, frame, map, show", seen[1] == "show" and seen[2] == "frame" and seen[3] == "map" and seen[4] == "show")

local pin = frame("Frame")
local clicked
api.mapPinClicks(pin, function(_, b) clicked = b end)
local listener
check("a pin: a plain frame, no click script", pin.scripts.OnClick == nil and pin.scripts.OnEnter and pin.mouse == true)
pin.over = true; pin.scripts.OnEnter(pin)
for _, m in ipairs(made) do if m.events.GLOBAL_MOUSE_DOWN then listener = m end end
check("hovered: the mouse events are listened to", listener ~= nil)
listener.scripts.OnEvent(listener, "GLOBAL_MOUSE_DOWN", "LeftButton")
listener.scripts.OnEvent(listener, "GLOBAL_MOUSE_UP", "LeftButton")
check("press and release over it: a click", clicked == "LeftButton")
clicked = nil
listener.scripts.OnEvent(listener, "GLOBAL_MOUSE_DOWN", "LeftButton")
pin.over = false
listener.scripts.OnEvent(listener, "GLOBAL_MOUSE_UP", "LeftButton")
check("released somewhere else: no click", clicked == nil)
pin.scripts.OnLeave(pin)
check("(speed) not hovered: the mouse events are not listened to", not listener.events.GLOBAL_MOUSE_DOWN)

local toc = io.open(dir .. "/ForeverTrackerPlus.toc"):read("a")
check("in the toc before Journal.lua", toc:find("Tracker/MapSafe.lua\r?\nTracker/MinimapPins.lua\r?\nTracker/Journal.lua") ~= nil)
local src = io.open(dir .. "/Tracker/MapSafe.lua"):read("a")
check("credits ForeverCore (GPL-3.0-or-later)", src:find("cjber", 1, true) and src:find("GPL-3.0-or-later", 1, true))
for _, file in ipairs({ "Database.lua", "Journal.lua", "MapSearch.lua" }) do
	local s = io.open(dir .. "/Tracker/" .. file):read("a")
	check(file .. ": no OnShow hook on the map", not s:find('map, "OnShow"', 1, true) and not s:find('map:HookScript("OnShow"', 1, true))
end
check("Database.lua: pins are plain frames", not io.open(dir .. "/Tracker/Database.lua"):read("a"):find('p = CreateFrame("Button", nil, layer)', 1, true))
print(pass and "ALL OK" or "SOME FAILED")
