-- 3.3.4: the talents' own frames in the Trail look (Tracker/Talents.lua): the build as a trail under the talent window,
-- the level-up card and the list of builds, with the real builds and a small trait system
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c and true or false end
-- a frame that remembers sizes, texts, points and scripts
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
M.IsVisible = function(s) return s.shown end
M.SetSize = function(s, w, h) s.w, s.h = w, h end
M.SetWidth = function(s, w) s.w = w end
M.SetHeight = function(s, h) s.h = h end
M.GetWidth = function(s) return s.w end
M.GetHeight = function(s) return s.h end
M.SetText = function(s, t) s.txt = t end
M.GetStringWidth = function(s) return #tostring(s.txt or "") * 6 end
M.GetStringHeight = function() return 12 end
M.GetFont = function() return "f", 12, "" end
M.GetFrameLevel = function() return 1 end
M.GetEffectiveScale = function() return 1 end
M.SetPoint = function(s, ...) s.point = { ... } end
M.SetScript = function(s, e, f) s.scripts[e] = f end
M.HookScript = function(s, e, f) s.scripts[e] = f end
for _, k in ipairs({ "CreateTexture", "CreateFontString", "CreateMaskTexture" }) do M[k] = function(s) return obj(s) end end
M.CreateAnimationGroup = function() error("no animation here (user)") end
local events
_G.CreateFrame = function(_, name, parent)
	local f = obj(parent)
	f.RegisterEvent = function() events = f end
	if name then _G[name] = f end
	return f
end
_G.UIParent = obj(); UIParent.h = 900
_G.UISpecialFrames, _G.tinsert = {}, table.insert
_G.hooksecurefunc = function(t, name, f) -- (runs f after the function, as in the game)
	if type(t) ~= "table" then return end
	local old = t[name]
	t[name] = function(...) local r = old and old(...); f(...); return r end
