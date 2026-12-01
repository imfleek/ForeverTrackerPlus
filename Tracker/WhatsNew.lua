-- 3.2 What's new (user: "a changelog window after an update, in the CurseForge styling, with Ok and Do not show
-- me changes in future"). After an update (the toc's Version is not db.whatsNewSeen) a window lists this version's
-- changes: headings with an icon (the game's fonts have no emoji, so icons stand in for CurseForge's emoji) and
-- bullets. Not on a fresh install (no db.setupDone yet: the setup shows everything). It waits for the setup window.
--   Ok                          : seen; it opens again on the next update
--   Do not show me changes ...  : db.whatsNewOff (also Settings > Basics), seen
-- /qt news opens it by hand. db.whatsNewSeen and db.whatsNewOff are not in profiles.
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api
local db
ns.onLogin[#ns.onLogin + 1] = function() db = ns.db end

local ICON = "Interface\\Icons\\"
-- a version's notes: { "h", icon, heading } a heading, { "b", text } a bullet, { "p", text } a line of text
local NOTES = {
	["3.2.6"] = {
		{ "p", "A small update with fixes." },
	},
	["3.2.5"] = {
		{ "p", "New in 3.2.5 and 3.2.4: a new flight timer bar, a new corpse run window and quest log tabs you can move." },
		{ "h", ICON .. "INV_Misc_Book_11", "Quest log tabs" },
		{ "b", "A Quests tab above the Database tab on the quest log, also when no other Forever addon is loaded. Click it to go back to your quests." },
		{ "b", "Drag the Quests and Database tabs up or down. Right-click a tab to put them back." },
		{ "h", ICON .. "INV_Misc_PocketWatch_01", "Flight timer bar (3.2.4)" },
		{ "b", "A new look: the route, the time left in large numbers, and a gold bar that fills as you fly. Under it: the time flown and when you land." },
		{ "b", "Drag it where you want it. It comes back after a reload in the air." },
		{ "h", ICON .. "Spell_Holy_Resurrection", "Corpse run window (3.2.4)" },
		{ "b", "A new look: the arrow in a round dial, large yards, and a gold bar while you wait to come back." },
		{ "b", "No corpse window and no waypoints in battlegrounds and arenas." },
		{ "h", ICON .. "INV_Misc_Key_03", "Secrets (3.2.4)" },
		{ "b", "Chicken Egg and Excitable Slime count as found when you own the pet. Dawn Waker and CLUCK! tips fixed. The level 50 library quest needs 35 books." },
	},
	["3.2.4"] = {
		{ "p", "A small update: a new flight timer bar and corpse run window." },
		{ "h", ICON .. "INV_Misc_PocketWatch_01", "Flight timer bar" },
		{ "b", "A new look: the route, the time left in large numbers, and a gold bar that fills as you fly. Under it: the time flown and when you land." },
		{ "b", "Drag it where you want it. It comes back after a reload in the air." },
		{ "h", ICON .. "Spell_Holy_Resurrection", "Corpse run window" },
		{ "b", "A new look: the arrow in a round dial, large yards, and a gold bar while you wait to come back." },
		{ "b", "No corpse window and no waypoints in battlegrounds and arenas." },
		{ "h", ICON .. "INV_Misc_Key_03", "Secrets" },
		{ "b", "Chicken Egg and Excitable Slime count as found when you own the pet. Dawn Waker and CLUCK! tips fixed. The level 50 library quest needs 35 books." },
	},
	["3.2.3"] = {
		{ "p", "A small update: a Database tab on the world map's quest log." },
		{ "h", ICON .. "INV_Misc_Book_11", "Database tab" },
		{ "b", "A Database tab right of the quest log. Click it to search every unit, object, item and quest; click a match to show it on the map. It replaces the search bar on the map, which could hide under a dungeon map." },
		{ "b", "A gold light runs down the Database and Quests tabs when you pick them (GENERAL > Animations)." },
	},
	["3.2.2"] = {
		{ "p", "A small update with fixes." },
		{ "b", "Waypoint to rares: a silver star arrow points to a rare on your map. Close up, a silver star marker sits on the rare. Your quest waypoint stays." },
		{ "b", "Right-click menus on the tracker now always open. They use our own menu, not Blizzard's (it could fail on WoW Forever)." },
		{ "b", "Known spawn spots for 412 rares. Pins on the minimap for tracked things and your rare." },
		{ "b", "Tracked recipes show their colour for your skill. Tracked Legacy steps in your zone come first; click one for a waypoint." },
		{ "b", "Secrets keep done steps, and count your bank. Map pins are safe with a gamepad. Better bug reports (/ftp capture, /ftp perf)." },
	},
	["3.2.1"] = {
		{ "p", "A big update: a database, a search bar on the world map and better map pins." },
		{ "h", ICON .. "INV_Letter_15", "Newer version notice" },
		{ "b", "One chat line tells you when someone in your group or guild has a newer ForeverTrackerPlus." },
		{ "h", ICON .. "INV_Misc_Book_11", "Database" },
		{ "b", "/ftp db (or /db, /db Blood of, or the search bar on the world map): search every unit, object, item and quest (from Questie). Click one to see it on the world map. Many can be on the map at once; shift-click a pin to take it off." },
		{ "h", ICON .. "Ability_Warrior_Rampage", "Dungeon quest warnings" },
		{ "b", "The dungeon card shows DungeonJournal's warnings for your quests there. Hover the line to read them." },
		{ "h", ICON .. "Ability_Rogue_Feint", "Smooth combat fade" },
		{ "b", "With \"In combat\" set to fade or hide, the tracker fades over half a second." },
		{ "h", ICON .. "INV_Misc_Map_01", "World map path" },
		{ "b", "Where you went is now a trail of round gold beads, joined by a thin thread. The newest glows." },
		{ "h", ICON .. "INV_Misc_Book_09", "Secrets" },
		{ "b", "New for the Horde: Excitable Slime and Bloody Map. Better tips for the Torch, Dawn Waker, Scarlet Banner, Alcaz and the sleeping bag." },
		{ "h", ICON .. "Spell_Holy_Resurrection", "New animations" },
		{ "b", "With \"Hide done objectives\" on, a finished objective is struck out before it goes." },
		{ "b", "A gold light runs along the reputation bar when your standing goes up." },
		{ "h", ICON .. "Spell_Arcane_PortalDalaran", "LayerSwap" },
		{ "b", "Right-click the LayerSwap text on the Quests header to open LayerSwap's window." },
		{ "h", ICON .. "INV_Misc_Map_01", "Fixed" },
		{ "b", "The world marker no longer sticks at the top of the screen for a quest in a dungeon you are not in." },
		{ "b", "LayerSwap's mini bar stays invisible when the LayerSwap button shows its text." },
	},
	["3.2"] = {
		{ "p", "Thanks for updating! Here is what changed." },
		{ "h", ICON .. "INV_Misc_Map_01", "Our own tracker" },
		{ "b", "A new tracker in its own frame, now the only one. Blizzard's tracker is hidden, so no more \"secret auras\" errors in instances." },
		{ "b", "Battleground timers, Professions, Legacy Challenges (with icons) and the reputation bar in it." },
		{ "h", ICON .. "INV_Misc_Bag_10", "Big quest item button" },
		{ "b", "Near the place your closest tracked quest's item is used, a big button with it shows at the bottom middle. Ctrl+right-drag moves it (Helpers > On screen)." },
		{ "h", ICON .. "Spell_Holy_Resurrection", "Animations and helpers" },
		{ "b", "Flashes, slides, glows and a level-up banner. Each one has a switch on GENERAL > Animations." },
		{ "b", "Corpse run helper, a run summary for dungeons, a dead-end alert and a bug report button." },
		{ "b", "A LayerSwap button on the Quests header (with LayerSwap installed)." },
		{ "b", "One switch for all sounds (Basics > Main), and less lag." },
		{ "h", ICON .. "INV_Misc_Spyglass_02", "Distance on your 3 closest quests" },
		{ "b", "Only the 3 quests closest to you show the yards and the arrow (Quest titles > Distance)." },
		{ "b", "Optional: how long it takes to get there." },
		{ "h", ICON .. "INV_Misc_Book_11", "Reminders" },
		{ "b", "New trainer spells and unspent talent points, at the top of the tracker." },
		{ "b", "An alert when you loot an item that starts a quest." },
		{ "h", ICON .. "INV_Misc_Gift_01", "Better rewards" },
		{ "b", "A green arrow on upgrades, a disenchant icon, and an optional auto pick." },
		{ "h", ICON .. "INV_Misc_Key_03", "Dungeon card" },
		{ "b", "Boss splits, your party's quests, a share button and the next boss's abilities." },
		{ "h", ICON .. "INV_Scroll_03", "New guide pages" },
		{ "b", "Attunements, class quests and profession quests." },
		{ "b", "Legacy Challenges: search, progress, category and sort filters. \"Only challenges this character can do\" now hides other classes' challenges. Blizzard's Legacy Challenges window has a Track box on each open challenge." },
		{ "b", "Secrets: each one folds, with a line between them, and a switch for the other faction's secrets. The Cozy Sleeping Bag has its steps too." },
		{ "b", "Library books: every book with its place and a hint, the librarian and your next reward, and the level 60 books. No Questie needed." },
		{ "h", ICON .. "INV_Misc_PocketWatch_01", "Run analysis" },
		{ "b", "Time in dungeons, raids and battlegrounds." },
		{ "b", "\"Where the time went\" in groups (Fighting, Travel, NPCs and windows, Doing things, Downtime). Change the order with \"Change the order\"." },
		{ "b", "Camp and rest time, and a session summary at login." },
		{ "b", "Copy for Discord has your character's surname." },
		{ "h", ICON .. "Ability_DualWield", "Also new" },
		{ "b", "Fade or hide the tracker in combat or in a raid, hide done objectives, more sorting, kill counts in tooltips and your path on the map." },
		{ "b", "Hover a setting in /ftp: a tooltip with what it does." },
		{ "b", "RestedXP's NPC automation while it is hidden now only covers what we do not do ourselves." },
	},
}

local function version()
	local fn = C_AddOns and C_AddOns.GetAddOnMetadata or rawget(_G, "GetAddOnMetadata")
	local ok, v = pcall(fn, ADDON, "Version")
	return ok and type(v) == "string" and v or nil
end
-- the notes for v: its own, else the ones for its major.minor ("3.2.1" -> "3.2")
local function notesFor(v)
	if not v then return nil end
	return NOTES[v] or NOTES[v:match("^(%d+%.%d+)")]
end
api.whatsNewNotes = notesFor -- (tests)

local frame
local function build()
	local kit = api.themeKit
	if not kit then return nil end
	local C = kit.C
	local f = CreateFrame("Frame", "ForeverTrackerPlusWhatsNew", UIParent)
	f:SetSize(520, 460)
	f:SetPoint("CENTER", 0, 40)
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:EnableMouse(true)
	f:SetMovable(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	if type(UISpecialFrames) == "table" then tinsert(UISpecialFrames, "ForeverTrackerPlusWhatsNew") end
	kit.solid(f, "BACKGROUND", C.window, 0.98):SetAllPoints()
	kit.border(f, C.edge, 2, "BORDER")
	local bar = CreateFrame("Frame", nil, f)
	bar:SetPoint("TOPLEFT", 2, -2)
	bar:SetPoint("TOPRIGHT", -2, -2)
	bar:SetHeight(32)
	local barBg = bar:CreateTexture(nil, "BACKGROUND")
	barBg:SetAllPoints()
	kit.gradient(barBg, C.titleTop, C.titleBottom)
	f.title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	local font = GameFontNormal and GameFontNormal:GetFont() or STANDARD_TEXT_FONT
	if font then f.title:SetFont(font, 16, "") end
	f.title:SetPoint("CENTER")
	local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -3, -4)

	-- the notes scroll (mouse wheel), between the title bar and the buttons
	local scroll = CreateFrame("ScrollFrame", nil, f)
	scroll:SetPoint("TOPLEFT", 22, -46)
	scroll:SetPoint("BOTTOMRIGHT", -22, 58)
	local child = CreateFrame("Frame", nil, scroll)
	child:SetSize(476, 10)
	scroll:SetScrollChild(child)
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(self, delta)
		local max = self:GetVerticalScrollRange() or 0
		self:SetVerticalScroll(math.min(math.max((self:GetVerticalScroll() or 0) - delta * 40, 0), max))
	end)
	f.scroll, f.child, f.parts = scroll, child, {}

	f.ok = kit.makeButton(f, "Ok", 110, function()
		if db then db.whatsNewSeen = version() end
		f:Hide()
	end)
	f.ok:SetPoint("BOTTOMRIGHT", -20, 16)
	f.never = kit.makeButton(f, "Do not show me changes in future", 260, function()
		if db then db.whatsNewOff = true; db.whatsNewSeen = version() end
		if api.refreshConfig then pcall(api.refreshConfig) end
		f:Hide()
	end)
	f.never:SetPoint("BOTTOMLEFT", 20, 16)
	-- closed with the X or Escape: seen, as Ok
	f:SetScript("OnHide", function() if db then db.whatsNewSeen = version() end end)

	function f.fill(v, notes)
		f.title:SetText("|cffffd100Forever|r|cfff0cf86TrackerPlus|r  |cffb0a99cWhat's new in " .. tostring(v or "") .. "|r")
		for _, p in ipairs(f.parts) do p:Hide() end
		local used, y, width = 0, 0, 476
		local function part(kind)
			used = used + 1
			local p = f.parts[used]
			if not p then
				p = CreateFrame("Frame", nil, child)
				p.icon = p:CreateTexture(nil, "ARTWORK")
				p.text = kit.text(p, "GameFontHighlight", 1.1, C.label)
				p.text:SetJustifyH("LEFT")
				p.text:SetJustifyV("TOP")
				p.text:SetWordWrap(true)
				f.parts[used] = p
			end
			p:Show()
			return p
		end
		for _, n in ipairs(notes or {}) do
			local p = part(n[1])
			p.icon:Hide()
			p.text:ClearAllPoints()
			if n[1] == "h" then
				y = y + (y > 0 and 14 or 0)
				p.icon:SetTexture(n[2])
				p.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
				p.icon:SetSize(22, 22)
				p.icon:ClearAllPoints()
				p.icon:SetPoint("TOPLEFT", 0, 0)
				p.icon:Show()
				p.text:SetPoint("TOPLEFT", 30, -3)
				p.text:SetWidth(width - 30)
				p.text:SetText("|cffffd100" .. n[3] .. "|r")
			elseif n[1] == "b" then
				p.text:SetPoint("TOPLEFT", 14, 0)
				p.text:SetWidth(width - 14)
				p.text:SetText("|cffffd100\226\128\162|r  " .. n[2])
			else
				p.text:SetPoint("TOPLEFT", 0, 0)
				p.text:SetWidth(width)
				p.text:SetText(n[2])
			end
			p.text:SetHeight(0)
			local h = math.max(n[1] == "h" and 24 or 0, math.ceil(tonumber(p.text:GetStringHeight()) or 14) + (n[1] == "h" and 3 or 0))
			p:ClearAllPoints()
			p:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y)
			p:SetSize(width, h)
			y = y + h + 6
		end
		child:SetHeight(math.max(y, 10))
		scroll:SetVerticalScroll(0)
	end
	f:Hide()
	frame = f
	return f
