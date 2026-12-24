-- 3.3.2: talent presets (Tracker/Talents.lua, Tracker/TalentBuilds.lua) against a small trait system with the game's
-- rules: 5 points per row of a tree, a point costs 1, staged points are learned by CommitConfig only
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c and true or false end

local class, level, combat, points, specGroup = "MAGE", 20, false, 0, 1
local learned, staged, stagedOrder, closed = {}, {}, {}, {}
local timers, said, shown, popupText, hooks = {}, {}, nil, nil, {}
local commitOK = true
_G.UnitClass = function() return class, class end
_G.UnitLevel = function() return level end
_G.InCombatLockdown = function() return combat end
_G.C_Timer = { After = function(_, f) timers[#timers + 1] = f end }
local function runTimers() for _ = 1, 10 do local t = timers; timers = {}; if #t == 0 then return end; for _, f in ipairs(t) do f() end end end
_G.StaticPopupDialogs = {}
_G.StaticPopup_Show = function(which, text) shown, popupText = which, text end
_G.StaticPopup_Hide = function(which) if shown == which then shown = nil end end
_G.StaticPopup_Visible = function(which) return shown == which and which or nil end
_G.GameTooltip = { SetOwner = function() end, Show = function() end, Hide = function() end }
local tip = {}
GameTooltip.SetText = function(_, t) tip = { t } end
GameTooltip.AddLine = function(_, t) tip[#tip + 1] = t end
_G.hooksecurefunc = function(t, k, f) local o = t[k]; t[k] = function(...) local r = { o(...) }; f(...); return unpack(r) end end
local function nstaged() return #stagedOrder end
local function ranks(id) return (learned[id] or 0) + (staged[id] or 0) end
local ns
local function talent(id) for _, t in ipairs(ns.talentBuilds[class].talents) do if t[1] == id then return t end end end
local evt
_G.C_Traits = {
	GetConfigInfo = function() return { treeIDs = { 1 } } end,
	GetTreeCurrencyInfo = function() return { { quantity = points - nstaged() } } end,
	GetNodeInfo = function(_, id) return talent(id) and { ID = id, ranksPurchased = ranks(id) } or nil end,
	PurchaseRank = function(_, id)
		if combat or points - nstaged() < 1 or closed[id] or ranks(id) >= talent(id)[3] then return false end
		staged[id] = (staged[id] or 0) + 1; stagedOrder[#stagedOrder + 1] = id
		evt(nil, "TRAIT_NODE_CHANGED", id) -- as the game
		return true
	end,
	RefundRank = function(_, id)
		if ranks(id) < 1 then return false end
		if (staged[id] or 0) < 1 then learned[id] = learned[id] - 1 return true end -- a learned point: must never happen
		staged[id] = staged[id] - 1
		for i = #stagedOrder, 1, -1 do if stagedOrder[i] == id then table.remove(stagedOrder, i) break end end
		return true
	end,
	ConfigHasStagedChanges = function() return nstaged() > 0 end,
	GetStagedChanges = function()
		local out = {}
		for id, n in pairs(staged) do if n > 0 then out[#out + 1] = id end end
		return out, {}, {}
	end,
}
local function undo() staged, stagedOrder = {}, {} end
local function finishCommit()
	for id, n in pairs(staged) do learned[id] = (learned[id] or 0) + n end
	points = points - nstaged(); undo()
	evt(nil, "TRAIT_CONFIG_UPDATED", 7)
end
_G.C_ClassTalents = { GetActiveConfigID = function() return 6 + specGroup end, CanEditTalents = function() return not combat end,
	GetLastSelectedSavedConfigID = function() return 7 end, CommitConfig = function(saved) _G.savedArg = saved; return commitOK end }
_G.C_SpecializationInfo = { GetActiveSpecGroup = function() return specGroup end, GetSpecialization = function() return 1 end,
	GetSpecializationInfo = function() return 1482 end }
_G.C_Spell = { GetSpellTexture = function() return 1 end, GetSpellName = function(id) return "Spell" .. id end }

-- the game's talent window
local function widget(parent)
	local f = { scripts = {}, shown = true, parent = parent }
	f.HookScript = function(s, e, fn) s.scripts[e] = s.scripts[e] or {}; table.insert(s.scripts[e], fn) end
	f.fire = function(s, e) for _, fn in ipairs(s.scripts[e] or {}) do fn(s) end end
	f.SetShown = function(s, v) s.shown = v and true or false end
	f.IsVisible = function(s) return s.shown end
	f.GetFrameLevel = function() return 1010 end
	f.Show = function(s) s.shown = true end
	f.Hide = function(s) s.shown = false end
	f.CreateFontString = function() return { SetPoint = function() end, SetTextColor = function() end, SetWidth = function() end, SetText = function(_, v) f.rankText = v end } end
	f.CreateTexture = function() return setmetatable({}, { __index = function() return function() end end }) end
	f.CreateAnimationGroup = function(s)
		s.isGlow = true
		return { CreateAnimation = function() return setmetatable({}, { __index = function() return function() end end }) end,
			SetScript = function(a, _, fn) a.done = fn end, Play = function(a) a.plays = (a.plays or 0) + 1 end, Stop = function() end }
	end
	for _, k in ipairs({ "SetWidth", "SetFrameLevel", "RegisterEvent", "EnableMouse", "ClearAllPoints", "SetSize", "SetFrameStrata", "SetToplevel",
		"SetMovable", "RegisterForDrag" }) do f[k] = function() end end
	f.SetAllPoints = function(s, b) s.over = b end
	f.SetPoint = function(s, ...) s.point = { ... } end
	f.SetupMenu = function(s, g) s.generator = g end
	f.OverrideText = function(s, t) s.text = t end
	f.SetScript = function(_, e, fn) if e == "OnEvent" then evt = fn end end
	return f
end
local dropdown
local made, glowOn = {}, true
_G.CreateFrame = function(kind, _, parent, template)
	local f = widget(parent)
	made[#made + 1] = f
	if kind == "DropdownButton" then dropdown = f; f.template = template end
	return f
end
-- the game's help bubbles: pooled frames
local pool = {}
_G.TALENT_MICRO_BUTTON_UNSPENT_TALENTS = "You have unspent Talent points."
local function mouse(s, v) s.mouse = v end
_G.HelpTip = { framePool = { EnumerateActive = function() return pairs(pool) end }, Show = function(self, _, info)
	self.frame = self.frame or { alpha = 1, mouse = true, SetAlpha = function(s, v) s.alpha = v end, EnableMouse = mouse,
		CloseButton = { mouse = true, EnableMouse = mouse } }
	self.frame.info = info; pool[self.frame] = true
	return true
end }
local tipMade
_G.EventRegistry = { RegisterCallback = function(_, e, fn, owner) if e == "TalentDisplay.TooltipCreated" then tipMade = function(...) fn(owner, ...) end end end }
local db = {}
ns = { db = db, onLogin = {}, say = function(m) said[#said + 1] = m end,
	api = { playerKey = function() return "Ana-Forever" end, animOn = function(k) return k == "talentglow" and glowOn end } }
local root = { tracker = ns }
assert(loadfile(dir .. "/Tracker/TalentBuilds.lua"))("ForeverTrackerPlus", root)

-- the data: every build can be learned in its order, and has no more ranks than the talent
local builds, bad, short = 0, {}, 0
for c, d in pairs(ns.talentBuilds) do
	local keys = {}
	for _, b in ipairs(d.builds) do
		builds = builds + 1
		if keys[b[1]] then bad[#bad + 1] = b[1] end
		keys[b[1]] = true
		local have = {}
		for i = 1, #b[5] do
			local t = d.talents[("0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"):find(b[5]:sub(i, i), 1, true)]
			if not t then bad[#bad + 1] = c .. b[1] break end
			have[t[1]] = (have[t[1]] or 0) + 1
			if have[t[1]] > t[3] then bad[#bad + 1] = c .. b[1] end
		end
		if #b[5] > 51 then bad[#bad + 1] = c .. b[1] end
		if #b[5] < 51 then short = short + 1 end
	end
end
check("the data: " .. builds .. " builds, each with known talents and ranks", builds > 200 and #bad == 0)
check("nearly all have 51 points", short <= 6)
local sources = {}
for _, b in ipairs(ns.talentBuilds.MAGE.builds) do sources[b[2]] = true end
check("both sources, no Icy Veins", sources.wowhead and sources.wowtbc and not sources.icyveins)

assert(loadfile(dir .. "/Tracker/Talents.lua"))("ForeverTrackerPlus", root)
local api = ns.api
for _, f in ipairs(ns.onLogin) do f() end
check("no talent window yet: no dropdown", dropdown == nil)

local frame = widget()
frame.SearchBox = widget(frame)
frame.inspect = false
frame.IsInspecting = function(s) return s.inspect end
frame.UpdateInspecting = function() end
frame.shown = false
_G.PlayerSpellsFrame = { TalentsFrame = frame }
evt(nil, "ADDON_LOADED", "Blizzard_PlayerSpells")
check("the dropdown sits left of the search box", dropdown and dropdown.point[1] == "RIGHT" and dropdown.point[2] == frame.SearchBox
	and dropdown.point[3] == "LEFT" and dropdown.template == "WowStyle1DropdownTemplate")
check("no preset yet", dropdown.text == "Talent presets" and api.talentPreset() == nil)

-- the menu
local entries = {}
local function node(list)
	local m = { SetTag = function() end, CreateDivider = function() end }
	m.CreateTitle = function(_, t) list[#list + 1] = "# " .. t end
	m.CreateRadio = function(_, t, is, set) list[#list + 1] = t; entries[#entries + 1] = { t, is, set } end
	m.CreateCheckbox = function(_, t, is, set) list[#list + 1] = t; entries[t] = { t, is, set } end
	m.CreateButton = function(_, t) local sub = {}; list[#list + 1] = t; list[t] = sub; return node(sub) end
	return m
end
local list = {}
dropdown.generator(dropdown, node(list))
check("the menu: No preset, the three sites", list[1] == "No preset" and list[2] == "Wowhead" and list[3] == "wowtbc.gg" and list[4] == "WoWSims" and #list.WoWSims > 5 and not list["Icy Veins"])
check("a site's builds are under their spec", list.Wowhead[1]:sub(1, 2) == "# " and #list.Wowhead > 10)

-- pick a preset in the window: the points are placed, not learned
frame.shown = true
points = 2
api.talentPick("wowhead-frost-leveling-1-60")
local build = api.talentPreset()
local order = api.talentBuildPoints(build)
check("the dropdown names the preset", dropdown.text == "Frost - Leveling 1-60")
check("two points placed, in the guide's order", nstaged() == 2 and stagedOrder[1] == order[1][1] and stagedOrder[2] == order[2][1])
check("nothing learned", next(learned) == nil)
dropdown:fire("OnEnter")
check("the tooltip shows the next talents", tip[1] == "Frost - Leveling 1-60" and tip[2] == "From Wowhead" and #tip >= 4)

-- closing the window takes them back
frame.shown = false; frame:fire("OnHide")
check("closed without Apply Changes: taken back", nstaged() == 0)
frame.shown = true; frame:fire("OnShow"); runTimers()
check("opened again: placed again", nstaged() == 2)

-- the game's Apply Changes
C_ClassTalents.CommitConfig()
frame.shown = false; frame:fire("OnHide")
check("the window closes while the game learns: not taken back", nstaged() == 2)
finishCommit(); runTimers()
check("Apply Changes: learned", ranks(order[1][1]) == 2 or ranks(order[2][1]) == 1)
check("and no point left", points == 0)

-- the game's undo button, then close: learned points are never refunded
points = 1
frame.shown = true; frame:fire("OnShow"); runTimers()
check("a new point is placed", nstaged() == 1)
local total = function() local n = 0; for _, v in pairs(learned) do n = n + v end; return n end
undo()
frame.shown = false; frame:fire("OnHide")
check("undone by hand, then closed: learned points stay", total() == 2)

-- a new level
shown = nil
evt(nil, "PLAYER_LEVEL_UP", 21); runTimers()
check("a new level: asked", shown == "FOREVERTRACKERPLUS_TALENTS")
check("the popup names the next talent and its rank", popupText:find("Spell" .. order[3][2], 1, true) ~= nil and popupText:find("/" .. order[3][3], 1, true) ~= nil)
check("nothing placed while it asks", nstaged() == 0 and total() == 2)
StaticPopupDialogs.FOREVERTRACKERPLUS_TALENTS.OnAccept()
check("Learn: committed with that one point", nstaged() == 1 and stagedOrder[1] == order[3][1])
check("the active config's own ID is not passed as a saved loadout", savedArg == nil)
finishCommit(); runTimers()
check("learned", total() == 3 and points == 0)

-- the commit fails: taken back, told
points = 1
evt(nil, "PLAYER_LEVEL_UP", 22); runTimers()
StaticPopupDialogs.FOREVERTRACKERPLUS_TALENTS.OnAccept()
said = {}
shown = nil
evt(nil, "CONFIG_COMMIT_FAILED", 7); runTimers()
check("the game could not learn it: taken back and told", nstaged() == 0 and #said == 1 and total() == 3)
check("and asked again", shown == "FOREVERTRACKERPLUS_TALENTS" and StaticPopupDialogs.FOREVERTRACKERPLUS_TALENTS.button1 == "Apply Changes")
commitOK = false
StaticPopupDialogs.FOREVERTRACKERPLUS_TALENTS.OnAccept()
check("the game refused: taken back", nstaged() == 0)
commitOK = true; runTimers()

-- combat: waits
combat, shown = true, nil
evt(nil, "PLAYER_LEVEL_UP", 23); runTimers()
check("in combat: not asked", shown == nil and nstaged() == 0)
combat = false
evt(nil, "PLAYER_REGEN_ENABLED")
check("combat over: asked", shown ~= nil)

-- a closed talent is skipped; two points ask for two
points, shown = 2, nil
closed[order[4][1]] = true
evt(nil, "PLAYER_LEVEL_UP", 24); runTimers()
check("a talent the game refuses is skipped, the points still go in", shown ~= nil and popupText:find("apply these talents", 1, true) ~= nil)
closed = {}

-- switches
shown = nil
entries["Ask at each new level"][3]()
evt(nil, "PLAYER_LEVEL_UP", 25); runTimers()
check("\"Ask at each new level\" off: not asked", shown == nil and db.talentAsk == false)
entries["Ask at each new level"][3]()
check("and on again", db.talentAsk ~= false)
db.talentPresets = false; api.talentPresetRefresh()
evt(nil, "PLAYER_LEVEL_UP", 26); runTimers()
check("presets off: no dropdown, not asked", dropdown.shown == false and shown == nil)
db.talentPresets = nil; api.talentPresetRefresh()
frame.inspect = true; frame:UpdateInspecting()
check("hidden while you inspect a player", dropdown.shown == false)
frame.inspect = false; frame:UpdateInspecting()
check("back for your own talents", dropdown.shown == true)

-- dual spec: each group has its own preset
specGroup = 2; evt(nil, "ACTIVE_COMBAT_CONFIG_CHANGED", 8)
check("the other spec has no preset", api.talentPreset() == nil and dropdown.text == "Talent presets")
specGroup = 1; evt(nil, "ACTIVE_COMBAT_CONFIG_CHANGED", 7)
check("the first spec keeps its preset", dropdown.text == "Frost - Leveling 1-60")

-- points outside the build, then no preset
learned[ns.talentBuilds.MAGE.talents[18][1]] = 1
dropdown:fire("OnEnter")
local stray = false
for _, l in ipairs(tip) do if l:find("not in this build", 1, true) then stray = true end end
check("the tooltip counts points outside the build", stray)
shown = nil
api.talentPick(nil)
evt(nil, "PLAYER_LEVEL_UP", 27); runTimers()
check("No preset: not asked, nothing placed", shown == nil and nstaged() == 0)

-- a whole climb from 10 to 60 gives the guide's build
learned, points = {}, 0
api.talentPick("wowhead-frost-leveling-1-60")
for l = 10, 60 do
	points, level, shown = points + 1, l, nil
	evt(nil, "PLAYER_LEVEL_UP", l); runTimers()
	if shown then StaticPopupDialogs.FOREVERTRACKERPLUS_TALENTS.OnAccept(); finishCommit(); runTimers() end
end
check("level 10 to 60 with Learn each time: the whole build", total() == 51 and #api.talentMissing() == 0)

-- the gold glow on filled-in talents
local function glowing() local n, last = 0, nil; for _, f in ipairs(made) do if f.isGlow and f.shown then n, last = n + 1, f end end; return n, last end
learned, points = {}, 2
api.talentPick(nil)
frame.nodeIDToButton = setmetatable({}, { __index = function(t, id) local b = widget(); t[id] = b; return b end })
frame.shown = true
api.talentPick("wowhead-frost-leveling-1-60"); runTimers()
local n, g = glowing()
check("two points in one talent: one glow, on its button", n == 1 and g.point[2] == frame.nodeIDToButton[order[1][1]] and g.anim.plays == 1)
g.anim.done()
check("the glow goes away when done", glowing() == 0)
frame.shown = false; frame:fire("OnHide")
glowOn = false
frame.shown = true; frame:fire("OnShow"); runTimers()
check("its switch off: the talents are filled in without a glow", glowing() == 0 and nstaged() == 2)
glowOn = true
frame.shown = false; frame:fire("OnHide")
-- the plan: planned talents (3.3.4: the levels they are taken at, was the rank) and the next one
local function planned()
	local n, texts, arrow = 0, {}, nil
	for _, f in ipairs(made) do
		if f.shown and f.over then n, texts[f.over] = n + 1, f.rankText end
		if f.shown and f.point and f.point[1] == "LEFT" and f.point[3] == "RIGHT" then arrow = f end
	end
	return n, texts, arrow
end
check("window closed: no plan", planned() == 0 and select(3, planned()) == nil)
points = 2
frame.shown = true; frame:fire("OnShow"); runTimers()
local after = api.talentMissing()
local kinds, seenIds = 0, {}
for _, e in ipairs(after) do if not seenIds[e[1][1]] then seenIds[e[1][1]] = true; kinds = kinds + 1 end end
local pn, ptexts, pa = planned()
check("a mark on each talent to come, none on the others", pn == kinds and kinds > 5)
check("the arrow is on the next talent after the placed points", pa and pa.point[2] == frame.nodeIDToButton[after[1][1][1]])
do -- 2 placed points at level 60 with 2 free: the third point is over the last level
	local lv = level
	level = 22
	evt(nil, "TRAIT_NODE_CHANGED", 1); runTimers()
	local _, t = planned()
	local id = after[1][1][1]
	local first
	for _, e in ipairs(api.talentTrail(7, api.talentPreset()).points) do if e[1][1] == id then first = first or e[3] end end
	check("each planned talent shows the level it is taken at", first == 23 and t[frame.nodeIDToButton[id]]:sub(1, 2) == "23" and ptexts ~= nil)
	level = lv
end
undo(); evt(nil, "TRAIT_NODE_CHANGED", order[1][1]); runTimers()
check("points taken out: the arrow moves back", select(3, planned()).point[2] == frame.nodeIDToButton[order[1][1]])
db.talentPlan = false; api.talentPresetRefresh(); runTimers()
check("\"Show planned talents\" off: no marks, no arrow", planned() == 0 and select(3, planned()) == nil)
db.talentPlan = nil; api.talentPresetRefresh(); runTimers()
check("on again: they are back", planned() == #(function() local s, o = {}, {}; for _, t in ipairs(order) do if not s[t[1]] then s[t[1]] = true; o[#o + 1] = t end end; return o end)())
api.talentPick(nil); runTimers()
check("No preset: no plan", planned() == 0)
frame.shown = false; frame:fire("OnHide")
check("the switch is on the Animations page", io.open(dir .. "/Tracker/Animations.lua"):read("a"):find('key = "talentglow"', 1, true) ~= nil)

-- the preset's lines on the talents' tooltips
local function tipOf(id)
	tip = {}
	tipMade({ GetNodeID = function() return id end, GetTalentFrame = function() return frame end }, GameTooltip)
	return table.concat(tip, "|")
end
learned, points, level = {}, 0, 20; undo()
local shownConfig = 6 + specGroup
frame.GetConfigID = function() return shownConfig end
frame.shown = true
api.talentPick("wowhead-frost-leveling-1-60"); runTimers()
local first, total, lone = order[1][1], 0, nil
for _, t in ipairs(order) do if t[1] == first then total = total + 1 end end
local text = tipOf(first)
check("next talent: its points and the level it is taken at", text:find(("puts %d of %d"):format(total, order[1][3]), 1, true)
	and text:find("This is your next talent", 1, true) and text:find("Take it at level 21", 1, true))
local inBuild = {}
for _, t in ipairs(order) do inBuild[t[1]] = true end
for _, t in ipairs(ns.talentBuilds.MAGE.talents) do if not inBuild[t[1]] then lone = t[1] end end
check("a talent the build does not take says so", tipOf(lone):find("Not in this build", 1, true))
learned[lone] = 1
check("a point outside the build is counted", tipOf(lone):find("You have 1 point here that the build does not use", 1, true))
learned = { [first] = total }
check("all points learned: Done, no level", tipOf(first):find("|Done.", 1, true) and not tipOf(first):find("Take it", 1, true))
learned, level = {}, 60
check("no levels left: it says so, no level over 60", tipOf(first):find("No points are left", 1, true) and not tipOf(first):find("level 6", 1, true))
level, points = 20, 1
api.talentPlace()
check("a filled-in point says it is not learned yet", tipOf(first):find("not learned yet", 1, true))
api.talentTakeBack()
check("a free point: you can take it now", tipOf(first):find("free point here now", 1, true))
shownConfig = 99; api.talentPresetRefresh(); runTimers()
check("the other spec's tab: no marks and no lines", planned() == 0 and tipOf(first) == "")
shownConfig = 6 + specGroup
db.talentTip = false
check("switched off: no lines", tipOf(first) == "")
db.talentTip = nil
api.talentPick(nil)
check("No preset: no lines", tipOf(first) == "")
frame.shown = false; frame:fire("OnHide")

-- the game's bubble
HelpTip:Show(nil, { text = TALENT_MICRO_BUTTON_UNSPENT_TALENTS })
local bub = HelpTip.frame
check("the unspent points bubble: not seen, takes no clicks", bub.alpha == 0 and not bub.mouse and not bub.CloseButton.mouse)
HelpTip:Show(nil, { text = "Another tip" })
check("the same frame for another tip: seen again", bub.alpha == 1 and bub.mouse and bub.CloseButton.mouse)
db.talentBubble = true
HelpTip:Show(nil, { text = TALENT_MICRO_BUTTON_UNSPENT_TALENTS })
check("switched back on: the bubble shows", bub.alpha == 1 and bub.mouse)
db.talentBubble = nil; api.talentBubbles()
check("and hidden again at once", bub.alpha == 0)

-- a new level with no preset
local buttons = {}
local blank = { SetAllPoints = function() end }
ns.api.themeKit = { C = {}, solid = function() return blank end, border = function() end,
	makeButton = function(_, text, _, fn) local b = widget(); buttons[text] = fn; return b end }
learned, points, level, shown = {}, 1, 20, nil; undo()
api.talentPick(nil)
local before = #made
combat = true
evt(nil, "PLAYER_LEVEL_UP", 21); runTimers()
check("no preset, in combat: no window yet", #made == before)
combat = false
evt(nil, "PLAYER_REGEN_ENABLED")
local win = made[before + 1]
check("combat over: the preset window, not the talent popup", win and win.shown and shown == nil)
check("it has the preset menu", dropdown.parent == win and dropdown.generator ~= nil)
buttons["Not now"]()
check("Not now: closed", win.shown == false)
evt(nil, "PLAYER_LEVEL_UP", 22); runTimers()
check("the next level: shown again", win.shown)
api.talentPick("wowhead-frost-leveling-1-60"); runTimers()
check("preset picked there: closed, the talent popup asks, nothing is left placed", not win.shown and shown == "FOREVERTRACKERPLUS_TALENTS" and nstaged() == 0)
api.talentPick(nil)
evt(nil, "PLAYER_LEVEL_UP", 23); runTimers()
buttons["Do not remind me again"]()
check("Do not remind me: closed and saved", not win.shown and db.talentPickAsk == false)
evt(nil, "PLAYER_LEVEL_UP", 24); runTimers()
check("and it stays away", not win.shown)
db.talentPickAsk, points = nil, 0
evt(nil, "PLAYER_LEVEL_UP", 25); runTimers()
check("no free point: no window", not win.shown)

-- 3.3.4: a point the game will not take back in a fight is taken back after it, not forgotten
do
	api.talentPick("wowhead-frost-leveling-1-60"); runTimers()
	learned = {}; undo(); points, shown = 1, nil
	local n = #api.talentPlace()
	combat = true
	api.talentTakeBack()
	check("a fight: the point cannot be taken back yet", n == 1 and nstaged() == 1)
	combat = false
	evt(nil, "PLAYER_REGEN_ENABLED")
	check("after the fight it is", nstaged() == 0)
	-- a point you placed yourself, then closed the window: the popup names it as well as ours
	points = 2
	local mine
	for _, t in ipairs(ns.talentBuilds[class].talents) do
		if ranks(t[1]) == 0 and not closed[t[1]] then mine = t end
	end
	C_Traits.PurchaseRank(7, mine[1]); staged = { [mine[1]] = 1 }; stagedOrder = { mine[1] }
	api.talentAskNow()
	check("the popup names your own point too", shown ~= nil and popupText:find("Spell" .. mine[2], 1, true) ~= nil and nstaged() == 1)
	undo(); points, shown = 0, nil; StaticPopup_Hide("FOREVERTRACKERPLUS_TALENTS")
	api.talentPick(nil); runTimers()
end

-- your talents change while the level popup is open
local POPUP = "FOREVERTRACKERPLUS_TALENTS"
local function accept() local fn = StaticPopupDialogs[POPUP].OnAccept; shown = nil; fn(); runTimers() end -- as the game: closed by the click
local other = lone
local function names(id) return popupText:find("Spell" .. talent(id)[2], 1, true) ~= nil end
local function level1(n)
	learned, points, level, shown = {}, n, 20, nil; undo()
	if not api.talentPreset() then api.talentPick("wowhead-frost-leveling-1-60") end
	evt(nil, "PLAYER_LEVEL_UP", 21); runTimers()
end
level1(1)
check("popup: the next talent", shown == POPUP and names(first))
frame.shown = true; frame:fire("OnShow"); runTimers()
check("the talent window opens: the popup stays", shown == POPUP and nstaged() == 1)
frame.shown = false; frame:fire("OnHide"); runTimers()
check("and closes: the popup stays", shown == POPUP and nstaged() == 0)
learned[other] = 1; points = 0; evt(nil, "TRAIT_CONFIG_UPDATED", 7); runTimers()
check("you spent the point yourself: the popup closes", shown == nil)
level1(1)
frame.shown = true; frame:fire("OnShow"); runTimers()
undo(); C_Traits.PurchaseRank(7, other); runTimers()
check("you swapped the talent in the window: the popup closes, your pick stays", shown == nil and staged[other] == 1)
level1(1)
frame.shown = true; frame:fire("OnShow"); runTimers()
undo(); C_Traits.PurchaseRank(7, other) -- clicked before the popup could close
savedArg = "none"
accept()
check("clicked at once: nothing learned, asks again with the right name", savedArg == "none" and shown == POPUP and names(other) and not names(first))
accept()
check("then it learns your pick", savedArg ~= "none" and stagedOrder[1] == other and nstaged() == 1)
finishCommit(); runTimers()
frame.shown = false; frame:fire("OnHide")
check("the next level goes on with the build", (function() points = 1; evt(nil, "PLAYER_LEVEL_UP", 22); runTimers(); return shown == POPUP and names(first) end)())
points, savedArg = 2, "none"; accept()
check("one more point came: asks again for both, learns nothing unseen", savedArg == "none" and shown == POPUP and nstaged() == 0)
evt(nil, "ACTIVE_COMBAT_CONFIG_CHANGED", 7)
check("the other dual spec: the popup closes", shown == nil)

local toc = io.open(dir .. "/ForeverTrackerPlus.toc"):read("a")
check("in the toc, data first", (toc:find("Tracker/TalentBuilds.lua", 1, true) or 9e9) < (toc:find("Tracker/Talents.lua", 1, true) or 0))
print(pass and "PASS" or "FAILED")
