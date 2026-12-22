-- 3.3.4 (Tracker/Chains.lua): the 0.5 chain as a trail (its state and its page), and the "Explored 7/12" tag that stays
-- in its place on a zone header
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c and true or false end
local M = {}
local function obj(parent)
	return setmetatable({ shown = true, parent = parent, w = 0, h = 0, scripts = {} }, { __index = function(_, k)
		if M[k] then return M[k] end
		if type(k) == "string" and k:match("^[A-Z]") then return function() end end
	end })
end
M.Show = function(s) s.shown = true end
M.Hide = function(s) s.shown = false end
M.SetShown = function(s, v) s.shown = v and true or false end
M.IsShown = function(s) return s.shown end
M.SetSize = function(s, w, h) s.w, s.h = w, h end
M.GetWidth = function(s) return s.w end
M.SetText = function(s, t) s.txt = t end
M.GetStringWidth = function(s) return #tostring(s.txt or "") * 6 end
M.GetStringHeight = function() return 12 end
M.GetFont = function() return "f", 12, "" end
M.SetScript = function(s, e, f) s.scripts[e] = f end
M.GetParent = function(s) return s.parent end
M.SetParent = function(s, p) s.parent = p end
for _, k in ipairs({ "CreateTexture", "CreateFontString", "CreateMaskTexture" }) do M[k] = function(s) return obj(s) end end
_G.CreateFrame = function(_, _, parent) return obj(parent) end
_G.UIParent, _G.GameTooltip = obj(), obj()
_G.C_QuestLog = {}
_G.C_Timer = { After = function() end }
_G.UnitClass = function() return "Mage", "MAGE", 8 end
_G.UnitFactionGroup = function() return "Alliance" end
local ns = { db = {}, onLogin = {}, api = {} }
local api, root = ns.api, { tracker = ns }
local done = {}
api.guideQuestDone = function(id) return done[id] or false end
api.questieOn = function() return true end
api.guideGiverSpot = function() return 1, 0.4, 0.6, "Winterspring", "Mux" end
local went
api.guideWaypoint = function(map, x) went = { map, x } end
assert(loadfile(dir .. "/Tracker/Trail.lua"))("ForeverTrackerPlus", root)
assert(loadfile(dir .. "/Tracker/Chains.lua"))("ForeverTrackerPlus", root)
for _, f in ipairs(ns.onLogin) do f() end

local s = api.chainsT05State()
check("a new chain: 0 of 29, the first part, its first step", s.have == 0 and s.total == 29 and s.now == 1 and s.parts[1].next == 1)
for _, id in ipairs({ 8907, 8922, 8921, 8924, 8925, 8928, 8977, 84165, 8929, 8945, 8946 }) do done[id] = true end
s = api.chainsT05State()
check("11 of 29: part one done, step 4 of 9 of part two next", s.have == 11 and s.parts[1].done and s.now == 2 and s.parts[2].next == 4
	and s.parts[2].total == 9 and not s.parts[3].now)
api.themeKit = { text = function(p) return obj(p) end, gradient = function() end, border = function() end }
local f = api.pageDrawers.t05chain(obj())
local h = f:Refresh(560)
check("the page: the big number and four stops", h > 100 and f.big.txt == "11" and f.of.txt == "of 29 steps done" and #f.parts == 4
	and f.parts[1].node.ftpState == "done" and f.parts[2].node.ftpState == "next" and f.parts[3].node.ftpState == "todo")
local nxt = f.parts[2].next
check("the next quest is named, a click sets its waypoint", nxt.shown and nxt.title.txt == "Anthion's Strange Request" and nxt.kicker.txt:find("step 4 of 9", 1, true))
nxt.scripts.OnClick(nxt)
check("the waypoint", went and went[1] == 1 and went[2] == 0.4)
check("no step list until you open a part", #f.steps == 0)
f.parts[3].scripts.OnClick(f.parts[3])
f:Refresh(560)
check("a click on a part shows all its steps", #f.steps == 11 and f.steps[1].title.txt:find("Bodley", 1, true) and f.steps[3].right.txt:find("one of four", 1, true))
f.parts[3].scripts.OnClick(f.parts[3])
f:Refresh(560)
check("and again: closed", not f.steps[1].shown)
ns.db.chainsShowDone = true
f:Refresh(560)
check("\"Show finished chains\": a finished part opens", f.steps[1].shown and f.steps[8].shown and not f.steps[9].shown)
_G.UnitClass = function() return "Tinker", "TINKER", 99 end
check("a class without a set: words, no trail", f:Refresh(560) == 40 and f.note.txt == "Your class has no tier 0.5 set." and not f.parts[1].shown)

-- the tag on the zone header
local list = obj(); list.GetRight = function() return 300 end
local label = obj(list); label.txt = "Westfall"; label.GetLeft = function() return 60 end
_G.C_Map = { GetBestMapForUnit = function() return 5 end, GetMapInfo = function() return { name = "Westfall" } end }
_G.GetCategoryList = function() return { 1 } end
_G.GetCategoryNumAchievements = function() return 1 end
_G.GetAchievementInfo = function() return 77, "Explore Westfall" end
_G.GetAchievementNumCriteria = function() return 12 end
_G.GetAchievementCriteriaInfo = function(_, k) return "Area" .. k, 0, k <= 7 end
api.zoneLabelFor = function(z) return z == "Westfall" and label or nil end
local tag
UIParent.CreateFontString = function(p) tag = obj(p) return tag end
local function text() api.refreshExploredTag() return tag.shown and tag.txt:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") or nil end
check("the tag after the name", text() == "Explored 7/12")
label.GetLeft = function() return 175 end
check("little room: only the count", text() == "7/12")
label.GetLeft = function() return 240 end
check("no room: no tag", text() == nil)
api.zoneTagRoom = function() return 200 end
check("the tracker can tell the room itself", text() == "Explored 7/12")
print(pass and "PASS" or "FAILED")
os.exit(pass and 0 or 1)
