-- 3.2.2 (user picked idea 6): a tracked recipe's colour for your skill (Own/Recipes.lua, Tracker/RecipeBands.lua)
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end

local rank, modifier, reads = 40, 0, 0
local handler
local ns = { api = {}, onLogin = {}, db = {} }
local env = setmetatable({
	CreateFrame = function()
		return setmetatable({}, { __index = function(_, k)
			if k == "SetScript" then return function(_, _, fn) handler = fn end end
			return function() end
		end })
	end,
	GetProfessions = function() reads = reads + 1; return nil, nil, nil, nil, 7 end,
	GetProfessionInfo = function(i) if i == 7 then return "First Aid", 1, rank, 300, 0, 0, 8167, modifier end end,
	SkillUpForever = false,
}, { __index = _G })
env._G = env
assert(loadfile(dir .. "/Tracker/RecipeBands.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
assert(loadfile(dir .. "/Tracker/Own/Recipes.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
for _, fn in ipairs(ns.onLogin) do fn() end
local api = ns.api

-- Linen Bandage (3275): 1 / 30 / 45 / 60
local d = api.recipeDifficulty(3275)
check("skill 40: yellow, (60-40)/(60-30) chance", d and d.band == "yellow" and math.abs(d.chance - 2 / 3) < 1e-9 and d.color[1] == 1)
check("skill 40, Heavy Linen Bandage (1 / 50 / 75 / 100): orange, certain", api.recipeDifficulty(3276).band == "orange"
	and api.recipeDifficulty(3276).chance == 1)
check("(speed) your skills read once", reads == 1)
rank = 60
check("(speed) no event: still the kept skill", api.recipeDifficulty(3275).band == "yellow")
handler()
d = api.recipeDifficulty(3275)
check("SKILL_LINES_CHANGED: read again; skill 60: grey, no chance", d.band == "grey" and d.chance == 0 and reads == 2)
rank, modifier = 40, 10
handler()
check("a racial bonus counts: 50 is green", api.recipeDifficulty(3275).band == "green")
check("a recipe not in the data: none", api.recipeDifficulty(1) == nil)

-- SkillUpForever loaded: its live bands
env.SkillUpForever = { API = { RecipeSkill = function() return { orange = 1, yellow = 55, green = 60, grey = 70 } end } }
assert(loadfile(dir .. "/Tracker/Own/Recipes.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
check("SkillUpForever's live bands are used", ns.api.recipeDifficulty(3275).band == "orange")

local src = io.open(dir .. "/Tracker/RecipeBands.lua"):read("a")
check("credits SkillUpForever (GPL-3.0-or-later)", src:find("cjber", 1, true) and src:find("GPL-3.0-or-later", 1, true))
check("the title takes the colour", io.open(dir .. "/Tracker/Own/Frame.lua"):read("a"):find("r.difficulty.color", 1, true) ~= nil)
print(pass and "ALL OK" or "SOME FAILED")
