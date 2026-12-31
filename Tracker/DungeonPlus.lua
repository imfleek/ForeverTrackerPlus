-- 3.2 Dungeon card extras (lines under the card's instance line, Dungeon.lua):
--   Splits (db.dungeonSplits): a chat line with each boss's kill time from the run's start (ENCOUNTER_END with
--     success), with your best for that boss in that instance (ForeverTrackerPlusDB.splitLog[instance][boss]).
--     3.2.6 (user): the run line and the "Quests here" line are no longer on the card.
--     A run starts when you enter the instance; it goes on when you come back to the same one within 30 minutes.
--   Who has which quest for this dungeon (Questie's zone of the quest is the dungeon), from Party.lua (our party
--     messages, Questie's party sync, IsUnitOnQuest): only for the Share line now.
--   Share (db.dungeonShare): "Share N quests": every quest of yours for this dungeon that can be shared, one after the
--     other. /qt share: every quest in your log that can be shared.
--   Boss abilities (db.dungeonAbilities): the next boss not killed this run, with its main abilities from the
--     Encounter Journal (hover). Nothing when the client has no journal for the instance.
-- CONSTRAINT: EJ_GetEncounterInfoByIndex, EJ_GetEncounterInfo, EJ_GetSectionInfo and QuestLogPushQuest are old
-- globals (not in the Forever ledger); C_EncounterJournal.GetInstanceForGameMap / GetSectionInfo are. All are
-- checked at run time.
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api
local db

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function say(text) DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99ForeverTrackerPlus|r " .. text) end
local function g(name) local fn = rawget(_G, name); return type(fn) == "function" and fn or nil end
local function clock(sec)
	if api.statsClock then return api.statsClock(sec) end
	sec = math.floor(tonumber(sec) or 0)
	return ("%d:%02d"):format(math.floor(sec / 60), sec % 60)
end

---------------------------------------------------------------------------------------------------------------------
-- The run and its splits
---------------------------------------------------------------------------------------------------------------------
-- a kill: { boss, seconds from the start, your best for that boss before this kill (nil: none) }
local run -- { key, name, start, left, kills = { { boss, t, best } }, wall, money, npcs = { [npcID] = t } }
local RESUME = 30 * 60
-- 3.2.6 (our own dungeon card, no DungeonJournal): the run is kept in db.dungeonRunSave, so a /reload or a logout
-- inside keeps its time, kills and gold. GetTime() starts again with the game, so the start is also kept as a clock
-- time (wall); a run read back gets its GetTime() start from it.
-- 3.3.4: whose run it is (char) and when you were last in it (seen, also each second, DungeonRuns.lua): after a logout
-- inside, the run came back days later, or on another character
local function whoAmI() return api.playerKey and api.playerKey() or nil end
local function saveRun()
	if run then run.char, run.seen = run.char or whoAmI(), time and time() or nil end
	if db then db.dungeonRunSave = run end
end
local function restore(key)
	local s = db and type(db.dungeonRunSave) == "table" and db.dungeonRunSave
	if not (s and s.key == key and type(s.wall) == "number" and time) then return nil end
	local now = time()
	if s.leftWall and s.wasReset or now - (s.leftWall or tonumber(s.seen) or s.wall) >= RESUME then return nil end
	if s.char and s.char ~= whoAmI() then return nil end
	s.start = GetTime() - (now - s.wall)
	if s.leftWall then
		local away = math.max(now - s.leftWall, 0)
		if s.leftDead then s.corpse = (s.corpse or 0) + away else s.outside = (s.outside or 0) + away end
	end
	s.left, s.leftWall, s.leftDead = nil, nil, nil
	s.kills = type(s.kills) == "table" and s.kills or {}
	s.npcs = type(s.npcs) == "table" and s.npcs or {}
	s.money = tonumber(s.money) or 0
	return s
end
local function inside()
	if api.dungeonInstance then return api.dungeonInstance() end -- (all three values: kind, name, id)
end
local function onEnter()
	local kind, name, id = inside()
	if not kind then
		if run and not run.left then
			run.left = GetTime()
			run.leftWall = time and time() or nil
			run.leftDead = UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") and true or nil
			if api.dungeonRunLeft then pcall(api.dungeonRunLeft, run) end -- 3.2: the summary and history (DungeonRuns.lua)
		end
		return
	end
	local key = tostring(id or name or "?")
	if run and run.key == key and (not run.left or (not run.wasReset and GetTime() - run.left < RESUME)) then
		if run.left then
			local away = math.max(GetTime() - run.left, 0)
			if run.leftDead then run.corpse = (run.corpse or 0) + away else run.outside = (run.outside or 0) + away end
		end
		local wasOut = run.left ~= nil
		run.left, run.leftWall, run.leftDead = nil, nil, nil
		saveRun()
		if wasOut and api.dungeonRunBack then pcall(api.dungeonRunBack, run) end
		return
	end
	local back = not run and restore(key)
	if back then
		run = back; saveRun()
		if api.dungeonRunBack then pcall(api.dungeonRunBack, run) end
		return
	end
	run = { key = key, name = name or "?", start = GetTime(), kills = {}, wall = time and time() or nil, money = 0, npcs = {} }
	saveRun()
	if api.dungeonRunStarted then pcall(api.dungeonRunStarted, run) end
end
-- 3.3.4 (user: "When I exit dungeon and reset instances, the dungeon card did not reset when re-entering"): the game said
-- this dungeon was reset (InstanceCap.lua): the next time you go in is a new run. A reset while you are inside counts
-- only once you leave. With no run in memory (a /reload outside) the saved one is marked.
local function plainName(s) return type(s) == "string" and (s:lower():gsub("^the%s+", "")) or nil end
function api.dungeonRunWasReset(name)
	local r = run or (db and type(db.dungeonRunSave) == "table" and db.dungeonRunSave) or nil
	if not (r and name and plainName(r.name) == plainName(name)) then return false end
	r.wasReset = true
	return true
end
-- 3.2.6: the Stratholme question: when you go in (once a run); the card's name asks again on a click
local STRAT_SIDE, MARA_SIDE
-- 3.2.6 (user: "When you enter Blackrock Spire, ask if it's a UBRS, LBRS or a Full Run."): Blackrock Spire is one game
-- instance with two wings in our loot data. run.side = "lbrs" / "ubrs": that wing only (api.dungeonRunWing tells
-- LootCore.lua lootHere); "full": both wings' bosses on the card (bossList)
-- 3.2.6 (user: "Do the same for Dire Maul: East, West, North or Full Run."): Dire Maul the same way, three wings
local RUN_WING = { lbrs = "LowerBlackrockSpire", ubrs = "UpperBlackrockSpire",
	dme = "DireMaulEast", dmw = "DireMaulWest", dmn = "DireMaulNorth",
	-- 3.2.6 (user: "Do the same for Scarlet Monestary. Graveyard, Libary, Armory, Cathedral or a Full Run.")
	smg = "ScarletMonasteryGraveyard", sml = "ScarletMonasteryLibrary", sma = "ScarletMonasteryArmory",
	smc = "ScarletMonasteryCathedral" }
-- the wings of each place, in the order a full run shows them
local RUN_GROUP = { brs = { "LowerBlackrockSpire", "UpperBlackrockSpire" },
	dm = { "DireMaulEast", "DireMaulWest", "DireMaulNorth" },
	sm = { "ScarletMonasteryGraveyard", "ScarletMonasteryLibrary", "ScarletMonasteryArmory", "ScarletMonasteryCathedral" } }
local GROUP_OF = {}
for g, keys in pairs(RUN_GROUP) do for _, k in ipairs(keys) do GROUP_OF[k] = g end end
local function groupOf(key) return GROUP_OF[key] end
api.dungeonRunGroup = groupOf
local function isBrs(key) return GROUP_OF[key] == "brs" end
api.dungeonIsBrs = isBrs
function api.dungeonWingOf(side) return RUN_WING[side] end
function api.dungeonRunWing() return run and RUN_WING[run.side] or nil end
-- the boss names a side leaves off the card (for the fade)
local function leftOff(side)
	local out = {}
	if side == "live" or side == "undead" then
		for name, s in pairs(STRAT_SIDE) do if s ~= side then out[name] = true end end
	elseif side == "purple" or side == "orange" then
		for name, s in pairs(MARA_SIDE) do if s ~= side then out[name] = true end end
	elseif RUN_WING[side] then
		local d = ns.lootData and ns.lootData.instances
		local keepKey = RUN_WING[side]
		local kept = {}
		for _, b in ipairs(d and d[keepKey] and d[keepKey].bosses or {}) do kept[b.name] = true end
		for _, k in ipairs(RUN_GROUP[GROUP_OF[keepKey]] or {}) do
			if k ~= keepKey then
				for _, b in ipairs(d and d[k] and d[k].bosses or {}) do if not kept[b.name] then out[b.name] = true end end
			end
		end
	end
	return out
end
local function stratSet(side)
	if not run then return end
	run.side = side
	saveRun()
	local function lay() if api.applyLayout then api.applyLayout() end end
	-- 3.2.6 (user: "Add the fade animation."): the other side's bosses fade out first (Animations.lua animStratFade)
	if side ~= "full" and api.animStratFade and api.dungeonBossPortraits then
		api.animStratFade(api.dungeonBossPortraits(leftOff(side)), lay)
	else
		lay()
	end
end
api.dungeonSetStratSide = stratSet
function api.dungeonStratSide() return run and run.side or nil end
-- the run question: Stratholme (Live / Undead / Full Run) or Blackrock Spire (LBRS / UBRS / Full Run)
local ASK = {
	strat = { popup = "FTP_STRAT_RUN", text = "Stratholme: which run are you doing?|n|nThe dungeon card shows that side's bosses.",
		b1 = "Live", s1 = "live", b2 = "Undead", s2 = "undead" },
	brs = { popup = "FTP_BRS_RUN", text = "Blackrock Spire: which run are you doing?|n|nThe dungeon card shows that part's bosses.",
		b1 = "LBRS", s1 = "lbrs", b2 = "UBRS", s2 = "ubrs" },
	-- 3.2.6 (user: "Do the same for Maraudon: Purple, Orange or Full Run.")
	mara = { popup = "FTP_MARA_RUN", text = "Maraudon: which run are you doing?|n|nThe dungeon card shows that side's bosses.",
		b1 = "Purple", s1 = "purple", b2 = "Orange", s2 = "orange" },
	-- four answers: the game's popup has three buttons, so our own small window (askBox)
	dm = { text = "Dire Maul: which run are you doing?|n|nThe dungeon card shows that part's bosses.",
		choices = { { "East", "dme" }, { "West", "dmw" }, { "North", "dmn" }, { "Full Run", "full" } } },
	sm = { text = "Scarlet Monastery: which run are you doing?|n|nThe dungeon card shows that wing's bosses.",
		choices = { { "Graveyard", "smg" }, { "Library", "sml" }, { "Armory", "sma" }, { "Cathedral", "smc" }, { "Full Run", "full" } } },
}
local ASK_MAX = 5 -- the most answers our window has buttons for
local askBox
local function askOwn(a)
	if not CreateFrame then return false end
	if not askBox then
		local f = CreateFrame("Frame", "ForeverTrackerPlusRunAsk", UIParent, "BackdropTemplate")
		f:SetSize(360, 110)
		f:SetPoint("TOP", UIParent, "TOP", 0, -135)
		f:SetFrameStrata("DIALOG")
		f:EnableMouse(true)
		if f.SetBackdrop then
			f:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
				edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", tile = true, tileSize = 32, edgeSize = 32,
				insets = { left = 11, right = 12, top = 12, bottom = 11 } })
		end
		f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		f.text:SetPoint("TOP", 0, -20)
		f.text:SetWidth(320)
		f.buttons = {}
		for i = 1, ASK_MAX do
			local btn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
			btn:SetSize(76, 22)
			btn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 18 + (i - 1) * 82, 16)
			btn:SetScript("OnClick", function(self)
				f:Hide()
				if self.side then stratSet(self.side) end
			end)
			f.buttons[i] = btn
		end
		f:Hide()
		askBox = f
	end
	askBox.text:SetText(a.text)
	-- as wide as its buttons (76 px each, 6 px apart, 18 px each side; 360 at least)
	askBox:SetWidth(math.max(360, 36 + #a.choices * 82 - 6))
	if askBox.text.SetWidth then askBox.text:SetWidth(math.max(320, #a.choices * 82 - 6)) end
	for i, btn in ipairs(askBox.buttons) do
		local c = a.choices[i]
		btn.side = c and c[2]
		btn:SetText(c and c[1] or "")
		if c then btn:Show() else btn:Hide() end
	end
	askBox:Show()
	return true
end
api.dungeonRunAskBox = function() return askBox end -- (tests)
local function askOld(a)
	if a.choices then return askOwn(a) end
	if not (a and StaticPopupDialogs and StaticPopup_Show) then return false end
	StaticPopupDialogs[a.popup] = StaticPopupDialogs[a.popup] or {
		text = a.text, button1 = a.b1, button2 = a.b2, button3 = "Full Run",
		OnAccept = function() stratSet(a.s1) end,
		OnCancel = function(_, _, reason) if reason == "clicked" then stratSet(a.s2) end end,
		OnAlt = function() stratSet("full") end,
		timeout = 0, whileDead = true, hideOnEscape = false, preferredIndex = 3,
	}
	StaticPopup_Show(a.popup)
	return true
end
-- 3.2.6 (user: "Put the prompt that asks what type of run it is into the Dungeon Card"): asked on the card
-- (Dungeon.lua api.dungeonCardAsk); in its own window only when the card cannot show it
local function ask(kind)
	local a = ASK[kind]
	if not a then return false end
	if askBox and askBox:IsShown() then askBox:Hide() end
	local choices = a.choices or { { a.b1, a.s1 }, { a.b2, a.s2 }, { "Full Run", "full" } }
	if api.dungeonCardAsk and api.dungeonCardAsk({ text = "Which run are you doing?", choices = choices,
		pick = stratSet, fallback = function() askOld(a) end }) then
		return true
	end
	return askOld(a)
end
function api.dungeonAskStrat() return ask("strat") end
function api.dungeonAskBrs() return ask("brs") end
function api.dungeonAskDm() return ask("dm") end
function api.dungeonAskSm() return ask("sm") end
function api.dungeonAskMara() return ask("mara") end
-- the question this place asks ("strat", "brs" or nil)
local function askKind()
	local key = api.lootHere and api.lootHere()
	if key == "Stratholme" then return "strat" end
	if key == "Maraudon" then return "mara" end
	return groupOf(key)
end
api.dungeonRunKind = askKind -- (the card's menu: "Change run type" only where there is one)
function api.dungeonAskRun()
	local kind = askKind()
	return kind and ask(kind) or false
end
local function maybeAskStrat()
	if not (run and run.side == nil and db and db.stratAsk ~= false) then return end
	local kind = askKind()
	if kind then ask(kind) end
end
api.dungeonMaybeAskStrat = maybeAskStrat -- (tests)
local function splitBook(name)
	if not db then return {} end
	db.splitLog = type(db.splitLog) == "table" and db.splitLog or {}
	db.splitLog[name] = type(db.splitLog[name]) == "table" and db.splitLog[name] or {}
	return db.splitLog[name]
end
local struck -- 3.2: { name, at } the boss just killed (struck through on the card)
-- 3.2.6: killed this run, by its name (the encounter's) or its NPC ID (the combat log)
local savedDead = {} -- 3.3.4: dead in your raid lock from before this run (InstanceCap.lua), by our names
local function killedNow(name, npc)
	if not run then return false end
	if type(npc) == "number" and run.npcs and run.npcs[npc] then return true end
	if type(name) == "string" then
		for _, k in ipairs(run.kills) do if k[1] == name then return true end end
	end
	return false
end
local function killed(name, npc)
	return killedNow(name, npc) or (run ~= nil and type(name) == "string" and savedDead[run.key .. "|" .. name] == true)
end
api.dungeonRunKilled = killed
-- dead in your raid lock from before this run (the card's lock badge)
function api.dungeonRunSaved(name, npc) return killed(name, npc) and not killedNow(name, npc) end
-- how you stand against your best: seconds at your last kill that had one (under 0: ahead), or nil
-- 3.3.4: live: once the time your best run needed for the next boss is over, you are behind by what is over it. The next
-- boss: the earliest of your best times after the latest one you killed (a boss you passed by does not count)
function api.dungeonPace()
	if not run then return nil end
	local at
	for i = #run.kills, 1, -1 do
		local k = run.kills[i]
		if tonumber(k[3]) then at = k[2] - k[3] break end
	end
	if run.cleared or run.left or not run.start then return at end
	local book, late, next = splitBook(run.name), -1, nil
	for boss, best in pairs(book) do if killedNow(boss) and tonumber(best) and best > late then late = best end end
	-- (a kill moves its best time down when it was faster: the old one is with the kill)
	for _, k in ipairs(run.kills) do if tonumber(k[3]) and k[3] > late then late = k[3] end end
	for boss, best in pairs(book) do
		if tonumber(best) and best > late and not killedNow(boss) and (not next or best < next) then next = best end
	end
	local over = next and GetTime() - run.start - next
	if over and over > 0 and (not at or over > at) then return over end
	return at
end
function api.dungeonSavedRefresh()
	savedDead = {}
	local kind, name, id = inside()
	if not (kind and run and api.savedBossKills) then return end
	for boss in pairs(api.savedBossKills(name, id, api.dungeonBossList and api.dungeonBossList())) do
		savedDead[run.key .. "|" .. boss] = true
	end
end
-- the bosses of this instance (our loot data; else the Encounter Journal): { name, npc, rare }
-- 3.2.6: an entry marked notBoss (Henry Stern: kept for its items in the loot window) is left out; Trash goes last
-- (user: "Trash should be the last \"boss\" on the dungeon card")
local function isTrash(b) return b.name == "Trash" or b.name == "Trash Mobs" end
api.dungeonIsTrash = isTrash
-- 3.2.6 (user: "When entering Stratholme, ask if the user is doing Live, Undead or a Full Run. Display the dungeon card
-- accordingly."): the side of each Stratholme boss (Live: the main gate, the Scarlet side; Undead: the service gate,
-- Baron Rivendare's side). A boss not listed shows in every run. run.side = "live", "undead" or "full".
STRAT_SIDE = {
	["Skul"] = "live", ["Stratholme Courier"] = "live", ["Ezra Grimm"] = "live", ["Hearthsinger Forresten"] = "live",
	["The Unforgiven"] = "live", ["Postmaster Malown"] = "live", ["Timmy the Cruel"] = "live",
	["Malor the Zealous"] = "live", ["Crimson Hammersmith"] = "live", ["Cannon Master Willey"] = "live",
	["Archivist Galford"] = "live", ["Balnazzar"] = "live", ["Sothos and Jarien's Heirlooms - Tier 0.5 Sets"] = "live",
	["Balzaphon"] = "live",
	["Magistrate Barthilas"] = "undead", ["Stonespine"] = "undead", ["Baroness Anastari"] = "undead",
	["Black Guard Swordsmith"] = "undead", ["Nerub'enkan"] = "undead", ["Maleki the Pallid"] = "undead",
	["Ramstein the Gorger"] = "undead", ["Baron Rivendare"] = "undead",
}
api.dungeonStratSides = STRAT_SIDE -- (tests)
-- 3.2.6 (user: "Do the same for Maraudon: Purple, Orange or Full Run."): Purple: Foulspore Cavern (the west side);
-- Orange: the Wicked Grotto (the east side). The inner bosses (Earth Song Falls: Celebras to Princess Theradras), the
-- other Khans and the rest show in every run. run.side = "purple", "orange" or "full".
MARA_SIDE = {
	["Lord Vyletongue"] = "purple", ["Meshlok the Harvester"] = "purple", ["Maraudos"] = "purple",
	["Noxxion"] = "orange", ["Razorlash"] = "orange", ["Veng"] = "orange", -- (the Khans' sides: the user's)
}
api.dungeonMaraSides = MARA_SIDE -- (tests)
local SIDES = { Stratholme = { map = STRAT_SIDE, live = true, undead = true },
	Maraudon = { map = MARA_SIDE, purple = true, orange = true } }
local function sideOk(key, b)
	local s = SIDES[key]
	if not (s and run and s[run.side]) then return true end
	local side = s.map[b.name]
	return not side or side == run.side
end
-- 3.2.6 (user: "Don't show scourge invasion bosses when that event is not active."): an event boss (BossNotes.lua)
-- only while its event is on (api.dungeonEventOn), or once it was killed this run
local function eventOk(b)
	local note = api.bossNote and api.bossNote(b)
	if not (note and note.event) then return true end
	if api.dungeonEventOn and api.dungeonEventOn(note) then return true end
	return run ~= nil and ((b.npc and run.npcs and run.npcs[b.npc]) and true or false)
end
local function bossList()
	local key, e = (api.lootHere or function() end)()
	if e then
		local out, trash = {}, {}
		local bosses = e.bosses
		-- 3.2.6: a full Blackrock Spire or Dire Maul run: every wing, in RUN_GROUP's order; a name in more than one
		-- (Trash) once
		local d = ns.lootData and ns.lootData.instances
		local group = RUN_GROUP[groupOf(key) or ""]
		if group and run and run.side == "full" and d then
			bosses = {}
			local seen = {}
			for _, k in ipairs(group) do
				for _, b in ipairs(d[k] and d[k].bosses or {}) do
					if not seen[b.name] then seen[b.name] = true; bosses[#bosses + 1] = b end
				end
			end
		end
		for _, b in ipairs(bosses) do
			if not b.notBoss and sideOk(key, b) and eventOk(b) then
				if isTrash(b) then trash[#trash + 1] = b else out[#out + 1] = b end
			end
		end
		for _, b in ipairs(trash) do out[#out + 1] = b end
		return out
	end
	local out = {}
	for _, x in ipairs(api.dungeonEncounters and api.dungeonEncounters() or {}) do out[#out + 1] = { name = x.name } end
	return out
end
api.dungeonBossList = bossList
local function countsForClear(b)
	if isTrash(b) then return false end
	if api.bossCounts then return api.bossCounts(b) end
	return not b.rare
end
-- how many bosses a clear needs (DungeonRuns.lua: "8 of 10")
function api.dungeonBossTotal()
	local n = 0
	for _, b in ipairs(bossList()) do if countsForClear(b) then n = n + 1 end end
	return n
end
-- every boss (not the rares) killed
local function allKilled(isDead)
	local list, any = bossList(), false
	for _, b in ipairs(list) do
		-- 3.2.6: summoned and event bosses do not count either (BossNotes.lua)
		-- 3.3.4: nor does the Trash entry: it never dies, so almost no dungeon was ever cleared
		if countsForClear(b) then
			any = true
			if not (isDead or killed)(b.name, b.npc) then return false end
		end
	end
	return any
end
-- 3.2.6 (user: the data compare, "6"): the encounter ID gives our boss's English name and NPC ID, so a kill counts
-- in every language and when the fight's name is not the boss's; the other bosses of the fight count too
local function encounterOf(id)
	local d = ns.lootData
	if type(id) ~= "number" or isSecret(id) or not (d and type(d.encounters) == "table") then return nil end
	return d.encounters[id]
end
api.dungeonEncounterOf = encounterOf -- (tests)
local function onEncounterEnd(encID, bossName, _, _, success, npc)
	local enc = encounterOf(encID)
	local more = false -- 3.3.14: this fight marked other entries dead
	if enc then
		bossName, npc = enc[1], npc or enc.npc
		if run and (success == 1 or success == true) then
			for _, other in ipairs(enc.also or {}) do
				if not killedNow(other) then run.kills[#run.kills + 1] = { other, GetTime() - run.start }; more = true end
			end
		end
	end
	if not run or isSecret(bossName) or type(bossName) ~= "string" then return end
	if success ~= 1 and success ~= true then return end
	if killedNow(bossName, npc) then
		-- 3.3.14: its death came first; the others of the fight may have been the last ones needed
		if more then
			saveRun()
			if not run.cleared and allKilled(killedNow) then
				run.cleared = true
				if api.dungeonCardKill then pcall(api.dungeonCardKill, bossName, true) end
			end
		end
		return
	end
	local t = GetTime() - run.start
	local book = splitBook(run.name)
	local best = tonumber(book[bossName])
	-- (3.3.4: the best is kept with the kill, for the pace on the card and the run summary: the book has the new one soon)
	run.kills[#run.kills + 1] = { bossName, t, best }
	if type(npc) == "number" then run.npcs = run.npcs or {}; run.npcs[npc] = math.floor(t + 0.5) end
	saveRun()
	-- 3.2 (user): faster than your best: "NEW BEST" on the card (Dungeon.lua, Animations.lua animNewBest)
	if best and t < best and api.dungeonCardNewBest then
		pcall(api.dungeonCardNewBest, ("NEW BEST  -%s"):format(clock(best - t)))
	end
	if db.dungeonSplits ~= false then
		local diff = best and (t - best) or nil
		say(("%s: %s%s"):format(bossName, clock(t), diff and ("  (best %s, %s%s)"):format(clock(best),
			diff <= 0 and "|cff44ff44-" or "|cffff6644+", clock(math.abs(diff)) .. "|r") or "  (first time)"))
	end
	if not best or t < best then book[bossName] = math.floor(t + 0.5) end
	-- 3.2 (user): the killed boss's portrait turns over with a check; the last boss: the card says CLEARED (Dungeon.lua)
	if api.dungeonCardKill then
		local cleared = allKilled()
		-- (a raid you went on with is not a full run: no best time from it)
		if cleared and allKilled(killedNow) then run.cleared = true end
		pcall(api.dungeonCardKill, bossName, cleared and true or false)
	end
	-- 3.2 (user): the "Next:" line keeps the killed boss for a moment while a red line strikes it through
	if api.animOn and api.animOn("strike") then
		struck = { name = bossName, at = GetTime() }
		if C_Timer and C_Timer.After then
			C_Timer.After(1.3, function() struck = nil; if api.applyLayout then api.applyLayout() end end)
		end
	end
	if api.applyLayout then api.applyLayout() end
end
api.dungeonRunForTests = function() return run end
-- 3.2.6: the run for the card (time, gold, kills) and its reset button
function api.dungeonRunInfo() return run end
function api.dungeonRunReset()
	local kind, name, id = inside()
	if not kind then return end
	run = { key = tostring(id or name or "?"), name = name or "?", start = GetTime(), kills = {},
		wall = time and time() or nil, money = 0, npcs = {} }
	saveRun()
	if api.dungeonRunStarted then pcall(api.dungeonRunStarted, run) end
	if api.lootChanged then api.lootChanged() end
	if api.applyLayout then api.applyLayout() end
end
-- a boss (or a rare) died: the UNIT_DIED event with its NPC ID, for bosses with no encounter (rares, some
-- Forever bosses). Only an NPC of this instance's list counts.
-- 3.2.6 (user picked, an idea from DungeonJournal's run log): any other hostile NPC that dies is trash, counted.
local HOSTILE = 0x40 -- COMBATLOG_OBJECT_REACTION_HOSTILE
-- 3.2.6 fix (user's error: ADDON_ACTION_FORBIDDEN): an addon may not register COMBAT_LOG_EVENT_UNFILTERED on Forever
-- (Rares.lua, Journal.lua). Deaths now come from the UNIT_DIED event (only the GUID); a mob is hostile when we saw it
-- as hostile (a nameplate, your target or mouseover: UnitReaction 1 to 3), kept while inside.
local hostileSeen, hostileCount = {}, 0
local function noteUnit(unit)
	if type(unit) ~= "string" or not (UnitGUID and UnitReaction) then return end
	local okG, guid = pcall(UnitGUID, unit)
	if not okG or type(guid) ~= "string" or isSecret(guid) or hostileSeen[guid] then return end
	local okR, r = pcall(UnitReaction, unit, "player")
	if not okR or type(r) ~= "number" or isSecret(r) or r > 3 then return end
	if hostileCount > 600 then hostileSeen, hostileCount = {}, 0 end
	hostileSeen[guid], hostileCount = true, hostileCount + 1
end
api.dungeonNoteUnit = noteUnit -- (tests)
local function onUnitDied(guid, flags)
	if not run or run.left or type(guid) ~= "string" or isSecret(guid) then return end
	local kind, _, _, _, _, npc = strsplit("-", guid)
	if kind ~= "Creature" and kind ~= "Vehicle" then return end
	npc = tonumber(npc)
	local b = npc and api.lootBossByNpc and api.lootBossByNpc(npc)
	if b then onEncounterEnd(nil, b.name, nil, nil, true, npc) return end
	local hostile
	if type(flags) == "number" and not isSecret(flags) then hostile = math.floor(flags / HOSTILE) % 2 == 1
	else hostile = hostileSeen[guid] == true end
	if hostile then run.trash = (run.trash or 0) + 1 end
	hostileSeen[guid] = nil
end
api.dungeonOnUnitDied = onUnitDied -- (tests)

-- 3.2.6 (user picked, from DungeonJournal's run log): your Need rolls (won or not) and the vendor value of the items you
-- looted, from the loot chat lines (the game's own texts made into patterns, so other languages work too)
local function pattern(fmt, fallback)
	fmt = type(fmt) == "string" and fmt or fallback
	if api.lootLineFormat then fmt = api.lootLineFormat(fmt) end -- (3.3.3: without Forever's "[Loot]" link, LootHistory.lua)
	fmt = fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
	fmt = fmt:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
	return "^" .. fmt .. "$"
end
local P
local function patterns()
	if P then return P end
	P = {
		need = pattern(rawget(_G, "LOOT_ROLL_NEED_SELF"), "You have selected Need for: %s"),
		won = pattern(rawget(_G, "LOOT_ROLL_YOU_WON"), "You won: %s"),
		many = pattern(rawget(_G, "LOOT_ITEM_SELF_MULTIPLE"), "You receive loot: %sx%d."),
		one = pattern(rawget(_G, "LOOT_ITEM_SELF"), "You receive loot: %s."),
	}
	return P
end
local function idOf(link) return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil end
-- 3.2.6 (user: "show auction value too if TradeSkillMaster, or Auctionator is installed"): an item's auction price in
-- copper and the source's name, or nil. TSM first (its public TSM_API), then Auctionator
-- (its public Auctionator.API.v1, the last scanned price). Only their public APIs; nothing of theirs is copied.
-- 3.2.8 (user: "You can use TSM AuctionDB Recent Value, then Market Value as a backup as a auction price source. Add an
-- option to choose between Auctionator or TSM Auction Price source."): TSM gives DBRecent, else DBMarket.
-- (user: "The default choice the addon should use is TSM." / "Default to Auctionator if the user doesn't have TSM
-- installed"): db.auctionSource "tsm" (the default) or "auctionator".
-- A picked source that is not loaded, or that throws an error, falls back to the other one.
local function tsmApi()
	local tsm = rawget(_G, "TSM_API")
	return type(tsm) == "table" and type(tsm.GetCustomPriceValue) == "function" and tsm or nil
end
local function aucApi()
	local auc = rawget(_G, "Auctionator")
	local v1 = type(auc) == "table" and type(auc.API) == "table" and auc.API.v1
	return type(v1) == "table" and type(v1.GetAuctionPriceByItemID) == "function" and v1 or nil
end
-- 3.2.10 (user: "use the most recently updated price source by default, TSM or Auctionator"; then, of TSM's tooltip
-- "TSM AuctionDB 354 auctions (3 Hr 33 Min ago)": "It shows price age."): how old each source's prices are.
--   TSM          the age its tooltip shows: the newest download time of its realm AuctionDB data. TSM has no public
--                call for it, so the data's own "downloadTime=" is read as TSM_AppHelper hands it to TSM's global
--                TSM_APPHELPER_LOAD_DATA (a hook, put on once TradeSkillMaster has loaded, before its AppHelper loads).
--   Auctionator  its last full or browse scan (AUCTIONATOR_SAVEDVARS TimeOfLast*Scan), else the newest day any of a
--                few common items was seen (its public GetAuctionAgeByItemID, in days).
-- db.auctionSource nil or "newest" (the default): the source with the newest prices; an unknown age counts as oldest,
-- and with no age known TSM goes first, as before.
local tsmTime
local function sanitizedRealm(s) return (tostring(s or ""):gsub("[%s'%-]", ""):lower()) end
local function noteTsmData(tag, realm, data)
	if type(tag) ~= "string" or not tag:find("^AUCTIONDB_NON_COMMODITY") or type(data) ~= "string" then return end
	local me = sanitizedRealm(GetRealmName and GetRealmName() or "")
	if me ~= "" and type(realm) == "string" and sanitizedRealm(realm):sub(1, #me) ~= me then return end -- another realm
	local t = tonumber(data:sub(1, 300):match("downloadTime=(%d+)"))
	if t and (not tsmTime or t > tsmTime) then tsmTime = t end
end
api.auctionNoteTsmData = noteTsmData -- (tests)
local tsmHooked = false
local function hookTsm()
	if tsmHooked or type(rawget(_G, "TSM_APPHELPER_LOAD_DATA")) ~= "function" or not hooksecurefunc then return end
	tsmHooked = pcall(hooksecurefunc, "TSM_APPHELPER_LOAD_DATA", noteTsmData) or false
end
do
	local f = CreateFrame and CreateFrame("Frame")
	if f then
		f:RegisterEvent("ADDON_LOADED")
		f:SetScript("OnEvent", function(self, _, name)
			if name == "TradeSkillMaster" then hookTsm() end
			if tsmHooked then self:UnregisterEvent("ADDON_LOADED") end
		end)
	end
	hookTsm()
end
local AGE_ITEMS = { 2589, 2592, 4306, 4338, 14047, 2447, 2770, 2318, 4234, 8170, 2840, 3575 }
local function aucTime()
	local sv = rawget(_G, "AUCTIONATOR_SAVEDVARS")
	local best
	if type(sv) == "table" then
		for _, k in ipairs({ "TimeOfLastGetAllScan", "TimeOfLastReplicateScan", "TimeOfLastBrowseScan" }) do
			local t = tonumber(sv[k])
			if t and (not best or t > best) then best = t end
		end
	end
	local v1 = aucApi()
	if not best and v1 and type(v1.GetAuctionAgeByItemID) == "function" and time then
		local days
		for _, id in ipairs(AGE_ITEMS) do
			local ok, d = pcall(v1.GetAuctionAgeByItemID, "ForeverTrackerPlus", id)
			if ok and type(d) == "number" and (not days or d < days) then days = d end
		end
		if days then best = time() - days * 86400 end
	end
	return best
end
-- seconds since each source's prices were made: { TSM = n, Auctionator = n } (a source missing: not loaded or not known)
function api.auctionAges()
	local now = time and time() or 0
	local out = {}
	if tsmApi() and tsmTime then out.TSM = math.max(0, now - tsmTime) end
	local a = aucApi() and aucTime()
	if a then out.Auctionator = math.max(0, now - a) end
	return out
end
function api.auctionSource()
	local want = ns.db and ns.db.auctionSource or "newest"
	local t, a = tsmApi() and "TSM" or nil, aucApi() and "Auctionator" or nil
	if want == "auctionator" then return a or t end
	if want == "tsm" then return t or a end
	if t and a then
		local ages = api.auctionAges()
		if ages.Auctionator and (not ages.TSM or ages.Auctionator < ages.TSM) then return a end
	end
	return t or a
end
-- the prices in use: their age in seconds (nil: not known) and the source's name
function api.auctionAge()
	local src = api.auctionSource()
	if not src then return nil end
	return api.auctionAges()[src], src
end
-- "35 min", "3 h", "2 days"
function api.auctionAgeText(sec)
	if not sec then return nil end
	if sec < 3600 then return math.max(1, math.floor(sec / 60)) .. " min" end
	if sec < 86400 * 2 then return math.floor(sec / 3600) .. " h" end
	return math.floor(sec / 86400) .. " days"
end
function api.auctionPrice(id)
	if type(id) ~= "number" then return nil end
	if api.selfFound and api.selfFound() then return nil end -- (3.3.4: no auction house for a Self-Found character)
	-- each source: its price, or nil; false when it threw an error
	local function fromTsm()
		local tsm = tsmApi()
		if not tsm then return false end
		-- (user: "Only use TSM MarketValue if no TSM RecentValue is available, or the RecentValue is significantly lower
		-- showing market manipulation for scans."): Recent Value below half the Market Value counts as manipulated
		local got = {}
		for _, k in ipairs({ "DBRecent", "DBMarket" }) do
			local ok, v = pcall(tsm.GetCustomPriceValue, k, "i:" .. id)
			if not ok then return false end
			if type(v) == "number" and v > 0 then got[k] = v end
		end
		local recent, market = got.DBRecent, got.DBMarket
		if recent and market and recent < market * 0.5 then return market end
		return recent or market
	end
	local function fromAuc()
		local v1 = aucApi()
		if not v1 then return false end
		local ok, v = pcall(v1.GetAuctionPriceByItemID, "ForeverTrackerPlus", id)
		if not ok then return false end
		return type(v) == "number" and v > 0 and v or nil
	end
	local first, second, n1, n2 = fromTsm, fromAuc, "TSM", "Auctionator"
	if api.auctionSource() == "Auctionator" then first, second, n1, n2 = fromAuc, fromTsm, "Auctionator", "TSM" end
	local v = first()
	if v then return v, n1 end
	if v == false then
		v = second()
		if v then return v, n2 end
	end
	return nil
end
-- 3.3.3 (user: "If an item barely sells on the auction house, for example has less than 0.5 daily sale rate; probably
-- not worth to farm."): how many sell each day in the region (TSM's Region Avg Daily Sold); nil: not known
function api.auctionSoldPerDay(id)
	local tsm = type(id) == "number" and tsmApi()
	if not tsm then return nil end
	-- (TSM rounds a value to whole numbers: the tooltip asks for it times 1000 too)
	local ok, v = pcall(tsm.GetCustomPriceValue, "DBRegionSoldPerDay * 1000", "i:" .. id)
	if not ok or type(v) ~= "number" or (issecretvalue and issecretvalue(v)) then return nil end
	return v / 1000
end
-- the auction value of the items looted this run (run.items: [itemID] = count); value, source; nil: no source
function api.dungeonAuctionValue(r)
	r = r or run
	local src = api.auctionSource()
	if not (src and type(r) == "table") then return nil end
	local total = 0
	for id, n in pairs(type(r.items) == "table" and r.items or {}) do
		local p = api.auctionPrice(tonumber(id))
		if p then total = total + p * (tonumber(n) or 1) end
	end
	return total, src
end
local function sellPrice(link)
	local fn = (C_Item and C_Item.GetItemInfo) or rawget(_G, "GetItemInfo")
	if not fn then return 0 end
	local ok, _, _, _, _, _, _, _, _, _, _, price = pcall(fn, link)
	return ok and type(price) == "number" and not isSecret(price) and price or 0
end
local function onLootLine(msg)
	if not run or run.left or type(msg) ~= "string" or isSecret(msg) then return end
	local p = patterns()
	if api.lootLineText then msg = api.lootLineText(msg) end
	local link = msg:match(p.need)
	if link then
		run.needs = type(run.needs) == "table" and run.needs or {}
		if #run.needs < 40 then run.needs[#run.needs + 1] = { link = link, id = idOf(link) } end
		saveRun()
		return
	end
	link = msg:match(p.won)
	if link then
		local id = idOf(link)
		for _, n in ipairs(type(run.needs) == "table" and run.needs or {}) do
			if not n.won and n.id == id then n.won = true; saveRun(); break end
		end
		return
	end
	local count
	link, count = msg:match(p.many)
	if not link then link = msg:match(p.one); count = 1 end
	if link then
		local value = sellPrice(link) * (tonumber(count) or 1)
		if value > 0 then run.itemValue = (run.itemValue or 0) + value end
		-- 3.2.6: the items too (for their auction value; 200 kinds at most); the loot history marks it as yours
		local id = idOf(link)
		if id and api.lootHistoryMine then pcall(api.lootHistoryMine, id) end
		if id then
			run.items = type(run.items) == "table" and run.items or {}
			local nKinds = 0
			for _ in pairs(run.items) do nKinds = nKinds + 1 end
			if run.items[id] or nKinds < 200 then run.items[id] = (run.items[id] or 0) + (tonumber(count) or 1) end
		end
		saveRun()
	end
end
api.dungeonOnLootLine = onLootLine -- (tests)
-- gold: what you gain inside during the run (not at a vendor, the mailbox, a trade or the auction house)
local lastMoney
local function onMoney()
	local now = GetMoney and GetMoney() or 0
	local gain = lastMoney and now - lastMoney or 0
	lastMoney = now
	if gain <= 0 or not run or run.left then return end
	if api.statsTradeMoney and api.statsTradeMoney() then return end -- 3.3.4: it can come just after the window closed
	for _, name in ipairs({ "MerchantFrame", "MailFrame", "TradeFrame", "AuctionFrame", "AuctionHouseFrame" }) do
		local fr = rawget(_G, name)
		if fr and fr.IsShown and fr:IsShown() then return end
	end
	run.money = (run.money or 0) + gain
	saveRun()
end
-- 3.2: a run goes on: inside, started, not cleared (the card's run light)
function api.dungeonRunActive() return run ~= nil and not run.left and not run.cleared end
api.dungeonOnEnter, api.dungeonOnEncounterEnd = onEnter, onEncounterEnd -- (tests)

---------------------------------------------------------------------------------------------------------------------
-- Dungeon quests and the party
---------------------------------------------------------------------------------------------------------------------
local zoneOf = {}
local function questZoneName(id)
	if zoneOf[id] ~= nil then return zoneOf[id] or nil end
	local name = false
	if api.questieGet and api.questieZoneName then
		local ok, area = pcall(api.questieGet, "Quest", id, "zoneOrSort")
		if ok and type(area) == "number" and area > 0 then name = api.questieZoneName(area) or false end
	end
	zoneOf[id] = name
	return name or nil
end
local function forDungeon(name)
	local lower = type(name) == "string" and name:lower() or nil
	return function(id)
		local z = lower and questZoneName(id)
		return z ~= nil and z:lower() == lower
	end
end
local function questTitle(id)
	local t = C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(id)
	if type(t) == "string" and not isSecret(t) and t ~= "" then return t end
	if api.questieGet then
		local ok, n = pcall(api.questieGet, "Quest", id, "name")
		if ok and type(n) == "string" then return n end
	end
	return "Quest " .. tostring(id)
end
function api.dungeonQuestHolders(name)
	if not api.partyQuestHolders then return {} end
	local ok, out = pcall(api.partyQuestHolders, forDungeon(name))
	return ok and out or {}
end
-- 3.3.4 (the user picked the picture with "Party quests"): the quests here and who has them, most players first:
-- { { id, title, who = { names } } }, how many are yours
function api.dungeonPartyQuests(name)
	local out, mine = {}, 0
	for id, who in pairs(api.dungeonQuestHolders(name)) do
		out[#out + 1] = { id = id, title = questTitle(id), who = who }
		for _, w in ipairs(who) do if w == "You" then mine = mine + 1 end end
	end
	table.sort(out, function(a, b)
		if #a.who ~= #b.who then return #a.who > #b.who end
		if a.title ~= b.title then return a.title < b.title end
		return a.id < b.id
	end)
	return out, mine
end
-- a quest of yours that needs this boss: an open objective whose text names it (so never a guess); id and title or nil
function api.dungeonBossQuest(boss)
	if type(boss) ~= "string" or boss == "" or not (C_QuestLog.GetQuestObjectives and C_QuestLog.GetInfo) then return nil end
	for i = 1, (C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetNumQuestLogEntries() or 0) do
		local info = C_QuestLog.GetInfo(i)
		if info and not info.isHeader and info.questID then
			local ok, list = pcall(C_QuestLog.GetQuestObjectives, info.questID)
			for _, o in ipairs(ok and type(list) == "table" and list or {}) do
				if type(o) == "table" and not isSecret(o.text) and not isSecret(o.finished) and not o.finished
					and type(o.text) == "string" and o.text:find(boss, 1, true) then
					return info.questID, questTitle(info.questID)
				end
			end
		end
	end
	return nil
end

-- sharing: one quest each 0.6 s; your selected quest put back afterwards
local function pushable(id)
	if not (C_QuestLog.IsPushableQuest and g("QuestLogPushQuest")) then return false end
	local ok, v = pcall(C_QuestLog.IsPushableQuest, id)
	return ok and v and true or false
end
local function shareList(ids)
	if not IsInGroup() then say("you are not in a group.") return end
	local list = {}
	for _, id in ipairs(ids) do if pushable(id) then list[#list + 1] = id end end
	if #list == 0 then say("no quest here can be shared.") return end
	local before = C_QuestLog.GetSelectedQuest and C_QuestLog.GetSelectedQuest()
	local i = 0
	-- 3.2.6 (user: "It only gave that error and did not work while in combat"): QuestLogPushQuest is blocked in
	-- combat, so in combat the sharing waits (checked every half second) and goes on when combat ends
	local told = false
	local function inCombat() return InCombatLockdown and InCombatLockdown() end
	local nextOne
	local function waitCombat()
		if not inCombat() then return false end
		if not told then
			told = true
			say("in combat: your quests are shared when combat ends.")
		end
		C_Timer.After(0.5, function()
			if not waitCombat() then nextOne() end
		end)
		return true
	end
	nextOne = function()
		if waitCombat() then return end
		i = i + 1
		local id = list[i]
		if not id then
			if before and C_QuestLog.SetSelectedQuest then pcall(C_QuestLog.SetSelectedQuest, before) end
			say(("shared %d quest%s."):format(#list, #list == 1 and "" or "s"))
			return
		end
		if C_QuestLog.SetSelectedQuest then pcall(C_QuestLog.SetSelectedQuest, id) end
		pcall(QuestLogPushQuest)
		C_Timer.After(0.6, nextOne)
	end
	nextOne()
end
local function myQuests(want)
	local out = {}
	for i = 1, (C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetNumQuestLogEntries() or 0) do
		local info = C_QuestLog.GetInfo(i)
		if info and not info.isHeader and info.questID and (not want or want(info.questID)) then out[#out + 1] = info.questID end
	end
	return out
end
api.shareQuestList = shareList -- (QuestClicks.lua: one quest)
api.shareAllQuests = function() shareList(myQuests()) end
api.shareDungeonQuests = function(name) shareList(myQuests(forDungeon(name))) end

---------------------------------------------------------------------------------------------------------------------
-- Boss abilities (Encounter Journal)
---------------------------------------------------------------------------------------------------------------------
local ejCache = {}
local function journalInstance()
	local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
	if type(map) ~= "number" or isSecret(map) then return nil end
	local fn = (C_EncounterJournal and C_EncounterJournal.GetInstanceForGameMap) or g("EJ_GetInstanceForMap")
	if not fn then return nil end
	local ok, id = pcall(fn, map)
	return ok and type(id) == "number" and id > 0 and id or nil
end
local function sectionInfo(id)
	local fn = C_EncounterJournal and C_EncounterJournal.GetSectionInfo
	if fn then
		local ok, info = pcall(fn, id)
		if ok and type(info) == "table" then return info end
	end
	local old = g("EJ_GetSectionInfo")
	if old then
		local ok, title, desc, _, abilityIcon, _, sibling, child = pcall(old, id)
		if ok and title then
			return { title = title, description = desc, abilityIcon = abilityIcon, siblingSectionID = sibling,
				firstChildSectionID = child }
		end
	end
	return nil
end
-- { { name, abilities = { { title, description } } }, ... } for this instance
local function encounters()
	local inst = journalInstance()
	if not inst then return {} end
	if ejCache[inst] then return ejCache[inst] end
	local out = {}
	local byIndex, info = g("EJ_GetEncounterInfoByIndex"), g("EJ_GetEncounterInfo")
	for i = 1, 30 do
		if not byIndex then break end
		local ok, name, _, encounterID, rootSection = pcall(byIndex, i, inst)
		if not ok or not name then break end
		if not rootSection and info and encounterID then
			local ok2, _, _, _, root2 = pcall(info, encounterID)
			if ok2 then rootSection = root2 end
		end
		local e = { name = name, abilities = {} }
		-- the first two levels of the boss's sections: their titles and short descriptions
		local function walk(id, depth)
			local guard = 0
			while id and id > 0 and #e.abilities < 8 and guard < 40 do
				guard = guard + 1
				local s = sectionInfo(id)
				if not s then break end
				if s.title and s.title ~= "" and (s.abilityIcon or depth > 0) then
					local d = type(s.description) == "string" and s.description:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") or nil
					if d and #d > 140 then d = d:sub(1, 137) .. "..." end
					e.abilities[#e.abilities + 1] = { s.title, d }
				end
				if depth < 2 and s.firstChildSectionID then walk(s.firstChildSectionID, depth + 1) end
				id = s.siblingSectionID
			end
		end
		if rootSection then pcall(walk, rootSection, 0) end
		out[#out + 1] = e
	end
	ejCache[inst] = out
	return out
end
api.dungeonEncounters = encounters
local function nextBoss()
	local done = {}
	for _, k in ipairs(run and run.kills or {}) do done[k[1]] = true end
	for _, e in ipairs(encounters()) do if not done[e.name] and not killed(e.name) then return e end end
	-- 3.2.6: no Encounter Journal here: the next boss of our loot data (its name only, no abilities)
	if #encounters() == 0 then
		for _, b in ipairs(api.dungeonBossList and api.dungeonBossList() or {}) do
			if (api.bossCounts and api.bossCounts(b) or (not api.bossCounts and not b.rare)) and not (api.dungeonRunKilled and api.dungeonRunKilled(b.name, b.npc)) then
				return { name = b.name, abilities = {} }
			end
		end
	end
	return nil
end
api.dungeonNextBoss = nextBoss

---------------------------------------------------------------------------------------------------------------------
-- The lines on the card
---------------------------------------------------------------------------------------------------------------------
local lines, parentBody = {}, nil
local function fontOf()
	local o = _G.ObjectiveTrackerLineFont
	if o and o.GetFont then
		local f, s, fl = o:GetFont()
		if f then return f, s, fl end
	end
	return STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 12, ""
end
local function line(i, body)
	local b = lines[i]
	if b and b:GetParent() == body then return b end
	b = CreateFrame("Button", nil, body)
	b.text = b:CreateFontString(nil, "OVERLAY", "ForeverTrackerPlusFirstFont")
	b.text:SetJustifyH("LEFT")
	b.text:SetWordWrap(false)
	b.text:SetShadowOffset(1, -1)
	b.text:SetShadowColor(0, 0, 0, 1)
	b.text:SetTextColor(0.8, 0.8, 0.8)
	b.text:SetAllPoints()
	b:SetScript("OnClick", function(self) if self.data and self.data.onClick then pcall(self.data.onClick) end end)
	b:SetScript("OnEnter", function(self)
		local d = self.data
		if not (d and d.tip) then return end
		self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		local first = true
		for _, t in ipairs(d.tip()) do
			if type(t) == "table" then
				if first then GameTooltip:SetText(t[1], t[2] or 1, t[3] or 1, t[4] or 1) else GameTooltip:AddLine(t[1], t[2] or 1, t[3] or 1, t[4] or 1, true) end
			else
				if first then GameTooltip:SetText(t, 1, 1, 1) else GameTooltip:AddLine(t, 0.85, 0.85, 0.85, true) end
			end
			first = false
		end
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	lines[i] = b
	return b
end
-- 3.2.6 (user: "The splits tooltip that was on the removed \"Run:\" should be put on this new timer"): the lines of the
-- splits tooltip, for the timer line on the card (DungeonBosses.lua): strings or { text, r, g, b }; nil: no run
function api.dungeonSplitsTip()
	if not run then return nil end
	local tip = { { "Splits: " .. tostring(run.name), 1, 0.82, 0 } }
	local book = splitBook(run.name)
	for _, k in ipairs(run.kills) do
		local best = tonumber(book[k[1]])
		tip[#tip + 1] = ("%s  %s%s"):format(k[1], clock(k[2]), best and ("  (best %s)"):format(clock(best)) or "")
	end
	for boss, best in pairs(book) do
		local done = false
		for _, k in ipairs(run.kills) do if k[1] == boss then done = true end end
		if not done then tip[#tip + 1] = { ("%s  best %s"):format(boss, clock(best)), 0.6, 0.6, 0.6 } end
	end
	if #tip == 1 then tip[#tip + 1] = "Kill a boss: its time from the run's start shows here." end
	return tip
end
-- what the card shows: { { text = fn() or string, tip = fn, onClick = fn } }
local function entries(name)
	local out = {}
	if not db then return out end
	-- 3.2.6 (user: "Remove these lines from the dungeon card"): no run line ("Run 36:26  3 bosses") and no "Quests here"
	-- line any more; the splits still go to chat, the Share line stays
	if db.dungeonShare ~= false then
		local holders = api.dungeonQuestHolders(name)
		local mine = 0
		for _, who in pairs(holders) do
			for _, w in ipairs(who) do if w == "You" then mine = mine + 1 end end
		end
		if IsInGroup() and mine > 0 then
			out[#out + 1] = { share = true, text = ("|cff66ccffShare %d quest%s|r"):format(mine, mine == 1 and "" or "s"),
				onClick = function() api.shareDungeonQuests(name) end,
				tip = function() return { "Share your quests for this dungeon with the party", { "Click: share", 0.6, 0.85, 1 } } end }
		end
	end
	-- 3.2 (user): the loot you want here (DungeonLoot.lua: your favourites, your spec's best in slot)
	if api.dungeonLootEntry then
		local ok, e = pcall(api.dungeonLootEntry, name)
		if ok and e then out[#out + 1] = e end
	end
	-- 3.2.1 (user): DungeonJournal's warnings for your quests here (DungeonWarnings.lua)
	if api.dungeonWarningEntry then
		local ok, e = pcall(api.dungeonWarningEntry, name, forDungeon(name))
		if ok and e then out[#out + 1] = e end
	end
	-- 3.3.11 (user: "All plus weeklies"): this week's "In Demand" quest, when one of its bosses is here (WeeklyDemand.lua)
	if api.weeklyDemandEntry then
		local ok, e = pcall(api.weeklyDemandEntry)
		if ok and e then out[#out + 1] = e end
	end
	if struck and db.dungeonAbilities ~= false then
		out[#out + 1] = { text = ("Next: |cffffffff%s|r"):format(struck.name), strike = struck, next = true }
	elseif db.dungeonAbilities ~= false then
		local boss = nextBoss()
		if boss and #boss.abilities > 0 then
			out[#out + 1] = { text = ("Next: |cffffffff%s|r  (hover)"):format(boss.name), next = true, tip = function()
				local tip = { { boss.name, 1, 0.82, 0 } }
				for _, a in ipairs(boss.abilities) do
					tip[#tip + 1] = { a[1], 1, 1, 1 }
					if a[2] then tip[#tip + 1] = { a[2], 0.7, 0.7, 0.7 } end
				end
				return tip
			end }
		end
	end
	return out
end
api.dungeonExtraEntries = entries -- (tests)

function api.hideDungeonExtras() for _, b in ipairs(lines) do b:Hide() end end
-- the Trail look: the lines that stay lines (its Next panel and its party quests show the others); the foot entry set
function api.dungeonTrailEntries(name)
	local list = entries(name)
	api.dungeonFootEntry = nil
	for i = #list, 1, -1 do
		if list[i].next then api.dungeonFootEntry = table.remove(list, i)
		elseif list[i].share then table.remove(list, i) end
	end
	return list
end
-- given: the lines to show (api.dungeonTrailEntries); nil: all of them
function api.layoutDungeonExtras(body, x, y, width, lSize, name, given)
	parentBody = body
	local list = given or entries(name)
	-- 3.3.4: the "Next:" line is the card's foot now (DungeonBosses.lua), so not here too while the bosses show
	if not given then api.dungeonFootEntry = nil end
	-- (in the original look it stays here)
	if not given and db and db.dungeonBossesHidden ~= true and not (api.cardClassic and api.cardClassic()) and (api.lootHere and select(2, api.lootHere())) then
		for i = #list, 1, -1 do
			if list[i].next then api.dungeonFootEntry = table.remove(list, i) end
		end
	end
	local file, _, flags = fontOf()
	local lh = math.ceil((lSize or 12) + 4)
	for i, d in ipairs(list) do
		local b = line(i, body)
		b.data = d
		b.text:SetFont(file, lSize or 12, flags)
		b.text:SetText(type(d.text) == "function" and (d.text() or "") or d.text)
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", body, "TOPLEFT", x, -(y + (i - 1) * lh))
		b:SetSize(math.max(width, 40), lh)
		b:Show()
		if d.sparkle then -- 3.2 (user): the "Loot you want" line sparkles once a run
			if api.animLootSparkle then api.animLootSparkle(b) end
			if api.dungeonLootSparkled then api.dungeonLootSparkled(d.sparkle) end
			d.sparkle = nil
		end
		if d.strike then
			if b.qtsStruck ~= d.strike and api.animStrike then b.qtsStruck = d.strike; api.animStrike(b) end
		elseif api.animStrikeClear then
			b.qtsStruck = nil
			api.animStrikeClear(b)
		end
	end
	for i = #list + 1, #lines do lines[i]:Hide() end
	return #list * lh
end

-- 3.3.4 (the user picked the picture): "Party quests" on the card: a Share button, then each quest with a figure for each
-- party member (orange: has it). At most QUESTS_MAX, the rest is counted. In a raid only the number.
local QUESTS_MAX = 5
local pq
local function partyParts(parent)
	if pq then return pq end
	local C = api.trail.C
	pq = CreateFrame("Frame", nil, parent)
	pq.rows = {}
	local function fs(owner, c, justify)
		local t = owner:CreateFontString(nil, "OVERLAY", "ForeverTrackerPlusFirstFont")
		t:SetTextColor(c[1], c[2], c[3])
		t:SetShadowOffset(1, -1)
		t:SetShadowColor(0, 0, 0, 1)
		t:SetJustifyH(justify or "LEFT")
		t:SetWordWrap(false)
		return t
	end
	pq.fs = fs
	pq.head = fs(pq, C.gold)
	pq.more = fs(pq, C.quiet)
	local b = CreateFrame("Button", nil, pq)
	b.edge = api.dungeonPill(b, "BACKGROUND", 1)
	b.fill = api.dungeonPill(b, "BORDER", 1)
	b.text = fs(b, C.gold, "CENTER")
	b.text:SetPoint("CENTER")
	b:SetScript("OnClick", function(self) api.shareDungeonQuests(self.place) end)
	b:SetScript("OnEnter", function(self)
		b.fill:Color(0.42, 0.32, 0.12, 1)
		self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:SetText("Share your quests for this dungeon with the party", 1, 1, 1)
		GameTooltip:AddLine("Click: share", 0.6, 0.85, 1)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() b.fill:Color(0.2, 0.15, 0.06, 1); GameTooltip:Hide() end)
	pq.share = b
	return pq
end
local function questRow(i)
	local r = pq.rows[i]
	if r then return r end
	local C = api.trail.C
	r = CreateFrame("Frame", nil, pq)
	r.text, r.count, r.men = pq.fs(r, C.label), pq.fs(r, C.quiet, "RIGHT"), {}
	r.text:SetPoint("LEFT")
	r.count:SetPoint("RIGHT")
	r:EnableMouse(true)
	r:SetScript("OnEnter", function(self)
		self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:SetText(self.q.title, 1, 0.82, 0)
		GameTooltip:AddLine("Has it: " .. table.concat(self.q.who, ", "), 0.85, 0.85, 0.85, true)
		GameTooltip:Show()
	end)
	r:SetScript("OnLeave", function() GameTooltip:Hide() end)
	-- (a click here is a click on the card)
	r:SetScript("OnMouseUp", function(_, mouse)
		local body = pq:GetParent() and pq:GetParent():GetParent()
		local fn = body and body.GetScript and body:GetScript("OnMouseUp")
		if fn then fn(body, mouse) end
	end)
	pq.rows[i] = r
	return r
end
function api.hidePartyQuests() if pq then pq:Hide() end end
-- o: { file, size, flags, head, headFlags, name, raid } (DungeonBosses.lua); returns the height (0: nothing to show)
function api.layoutPartyQuests(parent, x, y, width, o)
	if not (db and db.dungeonShare ~= false and api.trail and IsInGroup and IsInGroup()) then api.hidePartyQuests() return 0 end
	local list, mine = api.dungeonPartyQuests(o.name)
	if #list == 0 then api.hidePartyQuests() return 0 end
	partyParts(parent)
	pq:SetFrameLevel((parent:GetFrameLevel() or 1) + 2)
	pq:ClearAllPoints()
	pq:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
	local small = math.max(o.size - 1, 8)
	local headH = o.size + 8
	pq.head:SetFont(o.head, o.size + 1, o.headFlags)
	pq.head:SetText("Party quests") -- (after its font: text before a font is an error)
	pq.head:ClearAllPoints()
	pq.head:SetPoint("LEFT", pq, "TOPLEFT", 0, -headH / 2)
	local b = pq.share
	b.place = o.name
	b:SetShown(mine > 0)
	if mine > 0 then
		b.text:SetFont(o.file, small, o.flags)
		b.text:SetText(("Share %d quest%s"):format(mine, mine == 1 and "" or "s"))
		if (tonumber((b.text:GetStringWidth())) or 60) + 24 + (tonumber((pq.head:GetStringWidth())) or 70) > width then
			b.text:SetText("Share") -- (a narrow tracker)
		end
		local w = (tonumber((b.text:GetStringWidth())) or 60) + 18
		b:SetSize(w, headH - 1)
		b:ClearAllPoints()
		b:SetPoint("RIGHT", pq, "TOPRIGHT", 0, -headH / 2)
		b.edge:Set(0, 0, w, headH - 1); b.edge:Color(0.55, 0.44, 0.2, 1)
		b.fill:Set(1, 1, w - 2, headH - 3); b.fill:Color(0.2, 0.15, 0.06, 1)
	end
	local h, rowH = headH + 2, o.size + 5
	local people = math.max((GetNumGroupMembers and GetNumGroupMembers()) or 0, 1)
	local fig = o.size - 2
	for i = 1, math.max(math.min(#list, QUESTS_MAX), #pq.rows) do
		local q = i <= QUESTS_MAX and list[i] or nil
		local r = q and questRow(i) or pq.rows[i]
		if q then
			r.q = q
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", 0, -h)
			r:SetSize(width, rowH)
			r.count:SetFont(o.file, small, o.flags)
			r.count:SetText(("%d of %d"):format(#q.who, math.max(people, #q.who)))
			local right = (tonumber((r.count:GetStringWidth())) or 34) + 7
			local men = not o.raid and people <= 5 and people or 0
			if width - right - men * (fig + 2) < o.size * 6 then men = 0 end -- (the title needs the room)
			for k = 1, math.max(men, #r.men) do
				local t = r.men[k]
				if k <= men then
					if not t then
						t = r:CreateTexture(nil, "ARTWORK")
						t:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Textures\\TrailPlayers")
						r.men[k] = t
					end
					local c = k <= #q.who and api.trail.C.done or api.trail.C.todo
					t:SetVertexColor(c[1], c[2], c[3])
					t:SetSize(fig, fig)
					t:ClearAllPoints()
					t:SetPoint("RIGHT", r, "RIGHT", -right - (men - k) * (fig + 2), 0)
					t:Show()
				elseif t then t:Hide() end
			end
			r.text:SetFont(o.file, o.size, o.flags)
			r.text:SetText(q.title)
			r.text:SetWidth(math.max(width - right - men * (fig + 2) - 4, 40))
			r:Show()
			h = h + rowH
		elseif r then r:Hide() end
	end
	pq.more:SetShown(#list > QUESTS_MAX)
	if #list > QUESTS_MAX then
		pq.more:SetFont(o.file, small, o.flags)
		pq.more:SetText(("and %d more"):format(#list - QUESTS_MAX))
		pq.more:ClearAllPoints()
		pq.more:SetPoint("TOPLEFT", 0, -h)
		h = h + rowH
	end
	pq:SetSize(width, h)
	pq:Show()
	return h
end

---------------------------------------------------------------------------------------------------------------------
-- Events and commands
---------------------------------------------------------------------------------------------------------------------
local events = CreateFrame("Frame")
local layoutQueued = false
events:SetScript("OnEvent", ftpTimed("Tracker/DungeonPlus", function(_, event, ...)
	if event == "ENCOUNTER_END" then onEncounterEnd(...)
	elseif event == "UNIT_DIED" then onUnitDied((...))
	elseif event == "NAME_PLATE_UNIT_ADDED" then noteUnit((...))
	elseif event == "PLAYER_TARGET_CHANGED" then noteUnit("target")
	elseif event == "UPDATE_MOUSEOVER_UNIT" then noteUnit("mouseover")
	elseif event == "CHAT_MSG_LOOT" then onLootLine((...))
	elseif event == "PLAYER_MONEY" then onMoney()
	elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
		onEnter()
		api.dungeonSavedRefresh()
		if C_Timer and C_Timer.After then C_Timer.After(2, function() pcall(maybeAskStrat) end) else pcall(maybeAskStrat) end
		-- deaths and the mobs we see only while inside a dungeon or raid (never the combat log: forbidden on Forever)
		local on = inside()
		if not on then hostileSeen, hostileCount = {}, 0 end
		for _, e in ipairs({ "UNIT_DIED", "NAME_PLATE_UNIT_ADDED", "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT" }) do
			if on then pcall(events.RegisterEvent, events, e) else pcall(events.UnregisterEvent, events, e) end
		end
	elseif event == "GROUP_ROSTER_UPDATE" or event == "QUEST_LOG_UPDATE" then
		-- (performance) these come in bursts: one layout 0.2 s after the first, not one per event
		if not inside() or not api.applyLayout or (InCombatLockdown and InCombatLockdown()) then return end
		if not (C_Timer and C_Timer.After) then api.applyLayout() return end
		if layoutQueued then return end
		layoutQueued = true
		C_Timer.After(0.2, function()
			layoutQueued = false
			if api.applyLayout and not (InCombatLockdown and InCombatLockdown()) then api.applyLayout() end
		end)
	end
end))
-- 3.2.6 (user: "Delete all of our dungeon map idea"): the dungeon map is gone. Its saved settings go too; one who picked
-- ours over ForeverDungeonJournal's world map overlay gets that overlay back (we had switched it off)
ns.onLogin[#ns.onLogin + 1] = function()
	local d = ns.db
	if type(d) ~= "table" then return end
	if d.dungeonMapWorldOwner == "ours" then
		local sv = rawget(_G, "ForeverDungeonJournalDB")
		if type(sv) == "table" and sv.worldMapOverlay == false then sv.worldMapOverlay = true end
	end
	d.dungeonMapWorld, d.dungeonMapWorldOwner, d.dungeonMapBossScale, d.dungeonMapHideQuests = nil, nil, nil, nil
end
ns.onLogin[#ns.onLogin + 1] = function()
	db = ns.db
	for _, e in ipairs({ "ENCOUNTER_END", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "GROUP_ROSTER_UPDATE",
		"PLAYER_MONEY", "CHAT_MSG_LOOT" }) do
		pcall(events.RegisterEvent, events, e)
	end
	lastMoney = GetMoney and GetMoney() or nil
	onEnter()
	api.dungeonSavedRefresh()
end
if api.addSlash then
	api.addSlash("share", "share every quest you can with your party", function() api.shareAllQuests() end)
	api.addSlash("party", "which party member has which quest", function()
		local holders = api.partyQuestHolders and api.partyQuestHolders(function() return true end) or {}
		local n = 0
		for id, who in pairs(holders) do
			if #who > 1 or who[1] ~= "You" then
				n = n + 1
				if n <= 20 then say(questTitle(id) .. ": " .. table.concat(who, ", ")) end
			end
		end
		if n == 0 then say("no quest of your party members is known (they need this addon or Questie).") end
	end)
end

---------------------------------------------------------------------------------------------------------------------
-- Settings: Helpers > Dungeons
---------------------------------------------------------------------------------------------------------------------
-- 3.2.8 (user: "Add a new tooltips section under "Animations" in /qt, and put all tooltip settings in that section"):
-- the item tooltip rows are on Tooltips > Items (Config.lua api.tooltipRows)
api.tooltipRows = api.tooltipRows or {}
api.tooltipRows[#api.tooltipRows + 1] = { tab = "items", declare = function(k)
	local db = ns.db
	k.check("\"Drops from\" on item tooltips", function() return db.lootTooltip ~= false end,
		function(v) db.lootTooltip = v and true or false end)
	k.help("hover any item: the bosses that drop it (with the drop chance), or its cost at the Tarnished Undermine Reals vendor")
	k.check("Best in slot and better drops on the character sheet", function() return db.gearSourcesTip ~= false end,
		function(v) db.gearSourcesTip = v and true or false end)
	k.help("hover a slot on the character sheet: your spec's best in slot (level 60) or the better dungeon drops for it")
	-- 3.2.6: ours on item tooltips too (off: "Keep theirs" when another addon shows the same)
	k.check("Also on item tooltips (bags, bank, loot, links)", function() return db.gearItemTip ~= false end,
		function(v) db.gearItemTip = v and true or false end)
	-- 3.3.4 (user: "the bis tooltips are abit "too much""): GearSources.lua
	k.check("Show the whole best in slot card without Shift", function() return db.gearTipFull == true end,
		function(v) db.gearTipFull = v and true or nil end)
	k.help("off: gear tooltips show only the item's place on your list and who drops it; hold Shift for the rest")
	-- 3.2.8 (user: "4, but with option to show/hide list place")
	k.check("Show the item's place on your list", function() return db.gearTipListPlace ~= false end,
		function(v) db.gearTipListPlace = v and true or false end)
	k.help("on: \"Your spec: Great, #3 of 7 for Back\" on gear tooltips; off: only \"Your spec: Great\"")
end }
api.pageDeclarers = api.pageDeclarers or {}
api.pageDeclarers[#api.pageDeclarers + 1] = function(k)
	local function relayout() if api.applyLayout then api.applyLayout() end end
	local function sw(label, key, helpText)
		k.check(label, function() return db[key] ~= false end, function(v) db[key] = v and true or false; relayout() end,
			function() return db.dungeonCard ~= false end)
		k.help(helpText)
	end
	k.page("dungeonextras", "quests", "Dungeons")
	k.pageByKey.dungeonextras.cardTitle = "More on the dungeon card"
	k.note("These lines show on the dungeon card at the top of the tracker (Quest titles > Dungeon card at the top).")
	sw("Splits", "dungeonSplits", "a chat line on each boss kill: its time from the run's start, with your best")
	sw("Party quests and the share button", "dungeonShare", "in a group: who has which quest for this dungeon, and a button that shares yours (/ftp share: all quests)")
	sw("Next boss's abilities", "dungeonAbilities", "the next boss, what to do and its abilities (hover for more)")
	sw("Loot you want", "dungeonLoot", "items here that are your favourites in the Gear Finder, or on the best in slot or alternative lists of your spec (pick it in the Gear Finder)")
	sw("Dungeon quest warnings", "dungeonWarnings", "DungeonJournal's warnings for your quests here, for example \"Complete this quest before killing the last boss.\" (needs DungeonJournal)")
	sw("Weekly quest bosses", "weeklyBosses", "level 60: marks the bosses of this week's \"In Demand\" quest from Pix Xizzix in Booty Bay (talk to him once a week, so the addon knows which one it is; /ftp weekly lists its bosses)")
	-- 3.2.6 (user: "Add an option in /qt settings to swap to 2d boss frames."; "the 2d boss portrait option should be in the dungeon card
	-- section"): with the card's other options
	k.check("2D boss portraits", function() return db.bossPortrait2D == true end,
		function(v)
			db.bossPortrait2D = v and true or nil
			if api.dungeonBossesRepaint then api.dungeonBossesRepaint() end
		end, function() return db.dungeonCard ~= false end)
	k.help("on: flat pictures of the bosses on the dungeon card, as on unit frames; off: 3D models")
	k.buttons("Forget best times", { { "Forget best times", function() db.splitLog = nil end, 160 } })
	-- 3.2.6: the loot window and the bosses (LootExtras.lua, DungeonBosses.lua)
	k.heading("Loot and bosses")
	k.check("Alert when a favourite drops", function() return db.lootFavAlert ~= false end,
		function(v) db.lootFavAlert = v and true or false end)
	k.help("a sound, a chat line and a banner when an item you starred in the Gear Finder is in a loot window or a loot roll (the banner has its own switch on GENERAL > Animations)")
	k.check("Alert when you win a best in slot item", function() return db.lootBisAlert ~= false end,
		function(v) db.lootBisAlert = v and true or false end)
	k.help("a sound, a chat line and a banner when you win or loot a best in slot item you did not have; below level 60 also the Gear Finder's best item for your level (the banner has its own switch on GENERAL > Animations)")
	k.check("Mark a boss with a skull when you click it", function() return db.bossSkull ~= false end,
		function(v) db.bossSkull = v and true or false end)
	k.help("a click on a boss on the dungeon card targets it and puts the skull on it (in a raid: only as its leader or an assistant)")
	k.pageByKey.dungeonextras.reset = k.reset
end
