-- root.questieLib (Bootstrap.lua): asks QuestieDB by name (GetLibQuestieDB), else its old LibQuestieDB global.
local dir = arg[1] or ".."
local fails = 0
local function check(ok, what) print((ok and "ok   " or "FAIL ") .. what); if not ok then fails = fails + 1 end end
local function load()
	local root = {}
	local ok, err = pcall(assert(loadfile(dir .. "/Bootstrap.lua")), "ForeverTrackerPlus", root)
	if not ok then print("Bootstrap.lua: " .. tostring(err)) end
	return root
end

local old = { Quest = {} }
_G.LibQuestieDB = old
local root = load()
check(root.questieLib() == old, "an older QuestieDB (no GetLibQuestieDB): the global")

local view, asked = { Quest = {} }, {}
_G.GetLibQuestieDB = function(contract, name) asked[#asked + 1] = { contract, name }; return view end
root = load()
check(root.questieLib() == view, "a new QuestieDB: the view it gives by name")
check(asked[1] and asked[1][1] == 6 and asked[1][2] == "ForeverTrackerPlus", "asks for contract 6 with our addon's name")
root.questieLib()
check(#asked == 1, "asked only once")

_G.GetLibQuestieDB = function() return nil, "too old" end
root = load()
check(root.questieLib() == nil, "a refused contract: nil, not the global")

_G.GetLibQuestieDB = function() error("broken") end
root = load()
check(root.questieLib() == nil, "a QuestieDB that errors: nil, no error")

_G.GetLibQuestieDB, _G.LibQuestieDB = nil, nil
root = load()
check(root.questieLib() == nil, "no QuestieDB: nil")

if fails > 0 then print(fails .. " failed"); os.exit(1) end
print("ALL OK")
