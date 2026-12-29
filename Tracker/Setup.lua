-- 3.0 First-time setup: a short walk through every feature, each with an on/off switch, in the settings window's
-- look (api.themeKit). 3.3.4 (user picked the concept art): the steps are stops on a trail, and every step has a drawn
-- sample; a switch's number is also in the sample, and turned off its part leaves the sample. It opens by itself once per account for 3.0 (db.setupDone holds the version it was finished
-- or skipped on), a few seconds after login and out of combat; /qt setup and Settings > Basics open it again.
-- The switches read and change the very settings the settings window shows, so the setup starts from what is set
-- now and every choice applies at once. Nothing is changed by only opening or skipping it.
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api
-- 4 (3.2): who finished the 3.x setup (3) sees only the four newer steps once
local SETUP_VERSION = 4

local FILES = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\"

local frame, steps, stepIndex

local function db() return ns.db end
local function guide() return root.objectives and root.objectives.settings end
local function rxpLoaded() return C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("RXPGuides") and guide() ~= nil end
local function questieLoaded() return api.questieLoaded and api.questieLoaded() end
local function call(fn, ...) if type(fn) == "function" then local ok, err = pcall(fn, ...); if not ok then geterrorhandler()(err) end end end

-- the toc's version: the titles never name an old one again
local function version()
	local get = C_AddOns and C_AddOns.GetAddOnMetadata or rawget(_G, "GetAddOnMetadata")
	local v = get and get(ADDON, "Version")
	return type(v) == "string" and v or ""
end

---------------------------------------------------------------------------------------------------------------------
-- The switches: { label, help, get, set }, by name. nil: left out (its addon is not there)
---------------------------------------------------------------------------------------------------------------------
local function switches(d, g)
	local relayout = function() call(api.applyLayout) end
	local R = {}
	-- a switch of the saved settings: default on unless off = true; after(v) applies it
	local function row(key, label, help, get, set) R[key] = { key = key, label = label, help = help, get = get, set = set } end
	local function flag(key, label, help, name, off, after)
		row(key, label, help, function() if off then return d[name] == true end return d[name] ~= false end,
			function(v) d[name] = v; if after then after(v) end end)
	end
	local distance = function() call(api.applyQuestDistance); call(api.refreshQuests) end
	-- the quest list
	row("zones", "Zone headers and sorting", "quests grouped under their zone, the closest zone first",
		function() return d.zoneSort and true or false end,
		function(v) if api.setMode then api.setMode(d.trackMode or "all", v) end end)
	row("level", "Sort quests by level", "inside each zone, the lowest level first; off: the closest first",
		function() return d.questOrder == "level" end,
		function(v) d.questOrder = v and "level" or "distance"; call(api.sortNow) end)
	row("rep", "Tracked reputation", "the faction you watch, with its bar, above the quests",
		function() return d.repTrack ~= false end, function(v) call(api.setRepTrack, v) end)
	row("tips", "Tooltips on quests", "hover a quest: overview, gold and rewards",
		function() return d.tooltips and true or false end, function(v) d.tooltips = v end)
	row("fade", "Fade the tracker in combat", "see-through while you fight (Settings > Size and layer: hide it, or in raids)",
		function() return (d.combatFade or "off") ~= "off" end,
		function(v) d.combatFade = v and "fade" or "off"; call(api.applySituationAlpha) end)
	row("lock", "Lock the tracker", "off: drag the tracker to move it",
		function() return d.locked and true or false end, function(v) call(api.setLocked, v) end)
	-- a quest's lines
	flag("distance", "Distance arrows", "a ring with the yards to each quest, and an arrow that points at it", "questDistance", false, distance)
	row("closest", "Only the 3 closest quests", "the yards and the arrow only on the 3 quests closest to you; off: on every quest",
		function() return (tonumber(d.distanceClosest) or 3) > 0 end,
		function(v) d.distanceClosest = v and 3 or 0; distance() end)
	flag("eta", "Time to arrive", "after the yards: how long it takes to get there, as \"1:20\"", "distanceEta", true, distance)
	flag("bars", "Progress bars", "a small bar for each objective, on the nearest quest's card", "progressBars", false,
		function() call(api.applyProgressBars); call(api.refreshQuests) end)
	row("icons", "Icons", "elite, group, dungeon, raid, PvP and new-in-Forever icons on titles",
		function() return d.condense and true or false end, function(v) d.condense = v; call(api.applyExtras) end)
	flag("check", "Checks on finished quests", "a check left of a finished quest's title", "completeCheck", false,
		function() call(api.applyExtras); call(api.refreshQuests) end)
	flag("hideDone", "Hide done objectives", "an objective you finished (\"8/8\") is taken off the quest", "hideDoneObjectives", true,
		function() call(api.applyProgressBars) end)
	-- rewards
	row("xp", "Experience reward", "the experience a quest gives, after its title",
		function() return d.showXP and true or false end, function(v) call(api.setReward, "xp", v) end)
	row("gold", "Gold reward", "the money a quest gives, after its title",
		function() return d.showGold and true or false end, function(v) call(api.setReward, "gold", v) end)
	flag("upgrade", "Arrow on upgrades", "a green arrow on a quest reward that is better than what you wear", "rewardArrow")
	flag("disenchant", "Disenchant icon", "on rewards that can be disenchanted; hover: what they give", "rewardDisenchant")
	flag("sell", "Best reward to sell", "a gold coin on the quest reward that sells for the most (asks if OneForAll's coin is on too)",
		"rewardHint", false, function(v) if v then call(api.checkAddonClashes, "rewardHint") end end)
	row("pick", "Pick the best upgrade for me", "with \"Turn in finished quests\" on; the most valuable reward when none is better",
		function() return (d.autoReward or "off") ~= "off" end, function(v) d.autoReward = v and "upgrade" or "off" end)
	-- RestedXP
	if g then
		row("rxpSteps", "RestedXP steps in the tracker", "off: RestedXP's own windows come back",
			function() return g.get("enabled") and true or false end, function(v) call(g.setEnabled, v) end)
		row("rxpArrow", "Arrow as the objective button", "click RestedXP's arrow to use the step's item or target",
			function() return g.get("arrowButton") and true or false end, function(v) call(g.setFlag, "arrowButton", v) end)
		row("rxpPing", "Ping what you target", "the step's target buttons ping the unit for your group",
			function() return g.get("targetPing") ~= false end, function(v) call(g.setFlag, "targetPing", v) end)
	end
	-- helpers
	flag("bags", "Quest items in your bags", "a quest sign on items a quest needs, and a warning if you sell or delete one",
		"bagMarks", false, function() call(api.repaintBagMarks) end)
	flag("setGuard", "Gear from your sets", "a question before you sell gear that is in a saved gear set", "setGuard")
	flag("starts", "Items that start a quest", "a message when you loot an item that starts a quest you do not have", "questItemAlert")
	if questieLoaded() then
		flag("near", "Quest close by", "a card when a quest you can take is near (needs Questie)", "nearbyCard")
		flag("crumb", "Leave out breadcrumb quests", "a quest that only sends you to a quest you already did or have", "breadcrumbHide")
	end
	row("rares", "Rares near your quests", "a rare in your zone shows on the zone header",
		function() return d.rareAlert ~= false end, function(v) call(api.setRareAlert, v) end)
	flag("group", "Ctrl+click a quest: find a group", "LFM in General chat or a Looking For Group listing", "questGroupFinder")
	flag("model", "3D model on hover", "hover an objective: the NPC or object it names", "npcPanelQuests")
	-- on your screen
	flag("itemBar", "Quest item bar", "one button per usable quest item; set a key in Key Bindings > AddOns", "itemBar", false,
		function() call(api.refreshItemBar) end)
	flag("toasts", "Big progress messages", "quest progress in large letters, like \"Wolves slain: 3/8\"", "toasts", false,
		function() call(api.applyToastsHideGame) end)
	flag("marker", "Marker in the world", "your tracked quest's name, next step and distance over its spot", "worldMarker", false,
		function() call(api.refreshWorldMarker) end)
	flag("nearest", "Track the nearest quest by itself", "the marker moves on to the closest quest", "markerAuto", true)
	flag("party", "Say in party chat", "when a quest is done, only in a party", "partyDone", true)
	-- NPCs
	flag("accept", "Accept quests", "talking to an NPC accepts its quests for you", "autoAccept", true)
	flag("turnIn", "Turn in finished quests", "when you can pick a reward, you still pick", "autoTurnIn", true)
	flag("gossip", "Skip the chat", "an NPC with only one chat option: it is picked for you", "autoGossip", true)
	-- the world
	flag("breath", "Breath warning", "red screen edges when breath or fatigue runs low", "breathWarn")
	flag("flight", "Flight times", "a time for every flight route, and the time left while flying (asks if EllesmereUI's Flight Timer is on too)",
		"flightTimes", false, function(v) if v then call(api.checkAddonClashes, "flightTimes") end end)
	flag("path", "Your path on the world map", "gold dots where you went during this level", "pathMap")
	flag("explored", "Explored count", "\"Explored 7/12\" after your zone's name on its header", "zoneExplored", false,
		function() call(api.refreshExploredTag) end)
	flag("trainer", "New spells at your trainer", "visit your class trainer once; then a To Train section lists the spells waiting there",
		"trainerReminder", false, relayout)
	flag("talent", "Unspent talent points", "a line at the top while you have points to spend", "talentReminder", false, relayout)
	row("minimap", "Minimap button", "left-click opens the settings",
		function() return not (d.minimap and d.minimap.hide) end, function(v) call(api.setMinimapShown, v) end)
	-- dungeons
	row("card", "Dungeon card", "in a dungeon or raid: its name, group, deaths and lockout at the top",
		function() return d.dungeonCard ~= false end, function(v) call(api.setDungeonCard, v) end)
	flag("splits", "Dungeon splits", "a chat line with each boss's kill time, with your best", "dungeonSplits", false, relayout)
	flag("share", "Share dungeon quests", "a button on the dungeon card to share your quests for the dungeon", "dungeonShare", false, relayout)
	flag("abilities", "Next boss's abilities", "hover the line on the dungeon card", "dungeonAbilities", false, relayout)
	flag("weekly", "Weekly quest bosses", "marks the bosses of this week's \"In Demand\" quest at level 60", "weeklyBosses", false, relayout)
	-- the lists
	flag("doneToo", "Show finished challenges", "off: Legacy Challenges lists only the ones still to do", "legacyShowDone", true)
	flag("mine", "Only what this character can do", "hides Legacy Challenges for another race, class or faction, or for a profession you have not learned",
		"legacyOnlyMine", true)
	-- statistics
	flag("stats", "Record statistics", "quests, experience, deaths and where your time goes, per level", "statsOn")
	flag("levelLine", "Level-up line in chat", "how long the last level took, and your time played", "levelAnnounce")
	flag("session", "Session summary at login", "what you did last time, in chat (/ftp session: now)", "sessionSummary")
	flag("kills", "Kill count in mob tooltips", "how many of that mob this character killed", "killCounts")
	return R
