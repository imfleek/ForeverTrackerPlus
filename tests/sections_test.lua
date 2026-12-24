-- 3.3.4: the tracker's sections in the Trail look (Own/Recipes.lua, Own/Legacy.lua, Own/Battleground.lua,
-- Reputation.lua), with the real toolkit (Trail.lua). Run from tests/: texlua sections_test.lua ..
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c and true or false end

local t = 1000
local M = {}
local function obj(parent)
	return setmetatable({ parent = parent, w = 0, h = 0, shown = true, points = {}, scripts = {}, alpha = 1 }, { __index = function(_, k)
		if M[k] then return M[k] end
		for _, verb in ipairs({ "Set", "Get", "Enable", "Register", "Clear", "Add" }) do
			if type(k) == "string" and k:sub(1, #verb) == verb then return function() end end
		end
	end })
end
M.SetSize = function(s, w, h) s.w, s.h = w, h end
M.SetWidth = function(s, w) s.w = w end
M.SetHeight = function(s, h) s.h = h end
M.GetWidth = function(s) return s.w end
M.GetHeight = function(s) return s.h end
M.Show = function(s) s.shown = true end
M.Hide = function(s) s.shown = false end
M.SetShown = function(s, v) s.shown = v and true or false end
M.IsShown = function(s) return s.shown end
M.IsVisible = function(s) local o = s; while o do if not o.shown then return false end o = o.parent end return true end
M.SetText = function(s, v) s.text = tostring(v or "") end
M.GetText = function(s) return s.text end
M.SetFont = function(s, _, size) s.size = size end
M.GetStringWidth = function(s) return #((s.text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) * (s.size or 12) * 0.55 end
M.GetStringHeight = function(s) return s.size or 12 end
M.ClearAllPoints = function(s) s.points = {} end
M.SetPoint = function(s, ...) s.points[#s.points + 1] = { ... } end
M.GetPoint = function(s, i) if s.points[i or 1] then return table.unpack(s.points[i or 1]) end end
M.SetVertexColor = function(s, ...) s.color = { ... } end
M.SetColorTexture = function(s, ...) s.color = { ... } end
M.SetTexture = function(s, f) s.file = f end
M.SetScript = function(s, k, f) s.scripts[k] = f end
M.GetScript = function(s, k) return s.scripts[k] end
M.GetFrameLevel = function() return 1 end
M.GetEffectiveScale = function() return 1 end
M.GetFrameStrata = function() return "LOW" end
M.GetLeft = function() return 0 end
M.SetAlpha = function(s, a) s.alpha = a end
M.SetParent = function(s, p) s.parent = p end
for _, k in ipairs({ "CreateTexture", "CreateFontString", "CreateMaskTexture" }) do M[k] = function(s) return obj(s) end end

local inst = { "Elsewhere", "none", 0, "", 0, 0, false, 1 }
local pois, winner, state = {}, nil, 2
local SECRET = {}
local env = setmetatable({
	CreateFrame = function(_, _, parent) return obj(parent) end, UIParent = obj(),
	GetTime = function() return t end, InCombatLockdown = function() return false end,
	issecretvalue = function(v) return v == SECRET end,
	GetInstanceInfo = function() return table.unpack(inst) end,
	GetBattlefieldWinner = function() return winner end,
	C_PvP = { GetActiveMatchState = function() return state end },
	UnitFactionGroup = function() return "Alliance" end,
	C_Map = { GetBestMapForUnit = function() return 1429 end, GetMapInfo = function(m) return { name = m == 1429 and "Elwynn Forest" or "Westfall" } end,
		GetWorldPosFromMapPos = function(_, v) return 0, { x = v.x * 1000, y = v.y * 1000 } end },
	CreateVector2D = function(x, y) return { x = x, y = y } end,
	C_AreaPoiInfo = { GetAreaPOIForMap = function() local r = {} for i in pairs(pois) do r[#r + 1] = i end table.sort(r) return r end,
		GetAreaPOIInfo = function(_, i) return pois[i] end },
	UnitName = function(u) return u == "player" and "Tester" or u == "target" and "Grunt" or nil end,
	GetRealmName = function() return "Realm" end,
	UnitHealth = function() return 28 end, UnitHealthMax = function() return 100 end,
	hooksecurefunc = function() end, GameTooltip = obj(),
}, { __index = _G })
env._G = env
for i, n in ipairs({ "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }) do env["FACTION_STANDING_LABEL" .. i] = n end
local me = { continent = 0, x = 300, y = 300 }
local laid = 0
local ns = { api = { playerWorldPos = function() return me end, ownBgChanged = function() laid = laid + 1 end,
	ownLegacyChanged = function() laid = laid + 1 end }, onLogin = {}, db = {} }
local api, db = ns.api, ns.db
local note
api.ownHeaderNote = function(key, text) note = { key, text } end
for _, f in ipairs({ "Trail", "RecipeBands", "Own/Recipes", "Own/Legacy", "Own/Battleground", "Reputation" }) do
	assert(loadfile(dir .. "/Tracker/" .. f .. ".lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
end
for _, f in ipairs(ns.onLogin) do f() end
local D, host = api.sectionDrawers, obj()
check("the three blocks draw themselves", D.ownProfCollapsed and D.ownLegacyCollapsed and D.ownBgCollapsed)
for key, draw in pairs(D) do check(key .. ": folded before it was ever drawn: no error", pcall(draw) and draw() == nil) end
-- every text a pool shows now
local function texts(pool)
	local out = {}
	for i = 1, pool.kinds.text and pool.kinds.text.used or 0 do out[#out + 1] = pool.kinds.text[i] end
	return out
end
local function has(pool, s)
	for i, fs in ipairs(texts(pool)) do
		if ((fs.text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")):find(s, 1, true) then return fs, i end
	end
end
-- the section's own frame: the one the clickers get as their parent
local clicks = {}

---------------------------------------------------------------------------------------------------------------------
-- Professions
---------------------------------------------------------------------------------------------------------------------
do
	api.ownRecipeClicker = function(parent, area, r, item) clicks[#clicks + 1] = { parent = parent, area = area, item = item } end
	local r = { id = 1, name = "Green Iron Hauberk", icon = 5, reagents = { { itemID = 1, name = "Jade", have = 2, need = 2 },
		{ itemID = 2, name = "Iron Bar", have = 14, need = 20 } },
		difficulty = { band = "yellow", color = { 1, 1, 0 }, chance = 0.72, skill = 187, bands = { 150, 170, 190, 210, line = 164 } } }
	local h, n = D.ownProfCollapsed(host, 248, 24, { { title = r.name, item = r, lines = {}, color = r.difficulty.color } })
	local pool = clicks[1].parent.pool
	check("professions: it has a height, your skill at the header's right", type(h) == "number" and h > 50 and n == "Blacksmithing 187")
	check("professions: reagents ready of all, the skill point chance", has(pool, "1 of 2") and has(pool, "Skill point chance: 72%"))
	local _, iron = has(pool, "14/20 Iron Bar")
	local _, jade = has(pool, "2/2 Jade")
	check("professions: the missing reagent first", iron and jade and iron < jade)
	check("professions: a click for the recipe and for each reagent", #clicks == 3 and clicks[1].item == nil and clicks[2].item == 2 and clicks[3].item == 1)
	r.difficulty.band, r.difficulty.chance, r.difficulty.skill = "red", 0, 100
	D.ownProfCollapsed(host, 248, 24, { { title = r.name, item = r, lines = {} } })
	check("professions: too hard: the skill it needs, no chance", has(pool, "Needs skill 150") and not has(pool, "chance"))
	r.difficulty = nil
	local _, none = D.ownProfCollapsed(host, 248, 24, { { title = r.name, item = r, lines = {} } })
	check("professions: a recipe with no known bands: no bar, no chance, no skill", none == nil and not has(pool, "chance"))
	D.ownProfCollapsed()
	check("professions: folded: hidden", clicks[1].parent.shown == false)
end

---------------------------------------------------------------------------------------------------------------------
-- Legacy Challenges
---------------------------------------------------------------------------------------------------------------------
do
	clicks = {}
	api.ownLegacyClicker = function(parent, area, a, spot) clicks[#clicks + 1] = { parent = parent, spot = spot } end
	local names = { "Goldshire", "Far Place", "Near Place", "Other Zone", "No Place" }
	-- map places: 700 and 100 yards away, and one in Westfall
	ns.legacySpots = ";5:2:1429:1000:300;5:3:1429:400:300;5:4:1436:310:300;"
	db.legacyTracked = { ["Tester-Realm"] = { 5 } }
	env.GetAchievementInfo = function(id) return id, "Explore", 0, false, 0, 0, 0, "d", 0, 9 end
	env.GetAchievementNumCriteria = function() return #names end
	env.GetAchievementCriteriaInfo = function(_, k) return names[k], 0, k == 1, 0, 0, nil, 0, 0, "", k end
	local function draw()
		local a = api.ownLegacy()[1]
		return D.ownLegacyCollapsed(host, 248, 24, { { title = "Explore (1/5)", item = a, lines = {} } }), a
	end
	local h, a = draw()
	check("legacy: your zone first, the nearest first, then the rest", a.lines[1].step.name == "Near Place" and a.lines[2].step.name == "Far Place"
		and a.lines[3].step.name == "Other Zone" and a.lines[4].step.name == "No Place")
	local pool = clicks[1].parent.pool
	check("legacy: steps done as a number, the yards of each place", h > 40 and has(pool, "1") and has(pool, " / 5")
		and has(pool, "100 yds") and has(pool, "700 yds"))
	local row = pool.kinds.trail[1]
	check("legacy: a stop for each step: done, next, to do", row.nodes[1].ftpState == "done" and row.nodes[2].ftpState == "next"
		and row.nodes[5].ftpState == "todo" and not row.nodes[6])
	check("legacy: a click on a place goes to it", clicks[2].spot and clicks[2].spot.x == 0.4)
	me = { continent = 0, x = 350, y = 300 }
	laid = 0
	api.legacyYardTick()
	check("legacy: you walk: the yards follow, no new layout", has(pool, "50 yds") and laid == 0)
	me = { continent = 0, x = 900, y = 300 }
	api.legacyYardTick()
	check("legacy: another place is nearer now: drawn again", laid == 1)
	api.playerWorldPos = function() return nil end
	check("legacy: no position (a dungeon): no yards, no error", draw() and has(pool, "in this zone") and has(pool, "Westfall")
		and not has(pool, " yds") and pcall(api.legacyYardTick))
	names = {}
	for i = 1, 26 do names[i] = "Step " .. i end
	draw()
	check("legacy: too many steps for stops: a bar", pool.kinds.trail.used == 0 and pool.kinds.bar.used == 1)
end

---------------------------------------------------------------------------------------------------------------------
-- Battleground
---------------------------------------------------------------------------------------------------------------------
local function drawBg() return D.ownBgCollapsed(host, 248, 24, api.ownBattleground()) end
local function pool() return (api.bgViewForTests()).pool end
do
	inst = { "Arathi Basin", "pvp", 0, "", 15, 0, false, 529 }
	pois = { { name = "Stables", textureIndex = 38 }, { name = "Farm", textureIndex = 33 }, { name = "Lumber Mill", textureIndex = 21 },
		{ name = "Gold Mine", textureIndex = 20 }, { name = "Blacksmith", textureIndex = 28 } }
	local a, h, ba, bh = 1400, 860, 2, 2
	local function icons(n) local l = {} for i = 1, 5 do l[i] = { iconState = i <= n and 2 or 1 } end return l end
	env.C_UIWidgetManager = {
		GetDoubleStatusBarWidgetVisualizationInfo = function(id) if id == 1671 then return { shownState = 1, leftBarValue = a, rightBarValue = h, leftBarMax = 2000 } end end,
		GetDoubleStateIconRowVisualizationInfo = function() return { shownState = 1, leftIcons = icons(ba), rightIcons = icons(bh) } end }
	api.bgEnter()
	check("bg: you just came in: nobody's base is known", api.bgOwnerOf("Stables") == nil and api.bgOwnerOf("Gold Mine") == nil)
	api.bgScoreTick()
	check("bg: the game counts another number of bases: still not known", api.bgOwnerOf("Stables") == nil)
	ba, bh = 3, 1
	api.bgScoreTick()
	check("bg: the game's count agrees with the map: known", api.bgOwnerOf("Stables") == "Alliance" and api.bgOwnerOf("Gold Mine") == "Horde"
		and api.bgOwnerOf("Lumber Mill") == nil)
	local tall, n, title = drawBg()
	check("bg: its name and 'Battleground' on the header", tall > 100 and title == "Arathi Basin" and n == "Battleground")
	local view, rings, live, rows, falls = api.bgViewForTests()
	check("bg: who wins and the end score beside the big time", has(pool(), "Alliance wins") and has(pool(), "2000-"))
	check("bg: both scores on their way", #rows() == 2 and rows()[1].text.text == "1400" and rows()[2].text.text == "860"
		and rows()[1].fill.w > rows()[2].fill.w)
	check("bg: five bases", rings["node:Stables"].shown and rings["node:Lumber Mill"].shown and rings["node:Gold Mine"].shown)
	check("bg: a held base in its side's colour, a free one grey", rings["node:Stables"].ring.color[3] == 1 and rings["node:Gold Mine"].ring.color[1] > 0.9
		and rings["node:Lumber Mill"].ring.color[1] < 0.3)
	laid = 0
	a = 1410; api.bgScoreTick()
	check("bg: the score goes up: the line moves, no new layout", rows()[1].text.text == "1410" and laid == 0)
	-- the Horde takes the Farm of the Alliance
	local said = {}
	env.DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) said[#said + 1] = m end }
	pois[2].textureIndex = 34; api.bgScanNodes(false)
	check("bg: a base being taken is nobody's", api.bgOwnerOf("Farm") == nil and laid > 0)
	drawBg()
	check("bg: its time under it", has(pool(), "1:00") and falls() == nil)
	t = t + 30; api.bgTickForTests()
	check("bg: the ring fills as the time runs", math.abs(rings["node:Farm"].arc.share - 0.5) < 0.01 and has(pool(), "0:30"))
	t = t + 22; laid = 0; api.bgTickForTests()
	check("bg: your base in its last 10 s: a new layout for the warning line", laid > 0)
	drawBg()
	check("bg: '... falls in 8 seconds!'", falls() and falls().text == "Farm falls in 8 seconds!")
	db.ownBgWarn = false; drawBg()
	check("bg: Node warnings off: no such line", falls() == nil)
	db.ownBgWarn = nil
	t = t + 9; api.bgTickForTests()
	pois[2].textureIndex = 35; api.bgScanNodes(false)
	check("bg: taken: it is the Horde's", api.bgOwnerOf("Farm") == "Horde")
	-- the settings
	db.bgScore = false; drawBg()
	check("bg: settings: Score off: no headline, no score lines", rows() == nil and not has(pool(), "Alliance wins"))
	db.bgScore = nil; db.bgNodes = false; drawBg()
	check("bg: settings: Nodes off: no bases", not rings["node:Stables"].shown)
	db.bgNodes = nil
	-- the resurrection waves
	state = 3; api.bgRezEvent("PVP_MATCH_STATE_CHANGED")
	t = t + 16; drawBg()
	check("bg: the next wave and the two after it", has(pool(), "Resurrection") and has(pool(), "0:17") and rings.rez1.text.text == "0:49"
		and rings.rez2.text.text == "1:20")
	db.ownBg = false
	D.ownBgCollapsed()
	check("bg: switched off or folded: hidden", view.shown == false and #live == 0)
	db.ownBg = nil

	-- the result banner: once a match, also after a loading screen
	local banners = 0
	api.animEnabled = function(kind) return kind == "bgresult" end
	api.showResultBanner = function() banners = banners + 1 end
	winner = 1
	api.bgResultTick(); api.bgResultTick()
	check("result: one banner", banners == 1)
	api.bgEnter(); api.bgResultTick()
	check("result: a loading screen in the same match: not again", banners == 1)
	check("result: and the bases are still known", api.bgOwnerOf("Farm") == "Horde")
	winner = nil
	api.bgRezEvent("PVP_MATCH_STATE_CHANGED")
	winner = 0
	api.bgResultTick()
	check("result: the gates of a new match open: its own banner", banners == 2)
	inst = { "Orgrimmar", "none", 0, "", 0, 0, false, 1 }; api.bgEnter()
	check("bg: you left: nothing of it is kept", api.bgOwnerOf("Farm") == nil)
	inst = { "Arathi Basin", "pvp", 0, "", 15, 0, false, 529 }; api.bgEnter(); api.bgResultTick()
	check("result: the next match: again", banners == 3)
	winner, api.showResultBanner, api.animEnabled = nil, nil, nil
end
do -- a base defended goes back to the other side; Darkspear Islands: only what was seen
	env.C_UIWidgetManager = nil
	inst = { "Darkspear Islands", "pvp", 0, "", 15, 0, false, 2997 }
	pois = { { name = "Shipwrecked Cove", textureIndex = 500 }, { name = "Ruins", textureIndex = 501 } }
	api.bgEnter(); drawBg()
	local _, rings = api.bgViewForTests()
	check("bg: Darkspear Islands: its bases show, their side is not known", rings["node:Ruins"].shown and api.bgOwnerOf("Ruins") == nil)
	api.bgSystemMessage("CHAT_MSG_BG_SYSTEM_HORDE", "Grunt has assaulted the Ruins!")
	api.bgSystemMessage("CHAT_MSG_BG_SYSTEM_ALLIANCE", "The Horde has taken the Ruins!")
	check("bg: the message names the side that took it", api.bgOwnerOf("Ruins") == "Horde")
	api.bgSystemMessage("CHAT_MSG_BG_SYSTEM_ALLIANCE", "Footman has assaulted the Ruins!")
	check("bg: assaulted: nobody's", api.bgOwnerOf("Ruins") == nil)
	api.bgSystemMessage("CHAT_MSG_BG_SYSTEM_HORDE", "Grunt has defended the Ruins!")
	check("bg: defended: the Horde's again", api.bgOwnerOf("Ruins") == "Horde")
end
do -- flags
	inst = { "Warsong Gulch", "pvp", 0, "", 10, 0, false, 489 }
	pois = {}
	api.bgEnter(); drawBg()
	check("bg: nothing to show: says so", has(pool(), "No timers running"))
	api.bgSystemMessage("CHAT_MSG_BG_SYSTEM_HORDE", "The Alliance Flag was picked up by Grunt!")
	drawBg()
	local _, rings = api.bgViewForTests()
	check("bg: who has the flag; no health the game did not tell", has(pool(), "Alliance flag") and has(pool(), "Grunt") and not has(pool(), "health"))
	api.bgCarrierTick()
	check("bg: the carrier's health when it is known", has(pool(), "28% health") and math.abs(rings["carrier:Alliance"].arc.share - 0.28) < 0.01
		and rings["carrier:Alliance"].glow.shown)
	env.UnitHealth = function() return SECRET end
	check("bg: a secret health: none, no error", pcall(api.bgCarrierTick) and not has(pool(), "28%"))
	api.bgSystemMessage("CHAT_MSG_BG_SYSTEM_ALLIANCE", "The Alliance flag was dropped by Grunt!")
	drawBg()
	check("bg: a dropped flag", has(pool(), "dropped"))
end
do -- queues
	inst = { "Orgrimmar", "none", 0, "", 0, 0, false, 1 }
	api.bgEnter()
	local expires = 80
	env.GetMaxBattlefieldID = function() return 2 end
	env.GetBattlefieldStatus = function(i) return i == 1 and "queued" or "confirm", i == 1 and "Arathi Basin" or "Alterac Valley" end
	env.GetBattlefieldTimeWaited = function() return 192000 end
	env.GetBattlefieldEstimatedWaitTime = function() return 360000 end
	env.GetBattlefieldPortExpiration = function() return expires end
	api.bgReadQueues()
	local _, _, title = drawBg()
	local _, rings = api.bgViewForTests()
	check("queues: the time waited and about how long", title == "Queues" and has(pool(), "3:12") and has(pool(), "/ ~6:00"))
	expires = 40; api.bgReadQueues(); api.bgTickForTests()
	check("queues: an invite's ring runs down from its first time", has(pool(), "Enter Alterac Valley") and has(pool(), "0:40")
		and math.abs(rings["queue:2"].arc.share - 0.5) < 0.01)
end

---------------------------------------------------------------------------------------------------------------------
-- Reputation
---------------------------------------------------------------------------------------------------------------------
do
	local d = { name = "The League of Arathor", reaction = 5, currentReactionThreshold = 3000, nextReactionThreshold = 9000, currentStanding = 6240, factionID = 509 }
	env.C_Reputation = { GetWatchedFactionData = function() return d end }
	local made = {}
	env.CreateFrame = function(_, _, parent) local f = obj(parent); made[#made + 1] = f; return f end
	local anchor = obj(); anchor.w = 248
	local seen = {}
	local create = M.CreateFontString
	M.CreateFontString = function(s) local fs = create(s); seen[#seen + 1] = fs; return fs end
	local function shows(s) for _, fs in ipairs(seen) do if fs.shown and fs.text == s then return true end end end
	local floats, ups = {}, 0
	api.animFloat = function(_, _, text) floats[#floats + 1] = text end
	api.animStandingUp = function() ups = ups + 1 end
	local room = api.layoutTrackedReputation(anchor, 0, 1)
	check("reputation: the points still missing, to which standing", room > 50 and shows("2760") and shows("to Honored") and shows("The League of Arathor"))
	check("reputation: this standing's points at the header's right", note and note[1] == "ownRepCollapsed" and note[2] == "3240 / 6000")
	check("reputation: five standings, yours in percent", shows("Neutral") and shows("Exalted") and not shows("Unfriendly") and shows("54%"))
	check("reputation: nothing floats at the first look", #floats == 0 and ups == 0)
	d.currentStanding = 6490; api.layoutTrackedReputation(anchor, 0, 1)
	check("reputation: +250", floats[1] == "+250" and ups == 0 and shows("2510"))
	d.reaction, d.currentReactionThreshold, d.nextReactionThreshold, d.currentStanding = 6, 9000, 21000, 9010
	api.layoutTrackedReputation(anchor, 0, 1)
	check("reputation: a new standing shines", ups == 1 and shows("to Revered"))
	d.reaction, d.currentReactionThreshold, d.nextReactionThreshold, d.currentStanding = 8, 42000, 42000, 42000
	check("reputation: exalted: the same room, nothing missing", api.layoutTrackedReputation(anchor, 0, 1) == room and shows("Exalted") and note[2] == "")
	d.reaction, d.currentReactionThreshold, d.nextReactionThreshold, d.currentStanding = 1, -42000, -6000, -30000
	api.layoutTrackedReputation(anchor, 0, 1)
	check("reputation: hated: the first five standings", shows("Hated") and shows("to Hostile") and shows("Friendly") and not shows("Exalted"))
	env.C_GossipInfo = { GetFriendshipReputation = function() return { friendshipFactionID = 5, reaction = "Buddy", reactionThreshold = 0, standing = 50, nextThreshold = 200 } end }
	api.layoutTrackedReputation(anchor, 0, 1)
	check("reputation: a friendship: its own rank, no made-up next one", shows("150") and shows("to the next rank") and shows("Buddy") and not shows("Hated"))
end
print(pass and "PASSED" or "FAILED")
os.exit(pass and 0 or 1)
