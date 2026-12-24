-- ForeverTrackerPlus 3.3.4: Hardcore helpers (user: "start group 1"). The Hardcore ruleset opens on 4 Feb 2027, 23:00 GMT.
-- Rules this file knows (Blizzard's news post of Dec 2026): a dead character cannot come back; below level 60 a dungeon
-- locks for at least 24 hours; Self-Found characters have no auction house, no mail from players and no trade.
--   api.hardcore()          is this character Hardcore? The game says it (C_GameRules.IsHardcoreActive), or you do
--                           (db.hardcoreChars[character], for your own Hardcore rules on another ruleset)
--   api.selfFound()         the same for Self-Found (C_PlayerInfo.IsSelfFoundActive, db.selfFoundChars)
--   Danger strip            a hostile elite, rare or much higher creature you see (nameplate, target, mouse), and the known
--                           spots of dangerous rares (RareSpots.lua) when you come close. Not in dungeons and raids.
--   api.hardcoreLock()      how long a dungeon is locked: the game's saved lockout, else our own run log ("about")
--   api.selfFoundCan(id)    can a Self-Found character get this item? (no crafts of professions you do not have, no
--                           world drops)
-- Used by: CorpseRun.lua (no corpse helper), LevelPicks.lua and LootWindow.lua (gear), DungeonPlus.lua (no auction prices),
-- InstanceCap.lua and Dungeon.lua (locks).
-- CONSTRAINT: the two game calls are declared for Forever, but no Hardcore character exists yet to try them on: each is
-- checked and pcall'd, and the switches on Helpers > Hardcore work without them.
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api
local TEX = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\"
local RED = { 1, 0.42, 0.36 }
local DAY = 86400

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function ask(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, v = pcall(fn, ...)
	if not ok or isSecret(v) then return nil end
	return v
end
local function myLevel() return tonumber(ask(UnitLevel, "player")) or 1 end
local function now() return (GetServerTime and GetServerTime()) or time() end

---------------------------------------------------------------------------------------------------------------------
-- Which character is it?
---------------------------------------------------------------------------------------------------------------------
local game = {} -- what the game says, kept until readGame sees a change
local function readGame()
	local h = ask(C_GameRules and C_GameRules.IsHardcoreActive) == true
	local s = ask(C_PlayerInfo and C_PlayerInfo.IsSelfFoundActive) == true
	local changed = game.hard ~= h or game.self ~= s
	game.hard, game.self = h, s
	return changed
end
local function marked(field)
	local t = ns.db and ns.db[field]
	local key = type(t) == "table" and api.playerKey and api.playerKey(t)
	return key and t[key] == true or false
end
function api.hardcore()
	if game.hard == nil then readGame() end
	return game.hard or marked("hardcoreChars")
end
function api.selfFound()
	if game.self == nil then readGame() end
	return game.self or marked("selfFoundChars")
end
-- everything that depends on it, made again
local function changed()
	for _, name in ipairs({ "levelPicksForget", "lootGearForget", "goldForgetQuality", "lootChanged", "updateCorpseRun", "applyLayout" }) do
		if api[name] then pcall(api[name]) end
	end
end
local function mark(field, on)
	local db = ns.db
	if type(db[field]) ~= "table" then db[field] = {} end
	local key = api.playerKey and api.playerKey(db[field])
	if not key then return end
	db[field][key] = on and true or nil
	changed()
end
function api.setHardcore(on) mark("hardcoreChars", on) end
function api.setSelfFound(on) mark("selfFoundChars", on) end

---------------------------------------------------------------------------------------------------------------------
-- Self-Found: what can you get without the auction house?
---------------------------------------------------------------------------------------------------------------------
local SKILL = { blacksmithing = 164, leatherworking = 165, alchemy = 171, tailoring = 197, engineering = 202, enchanting = 333,
	jewelcrafting = 755, inscription = 773 }
-- do you have the profession? (its English name)
local known, knownAt = nil, -100 -- (asked again after 5 seconds: a list asks for many items)
function api.haveProfession(name)
	name = type(name) == "string" and name:lower() or ""
	if GetTime() - knownAt > 5 then known, knownAt = api.guideKnownSkills and ask(api.guideKnownSkills), GetTime() end
	return type(known) == "table" and (known[name] or (SKILL[name] and known[SKILL[name]])) and true or false
end
function api.selfFoundCan(id)
	if not api.selfFound() then return true end
	-- (a boss drops it, or you have it)
	local src = api.lootSources and ask(api.lootSources, id)
	if type(src) == "table" and src[1] then return true end
	if api.lootOwned and ask(api.lootOwned, id) then return true end
	local from = api.itemOrigin and ask(api.itemOrigin, id)
	if type(from) ~= "string" then return true end -- (not known: it stays)
	local craft = from:match("^Crafted: (%a+)")
	if craft then return not SKILL[craft:lower()] or api.haveProfession(craft) end
	return from ~= "World drop"
end

---------------------------------------------------------------------------------------------------------------------
-- The dungeon lock
---------------------------------------------------------------------------------------------------------------------
local function plain(s) return type(s) == "string" and (s:lower():gsub("^the%s+", "")) or nil end
-- the game's saved dungeons and raids: { { name, left } }
local function gameLocks()
	local out = {}
	local n = tonumber(ask(GetNumSavedInstances)) or 0
	for i = 1, n do
		local ok, name, _, reset, _, locked = pcall(GetSavedInstanceInfo or function() end, i)
		if ok and not isSecret(name) and not isSecret(reset) and type(name) == "string" and locked and (tonumber(reset) or 0) > 0 then
			out[#out + 1] = { name = name, left = tonumber(reset) }
		end
	end
	return out
end
-- every lock of this character, the longest last: { { name, map, left (seconds), about = from our own log } }. Our log counts
-- 24 hours from the time you went in; a run the game reset does not count
function api.hardcoreLocks()
	if not api.hardcore() then return {} end
	local out = gameLocks()
	local have = {}
	for _, l in ipairs(out) do have[plain(l.name)] = true end
	if myLevel() < 60 then
		local me, t = api.playerKey and api.playerKey() or nil, now()
		local runs = ns.db and type(ns.db.instanceRuns) == "table" and ns.db.instanceRuns or {}
		for i = #runs, 1, -1 do
			local r = runs[i]
			local key = type(r) == "table" and plain(r.name)
			if key and me and r.char == me and r.left and not r.reset and not have[key] then
				local left = (tonumber(r.entered) or 0) + DAY - t
				if left > 0 then
					have[key] = true
					out[#out + 1] = { name = r.name, map = r.mapID, left = left, about = true }
				end
			end
		end
	end
	table.sort(out, function(a, b) if a.left ~= b.left then return a.left < b.left end return a.name < b.name end)
	return out
end
-- one dungeon's lock, by its name or its map: the lock, or nil
function api.hardcoreLock(name, map)
	for _, l in ipairs(api.hardcoreLocks()) do
		if plain(l.name) == plain(name) or (map and l.map == map) then return l end
	end
end
function api.hardcoreLockText(l)
	return ("%s%s"):format(l.about and "about " or "", api.instanceTimeShort and api.instanceTimeShort(l.left) or "")
end
-- the locks in the instance tooltip (InstanceCap.lua)
function api.hardcoreTip(tip)
	local list = api.hardcoreLocks()
	if #list == 0 then return end
	tip:AddLine(" ")
	tip:AddLine("Locked dungeons", 1, 0.82, 0)
	for _, l in ipairs(list) do tip:AddDoubleLine(l.name, api.hardcoreLockText(l), 1, 1, 1, 1, 0.54, 0.48) end
end

---------------------------------------------------------------------------------------------------------------------
-- The danger strip
---------------------------------------------------------------------------------------------------------------------
local ELITE = { elite = "Elite", rareelite = "Rare elite", worldboss = "World boss" }
-- is it a danger to you? level: -1 = a skull. Returns the words for it, or nil
local function judge(level, class)
	level = tonumber(level)
	if not level then return nil end
	local group = ask(IsInGroup) == true
	local gap = level < 0 and 99 or level - myLevel()
	local least -- the gap from which it is a danger
	if class == "worldboss" then least = -99
	elseif ELITE[class] then least = group and 2 or -3
	elseif class == "rare" then least = group and 3 or 0
	elseif class == "trivial" or class == "minus" then return nil
	else least = group and 5 or 4 end
	if gap < least then return nil end
	local kind = ELITE[class] or class == "rare" and "Rare" or "High level"
	if level < 0 then return kind .. ", far above your level" end
	if gap > 0 then return ("%s, %d level%s above you"):format(kind, gap, gap == 1 and "" or "s") end
	return gap == 0 and kind .. ", your level" or kind
end
api.hardcoreJudge = judge -- (tests)

local strip, shows, lastAt = nil, 0, -100
local told = {} -- [name] = when
local function put(title, big, mid, sub)
	if not api.alertStrip then return end
	local f = strip
	if not f then
		f = CreateFrame("Button", "ForeverTrackerPlusHardcoreDanger", UIParent)
		strip = f
		f:SetFrameStrata("HIGH")
		f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		api.alertStrip(f, { width = 340 })
		f.seal:Look({ icon = TEX .. "Skull", color = RED, glow = 0.5 })
		f.title:SetTextColor(1, 0.54, 0.48)
		f:SetScript("OnClick", f.Hide)
		f:SetScript("OnEnter", function(self) self.over:Show() end)
		f:SetScript("OnLeave", function(self) self.over:Hide() end)
	end
	api.alertPut(f.title, title); api.alertPut(f.big, big); api.alertPut(f.mid, mid); api.alertPut(f.sub, sub)
	f:Fit(340, 480)
	-- (under the other strips at the top of the screen)
	local y = -110
	for _, name in ipairs({ "ForeverTrackerPlusNearbyQuest", "ForeverTrackerPlusDeadEnd" }) do
		local o = rawget(_G, name)
		if o and o.IsShown and o:IsShown() then y = y - 72 end
	end
	f:ClearAllPoints()
	f:SetPoint("TOP", UIParent, "TOP", 0, y)
	f:Show()
	shows = shows + 1
	local mine = shows
	if C_Timer and C_Timer.After then C_Timer.After(8, function() if shows == mine then f:Hide() end end) end
	if ns.db.hardcoreSound ~= false and PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then (root.playSound or pcall)(PlaySound, SOUNDKIT.RAID_WARNING) end
end
api.hardcoreStrip = function() return strip end -- (tests)

local function warnOn()
	return ns.db and ns.db.hardcoreWarn ~= false and api.hardcore() and not ask(UnitIsDeadOrGhost, "player")
		and not (IsInInstance and ask(IsInInstance))
end
-- said once in `again` seconds for each name, and never two warnings within 3 seconds
local function mayTell(name, again)
	local t = GetTime()
	if t - lastAt < 3 or (told[name] and t - told[name] < again) then return false end
	told[name], lastAt = t, t
	return true
end
local function levelText(level) return level < 0 and "Skull" or "Level " .. level end

-- a creature you see
local function look(unit)
	if not (unit and warnOn()) or ask(UnitExists, unit) ~= true then return end
	if ask(UnitIsPlayer, unit) or ask(UnitPlayerControlled, unit) or ask(UnitIsDead, unit) then return end
	if ask(UnitCanAttack, "player", unit) ~= true then return end
	-- (red ones only: a yellow one does not attack you first)
	local reaction = tonumber(ask(UnitReaction, unit, "player"))
	if not reaction or reaction > 3 then return end
	local level, class, name = tonumber(ask(UnitLevel, unit)), ask(UnitClassification, unit), ask(UnitName, unit)
	local why = level and type(name) == "string" and judge(level, class)
	if not why or not mayTell(name, 90) then return end
	-- (Hardcore: an attack on the other side's NPC turns PvP on)
	local side, mine = ask(UnitFactionGroup, unit), ask(UnitFactionGroup, "player")
	local guard = (side == "Alliance" or side == "Horde") and side ~= mine
	put("Danger: " .. name, levelText(level), why, guard and "An attack on it turns PvP on" or "Keep your distance")
end
api.hardcoreLook = look -- (tests)

-- the known spots of dangerous rares near you (yards on the map: C_Map.GetMapWorldSize)
local SPOT_YARDS = 90
local function spots()
	if not warnOn() or ns.db.hardcoreSpots == false or ask(UnitOnTaxi, "player") then return end
	local map = C_Map and ask(C_Map.GetBestMapForUnit, "player")
	local list = map and ns.rareSpots and ns.rareSpots[map]
	if not list then return end
	local pos = ask(C_Map.GetPlayerMapPosition, map, "player")
	local okS, w, h = pcall(C_Map.GetMapWorldSize or function() end, map)
	if type(pos) ~= "table" or not okS or isSecret(w) or type(w) ~= "number" or type(h) ~= "number" then return end
	local x, y = pos.x, pos.y
	if pos.GetXY then x, y = pos:GetXY() end
	if isSecret(x) or isSecret(y) or type(x) ~= "number" or type(y) ~= "number" then return end
	for _, r in ipairs(list) do
		local why = judge(r[3], r[4] and "rareelite" or "rare")
		if why and not (told[r[2]] and GetTime() - told[r[2]] < 600) then
			for _, s in ipairs(r[5]) do
				local dx, dy = (math.floor(s / 10000) / 10000 - x) * w, (s % 10000 / 10000 - y) * h
				if dx * dx + dy * dy <= SPOT_YARDS * SPOT_YARDS then
					if mayTell(r[2], 600) then
						put("Careful: " .. r[2], levelText(r[3]), why, "It can appear near here")
						return
					end
					break
				end
			end
		end
	end
end
api.hardcoreSpots = spots -- (tests)

---------------------------------------------------------------------------------------------------------------------
-- Events, slash, settings
---------------------------------------------------------------------------------------------------------------------
ns.onLogin[#ns.onLogin + 1] = function()
	readGame()
	local f = CreateFrame("Frame")
	for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "GAME_RULES_CHANGED", "GOSSIP_CLOSED", "NAME_PLATE_UNIT_ADDED", "PLAYER_TARGET_CHANGED",
		"UPDATE_MOUSEOVER_UNIT" }) do
		pcall(f.RegisterEvent, f, e)
	end
	f:SetScript("OnEvent", ftpTimed("Tracker/Hardcore", function(_, event, arg)
		if event == "NAME_PLATE_UNIT_ADDED" then look(arg)
		elseif event == "PLAYER_TARGET_CHANGED" then look("target")
		elseif event == "UPDATE_MOUSEOVER_UNIT" then look("mouseover")
		-- (Self-Found can be turned off at an Apprentice Watcher: looked at again after each talk)
		elseif readGame() then changed() end
	end))
	if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(2, ftpTimed("Tracker/Hardcore timer", spots)) end
	if api.addSlash then
		api.addSlash("hardcore", "Hardcore and Self-Found: what the addon sees, and your locked dungeons", function(_, say)
			local function word(v, byGame) return v and (byGame and "yes" or "yes (your switch)") or "no" end
			say(("Hardcore: %s. Self-Found: %s."):format(word(api.hardcore(), game.hard), word(api.selfFound(), game.self)))
			for _, l in ipairs(api.hardcoreLocks()) do say(("%s: locked, %s"):format(l.name, api.hardcoreLockText(l))) end
		end)
	end
end

api.pageDeclarers = api.pageDeclarers or {}
api.pageDeclarers[#api.pageDeclarers + 1] = function(k)
	local db = ns.db
	k.page("hardcore", "quests", "Hardcore")
	k.pageByKey.hardcore.cardTitle = "One life"
	k.heading("This character")
	k.check("Hardcore character", function() return api.hardcore() end, api.setHardcore, function() return not game.hard end)
	k.help("on by itself in the Hardcore ruleset. Turn it on for your own Hardcore rules on another ruleset. The corpse run helper hides, and your locked dungeons show in the instance tooltip and the Gear Finder")
	k.check("Self-Found character", function() return api.selfFound() end, api.setSelfFound, function() return not game.self end)
	k.help("on by itself for a Self-Found character. The Gear Finder then leaves out gear from the auction house, and items show no auction prices")
	k.heading("Danger warnings")
	k.check("Warn about dangerous creatures", function() return db.hardcoreWarn ~= false end,
		function(v) db.hardcoreWarn = v and true or false; if not v and strip then strip:Hide() end end)
	k.help("Hardcore characters only: a red strip when you see a hostile elite, a rare, or a creature far above your level. Not in dungeons and raids")
	k.check("Warn near the spots of dangerous rares", function() return db.hardcoreSpots ~= false end,
		function(v) db.hardcoreSpots = v and true or false end, function() return db.hardcoreWarn ~= false end, 1)
	k.check("With a sound", function() return db.hardcoreSound ~= false end,
		function(v) db.hardcoreSound = v and true or false end, function() return db.hardcoreWarn ~= false end, 1)
	k.pageByKey.hardcore.reset = k.reset
end