end

---------------------------------------------------------------------------------------------------------------------
-- The steps: { key, name (under its stop), icon, title, text, rows, place (the picture behind its sample) }
---------------------------------------------------------------------------------------------------------------------
local LISTS = "|cffffd100Legacy Challenges|r: what is still to do.  |cffffd100Library books|r: every book, with a waypoint.  " ..
	"|cffffd100Secrets|r: hidden toys and quests.\n|cffffd100Quest chains|r: attunements, class quests and profession quests, step by step."

local function buildSteps(onlyNew)
	local g = guide()
	local R = switches(db(), g)
	local out = {}
	local function step(key, name, icon, place, title, text, ...)
		local rows = {}
		for i = 1, select("#", ...) do rows[#rows + 1] = R[(select(i, ...))] end
		local s = { key = key, name = name, icon = FILES .. icon, place = place, title = title, text = text, rows = rows }
		out[#out + 1] = s
		return s
	end
	local questie = questieLoaded() and "" or "\nThe class, profession, book and sleeping bag lists need Questie."
	if onlyNew then
		-- who did the setup before 3.2: only what came after it, once
		step("welcome", "Welcome", "Icons\\Star", "MountHyjal", "New since your last setup",
			"The next steps show the new features, each with an on/off switch. Every choice applies at once.\n\n" ..
			"Type |cffffd100/ftp|r for more choices, or |cffffd100/ftp setup|r for the full setup. " ..
			"Press |cffffd100Skip setup|r to keep everything as it is.")
		step("newTracker", "The tracker", "Icons\\Scroll", "TheBlackmawHold", "The tracker", "Changes to the quest list.",
			"closest", "eta", "hideDone", "fade", "level")
		step("newReminders", "Reminders", "Icons\\Hourglass", "ShapersTerrace", "Reminders", "Little nudges while you level (Settings > Helpers > Reminders).",
			"trainer", "talent", "starts", "kills", "path", "session")
		step("newRewards", "Rewards", "Icons\\Chest", "TheDrownedCity", "Rewards and dungeons",
			"Quest rewards (Helpers > Rewards) and the dungeon card (Instances > Dungeons).",
			"upgrade", "disenchant", "pick", "splits", "share", "abilities")
		step("newGuides", "Guides", "Icons\\Map", "TheKrolDokStronghold", "Guides",
			"Settings > Collections > Quest chains lists attunements, class quests and profession quests, step by step." .. questie, "explored")
		step("done", "All set", "Icons\\Star", "MountHyjal", "All set", "That is everything new. Have a good run!").final = true
		return out
	end
	step("welcome", "Welcome", "Icons\\Star", "MountHyjal", "Welcome to ForeverTrackerPlus",
		"This short setup shows every feature and lets you turn each one on or off. It takes about a minute.\n\n" ..
		"Every choice applies at once. You can change all of it later: type |cffffd100/ftp|r or click the minimap button. " ..
		"Press |cffffd100Skip setup|r to keep everything as it is.")
	step("list", "Quest list", "Icons\\Scroll", "TheBlackmawHold", "Your quest list", "How the quest tracker lists your quests.",
		"zones", "level", "rep", "tips", "fade", "lock")
	step("lines", "Quest lines", "Icons\\Note", "TheBlackmawHold", "Quest lines", "What each quest line shows.",
		"distance", "closest", "eta", "bars", "icons", "check", "hideDone")
	step("rewards", "Rewards", "Icons\\Chest", "TheDrownedCity", "Rewards", "What a quest gives you, and which reward to pick.",
		"xp", "gold", "upgrade", "disenchant", "sell", "pick")
	if g then
		-- 3.3.4: the RestedXP welcome is a stop here too: "Choose a guide" opens it
		step("rxp", "RestedXP", "Icons\\Map", "ShapersTerrace", "RestedXP guide", rxpLoaded()
			and "RestedXP Guides is loaded. Its steps can show right in the tracker."
			or "RestedXP Guides is not loaded. These settings apply once it is.", "rxpSteps", "rxpArrow", "rxpPing").guide = rxpLoaded()
	end
	step("helpers", "Helpers", "Icons\\Bag", "TheKrolDokStronghold", "Helpers", "Small helpers while you quest.",
		"bags", "starts", "near", "crumb", "rares", "group", "model")
	step("screen", "On screen", "MarkerDiamond", "TheBlackmawHold", "On screen", "Quest help on your screen.",
		"itemBar", "toasts", "marker", "nearest", "party")
	step("npcs", "NPCs", "Icons\\Question", "TheDrownedCity", "Talking to NPCs",
		"Let the addon click through quest NPCs for you. All off unless you turn them on.\n" ..
		"Hold |cffffd100Shift|r while you talk to an NPC: nothing is automatic that time. More choices: Settings > Helpers > NPCs.",
		"accept", "turnIn", "gossip")
	step("world", "World", "Icons\\Boot", "ShapersTerrace", "World", "Helpers out in the world, and reminders while you level.",
		"breath", "flight", "path", "explored", "trainer", "talent", "minimap")
	step("dungeons", "Dungeons", "Skull", "MountHyjal", "Dungeons", "In a dungeon or raid.",
		"card", "splits", "share", "abilities", "weekly")
	step("collections", "Collections", "Book", "TheKrolDokStronghold", "Collections", LISTS .. questie, "doneToo", "mine")
	step("statistics", "Statistics", "Icons\\Hourglass", "TheDrownedCity", "Statistics", "Your run in numbers: Settings > Statistics.",
		"stats", "levelLine", "session", "kills")
	step("done", "All set", "Icons\\Star", "MountHyjal", "All set",
		"That is everything. Have a good run!\n\n" ..
		"|cffffd100/ftp|r opens the settings, where every feature has more choices.\n" ..
		"|cffffd100/ftp setup|r opens this setup again.").final = true
	return out
end
api.setupSteps = buildSteps -- (tests)

---------------------------------------------------------------------------------------------------------------------
-- The drawn samples: 692 x 176, each switch's part in its own group (hidden when the switch is off). p is the pen:
-- places count from the top left. The quests are samples, and nothing is read from your tracker
---------------------------------------------------------------------------------------------------------------------
local ART_W, ART_H = 692, 176
local TITLE, LINE, QUIET, WHITE = { 1, 0.82, 0 }, { 0.82, 0.82, 0.82 }, { 0.66, 0.62, 0.55 }, { 1, 1, 1 }
local XP, GREEN, HEAD, YARDS = { 0.69, 0.53, 1 }, { 0.45, 0.95, 0.45 }, { 0.94, 0.75, 0.38 }, { 0.92, 0.86, 0.7 }
-- what always stands in a step's sample
local BASE = {
	list = function(p)
		p:text("Rat Catching", 60, 74, 14, TITLE); p:text("Tunnel Rat Ear: 8/12", 70, 93, 12, LINE)
		p:text("Filthy Paws", 60, 114, 14, TITLE); p:text("Miners' Gear: 2/4", 70, 133, 12, LINE)
	end,
	lines = function(p)
		p:text("Rat Catching", 60, 14, 14, TITLE); p:text("Tunnel Rat Ear: 8/12", 70, 33, 12, LINE)
		p:text("Filthy Paws", 60, 60, 14, TITLE)
		p:text("WANTED: Chok'sul", 60, 106, 14, TITLE); p:text("Chok'sul's Head: 0/1", 70, 125, 12, LINE)
		p:text("Claws from the Deep", 60, 150, 14, TITLE)
	end,
	rewards = function(p)
		p:text("Rat Catching", 40, 28, 16, TITLE)
		p:text("Pick one reward", 400, 24, 12, QUIET)
		p:tile("Icons\\Armor", 400, 50, 56); p:tile("Icons\\Boot", 480, 50, 56); p:tile("Icons\\Wand", 560, 50, 56)
	end,
	npcs = function(p)
		p:box(196, 8, 300, 160)
		p:text("Quest giver", 212, 20, 13, HEAD)
		p:text("Rat Catching", 238, 52, 13, WHITE); p:text("Filthy Paws (complete)", 238, 88, 13, WHITE)
		p:text("\"Tell me about this place.\"", 238, 124, 13, WHITE)
	end,
	dungeons = function(p) p:box(40, 14, 330, 100) end,
	collections = function(p)
		p:box(150, 20, 392, 136)
		p:text("Legacy Challenges", 166, 32, 14, HEAD)
		p:text("A challenge still to do", 194, 64, 13, WHITE); p:tex("TrailRing", 168, 62, 18, 18, QUIET)
	end,
}
BASE.newTracker = BASE.lines
local function tooltip(p, x, y, w, h, ...)
	p:box(x, y, w, h)
	for i = 1, select("#", ...) do p:text((select(i, ...)), x + 10, y + 8 + (i - 1) * 17, i == 1 and 13 or 12, i == 1 and TITLE or WHITE) end
end
local function chat(p, x, y, str) p:text("|cff33ff99ForeverTrackerPlus|r " .. str, x, y, 12, WHITE) end
local DRAW = {
	-- the quest list
	zones = function(p) p:num(20, 47); p:text("Loch Modan", 52, 48, 13, HEAD); p:line(52, 66, 280, HEAD) end,
	level = function(p) p:num(346, 90); p:text("level 14", 270, 75, 12, QUIET); p:text("level 15", 270, 115, 12, QUIET); p:tex("TrailPlay", 316, 92, 14, 14, HEAD, -math.pi / 2) end,
	rep = function(p) p:num(20, 14); p:text("Ironforge", 52, 8, 12, LINE); p:text("Friendly 2450 / 6000", 196, 8, 12, LINE); p:bar(52, 26, 280, 9, 0.41, "BarFillGreen", "") end,
	tips = function(p) p:num(396, 34); tooltip(p, 424, 10, 220, 82, "Filthy Paws", "Loch Modan", "Miners' Gear: 2/4", "|cffb087ff975 xp|r   7 silver") end,
	fade = function(p) p:num(396, 126); p:tex("Icons\\Swords", 424, 114, 38, 38); p:text("fades", 468, 126, 12, QUIET) end,
	lock = function(p) p:num(536, 126); p:tex("TrailLock", 562, 116, 34, 34); p:text("locked", 602, 126, 12, QUIET) end,
	-- a quest's lines
	distance = function(p)
		for i, y in ipairs({ 14, 60, 106 }) do
			p:tex("arrow_gold", 318, y - 12, 46, 46, nil, ({ -0.6, 1.05, 2.4 })[i]); p:middle(({ "96", "210", "520" })[i], 341, y + 11, 11, HEAD)
		end
		p:num(286, 13)
	end,
	closest = function(p) p:tex(nil, 440, 14, 2, 110, HEAD); p:num(456, 59); p:text("the 3 closest", 484, 62, 13, WHITE); p:text("no yards here", 338, 151, 12, QUIET) end,
	eta = function(p) p:text("0:14", 384, 19, 12, YARDS); p:num(456, 13); p:text("at your speed", 484, 15, 12, QUIET) end,
	bars = function(p) p:tex(nil, 70, 50, 180, 3, QUIET, nil, 0.4); p:tex(nil, 70, 50, 120, 3, HEAD); p:num(258, 40) end,
	icons = function(p) p:num(10, 104); p:tex("Skull", 38, 105, 17, 17) end,
	check = function(p) p:num(10, 58); p:tex("TrailCheck", 37, 58, 19, 19) end,
	hideDone = function(p) p:num(456, 106); p:text("Miners' Gear: 4/4", 484, 109, 12, QUIET); p:line(484, 116, 104, QUIET); p:text("gone once it is done", 484, 126, 12, QUIET) end,
	-- rewards
	xp = function(p) p:text("850xp", 146, 30, 14, XP); p:num(156, 54) end,
	gold = function(p) p:text("|cffffffff5|r|cffc7c7cfs|r", 202, 30, 14, WHITE); p:num(200, 54) end,
	upgrade = function(p) p:tex("TrailPlay", 436, 84, 18, 18, GREEN, math.pi / 2); p:num(418, 112) end,
	disenchant = function(p) p:tex("Icons\\Shard", 516, 86, 20, 20); p:num(498, 112) end,
	sell = function(p) p:tex("Icons\\CoinGold", 596, 86, 20, 20); p:num(578, 112) end,
	pick = function(p) p:frame(394, 44, 68, 68, HEAD); p:num(418, 140); p:text("picked for you", 446, 143, 12, QUIET) end,
	-- RestedXP
	rxpSteps = function(p)
		p:num(24, 20); p:box(52, 14, 280, 148); p:text("RXP Tracker", 66, 24, 15, TITLE); p:line(66, 46, 252, WHITE)
		p:text("Turn in Rat Catching", 92, 58, 13, WHITE); p:text("Accept Filthy Paws", 92, 88, 13, WHITE); p:text("Kill 8 troggs", 92, 118, 13, WHITE)
		p:tex("TrailCheck", 66, 56, 18, 18); p:tex("TrailRing", 66, 86, 18, 18, HEAD); p:tex("TrailRing", 66, 116, 18, 18, QUIET)
	end,
	rxpArrow = function(p) p:num(396, 60); p:tex("arrow_gold", 424, 36, 72, 72); p:text("click it", 440, 116, 12, QUIET) end,
	rxpPing = function(p) p:num(544, 60); p:tex("TrailRing", 572, 40, 62, 62, HEAD); p:tex("Skull", 588, 56, 30, 30); p:text("ping", 591, 116, 12, QUIET) end,
	-- helpers
	bags = function(p) p:num(24, 22); p:tile("Icons\\Bag", 50, 12, 44); p:tile("Icons\\Key", 100, 12, 44, true); p:text("!", 134, 34, 18, TITLE) end,
	starts = function(p) p:num(24, 90); p:tex("Icons\\Letter", 50, 80, 38, 38); p:text("This item starts a quest", 96, 92, 13, WHITE) end,
	near = function(p) p:num(300, 22); tooltip(p, 326, 10, 170, 48, "Quest close by", "Filthy Paws, 60 yds") end,
	crumb = function(p) p:num(300, 90); p:text("Go and see the miner", 326, 92, 13, QUIET); p:line(326, 100, 130, QUIET) end,
	rares = function(p) p:num(24, 142); p:text("Loch Modan", 50, 143, 13, HEAD); p:tex("SilverStar", 128, 141, 17, 17); p:text("rare", 150, 144, 12, LINE) end,
	group = function(p) p:num(300, 142); p:tex("TrailPlayers", 326, 136, 28, 28, HEAD); p:text("LFM Mercenaries", 362, 143, 13, WHITE) end,
	model = function(p) p:num(530, 22); p:box(556, 10, 116, 156); p:tex("Skull", 582, 50, 64, 64); p:text("the NPC", 592, 142, 12, QUIET) end,
	-- on your screen (the concept art's sample)
	itemBar = function(p) p:num(240, 134); p:tile("Icons\\Key", 266, 122, 44, true); p:tile("Icons\\Scroll", 318, 122, 44); p:tile("Icons\\Flower", 370, 122, 44) end,
	toasts = function(p) p:num(16, 66); p:text("Tough Wolf Meat: 3/8", 44, 62, 24, TITLE) end,
	marker = function(p)
		p:text("Wolves Across the Border", 410, 8, 14, TITLE)
		p:tex(nil, 487, 60, 2, 116, HEAD, nil, 0.6)
		p:tex("MarkerDiamond", 466, 30, 44, 44); p:num(438, 42)
		p:text("Tough Wolf Meat 3/8", 520, 38, 13, WHITE); p:text("96 yds", 520, 55, 13, HEAD)
	end,
	nearest = function(p) p:num(540, 90); p:tex("TrailPlay", 566, 92, 14, 14, HEAD); p:text("then the next one", 588, 92, 12, WHITE) end,
	party = function(p) p:num(16, 134); p:text("|cffaaaaff[Party] Done: Filthy Paws|r", 44, 136, 12, WHITE) end,
	-- NPCs
	accept = function(p) p:num(160, 50); p:text("!", 220, 48, 18, TITLE); p:tex("TrailPlay", 508, 53, 14, 14, HEAD); p:text("accepted", 534, 54, 12, QUIET) end,
	turnIn = function(p) p:num(160, 86); p:text("?", 218, 84, 18, TITLE); p:tex("TrailPlay", 508, 89, 14, 14, HEAD); p:text("turned in", 534, 90, 12, QUIET) end,
	gossip = function(p) p:num(160, 122); p:tex("TrailPlay", 508, 125, 14, 14, HEAD); p:text("picked", 534, 126, 12, QUIET) end,
	-- the world
	breath = function(p) p:tex(nil, 0, 0, 692, 5, { 0.85, 0.12, 0.1 }); p:tex(nil, 0, 171, 692, 5, { 0.85, 0.12, 0.1 }); p:tex(nil, 0, 0, 5, 176, { 0.85, 0.12, 0.1 }); p:tex(nil, 687, 0, 5, 176, { 0.85, 0.12, 0.1 }); p:num(16, 16); p:text("Breath: 0:08", 42, 18, 14, WHITE) end,
	flight = function(p) p:num(230, 16); p:bar(258, 16, 180, 18, 0.55, "BarFillBlue", "Ironforge  1:12") end,
	path = function(p)
		p:num(480, 16); p:box(508, 14, 160, 96)
		for i, at in ipairs({ { 524, 88 }, { 540, 78 }, { 558, 74 }, { 574, 62 }, { 592, 58 }, { 608, 46 }, { 628, 42 }, { 644, 30 } }) do p:tex("CircleHD", at[1], at[2], 7, 7, HEAD, nil, 0.4 + i * 0.07) end
	end,
	explored = function(p) p:num(16, 60); p:text("Loch Modan", 42, 62, 13, HEAD); p:text("Explored 7/12", 122, 63, 12, QUIET) end,
	trainer = function(p) p:num(16, 98); p:text("To Train", 42, 99, 14, TITLE); p:text("2 new spells", 104, 101, 12, LINE) end,
	talent = function(p) p:num(16, 136); p:text("1 talent point to spend", 42, 138, 13, GREEN) end,
	minimap = function(p) p:num(480, 134); p:tex("MapPin", 508, 126, 34, 34); p:text("settings", 550, 137, 12, QUIET) end,
	-- dungeons
	card = function(p)
		p:num(14, 24); p:text("Your dungeon", 56, 24, 15, WHITE); p:text("3 of 6", 320, 25, 13, HEAD)
		p:trail(56, 48, 296, 6, 3); p:text("Next boss", 56, 92, 12, QUIET)
	end,
	splits = function(p) p:num(14, 142); chat(p, 42, 144, "boss 3 killed in 2:41 (best 2:55)") end,
	share = function(p) p:num(180, 88); p:box(206, 86, 150, 22); p:text("Share quests", 243, 91, 12, WHITE) end,
	abilities = function(p) p:num(400, 24); p:box(428, 14, 230, 92); p:text("Next boss", 440, 22, 13, TITLE)
		p:tex("Icons\\Warning", 440, 44, 22, 22); p:text("What it does", 470, 48, 12, WHITE)
		p:tex("Icons\\Swords", 440, 74, 22, 22); p:text("What to do", 470, 78, 12, WHITE) end,
	weekly = function(p) p:num(400, 118); p:tex("Icons\\Scroll", 428, 117, 20, 20, HEAD); p:text("Boss of your weekly quest", 454, 121, 12, WHITE) end,
	-- the lists
	doneToo = function(p) p:num(112, 92); p:tex("TrailCheck", 168, 92, 18, 18); p:text("A challenge you finished", 194, 94, 13, GREEN) end,
	mine = function(p) p:num(112, 122); p:tex("TrailLock", 168, 122, 18, 18); p:text("For another class", 194, 124, 13, QUIET); p:line(194, 131, 106, QUIET) end,
	-- statistics
	stats = function(p)
		p:num(24, 20); p:box(52, 14, 270, 116)
		for i, h in ipairs({ 24, 40, 32, 58, 46, 70, 62, 84 }) do p:tex(nil, 70 + (i - 1) * 30, 118 - h, 18, h, i == 8 and { 1, 0.62, 0.27 } or HEAD, nil, i == 8 and 1 or 0.6) end
	end,
	kills = function(p) p:num(396, 24); tooltip(p, 424, 14, 200, 64, "Tunnel Rat", "Level 14", "|cffb0a99cKilled: 42|r") end,
	levelLine = function(p) p:num(24, 146); chat(p, 52, 148, "level 15 took 1h 12m") end,
	session = function(p) p:num(396, 146); p:text("Last time: 14 quests, 2 levels", 424, 148, 12, WHITE) end,
}
-- the four newer steps have places of their own
local NEW = {
	newTracker = {
		fade = function(p) p:num(456, 13); p:tex("Icons\\Swords", 484, 8, 28, 28); p:text("fades in combat", 520, 16, 12, QUIET) end,
		level = function(p) p:num(456, 148); p:text("lowest level first", 484, 151, 12, QUIET) end,
		eta = function(p) p:tex("arrow_gold", 318, 2, 46, 46, nil, -0.6); p:middle("0:14", 341, 25, 10, HEAD); p:num(290, 13) end,
	},
	newReminders = {
		trainer = function(p) p:num(24, 20); p:text("To Train", 52, 21, 15, TITLE); p:text("2 new spells", 122, 24, 12, LINE) end,
		talent = function(p) p:num(24, 58); p:text("1 talent point to spend", 52, 60, 13, GREEN) end,
		starts = function(p) p:num(24, 98); p:tex("Icons\\Letter", 52, 90, 34, 34); p:text("This item starts a quest", 94, 101, 13, WHITE) end,
		kills = function(p) p:num(290, 20); tooltip(p, 318, 14, 160, 64, "Tunnel Rat", "Level 14", "|cffb0a99cKilled: 42|r") end,
		path = DRAW.path,
		session = function(p) p:num(24, 142); p:text("Last time: 14 quests, 2 levels", 52, 144, 12, WHITE) end,
	},
	newRewards = {
		upgrade = function(p) p:tile("Icons\\Armor", 430, 20, 56); p:tex("TrailPlay", 466, 56, 18, 18, GREEN, math.pi / 2); p:num(448, 84) end,
		disenchant = function(p) p:tile("Icons\\Boot", 520, 20, 56); p:tex("Icons\\Shard", 556, 56, 20, 20); p:num(538, 84) end,
		pick = function(p) p:tile("Icons\\Wand", 610, 20, 56); p:frame(604, 14, 68, 68, HEAD); p:num(628, 88) end,
		splits = DRAW.splits, share = DRAW.share,
		abilities = function(p) p:num(28, 88); p:text("What it does", 56, 91, 12, WHITE) end,
	},
	newGuides = {
		explored = function(p) p:num(200, 76); p:text("Loch Modan", 230, 74, 18, HEAD); p:text("Explored 7/12", 346, 78, 14, WHITE); p:line(230, 100, 210, HEAD) end,
	},
}
BASE.newRewards = function(p) BASE.dungeons(p); p:text("Your dungeon", 56, 24, 15, WHITE); p:trail(56, 48, 296, 6, 3) end
api.setupDraw = { DRAW = DRAW, NEW = NEW } -- (tests)

-- The pen: draws on group (its own part of the sample); n: the switch's number
local function makePen(kit, canvas)
	local T = api.trail
	local pen = {}
	local function place(t, x, y) t:SetPoint("TOPLEFT", canvas, "TOPLEFT", x, -y) end
	function pen:text(str, x, y, size, c)
		local fs = self.group:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		local file = api.fontPath and api.fontPath() or GameFontNormal and GameFontNormal:GetFont() or STANDARD_TEXT_FONT
		if file then fs:SetFont(file, size, "") end
		fs:SetWordWrap(false)
		fs:SetShadowColor(0, 0, 0, 1)
		fs:SetShadowOffset(1, -1)
		fs:SetTextColor(c[1], c[2], c[3])
		fs:SetText(str)
		place(fs, x, y)
		return fs
	end
	-- a text with its middle at (x, y)
	function pen:middle(str, x, y, size, c)
		local fs = self:text(str, 0, 0, size, c)
		fs:ClearAllPoints()
		fs:SetPoint("CENTER", canvas, "TOPLEFT", x, -y)
	end
	-- file nil: a plain colour
	function pen:tex(file, x, y, w, h, c, turn, alpha)
		local t = self.group:CreateTexture(nil, "ARTWORK")
		if file then
			t:SetTexture(file:find("^Interface") and file or FILES .. file)
			if c then t:SetVertexColor(c[1], c[2], c[3]) end
		else t:SetColorTexture(c[1], c[2], c[3], 1) end
		t:SetAlpha(alpha or 1)
		t:SetSize(w, h)
		if turn and t.SetRotation then t:SetRotation(turn) end
		place(t, x, y)
		return t
	end
	function pen:line(x, y, w, c) return self:tex(nil, x, y, w, 1, c, nil, 0.7) end
	function pen:frame(x, y, w, h, c)
		local b = CreateFrame("Frame", nil, self.group)
		b:SetSize(w, h)
		place(b, x, y)
		kit.border(b, c, 2, "OVERLAY")
		return b
	end
	function pen:box(x, y, w, h)
		local bg = self.group:CreateTexture(nil, "BACKGROUND")
		bg:SetColorTexture(0.055, 0.05, 0.045, 0.9)
		bg:SetSize(w, h)
		place(bg, x, y)
		for _, l in ipairs({ { x, y, w, 1 }, { x, y + h - 1, w, 1 }, { x, y, 1, h }, { x + w - 1, y, 1, h } }) do
			local t = self.group:CreateTexture(nil, "BORDER")
			t:SetColorTexture(0.33, 0.28, 0.2, 1)
			t:SetSize(l[3], l[4])
			place(t, l[1], l[2])
		end
	end
	-- an item's button: a dark tile with one of our own pictures
	function pen:tile(file, x, y, size, lit)
		self:box(x, y, size, size)
		self:tex(file, x + size * 0.14, y + size * 0.14, size * 0.72, size * 0.72)
		if lit then self:frame(x, y, size, size, HEAD) end
	end
	function pen:bar(x, y, w, h, share, file, label)
		local bg = self.group:CreateTexture(nil, "BORDER")
		bg:SetColorTexture(0, 0, 0, 0.75)
		bg:SetSize(w, h)
		place(bg, x, y)
		if share > 0 then
			local t = self:tex(file, x + 1, y + 1, (w - 2) * share, h - 2)
			t:SetTexCoord(0, share, 0, 1)
		end
		if label ~= "" then
			local fs = self:text(label, x, y, 10, WHITE)
			fs:ClearAllPoints()
			fs:SetPoint("CENTER", bg, "CENTER")
		end
	end
	function pen:trail(x, y, w, n, killed)
		if not T then return end
		local row, list = T.row(self.group), {}
		for i = 1, n do list[i] = { state = i <= killed and "done" or i == killed + 1 and "next" or "todo", icon = i > killed and FILES .. "Skull" or nil } end
		row:Set(list, w, { size = 24, nextSize = 34, thick = 3 })
		place(row, x, y)
	end
	-- the switch's number
	function pen:num(x, y)
		local d = CreateFrame("Frame", nil, self.group)
		d:SetSize(19, 19)
		d:SetFrameLevel((canvas:GetFrameLevel() or 1) + 4)
		place(d, x, y)
		local disc = kit.circle(d, "ARTWORK")
		disc:SetAllPoints()
		kit.paint(disc, HEAD)
		local fs = d:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		local file = GameFontNormal and GameFontNormal:GetFont() or STANDARD_TEXT_FONT
		if file then fs:SetFont(file, 11, "") end
		fs:SetTextColor(0.1, 0.07, 0.05)
		fs:SetShadowOffset(0, 0)
		fs:SetPoint("CENTER")
		fs:SetText(self.n)
	end
	return pen
end

---------------------------------------------------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------------------------------------------------
local MAX_ROWS = 7 -- (Helpers has 7 with Questie: the last one never showed)
api.SETUP_MAX_ROWS = MAX_ROWS -- (tests)
local WIN_W, WIN_H, PAD, ROW_H = 740, 690, 24, 36
local BAR_H, TRAIL_H, FOOT_H = 32, 92, 58
local function finish()
	local d = db()
	if d then d.setupDone = SETUP_VERSION end
	if frame then frame:Hide() end
end

local function build()
	local kit, T = api.themeKit, api.trail
	if not kit then return nil end
	local C = kit.C
	local f = CreateFrame("Frame", "ForeverTrackerPlusSetup", UIParent)
	frame = f
	f:SetSize(WIN_W, WIN_H)
	f:SetPoint("CENTER", 0, 10)
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:EnableMouse(true)
	f:SetMovable(true)
	if f.SetClampedToScreen then f:SetClampedToScreen(true) end
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	tinsert(UISpecialFrames, "ForeverTrackerPlusSetup")
	kit.solid(f, "BACKGROUND", C.window, 0.98):SetAllPoints()
	kit.border(f, C.edge, 2, "BORDER")
	-- title bar
	local bar = CreateFrame("Frame", nil, f)
	bar:SetPoint("TOPLEFT", 2, -2)
	bar:SetPoint("TOPRIGHT", -2, -2)
	bar:SetHeight(BAR_H)
	local barBg = bar:CreateTexture(nil, "BACKGROUND")
	barBg:SetAllPoints()
	kit.gradient(barBg, C.titleTop, C.titleBottom)
	local barLine = kit.solid(bar, "BORDER", C.titleLine or C.edge)
	barLine:SetPoint("BOTTOMLEFT"); barLine:SetPoint("BOTTOMRIGHT"); barLine:SetHeight(1)
	local title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	local font = GameFontNormal and GameFontNormal:GetFont() or STANDARD_TEXT_FONT
	if font then title:SetFont(font, 16, "") end
	title:SetText("|cffffd100Forever|r|cfff0cf86TrackerPlus|r  |cffb0a99cSetup|r")
	title:SetPoint("CENTER", 10, 0)
	local logo = bar:CreateTexture(nil, "ARTWORK")
	logo:SetTexture(FILES .. "MapPin")
	logo:SetSize(22, 22)
	logo:SetPoint("RIGHT", title, "LEFT", -6, 0)
	f.version = kit.text(bar, "GameFontHighlightSmall", 1, C.subLabel)
	f.version:SetPoint("LEFT", 12, 0)
	f.version:SetText(version() ~= "" and "v" .. version() or "")
	local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -3, -4)
	close:HookScript("OnClick", finish)
	-- the trail: a stop per step, its name under it; a click goes there
	local head = CreateFrame("Frame", nil, f)
	head:SetPoint("TOPLEFT", bar, "BOTTOMLEFT")
	head:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT")
	kit.solid(head, "BACKGROUND", T and T.C.card or C.window):SetAllPoints()
	local headLine = kit.solid(head, "BORDER", C.panelEdge)
	headLine:SetPoint("BOTTOMLEFT"); headLine:SetPoint("BOTTOMRIGHT"); headLine:SetHeight(1)
	f.stops = {}
	local trail = T and T.row(head)
	-- (without the toolkit: a plain dot per step)
	local dots = {}
	local function drawTrail(k)
		local n = #steps
		local size, big = math.floor(26 * k), math.floor(46 * k)
		local w = f:GetWidth() - 4 - 2 * math.floor(18 * k)
		local step = n > 1 and (w - big) / (n - 1) or 0
		if trail then
			local list = {}
			for i, s in ipairs(steps) do
				local state = i < stepIndex and "done" or i == stepIndex and "next" or "todo"
				list[i] = { state = state, icon = state ~= "done" and s.icon or nil }
			end
			trail:Set(list, w, { size = size, nextSize = big, thick = 3 })
			trail:ClearAllPoints()
			trail:SetPoint("TOP", head, "TOP", 0, -8 * k)
		end
		local widest = 0
		local function nameOf(i)
			local b = f.stops[i]
			if not b and steps[i] then
				b = CreateFrame("Button", nil, head)
				b.name = kit.text(b, "GameFontHighlightSmall", 1.05, C.label)
				b.name:SetWordWrap(false)
				b:SetScript("OnClick", function(self) f.show(self.at) end)
				b:SetScript("OnEnter", function(self) if self.at ~= stepIndex then self.name:SetTextColor(1, 1, 1) end end)
				b:SetScript("OnLeave", function(self) self.name:SetTextColor(self.c[1], self.c[2], self.c[3]) end)
				b.at = i
				f.stops[i] = b
				if not trail then dots[i] = kit.circle(b, "ARTWORK"); dots[i]:SetSize(12, 12); dots[i]:SetPoint("TOP", 0, -18) end
			end
			return b
		end
		local had = #f.stops
		for i = 1, n do nameOf(i) end
		-- the player's font and text size, before anything is measured
		if #f.stops > had and kit.refreshFonts then kit.refreshFonts() end
		for i = 1, #f.stops do
			local b = f.stops[i]
			if b then
				b:SetShown(steps[i] ~= nil)
				if steps[i] then
					b:SetFrameLevel((head:GetFrameLevel() or 1) + 6)
					b:SetSize(math.max(step, 20), TRAIL_H * k - 8)
					b:ClearAllPoints()
					b:SetPoint("TOP", head, "TOPLEFT", (f:GetWidth() - 4 - w) / 2 + big / 2 + (i - 1) * step, -4)
					b.c = i == stepIndex and (T and T.C.done or C.gold) or i < stepIndex and C.label or C.subLabel
					b.name:SetTextColor(b.c[1], b.c[2], b.c[3])
					b.name:SetText(steps[i].name)
					b.name:SetScale(1)
					b.name:ClearAllPoints()
					b.name:SetPoint("BOTTOM", 0, 4)
					widest = math.max(widest, tonumber(b.name:GetStringWidth()) or 0)
					if dots[i] then kit.paint(dots[i], i <= stepIndex and C.on or C.off) end
				end
			end
		end
		-- the names stay beside each other at every text size
		if step > 0 and widest > step - 4 and f.stops[1].name.SetScale then
			for i = 1, n do f.stops[i].name:SetScale(math.max((step - 4) / widest, 0.6)) end
		end
	end
	-- the step
	f.stepTitle = kit.text(f, "GameFontHighlightLarge", 1.45, C.gold)
	f.stepTitle:SetJustifyH("LEFT")
	f.stepTitle:SetWordWrap(false)
	f.place = kit.text(f, "GameFontHighlight", 1.1, C.subLabel)
	f.stepText = kit.text(f, "GameFontHighlight", 1, C.label)
	f.stepText:SetJustifyH("LEFT")
	f.stepText:SetJustifyV("TOP")
	f.stepText:SetWordWrap(true)
	-- its sample
	local art = CreateFrame("Frame", nil, f)
	f.art = art
	if art.SetClipsChildren then art:SetClipsChildren(true) end
	kit.solid(art, "BACKGROUND", { 0.043, 0.035, 0.027 }, 1, -8):SetAllPoints()
	local picture = T and T.picture(art)
	if picture then picture:SetAllPoints(); picture:SetAlpha(0.6) end
	local artEdge = CreateFrame("Frame", nil, art)
	artEdge:SetAllPoints()
	kit.border(artEdge, C.edge, 1, "BORDER")
	local canvases = {}
	-- draws a step's sample the first time it is seen; nil: the step has none
	local function canvasOf(s)
		local c = canvases[s.key]
		if c then return c end
		c = CreateFrame("Frame", nil, art)
		c:SetSize(ART_W, ART_H)
		c:SetPoint("CENTER")
		c:SetFrameLevel((art:GetFrameLevel() or 1) + 4)
		artEdge:SetFrameLevel((art:GetFrameLevel() or 1) + 12)
		c.groups = {}
		canvases[s.key] = c
		local pen = makePen(kit, c)
		local function group(draw, n)
			pen.group, pen.n = CreateFrame("Frame", nil, c), n
			pen.group:SetAllPoints()
			local ok, err = pcall(draw, pen)
			if not ok then geterrorhandler()(err) end
			return pen.group
		end
		if BASE[s.key] then group(BASE[s.key]) end
		for n, def in ipairs(s.rows) do
			local draw = NEW[s.key] and NEW[s.key][def.key] or DRAW[def.key]
			if draw then c.groups[n] = group(draw, n) end
		end
		if #s.rows == 0 and T then
			-- the first and the last stop: the addon's sign on a trail
			group(function(p)
				p:tex("MapPin", ART_W / 2 - 44, 14, 88, 88)
				p:trail(ART_W / 2 - 210, 118, 420, 9, s.final and 9 or 4)
			end)
		end
		return c
	end
	local function drawSample(s, k, w, h)
		for _, c in pairs(canvases) do c:Hide() end
		art:SetSize(w, h)
		if picture then picture:SetPlace(s.place) end
		local c = canvasOf(s)
		c:SetScale(math.min(w / ART_W, h / ART_H))
		for n, g in pairs(c.groups) do
			local def = s.rows[n]
			g:SetShown(def ~= nil and def.get() and true or false)
		end
		c:Show()
	end
	f.rows = {}
	local function paintRow(r)
		local on = r.def and r.def.get()
		kit.paint(r.disc, on and HEAD or C.off)
		local c = on and { 0.1, 0.07, 0.05 } or C.subLabel
		r.number:SetTextColor(c[1], c[2], c[3])
		local s = steps[stepIndex]
		local c2 = canvases[s.key]
		if c2 and c2.groups[r.n] then c2.groups[r.n]:SetShown(on and true or false) end
	end
	for i = 1, MAX_ROWS do
		local r = CreateFrame("Frame", nil, f)
		r.n = i
		r.line = kit.solid(r, "BORDER", C.panelEdge)
		r.line:SetPoint("TOPLEFT"); r.line:SetPoint("TOPRIGHT"); r.line:SetHeight(1)
		r.disc = kit.circle(r, "ARTWORK")
		r.disc:SetPoint("LEFT", 0, 0)
		r.number = kit.text(r, "GameFontHighlightSmall", 1.1, C.value)
		r.number:SetPoint("CENTER", r.disc, "CENTER")
		r.number:SetShadowOffset(0, 0)
		r.number:SetText(i)
		r.label = kit.text(r, "GameFontHighlight", 1.05, C.value)
		r.label:SetJustifyH("LEFT")
		r.label:SetWordWrap(true)
		r.help = kit.text(r, "GameFontDisableSmall", 1.1, C.subLabel)
		r.help:SetJustifyH("LEFT")
		r.help:SetWordWrap(true)
		if r.help.SetMaxLines then r.help:SetMaxLines(2) end
		r.switch = kit.makeSwitch(r, 22, function() return r.def and r.def.get() end, function(v)
			if r.def then
				local ok, err = pcall(r.def.set, v)
				if not ok then geterrorhandler()(err) end
				if api.refreshConfig then api.refreshConfig() end
				paintRow(r)
			end
		end)
		r.switch:SetPoint("RIGHT", 0, 0)
		f.rows[i] = r
	end
	-- buttons
	f.skip = kit.makeButton(f, "Skip setup", 110, finish)
	f.next = kit.makeButton(f, "Next", 110, function()
		if steps[stepIndex] and steps[stepIndex].final then finish() return end
		f.show(stepIndex + 1)
	end)
	if f.next.setGold then f.next.setGold(true) end
	f.back = kit.makeButton(f, "Back", 80, function() f.show(stepIndex - 1) end)
	f.settings = kit.makeButton(f, "Open settings", 130, function()
		finish()
		if api.openConfigTab then api.openConfigTab("main") end
	end)
	-- the RestedXP step: the guide window (Objectives/features/Onboarding.lua)
	f.guide = kit.makeButton(f, "Choose a guide", 130, function()
		local g = guide()
		if g and g.showWelcome then call(g.showWelcome) end
	end)

	f.show = function(i)
		stepIndex = math.min(math.max(i, 1), #steps)
		local s = steps[stepIndex]
		local k = kit.ts and kit.ts() or 1
		f:SetSize(WIN_W * k, WIN_H * k)
		-- a small screen: the whole window gets smaller
		local room = (UIParent:GetHeight() or 768) - 20
		f:SetScale(math.min(1, math.max(room / (WIN_H * k), 0.5)))
		head:SetHeight(TRAIL_H * k)
		drawTrail(k)
		local pad = math.floor(PAD * k)
		local inside = WIN_W * k - 2 * pad
		local y = 2 + BAR_H + TRAIL_H * k + 12 * k
		f.stepTitle:ClearAllPoints()
		f.stepTitle:SetPoint("TOPLEFT", pad, -y)
		f.stepTitle:SetText(s.title)
		f.place:ClearAllPoints()
		f.place:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", -pad, -(y + (f.stepTitle:GetStringHeight() or 20)))
		f.place:SetText(("|cfff0c060%d|r of %d"):format(stepIndex, #steps))
		y = y + (f.stepTitle:GetStringHeight() or 20) + 4 * k
		f.stepText:SetWidth(inside)
		f.stepText:SetHeight(0)
		f.stepText:SetText(s.text or "")
		f.stepText:ClearAllPoints()
		local textH = f.stepText:GetStringHeight() or 14
		local rowsH = math.max(#s.rows * ROW_H * k, 0)
		local bottom = (WIN_H - FOOT_H) * k
		if #s.rows > 0 then
			f.stepText:SetPoint("TOPLEFT", pad, -y)
			y = y + textH + 8 * k
		else -- the first and the last stop: the words stand under the picture
			rowsH = 150 * k
			f.stepText:SetPoint("TOPLEFT", pad, -(bottom - rowsH + 14 * k))
		end
		art:ClearAllPoints()
		art:SetPoint("TOPLEFT", pad, -y)
		drawSample(s, k, inside, math.max(bottom - rowsH - y - 6 * k, 60))
		y = bottom - rowsH
		for n, r in ipairs(f.rows) do
			local def = s.rows[n]
			r.def = def
			if def then
				r:SetSize(inside, ROW_H * k)
				r:ClearAllPoints()
				r:SetPoint("TOPLEFT", pad, -y)
				r.disc:SetSize(21 * k, 21 * k)
				r.label:SetText(def.label)
				r.label:ClearAllPoints()
				r.label:SetPoint("LEFT", 32 * k, 0)
				r.label:SetWidth(222 * k)
				r.help:SetText(def.help or "")
				r.help:ClearAllPoints()
				r.help:SetPoint("LEFT", 264 * k, 0)
				r.help:SetWidth(inside - 264 * k - 56)
				r.line:SetShown(n > 1)
				r.switch.redraw()
				paintRow(r)
				r:Show()
				y = y + ROW_H * k
			else r:Hide() end
		end
		-- the buttons
		f.back:SetShown(stepIndex > 1)
		local after = steps[stepIndex + 1]
		f.next:SetText(s.final and "Finish" or stepIndex == 1 and "Start" or after and "Next: " .. after.name or "Next")
		f.skip:SetShown(not s.final)
		f.settings:SetShown(s.final and true or false)
		f.guide:SetShown(s.guide and true or false)
		local function fit(b, least)
			local fs = b.GetFontString and b:GetFontString()
			b:SetSize(math.max(least * k, (fs and fs:GetStringWidth() or 60) + 28 * k), 28 * k)
			b:ClearAllPoints()
			return b
		end
		fit(f.skip, 100):SetPoint("BOTTOMLEFT", pad, 15 * k)
		fit(f.next, 110):SetPoint("BOTTOMRIGHT", -pad, 15 * k)
		fit(f.back, 76):SetPoint("RIGHT", f.next, "LEFT", -8, 0)
		fit(f.settings, 120):SetPoint("RIGHT", f.back, "LEFT", -8, 0)
		fit(f.guide, 120):SetPoint("RIGHT", f.back, "LEFT", -8, 0)
	end
	f:Hide()
	-- 3.3.4: Escape closes it too, and it came back at each login. (Alt-Z also fires OnHide: the window itself is then
	-- still shown.)
	f:SetScript("OnHide", function(self) if not self:IsShown() then finish() end end)
	return f
end

-- force: opened by hand (/qt setup, the button); otherwise only when not done for this version yet
function api.showSetup(force)
	local d = db()
	if not d then return end
	if not force and (tonumber(d.setupDone) or 0) >= SETUP_VERSION then return end
	if InCombatLockdown and InCombatLockdown() then
		if force then DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99ForeverTrackerPlus|r the setup opens after combat.") end
		local wait = CreateFrame("Frame")
		wait:RegisterEvent("PLAYER_REGEN_ENABLED")
		wait:SetScript("OnEvent", ftpTimed("Tracker/Setup", function(self) self:UnregisterAllEvents(); api.showSetup(force) end))
		return
	end
	if not frame and not build() then return end
	steps = buildSteps(not force and (tonumber(d.setupDone) or 0) == 3)
	frame.show(1)
	frame:Show()
	if PlaySound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPEN then (root.playSound or pcall)(PlaySound, SOUNDKIT.IG_MAINMENU_OPEN) end
end

ns.onLogin[#ns.onLogin + 1] = function()
	C_Timer.After(4, function() api.showSetup(false) end)
end