end

-- force: /qt news (shows even when turned off or seen)
function api.showWhatsNew(force)
	local v = version()
	local notes = notesFor(v)
	if not notes then
		if force then DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99ForeverTrackerPlus|r no notes for this version.") end
		return
	end
	if InCombatLockdown and InCombatLockdown() then
		local wait = CreateFrame("Frame")
		wait:RegisterEvent("PLAYER_REGEN_ENABLED")
		wait:SetScript("OnEvent", ftpTimed("Tracker/WhatsNew", function(self) self:UnregisterAllEvents(); api.showWhatsNew(force) end))
		return
	end
	if not frame and not build() then return end
	frame.fill(v, notes)
	frame:Show()
	if db then db.whatsNewRead = v end -- 3.2: read (the settings' What's new button stops glowing)
	if api.refreshConfig then pcall(api.refreshConfig) end
end

-- after an update: once, not on a fresh install, not while the setup window is open
function api.whatsNewDue()
	if not db then return false end
	local v = version()
	if not v then return false end
	if db.whatsNewSeen == nil and not db.setupDone then
		db.whatsNewSeen = v -- a fresh install: the setup shows everything
		db.whatsNewRead = v
		return false
	end
	if db.whatsNewSeen == v then return false end
	if db.whatsNewOff then db.whatsNewSeen = v return false end
	return notesFor(v) ~= nil
end
-- 3.2 (user): this version's notes not opened yet (the What's new button glows; Animations.lua animNewsGlow)
function api.whatsNewUnread()
	if not db then return false end
	local v = version()
	return v ~= nil and db.whatsNewRead ~= v and notesFor(v) ~= nil
end
local function showWhenFree()
	if not api.whatsNewDue() then return end
	local setup = rawget(_G, "ForeverTrackerPlusSetup")
	if setup and setup:IsShown() then
		if not setup.qtWhatsNewHooked then
			setup.qtWhatsNewHooked = true
			setup:HookScript("OnHide", function() C_Timer.After(0.5, showWhenFree) end)
		end
		return
	end
	api.showWhatsNew(false)
end
ns.onLogin[#ns.onLogin + 1] = function()
	-- the setup opens 4 s after login; this a little later, so it can wait for it
	C_Timer.After(6, showWhenFree)
end

if api.addSlash then api.addSlash("news", "what is new in this version", function() api.showWhatsNew(true) end) end
