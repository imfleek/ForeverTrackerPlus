-- 3.2.2 (user: "What about other icons? Are they also centered properly"): Bootstrap.lua root.centreIcon / iconShift
local dir = arg[1]
local root = {}
assert(loadfile(dir .. "/Bootstrap.lua"))("ForeverTrackerPlus", root)
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end
local dx, dy = root.iconShift("Interface\\GossipFrame\\ActiveQuestIcon")
check("? moved 1 px of 16", dx == 1 / 16 and dy == 0)
dx, dy = root.iconShift("Interface/GossipFrame/AvailableQuestIcon.blp")
check("! moved half a pixel right and down", dx == 0.5 / 16 and dy == -0.5 / 16)
check("other icons: not moved", select(1, root.iconShift("Interface\\Icons\\Foo")) == 0 and select(1, root.iconShift(123)) == 0)
local t = { SetTexture = function(s, p) s.p = p end, SetTexCoord = function(s, ...) s.c = { ... } end }
root.centreIcon(t, "Interface\\GossipFrame\\ActiveQuestIcon")
check("centreIcon: texture and shift", t.p ~= nil and t.c[1] == 1 / 16 and t.c[2] == 1 + 1 / 16)
root.centreIcon(t, "Interface\\Icons\\Foo")
check("a reused texture: the shift is taken off", t.c[1] == 0 and t.c[2] == 1)
print(pass and "ALL OK" or "SOME FAILED")
