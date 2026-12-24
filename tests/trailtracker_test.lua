-- 3.3.4: the quest list in the picked look (Own/Frame.lua, Own/Rows.lua, Own/Data.lua, Extras.lua, Rares.lua): the card of
-- the nearest quest, the rings in one column, the dots and folds of the zone headers, the turn-in lines, and that no
-- text or tag lies over another. The stand-in game here works out where things are (points, sizes, a text's width).
local dir = arg[1]
local out = arg[2] -- a file: what is on screen is written there (to draw it)
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c and true or false end

---------------------------------------------------------------------------------------------------------------------
-- regions with a place
local all, clock = {}, 100
local function plain(t)
	return (tostring(t or ""):gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end
local M = {}
local function region(kind, parent, layer, sub)
	local r = setmetatable({ kind = kind, parent = parent, shown = true, pts = {}, w = 0, h = 0, level = parent and (parent.level or 0) + 1 or 0,
		scripts = {}, layer = layer, sub = sub, alpha = 1 }, { __index = function(_, k) return M[k] or (type(k) == "string" and k:match("^%u") and function() end or nil) end })
	all[#all + 1] = r
	return r
end
function M:CreateTexture(_, layer, _, sub) return region("tex", self, layer or "ARTWORK", sub) end
function M:CreateFontString(_, layer, font) local f = region("text", self, layer or "ARTWORK"); if font then f.size = 12 end; f.wrap = true; return f end
function M:CreateMaskTexture() return region("mask", self) end
function M:GetParent() return self.parent end
function M:SetParent(p) self.parent = p end
function M:SetSize(w, h) self.w, self.h = w, h; if self.scripts.OnSizeChanged then self.scripts.OnSizeChanged(self) end end
function M:SetWidth(w) self.w = w end
function M:SetHeight(h) self.h = h end
function M:ClearAllPoints() self.pts = {} end
function M:SetPoint(p, a, b, c, d)
	if type(a) == "number" then a, b, c, d = nil, nil, a, b end
	if type(a) == "string" then a, b, c, d = nil, a, b, c end
	if type(b) == "number" then b, c, d = nil, b, c end
	for i, q in ipairs(self.pts) do if q[1] == p then table.remove(self.pts, i) break end end
	self.pts[#self.pts + 1] = { p, a or self.parent, b or p, c or 0, d or 0 }
end
function M:GetPoint(i) local p = self.pts[i or 1]; if p then return table.unpack(p, 1, 5) end end
function M:GetNumPoints() return #self.pts end
function M:SetAllPoints(o) self.pts = { { "TOPLEFT", o or self.parent, "TOPLEFT", 0, 0 }, { "BOTTOMRIGHT", o or self.parent, "BOTTOMRIGHT", 0, 0 } } end
function M:Show() self.shown = true end
function M:Hide() self.shown = false end
function M:SetShown(v) self.shown = v and true or false end
function M:IsShown() return self.shown end
function M:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function M:SetScript(k, f) self.scripts[k] = f end
function M:GetScript(k) return self.scripts[k] end
function M:HookScript(k, f) self.scripts[k] = self.scripts[k] or f end
function M:GetFrameLevel() return self.level end
function M:SetFrameLevel(v) self.level = v end
function M:GetFrameStrata() return "LOW" end
function M:GetEffectiveScale() return 1 end
function M:GetScale() return 1 end
function M:SetAlpha(a) self.alpha = a end
function M:GetAlpha() return self.alpha end
function M:GetEffectiveAlpha() return 1 end
function M:SetScrollChild(c) c.scrollIn = self; c.pts = { { "TOPLEFT", self, "TOPLEFT", 0, 0 } } end
function M:GetVerticalScroll() return 0 end
function M:IsProtected() return false end
function M:IsMouseEnabled() return false end
function M:IsMouseOver() return false end
function M:IsObjectType(k) return k == (self.kind == "tex" and "Texture" or self.kind == "text" and "FontString" or "Frame") end
function M:GetObjectType() return self.kind == "tex" and "Texture" or "Frame" end
function M:SetTexture(f) self.file, self.color = f, nil; return true end
function M:GetTexture() return self.file end
function M:SetColorTexture(r, g, b, a) self.file, self.color = nil, { r, g, b, a or 1 } end
function M:SetVertexColor(r, g, b, a) self.tint = { r, g, b, a or 1 } end
function M:SetTexCoord(...) self.coords = { ... } end
function M:SetGradient(_, a, b) self.grad = { a, b } end
function M:SetFont(f, s) self.size = s; return true end
function M:SetFontObject(o) self.size = o.size; self.fo = o; if o.color then self.tcolor = o.color end end
function M:GetFontObject() return self.fo end
function M:GetFont() return "font", self.size or 12, "" end
function M:SetTextColor(r, g, b, a) if self.isFont then self.color = { r, g, b, a or 1 } else self.tcolor = { r, g, b, a or 1 } end end
function M:GetTextColor() return 1, 1, 1 end
function M:SetText(t)
	if self.kind == "text" and not self.size and t ~= nil and t ~= "" then error("FontString:SetText(): Font not set", 2) end -- (as the game)
	self.text = t ~= nil and tostring(t) or "" end
function M:GetText() return self.text end
function M:SetWordWrap(v) self.wrap = v end
function M:SetJustifyH(j) self.justify = j end
function M:GetStringWidth()
	local w = #plain(self.text) * self.size * 0.5
	for px in tostring(self.text or ""):gmatch("|T[^:]*:(%d+)") do w = w + tonumber(px) end
	if self.wrap and self.w > 0 and w > self.w then return self.w end
	return w
end
M.GetUnboundedStringWidth = function(self) local w = self.w; self.w = 0; local r = self:GetStringWidth(); self.w = w; return r end
function M:GetStringHeight()
	local w = self:GetUnboundedStringWidth()
	local lines = self.wrap and self.w > 0 and math.max(math.ceil(w / self.w - 1e-6), 1) or 1
	return lines * self.size
end
local H = { LEFT = 0, CENTER = 0.5, RIGHT = 1 }
local function part(p) return p:find("LEFT") and 0 or p:find("RIGHT") and 1 or 0.5, p:find("TOP") and 0 or p:find("BOTTOM") and 1 or 0.5 end
-- left, top (down), width, height on the screen
local function rect(r, depth)
	depth = depth or 0
	if r.root then return 0, 0, r.w, r.h end
	assert(depth < 40, "points in a circle")
	local xs, ys = {}, {}
	for _, p in ipairs(r.pts) do
		local l, t, w, h = rect(p[2], depth + 1)
		local fx, fy = part(p[3]); local mx, my = part(p[1])
		xs[#xs + 1] = { mx, l + w * fx + p[4] }; ys[#ys + 1] = { my, t + h * fy - p[5] }
	end
	local w, h = r.w, r.h
	if r.kind == "text" then
		if w <= 0 then w = r:GetStringWidth() end
		if h <= 0 then h = r:GetStringHeight() end
	end
	local function solve(list, size)
		for i = 1, #list do for k = i + 1, #list do
			if list[i][1] ~= list[k][1] then
				local s = (list[k][2] - list[i][2]) / (list[k][1] - list[i][1])
				return list[i][2] - list[i][1] * s, s
			end
		end end
		local a = list[1] or { 0, 0 }
		return a[2] - a[1] * size, size
	end
	local l, w2 = solve(xs, w); local t, h2 = solve(ys, h)
	return l, t, w2, h2
end
function M:GetLeft() return (rect(self)) end
function M:GetRight() local l, _, w = rect(self); return l + w end
function M:GetTop() local _, t = rect(self); return 1000 - t end
function M:GetBottom() local _, t, _, h = rect(self); return 1000 - t - h end
function M:GetWidth() if self.root or #self.pts < 2 then return self.kind == "text" and self.w <= 0 and self:GetStringWidth() or self.w end local _, _, w = rect(self); return w end
function M:GetHeight() if self.root or #self.pts < 2 then return self.h end local _, _, _, h = rect(self); return h end
function M:GetSize() return self:GetWidth(), self:GetHeight() end

---------------------------------------------------------------------------------------------------------------------
-- the game
local ui = region("frame"); ui.root, ui.w, ui.h = true, 1600, 1000
local blizzard = region("frame", ui); blizzard.w = 260
blizzard.Header, blizzard.MinimizeButton = false, false
local QUESTS = {
	[1] = { title = "The People's Militia", level = 17, zone = "Westfall", objectives = { { "Defias Highwayman: 9/15", 9, 15 },
		{ "Defias Pathstalker: 5/5", 5, 5 }, { "Defias Knuckleduster: 2/5", 2, 5 } }, yards = 120, xp = 1350 },
	[2] = { title = "The Defias Brotherhood", level = 18, zone = "Westfall", objectives = { { "A Mysterious Message: 0/1", 0, 1 } }, yards = 340, xp = 1350 },
	[3] = { title = "Red Leather Bandanas", level = 15, zone = "Westfall", complete = true, objectives = { { "Red Leather Bandana: 15/15", 15, 15 } }, yards = 410, who = { "Scout Galiaan", "Westfall" } },
	[4] = { title = "Keeper of the Flame", level = 16, zone = "Westfall", complete = true, objectives = {}, who = { "Captain Grayson", "Stormwind City" } },
	[5] = { title = "Red Silk Bandanas", level = 17, zone = "The Deadmines", objectives = { { "Red Silk Bandana: 4/10", 4, 10 } }, xp = 2950, icon = true },
	[6] = { title = "Destruction in Deadmines", level = 18, zone = "The Deadmines", objectives = { { "Place the explosives beside the forge", 0, 1 } }, xp = 2700, icon = true },
	[7] = { title = "Blackrock Menace", level = 21, zone = "Redridge Mountains", objectives = {} },
	[8] = { title = "Messenger to Westfall", level = 14, zone = "Redridge Mountains", complete = true, objectives = {} },
}
local ORDER = { 1, 2, 3, 4, 5, 6, 7, 8 }
local fonts = {}
local pos = { continent = 0, x = 0, y = 0, map = 1436 }
local env
env = setmetatable({
	UIParent = ui, ObjectiveTrackerFrame = blizzard, STANDARD_TEXT_FONT = "font",
	CreateFrame = function(_, name, parent) local f = region("frame", parent or ui); f.name = name; if name then env[name] = f end return f end,
	CreateFont = function(n) local f = region("font"); f.isFont = true; fonts[n] = f; return f end,
	CreateColor = function(r, g, b, a) return { r, g, b, a } end,
	GetTime = function() return clock end, InCombatLockdown = function() return false end,
	hooksecurefunc = function() end, wipe = function(t) for k in pairs(t) do t[k] = nil end return t end,
	C_Timer = { After = function() end, NewTicker = function() return { Cancel = function() end } end },
	GetPlayerFacing = function() return 0 end, GetRealZoneText = function() return "Westfall" end, GetZoneText = function() return "Westfall" end,
	GameTooltip = region("frame", ui), IsInInstance = function() return false end, GetMoney = function() return 0 end,
	GetCursorPosition = function() return 0, 0 end,
	GetQuestLogRewardXP = function(id) return QUESTS[id] and QUESTS[id].xp or 0 end,
	C_Map = { GetBestMapForUnit = function() return 1436 end, GetMapInfo = function() return { name = "Westfall" } end },
	C_QuestLog = {
		GetNumQuestLogEntries = function() return #ORDER, #ORDER end, GetMaxNumQuestsCanAccept = function() return 40 end,
		GetInfo = function(i) return ORDER[i] and { questID = ORDER[i], title = QUESTS[ORDER[i]].title, level = QUESTS[ORDER[i]].level } end,
		GetLogIndexForQuestID = function(id) return id end, GetTitleForQuestID = function(id) return QUESTS[id].title end,
		GetNumQuestWatches = function() return 0 end, IsComplete = function(id) return QUESTS[id].complete end,
		IsFailed = function() return false end,
		GetQuestObjectives = function(id)
			local t = {}
			for i, o in ipairs(QUESTS[id].objectives) do t[i] = { text = o[1], numFulfilled = o[2], numRequired = o[3], finished = o[2] >= o[3] } end
			return t
		end,
	},
}, { __index = _G })
env._G = env
local ns = { api = {}, onLogin = {}, db = { trackMode = "all", zoneSort = true, distanceClosest = 0, questCount = true, showXP = true, xpColor = { 1, 1, 1 }, zoneHeaderX = 4, zoneHeaderPadY = 6 } }
local api, db = ns.api, ns.db
local root = { tracker = ns }
local function use(f) assert(loadfile(dir .. "/Tracker/" .. f .. ".lua", "t", env))("ForeverTrackerPlus", root) end
use("Trail"); use("Own/Data"); use("Own/Look"); use("Own/Rows"); use("Own/Recipes"); use("Own/Frame")
use("Extras"); use("Rares")
api.questZoneName = function(id) return QUESTS[id].zone end
api.isCurrentZoneName = function(z) return z == "Westfall" end
api.orderQuests = function(l) return l end
api.playerWorldPos = function() return pos end
api.questDirection = function(id) return QUESTS[id].yards, QUESTS[id].yards and 0.7 end
api.turnInPlace = function(id) local w = QUESTS[id].who; if w then return w[1], w[2] end end
api.turnInBundles = function() return { Westfall = 2 } end
api.questDifficultyRGB = function() return 1, 0.82, 0 end
api.questClassifier = function(id) if QUESTS[id].icon then return { file = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Gate" } end end
api.zoneLabelFor = function(z) return api.ownZoneLabelFor(z) end
api.ownItemFor = nil
for _, f in ipairs(ns.onLogin) do f() end
api.raresSpotted = api.raresSpotted
local function draw() clock = clock + 5; api.ownRebuild(); api.refreshQuestDistances(true) end
draw()

---------------------------------------------------------------------------------------------------------------------
-- what is on the list
local function rowsShown() local t = {} for _, fs in ipairs(api.ownRowsForTests()) do if fs:IsVisible() then t[#t + 1] = fs end end return t end
local function find(text) for _, fs in ipairs(rowsShown()) do if plain(fs.text):find(text, 1, true) then return fs end end end
local function overlaps()
	local list = {}
	for _, r in ipairs(all) do
		if r.kind == "text" and r:IsVisible() and plain(r.text) ~= "" then
			local l, t, w, h = rect(r)
			-- (the text itself, not its box)
			local tw = math.min(r:GetStringWidth(), w)
			if r.justify == "CENTER" then l = l + (w - tw) / 2 elseif r.justify == "RIGHT" then l = l + w - tw end
			list[#list + 1] = { l = l, t = t, r = l + tw, b = t + h, text = plain(r.text) }
		end
	end
	for i, a in ipairs(list) do for k = i + 1, #list do
		local b = list[k]
		if a.l < b.r - 1 and b.l < a.r - 1 and a.t < b.b - 1 and b.t < a.b - 1 then
			return ("\"%s\" over \"%s\""):format(a.text, b.text)
		end
	end end
end
local function clean(label) local o = overlaps(); check(label .. (o and ": " .. o or ""), o == nil) end
local function inside(r, box)
	local l, t, w, h = rect(r); local bl, bt, bw, bh = rect(box)
	return l >= bl - 0.5 and t >= bt - 0.5 and l + w <= bl + bw + 0.5 and t + h <= bt + bh + 0.5
end
local function dump(file)
	local f = io.open(file, "w")
	for i, r in ipairs(all) do
		if (r.kind == "text" or r.kind == "tex") and r:IsVisible() then
			local l, t, w, h = rect(r)
			local c = r.tint or { 1, 1, 1, 1 }
			local tc = r.tcolor or { 1, 0.82, 0, 1 }
			local g = r.grad
			f:write(table.concat({ r.kind, l, t, w, h, r.parent.level, r.layer or "ARTWORK", r.sub or 0, r.alpha * r.parent.alpha, i,
				tostring(r.file or ""), r.color and table.concat(r.color, ",") or "", table.concat(c, ","),
				g and (table.concat(g[1], ",") .. ";" .. table.concat(g[2], ",")) or "",
				r.coords and table.concat(r.coords, ",") or "", r.size or 0, table.concat(tc, ","), r.justify or "LEFT",
				(tostring(r.text or ""):gsub("\n", "\\n")) }, "\t"), "\n")
		end
	end
	f:close()
end

local card = api.ownCardForTests()
check("the nearest quest is a card", card and card:IsVisible())
local title = find("[17] The People's Militia")
check("its title is in the card", title and inside(title, card))
local bars, used = api.ownGoalBarsForTests()
check("a bar for each goal", used == 3 and bars[1].share == 9 / 15 and bars[2].share == 1)
check("the counts in the card, the name without its count", find("9/15") and find("Defias Highwayman").text == "Defias Highwayman" and inside(find("9/15"), card))
check("the rewards at its foot, not in its title", find("1350xp") and find("1350xp") ~= title and inside(find("1350xp"), card) and not title.text:find("xp", 1, true))
clean("nothing lies over anything")
local column
local one = true
for _, id in ipairs({ "People's Militia", "Defias Brotherhood", "Leather Bandanas" }) do
	local w = find(id).qtsDistance
	local l, _, pw = rect(w.arrow)
	column = column or l + pw / 2
	one = one and w.text:IsVisible() and math.abs(l + pw / 2 - column) < 0.6
end
check("all rings in one column", one)
check("the card's ring inside the card", inside(title.qtsDistance.arrow, card))
check("a finished quest: who takes it in; the zone when it is another one", find("Turn in to Scout Galiaan").text == "Turn in to Scout Galiaan"
	and find("Turn in to Captain Grayson").text == "Turn in to Captain Grayson, Stormwind City")
check("not known: ready for turn-in", find("Ready for turn-in") ~= nil)
check("a row keeps its words and count, with no dash", find("A Mysterious Message: 0/1").text == "A Mysterious Message: 0/1")
local head = find("Westfall")
check("a zone header: its name and the turn-ins, no dots (user)", not head.text:find("|T", 1, true) and head.text:find("2 turn-ins", 1, true))
if out then dump(out) end

-- a click on a zone header folds it
local zoneButtons = api.ownZoneButtonsForTests()
local function zoneButton(z) for _, b in ipairs(zoneButtons) do if b:IsShown() and b.zone == z then return b end end end
zoneButton("The Deadmines").scripts.OnClick(zoneButton("The Deadmines"))
draw()
check("a click folds a zone", not find("Red Silk Bandanas") and find("The Deadmines") and zoneButton("The Deadmines").sign:IsShown())
check("kept over a reload", db.zoneFolds.zones["The Deadmines"] == true)
zoneButton("The Deadmines").scripts.OnClick(zoneButton("The Deadmines"))
draw()
check("another click opens it", find("Red Silk Bandanas") and db.zoneFolds.zones["The Deadmines"] == nil)
zoneButton("Westfall").scripts.OnClick(zoneButton("Westfall"))
draw()
check("the nearest quest's zone folded: no card (no other quest has a place)", not card:IsVisible())
zoneButton("Westfall").scripts.OnClick(zoneButton("Westfall"))
db.expandCurrentZone = true
draw()
check("\"Expand current zone only\": the others folded", find("Defias Brotherhood") and not find("Red Silk Bandanas") and not find("Blackrock Menace"))
zoneButton("The Deadmines").scripts.OnClick(zoneButton("The Deadmines"))
draw()
check("a folded zone opens with a click", find("Red Silk Bandanas") ~= nil)
if out then dump(out .. ".folded") end
db.expandCurrentZone = nil
draw()

-- another quest is clearly nearer: the card moves, and that quest leads its zone
QUESTS[3].yards = 20
clock = clock + 5
draw()
local bandanas = find("[15] Red Leather Bandanas")
check("the card moved to the finished quest", bandanas and inside(bandanas, card) and card.check:IsVisible())
check("ready for turn-in, who and where in the card", inside(find("Ready for turn-in"), card) and inside(find("Scout Galiaan"), card))
check("the first of its zone", (rect(find("Westfall"))) and select(2, rect(card)) < select(2, rect(find("[17] The People's Militia"))))
clean("the finished card: nothing lies over anything")
if out then dump(out .. ".done") end
QUESTS[3].yards = 410

-- the header's tags: a rare, the explored areas and the turn-ins do not fit on one line
api.zoneExploration = function() return 7, 12, nil, nil, nil, nil, "Westfall" end
api.rareTagWidth = function(z) return z == "Westfall" and 150 or nil end
draw()
local fs = find("Westfall")
check("too full: the rare gets a line of its own under the header", rawget(fs, "ftpRareBelow") == true and fs.ftpRareRoom >= 150)
local _, ht, _, hh = rect(fs); local _, ct = rect(card)
check("and the card starts under that line", ct >= ht + hh + 12)
local room = api.zoneTagRoom(fs)
check("Explored: only the room right of the dots and turn-ins", room and room >= 0 and rect(fs) - rect(fs.parent) + fs:GetStringWidth() + 8 + room <= 284.5)
api.rareTagWidth = function() return nil end
QUESTS[1].zone, QUESTS[2].zone = "The Deadmines", "The Deadmines"
api.turnInBundles = function() return {} end
draw()
check("room enough: no second line", not rawget(find("Westfall"), "ftpRareBelow") and api.zoneTagRoom(find("Westfall")) > 80)
api.rareTagWidth = function() return 60 end
draw()
fs = find("Westfall")
check("a rare on the same line: Explored gets less room", rawget(fs, "ftpRareBelow") or rect(fs) - rect(fs.parent) + fs:GetStringWidth() + 8 + api.zoneTagRoom(fs) + 8 + 60 <= 284.5)
check("a text that is no zone header: no answer", api.zoneTagRoom(find("Red Silk")) == nil and api.zoneTagRoom(nil) == nil)
db.widthExtra = -110
draw()
check("no room: 0", api.zoneTagRoom(find("Redridge Mountains")) ~= nil and api.zoneTagRoom(find("The Deadmines")) >= 0)
db.widthExtra = nil
api.rareTagWidth = function() return nil end
QUESTS[1].zone, QUESTS[2].zone = "Westfall", "Westfall"
api.turnInBundles = function() return { Westfall = 2 } end

-- settings
db.nearCard = false
draw()
check("the card off: a row like the others", not card:IsVisible() and find("Defias Highwayman: 9/15"))
clean("no card: nothing lies over anything")
db.nearCard = nil
db.progressBarUnder = true
draw()
local _, n = api.ownGoalBarsForTests()
check("\"Under the objective\": thin bars under the other quests' goals too", n > 3)
db.progressBarUnder, db.progressBars = nil, false
draw()
_, n = api.ownGoalBarsForTests()
check("progress bars off: none, the counts stay", n == 0 and find("9/15"))
db.progressBars = nil
db.widthExtra = 160
draw()
clean("a wide tracker: nothing lies over anything")
if out then dump(out .. ".wide") end
db.widthExtra, db.questScale = -60, 1.4
draw()
clean("narrow with big text: nothing lies over anything")
if out then dump(out .. ".narrow") end
db.widthExtra, db.questScale = nil, nil

-- a section of the kit draws itself; its note stands in the header
local got
api.sectionDrawers = { ownLegacyCollapsed = function(host, w, top, entries) if host then got = { w, top, #entries }; return 40, "3 of 5" end end }
api.ownLegacy = function() return { { name = "Boars", have = 3, need = 5, lines = {} } } end
api.ownApplyCollapse()
local block
for _, b in ipairs(api.ownBlocksForTests()) do if b.key == "ownLegacyCollapsed" then block = b end end
check("a section draws itself under its header", got and got[3] == 1 and block.h >= 40 + got[2] and block.header.count.text == "3 of 5")
check("and no plain rows", not (block.rows[1] and block.rows[1]:IsShown()))
api.sectionDrawers = { ownLegacyCollapsed = function(host) if host then error("x") end end }
api.ownApplyCollapse()
check("its error: the plain rows", block.rows[1] and block.rows[1]:IsShown())

-- the quest tooltip: round picture, a bar for the goal, the experience at the right
do
	local tip, lines = env.GameTooltip, {}
	tip.w, tip.h, tip.pts = 240, 200, { { "TOPLEFT", ui, "TOPLEFT", 0, 0 } }
	tip.GetName = function() return "GameTooltip" end
	tip.NumLines = function() return #lines end
	tip.AddLine = function(self, t)
		local fs = self:CreateFontString(nil, "ARTWORK", "GameTooltipText")
		fs.wrap = false
		fs:SetText(t)
		fs:SetPoint("TOPLEFT", self, "TOPLEFT", 10, -10 - 14 * #lines)
		lines[#lines + 1] = fs
		env["GameTooltipTextLeft" .. #lines] = fs
	end
	tip.AddDoubleLine = function(self, l, r) self:AddLine(l); lines[#lines].right = r end
	db.tooltips = true
	local ok, err = pcall(api.showQuestTooltip, ui, 5, "x")
	check("the quest tooltip draws" .. (ok and "" or ": " .. tostring(err)), ok)
	local function has(l, r) for _, fs in ipairs(lines) do if plain(fs.text) == l and (r == nil or fs.right == r) then return true end end end
	check("name, level and zone, the goal with its count, the experience", has("Red Silk Bandanas") and has("Level 17, The Deadmines")
		and has("Red Silk Bandana", "4/10") and has("Rewards", "2950 xp"))
	local bar, icon
	for _, r in ipairs(all) do
		if r.share == 0.4 and r.parent and r.parent.parent == tip and r:IsVisible() then bar = r end
		if r.pic and r.parent and r.parent.parent == tip and r:IsVisible() then icon = r end
	end
	check("its bar and the dungeon's picture", bar and icon and icon.pic.file:find("Gate", 1, true))
	tip.scripts.OnTooltipCleared(tip)
	check("cleared: the parts go with it", not bar:IsShown() and not icon:IsShown())
end
print(pass and "PASSED" or "FAILED")
if not pass then os.exit(1) end
