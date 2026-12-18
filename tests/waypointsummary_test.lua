-- 3.3.2 the world marker's text for a waypoint that leads to a RestedXP step (Objectives/rxp/Summary.lua).
local dir = arg[1]
local pass = true
local function check(l, c, got) print((c and "ok   " or "FAIL ") .. l .. (c and "" or "  got: " .. tostring(got))); pass = pass and c end

local way, guidance
local now, by, combat = 0, 10, false
local RXP = { RXPFrame = { activeSteps = {} }, arrowFrame = {} }
local ns = { rxp = RXP, isSecret = function() return false end, L = function(s) return s end,
	truncate = function(list, n) while #list > n do table.remove(list) end end }
local env = setmetatable({
	GetTime = function() now = now + by return now end, -- (each ask counts as a new one)
	InCombatLockdown = function() return combat end,
	C_Map = { GetUserWaypoint = function() return way end },
	ShortestPathForever = { API = { Guidance = function() return guidance end } },
}, { __index = _G })
env._G = env
-- one map is 1000 yards wide
local root = { objectives = ns, tracker = { api = { mapToWorld = function(m, x, y) return m < 100 and 0 or 1, x * 1000, y * 1000 end } } }
for _, f in ipairs({ "Uses", "Summary" }) do
	env.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
	local src = assert(io.open(dir .. "/Objectives/rxp/" .. f .. ".lua", "rb")):read("a")
	if f == "Uses" then -- only its line reader
		src = "local ns = select(2, ...).objectives; local NONE = {}\n" .. src:match("(local function elementsOf.-)\nlocal function addUse"):gsub("\r", "")
	end
	assert(load(src, f, "t", env))("ForeverTrackerPlus", root)
end

local function drawn(text, extra)
	local e = { frame = { GetAlpha = function() return 1 end, text = { GetText = function() return text end } } }
	for k, v in pairs(extra or {}) do e[k] = v end
	return e
end
local function says(label, step, title, goal)
	local t, g = ns.summarizeStep(step)
	check(label, t == title and g == goal, tostring(t) .. " / " .. tostring(g))
end
local samuel = { index = 38, active = true, elements = {
	drawn("Kill |cffff5722Samuel|r. Loot him for |cff00bcd4Samuel's Remains|r\n|T133:0|tSamuel's Remains: 0/1") } }
says("instruction and count in one text (the user's step)", samuel, "Kill Samuel", "Samuel's Remains: 0/1")
says("a note above a turn-in", { elements = { drawn("|Tbubble:20|tTalk to |cff00ff00Elreth|r", { textOnly = true }),
	drawn("Turn in Marla's Last Wish") } }, "Talk to Elreth", "Turn in Marla's Last Wish")
says("the part that is done is passed over", { elements = { drawn("Talk to A", { textOnly = true }), drawn("Accept One", { completed = true }),
	drawn("Talk to B", { textOnly = true }), drawn("Accept Two") } }, "Talk to B", "Accept Two")
says("a warning note after the instruction is not the title", { elements = { drawn("Kill Wolves", { textOnly = true }),
	drawn("Don't kill Meven yet", { textOnly = true }), drawn("Wolf Pelt: 2/6") } }, "Kill Wolves", "Wolf Pelt: 2/6")
says("the first count still open", { elements = { drawn("Kill Wolves and Bears\nWolf: 6/6\nBear: 1/4") } }, "Kill Wolves and Bears", "Bear: 1/4")
says("not drawn: RestedXP's own text, colour words taken out", { elements = { { text = "Kill |cRXP_ENEMY_Samuel|r. Loot him" } } }, "Kill Samuel", "")
says("a short form does not end the sentence", { elements = { drawn("Talk to Dr. Weavil. Then go") } }, "Talk to Dr. Weavil", "")
says("a long text: two lines", { elements = { drawn("Travel to the Scarlet camp north of Deathknell") } }, "Travel to the Scarlet\ncamp north of Deathknell", "")
says("nothing written: the step's number", { index = 7, elements = {} }, "Step %d" == ns.L("Step %d") and "Step 7", "")
local t = ns.summarizeStep({ elements = { drawn(("word "):rep(40)) } })
check("a very long text: cut at a word", #t <= 73 and t:find("word%.%.%.$") ~= nil, t)

local function pin(m, x, y) way = { uiMapID = m, position = { x = x, y = y } } end
RXP.RXPFrame.activeSteps = { samuel }
RXP.arrowFrame.element = { step = samuel, zone = 20, x = 36.69, y = 61.67 }
pin(20, 0.3670, 0.6165)
check("a pin on the arrow's place: the step", ns.waypointSummary() == "Kill Samuel")
pin(20, 0.5, 0.5)
check("your own pin somewhere else: none", ns.waypointSummary() == nil)
guidance = { owner = "RestedXP", point = { map = 20, x = 0.5, y = 0.5 } }
check("Shortest Path's pin on the way to the step: the step", ns.waypointSummary() == "Kill Samuel")
pin(20, 0.8, 0.5)
check("your own pin while Shortest Path leads: none", ns.waypointSummary() == nil)
pin(20, 0.5, 0.5); guidance.owner = nil
check("Shortest Path leads to your own place: none", ns.waypointSummary() == nil)
guidance = nil
samuel.elements[2] = { waypointSet = true, zone = 20, zx = 0.5, zy = 0.5 }
check("the guide's own game waypoint: the step", ns.waypointSummary() == "Kill Samuel")
samuel.elements[2] = nil; samuel.active = false; pin(20, 0.3669, 0.6167)
check("the step is over: none", ns.waypointSummary() == nil)
-- the next step begins, the pin still stands at the step before
samuel.active = true; by = 1
local weed = { index = 39, active = true, elements = { drawn("Loot the Gloom Weed") } }
check("the pin leads to the step", ns.waypointSummary() == "Kill Samuel")
samuel.active = false; RXP.RXPFrame.activeSteps = { weed }
check("the step is over, the next one has no arrow yet: the pin is late", select(3, ns.waypointSummary()) == true and ns.waypointSummary() == nil)
now = 1000; samuel.active = true; ns.waypointSummary(); samuel.active = false
RXP.arrowFrame.element = { step = weed, zone = 20, x = 50, y = 50 }
guidance = { owner = "RestedXP", point = { map = 20, x = 0.3669, y = 0.6167 } }
combat = true
check("the arrow leads to the next step, the pin has not moved: late", ns.waypointSummary() == nil and select(3, ns.waypointSummary()) == true)
for _ = 1, 20 do ns.waypointSummary() end
check("in combat it stays late", select(3, ns.waypointSummary()) == true)
combat = false
check("after a few seconds the pin counts as meant so (Shortest Path's turn on the way)", ns.waypointSummary() == "Loot the Gloom Weed")
pin(20, 0.5, 0.5)
check("the pin moved: the next step", ns.waypointSummary() == "Loot the Gloom Weed" and select(3, ns.waypointSummary()) == nil)
pin(20, 0.9, 0.9); guidance = nil; by = 10
check("your own pin is never late", ns.waypointSummary() == nil and not select(3, ns.waypointSummary()))
way = nil
check("no pin: none", ns.waypointSummary() == nil)
print(pass and "ALL OK" or "SOME FAILED")
