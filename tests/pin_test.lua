-- 3.3.3: root.setPin (Bootstrap.lua): the game's map pin, not in a fight. Run: texlua pin_test.lua ..
local fails = 0
local function check(what, ok) print((ok and "ok   " or "FAIL ") .. what); if not ok then fails = fails + 1 end end
local combat, pins, fire, events = false, {}, nil, {}
_G.InCombatLockdown = function() return combat end
_G.UiMapPoint = { CreateFromCoordinates = function(m, x, y) return m .. ":" .. x .. ":" .. y end }
_G.C_Map = { SetUserWaypoint = function(p) assert(not combat, "blocked"); pins[#pins + 1] = p end }
_G.CreateFrame = function()
	return { SetScript = function(self, _, f) fire = function() f(self) end end,
		RegisterEvent = function(_, e) events[e] = true end, UnregisterEvent = function(_, e) events[e] = nil end }
end
local root = {}
assert(loadfile((arg[1] or "..") .. "/Bootstrap.lua"))("ForeverTrackerPlus", root)
check("no fight: set now", root.setPin(1, 2, 3) == true and pins[1] == "1:2:3")
combat = true
check("a fight: it waits", root.setPin(1, 4, 5) == false and root.setPin(1, 6, 7) == false and #pins == 1 and events.PLAYER_REGEN_ENABLED)
combat = false
fire()
check("the fight ends: only the last one is set", #pins == 2 and pins[2] == "1:6:7" and not events.PLAYER_REGEN_ENABLED)
combat = true; root.setPin(1, 8, 9); combat = false; root.setPin(2, 1, 1); fire()
check("a newer pin set by hand stays", #pins == 3 and pins[3] == "2:1:1")
print(fails == 0 and "ALL PASSED" or "SOME FAILED")
os.exit(fails == 0 and 0 or 1)