end
_G.GameTooltip = obj()
local timers = {}
_G.C_Timer = { After = function(_, f) timers[#timers + 1] = f end }
local function run() for _ = 1, 9 do local t = timers; timers = {}; for _, f in ipairs(t) do f() end end end
local level, points, combat, learned, staged = 27, 1, false, {}, {}
_G.InCombatLockdown = function() return combat end
_G.UnitLevel = function() return level end
_G.UnitClass = function() return "Mage", "MAGE" end
local ns = { db = {}, onLogin = {}, say = function() end, api = { playerKey = function() return "Ana" end } }
local root = { tracker = ns }
local function load(f) assert(loadfile(dir .. "/" .. f))("ForeverTrackerPlus", root) end
load("Tracker/TalentBuilds.lua")
local known = {}
for _, t in ipairs(ns.talentBuilds.MAGE.talents) do known[t[1]] = t end
local function count() local n = 0; for _, v in pairs(staged) do n = n + v end return n end
_G.C_Traits = {
	GetConfigInfo = function() return { treeIDs = { 1 } } end,
	GetTreeCurrencyInfo = function() return { { quantity = points - count() } } end,
	GetNodeInfo = function(_, id) return known[id] and { ID = id, ranksPurchased = (learned[id] or 0) + (staged[id] or 0) } end,
	PurchaseRank = function(_, id) if combat or points - count() < 1 then return false end staged[id] = (staged[id] or 0) + 1 return true end,
	RefundRank = function(_, id) if (staged[id] or 0) < 1 then error("a learned point was taken back") end staged[id] = staged[id] - 1 return true end,
	GetStagedChanges = function() local o = {}; for id, n in pairs(staged) do if n > 0 then o[#o + 1] = id end end return o end,
}
local commits = 0
_G.C_ClassTalents = { GetActiveConfigID = function() return 7 end, CommitConfig = function() commits = commits + 1 return true end }
_G.C_Spell = { GetSpellTexture = function(id) return id end, GetSpellName = function(id) return "Spell" .. id end }
local dark = { solid = function(p) return obj(p) end, border = function() return {} end, gradient = function() end, C = {} }
load("Tracker/Trail.lua")
ns.api.themeKit = dark
load("Tracker/Prereqs.lua") -- (the buttons)
load("Tracker/Talents.lua")
local api = ns.api
local KEY = "wowhead-frost-leveling-1-60"
local function learnFirst(n)
	learned, staged = {}, {}
	local o = api.talentBuildPoints(api.talentPreset())
	for i = 1, n do learned[o[i][1]] = (learned[o[i][1]] or 0) + 1 end
	return o
end

-- the list of builds
api.talentAskNow()
local pick = ForeverTrackerPlusTalentPrompt
check("no build yet: the list of builds", pick and pick.shown and pick.title.txt == "You have 1 talent point")
check("a tab for each spec, in the order of the trees", pick.tabs[1].spec == "Arcane" and pick.tabs[2].spec == "Fire" and pick.tabs[3].spec == "Frost")
pick.tabs[3].scripts.OnClick(pick.tabs[3])
local names = {}
for _, b in ipairs(ns.talentBuilds.MAGE.builds) do if b[3] == "Frost" then names[#names + 1] = b end end
check("Frost: four builds and the rest behind a click", pick.rows[4].shown and not pick.rows[5] and pick.more.label.txt == "Show " .. (#names - 4) .. " more")
pick.more.scripts.OnClick(pick.more)
check("then all of them", #pick.rows == #names and pick.rows[#names].shown and not pick.more.shown)
local s = api.talentSplit(names[1])
check("the points in the three trees add up", s[1] + s[2] + s[3] == #names[1][5] and s[3] > s[1] and pick.rows[1].split.txt == ("%d / %d / %d"):format(s[1], s[2], s[3]))
for class, d in pairs(ns.talentBuilds) do
	check(class .. ": the trees' ends are known", d.trees and #d.trees == 3 and d.trees[3] == #d.talents)
end
for _, b in ipairs(pick.rows) do if b.key == KEY then b.scripts.OnClick(b) break end end
check("a click picks it and closes the list", not pick.shown and api.talentPreset()[1] == KEY)

-- the level-up card
local order = learnFirst(17)
api.talentAskNow()
local card = api.talentCard()
check("the card: level, talent and rank, build", card.shown and card.level.txt == "Level 27"
	and card.talent.txt == ("Spell%d 1/%d"):format(order[18][2], order[18][3]) and card.build.txt == "Frost - Leveling 1-60 (Wowhead)")
check("its trail: what you have, this level, the next ones", card.row.shown and card.row.nodes[1].ftpState == "done"
	and card.row.nodes[2].ftpState == "next" and card.row.nodes[3].ftpState == "todo" and card.levels[1].txt == "26"
	and card.levels[2].txt == "27" and card.levels[5].txt == "30")
check("nothing is placed or learned while it asks", count() == 0 and commits == 0)
card.later.scripts.OnClick(card.later)
check("Not now: closed, the point stays", not card.shown and count() == 0 and commits == 0)
api.talentAskNow()
card.apply.scripts.OnClick(card.apply)
check("Apply Changes: learns that one point", not card.shown and commits == 1 and count() == 1 and staged[order[18][1]] == 1)
events.scripts.OnEvent(events, "ACTIVE_COMBAT_CONFIG_CHANGED", 7)
-- your own point beside the build's: both are named, the trail (the build's order) stays away
learnFirst(17)
points = 2
local own
for _, t in ipairs(ns.talentBuilds.MAGE.talents) do
	local inBuild = false
	for _, o in ipairs(order) do if o[1] == t[1] then inBuild = true end end
	if not inBuild then own = t end
end
staged = { [own[1]] = 1 }
api.talentAskNow()
local text = card.rows[1].text.txt .. "|" .. card.rows[2].text.txt
check("two talents: both named", card.shown and card.talent.txt == "Apply these talents?" and text:find("Spell" .. own[2], 1, true)
	and text:find("Spell" .. order[18][2], 1, true) and not card.row.shown)
combat = true
card.apply.scripts.OnClick(card.apply)
check("in a fight: nothing is learned", commits == 1)
combat = false
card:Hide()

-- the trail under the talent window
local win, page = obj(), obj()
_G.PlayerSpellsFrame = win
win.TalentsFrame, page.SearchBox, page.nodeIDToButton = page, obj(page), {}
win.w, win.top, win.bottom = 1000, 850, 200
win.GetTop, win.GetBottom = function(f) return f.top end, function(f) return f.bottom end
_G.CreateFrame = (function(make) return function(kind, name, parent, t)
	local f = make(kind, name, parent)
	if kind == "DropdownButton" then f.SetupMenu = function() end end
	return f
end end)(CreateFrame)
points = 1
learnFirst(17)
for _, f in ipairs(ns.onLogin) do f() end
run()
local strip = api.talentStrip()
check("the trail stands under the window", strip and strip.shown and strip.point[1] == "TOP" and strip.point[2] == win and strip.point[3] == "BOTTOM")
check("what you have, then the next talent with its levels", strip.names[1].txt == "17 points learned" and strip.top[1].txt == "10-26"
	and strip.row.nodes[2].ftpState == "next" and strip.top[2].txt:sub(1, 2) == "27" and strip.names[2].txt == "Spell" .. order[18][2])
check("it says that nothing is learned yet", strip.line.txt:find("1 point placed", 1, true) and count() == 1)
local n = 0
for _, l in ipairs(strip.top) do if l.shown then n = n + 1 end end
check("no more stops than fit, the rest counted", n == 9 and strip.names[9].txt:find("more stops", 1, true) and strip.top[9].txt:match("%-60$"))
local function place(bottom, top) win.bottom, win.top = bottom, top; local side, h = api.talentStripPlace(win); return side and (side .. h) or "none" end
check("no room under it: above it", place(20, 700) == "above132")
check("little room: a low row", place(70, 880) == "below60")
check("no room at all: not shown, the window is never covered", place(10, 890) == "none")
api.talentPresetRefresh(); run()
check("and it hides", not strip.shown)
win.bottom, win.top = 200, 850
ns.db.talentPlan = false; api.talentPresetRefresh(); run()
check("\"Show planned talents\" off: no trail", not strip.shown)
ns.db.talentPlan = nil
staged, points = {}, 0
learnFirst(#order)
events.scripts.OnEvent(events, "ACTIVE_COMBAT_CONFIG_CHANGED", 7)
api.talentPresetRefresh(); run()
check("every talent learned: it says so", strip.shown and strip.line.txt:find("every talent of this build", 1, true))
print(pass and "PASS" or "FAILED")
os.exit(pass and 0 or 1)
