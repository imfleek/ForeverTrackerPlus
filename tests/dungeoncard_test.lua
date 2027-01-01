-- R106-84: the dungeon card at the top of the tracker (Delves look): "Dungeon"/"Raid", the instance's name, the
-- group's size, the group's deaths by the skull, and (3.2.6, no DungeonJournal) our own bosses under it
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end

local all = {}
local function frame(name)
	local f = { name = name, points = {}, shown = true, alpha = 1, scale = 1, w = 100, h = 10, scripts = {}, mouse = true,
		movable = true }
	local methods = {
		ClearAllPoints = function(self) self.points = {} end,
		SetPoint = function(self, ...) self.points[#self.points + 1] = { ... } end,
		GetNumPoints = function(self) return #self.points end,
		GetPoint = function(self, i) return table.unpack(self.points[i]) end,
		Show = function(self) self.shown = true end, Hide = function(self) self.shown = false end,
		IsShown = function(self) return self.shown end, SetShown = function(self, v) self.shown = v and true or false end,
		SetAlpha = function(self, a) self.alpha = a end, SetScale = function(self, s) self.scale = s end,
		GetScale = function(self) return self.scale end,
		SetParent = function(self, p) self.parent = p end, GetParent = function(self) return self.parent end,
		EnableMouse = function(self, v) self.mouse = v end,
		SetMovable = function(self, v) self.movable = v end, IsMovable = function(self) return self.movable end,
		SetSize = function(self, w, h) self.w, self.h = w, h end, GetWidth = function(self) return self.w end,
		SetHeight = function(self, h) self.h = h end, GetHeight = function(self) return self.h end,
		GetSize = function(self) return self.w, self.h end,
		SetScript = function(self, k, fn) self.scripts[k] = fn end,
		GetEffectiveScale = function() return 1 end, GetLeft = function() return 100 end,
		GetFrameStrata = function() return "MEDIUM" end, GetFrameLevel = function() return 1 end,
		CreateFontString = function() return frame("text") end, CreateTexture = function() return frame("tex") end,
		SetTexture = function(self, t) self.ftpArt = type(t) == "string" and t or nil end,
		SetText = function(self, t) self.text = t end, GetText = function(self) return self.text end,
		GetFont = function(self) local fo = rawget(self, "font"); if fo then return fo[1], fo[2], fo[3] end return "font", 12, "" end,
		SetFont = function(self, f, sz, fl) self.font = { f, sz, fl } end,
		GetUnboundedStringWidth = function(self)
			local fo = rawget(self, "font")
			return #(tostring(rawget(self, "text") or "")) * (fo and fo[2] or 12) * 0.6
		end,
		SetJustifyH = function(self, j) self.justH = j end, SetWidth = function(self, w) self.w = w end, SetShadowOffset = function(self, x, y) self.shadow = { x, y } end,
		SetBackdropColor = function(self, ...) self.bg = { ... } end, GetBackdropColor = function(self) return table.unpack(rawget(self, "bg") or { 0.07, 0.065, 0.06, 0.88 }) end,
		SetBackdropBorderColor = function(self, ...) self.border = { ... } end,
		GetBackdropBorderColor = function(self) return table.unpack(rawget(self, "border") or { 0.48, 0.40, 0.27, 1 }) end,
	}
	all[#all + 1] = f
	return setmetatable(f, { __index = function(_, k) return methods[k] or function() end end })
end
local function hasText(t) for _, f in ipairs(all) do if rawget(f, "text") == t then return true end end return false end

local inside, kind, members = true, "party", 4
local dead = {}
local units = { player = "Me", party1 = "Ana", party2 = "Bo", party3 = "Cy" }
local ns = { api = {}, onLogin = {}, db = {}, lootData = { instances = {} } }
local env = setmetatable({
	CreateFrame = function(_, name) return frame(name) end, UIParent = frame("UIParent"),
	IsInInstance = function() return inside, kind end,
	GetInstanceInfo = function() return "The Deadmines", kind, 1, "Normal", 5, 0, false, 36 end,
	GetNumGroupMembers = function() return members end, IsInRaid = function() return false end,
	UnitExists = function(u) return units[u] ~= nil end, UnitName = function(u) return units[u] end,
	UnitIsDeadOrGhost = function(u) return dead[u] or false end, UnitIsFeignDeath = function() return false end,
	LFG_TYPE_DUNGEON = "Dungeon", LFG_TYPE_RAID = "Raid", GameTooltip = frame("tip"),
	issecretvalue = function() return false end, unpack = table.unpack,
	wipe = function(t) for k in pairs(t) do t[k] = nil end return t end,
}, { __index = _G })
env._G = env
local chunk = assert(loadfile(dir .. "/Tracker/Dungeon.lua", "t", env))
chunk("ForeverTrackerPlus", { tracker = ns })
local api = ns.api
-- our own parts (LootCore.lua, DungeonPlus.lua, DungeonBosses.lua), stubbed
local run = nil
local bossCalls, hideCalls, resets, wings, lootOpened = 0, 0, 0, 0, 0
api.lootHere = function() return "deadmines", { name = "The Deadmines", bosses = {} }, { "deadmines" } end
api.dungeonRunInfo = function() return run end
api.dungeonRunReset = function() resets = resets + 1 end
api.lootNextWing = function() wings = wings + 1 end
api.openLootWindow = function() lootOpened = lootOpened + 1 end
api.dungeonBossesLayout = function() bossCalls = bossCalls + 1; return 60 end
api.dungeonBossesHide = function() hideCalls = hideCalls + 1 end
ns.onLogin[1]()

local ghost = frame("ghost")
local room = api.layoutDungeonCard(ghost, 0, 1)
check("inside a dungeon: the card takes room at the top (" .. tostring(room) .. ")", type(room) == "number" and room > 40)
check("our bosses laid out in the card", bossCalls > 0)
check("the header says Dungeon", hasText("Dungeon"))
check("no DungeonJournal needed (no adoption code left)", not io.open(dir .. "/Tracker/Dungeon.lua"):read("a")
	:find("ForeverDungeonJournalRunTracker", 1, true))
-- 3.3.4 (the Boss trail look): no banner; the number of players by a small figure, handed to DungeonBosses.lua
local deathsLeft = false
for _, f in ipairs(all) do
	local p = rawget(f, "points") and f.points[1]
	if p and p[1] == "RIGHT" and p[3] == "LEFT" and rawget(f, "text") == "0" then deathsLeft = true end
end
check("the players for the time line (4)", api.dungeonPlayersMark and api.dungeonPlayersMark.text.text == "4"
	and api.dungeonPlayersMark.text.shown)
-- 3.2.6 (user): the deaths on the time line (DungeonBosses.lua places them), with a tombstone, not the skull
local mark = api.dungeonDeathMark
check("3.2.6: with the bosses shown, the deaths are not on the name's line (they go on the time line)", not deathsLeft
	and mark and mark.text and mark.text.text == "0" and mark.icon ~= nil
	and io.open(dir .. "/Tracker/Dungeon.lua"):read("a"):find("skull:SetTexture(TOMBSTONE)", 1, true) ~= nil)
-- 3.2.6 (user: "Book/reset/eye move over to right"; "Get rid of the eye visibility button"): no eye; the book at the
-- right next to the banner, the reset button (in a run) between them
local book, reset, eye, nameHit
local function buttons()
	local out = {}
	for _, f in ipairs(all) do
		if rawget(f, "scripts") and f.scripts.OnClick and rawget(f, "w") == 20 and rawget(f, "h") == 20 and f.points[1] then
			out[#out + 1] = f
		end
	end
	return out
end
local src0 = io.open(dir .. "/Tracker/Dungeon.lua"):read("a")
for _, f in ipairs(buttons()) do
	local p = f.points[1]
	if p[1] == "RIGHT" and p[3] == "RIGHT" and p[4] > 0 then book = f end
end
check("no eye: the book at the right of the name's line", book ~= nil and book.shown and #buttons() == 1
	and not src0:find("body.eye", 1, true))
book.scripts.OnClick(book)
check("the book opens our loot window", lootOpened == 1)
-- 3.3.4: white line icons of our own (tests/make_trail.py), 64x64 32-bit
local okArt = true
for _, n in ipairs({ "Card", "Cover", "Ring", "Glow", "Check", "Book", "Reset", "Pause", "Play", "Goal", "Players" }) do
	local tga = io.open(dir .. "/Textures/Trail" .. n .. ".tga", "rb")
	local head18 = tga and tga:read(18)
	if tga then tga:close() end
	okArt = okArt and head18 and (head18:byte(13) == 64 or head18:byte(13) == 128) and head18:byte(17) == 32
end
check("the Boss trail art is there", okArt)
for _, f in ipairs(buttons()) do
	if f ~= book and f.shown then reset = f end
end
check("no run yet: no reset button", reset == nil)
run = { key = "deadmines", wall = 1000, start = 5 }
api.layoutDungeonCard(ghost, 0, 1)
for _, f in ipairs(buttons()) do
	if f ~= book then reset = f end
end
check("a run: the reset button at the right, the book left of it", reset and reset.shown and reset.points[1][3] == "RIGHT"
	and book.points[1][2] == reset)
reset.scripts.OnClick(reset)
check("the reset button starts a new run", resets == 1)
-- 3.2.6: a click on the card's background hides our bosses, time and gold (db.dungeonBossesHidden)
local before = api.layoutDungeonCard(ghost, 0, 1)
local bodyF
for _, f in ipairs(all) do
	local sc = rawget(f, "scripts")
	if sc and sc.OnMouseUp and not sc.OnClick and not bodyF then
		local col = ns.db.dungeonCollapsed
		sc.OnMouseUp(f, "LeftButton")
		if ns.db.dungeonBossesHidden == true then bodyF = f else ns.db.dungeonCollapsed = col end
	end
end
local hiddenRoom = api.layoutDungeonCard(ghost, 0, 1)
check("card clicked: the bosses hidden, the card smaller", bodyF ~= nil and ns.db.dungeonBossesHidden == true and hiddenRoom < before)
bodyF.scripts.OnMouseUp(bodyF, "RightButton")
check("a right click: nothing", ns.db.dungeonBossesHidden == true)
bodyF.scripts.OnMouseUp(bodyF, "LeftButton")
check("clicked again: shown again", ns.db.dungeonBossesHidden == nil and api.layoutDungeonCard(ghost, 0, 1) == before)
-- the name: its click shows the next wing
for _, f in ipairs(all) do
	if rawget(f, "scripts") and f.scripts.OnClick and f ~= book and f ~= reset and f ~= eye and f.scripts.OnEnter
		and rawget(f, "w") ~= 20 then nameHit = nameHit or f end
end
if nameHit then nameHit.scripts.OnClick(nameHit) end
check("a click on the name: the next wing", wings == 1)
run = nil
check("the card's name: the instance", hasText("The Deadmines"))
check("the group's size (4)", hasText("4"))
-- 3.2.6 (user: "Resize the dungeon name text to make it fit.")
local nameFs
for _, f in ipairs(all) do
	if rawget(f, "text") == "The Deadmines" and rawget(f, "font") then nameFs = f end
end
check("a name too long for its room: a smaller font (" .. tostring(nameFs and nameFs.font[2]) .. ")",
	nameFs and nameFs.font[2] < 15 and nameFs.font[2] >= 9)
-- deaths: the group's, each death counted once, from the twice-a-second check
local ticker
for _, f in ipairs(all) do if rawget(f, "scripts") and f.scripts.OnUpdate then ticker = ticker or f end end
local function tick() ticker.scripts.OnUpdate(ticker, 1) end
check("no deaths yet", api.dungeonDeaths() == 0)
tick()
dead.party1 = true
tick(); tick()
check("Ana died: 1, not counted again while dead", api.dungeonDeaths() == 1)
dead.party1 = nil; tick()
dead.party1 = true; dead.player = true; tick()
check("Ana again and the player: 3", api.dungeonDeaths() == 3)
check("kept in the saved settings (a /reload keeps it)", ns.db.dungeonDeaths and ns.db.dungeonDeaths.count == 3)
run = { key = "deadmines", wall = 2000 }
check("a new run: 0 again", api.dungeonDeaths() == 0)
-- 3.2.6 (user: "The death counter should show who died and when")
local clock = 2075
env.time = function() return clock end
env.UnitClass = function(u) if u == "party1" then return "Mage", "MAGE" end return "Warrior", "WARRIOR" end
env.RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 } }
dead.party1, dead.player = nil, nil; tick()
dead.party1 = true; tick()
clock = 2000 + 3725; dead.player = true; tick()
local dl = api.dungeonDeathList()
check("each death kept: who, class and when", #dl == 2 and dl[1].n == units.party1 and dl[1].c == "MAGE" and dl[1].t == 2075
	and dl[2].n == units.player)
local tipL, tipR, tipCol = {}, {}, nil
local gt = env.GameTooltip
gt.SetOwner = function() end
gt.SetText = function(_, t) tipL = { t }; tipR = {} end
gt.AddLine = function(_, t) tipL[#tipL + 1] = t end
gt.AddDoubleLine = function(_, a, b, r) tipL[#tipL + 1] = a; tipR[#tipL] = b; if a == units.party1 then tipCol = r end end
local hit = api.dungeonDeathMark.hit
hit.scripts.OnEnter(hit)
check("the deaths' hover: the count, each name and its time into the run", tipL[1] == "Deaths in the group this run: 2"
	and tipL[2] == units.party1 and tipR[2] == "1:15" and tipL[3] == units.player and tipR[3] == "1:02:05")
check("the name in its class colour", tipCol == 0.25)
run = { key = "deadmines", wall = 9000 }
hit.scripts.OnEnter(hit)
check("a new run: nobody yet", #api.dungeonDeathList() == 0 and table.concat(tipL, "\n"):find("Nobody has died yet", 1, true) ~= nil)
dead.party1, dead.player, env.time, env.UnitClass, env.RAID_CLASS_COLORS = nil, nil, nil, nil, nil
run = nil
-- a raid
kind = "raid"
api.layoutDungeonCard(ghost, 0, 1)
check("in a raid the header says Raid", hasText("Raid"))
-- collapsed: only the header, the window given back
ns.db.dungeonCollapsed = true
local small = api.layoutDungeonCard(ghost, 0, 1)
check("collapsed: only the header's room (" .. tostring(small) .. ")", small < room and small > 0)
check("collapsed: our bosses hidden (their click buttons too)", hideCalls > 0)
ns.db.dungeonCollapsed = nil
-- R106-116: the header and its line hidden: its room kept (the tracker does not move), never collapsed
local full = api.layoutDungeonCard(ghost, 0, 1)
local function headerFrame()
	for _, f in ipairs(all) do if type(f.Text) == "table" and f.Text.text == "Raid" then return f end end
end
ns.db.dungeonHeader = false
local noHead = api.layoutDungeonCard(ghost, 0, 1)
check("no header: the same room, nothing moves (" .. tostring(noHead) .. " = " .. tostring(full) .. ")", noHead == full)
check("no header: the header hidden", headerFrame() and headerFrame().shown == false)
ns.db.dungeonCollapsed = true
check("no header: collapse ignored (its button is in the header)", api.layoutDungeonCard(ghost, 0, 1) == noHead)
ns.db.dungeonCollapsed, ns.db.dungeonHeader = nil, nil
api.layoutDungeonCard(ghost, 0, 1)
check("header back on: shown", headerFrame().shown == true)
-- outside: no card, the window back
api.layoutDungeonCard(ghost, 0, 1)
inside = false
local outRoom = api.layoutDungeonCard(ghost, 0, 1)
check("outside an instance: no room", api.layoutDungeonCard(ghost, 0, 1) == 0)
inside = true
api.setDungeonCard(false)
check("switched off: no room", api.layoutDungeonCard(ghost, 0, 1) == 0)
api.setDungeonCard(true)
local core = io.open(dir .. "/Tracker/Core.lua"):read("a")
local own = io.open(dir .. "/Tracker/Own/Frame.lua"):read("a")
check("our tracker: the card first in the top strip, then the reputation",
	own:find('{ "layoutDungeonCard", "layoutGoldCard", "layoutTrackedReputation", "layoutReminders" }', 1, true) ~= nil)
check("on by default", core:find("dungeonCard = true", 1, true) ~= nil)
check("in the toc", io.open(dir .. "/ForeverTrackerPlus.toc"):read("a"):find("Tracker/Dungeon.lua", 1, true) ~= nil)
check("its option", io.open(dir .. "/Tracker/Config.lua"):read("a"):find('"Dungeon card at the top"', 1, true) ~= nil)
-- 3.2.6 (user): right-click the card: a menu (change run type, 2d or 3d, card settings,
-- hide card, in that order)
local menuItems, said, resetsDone, cfgPage, copied = nil, {}, 0, nil, nil
api.contextMenu = function(owner, build)
	menuItems = {}
	local root = {}
	function root:CreateTitle(t) menuItems[#menuItems + 1] = { kind = "title", text = t } end
	function root:CreateButton(t, fn) menuItems[#menuItems + 1] = { kind = "button", text = t, fn = fn } end
	function root:CreateDivider() menuItems[#menuItems + 1] = { kind = "divider" } end
	build(owner, root)
end
local function labels() local o = {} for _, m in ipairs(menuItems) do if m.kind == "button" then o[#o + 1] = m.text elseif m.kind == "divider" then o[#o + 1] = "---" end end return table.concat(o, " | ") end
local function click(text) for _, m in ipairs(menuItems) do if m.text == text then m.fn() return true end end return false end
env.DEFAULT_CHAT_FRAME = { AddMessage = function(_, t) said[#said + 1] = t end }
api.openConfigTab = function(k) cfgPage = k end
api.showCopyURL = function(u) copied = u end
api.dungeonRunKind = function() return "dm" end
local asked = 0
api.dungeonAskRun = function() asked = asked + 1 end
api.lootHere = function() return "deadmines", { name = "The Deadmines", area = 1581, bosses = {} }, { "deadmines" } end
api.layoutDungeonCard(ghost, 0, 1)
bodyF.scripts.OnMouseUp(bodyF, "RightButton")
check("right-click: the menu in the asked order", menuItems and menuItems[1].text == "The Deadmines"
	and labels() == "Change run type | 2D boss portraits | Original card look | Card settings | |cff33ff99Wowhead URL|r | --- | Hide card")
check("a right-click does not hide the bosses", ns.db.dungeonBossesHidden == nil)
-- (user: "in the rightclick tooltip add an option to change the theme of the cards back to the original artstyle we had.")
do
	local oldLayout, laid = api.applyLayout, 0
	api.applyLayout = function() laid = laid + 1; api.layoutDungeonCard(ghost, 0, 1) end
	local function art(name)
		local n = 0
		for _, f in ipairs(all) do if rawget(f, "ftpArt") and f.ftpArt:find(name, 1, true) and f.shown then n = n + 1 end end
		return n
	end
	api.layoutDungeonCard(ghost, 0, 1)
	check("look: the new art, no banner", art("TrailCard") == 9 and art("DelveCard") == 0 and art("DelveBanner") == 0)
	click("Original card look")
	check("look: the original one at once", api.cardClassic() and laid == 1 and art("DelveCard") == 9 and art("TrailCard") == 0
		and art("DelveBanner") == 1 and not api.dungeonPlayersMark.text.shown and not api.dungeonPlayersMark.icon.shown)
	check("look: its book and reset button", art("Textures\\Book") == 1 and art("TrailBook") == 0)
	bodyF.scripts.OnMouseUp(bodyF, "RightButton")
	check("look: the menu offers the new one", labels():find("New card look", 1, true) ~= nil and not labels():find("Original", 1, true))
	click("New card look")
	check("look: and back", not api.cardClassic() and ns.db.cardTheme == nil and art("TrailCard") == 9 and art("DelveBanner") == 0
		and art("TrailBook") == 1 and api.dungeonPlayersMark.text.shown)
	for _, n in ipairs({ "DelveCard", "DelveBanner" }) do
		local tga = io.open(dir .. "/Textures/" .. n .. ".tga", "rb")
		check("look: " .. n .. " is there", tga ~= nil)
		if tga then tga:close() end
	end
	api.applyLayout = oldLayout
	bodyF.scripts.OnMouseUp(bodyF, "RightButton")
end
click("Change run type")
check("Change run type: the run question", asked == 1)
api.dungeonRunKind = function() return nil end
bodyF.scripts.OnMouseUp(bodyF, "RightButton")
check("no run types here: no Change run type", not labels():find("Change run type", 1, true))
inside = true
api.layoutDungeonCard(ghost, 0, 1)
bodyF.scripts.OnMouseUp(bodyF, "RightButton")
click("2D boss portraits")
check("2D boss portraits: switched on", ns.db.bossPortrait2D == true)
bodyF.scripts.OnMouseUp(bodyF, "RightButton")
check("then it offers 3D", labels():find("3D boss portraits", 1, true) ~= nil)
click("3D boss portraits")
click("Card settings")
check("Card settings: the Dungeons page", cfgPage == "dungeonextras" and ns.db.bossPortrait2D == nil)
bodyF.scripts.OnMouseUp(bodyF, "RightButton")
click("|cff33ff99Wowhead URL|r")
check("Wowhead URL: the dungeon's Forever page", copied == "https://www.wowhead.com/forever/zone=1581")
bodyF.scripts.OnMouseUp(bodyF, "RightButton")
click("Hide card")
check("Hide card: no room in this instance", api.layoutDungeonCard(ghost, 0, 1) == 0)
inside = false
api.layoutDungeonCard(ghost, 0, 1)
inside = true
check("back again after leaving: the card shows", api.layoutDungeonCard(ghost, 0, 1) > 0)
-- 3.2.6: the run question on the card
local h0 = api.layoutDungeonCard(ghost, 0, 1)
local picked
local function q(n)
	local c = {}
	for i = 1, n do c[i] = { "A" .. i, "a" .. i } end
	return { text = "Which run are you doing?", choices = c, pick = function(v) picked = v end }
end
check("the run question goes on the card", api.dungeonCardAsk(q(3)) == true and api.dungeonCardAskShown() ~= nil)
local h3 = api.layoutDungeonCard(ghost, 0, 1)
check("the card grows for the question", h3 > h0)
api.dungeonCardAskPick("a2")
check("an answer: picked, and the question goes", picked == "a2" and api.dungeonCardAskShown() == nil
	and api.layoutDungeonCard(ghost, 0, 1) == h0)
api.dungeonCardAsk(q(5))
check("5 answers: two rows (taller than 3)", api.layoutDungeonCard(ghost, 0, 1) > h3)
inside = false
api.layoutDungeonCard(ghost, 0, 1)
check("leaving the instance: the question goes", api.dungeonCardAskShown() == nil)
check("outside: not on the card (its own window)", api.dungeonCardAsk(q(3)) == false)
inside = true
check("DungeonPlus asks on the card first", io.open(dir .. "/Tracker/DungeonPlus.lua"):read("a")
	:find("api.dungeonCardAsk({", 1, true) ~= nil)
-- 3.2.10: the solo gold question and the gold rows (GoldFarm.lua, stubbed)
do
	local ask, on, goldTop = true, false, nil
	api.goldDungeonQuestion = function()
		return ask and { gold = true, text = "Solo gold farm?", choices = { { "Yes", true }, { "No", false } },
			pick = function(a) ask, on = false, a end } or nil
	end
	api.goldDungeonOn = function() return on end
	api.goldDungeonSet = function(v) on = v end
	api.dungeonGoldLayout = function(_, top) goldTop = top; return on and 50 or 0 end
	api.dungeonGoldHide = function() end
	kind = "party"
	local plain = h0
	local hq = api.layoutDungeonCard(ghost, 0, 1)
	check("gold: the question on the card", hq > plain and api.dungeonCardAskShown().gold == true)
	api.dungeonCardAsk(q(3))
	check("gold: the run question goes first", api.dungeonCardAskShown().gold == nil)
	api.dungeonCardAskPick("a1")
	api.layoutDungeonCard(ghost, 0, 1)
	check("gold: then the gold question", api.dungeonCardAskShown().gold == true)
	ns.db.dungeonBossesHidden = true
	api.layoutDungeonCard(ghost, 0, 1)
	check("gold: details hidden: no question", api.dungeonCardAskShown() == nil)
	ns.db.dungeonBossesHidden = nil
	api.layoutDungeonCard(ghost, 0, 1)
	api.dungeonCardAskPick(true)
	check("gold: Yes: the rows at the bottom, the card taller", api.layoutDungeonCard(ghost, 0, 1) == plain + 56 and goldTop > 60
		and api.dungeonCardAskShown() == nil)
	-- the gold part slides open: the card's art grows, the tracker's room stays
	local rows, place = frame("rows"), nil
	api.dungeonGoldFrame = function() return rows end
	api.animGoldOpen = function(fn) place = fn end
	api.dungeonGoldOpen()
	local fullH = bodyF.h
	place(0.5)
	check("gold: half open: the card and rows half way", bodyF.h == fullH - 28 and rows.h == 25 and rows.alpha == 0.5)
	local room = api.layoutDungeonCard(ghost, 0, 1)
	check("gold: laid out meanwhile: goes on, same room", bodyF.h == fullH - 28 and room == plain + 56)
	place(1)
	check("gold: open", bodyF.h == fullH and rows.h == 50 and rows.alpha == 1)
	bodyF.scripts.OnMouseUp(bodyF, "RightButton")
	check("gold: the menu can hide it", click("Hide gold per hour") and not on and api.layoutDungeonCard(ghost, 0, 1) == plain)
	ns.db.dungeonBossesHidden = true
	bodyF.scripts.OnMouseUp(bodyF, "RightButton")
	check("gold: and show it, the card stays folded", click("Show gold per hour") and on and ns.db.dungeonBossesHidden == true)
	-- 3.3.16 (user: "make it so the dungeon card is collapsable but the GPH tracker stays open")
	on = false
	local bare = api.layoutDungeonCard(ghost, 0, 1)
	on = true
	check("gold: the details hidden, the gold rows stay", api.layoutDungeonCard(ghost, 0, 1) == bare + 56 and bare < plain)
	ns.db.dungeonBossesHidden = nil
	ns.db.dungeonCollapsed = true
	on = false
	local head = api.layoutDungeonCard(ghost, 0, 1)
	check("gold off, collapsed: only the header", bodyF.shown == false)
	on, hideCalls = true, 0
	local withGold = api.layoutDungeonCard(ghost, 0, 1)
	check("gold on, collapsed: the name and the gold rows, no bosses", bodyF.shown == true and withGold > head + 50 and withGold < plain + 56
		and hideCalls > 0 and goldTop < 60)
	ask = true
	api.layoutDungeonCard(ghost, 0, 1)
	check("collapsed: no question", api.dungeonCardAskShown() == nil)
	ask = false
	bodyF.scripts.OnMouseUp(bodyF, "LeftButton")
	check("collapsed: one click on the card unfolds it", ns.db.dungeonCollapsed == nil and ns.db.dungeonBossesHidden == nil)
	check("unfolded: all back", api.layoutDungeonCard(ghost, 0, 1) == plain + 56)
	-- 3.3.16 (user: "Add the slide")
	local step, done, laid, alpha = nil, nil, 0, nil
	local oldApply, oldA = api.applyLayout, api.dungeonBossesAlpha
	api.applyLayout = function() laid = laid + 1 end
	api.dungeonBossesAlpha = function(a) alpha = a end
	api.animCardFold = function(p, d) step, done = p, d; p(0); return true end
	local big = bodyF.h
	bodyF.scripts.OnMouseUp(bodyF, "LeftButton")
	local r = api.layoutDungeonCard(ghost, 0, 1)
	check("slide: folding starts at the old height, the tracker keeps its room", step and bodyF.h == big and r == plain + 56)
	step(0.5)
	local mid = bodyF.h
	check("slide: half way, the gold rows at the bottom edge", mid < big and rows.points[1][5] == -(mid - 56))
	check("slide: laid out meanwhile: goes on", api.layoutDungeonCard(ghost, 0, 1) == plain + 56 and bodyF.h == mid)
	laid = 0
	step(1); done()
	check("slide: done: small, one more layout gives the room back", bodyF.h < mid and laid == 1 and api.layoutDungeonCard(ghost, 0, 1) == bare + 56)
	local little = bodyF.h
	bodyF.scripts.OnMouseUp(bodyF, "LeftButton")
	laid = 0
	check("slide: unfolding: the room at once, the card still small, the bosses not there yet",
		api.layoutDungeonCard(ghost, 0, 1) == plain + 56 and bodyF.h == little and alpha == 0)
	step(1); done()
	check("slide: unfolded", bodyF.h == big and alpha == 1 and laid == 0)
	api.animCardFold = function() return false end
	bodyF.scripts.OnMouseUp(bodyF, "LeftButton")
	check("slide switched off: folded at once", api.layoutDungeonCard(ghost, 0, 1) == bare + 56 and bodyF.h == little and alpha == 1)
	bodyF.scripts.OnMouseUp(bodyF, "LeftButton")
	api.layoutDungeonCard(ghost, 0, 1)
	api.animCardFold, api.applyLayout, api.dungeonBossesAlpha = nil, oldApply, oldA
end
-- 3.3.4 (user report: 79x "Font not set"): the card folded from the start (a /reload in a dungeon). As in the game, a
-- text without a font stops with an error; the twice-a-second check must not write one
do
	local plainFrame = frame
	frame = function(name)
		local f = plainFrame(name)
		if name == "text" then
			f.SetText = function(self, t)
				if not rawget(self, "font") then error("FontString:SetText(): Font not set", 2) end
				self.text = t
			end
		end
		return f
	end
	inside, kind = true, "party"
	local ns2 = { api = { instanceCapText = function() return "1/5" end }, onLogin = {}, db = { dungeonCollapsed = true },
		lootData = { instances = {} } }
	local from = #all
	assert(loadfile(dir .. "/Tracker/Dungeon.lua", "t", env))("ForeverTrackerPlus", { tracker = ns2 })
	ns2.onLogin[1]()
	local okL, errL = pcall(ns2.api.layoutDungeonCard, ghost, 0, 1)
	check("folded from the start: laid out" .. (okL and "" or ": " .. tostring(errL)), okL)
	local okT, errT, ticks = true, nil, 0
	for i = from + 1, #all do
		local sc = rawget(all[i], "scripts")
		if sc and sc.OnUpdate then
			for _ = 1, 130 do
				ticks = ticks + 1
				local o, e = pcall(sc.OnUpdate, all[i], 0.5)
				if not o then okT, errT = false, e end
			end
		end
	end
	check("folded from the start: a minute without an error" .. (okT and "" or ": " .. tostring(errT)), okT and ticks > 0)
	ns2.db.dungeonCollapsed = nil
	local okO, roomO = pcall(ns2.api.layoutDungeonCard, ghost, 0, 1)
	check("and it opens", okO and type(roomO) == "number" and roomO > 40)
	-- (user report: "now card wont show; no errors tho"): /ftp debug says why the card does not show
	local function report()
		local out = {}
		ns2.api.dungeonCardReport(function(t) out[#out + 1] = t end)
		return table.concat(out, "\n")
	end
	local slot = plainFrame("slot")
	slot.IsVisible = function() return true end
	ns2.api.ownCardHost = function() return slot end
	ns2.db.dungeonCollapsed = true
	check("report: folded", report():find("folded: click the Dungeon header", 1, true) ~= nil)
	ns2.db.dungeonCollapsed = nil
	ns2.db.dungeonCard = false
	check("report: switched off", report():find("switched off", 1, true) ~= nil)
	ns2.db.dungeonCard = nil
	inside = false
	check("report: outside", report():find("not in a dungeon", 1, true) ~= nil)
	inside = true
	local said = {}
	env.DEFAULT_CHAT_FRAME = { AddMessage = function(_, t) said[#said + 1] = t end }
	ns2.api.dungeonCardError("boom", "be drawn"); ns2.api.dungeonCardError("boom", "be drawn")
	check("an error is said once in the chat, and is in the report", #said == 1
		and said[1]:find("could not be drawn: boom", 1, true) ~= nil and report():find("last error: boom", 1, true) ~= nil)
	frame = plainFrame
end
print(pass and "PASS" or "FAILED")
