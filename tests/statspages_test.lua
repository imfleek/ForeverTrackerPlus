-- 3.3.4 the drawn Statistics pages (Tracker/StatsPages.lua) and the two fixes in Stats.lua that came with them:
-- the Discord text has the viewed character's levels, and the Overview hides the experience tiles by the viewed
-- character's level. The pages are drawn with frames that know their place and size, so the test can see a text that
-- is cut or runs into another one. arg[2]: a file to write what was drawn to (one page: arg[3], width arg[4]).
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c and true or false end

-- frames with a place ------------------------------------------------------------------------------------------------
local objects, tipLines = {}, {}
local M = {}
local MT = { __index = function(_, k)
	if M[k] then return M[k] end
	if type(k) == "string" and k:match("^%u") then return function() end end
end }
local function new(kind, parent, layer, sub)
	local o = setmetatable({ kind = kind, parent = parent, layer = layer, sub = sub or 0, points = {}, scripts = {}, shown = true, size = 12, id = #objects + 1 }, MT)
	objects[#objects + 1] = o
	return o
end
function M:CreateTexture(_, layer, _, sub) return new("Texture", self, layer, sub) end
function M:CreateFontString(_, layer, template)
	local o = new("FontString", self, layer or "OVERLAY")
	o.size = template == "GameFontNormalLarge" and 16 or template and template:find("Small") and 10 or 12
	return o
end
function M:SetPoint(p, a, b, c, d)
	local rel, rp, x, y = self.parent, p, 0, 0
	if type(a) == "table" then
		rel = a
		if type(b) == "string" then rp, x, y = b, c or 0, d or 0 else x, y = b or 0, c or 0 end
	elseif type(a) == "number" then x, y = a, b or 0 end
	assert(x == x and y == y, "a place that is not a number")
	self.points[p] = { rel, rp, x, y }
end
function M:SetAllPoints(o) self.points = {}; self:SetPoint("TOPLEFT", o or self.parent, "TOPLEFT"); self:SetPoint("BOTTOMRIGHT", o or self.parent, "BOTTOMRIGHT") end
function M:ClearAllPoints() self.points = {} end
function M:SetSize(w, h) assert(w == w and h == h and w >= 0 and h >= 0, "a bad size"); self.w, self.h = w, h end
function M:SetWidth(w) self.w = w end
function M:SetHeight(h) self.h = h end
function M:GetStringWidth() local s = (self.text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""); return #s * self.size * 0.5 end
function M:GetFont() return "font", self.size, "" end
function M:SetFont(_, s) self.size = s end
function M:SetText(t) assert(t ~= nil, "no text"); self.text = tostring(t) end
function M:GetText() return self.text end
function M:Show() self.shown = true; if self.scripts.OnShow then self.scripts.OnShow(self) end end
function M:Hide() self.shown = false end
function M:SetShown(v) self.shown = v and true or false end
function M:IsShown() return self.shown end
function M:SetScript(n, f) self.scripts[n] = f end
function M:HookScript(n, f) local was = self.scripts[n]; self.scripts[n] = function(...) if was then was(...) end; f(...) end end
function M:SetColorTexture(r, g, b, a) self.color, self.file, self.grad = { r, g, b, a or 1 }, nil, nil end
function M:SetTexture(f) self.file, self.color = f, nil end
function M:SetTexCoord(...) self.coords = { ... } end
function M:SetVertexColor(r, g, b, a) self.tint = { r, g, b, a or 1 } end
function M:SetTextColor(r, g, b) self.tcolor = { r, g, b } end
function M:SetGradient(o, a, b) self.grad = { o, a, b } end
function M:SetAlpha(a) self.alpha = a end
function M:SetJustifyH(j) self.just = j end
function M:SetFocus() self.focus = true end
function M:HighlightText() self.marked = true end
function M:GetFrameLevel() return self.flevel or 1 end
function M:SetFrameLevel(l) self.flevel = l end
function M:AddMaskTexture() self.round = true end
function M:CreateMaskTexture() local t = new("Mask", self); t.shown = false; return t end
function M:SetNormalTexture(f) self.normal = self.normal or new("Texture", self, "ARTWORK"); self.normal:SetAllPoints(); self.normal:SetTexture(f) end
function M:GetEffectiveScale() return 1 end
function M:AddDoubleLine(a, b) tipLines[#tipLines + 1] = a .. " | " .. tostring(b) end
function M:AddLine(a) tipLines[#tipLines + 1] = a end
function M:SetOwner() tipLines = {} end
local FX = { TOPLEFT = 0, LEFT = 0, BOTTOMLEFT = 0, TOP = .5, CENTER = .5, BOTTOM = .5, TOPRIGHT = 1, RIGHT = 1, BOTTOMRIGHT = 1 }
local FY = { TOPLEFT = 0, TOP = 0, TOPRIGHT = 0, LEFT = .5, CENTER = .5, RIGHT = .5, BOTTOMLEFT = 1, BOTTOM = 1, BOTTOMRIGHT = 1 }
-- left, top, right, bottom (down is more)
local function rect(o)
	if o.fixed then return o.fixed[1], o.fixed[2], o.fixed[3], o.fixed[4] end
	local xs, ys = {}, {}
	for p, a in pairs(o.points) do
		local l, t, r, b = rect(a[1])
		xs[FX[p]] = l + FX[a[2]] * (r - l) + a[3]
		ys[FY[p]] = t + FY[a[2]] * (b - t) - a[4]
	end
	local function solve(at, size)
		if at[0] and at[1] then return at[0], at[1] end
		if at[0] then return at[0], at[0] + size end
		if at[1] then return at[1] - size, at[1] end
		return (at[.5] or 0) - size / 2, (at[.5] or 0) + size / 2
	end
	local text = o.kind == "FontString"
	local w = o.w and o.w > 0 and o.w or text and o:GetStringWidth() or 0
	local h = o.h or text and o.size * 1.15 or 0
	local l, r = solve(xs, w)
	local t, b = solve(ys, h)
	return l, t, r, b
end
function M:GetWidth() if self.w then return self.w end; if not next(self.points) then return 0 end; local l, _, r = rect(self); return r - l end
function M:GetHeight() if self.h then return self.h end; if not next(self.points) then return 0 end; local _, t, _, b = rect(self); return b - t end
local function seen(o) while o do if not o.shown then return false end; o = o.parent end return true end

-- the game -----------------------------------------------------------------------------------------------------------
local config = io.open(dir .. "/Tracker/Config.lua", "rb"):read("a"):gsub("\r", "")
local C = assert(load("return " .. config:match("\nlocal C = (%b{})")))()
local textSize, fonts = 1, {}
local refreshed, menuItems = 0, {}
local ns = { api = {}, onLogin = {}, db = {} }
local api = ns.api
local env
env = setmetatable({
	CreateFrame = function(kind, _, parent) return new(kind, parent) end,
	CreateColor = function(...) return { ... } end,
	GetTime = function() return 1000 end, time = function() return 1800000000 end, date = function(f, t) return os.date(f, t or 1800000000) end,
	C_Timer = { NewTicker = function() return {} end, After = function() end },
	UnitName = function() return "Ana" end, GetRealmName = function() return "Realm" end,
	UnitClass = function() return "Mage", "MAGE" end, UnitLevel = function() return env.level end,
	UnitXP = function() return 12000 end, UnitXPMax = function() return 50000 end, GetMaxPlayerLevel = function() return 60 end,
	RequestTimePlayed = function() end, C_QuestLog = {}, DEFAULT_CHAT_FRAME = new("Frame"), NUM_CHAT_WINDOWS = 0,
	StaticPopupDialogs = {}, GameTooltip = new("GameTooltip"), hooksecurefunc = function() end,
}, { __index = _G })
env._G, env.level = env, 43
local function load1(f) assert(loadfile(dir .. "/Tracker/" .. f, "t", env))("ForeverTrackerPlus", { tracker = ns }) end

local function grad(t, a, b, aa, ba) t:SetColorTexture(1, 1, 1, 1); t.grad = { "VERTICAL", { b[1], b[2], b[3], ba or 1 }, { a[1], a[2], a[3], aa or 1 } } end
local kit = { C = C, ts = function() return textSize end, gradient = grad }
function kit.text(parent, template, scale, c)
	local fs = parent:CreateFontString(nil, "OVERLAY", template)
	fs.size = fs.size * (scale or 1)
	fonts[#fonts + 1] = { fs, fs.size }
	if c then fs:SetTextColor(c[1], c[2], c[3]) end
	return fs
end
function kit.refreshFonts() for _, f in ipairs(fonts) do f[1].size = f[2] * textSize end end
function kit.solid(parent, layer, c, a, sub) local t = parent:CreateTexture(nil, layer, nil, sub); t:SetColorTexture(c[1], c[2], c[3], a or 1); return t end
function kit.border(f, c) f.edge = c; return {} end
function kit.controlBg(f) local t = f:CreateTexture(nil, "BACKGROUND"); t:SetAllPoints(); grad(t, C.ctrlTop, C.ctrlBottom); f.edge = C.ctrlEdge end
function kit.circle(parent, layer) local t = parent:CreateTexture(nil, layer); t:SetTexture("CircleHD"); return t end
function kit.paint(t, c) t:SetVertexColor(c[1], c[2], c[3], 1) end
function kit.hGradient(t, c) t:SetColorTexture(c[1], c[2], c[3], 1) end
function kit.arrow(parent, left, size) local t = parent:CreateTexture(nil, "ARTWORK"); t:SetTexture("arrow"); t:SetSize(size, size); t.left = left; return t end
api.themeKit = kit
api.placeArt = function(t, key) t:SetTexture("place:" .. key); return true end
api.contextMenu = function(_, build)
	menuItems = {}
	build(nil, { CreateButton = function(_, text, fn) menuItems[#menuItems + 1] = { (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")), fn } end })
end

load1("Trail.lua"); load1("Stats.lua")
check("the drawn pages come from StatsPages.lua", api.pageDrawers == nil)
load1("StatsPages.lua")
for _, fn in ipairs(ns.onLogin) do fn() end
local declared, order = {}, {}
local dkit = { page = function(key) order.page = key end, declared = declared, refresh = function() refreshed = refreshed + 1 end,
	pageByKey = setmetatable({}, { __index = function(t, k) t[k] = {}; return t[k] end }), reset = function() end }
for _, kind in ipairs({ "heading", "check", "choice", "custom", "input", "buttons", "note" }) do
	dkit[kind] = function(l) declared[#declared + 1] = { kind = kind, label = l, page = order.page } end
end
dkit.help = function(h) declared[#declared].sub = h end
api.declareStatsPages(dkit)

-- the sums -----------------------------------------------------------------------------------------------------------
local function sum(t) local n = 0; for _, v in ipairs(t) do n = n + v end return n end
local s1 = api.statsWholeShares({ 1, 1, 1 }, 100)
check("whole percents add up to 100", sum(s1) == 100 and s1[1] == 34 and s1[3] == 33)
local s2 = api.statsWholeShares({ 100000, 1, 2, 1, 50000 }, 600, 1)
check("a bar's parts fill it exactly, the smallest still shows", sum(s2) == 600 and s2[2] == 1 and s2[4] == 1 and s2[1] > s2[5])
check("nothing recorded: no parts", sum(api.statsWholeShares({ 0, 0 }, 100)) == 0)
check("more parts than pixels: no endless loop", #api.statsWholeShares({ 1, 1, 1, 1 }, 2, 1) == 4)
check("the chart's step: at most five lines", api.statsTimeStep(5 * 3600) == 3600 and api.statsTimeStep(20 * 86400) == 432000
	and 100 * 86400 / api.statsTimeStep(100 * 86400) <= 5.5)
check("stops: every tenth level, not where the level now stands", table.concat(api.statsTrailStops(43, 60, 10, 22, 32), ",") == "10,20,30,40,50,60"
	and table.concat(api.statsTrailStops(41, 60, 10, 22, 32), ",") == "10,20,30,50,60" and table.concat(api.statsTrailStops(60, 60, 10, 22, 32), ",") == "10,20,30,40,50")

-- two characters -----------------------------------------------------------------------------------------------------
local function run(r, top, slow, factor)
	r.reached, r.levels = {}, {}
	local at = 0
	for l = 1, top do
		r.reached[l] = at > 0 and at or nil
		local t = (400 + 290 * l) * factor * (l == slow and 1.4 or 1) * (1 + (l * 7 % 5 - 2) * 0.03)
		if l == top then t = 4000 end
		at = at + t
		r.levels[l] = { t = { combat = t * .37, dead = t * .03, walk = t * .17, mount = t * .05, flight = t * .08, swim = t * .01, npc = t * .09,
			map = t * .03, loot = t * .04, eat = t * .02, craft = t * .01, idle = t * .06, afk = t * .03, load = t * .01 },
			npc = { vendor = t * .05, quest = t * .03 }, quests = 14, questXP = 710, xp = 1000, deaths = l % 3 == 0 and 2 or 0, jumps = 121,
			dungeon = t * .11, rested = t * .14 }
	end
	r.played = at
end
local me = api.statsRun()
run(me, 43, 38, 1)
me.quests = { done = 614, xp = 512000, abandoned = 21, timeSum = 90000, timed = 100, zones = { ["Stranglethorn Vale"] = 74, ["The Barrens"] = 61, ["Desolace"] = 40, ["Westfall"] = 22 } }
me.gold = { quests = 912000, loot = 640000, ah = 212000, mail = 0, vendor = 100000, trade = 5000, spent = 731000 }
local other = { class = "ROGUE", name = "Tovin Hale" }
ns.db.statsRuns["Tovin Hale-Realm"] = other
run(other, 60, 31, 1.08)
ns.db.statsPeriodRun, ns.db.statsPeriodOverview, ns.db.statsCompare = "all", "all", "Tovin Hale-Realm"

-- the fixes in Stats.lua
do
	local mine = api.statsDiscordText()
	check("discord: your levels", mine:find("Lv 43 ", 1, true) and not mine:find("Lv 44 ", 1, true) and mine:find("now", 1, true))
	ns.db.statsView, ns.db.statsCompare = "Tovin Hale-Realm", "Ana-Realm"
	local his = api.statsDiscordText()
	check("discord: the viewed character's levels, not yours", his:find("**Tovin Hale** - level 60 Rogue", 1, true) and his:find("Lv 60 ", 1, true)
		and his:find(("Lv 31  %9s"):format(api.statsTime(api.statsLevelTime(other, 31))), 1, true))
	check("discord: another character's last level is no finished one", his:find("Lv 60[^\n]* so far") ~= nil and not his:find("Lv 43[^\n]* now"))
	ns.db.statsAllRun = true
	check("discord: all characters: the list says whose levels", api.statsDiscordText():find("Levels of Tovin Hale", 1, true) ~= nil)
	ns.db.statsAllRun = nil
	local function has() for _, t in ipairs(api.statsOverviewTiles()) do if t[3] == "Experience gained" then return true end end return false end
	check("overview: a viewed character at the cap has no experience tiles", not has())
	ns.db.statsView = nil
	check("overview: you below the cap have them", has())
	env.level = 60
	check("overview: you at the cap do not", not has())
	ns.db.statsAllOverview = true
	check("overview: all characters, all at the cap", not has())
	ns.db.statsRuns["Low-Realm"] = { reached = {}, levels = { [12] = { t = { walk = 5 } } } }
	check("overview: all characters, one below the cap", has())
	ns.db.statsView, ns.db.statsAllOverview = "Low-Realm", nil
	check("overview: a viewed character below the cap has them when you do not", has())
	ns.db.statsRuns["Low-Realm"], ns.db.statsView, env.level = nil, nil, 43
	ns.db.statsCompare = "Tovin Hale-Realm"
	local s = api.statsKit.splitData()
	check("the race leaves out unfinished levels", s.slow[1] == 38 and s.done == 42 and s.ahead < 0)
end

-- drawing ------------------------------------------------------------------------------------------------------------
local parent = new("Frame")
parent.fixed = { 0, 0, 1400, 3000 }
local frames = {}
local function open(key, width)
	for _, f in pairs(frames) do f:Hide() end
	local f = frames[key] or api.pageDrawers[key](parent)
	frames[key] = f
	f:Show()
	f:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
	local h = f:Refresh(width)
	f:SetHeight(h)
	return f, h
end
local function inside(o, root) while o do if o == root then return true end; o = o.parent end return false end
-- every shown text: in the page, whole, and not on top of another one
local function faults(root, width, height)
	local texts, out = {}, {}
	for _, o in ipairs(objects) do
		if o.kind == "FontString" and (o.text or "") ~= "" and (o.text or "") ~= " " and inside(o, root) and seen(o) then
			local l, t, r, b = rect(o)
			local w = o:GetStringWidth()
			if w > r - l + 1 then out[#out + 1] = "cut: " .. o.text end
			if o.just == "RIGHT" then l = r - w elseif o.just == "CENTER" then l = (l + r - w) / 2 end
			r = l + w
			if l < -1 or r > width + 1 or t < -1 or b > height + 1 then out[#out + 1] = "outside: " .. o.text end
			texts[#texts + 1] = { l, t + 2, r, b - 2, o.text }
		end
	end
	for i, a in ipairs(texts) do
		for j = i + 1, #texts do
			local b = texts[j]
			if a[1] < b[3] - 0.5 and b[1] < a[3] - 0.5 and a[2] < b[4] and b[2] < a[4] then out[#out + 1] = "overlap: " .. a[5] .. " / " .. b[5] end
		end
	end
	return out, #texts
end
local function find(root, text)
	for _, o in ipairs(objects) do if o.kind == "FontString" and o.text and o.text:find(text, 1, true) and inside(o, root) and seen(o) then return o end end
end
local function click(root, text) local o = assert(find(root, text), text).parent; o.scripts.OnClick(o); return o end

if arg[2] then
	textSize = tonumber(arg[5]) or 1
	local f, h = open(arg[3], tonumber(arg[4]))
	if arg[6] then for kv in arg[6]:gmatch("[^,]+") do local k, v = kv:match("(.-)=(.*)"); ns.db[k] = v == "true" or v end; h = f:Refresh(tonumber(arg[4])); f:SetHeight(h) end
	local out = io.open(arg[2], "w")
	local function num(t) return t and table.concat(t, " ") or "-" end
	local LAYERS = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4 }
	local function depth(o) local n = 0; while o do n = n + (o.flevel or 1); o = o.parent end return n end
	for _, o in ipairs(objects) do
		if inside(o, f) and seen(o) and o.layer ~= "HIGHLIGHT" and (o.kind ~= "Frame" or o.edge) and o.kind ~= "Mask" then
			local l, t, r, b = rect(o)
			local g = o.grad and { o.grad[1], num(o.grad[2]), num(o.grad[3]) } or { "-", "-", "-" }
			local own = o.kind == "Texture" or o.kind == "FontString"
			out:write(table.concat({ o.kind, depth(own and o.parent or o) * 1000 + (own and (LAYERS[o.layer] or 3) * 20 + o.sub or 30), o.id, l, t, r, b,
				num(o.color), tostring(o.file or "-"), num(o.tint), num(o.tcolor), o.size, o.just or "CENTER", g[1], g[2], g[3], num(o.edge), num(o.coords),
				(o.kind == "FontString" and o.text or ""):gsub("[\t\n]", " ") .. "" }, "\t"), "\n")
		end
	end
	out:close()
	print("height", h)
	return
end

for _, key in ipairs({ "statsoverview", "statsrun", "statssplits" }) do
	for _, size in ipairs({ { 640, 1 }, { 500, 1 }, { 660, 1.25 }, { 660, 0.8 }, { 1000, 1 }, { 1180, 1.25 } }) do
		textSize = size[2]
		local f, h = open(key, size[1])
		kit.refreshFonts(); h = f:Refresh(size[1]); f:SetHeight(h)
		local bad, n = faults(f, size[1], h)
		check(("%s at %d px, text %d%%: every text whole (%d texts)"):format(key, size[1], size[2] * 100, n), #bad == 0 and n > 15)
		for i = 1, math.min(#bad, 6) do print("     ", bad[i]) end
	end
end
textSize = 1
kit.refreshFonts()

-- Run analysis
local f = open("statsrun", 660)
local function bars(kind) local out = {}; for _, o in ipairs(objects) do if o.kind == "Frame" and o.shine and o.fill and seen(o) and inside(o, f) then out[#out + 1] = o end end return out end
do
	local parts = bars()
	local first, last = math.huge, 0
	for _, p in ipairs(parts) do local l, _, r = rect(p); first, last = math.min(first, l), math.max(last, r) end
	check("the bar is one full line", #parts == 14 and first == 0 and last == 660)
	local n, percents = 0, 0
	for _, o in ipairs(objects) do
		local v = o.kind == "FontString" and seen(o) and inside(o, f) and o.parent == f and (o.text or ""):match("^(%d+)%%$")
		if v then n, percents = n + 1, percents + tonumber(v) end
	end
	check("five groups, their percents add up to 100", n == 5 and percents == 100)
	for _, p in ipairs(parts) do if p.text.text == "NPCs" then p.scripts.OnEnter(p) end end
	local tip = table.concat(tipLines, "\n")
	check("hover: the NPC time by window", tip:find("^NPCs | ") and tip:find("Vendors | ", 1, true) and tip:find("Quest givers/talking", 1, true) and tip:find("part of NPCs and windows", 1, true))
	check("time inside dungeons and Well Rested stands apart from the bar", find(f, "Inside these parts") and find(f, "In dungeons") and find(f, "Well Rested"))
	check("ahead of the other run", find(f, " ahead") ~= nil)
	-- the trail: the level under the mouse
	for _, o in ipairs(objects) do
		if o.bar and o.tip and seen(o) and inside(o, f) then
			o.scripts.OnEnter(o)
			if tipLines[1]:find("Level 38 ", 1, true) then break end
		end
	end
	tip = table.concat(tipLines, "\n")
	check("hover: a level's time, the race and its largest parts", tip:find("Level 38 | ", 1, true) and tip:find("The slowest level so far", 1, true)
		and tip:find("behind Tovin Hale", 1, true) and tip:find("Combat 37%, Running 17%", 1, true))
	-- drawn again with the same numbers: nothing new is made
	local made = #objects
	f:Refresh(660); f:Refresh(660)
	check("a redraw makes no new frames", #objects == made)
	-- the order
	click(f, "Change the order")
	check("Change the order", ns.db.timeReorder == true and refreshed > 0)
	f:Refresh(660)
	local mover
	for _, o in ipairs(objects) do if o.moves and o.name and o.name.text == "Travel" then mover = o end end
	mover.moves[1].scripts.OnClick(mover.moves[1])
	check("a group moves", api.statsTimeGroups({ combat = 5, walk = 5 })[1][1] == "travel")
	f:Refresh(660)
	click(f, "Reset the order")
	check("Reset the order", ns.db.timeGroupOrder == nil)
	click(f, "Done"); f:Refresh(660)
	check("Done", ns.db.timeReorder == false and not find(f, "Reset the order"))
	-- the character
	click(f, "This character (Ana)")
	check("the character list: you, the others, all", menuItems[1][1] == "This character (Ana)" and menuItems[2][1] == "Tovin Hale (level 60)" and menuItems[3][1] == "All characters")
	menuItems[2][2](); f:Refresh(660)
	check("another character is shown", api.statsViewKey() == "Tovin Hale-Realm" and find(f, "Tovin Hale, level 60 Rogue") and find(f, "Tovin Hale: the trail to 60"))
	click(f, "Tovin Hale (level 60)"); menuItems[3][2](); f:Refresh(660)
	check("all characters", ns.db.statsAllRun == true and find(f, "All characters") ~= nil)
	click(f, "All characters"); menuItems[1][2](); f:Refresh(660)
	check("and back to you", not ns.db.statsAllRun and api.statsViewKey() == "Ana-Realm")
	ns.db.statsCompare = "none"; f:Refresh(660)
	check("no compared run: no race", not find(f, " ahead"))
	-- Copy for Discord
	local before = f:Refresh(660)
	click(f, "Copy for Discord")
	local box
	for _, o in ipairs(objects) do if o.kind == "EditBox" then box = o end end
	check("Copy for Discord: the text, selected", box.text == api.statsDiscordText() and box.marked and box.focus and f:Refresh(660) > before)
	box.text = "typed"; box.scripts.OnTextChanged(box, true)
	check("the text cannot be changed", box.text == api.statsDiscordText())
	box.scripts.OnEscapePressed(box)
	check("Escape closes it", f:Refresh(660) == before)
	-- an empty period
	ns.db.statsPeriodRun = "session"
	local h = f:Refresh(660); f:SetHeight(h)
	check("nothing recorded: said so, no bar", find(f, "Nothing recorded in this period yet") and #bars() == 0 and #faults(f, 660, h) == 0)
	ns.db.statsPeriodRun = "all"
end

-- Overview
do
	f = open("statsoverview", 660)
	check("overview: the gold bar, a part for each source with gold", #bars() == 5 and find(f, "Auction house") and find(f, "Spent: ") and find(f, "The full bar is "))
	check("overview: the way to the next level", find(f, "24%") ~= nil)
	check("overview: zones", find(f, "1. Stranglethorn Vale") ~= nil)
	ns.db.statsView = "Tovin Hale-Realm"; f:Refresh(660)
	check("overview: another character has no experience bar", find(f, "The highest level") and not find(f, "24%"))
	ns.db.statsView = nil
end

-- a level 1 character with nothing yet
do
	ns.db.statsRuns["New-Realm"] = { reached = {}, levels = {} }
	ns.db.statsView = "New-Realm"
	for _, key in ipairs({ "statsoverview", "statsrun", "statssplits" }) do
		local fr = open(key, 660)
		local h = fr:Refresh(660); fr:SetHeight(h)
		local bad = faults(fr, 660, h)
		check("nothing recorded at all: " .. key, #bad == 0)
		for i = 1, math.min(#bad, 4) do print("     ", bad[i]) end
	end
	ns.db.statsView, ns.db.statsRuns["New-Realm"] = nil, nil
end

-- the plain rows: marked as drawn, still there for the search and as the fallback
do
	local all, options = true, false
	for _, d in ipairs(declared) do
		if d.page == "statsoptions" then options = options or d.drawn elseif not d.drawn then all = false; print("     ", d.page, d.label) end
	end
	check("every row of the drawn pages is marked, the Options are not", all and not options)
	local bare = { api = {}, onLogin = {}, db = {} }
	assert(loadfile(dir .. "/Tracker/StatsPages.lua", "t", env))("ForeverTrackerPlus", { tracker = bare })
	check("without the trail toolkit: no drawer, the plain rows show", bare.api.pageDrawers == nil)
end
print(pass and "ALL OK" or "SOME FAILED")
