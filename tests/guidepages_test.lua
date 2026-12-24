-- 3.3.4: the guide pages in the Trail look (Tracker/GuidePages.lua): what the lists show (folded done part, the next
-- step's card), the trail that fits, the pages, the books that count for the rewards, and the plain rows as fallback.
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c and true or false end
local M, moves = {}, 0
local function obj() return setmetatable({ w = 0, h = 0, sh = true, tx = "", scripts = {} }, { __index = function(_, k)
	return M[k] or (type(k) == "string" and k:match("^%u") and function() end or nil) end }) end
M.SetSize = function(s, w, h) s.w, s.h = w, h end
M.SetWidth = function(s, w) s.w = w end
M.SetHeight = function(s, h) s.h = h end
M.GetWidth = function(s) return s.w end
M.GetHeight = function(s) return s.h end
M.GetFrameLevel = function() return 1 end
M.Show = function(s) s.sh = true end
M.Hide = function(s) s.sh = false end
M.SetShown = function(s, v) s.sh = v and true or false end
M.IsShown = function(s) return s.sh end
M.SetText = function(s, t) s.tx = tostring(t) end
M.GetStringWidth = function(s) return #s.tx * 6 end
M.GetStringHeight = function() return 12 end
M.GetFont = function() return "f", 12, "" end
M.SetScript = function(s, n, f) s.scripts[n] = f end
M.SetPoint = function() moves = moves + 1 end
for _, k in ipairs({ "CreateTexture", "CreateFontString", "CreateMaskTexture" }) do M[k] = function() return obj() end end

local done, clicked, opened = {}, nil, nil
local errors = 0
local function world(withTrail)
	local ns = { api = {}, onLogin = {}, db = {} }
	local env = setmetatable({ CreateFrame = function() return obj() end, GameTooltip = obj(), GetTime = function() return 100 end,
		date = os.date, time = os.time, UnitFactionGroup = function() return "Alliance" end, UnitName = function() return "A" end,
		GetRealmName = function() return "R" end, geterrorhandler = function() return function() errors = errors + 1 end end,
		C_Map = { GetMapInfo = function(id) return { name = "Zone " .. id } end },
		C_QuestLog = { IsQuestFlaggedCompleted = function(id) return done[id] or false end } }, { __index = _G })
	env._G = env
	local api = ns.api
	api.themeKit = { C = setmetatable({}, { __index = function() return { 1, 1, 1 } end }), ts = function() return 1 end, refreshFonts = function() end,
		controlBg = function() end, arrow = function() return obj() end, text = function() return obj() end }
	api.openConfigTab = function(key) opened = key end
	local function load(f) assert(loadfile(dir .. "/Tracker/" .. f .. ".lua", "t", env))("ForeverTrackerPlus", { tracker = ns }) end
	if withTrail then load("Trail") end
	load("Faire"); load("Guides"); load("GuidePages")
	for _, f in ipairs(ns.onLogin) do pcall(f) end
	return api, ns
end
local api, ns = world(true)

-- what a list shows
local DONE, OPEN = "Interface\\RaidFrame\\ReadyCheck-Ready", "Interface\\GossipFrame\\AvailableQuestIcon"
local function chain(n, all)
	local rows = { { nil, ("The Test (%d steps)"):format(all), n .. " of " .. all .. " done", header = true } }
	for i = 1, all do
		rows[#rows + 1] = { i <= n and DONE or OPEN, "Quest " .. i, i == n + 1 and "next: Westfall" or "", tip = { "Starts at: X" }, onClick = function() clicked = i end }
	end
	return rows
end
local key
local items = api.guideTrailItems(chain(5, 8), { cards = true }, {}, function(k) key = k end)
check("a long done part is one stop", #items == 5 and items[2].d[2] == "5 steps done" and items[2].state == "done" and items[2].trail)
check("then the next step, with its card", items[3].state == "next" and items[3].card and items[3].card.title == "Starts at: X"
	and not items[4].card and items[4].state == "todo")
items[2].d.onClick()
check("a click opens the done part", key == "The Test (8 steps)")
check("opened: every step shows", #api.guideTrailItems(chain(5, 8), nil, { [key] = true }, print) == 10)
check("a short done part stays", #api.guideTrailItems(chain(3, 8), nil, {}, print) == 9)
check("a done chain is not folded", #api.guideTrailItems(chain(8, 8), nil, {}, print) == 9)
local flat = api.guideTrailItems({ { nil, "Cooking", "3 open", header = true }, { OPEN, "A" }, { OPEN, "B" } }, nil, {}, print)
check("no order: no trail", not flat[2].trail and not flat[3].trail)
flat = api.guideTrailItems({ { nil, "Naxxramas", "one of these", header = true }, { OPEN, "A" }, { OPEN, "B" } }, { trail = true }, {}, print)
check("one of several: no trail", not flat[2].trail)

-- the trail that fits
local function steps(at, n) local t = {} for i = 1, n do t[i] = { name = "S" .. i, state = i < at and "done" or i == at and "next" or "todo" } end return t end
local f = api.guideTrailFit(steps(4, 6), 6)
check("six stops fit", #f == 6 and f[4].state == "next")
f = api.guideTrailFit(steps(12, 16), 6)
check("too many: done part, next, some, more, the goal", #f == 6 and f[1].name == "11 steps done" and f[2].name == "S12" and f[6].name == "S16")
for at = 1, 17 do
	for max = 4, 9 do
		local t = api.guideTrailFit(steps(at, 16), max)
		local shown = 0
		for _, s in ipairs(t) do shown = shown + (tonumber(s.name:match("^(%d+) ")) or 1) end
		if #t > max or shown ~= 16 then check(("fit: at %d of 16 in %d stops: %d, %d steps"):format(at, max, #t, shown), false) end
	end
end

-- a list: the same rows are not laid out again, but the clicks are the newest
local rows = chain(5, 8)
local l = api.guideTrailList(obj(), function() return rows end, {})
local h = l:Refresh(400); l:Refresh(400)
moves = 0
rows = chain(5, 8)
check("nothing new: nothing moved", l:Refresh(400) == h and moves == 0)
l.ftpRows[3].scripts.OnClick(l.ftpRows[3])
check("a click still goes to the step", clicked == 6)
rows = chain(6, 8)
l:Refresh(400)
check("a step done: laid out again", moves > 0)

-- the books: the level 60 ones count for the rewards
local BOOKS, BOOKS_60 = api.guideBookLists()
for i = 1, 30 do done[BOOKS[i][1]] = true end
for i = 1, 3 do done[BOOKS_60[i][1]] = true end
for _, q in ipairs({ 78150, 79536, 82208 }) do done[q] = true end
local b = api.guideBookState()
check("30 books and 3 level 60 books: 33 of 35", b.done == 33 and b.next.need == 35 and api.guideBookRows()[2][3] == "33 of 35: Greater Friend of the Library")
check("the sections keep their own counts", api.guideBookRows()[1][3] == "30 of 30 turned in")

-- the secrets
for _, q in ipairs({ 79007, 79192, 79980 }) do done[q] = true end
local list = api.guideSecretList()
local bag = list[1]
check("Cozy Sleeping Bag: 3 of 6, Wet Job is next, with where to go", bag.have == 3 and bag.need == 6 and bag.steps[4].state == "next"
	and bag.card.title == "Stonewrought Dam, Loch Modan, 49.5, 12.8" and bag.card.onClick ~= nil)
check("it is the one to go on with", api.guideCurrentSecret(list).id == "bedroll")

-- every page draws, at every width
for _, page in ipairs({ "carryon", "legacy", "books", "writs", "secrets" }) do
	local ok, err = pcall(function()
		local p = api.pageDrawers[page](obj())
		for _, w in ipairs({ 300, 440, 590, 900, 1200 }) do assert(p:Refresh(w) > 20) end
	end)
	check("page " .. page .. " draws", ok or print(err))
end
check("Chains.lua not there: its pages say so (the plain rows show)", not pcall(api.pageDrawers.attunements, obj()))
local plain = api.guideCarryRows()
check("Carry on as plain rows", plain[1][2] == "Your guides" and plain[2][2] == "Legacy Challenges" or plain[2][2] == "Library books")
plain[2].onClick()
check("a guide's row opens its page", opened == "books" or opened == "legacy")

-- the page's own list: trails, or the plain rows without the toolkit or after an error
local holder = obj()
local w = api.guideRowList(function() return chain(5, 8) end)(holder, api.themeKit)
check("the list on a page draws", w.draw(400) > 50 and errors == 0)
api.guideTrailList = function() error("broken") end
w = api.guideRowList(function() return chain(5, 8) end)(holder, api.themeKit)
check("an error: told once, the plain rows show", w.draw(400) > 50 and w.draw(400) > 50 and errors == 1)
api = world(false)
w = api.guideRowList(function() return chain(5, 8) end)(holder, api.themeKit)
check("no toolkit: the plain rows", w.draw(400) > 50 and errors == 1 and not pcall(api.pageDrawers.carryon, obj()))
print(pass and "ALL OK" or "SOME FAILED")
os.exit(pass and 0 or 1)
