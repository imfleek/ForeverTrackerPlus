-- 3.3.4 the settings window, its live preview, the setup and the What's new page (Tracker/Config.lua, ConfigPreview.lua,
-- Setup.lua, WhatsNew.lua, Objectives/features/Onboarding.lua): the whole addon is loaded on frames that know their
-- place (uimock.lua). Run from tests/: texlua settings_look_test.lua ..
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c and true or false end
local function read(path) local f = assert(io.open(dir .. "/" .. path, "rb")); local s = f:read("*a"); f:close(); return s end

-- the game's globals the addon does not get here answer with an empty thing
local mt = {}
local function any() return setmetatable({}, mt) end
mt.__index = function(t, k) local v = any(); rawset(t, k, v); return v end
mt.__call = function() return nil end
for _, op in ipairs({ "__add", "__sub", "__mul", "__div", "__unm", "__mod", "__pow" }) do mt[op] = function() return 0 end end
mt.__lt = function() return false end; mt.__le = function() return true end
mt.__concat = function() return "" end; mt.__len = function() return 0 end

local function start(skip)
	local ui = dofile("uimock.lua")(1365, 768)
	local env = ui.env
	local M = getmetatable(ui.UIParent)
	-- places are worked out once a question (deep windows ask for the same ones very often)
	local rect, memo, inside = ui.rect, nil, false
	function ui.rect(o)
		local first = not inside
		if first then memo, inside = {}, true end
		local r = memo[o]
		if not r then
			local got = { pcall(rect, o) }
			if not got[1] then if first then inside = false end error(got[2], 0) end
			r = { got[2], got[3], got[4], got[5] }
			memo[o] = r
		end
		if first then inside = false end
		return r[1], r[2], r[3], r[4]
	end
	local plain = M.__index
	-- a missing field is nil (frames have fields like Header), a missing method does nothing
	local VERBS = { "Set", "Get", "Is", "Enable", "Disable", "Register", "Unregister", "Start", "Stop", "Clear", "Add", "Remove", "Lock", "Unlock", "Raise", "Lower", "Highlight", "Play", "Has" }
	M.__index = function(t, k)
		if type(k) ~= "string" or rawget(M, k) ~= nil then return plain(t, k) end
		for _, v in ipairs(VERBS) do if k:sub(1, #v) == v then return function() end end end
	end
	function M:SetScrollChild(c) self.child = c; c.points = { { "TOPLEFT", self, "TOPLEFT", 0, 0 } } end
	function M:SetVerticalScroll(v) self.vs = v end
	function M:GetVerticalScroll() return self.vs or 0 end
	function M:GetVerticalScrollRange() return 0 end
	function M:SetMinMaxValues(a, b) self.lo, self.hi = a, b end
	function M:GetMinMaxValues() return self.lo or 0, self.hi or 1 end
	function M:SetValue(v) self.value = v; if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, v) end end
	function M:GetValue() return self.value or 0 end
	function M:RegisterEvent(e) self.events = self.events or {}; self.events[e] = true end
	function M:SetText(t)
		self.text = tostring(t or "")
		if self.label2 then self.label2.text = self.text end
		if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self, false) end
	end
	function M:SetFontString(fs) self.label2 = fs end
	function M:GetFontString() return self.label2 end
	function M:CreateLine(_, layer) return self:CreateTexture(nil, layer) end
	local g = {
		wipe = function(t) for k in pairs(t) do t[k] = nil end return t end, tinsert = table.insert, tremove = table.remove,
		unpack = table.unpack or unpack, date = os.date, time = os.time, SlashCmdList = {}, UISpecialFrames = {}, StaticPopupDialogs = {}, SOUNDKIT = {},
		strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end, geterrorhandler = function() return function(e) ui.errors[#ui.errors + 1] = tostring(e) end end,
		hooksecurefunc = function() end, IsLoggedIn = function() return true end, GetLocale = function() return "enUS" end,
		UnitName = function() return "Tester" end, GetRealmName = function() return "Realm" end, UnitClass = function() return "Mage", "MAGE", 8 end,
		UnitLevel = function() return 30 end, UnitFactionGroup = function() return "Alliance", "Alliance" end, UnitRace = function() return "Human", "Human", 1 end,
		UnitGUID = function() return "Player-1-1" end, GameTooltip = env.CreateFrame("GameTooltip"),
		C_AddOns = { IsAddOnLoaded = function(n) return n == "ForeverTrackerPlus" end, GetNumAddOns = function() return 0 end,
			GetAddOnMetadata = function(_, k) return k == "Version" and ui.version or nil end },
	}
	g.ObjectiveTrackerFrame = env.CreateFrame("Frame")
	g.ObjectiveTrackerFrame.modules = {}
	ui.errors, ui.version = {}, "3.3.5"
	for k, v in pairs(g) do env[k] = v end
	setmetatable(env, { __index = function(_, k)
		local v = rawget(_G, k)
		if v ~= nil or type(k) ~= "string" then return v end
		if k == "LibStub" or k == "issecretvalue" or k == "Questie" or k == "QuestieLoader" or k == "Auctionator" or k == "ElvUI" or k:find("^RXP") or k:find("DB$") then return nil end
		return any()
	end })
	local root = {}
	local toc = read("ForeverTrackerPlus.toc")
	local hasPreview = toc:find("Tracker/ConfigPreview.lua", 1, true) ~= nil
	for line in toc:gmatch("[^\r\n]+") do
		if line == "Tracker/Config.lua" and not hasPreview and skip ~= "preview" then pcall(assert(loadfile(dir .. "/Tracker/ConfigPreview.lua", "t", env)), "ForeverTrackerPlus", root) end
		if line:match("%.lua$") and not (skip == "preview" and line == "Tracker/ConfigPreview.lua") and not (skip == "trail" and line == "Tracker/Trail.lua") then
			pcall(assert(loadfile(dir .. "/" .. line, "t", env)), "ForeverTrackerPlus", root)
		end
	end
	for _, ev in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN" }) do
		for i = 1, #ui.all do
			local o = ui.all[i]
			if o.events and o.events[ev] and o.scripts.OnEvent then pcall(o.scripts.OnEvent, o, ev, "ForeverTrackerPlus") end
		end
	end
	ui.timers, ui.errors = {}, {}
	return ui, root.tracker, root
end
local function drain(ui)
	local n = 0
	while ui.timers[1] and n < 60 do n = n + 1; local t = ui.timers; ui.timers = {}; for _, f in ipairs(t) do pcall(f) end end
end
local function up(fn, want, depth, seen)
	seen, depth = seen or {}, depth or 0
	if depth > 4 or seen[fn] then return nil end
	seen[fn] = true
	local i, inner = 1, {}
	while true do
		local n, v = debug.getupvalue(fn, i)
		if not n then break end
		if n == want then return v end
		if type(v) == "function" then inner[#inner + 1] = v end
		i = i + 1
	end
	for _, f in ipairs(inner) do local v = up(f, want, depth + 1, seen); if v ~= nil then return v end end
end

---------------------------------------------------------------------------------------------------------------------
-- The settings window
---------------------------------------------------------------------------------------------------------------------
local ui, ns, root = start()
local api, db = ns.api, ns.db
check("the addon loads", type(db) == "table" and type(api.toggleConfig) == "function" and api.configPreview ~= nil)
db.animations = false
db.configSize = { 1000, 700 }
local ok, err = pcall(api.toggleConfig)
drain(ui)
check("the settings window opens" .. (ok and "" or ": " .. tostring(err)), ok)
local win = ui.env.ForeverTrackerPlusConfig
local declared, pages = up(api.openSetting, "items"), up(api.openSettingGroup, "pageByKey")
local function item(label, page) for _, i in ipairs(declared) do if i.label == label and i.kind ~= "heading" and (not page or i.page == page) then return i end end end
local function onlyPage(key)
	api.openSettingGroup(key); drain(ui)
	return ui.texts(win)
end

-- groups: one open, the others say how they are set
do
	api.openSettingGroup("titles", "Distance"); drain(ui)
	local t = ui.texts(win)
	check("groups: the open one shows its rows", t:find("Closest quests with distance", 1, true) ~= nil)
	check("groups: the others are one line with words", t:find("on the card", 1, true) ~= nil and t:find("Blue bars", 1, true) == nil)
	api.openSettingGroup("titles", "Progress bars"); drain(ui)
	t = ui.texts(win)
	check("groups: opening another closes the first", t:find("Blue bars", 1, true) ~= nil and t:find("Closest quests with distance", 1, true) == nil)
	check("groups: the open one is remembered per page", db.configOpen.titles == "Progress bars")
	local cards = up(api.toggleConfig, "cardPool")
	-- every setting of every page can be reached
	local lost = {}
	for _, i in ipairs(declared) do
		if i.kind == "check" or i.kind == "slider" or i.kind == "choice" or i.kind == "color" then
			if pages[i.page] and not (i.visible and not i.visible()) then
				local okO = pcall(api.openSetting, i); drain(ui)
				-- (a group's main switch stands in the group's line; a drawn page shows some rows itself)
				local inLine = i.drawn
				for _, c in ipairs(cards) do if c.group and c.group.master == i and c.switch:IsVisible() then inLine = true end end
				if not okO or not (inLine or i.text and i.text:IsVisible()) then lost[#lost + 1] = i.page .. ": " .. tostring(i.label) end
			end
		end
	end
	check("groups: every setting can be opened" .. (lost[1] and " (" .. #lost .. ": " .. table.concat(lost, "; ", 1, math.min(#lost, 6)) .. ")" or ""), #lost == 0)
end

-- the words
do
	local function words(rows, o) local g = { rows = rows }; for k, v in pairs(o or {}) do g[k] = v end return api.configGroupWords(g)[1] end
	local function sw(label, on) return { kind = "check", label = label, get = function() return on end, set = function() end } end
	check("words: two on, all on, off", words({ sw("A", true), sw("B", true) }) == "Both on" and words({ sw("A", true), sw("B", true), sw("C", true) }) == "All on"
		and words({ sw("A", false), sw("B", false) }) == "All off" and words({ sw("A", true) }) == "On")
	check("words: some on, by name", words({ sw("Word wrap titles and objectives", true), sw("B", false) }) == "Word wrap")
	local m = sw("Main", true)
	check("words: a main switch on with nothing else on is On, not Off", words({ m, sw("B", false) }, { master = m }) == "On")
	m = sw("Main", false)
	check("words: its main switch off", words({ m, sw("B", true) }, { master = m }) == "Off")
	check("words: a group's own words", words({ m }, { words = function() return "Yards, arrow" end }) == "Yards, arrow")
end

-- back to default
do
	local i = item("Arrow opacity", "titles")
	db.distArrowAlpha = nil
	check("default: not changed at first", api.configItemChanged(i) == false)
	i.set(40)
	check("default: a changed setting is seen, and reading it did not change it", api.configItemChanged(i) == true and db.distArrowAlpha == 0.4)
	api.openSetting(i); drain(ui)
	check("default: its row has the arrow back", i.back ~= nil and i.back:IsVisible())
	i.back.scripts.OnClick(i.back); drain(ui)
	check("default: a click puts it back", math.abs((db.distArrowAlpha or 1) - 1) < 0.001 and api.configItemChanged(i) == false)
	check("default: tables count by what is in them", api.sameSetting({ 1, 0.5, 0 }, { 1, 0.5, 0 }) and not api.sameSetting({ 1 }, { 2 }))
end

-- search: the result rows have their own switch and say their page
do
	local box = ui.env.ForeverTrackerPlusConfigSearch
	box:SetText("arrow"); drain(ui)
	local i = item("Show arrow", "titles")
	check("search: the name with the match marked", api.searchMarked("Show arrow", "arrow") == "Show |cfff0c060arrow|r")
	check("search: the row's own switch shows", i.frame:IsVisible() and i.text:IsVisible())
	check("search: with its page", i.whereText ~= nil and i.whereText:IsVisible() and (i.whereText.text or ""):find("Quest lines", 1, true) ~= nil)
	local was = db.distanceArrow
	i.frame.scripts.OnClick(i.frame)
	check("search: the switch works there", (db.distanceArrow ~= false) ~= (was ~= false))
	db.distanceArrow = was
	i.whereButton.scripts.OnClick(i.whereButton); drain(ui)
	check("search: a click on the page's name opens it", api.configShownPage() == "titles" and box:GetText() == "" and i.text:IsVisible() and not i.whereText:IsVisible())
end

-- the live preview
do
	onlyPage("titles")
	local t = ui.texts(win)
	check("preview: beside the quest pages", t:find("Live preview", 1, true) ~= nil and t:find("Rat Catching", 1, true) ~= nil)
	check("preview: not on the others", onlyPage("main"):find("Live preview", 1, true) == nil and onlyPage("animations"):find("Live preview", 1, true) == nil)
	local bad = {}
	for part, p in pairs(api.PREVIEW_PARTS) do
		local page, found = pages[p[1]], false
		if page and (page.cardTitle or page.title) == p[2] then found = true end
		for _, i in ipairs(declared) do if i.page == p[1] and i.kind == "heading" and i.label == p[2] then found = true end end
		if not found then bad[#bad + 1] = part end
	end
	check("preview: every part leads to a real group " .. table.concat(bad, " "), #bad == 0)
	local d = { distanceClosest = 1 }
	local q = api.previewSample[1]
	local yards, arrow, eta = api.previewDistance(d, q, 1)
	check("preview: the yards and the arrow", yards == "96" and arrow == true and eta == nil)
	check("preview: only the closest", api.previewDistance(d, q, 2) == nil and api.previewDistance({ distanceClosest = 0 }, q, 5) ~= nil)
	check("preview: time to arrive", select(3, api.previewDistance({ distanceEta = true }, q, 1)) == "0:14")
	check("preview: distance off", api.previewDistance({ questDistance = false }, q, 1) == nil)
	check("preview: rewards follow their switches", api.previewRewards({}, q) == "" and api.previewRewards({ showXP = true }, q):find("850xp", 1, true) ~= nil)
	check("preview: this zone only", #api.previewQuests({ zoneFilter = true }) == 4 and #api.previewQuests({}) == 5)
	local p = api.configPreview(ui.UIParent, { click = function(part) p_clicked = part end })
	p:Refresh(320, 600)
	check("preview: the nearest quest has its card, with bars", #p:Regions("card") == 1 and #p:Regions("bars") > 0)
	db.nearCard = false
	p:Refresh(320, 600)
	check("preview: its card off", #p:Regions("card") == 0 and #p:Regions("bars") == 0)
	db.nearCard = nil
	p:Refresh(320, 600)
	p:Light("distance")
	check("preview: a part lights up", p.lit == "distance")
	check("preview: the real tracker is not touched", read("Tracker/ConfigPreview.lua"):find("ownFrame", 1, true) == nil and read("Tracker/ConfigPreview.lua"):find("ObjectiveTracker", 1, true) == nil)
end

-- the Animations page's stage
do
	onlyPage("animations")
	check("stage: on the Animations page", ui.texts(win):find("Point at an effect to see it play.", 1, true) ~= nil)
	local kinds, unknown, missing = {}, {}, {}
	for _, k in ipairs(api.animKinds) do if k.key then kinds[k.key] = true end end
	for kind, demo in pairs(api.animDemos) do
		if not kinds[kind] then unknown[#unknown + 1] = kind end
		for name in (read("Tracker/ConfigPreview.lua"):match("\n\t" .. kind .. " = {.-\n") or ""):gmatch("api%.(anim%w+)%(") do
			if type(api[name]) ~= "function" then missing[#missing + 1] = name end
		end
	end
	check("stage: every demo is an effect of the list " .. table.concat(unknown, " "), #unknown == 0)
	check("stage: and its function is there " .. table.concat(missing, " "), #missing == 0)
	db.animations = false
	check("stage: an effect that is off does not play", api.animDemoState("bosskill") == false)
	db.animations = true
	local s = api.configStage(ui.UIParent)
	local before = #ui.errors
	for kind in pairs(api.animDemos) do s:Play(kind, kind); ui.clock = ui.clock + 5 end
	check("stage: every demo runs without an error" .. (ui.errors[before + 1] and ": " .. ui.errors[before + 1] or ""), #ui.errors == before)
	check("stage: an effect that needs the real tracker says so", select(2, api.animDemoState("no such effect")) == "This one plays only in the game.")
	db.animations = false
end

-- pages drawn by another file
do
	local made, asked, height = 0, nil, 300
	local real = api.pageDrawers.guide
	for _, key in ipairs({ "statsoverview", "statsrun", "secrets", "legacy" }) do check("drawn page: " .. key .. " has a drawer", type(api.pageDrawers[key]) == "function") end
	local before = #ui.errors
	for _, key in ipairs({ "statsoverview", "statsrun", "statssplits", "secrets", "legacy", "books" }) do onlyPage(key) end
	check("drawn page: the real ones draw without an error" .. (ui.errors[before + 1] and ": " .. ui.errors[before + 1] or ""), #ui.errors == before)
	-- one that fails: its plain rows show, and it is not asked again
	api.pageDrawers.battleground = function(parent)
		made = made + 1
		local f = ui.env.CreateFrame("Frame", nil, parent)
		function f:Refresh(w) asked = w; if height == "error" then error("broken") end return height end
		return f
	end
	onlyPage("battleground")
	check("drawn page: made once, with the page's width", made == 1 and asked > 300)
	onlyPage("titles"); onlyPage("battleground")
	check("drawn page: not made again", made == 1)
	height = "error"
	before = #ui.errors
	onlyPage("titles"); local t = onlyPage("battleground")
	check("drawn page: an error is reported and the settings still show", #ui.errors > before and #t > 200)
	api.pageDrawers.battleground, api.pageDrawers.guide = nil, real
end

-- new settings, words of the tracker
do
	local i = item("Card for the nearest quest", "titles")
	check("nearest quest's card: a switch", i ~= nil and i.get() == true)
	i.set(false)
	check("nearest quest's card: off", db.nearCard == false and i.get() == false)
	i.set(true)
	check("turn-ins without brackets", read("Tracker/Config.lua"):find("(3 turn-ins)", 1, true) == nil)
end

---------------------------------------------------------------------------------------------------------------------
-- The setup
---------------------------------------------------------------------------------------------------------------------
do
	api.questieLoaded = function() return true end
	root.objectives.settings = root.objectives.settings or { get = function() return true end }
	local full, short = api.setupSteps(false), api.setupSteps(true)
	-- every switch the setup had stays in it
	local OLD = { "Zone headers and sorting", "Distance arrows", "Experience reward", "Gold reward", "Lock the tracker", "Progress bars", "Icons",
		"Checks on finished quests", "Dungeon card", "Tracked reputation", "Tooltips on quests", "RestedXP steps in the tracker", "Arrow as the objective button",
		"Ping what you target", "Quest items in your bags", "Best reward to sell", "Quest close by", "Leave out breadcrumb quests", "Rares near your quests",
		"Ctrl+click a quest: find a group", "3D model on hover", "Quest item bar", "Big progress messages", "Marker in the world", "Track the nearest quest by itself",
		"Say in party chat", "Accept quests", "Turn in finished quests", "Skip the chat", "Breath warning", "Flight times", "Minimap button", "Show finished challenges",
		"Only what this character can do", "Record statistics", "Level-up line in chat", "Only the 3 closest quests", "Time to arrive", "Hide done objectives",
		"Fade the tracker in combat", "Sort quests by level", "New spells at your trainer", "Unspent talent points", "Items that start a quest", "Kill count in mob tooltips",
		"Your path on the world map", "Session summary at login", "Arrow on upgrades", "Disenchant icon", "Pick the best upgrade for me", "Dungeon splits",
		"Share dungeon quests", "Next boss's abilities", "Explored count" }
	local seen, twice, most, drawn, oldName = {}, {}, 0, true, false
	local function walk(list, count)
		for _, s in ipairs(list) do
			most = math.max(most, #s.rows)
			if (s.title .. s.text .. s.name):find("3%.2") then oldName = true end
			for _, r in ipairs(s.rows) do
				if count then if seen[r.label] then twice[#twice + 1] = r.label end; seen[r.label] = true end
				local new = api.setupDraw.NEW[s.key]
				if not (new and new[r.key] or api.setupDraw.DRAW[r.key]) then drawn = false; print("no drawing: " .. r.key) end
				check("setup: " .. r.label .. " reads and has words", type(r.help) == "string" and pcall(r.get))
			end
		end
	end
	walk(full, true); walk(short)
	local gone = {}
	for _, l in ipairs(OLD) do if not seen[l] then gone[#gone + 1] = l end end
	check("setup: no switch is lost " .. table.concat(gone, ", "), #gone == 0)
	check("setup: and none stands twice " .. table.concat(twice, ", "), #twice == 0)
	check("setup: no step has more rows than the window (" .. most .. " of " .. api.SETUP_MAX_ROWS .. ")", most <= api.SETUP_MAX_ROWS)
	check("setup: every switch has a part in its sample", drawn)
	check("setup: no title names an old version", not oldName)
	local okRows = #short == 6
	for _, s in ipairs(short) do okRows = okRows and #s.rows <= 6 end
	check("setup: after an old setup only the four newer steps, each with at most 6 switches", okRows)

	db.setupDone = 0
	local copy = {}
	for k, v in pairs(db) do copy[k] = v end
	check("setup: opens", pcall(api.showSetup, true))
	local f = ui.env.ForeverTrackerPlusSetup
	local list, bad, errors = api.setupSteps(false), {}, #ui.errors
	for i, s in ipairs(list) do
		f.show(i)
		for n = 1, #s.rows do if not (f.rows[n]:IsVisible() and f.rows[n].switch:IsVisible()) then bad[#bad + 1] = s.key .. " row " .. n end end
		for _, w in ipairs(ui.cut(f)) do if w:find("^outside") then bad[#bad + 1] = s.key .. " " .. w end end
	end
	check("setup: every step shows all its rows, inside the window " .. table.concat(bad, "; "), #bad == 0)
	check("setup: every sample draws" .. (ui.errors[errors + 1] and ": " .. ui.errors[errors + 1] or ""), #ui.errors == errors)
	local same = true
	for k, v in pairs(db) do if copy[k] ~= v and k ~= "setupDone" then same = false; print("changed: " .. k) end end
	check("setup: looking at the steps changes nothing", same)
	-- a switch turned off leaves the sample
	local at
	for i, s in ipairs(list) do if s.key == "screen" then at = i end end
	f.show(at)
	local function has() return ui.texts(f.art):find("Tough Wolf Meat: 3/8", 1, true) ~= nil end
	db.toasts = true; f.show(at)
	local before = has()
	f.rows[2].switch.scripts.OnClick(f.rows[2].switch)
	check("setup: number 2 off: it leaves the picture", before and not has() and db.toasts == false)
	f.rows[2].switch.scripts.OnClick(f.rows[2].switch)
	check("setup: and on: it is back", has() and db.toasts == true)
	check("setup: the next button names the next stop", (f.next.label2 and f.next.label2.text or f.next.text) == "Next: " .. list[at + 1].name)
	f.stops[2].scripts.OnClick(f.stops[2])
	check("setup: a click on a stop goes there", f.stepTitle.text == list[2].title)
	f:Hide()
	check("setup: closed is done", db.setupDone == 4)
	db.setupDone = 3
	api.showSetup(false)
	check("setup: 3.x users see the short one", f:IsShown() and f.place.text:find("of 6", 1, true) ~= nil)
	f:Hide()
end

---------------------------------------------------------------------------------------------------------------------
-- What's new
---------------------------------------------------------------------------------------------------------------------
do
	local page, notes = api.whatsNewPage("3.3.5"), api.whatsNewNotes("3.3.5")
	local errors = #ui.errors
	api.showWhatsNew(true)
	local f = ui.env.ForeverTrackerPlusWhatsNew
	local t = ui.texts(f)
	check("news: the pictures draw" .. (ui.errors[errors + 1] and ": " .. ui.errors[errors + 1] or ""), #ui.errors == errors and t:find(page.title, 1, true) ~= nil)
	local lost = {}
	for _, n in ipairs(notes) do if n.icon then
		local file = io.open(dir .. "/Textures/" .. n.icon:gsub("\\", "/") .. ".tga", "rb")
		if file then file:close() else lost[#lost + 1] = n.icon end
	end end
	check("news: every picture file exists " .. table.concat(lost, "; "), #lost == 0)
	local missing = {}
	for _, n in ipairs(notes) do if n[1] == "b" and not n.drawn and not t:find(ui.strip(n[2]), 1, true) then missing[#missing + 1] = n[2]:sub(1, 30) end end
	check("news: every note without a picture is there " .. table.concat(missing, "; "), #missing == 0)
	f.fill("3.2", api.whatsNewNotes("3.2"))
	t = ui.texts(f)
	check("news: another version is a plain list", t:find(page.title, 1, true) == nil and t:find("Our own tracker", 1, true) ~= nil and api.whatsNewPage("3.2") == nil)
	local hero = page.hero
	page.hero = function() error("broken") end
	local ui2, ns2 = start()
	local p2 = ns2.api.whatsNewPage("3.3.5")
	p2.hero = function() error("broken") end
	ns2.api.showWhatsNew(true)
	t = ui2.texts(ui2.env.ForeverTrackerPlusWhatsNew)
	check("news: a picture that fails gives the whole plain list", #ui2.errors > 0 and t:find("New look for the whole addon", 1, true) ~= nil)
	page.hero = hero
end

---------------------------------------------------------------------------------------------------------------------
-- Without the preview's file or the toolkit everything still opens
---------------------------------------------------------------------------------------------------------------------
for _, skip in ipairs({ "preview", "trail" }) do
	local u, n = start(skip)
	n.db.configSize = { 1000, 700 }
	local a, e1 = pcall(n.api.toggleConfig); drain(u)
	pcall(n.api.openSettingGroup, "titles", "Distance"); drain(u)
	check("without " .. skip .. ": the settings" .. (a and "" or ": " .. tostring(e1)), a and u.texts(u.env.ForeverTrackerPlusConfig):find("Closest quests with distance", 1, true) ~= nil)
	local b, e2 = pcall(n.api.showSetup, true)
	if b then for i = 1, #n.api.setupSteps(false) do local o, e = pcall(u.env.ForeverTrackerPlusSetup.show, i); if not o then b, e2 = false, e end end end
	check("without " .. skip .. ": the setup" .. (b and "" or ": " .. tostring(e2)), b)
	local c, e3 = pcall(n.api.showWhatsNew, true)
	check("without " .. skip .. ": the news" .. (c and "" or ": " .. tostring(e3)), c)
end

---------------------------------------------------------------------------------------------------------------------
-- The RestedXP welcome in our look, and the profiles
---------------------------------------------------------------------------------------------------------------------
do
	local opened, imported
	local o = { rxp = { currentGuide = { name = "x" }, GetGuideName = function() return "My guide" end, guideImporter = { Open = function() imported = true end } },
		L = function(s) return s end, db = { onboarded = {} }, playerGUID = function() return "me" end, paint = function(s) return s end,
		listen = function() end, showGuideMenu = function() opened = true end }
	assert(loadfile(dir .. "/Objectives/features/Onboarding.lua", "t", ui.env))("ForeverTrackerPlus", { objectives = o, tracker = ns })
	local first = #ui.all
	o.showWelcome()
	local w = ui.all[first + 1]
	local t = ui.texts(w)
	check("welcome: its guide and both buttons", t:find("My guide", 1, true) ~= nil and t:find("Browse Guides", 1, true) ~= nil and t:find("Import guide", 1, true) ~= nil)
	check("welcome: nothing leaves the window " .. table.concat(ui.cut(w), "; "), #ui.cut(w) == 0)
	for i = first + 1, #ui.all do
		local b = ui.all[i]
		if b.label2 and b.label2.text == "Browse Guides" or b.label2 and b.label2.text == "Import guide" then b.scripts.OnClick(b) end
	end
	check("welcome: the buttons work", opened == true and imported == true)
	w:Hide()
	check("welcome: hiding is not a dismissal", o.db.onboarded.me == nil)
	check("profiles: the open groups are not in a profile", read("Tracker/Profiles.lua"):find("configOpen = true", 1, true) ~= nil)
end

print(pass and "ALL PASS" or "SOME FAILED")
if not pass then os.exit(1) end
