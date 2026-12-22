-- 3.2.6: the run log window (RunLog.lua; user picked it from DungeonJournal's ideas): every run newest first, click for
-- the summary card, Shift-right-click deletes, best times only, only this character, /ftp runs.
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end

local all, named = {}, {}
local function frame(kind, name, parent)
	local f = { kind = kind, name = name, parent = parent, points = {}, shown = true, w = 100, h = 400, scripts = {} }
	local m = {
		ClearAllPoints = function(self) self.points = {} end,
		SetPoint = function(self, ...) self.points[#self.points + 1] = { ... } end,
		Show = function(self) self.shown = true; if self.scripts.OnShow then self.scripts.OnShow(self) end end,
		Hide = function(self) self.shown = false end,
		SetShown = function(self, v) self.shown = v and true or false end,
		IsShown = function(self) return self.shown end, IsVisible = function(self) return self.shown end,
		SetSize = function(self, w, h) self.w, self.h = w, h end, SetWidth = function(self, w) self.w = w end,
		SetHeight = function(self, h) self.h = h end, GetWidth = function(self) return self.w end,
		GetHeight = function(self) return self.h end, GetSize = function(self) return self.w, self.h end,
		GetParent = function(self) return self.parent end,
		SetScript = function(self, k, fn) self.scripts[k] = fn end, GetScript = function(self, k) return self.scripts[k] end,
		HookScript = function(self, k, fn) self.scripts[k] = fn end,
		SetText = function(self, t) self.text = t end, GetText = function(self) return self.text end,
		SetTexture = function(self, t) self.texture = t end,
		GetStringWidth = function() return 50 end, GetFont = function() return "font", 12, "" end,
		GetFrameLevel = function() return 1 end, GetPoint = function(self, i) return table.unpack(self.points[i or 1] or {}) end,
		GetNumPoints = function(self) return #self.points end,
		CreateTexture = function(self) return frame("tex", nil, self) end,
		CreateFontString = function(self) return frame("text", nil, self) end,
		GetChecked = function(self) return self.checked end, SetChecked = function(self, v) self.checked = v end,
	}
	all[#all + 1] = f
	if name then named[name] = f end
	return setmetatable(f, { __index = function(_, k) return m[k] or function() end end })
end
local function texts()
	local out = {}
	for _, f in ipairs(all) do
		if f.kind == "text" and type(f.text) == "string" and f.shown and (not f.parent or f.parent.shown ~= false) then
			out[#out + 1] = f.text
		end
	end
	return table.concat(out, "\n")
end

local ns = { api = {}, onLogin = {}, db = {} }
local api = ns.api
local slash, shown, shift = nil, nil, false
local lootSlash
api.addSlash = function(word, _, fn) if word == "runs" then slash = fn elseif word == "loothistory" then lootSlash = fn end end
-- the loot history (LootHistory.lua), stubbed
local drops = {
	{ id = 501, at = 3, boss = "Mutanus", dn = "Wailing Caverns", char = "Tester-Realm", mine = true },
	{ id = 502, at = 3, boss = "Mutanus", dn = "Wailing Caverns", char = "Alt-Realm", won = "Alice" },
}
api.lootHistory = function() return drops end
api.lootHistoryForRun = function(r) if r.name == "Wailing Caverns" then return { drops[1], drops[2] } end return {} end
api.lootHistoryItem = function(id) return "Item" .. id, "item:" .. id, 3, "icon" .. id end
api.lootHistoryWinner = function(x) return x.mine and "you" or x.won or "" end
api.lootHistoryTooltip = function(tip, x) tip.histFor = x end
api.showRunSummary = function(r) shown = r end
local col = setmetatable({}, { __index = function() return { 0.5, 0.5, 0.5 } end })
api.themeKit = { C = col,
	solid = function(f) return f:CreateTexture() end, border = function() end, gradient = function() end,
	text = function(parent) return parent:CreateFontString() end,
	makeButton = function(parent, label, w, onClick)
		local b = frame("Button", nil, parent); b.text = label; b.w = w; b.scripts.OnClick = onClick; return b
	end,
	makeSwitch = function(parent, h, get, set)
		local b = frame("Button", nil, parent)
		b.switch, b.redraw = true, function() b.on = get() end
		b.scripts.OnClick = function() set(not get()); b.redraw() end
		b.redraw()
		return b
	end }
local env = setmetatable({
	CreateFrame = function(kind, name, parent) return frame(kind, name, parent) end,
	UIParent = frame("Frame", "UIParent"), GameTooltip = frame("tip"), UISpecialFrames = {}, tinsert = table.insert,
	UnitName = function() return "Tester" end, GetRealmName = function() return "Realm" end,
	IsShiftKeyDown = function() return shift end, date = function() return "02 Dec 10:00" end,
}, { __index = _G })
env._G = env
assert(loadfile(dir .. "/Tracker/Trail.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
assert(loadfile(dir .. "/Tracker/RunLog.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
for _, fn in ipairs(ns.onLogin) do fn() end

ns.db.dungeonRuns = {
	{ name = "Deadmines", dur = 1500, lastKill = 1400, cleared = true, kills = 10, bosses = 10, char = "Tester-Realm", at = 1 },
	{ name = "Deadmines", dur = 1300, lastKill = 1200, cleared = true, kills = 10, bosses = 10, char = "Alt-Realm", at = 2 },
	{ name = "Wailing Caverns", dur = 900, kills = 3, bosses = 8, char = "Tester-Realm", at = 3 },
}
check("/ftp runs", slash ~= nil)
slash()
local win = named.ForeverTrackerPlusRunLog
check("the window opens", win and win.shown)
local rows = api.runLogRows()
check("all runs, newest first", #rows == 3 and rows[1].r.name == "Wailing Caverns" and rows[3].index == 1)
check("the list shows them", texts():find("Wailing Caverns", 1, true) and texts():find("3 runs shown", 1, true))
ns.db.runLogBest = true
rows = api.runLogRows()
check("best times only: the fastest clear of each dungeon", #rows == 1 and rows[1].r.char == "Alt-Realm")
ns.db.runLogBest, ns.db.runLogMine = nil, true
rows = api.runLogRows()
check("this character only", #rows == 2 and rows[1].r.char == "Tester-Realm" and rows[2].r.char == "Tester-Realm")
ns.db.runLogMine = nil
api.runLogRefresh()
local r1
for _, f in ipairs(all) do if f.kind == "Button" and rawget(f, "e") and f.e.r.name == "Wailing Caverns" then r1 = f end end
check("a run row", r1 ~= nil)
r1.scripts.OnClick(r1, "LeftButton")
check("click: its summary card", shown == ns.db.dungeonRuns[3])
r1.scripts.OnClick(r1, "RightButton")
check("right-click alone: nothing deleted", #ns.db.dungeonRuns == 3)
shift = true
r1.scripts.OnClick(r1, "RightButton")
shift = false
check("Shift-right-click: deleted", #ns.db.dungeonRuns == 2 and ns.db.dungeonRuns[2].name == "Deadmines")
local function switchOf(label)
	-- (its words stand at the switch's left)
	for _, f in ipairs(all) do
		if f.kind == "text" and f.text == label then return f.points[1] and f.points[1][2], f end
	end
end
local bb, bbText = switchOf("Best times only")
check("the switches: best times and this character, off", bb and bb.switch and not bb.on and switchOf("This character").switch)
bb.scripts.OnClick(bb)
check("the Best times switch: kept", ns.db.runLogBest == true and bb.on == true)
-- 3.3.4: "best" is counted anew each time, for the same dungeon and the same side
do
	local old = ns.db.dungeonRuns
	ns.db.runLogBest = nil
	local a = { name = "Scarlet Monastery", side = "Cathedral", dur = 1000, lastKill = 900, cleared = true, newBest = true, kills = 4, bosses = 4, char = "Tester-Realm", at = 1 }
	local b = { name = "Scarlet Monastery", side = "Graveyard", dur = 500, lastKill = 400, cleared = true, kills = 2, bosses = 2, char = "Tester-Realm", at = 2 }
	ns.db.dungeonRuns = { a, b }
	check("another side's faster run: both are best times", api.runLogStanding(a) == "best time" and api.runLogStanding(b) == "best time")
	local c = { name = "Scarlet Monastery", side = "Cathedral", dur = 900, lastKill = 775, cleared = true, newBest = true, kills = 4, bosses = 4, char = "Alt-Realm", at = 3 }
	ns.db.dungeonRuns[3] = c
	check("a faster run: the old one loses its best tag and shows the difference", api.runLogStanding(c) == "best time" and api.runLogStanding(a) == "+2:05")
	check("not cleared: the bosses", api.runLogStanding({ name = "Scarlet Monastery", kills = 3, bosses = 4 }) == "3 of 4")
	api.runLogRefresh()
	check("the list shows it", texts():find("+2:05", 1, true) and select(2, texts():gsub("best time", "")) == 2)
	ns.db.runLogBest = true
	rows = api.runLogRows()
	check("best times only: one for each side", #rows == 2 and rows[1].r == c and rows[2].r == b)
	ns.db.dungeonRuns = old
end
-- 3.2.6 (user): the loot of each run, and the loot history view
ns.db.runLogBest = nil
ns.db.dungeonRuns[#ns.db.dungeonRuns + 1] = { name = "Wailing Caverns", dur = 900, kills = 3, bosses = 8, char = "Tester-Realm", at = 3 }
api.runLogRefresh()
check("a run's loot: count and yours in green", texts():find("2 |cff5fd068(1)|r", 1, true) ~= nil)
local tipLines = {}
env.GameTooltip.AddDoubleLine = function(_, a, b) tipLines[#tipLines + 1] = a .. " | " .. b end
for _, f in ipairs(all) do if f.kind == "Button" and rawget(f, "e") and f.e.r and f.e.r.name == "Wailing Caverns" then r1 = f end end
r1.scripts.OnEnter(r1)
check("a run's tooltip lists its drops and who got them", table.concat(tipLines, ";"):find("Item502 | Mutanus  Alice", 1, true) ~= nil)
local mb, tr
for _, f in ipairs(all) do
	if f.kind == "Button" and f.text == "Loot history" then mb = f elseif f.kind == "Button" and f.text == "Runs" then tr = f end
end
check("the two tabs", mb ~= nil and tr ~= nil)
mb.scripts.OnClick(mb)
check("loot history view: every drop", ns.db.runLogLoot and #api.runLogLootRows() == 2 and texts():find("Item501", 1, true)
	and texts():find("Mutanus, Wailing Caverns", 1, true) and texts():find("Alice", 1, true))
check("loot history view: no best times switch, this character stays", not bb.shown and not bbText.shown and switchOf("This character").shown)
ns.db.runLogMine = true
check("this character: only its drops", #api.runLogLootRows() == 1 and api.runLogLootRows()[1].x.id == 501)
ns.db.runLogMine = nil
api.runLogRefresh()
local dr
for _, f in ipairs(all) do if f.kind == "Button" and rawget(f, "e") and f.e.x and f.e.x.id == 502 then dr = f end end
dr.scripts.OnEnter(dr)
check("hover a drop: its rolls", env.GameTooltip.histFor == drops[2])
-- 3.3.4: a drop opens to its rolls, the highest first, a bar as long as the roll; the newest one with rolls at first
do
	drops[2].rolls = { { p = "Bob", k = "greed", r = 40 }, { p = "Alice", k = "need", r = 88 }, { p = "Cy", k = "pass" } }
	api.openRunLog(true)
	for _, f in ipairs(all) do if f.kind == "Button" and f.shown and rawget(f, "e") and f.e.x and f.e.x.id == 502 then dr = f end end
	local function bars()
		local n = 0
		for _, b in ipairs(dr.bars) do if b.shown then n = n + 1 end end
		return n
	end
	local b1, b2, b3 = dr.bars[1], dr.bars[2], dr.bars[3]
	check("the rolls are open: highest first, Need or Greed, the number", bars() == 3 and b1.who.text == "Alice" and b1.what.text == "Need"
		and b1.num.text == "88" and b2.who.text == "Bob" and b2.what.text == "Greed" and b3.what.text == "Pass" and b3.num.text == "")
	check("the bars: as long as the roll, none for a pass", b1.bar.share == 0.88 and b2.bar.share == 0.4 and b3.bar.shown == false)
	local tall = dr.h
	dr.scripts.OnClick(dr, "LeftButton")
	check("a click closes them", bars() == 0 and dr.h < tall)
	dr.scripts.OnClick(dr, "LeftButton")
	check("and opens them again", bars() == 3 and dr.h == tall)
end
local linked
env.ChatEdit_InsertLink = function(l) linked = l end
shift = true
dr.scripts.OnClick(dr, "LeftButton")
shift = false
check("Shift-click a drop: linked, nothing deleted", linked == "item:502" and #ns.db.dungeonRuns == 3)
tr.scripts.OnClick(tr)
check("the Runs tab: the runs again, nothing left of a drop", not ns.db.runLogLoot and bb.shown and not texts():find("Greed", 1, true))
mb.scripts.OnClick(mb)
slash()
check("/ftp runs in the loot view: back to the runs", win.shown and not ns.db.runLogLoot)
lootSlash()
check("/ftp loothistory: the loot view", win.shown and ns.db.runLogLoot)
lootSlash()
check("/ftp loothistory again: closed", not win.shown)
slash()
ns.db.dungeonRuns = nil
api.runLogRefresh()
check("no runs: says so", texts():find("No run yet", 1, true) ~= nil)
slash()
check("/ftp runs again: closed", not win.shown)
print(pass and "PASS" or "FAILED")
