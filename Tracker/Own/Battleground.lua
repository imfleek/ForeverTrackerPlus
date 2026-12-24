-- ForeverTrackerPlus: our own tracker, phase 5 (OWN_TRACKER_PLAN.md): a Battlegrounds section with timer bars.
--
-- User: "add a Battlegrounds section to the tracker, and add timer bars" like the ones other battleground addons show,
-- without needing another addon. Our own code; only game facts (event names, map node art numbers, timer lengths,
-- widget IDs) were looked up.
--
--   battlegrounds  by GetInstanceInfo's instance ID: Warsong Gulch, Arathi Basin, Alterac Valley, Eye of the Storm, and
--                  Darkspear Islands (WoW Forever: Eye of the Storm with other art, so its rules; instance 2997, also
--                  16606 (user) and its English name)
--   start          START_TIMER, else the "begins in 1 minute / 30 seconds" battleground message: "Battle begins"
--   nodes          AREA_POIS_UPDATED: a map node whose art turns to "taken by Alliance / Horde" starts a bar for the
--                  time until it is captured (Arathi Basin 60 s, Alterac Valley 300 s on Forever); its art changing
--                  again stops it. The first look after you enter only notes the nodes (their start time is unknown).
--   warnings       a node of your side taken: a chat line and a sound, again 10 s before it is lost (db.ownBgWarn)
--   flags          the battleground message "... captured the ...": "Flag respawns" (Warsong Gulch 12 s; Eye of the
--                  Storm 21 s, Darkspear Islands 23 s, also on "taken the flag"); who holds each flag, from the
--                  "picked up / taken / dropped / returned / captured" messages (English)
--   resurrection   (3.3.4) the spirit healer raises the dead in waves, 31.5 s apart, the first 1.5 s after the gates
--                  open: "Resurrection" counts down to the next one and starts again by itself. Set right by the
--                  healer's own time when you are near one, when you are raised there, and when several of your
--                  team come back at once
--   queues         each battleground queue: time waited (against the estimate), the time left to enter on an invite
--   score          the score bars at the top of the screen (a double status bar widget) and each side's points per
--                  second: in Arathi Basin and Darkspear Islands from the bases held (widgets 1645 / 7860, fixed
--                  points per base count), else
--                  measured over the last 30 s (a flag capture's jump left out); who wins, when, the end score. The
--                  bar is set again only when the bases change or its end moves by more than 3 s
--   time left      a top-of-screen widget whose text holds the time left ("12 min", "4:30")
--   draw           Frame.lua draws the section as a block above the Quests header; each timer line gets a bar here
--                  (faction color, time at the right), moved on by a light ticker while bars run
--   /qt bg         what the game reports here: instance, map, nodes with their art numbers, widgets, timers
--
-- RULE (tests/own_tracker_rules_test.lua): nothing here touches Blizzard's frames; reads and our own frames only.
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function now() return GetTime and GetTime() or 0 end
local function try(fn, ...)
	if type(fn) ~= "function" then return false end
	return pcall(fn, ...)
end

-- instance IDs (GetInstanceInfo's 8th value)
local KINDS = {
	[489] = "wsg", [2106] = "wsg", [726] = "wsg",
	[529] = "ab", [2107] = "ab", [1681] = "ab", [2177] = "ab",
	[30] = "av", [2197] = "av",
	[566] = "eots", [968] = "eots",
	[16606] = "eots", -- Darkspear Islands (user)
	[2997] = "eots", -- Darkspear Islands (its instance ID, a game fact; 3.2.10)
}
local NAMES = { ["Darkspear Islands"] = "eots" }
local function isDarkspear(id, name) return id == 2997 or id == 16606 or name == "Darkspear Islands" end
local isRetail = WOW_PROJECT_ID and WOW_PROJECT_MAINLINE and WOW_PROJECT_ID == WOW_PROJECT_MAINLINE
-- seconds from "taken" to "captured" for a node
local function captureTime(kind, id, name)
	if kind == "ab" then return 60 end
	-- 3.2 (user): Darkspear Islands' bases (Cove, Tower, Camp, Ruins) are taken as Arathi Basin's: 60 s
	if isDarkspear(id, name) then return 60 end
	if kind == "av" then
		if id == 2197 then return 241 end
		return isRetail and 242 or 300
	end
end
local FLAG_RESPAWN = { wsg = 12, eots = 21 }
-- each bar's icon (game art; which one goes with which bar looked up, user): a map node's own art for
-- node bars (the map's POI icon sheet, the "taken" art), the flag art from the same sheet, item and spell icons else
local POI_SHEET, FLAG_POI = 136441, 45 -- Interface\Minimap\POIIcons, its flag
local ICON = {
	start = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Swords",
	time = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Hourglass",
	flag = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\BannerRed", -- without the map's icon sheet
	enter = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Gate",
	Alliance = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\BannerBlue",
	Horde = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\BannerRed",
	rez = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Heal",
}
local QUEUE_ICONS = { ["Warsong Gulch"] = ICON.flag, ["Arathi Basin"] = ICON.enter,
	["Alterac Valley"] = ICON.start, ["Darkspear Islands"] = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Map" } -- 3.3.4: our own pictures
local function queueIcon(map) return QUEUE_ICONS[map] or "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Question" end -- else a question mark
api.bgIcons = ICON -- for tests
-- map node art (textureIndex) that means "taken, being captured": Alliance / Horde pairs (graveyard, tower, mine,
-- lumber mill, blacksmith, farm, stables, workshop, hangar, docks, refinery, market, ruins, shrine)
local CONTESTED = {}
for _, pair in ipairs({ { 4, 14 }, { 9, 12 }, { 17, 19 }, { 22, 24 }, { 27, 29 }, { 32, 34 }, { 37, 39 }, { 137, 139 },
	{ 142, 144 }, { 147, 149 }, { 152, 154 }, { 208, 209 }, { 213, 214 }, { 218, 219 } }) do
	CONTESTED[pair[1]], CONTESTED[pair[2]] = "Alliance", "Horde"
end
api.bgContestedArt = CONTESTED -- for /ftp bg and tests
-- the score bars at the top of the screen (double status bar widgets), the first one shown is used
local SCORE_WIDGETS = { 7467, 1671, 2074, 5153, 1689 }
local SCORE_JUMP = 65 -- a bigger step in one second is a flag capture, not the bases' points


local bg -- { kind, id, name } while in a battleground
local bars = {} -- { key, label, side, start, dur, up = counts up, fill = fixed fill, warn = our node }
local nodes = {} -- node name -> its last art number
local carriers = {} -- "Alliance" / "Horde" flag -> who holds it
local queues = {} -- queue bars, outside the battleground too
local scores = {} -- { t, a, h, da, dh } one per second
-- 3.3.4 (the Trail look, below): each base's owner as seen here, the score now { a, h, max }, the carriers' health
local owners, health, cur = {}, {}, nil
local checkArt, paintLive, paintHealth, paintCur, fallsFs -- (below)
local ticker, poller
local lastBases -- "Alliance:Horde" bases held at the last score look
local stepSeen = {} -- side -> { score, at }: when its score last went up (the win timer)
-- 3.2 animations (user): a dropped flag's time, its pop done, each carrier line's font string, the last shake
local dropped, dropPinged, carrierFs, lastShake = {}, {}, {}, {}
local function animOk(kind) return api.animEnabled and api.animEnabled(kind) or false end
local carrierTick, resultTick -- (below)

local function changed()
	if api.ownBgChanged then api.ownBgChanged() end
end
local function db() return ns.db or {} end
local function mySide()
	local f = UnitFactionGroup and UnitFactionGroup("player")
	return (f == "Alliance" or f == "Horde") and f or nil
end

local function find(list, key) for i, b in ipairs(list) do if b.key == key then return b, i end end end
local function stopBar(key)
	local b, i = find(bars, key)
	if b and b.ending then return end -- a captured base flashes out first (the ticker takes it away)
	if i then table.remove(bars, i); changed() end
end
-- 3.2 (user): a base captured: its bar stays 0.8 s, full, and flashes in its side's colour (Animations.lua)
local function endWithFlash(b)
	if not b or b.ending or not b.key:find("^node:") or not animOk("bgcapture") then return false end
	b.ending, b.fill = now(), 1
	changed()
	return true
end
local function startBar(key, label, side, dur, extra)
	if not dur or dur <= 0 then return end
	local _, i = find(bars, key)
	if i then table.remove(bars, i) end
	local b = { key = key, label = label, side = side, start = now(), dur = dur }
	for k, v in pairs(extra or {}) do b[k] = v end
	bars[#bars + 1] = b
	if ticker then ticker:Show() end
	changed()
	return b
end
-- a bar whose end moves (score, time left): kept, its end set again; drawn anew only when it is new
local function setBar(key, label, side, dur, extra)
	local b = find(bars, key)
	if not b then return startBar(key, label, side, dur, extra) end
	local relabel = b.label ~= label or b.side ~= side
	if b.side ~= side and b.side and side ~= "none" then b.swapFrom, b.swapAt = b.side, now() end -- 3.2: the flip
	b.label, b.side, b.start, b.dur = label, side, now(), dur
	for k, v in pairs(extra or {}) do b[k] = v end
	if relabel then changed() end
	return b
end
api.bgStartBar, api.bgStopBar = startBar, stopBar -- for tests

local function left(b) return math.max(b.dur - (now() - b.start), 0) end
local function clock(s)
	s = math.max(math.ceil(s), 0)
	return ("%d:%02d"):format(math.floor(s / 60), s % 60)
end

---------------------------------------------------------------------------------------------------------------------
-- 3.3.4 (user: "Add the resurrection timer"): the next resurrection wave
local REZ_WAVE, REZ_FIRST = 31.5, 1.5 -- seconds between waves; the first one after the gates open (game facts)
local rez = { dead = {}, back = {} } -- near = at a spirit healer; dead[unit]; back = when team members came back
local function rezReset()
	rez.near = nil
	for k in pairs(rez.dead) do rez.dead[k] = nil end
	for i = #rez.back, 1, -1 do rez.back[i] = nil end
end
-- the next wave comes in this many seconds (the bar is full at the start of a wave)
local function rezIn(secs)
	if not bg or bg.resultShown then return end
	local dur = math.max(REZ_WAVE, secs)
	local b = find(bars, "rez") or startBar("rez", "Resurrection", "none", dur, { icon = ICON.rez, loop = REZ_WAVE })
	b.start, b.dur = now() - (dur - secs), dur
	changed()
end
-- a wave is now: the bar flashes green (bgwave), once for each wave
local function rezWave(b)
	if b and now() - (b.waveAt or -60) > 5 then b.waveAt = now() end
end
-- at a spirit healer the game tells the time, in whole seconds; a difference of up to 1 s is left alone
local function rezHealer()
	if not bg then return end
	local ok, s = try(GetAreaSpiritHealerTime)
	if not ok or isSecret(s) or type(s) ~= "number" or s <= 0 or s > 60 then return end
	rez.near = true
	local b = find(bars, "rez")
	if not b or math.abs(left(b) - (s + 0.5)) > 1 then rezIn(s + 0.5) end
end
-- several of your team back to life within 1.5 s: a wave (one alone can be a player's spell)
local function rezTeam()
	if not bg or bg.resultShown or db().bgRez == false or not UnitIsDeadOrGhost then return end
	local n = GetNumGroupMembers and GetNumGroupMembers() or 0
	if isSecret(n) or type(n) ~= "number" then return end
	local t, back = now(), rez.back
	for i = 1, 40 do
		local unit = "raid" .. i
		local dead
		if i <= n then
			dead = UnitIsDeadOrGhost(unit)
			if isSecret(dead) then return end
		end
		if rez.dead[unit] and i <= n and not dead then back[#back + 1] = t end
		rez.dead[unit] = dead and true or nil
	end
	while back[1] and t - back[1] > 1.5 do table.remove(back, 1) end
	if #back >= (n > 15 and 4 or 2) then
		local first = back[1]
		for i = #back, 1, -1 do back[i] = nil end
		rezIn(REZ_WAVE - (t - first))
		rezWave(find(bars, "rez"))
	end
end
local function rezEvent(event)
	if not bg then return end
	if event == "AREA_SPIRIT_HEALER_IN_RANGE" then
		rezHealer()
	elseif event == "AREA_SPIRIT_HEALER_OUT_OF_RANGE" then
		rez.near = nil
	elseif event == "PLAYER_UNGHOST" then
		-- raised at the healer, not at your own corpse
		if rez.near then rezIn(REZ_WAVE); rezWave(find(bars, "rez")) end
	elseif event == "GROUP_ROSTER_UPDATE" then
		-- "raid5" can be another player now: look again who is dead
		for k in pairs(rez.dead) do rez.dead[k] = nil end
	elseif event == "PVP_MATCH_STATE_CHANGED" then
		local ok, state = try(C_PvP and C_PvP.GetActiveMatchState)
		if ok and not isSecret(state) and state == 3 then -- 3: the gates are open
			if api.bgNewMatch then api.bgNewMatch() end
			if not find(bars, "rez") then rezIn(REZ_WAVE + REZ_FIRST) end
		end
	end
end
api.bgRezEvent, api.bgRezTeam = rezEvent, rezTeam -- for tests

local function warn(text)
	if db().ownBgWarn == false then return end
	if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cffff4040" .. text .. "|r") end
	if PlaySound then (root.playSound or pcall)(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959) end
end
api.bgWarnForTests = warn

---------------------------------------------------------------------------------------------------------------------
-- Where we are
local function readPlace()
	local name, itype, _, _, _, _, _, id
	if GetInstanceInfo then name, itype, _, _, _, _, _, id = GetInstanceInfo() end
	if isSecret(name) then name = nil end
	local kind = (id and KINDS[id]) or (name and NAMES[name])
	if not kind and itype == "pvp" then kind = "other" end
	if not kind then return nil end
	return { kind = kind, id = id, name = type(name) == "string" and name or "Battleground" }
end

local function mapPOIs()
	local out = {}
	local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
	local poi = C_AreaPoiInfo
	if not (map and poi and poi.GetAreaPOIForMap and poi.GetAreaPOIInfo) then return out, map end
	local ok, ids = pcall(poi.GetAreaPOIForMap, map)
	if not ok or type(ids) ~= "table" then return out, map end
	for _, pid in ipairs(ids) do
		local okI, info = pcall(poi.GetAreaPOIInfo, map, pid)
		if okI and type(info) == "table" and type(info.name) == "string" and not isSecret(info.name) then
			out[#out + 1] = { id = pid, name = info.name, art = info.textureIndex, atlas = info.atlasName }
		end
	end
	return out, map
end

-- a node's art changed: taken (a bar to its capture) or settled (the bar goes)
local function scanNodes(first)
	if not bg then return end
	local dur = captureTime(bg.kind, bg.id, bg.name)
	if not dur then return end
	local mine, moved = mySide(), false
	for _, p in ipairs((mapPOIs())) do
		local side = CONTESTED[p.art]
		local before = nodes[p.name]
		if not first and before ~= nil and p.art ~= before then
			moved = true
			if side then
				owners[p.name] = nil
				-- taken by the other side from ours: a warning now and 10 s before it is lost
				local ours = mine and side ~= mine
				startBar("node:" .. p.name, p.name, side, dur, { warn = ours or nil, poi = p.art })
				if ours then warn(("%s is being taken by the %s!"):format(p.name, side)) end
			else
				local nb = find(bars, "node:" .. p.name)
				-- 3.3.4: a bar a chat message started a moment ago: the map's new picture is a base being taken, one
				-- we do not know (Darkspear Islands), not a base that is settled
				local fresh = nb and nb.said and now() - nb.start < 5
				-- the time was up: the side that took it holds it; before that: the other side kept it
				if nb and nb.side and not fresh then
					local took = nb.ending or left(nb) <= 5
					owners[p.name] = took and nb.side or (nb.side == "Alliance" and "Horde" or "Alliance")
				elseif not nb then owners[p.name] = nil end
				if not fresh and not (nb and left(nb) <= 5 and endWithFlash(nb)) then stopBar("node:" .. p.name) end
			end
		elseif not side and before ~= nil and first then
			stopBar("node:" .. p.name)
		end
		if first and before ~= nil and p.art ~= before then owners[p.name] = nil end -- changed while you were away
		nodes[p.name] = p.art or false
	end
	if moved then changed() end -- (a base settled: its ring)
end
api.bgScanNodes = scanNodes -- for tests

-- the game's word that this match is over (nil: not over; a secret: not known)
local function matchOver()
	local ok, winner = try(GetBattlefieldWinner)
	return ok and winner ~= nil
end
-- the gates of a new match: its result is still to come
local function newMatch() if bg and bg.resultShown and not matchOver() then bg.resultShown = nil end end
api.bgNewMatch = newMatch
local function enter()
	local old, was = bg, bg and bg.kind
	bg = readPlace()
	-- 3.3.4: a loading screen in the same match keeps its record: the result was shown (it came a second time)
	if bg and old and old.kind == bg.kind and old.id == bg.id then bg.resultShown = old.resultShown end
	if not bg or (was and bg.kind ~= was) then
		for i = #bars, 1, -1 do bars[i] = nil end
		for k in pairs(nodes) do nodes[k] = nil end
		for k in pairs(carriers) do carriers[k] = nil end
		for i = #scores, 1, -1 do scores[i] = nil end
		lastBases = nil
		rezReset()
		for k in pairs(stepSeen) do stepSeen[k] = nil end
		cur = nil
		for _, t in ipairs({ dropped, dropPinged, carrierFs, lastShake, owners, health }) do for k in pairs(t) do t[k] = nil end end
	end
	if bg then scanNodes(true); rezHealer() end
	if poller and (bg or #queues > 0) then poller:Show() end
	changed()
end
api.bgEnter = enter -- for tests

-- "The battle for X begins in 1 minute." / "... 30 seconds." (and "2 minutes"): the seconds, or nil
local function countdownFrom(msg)
	local m = msg:lower()
	if not m:find("begin", 1, true) then return nil end
	local n, unit = m:match("(%d+)%s*(%a+)")
	n = tonumber(n)
	if not n then return nil end
	if unit:find("^minute") then return n * 60 end
	if unit:find("^second") then return n end
end
api.bgCountdownFrom = countdownFrom -- for tests

-- which flag a message is about: "Alliance" / "Horde" flag named in it, else (Eye of the Storm) the one flag
local function flagOf(m, event)
	if m:find("alliance flag", 1, true) then return "Alliance" end
	if m:find("horde flag", 1, true) then return "Horde" end
	if bg and bg.kind == "eots" then return "Flag" end
	-- "X captured the flag" without its name: the one the other side held
	if event == "CHAT_MSG_BG_SYSTEM_ALLIANCE" then return "Horde" end
	if event == "CHAT_MSG_BG_SYSTEM_HORDE" then return "Alliance" end
end
local function setCarrier(flag, who)
	if flag and who then dropped[flag] = nil end
	if flag and carriers[flag] ~= who then carriers[flag] = who; health[flag] = nil; changed() end
end
-- 3.2 (user): a dropped flag shows "dropped" (its line pops once) until it is picked up or returned
local function setDropped(flag)
	if not flag then return end
	carriers[flag], health[flag] = nil, nil
	dropped[flag] = now()
	changed()
end

-- 3.2 (user: Darkspear Islands' base timers did not show): a base is also read from the battleground messages,
-- whatever its map art: "X has assaulted the Ruins!", "X claims the Camp!" start its bar (the side: the message's
-- channel), "The Horde has taken the Ruins!" ends it (captured), "X has defended the Tower!" stops it.
-- Its name is the map's name for that base when one matches ("Cove": "Shipwrecked Cove").
local function baseName(text)
	local low = text:lower()
	for name in pairs(nodes) do
		local n = name:lower()
		if n == low or n:find(low, 1, true) or low:find(n, 1, true) then return name end
	end
	return (text:gsub("^%l", string.upper))
end
local function onBaseMessage(event, msg)
	local side = event == "CHAT_MSG_BG_SYSTEM_HORDE" and "Horde" or event == "CHAT_MSG_BG_SYSTEM_ALLIANCE" and "Alliance" or nil
	local assault = msg:match("[Aa]ssaulted the (.-)[!%.]") or msg:match("[Cc]laims the (.-)[!%.]")
	local taken = msg:match("[Hh]as taken the (.-)[!%.]")
	local defended = msg:match("[Dd]efended the (.-)[!%.]")
	if taken and taken:lower():find("flag", 1, true) then taken = nil end
	local dur = captureTime(bg.kind, bg.id, bg.name)
	if assault and side and dur then
		local name = baseName(assault)
		owners[name] = nil
		if not find(bars, "node:" .. name) then
			local mine = mySide()
			local ours = mine and side ~= mine
			startBar("node:" .. name, name, side, dur, { warn = ours or nil, said = true })
			if ours then warn(("%s is being taken by the %s!"):format(name, side)) end
		end
		return true
	end
	if taken or defended then
		local name = baseName(taken or defended)
		local b = find(bars, "node:" .. name)
		-- "The Horde has taken ...": the side in the text, else the message's channel
		owners[name] = taken and msg:match("[Tt]he (%a+) ha[sv]e? taken") or side
		if owners[name] ~= "Alliance" and owners[name] ~= "Horde" then owners[name] = side end
		changed()
		if b and not (taken and endWithFlash(b)) then stopBar(b.key) end
		return true
	end
end
api.bgBaseMessage = onBaseMessage -- (tests)

local function onSystem(event, msg)
	if not bg or type(msg) ~= "string" or isSecret(msg) then return end
	local m = msg:lower()
	if event ~= "CHAT_MSG_BG_SYSTEM_NEUTRAL" and onBaseMessage(event, msg) then return end
	if event == "CHAT_MSG_BG_SYSTEM_NEUTRAL" then
		local s = countdownFrom(msg)
		if s then newMatch(); startBar("start", "Battle begins", "none", s, { icon = ICON.start })
		elseif m:find("has begun", 1, true) or m:find("let the battle", 1, true) then stopBar("start") end
		if bg.kind == "eots" and m:find("dropped", 1, true) then setDropped("Flag") end
		return
	end
	-- who holds a flag: "Grunt picked up the Alliance flag!", "The Alliance Flag was picked up by Grunt!", "Grunt has
	-- taken the flag!" (Eye of the Storm); "dropped", "returned", "captured" free it
	local who = msg:match("^(.-) picked up the ") or msg:match("[Pp]icked up by (.-)!?$")
		or (bg.kind == "eots" and msg:match("^(.-) has taken the flag"))
	if who and who ~= "" then setCarrier(flagOf(m, event), who) end
	if m:find("dropped", 1, true) then
		setDropped(flagOf(m, event))
	elseif m:find("returned", 1, true) or m:find("captured the", 1, true) then
		local flag = flagOf(m, event)
		if flag then dropped[flag] = nil end
		setCarrier(flag, nil)
	end
	local respawn = FLAG_RESPAWN[bg.kind]
	-- 3.2.10: Darkspear Islands' flag comes back after 23 s (a game fact), not Eye of the Storm's 21 s
	if respawn and isDarkspear(bg.id, bg.name) then respawn = 23 end
	if respawn and (m:find("captured the", 1, true) or (bg.kind == "eots" and m:find("taken the flag", 1, true)
		and not who)) then
		startBar("flag", "Flag respawns", "none", respawn, { poi = FLAG_POI, icon = ICON.flag })
	end
end
api.bgSystemMessage = onSystem -- for tests

---------------------------------------------------------------------------------------------------------------------
-- Queues (outside the battleground too)
local function readQueues()
	local seen = {}
	local n = (GetMaxBattlefieldID and tonumber((GetMaxBattlefieldID()))) or 0
	for i = 1, n do
		local ok, status, map, _, _, suspended = try(GetBattlefieldStatus, i)
		if ok and type(map) == "string" and not isSecret(map) and not isSecret(status) then
			local key = "queue:" .. i
			if status == "queued" then
				local _, waited = try(GetBattlefieldTimeWaited, i)
				local _, est = try(GetBattlefieldEstimatedWaitTime, i)
				waited, est = (tonumber(waited) or 0) / 1000, (tonumber(est) or 0) / 1000
				local b = find(queues, key)
				if not b or b.up ~= true then
					if b then for j, q in ipairs(queues) do if q == b then table.remove(queues, j) end end end
					b = { key = key, up = true }
					queues[#queues + 1] = b
					changed()
				end
				-- 3.2 (user): a paused queue does not count on; its time stays where it stopped
				if suspended and not isSecret(suspended) then
					b.frozen = b.frozen or waited
					waited = b.frozen
				else
					b.frozen = nil
				end
				local label = map .. " queue" .. (b.frozen and " (paused)" or "")
				if b.label and b.label ~= label then changed() end
				b.label, b.side, b.start, b.dur = label, "queue", now() - waited, est
				b.icon = queueIcon(map)
				seen[key] = true
			elseif status == "confirm" then
				local _, s = try(GetBattlefieldPortExpiration, i)
				s = tonumber(s)
				if s and s > 0 then
					local b = find(queues, key)
					if not b or b.up then
						if b then for j, q in ipairs(queues) do if q == b then table.remove(queues, j) end end end
						b = { key = key }
						queues[#queues + 1] = b
						changed()
					end
					b.label, b.side, b.start, b.dur = "Enter " .. map, "none", now(), s
					b.icon = ICON.enter
					b.confirm = true -- 3.2: it bounces, and pulses red in its last 15 s
					seen[key] = true
				end
			end
		end
	end
	for i = #queues, 1, -1 do
		if not seen[queues[i].key] then table.remove(queues, i); changed() end
	end
	if #queues > 0 and ticker then ticker:Show() end
end
api.bgReadQueues = readQueues -- for tests

---------------------------------------------------------------------------------------------------------------------
-- Score estimate and time left (once a second in a battleground)
local function readScore()
	local w = C_UIWidgetManager
	if not (w and w.GetDoubleStatusBarWidgetVisualizationInfo) then return end
	for _, id in ipairs(SCORE_WIDGETS) do
		local ok, info = pcall(w.GetDoubleStatusBarWidgetVisualizationInfo, id)
		if ok and type(info) == "table" and info.shownState ~= 0 then
			local a, h = tonumber(info.leftBarValue), tonumber(info.rightBarValue)
			local max = tonumber(info.leftBarMax) or tonumber(info.rightBarMax)
			if a and h and max and max > 0 and not isSecret(info.leftBarValue) then return a, h, max, id end
		end
	end
end
-- bases each side holds, from the base icons at the top of the screen (Arathi Basin on Forever: widget 1645;
-- 3.2.10: Darkspear Islands: 7860; an icon per base, state 2 = held): Alliance, Horde, or nil
local BASES_WIDGET, DSI_BASES_WIDGET = 1645, 7860
local function basesWidget()
	return (bg and isDarkspear(bg.id, bg.name)) and DSI_BASES_WIDGET or BASES_WIDGET
end
local function readBases()
	local w = C_UIWidgetManager
	if not (w and w.GetDoubleStateIconRowVisualizationInfo) then return end
	local ok, info = pcall(w.GetDoubleStateIconRowVisualizationInfo, basesWidget())
	if not ok or type(info) ~= "table" or info.shownState == 0 then return end
	local function held(icons)
		local n = 0
		for _, i in ipairs(type(icons) == "table" and icons or {}) do if i.iconState == 2 then n = n + 1 end end
		return n
	end
	if type(info.leftIcons) ~= "table" then return end
	return held(info.leftIcons), held(info.rightIcons)
end
-- points per second for 0..5 bases held (Arathi Basin on Forever; a game fact)
local AB_RATE = { [0] = 0, 0.8333, 1.1111, 1.6667, 3.3333, 30 }
local AB_STEP = 10 -- the score goes up 10 at a time (user)
-- 3.2.10: Darkspear Islands (game facts): a tick each 2 s, its points by the bases held (1-4); a flag capture
-- adds more at once (75/85/100/200), which the next look takes in
local DSI_TICK, DSI_POINTS = 2, { [0] = 0, 2, 3, 4, 50 }
-- the fixed score rules here: { step = points a step, interval = seconds a step } for n bases, or nil
local function fixedRule(n)
	if not bg then return nil end
	if isDarkspear(bg.id, bg.name) then
		local p = DSI_POINTS[n]
		if not p then return nil end
		return { step = p > 0 and p or 1, interval = p > 0 and DSI_TICK or math.huge }
	end
	if bg.kind == "ab" then
		local r = AB_RATE[n]
		if not r then return nil end
		return { step = AB_STEP, interval = r > 0 and AB_STEP / r or math.huge }
	end
end
local function fixedScore() return bg and (bg.kind == "ab" or isDarkspear(bg.id, bg.name)) end
-- 3.2 (user: "the win timer is off by 3 seconds"): the score goes up 10 at a time, once each AB_STEP / rate seconds;
-- the next step comes one interval after the last one seen, not one interval from now. When each side's score last
-- went up is kept (the score is looked at 5 times a second), so the time is to the step, not up to a step too long.
local function noteStep(side, score)
	local s = stepSeen[side]
	-- (the first look: taken as a step now; the next step seen sets it right)
	if not s or s.score ~= score then stepSeen[side] = { score = score, at = now() } end
end
-- seconds to the next step of this side (interval: seconds a step)
local function firstStep(side, interval)
	local s = stepSeen[side]
	if not s or not s.at then return interval end
	local wait = interval - ((now() - s.at) % interval)
	if wait < 1e-6 then return interval end
	return wait
end
api.bgStepSeenForTests = stepSeen
-- the bar is set again only when the bases change or its end moves by more than half a second (Arathi Basin; else
-- 3 s): it counts down steadily
local function showScore(side, secs, fa, fh, fill, force)
	local b = find(bars, "score")
	local slack = fixedScore() and 0.5 or 3 -- (an estimate from the last 30 s moves more)
	if b and not force and math.abs(left(b) - secs) <= slack then b.fill = fill return end
	-- 3.2 (user): your side's score on the left ("Alliance wins 1160-2000" for a Horde player)
	local first, second = fa, fh
	if mySide() == "Horde" then first, second = fh, fa end
	setBar("score", ("%s wins %d-%d"):format(side, first, second), side, secs, { fill = fill, icon = ICON[side] })
end
local function scoreTick()
	local a, h, max = readScore()
	-- the score lines: laid out when a score comes or goes, moved on when it changes
	if (cur ~= nil) ~= (a ~= nil) or (cur and cur.max ~= max) then
		cur = a and { a = a, h = h, max = max } or nil
		changed()
	elseif cur and (cur.a ~= a or cur.h ~= h) then
		cur.a, cur.h = a, h
		if paintCur then paintCur() end
	end
	if not a then stopBar("score") return end
	-- Arathi Basin and (3.2.10) Darkspear Islands: the exact rate from the bases held, at once (user: another
	-- estimate is steady, ours jumped)
	local ba, bh = nil, nil
	if fixedScore() then ba, bh = readBases() end
	if ba and bh and checkArt then checkArt(ba, bh) end
	local qa, qh = ba and fixedRule(ba), bh and fixedRule(bh)
	if qa and qh then
		-- the score goes up in whole steps (user): the winner needs whole steps, the loser gets only whole steps by then
		noteStep("Alliance", a); noteStep("Horde", h)
		-- the time of the last step needed: the first step, then one interval each
		local function finish(sideName, score, q)
			if q.interval == math.huge then return math.huge end
			local n = math.ceil((max - score) / q.step)
			if n <= 0 then return 0 end
			return firstStep(sideName, q.interval) + (n - 1) * q.interval
		end
		local ta, th = finish("Alliance", a, qa), finish("Horde", h, qh)
		if ta == math.huge and th == math.huge then stopBar("score") return end
		local side, secs = "Alliance", ta
		if th < ta then side, secs = "Horde", th end
		-- the steps a side gets by then
		local function at(sideName, score, q)
			if q.interval == math.huge then return score end
			local first = firstStep(sideName, q.interval)
			if secs + 1e-6 < first then return score end
			return math.min(max, score + (math.floor((secs - first) / q.interval + 1e-6) + 1) * q.step)
		end
		local fa, fh = at("Alliance", a, qa), at("Horde", h, qh)
		local key = ba .. ":" .. bh
		showScore(side, secs, fa, fh, (side == "Alliance" and a or h) / max, key ~= lastBases)
		lastBases = key
		return
	end
	local t = now()
	local last = scores[#scores]
	local da, dh = 0, 0
	if last then
		da, dh = a - last.a, h - last.h
		-- a flag capture (or a lost score) is not the bases' rate
		if da > SCORE_JUMP or da < 0 then da = 0 end
		if dh > SCORE_JUMP or dh < 0 then dh = 0 end
	end
	scores[#scores + 1] = { t = t, a = a, h = h, da = da, dh = dh }
	while #scores > 1 and t - scores[1].t > 30 do table.remove(scores, 1) end
	local span = t - scores[1].t
	if span < 10 then return end
	local sa, sh = 0, 0
	for i = 2, #scores do sa, sh = sa + scores[i].da, sh + scores[i].dh end
	local ra, rh = sa / span, sh / span
	local ta = ra > 0 and (max - a) / ra or math.huge
	local th = rh > 0 and (max - h) / rh or math.huge
	if ta == math.huge and th == math.huge then stopBar("score") return end
	local side, secs = "Alliance", ta
	if th < ta then side, secs = "Horde", th end
	local fa = math.min(max, math.floor(a + ra * secs + 0.5))
	local fh = math.min(max, math.floor(h + rh * secs + 0.5))
	local b = find(bars, "score")
	showScore(side, secs, fa, fh, (side == "Alliance" and a or h) / max, b and b.side ~= side)
end
api.bgScoreTick = scoreTick -- for tests

-- "12 min", "4:30", "Time Remaining: 3 minutes": seconds, or nil
local function timeFrom(text)
	if type(text) ~= "string" or isSecret(text) then return nil end
	local m = text:lower()
	local mm, ss = m:match("(%d+):(%d%d)")
	if mm then return tonumber(mm) * 60 + tonumber(ss) end
	local n = tonumber(m:match("(%d+)%s*min"))
	if n then return n * 60 + (tonumber(m:match("(%d+)%s*sec")) or 0) end
	n = tonumber(m:match("(%d+)%s*sec"))
	return n
end
api.bgTimeFrom = timeFrom -- for tests
local function timeTick()
	local w = C_UIWidgetManager
	if not (w and w.GetTopCenterWidgetSetID and w.GetAllWidgetsBySetID and w.GetIconAndTextWidgetVisualizationInfo) then return end
	local okS, set = pcall(w.GetTopCenterWidgetSetID)
	local okW, list = pcall(w.GetAllWidgetsBySetID, okS and set or 0)
	if not okW or type(list) ~= "table" then return end
	for _, wi in ipairs(list) do
		local ok, info = pcall(w.GetIconAndTextWidgetVisualizationInfo, wi.widgetID)
		local s = ok and type(info) == "table" and info.shownState ~= 0 and timeFrom(info.text)
		if s and s > 0 then
			local b = find(bars, "time")
			-- the widget counts in steps (minutes): our bar keeps counting between them
			if not b or math.abs(left(b) - s) > 60 then setBar("time", "Time left", "none", s, { icon = ICON.time }) end
			return
		end
	end
end
api.bgTimeTick = timeTick -- for tests

---------------------------------------------------------------------------------------------------------------------
-- What Frame.lua draws: the battleground (soonest timer first, then who holds the flags) and the queues
-- each kind of bar and line can be turned off on the Battleground settings page (user); the timers keep running
local KIND_SETTING = { start = "bgStart", node = "bgNodes", flag = "bgFlag", score = "bgScore", time = "bgTime", rez = "bgRez" }
local function kindOn(key)
	local setting = KIND_SETTING[key:match("^[^:]+")]
	return not setting or db()[setting] ~= false
end
function api.ownBattleground()
	local out = {}
	if db().ownBg == false then return out end
	if bg then
		local list = {}
		for _, b in ipairs(bars) do if (left(b) > 0 or b.ending) and kindOn(b.key) then list[#list + 1] = b end end
		table.sort(list, function(a, b) return left(a) < left(b) end)
		local e = { title = bg.name, item = bg, lines = {} }
		for _, b in ipairs(list) do e.lines[#e.lines + 1] = { text = b.label, bar = b, extra = b } end
		for _, flag in ipairs({ "Alliance", "Horde", "Flag" }) do
			local name = flag == "Flag" and "Flag" or (flag .. " flag")
			if carriers[flag] and db().bgCarriers ~= false then
				e.lines[#e.lines + 1] = { text = name .. ": " .. carriers[flag], extra = { carrier = flag } }
			elseif dropped[flag] and now() - dropped[flag] < 20 and db().bgCarriers ~= false then
				e.lines[#e.lines + 1] = { text = name .. ": |cffff8080dropped|r", extra = { carrier = flag, dropped = dropped[flag] } }
			end
		end
		if #e.lines == 0 then e.lines[1] = { text = "No timers running", dim = true } end
		out[#out + 1] = e
	end
	if #queues > 0 and db().bgQueues ~= false and not bg then -- 3.2 (user): not while in a battleground
		local e = { title = "Queues", item = {}, lines = {} }
		for _, b in ipairs(queues) do e.lines[#e.lines + 1] = { text = b.label, bar = b, extra = b } end
		out[#out + 1] = e
	end
	return out
end

-- the bar on a timer line (Frame.lua calls it for each line; extra = the timer). The reputation bar's look (user):
-- the bronze-bordered box and shaded fill of Extras.lua's progress bars, the fill in the side's color, the name at the
-- left and the time at the right inside it
local widgets, used = {}, 0
local FILL = { Alliance = "Blue", Horde = "Red", none = "Yellow", queue = "Orange" }
local function frac(b)
	if b.up then return b.dur > 0 and math.min((b.frozen or (now() - b.start)) / b.dur, 1) or 0 end
	return b.fill or (b.dur > 0 and left(b) / b.dur or 0)
end
local function paint(w)
	local b = w.timer
	if not b then return end
	local f = frac(b)
	-- 3.2 animations (user): a captured base flashes out; a base's (10 s) or a ready queue's (15 s) last seconds pulse
	-- red; the win bar flips when the winning side changes; a ready queue's bar turns red in its last 15 s
	local l = left(b)
	if b.ending and w.qtsCapturedFor ~= b and api.animBgCaptured then
		w.qtsCapturedFor = b
		api.animBgCaptured(w, b.side)
	end
	if b.waveAt and w.qtsWaveFor ~= b.waveAt then
		w.qtsWaveFor = b.waveAt
		if api.animBgWave then api.animBgWave(w, now() - b.waveAt) end
	end
	if api.animBgPulse then
		local want = not b.ending and l > 0 and ((b.confirm and l <= 15) or (b.key:find("^node:") ~= nil and l <= 10))
		api.animBgPulse(w, want, b.confirm and "bgqueue" or "bgpulse")
	end
	if b.swapAt and w.qtsSwapFor ~= b.swapAt then
		w.qtsSwapFor = b.swapAt
		if now() - b.swapAt < 1 and api.animBgSwap then api.animBgSwap(w, b.swapFrom) end
	end
	local fillSide = b.side
	if b.confirm and l <= 15 and animOk("bgqueue") then fillSide = "Horde" end -- (the red fill)
	if w.pb and api.drawProgressBar then
		local file = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\BarFill" .. (FILL[fillSide] or "Yellow")
		api.drawProgressBar(w.pb, w, 0, w.fontFile, w.size, w.fontFlags, math.floor(f * 1000 + 0.5), 1000, "TOPLEFT",
			math.max(w:GetWidth() or 0, 20), w.barH, 0, "TOPLEFT", file)
		w.pb.text:Hide()
	end
	w.value = f
	if b.up then
		local waited = b.frozen or (now() - b.start)
		w.time:SetText(b.dur > 0 and (clock(waited) .. " / ~" .. clock(b.dur)) or clock(waited))
	else
		w.time:SetText(clock(left(b)))
	end
	if w.label:GetText() ~= b.label then w.label:SetText(b.label) end
end
-- 3.2 (user): a timer as one chat line: "Farm (Horde): 0:34", "Alliance wins 2000-1160 in 3:12"
function api.bgTimerText(b)
	if type(b) ~= "table" then return nil end
	local label = tostring(b.label or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
	if b.up then
		local waited = b.frozen or (now() - b.start)
		return ("%s: %s waited%s"):format(label, clock(waited), b.dur > 0 and (" (about " .. clock(b.dur) .. ")") or "")
	end
	local t = clock(left(b))
	if b.key == "score" then return ("%s in %s"):format(label, t) end
	if b.key:find("^node:") then return ("%s (%s): %s"):format(label, tostring(b.side), t) end
	return ("%s: %s"):format(label, t)
end
function api.bgTimerToChat(b)
	local text = api.bgTimerText(b)
	if not text then return end
	if root.chatInsert then root.chatInsert(text) end -- only into a chat box you opened (Bootstrap.lua)
end

function api.ownBgClicker(parent, fs, _, timer)
	if not timer then return end
	-- 3.2: a flag line (no bar): kept for the low health shake; a dropped flag's line pops once
	if timer.carrier then
		carrierFs[timer.carrier] = fs
		if timer.dropped and dropPinged[timer.carrier] ~= timer.dropped then
			dropPinged[timer.carrier] = timer.dropped
			if api.animBgDrop then api.animBgDrop(fs) end
		end
		return
	end
	used = used + 1
	local w = widgets[used]
	if not w then
		w = CreateFrame("Frame", nil, parent)
		w.pb = api.newProgressBar and api.newProgressBar(w)
		w.icon = w:CreateTexture(nil, "OVERLAY", nil, 1)
		w.label = w:CreateFontString(nil, "OVERLAY", nil, 2)
		w.label:SetJustifyH("LEFT")
		w.label:SetWordWrap(false)
		w.label:SetPoint("LEFT", w, "LEFT", 6, 0)
		w.time = w:CreateFontString(nil, "OVERLAY", nil, 2)
		w.time:SetJustifyH("RIGHT")
		w.time:SetPoint("RIGHT", w, "RIGHT", -6, 0)
		w.label:SetPoint("RIGHT", w.time, "LEFT", -4, 0)
		-- 3.2 (user): shift-click puts the timer in the chat box
		w:EnableMouse(true)
		w:SetScript("OnMouseUp", function(self)
			if IsShiftKeyDown and IsShiftKeyDown() and self.timer then api.bgTimerToChat(self.timer) end
		end)
		w:SetScript("OnEnter", function(self)
			if not GameTooltip then return end
			self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_LEFT")
			GameTooltip:AddLine(self.timer and self.timer.label or "", 1, 1, 1)
			GameTooltip:AddLine("Shift-click: put it in chat", 0.6, 0.85, 1)
			GameTooltip:Show()
		end)
		w:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
		for _, t in ipairs({ w.label, w.time }) do
			t:SetShadowOffset(1, -1)
			t:SetShadowColor(0, 0, 0, 1)
		end
		widgets[used] = w
	end
	local font = fs.GetFontObject and fs:GetFontObject()
	if font then w.label:SetFontObject(font); w.time:SetFontObject(font) end
	-- the bar's own count text needs a font before any text is set (user: "Font not set")
	local ffile, size, fflags = fs:GetFont()
	w.size = type(size) == "number" and size > 0 and size or 12
	w.fontFile = type(ffile) == "string" and ffile ~= "" and ffile or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
	w.fontFlags = fflags
	w.barH = api.progressBarSize and select(2, api.progressBarSize(w.size)) or (w.size + 5)
	-- the icon just left of the bar, as the icons left of the quest titles (user): their size (Quest titles > Icon
	-- size), 2 px from the bar, their opacity
	local isz = math.floor(14 * (tonumber(db().iconScale) or 1) + 0.5)
	w.icon:ClearAllPoints()
	w.icon:SetPoint("RIGHT", w, "LEFT", -2, 0)
	w.icon:SetSize(isz, isz)
	w.icon:SetAlpha(math.min(math.max(tonumber(db().iconAlpha) or 1, 0.1), 1))
	local getCoords = (C_Minimap and C_Minimap.GetPOITextureCoords) or GetPOITextureCoords
	local l, r, t, b
	if timer.poi and getCoords then
		local ok
		ok, l, r, t, b = pcall(getCoords, timer.poi)
		if not ok then l = nil end
	end
	if db().bgIcons == false then
		w.icon:Hide() -- Battleground settings: no icons
	elseif l and r and t and b then
		if api.softIcon then api.softIcon(w.icon, POI_SHEET, true) else w.icon:SetTexture(POI_SHEET) end
		w.icon:SetTexCoord(l, r, t, b)
		w.icon:Show()
	elseif timer.icon then
		if api.softIcon then api.softIcon(w.icon, timer.icon) else w.icon:SetTexture(timer.icon) end
		w.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) -- an item or spell icon: its frame cut off
		w.icon:Show()
	else
		w.icon:Hide()
	end
	w.label:SetText(timer.label)
	w.label:SetTextColor(1, 1, 1, 1)
	w.time:SetTextColor(1, 1, 1, 1)
	w:ClearAllPoints()
	w:SetPoint("TOPLEFT", fs, "TOPLEFT", -2, 2)
	w:SetPoint("TOPRIGHT", fs, "TOPRIGHT", 0, 2)
	w:SetHeight(w.barH)
	if w.timer ~= timer and not timer.ending and api.animBgReset then api.animBgReset(w) end
	w.timer = timer
	fs:SetAlpha(0) -- the bar shows the text
	paint(w)
	w:Show()
	if timer.confirm and not timer.bounced then
		timer.bounced = true
		if api.animBgBounce then api.animBgBounce(w) end
	end
	return w
end
function api.ownBgClickersReset() used = 0 end
function api.ownBgClickersDone()
	for i = used + 1, #widgets do widgets[i].timer = nil; widgets[i]:Hide() end
end
api.ownBgWidgetsForTests = function() return widgets, used end

-- 3.2 (user): a flag carrier's health under 35 %: their line shakes (again every 2 s while it stays low). Health is
-- known for your group, your target, focus and name plates only.
local function healthOf(name)
	if type(name) ~= "string" then return nil end
	local units = { "target", "focus" }
	for i = 1, 40 do units[#units + 1] = "raid" .. i end
	for i = 1, 4 do units[#units + 1] = "party" .. i end
	for i = 1, 40 do units[#units + 1] = "nameplate" .. i end
	for _, u in ipairs(units) do
		local ok, n = pcall(UnitName, u)
		-- a secret name (another player, in some places) is not compared: that errors (user: BugSack)
		if ok and type(n) == "string" and not isSecret(n) and n == name then
			local okH, h, m = pcall(function() return UnitHealth(u), UnitHealthMax(u) end)
			if okH and not isSecret(h) and not isSecret(m) and type(h) == "number" and type(m) == "number" and m > 0 then
				return h / m
			end
		end
	end
end
api.bgHealthOf = healthOf -- (tests)
carrierTick = function()
	local shake = animOk("bgcarrier") and api.animBgCarrier
	if not shake and not api.sectionKit then return end
	for flag, who in pairs(carriers) do
		local fs = carrierFs[flag]
		local h = fs and fs.IsShown and fs:IsShown() and healthOf(who) or nil
		health[flag] = h
		if shake and h and h < 0.35 and now() - (lastShake[flag] or -10) >= 2 then
			lastShake[flag] = now()
			api.animBgCarrier(fs)
		end
	end
	if paintHealth then paintHealth() end
end
api.bgCarrierTick = function() carrierTick() end -- (tests)
-- 3.2 (user): the battleground ended: a gold (won) or red (lost) banner (LevelBanner.lua)
resultTick = function()
	if not bg or bg.resultShown or not GetBattlefieldWinner then return end
	local ok, winner = pcall(GetBattlefieldWinner)
	if not ok or winner == nil or isSecret(winner) then return end
	bg.resultShown = true
	stopBar("rez") -- no more waves
	if not (animOk("bgresult") and api.showResultBanner) then return end
	local side = winner == 1 and "Alliance" or winner == 0 and "Horde" or nil
	local mine = mySide()
	local a, h = readScore()
	local score = a and (mine == "Horde" and ("%d-%d"):format(h, a) or ("%d-%d"):format(a, h)) or nil
	local sub = (side and (side .. " wins " .. bg.name) or bg.name) .. (score and ("  " .. score) or "")
	api.showResultBanner(side == nil and "draw" or (side == mine and "won" or "lost"), sub, side)
end
api.bgResultTick = function() resultTick() end -- (tests)

---------------------------------------------------------------------------------------------------------------------
-- 3.3.4: the section as in the concept art: when the battle is won as a big number, both scores on their way to the
-- star, the bases as rings that fill while they are taken, the flags, the next resurrection waves, the queues. Frame.lua
-- calls api.sectionDrawers.ownBgCollapsed (Recipes.lua says how); the bars above stay for when the toolkits are missing.
-- live: what the ticker moves on ({ timer, paint = fn(b, left) }); a ring belongs to its timer's name (rings), so an
-- animation on it does not jump to another timer
local view, live, rings, scoreRows = nil, {}, {}, nil
local SIDE = { Alliance = { 0.3, 0.553, 1 }, Horde = { 0.94, 0.322, 0.247 } }
local SIDE_TEXT = { Alliance = { 0.56, 0.72, 1 }, Horde = { 1, 0.48, 0.42 } }
local WAVE = { 0.62, 0.98, 0.65 }
local ART = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\"
-- Arathi Basin's bases by their map art (five numbers each, from the CONTESTED pairs), in the order they are drawn
-- (no picture of ours for the Stables: the map's own)
local BASE_ART = { { 36 }, { 26, "Anvil" }, { 31, "Flower" }, { 21, "Crate" }, { 16, "Ore" } }
local function baseArt(art)
	if type(art) ~= "number" then return nil end
	for i, b in ipairs(BASE_ART) do if art >= b[1] and art <= b[1] + 4 then return i, art - b[1], b[2] end end
end
-- who holds a base: only when it is known. Seen here: a base taken or defended while you were here (owners). Else the
-- map art (+2 Alliance, +4 Horde), but only after the game's own count of bases (readBases) agreed with it (artRight)
local artRight = false
local function sideOfArt(art)
	local _, n = baseArt(art)
	return n == 2 and "Alliance" or n == 4 and "Horde" or nil
end
local function ownerOf(name)
	if CONTESTED[nodes[name]] then return nil end
	return owners[name] or (artRight and bg and bg.kind == "ab" and sideOfArt(nodes[name])) or nil
end
api.bgOwnerOf = ownerOf -- (tests)
checkArt = function(ba, bh)
	if artRight or not bg or bg.kind ~= "ab" or ba == bh then return end -- (as many each: it would not tell the sides apart)
	local a, h = 0, 0
	for _, art in pairs(nodes) do
		local side = sideOfArt(art)
		if side == "Alliance" then a = a + 1 elseif side == "Horde" then h = h + 1 end
	end
	if a == ba and h == bh then artRight = true; changed() end
end

local function secondsText(b) return clock(left(b)) end
local function setText(fs, text) if fs:GetText() ~= text then fs:SetText(text) end end
-- the mouse on a timer: its name, Shift-click puts it in the chat (as on the bars)
local function mouse(f, timer, title, about)
	f.timer, f.ftpTitle, f.ftpAbout = timer, title, about
	if f.ftpMouse then return end
	f.ftpMouse = true
	f:EnableMouse(true)
	f:SetScript("OnMouseUp", function(self)
		if IsShiftKeyDown and IsShiftKeyDown() and self.timer then api.bgTimerToChat(self.timer) end
	end)
	f:SetScript("OnEnter", function(self)
		if not GameTooltip then return end
		self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:AddLine(self.timer and self.timer.label or self.ftpTitle or "", 1, 1, 1)
		if self.ftpAbout then GameTooltip:AddLine(self.ftpAbout, 0.8, 0.8, 0.8) end
		if self.timer then GameTooltip:AddLine("Shift-click: put it in chat", 0.6, 0.85, 1) end
		GameTooltip:Show()
	end)
	f:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
end
-- the ring of one timer or base, at the middle x, y. fx: the part that flashes and pulses (the filled ring)
local function ring(key, size, x, y)
	local K = api.sectionKit
	local r = rings[key]
	if not r then r = K.ring(view); r.fx = r.arc; rings[key] = r end
	r.ftpUsed = true
	r:SetSize(size, size)
	r:ClearAllPoints()
	r:SetPoint("CENTER", view, "TOPLEFT", x, -y)
	r:Show()
	return r
end
-- another timer on this ring: no flash or fade left on it
local function own(r, b)
	if r.ftpTimer == b then return end
	r.ftpTimer = b
	if (not b or not b.ending) and api.animBgReset then api.animBgReset(r.fx) end
	if (not b or not b.ending) and r.fx.SetAlpha then r.fx:SetAlpha(1) end
	if api.animBgPulse then api.animBgPulse(r.fx, false) end
end
local function pictureAlpha() return db().bgIcons == false and 0 or math.min(math.max(tonumber(db().iconAlpha) or 1, 0.1), 1) end
-- the map's own small picture of a base (its icon sheet) in a ring
local function mapPicture(r, art, size)
	local getCoords = (C_Minimap and C_Minimap.GetPOITextureCoords) or GetPOITextureCoords
	if type(art) ~= "number" or not getCoords then return end
	local ok, l, ri, t, b = pcall(getCoords, art)
	if not (ok and l and ri and t and b) then return end
	r.ftpFile = nil -- (the next Look sets its picture again)
	r.pic:ClearAllPoints()
	r.pic:SetPoint("CENTER")
	r.pic:SetSize(size * 0.55, size * 0.55)
	if api.softIcon then api.softIcon(r.pic, POI_SHEET, true) else r.pic:SetTexture(POI_SHEET) end
	r.pic:SetTexCoord(l, ri, t, b)
	r.pic:Show()
end

-- both scores: moved on when the game's score changes, without a new layout
local function paintScores()
	local s = scoreRows
	if not (s and cur and view and view:IsShown()) then return end
	local K = api.sectionKit
	local u = K.unit()
	for _, r in ipairs(s) do
		local value = r.side == "Alliance" and cur.a or cur.h
		local share = math.min(math.max(value / cur.max, 0), 1)
		local d = 25 * u
		local at = r.x + (r.w - d) * share
		r.fill:SetWidth(math.max(at - r.x, 0.01))
		r.ring:ClearAllPoints()
		r.ring:SetPoint("LEFT", view, "TOPLEFT", at, -r.y)
		local tw = K.fit(r.text, "title", 1.05, tostring(value))
		r.text:ClearAllPoints()
		-- the number right of the ring, or left of it when there is no room; the grey line leaves it free
		local after = at + d + 5 * u + tw
		if after <= r.x + r.w then
			r.text:SetPoint("LEFT", view, "TOPLEFT", at + d + 5 * u, -r.y)
			r.fill:SetWidth(math.max(at - r.x, 0.01))
		else
			r.text:SetPoint("RIGHT", view, "TOPLEFT", at - 5 * u, -r.y)
			r.fill:SetWidth(math.max(at - r.x - tw - 10 * u, 0.01))
			after = at + d
		end
		local from = math.min(after + 5 * u, r.x + r.w)
		r.back:ClearAllPoints()
		r.back:SetPoint("LEFT", view, "TOPLEFT", from, -r.y)
		r.back:SetSize(math.max(r.x + r.w - from, 0.01), 3 * u)
		r.back:SetShown(r.x + r.w - from > 2)
	end
end
local function drawScores(p, x, y, w, u)
	local K, T = api.sectionKit, api.trail
	local star, rowH = 20 * u, 29 * u
	local order = mySide() == "Horde" and { "Horde", "Alliance" } or { "Alliance", "Horde" } -- yours first (user)
	scoreRows = {}
	for i, side in ipairs(order) do
		local cy = y + (i - 0.5) * rowH
		local r = { side = side, x = x, y = cy, w = w - 32 * u }
		r.back = p:rect(x, cy, 1, 3 * u, T.C.line)
		r.fill = p:rect(x, cy - 1.5 * u, 1, 3 * u, SIDE[side])
		r.ring = ring("score:" .. side, 25 * u, x, cy)
		r.ring:Look({ size = 25 * u, icon = ICON[side], ring = SIDE[side], alpha = pictureAlpha() })
		r.text = p:text("title", 1.05, "", T.C.head)
		-- the win changes sides: the old side's colour folds away on the new winner's line (Animations.lua animBgSwap)
		r.strip = p:area(x, cy - 3 * u, r.w, 6 * u)
		scoreRows[i] = r
	end
	p:picture(K.ICONS .. "Star", star, x + w - star - 3 * u, y + rowH - 16 * u)
	local fs = p:text("line", 0.85, tostring(cur.max), T.C.big, 32 * u)
	fs:SetPoint("TOP", view, "TOPLEFT", x + w - 3 * u - star / 2, -(y + rowH + 5 * u))
	paintScores()
	return y + 2 * rowH
end

-- the bases: { name, art, bar }: Arathi Basin's five, Darkspear Islands' (seen or named), elsewhere the ones being taken
local DSI_NAMES = { "cove", "tower", "camp", "ruins" }
local function baseList(byKey)
	local list, seen = {}, {}
	local dark = isDarkspear(bg.id, bg.name)
	for name, art in pairs(nodes) do
		local order = bg.kind == "ab" and baseArt(art) or nil
		local is = order or byKey["node:" .. name] or owners[name]
		if not is and dark then
			for _, n in ipairs(DSI_NAMES) do if name:lower():find(n, 1, true) then is = true end end
		end
		if is and (bg.kind == "ab" or dark or byKey["node:" .. name]) then
			list[#list + 1] = { name = name, art = art, order = order or 9, bar = byKey["node:" .. name] }
			seen[name] = true
		end
	end
	for key, b in pairs(byKey) do
		local name = key:match("^node:(.+)")
		if name and not seen[name] then list[#list + 1] = { name = name, order = 9, bar = b } end
	end
	table.sort(list, function(m, n) if m.order ~= n.order then return m.order < n.order end return m.name < n.name end)
	return list
end
-- a base's name under its ring: two lines at most, smaller until its longest word fits
local function baseText(p, name, max)
	local K = api.sectionKit
	local fs = p:text("line", 0.85, "", api.trail.C.head)
	local wide = 0
	for word in name:gmatch("%S+") do wide = math.max(wide, (K.fit(fs, "line", 0.85, word))) end
	local whole = K.fit(fs, "line", 0.85, name)
	if whole > max then
		K.fit(fs, "line", 0.85 * math.min(1, math.max(max / math.max(wide, 1) * 0.96, 0.67)), name)
		fs:SetWordWrap(true)
		if fs.SetMaxLines then fs:SetMaxLines(2) end
		fs:SetWidth(max)
	end
	fs:SetJustifyH("CENTER")
	return fs, whole > max
end
local function drawBases(p, list, x, y, w, u)
	local T, C = api.trail, api.trail.C
	local per = math.min(#list, 5)
	local cell = w / math.max(per, 3)
	local size, most = math.min(34 * u, cell - 4 * u), 38 * u
	local steady = bg.kind == "ab" or isDarkspear(bg.id, bg.name) -- its bases stay: room for a time is always kept
	for from = 1, #list, per do
		local wraps, timed, names = false, steady, {}
		for i = from, math.min(from + per - 1, #list) do
			local e = list[i]
			local cx = x + (i - from + 0.5) * cell
			local fs, wrapped = baseText(p, e.name, cell - 3)
			fs:SetPoint("TOP", view, "TOPLEFT", cx, -(y + most + 2 * u))
			names[i], wraps, timed = cx, wraps or wrapped, timed or e.bar ~= nil
		end
		local timeY = y + most + (wraps and 25 or 14) * u
		for i = from, math.min(from + per - 1, #list) do
			local e, cx = list[i], names[i]
			local b, holder = e.bar, ownerOf(e.name)
			local r = ring("node:" .. e.name, size, cx, y + most / 2)
			own(r, b)
			local _, _, icon = baseArt(e.art)
			local taking = b and b.side or CONTESTED[e.art]
			local file = bg.kind == "ab" and icon and (ART .. "Icons\\" .. icon) or nil
			r:Look({ size = size, icon = file, ring = not b and SIDE[holder] or C.line, alpha = pictureAlpha(),
				share = b and frac(b) or nil, color = SIDE[taking] })
			if not file then mapPicture(r, e.art or b and b.poi, size) end
			mouse(r, b, e.name, holder and ("Held by the " .. holder) or taking and ("Being taken by the " .. taking) or nil)
			if b then
				local time = p:text("title", 1.05, secondsText(b), SIDE_TEXT[b.side] or C.big)
				time:SetPoint("TOP", view, "TOPLEFT", cx, -timeY)
				live[#live + 1] = { timer = b, ring = r, paint = function(_, l)
					r.arc:Set(b.ending and 1 or 1 - l / b.dur, SIDE[b.side])
					setText(time, clock(l))
					local falls = b.warn and l <= 10 and not b.ending
					if r.ftpFalls ~= falls then r.ftpFalls = falls; r:Glow(falls and SIDE.Horde or nil) end
				end }
				r.ftpFalls = nil
			end
		end
		y = timeY + (timed and 16 or 0) * u + 4 * u
	end
	return y
end

-- one row: a ring with a picture, a small label, the value under it. Answers its frames
local function row(p, key, x, y, w, u, o)
	local K, C = api.sectionKit, api.trail.C
	local size = 32 * u
	local hit = p:area(x, y, w, 35 * u)
	mouse(hit, o.timer, o.label)
	local r = ring(key, size, x + size / 2, y + 17.5 * u)
	own(r, o.timer)
	r:Look({ size = size, icon = o.icon, alpha = pictureAlpha(), share = o.share or 0, color = o.color, glow = o.glow })
	r:EnableMouse(false)
	local tx = x + size + 8 * u
	local label, lw = p:text("line", 0.88, o.label, C.label, x + w - tx)
	label:SetPoint("LEFT", view, "TOPLEFT", tx, -(y + 9 * u))
	local value, vw = p:text("title", 1.15, o.value, o.valueColor or C.big, x + w - tx)
	value:SetPoint("LEFT", view, "TOPLEFT", tx, -(y + 24 * u))
	return { ring = r, label = label, labelW = lw, value = value, valueW = vw, hit = hit, tx = tx }
end
local function pulse(r, b, l, last, kind)
	if api.animBgPulse then api.animBgPulse(r.fx, l > 0 and l <= last and not b.ending, kind) end
end
local function drawTimer(p, b, x, y, w, u)
	local C = api.trail.C
	local color = b.key == "time" and C.big or C.done
	local r = row(p, b.key, x, y, w, u, { timer = b, icon = b.icon, label = b.label, value = secondsText(b), color = color })
	live[#live + 1] = { timer = b, ring = r.ring, paint = function(_, l)
		r.ring.arc:Set(b.dur > 0 and l / b.dur or 0, color)
		setText(r.value, clock(l))
	end }
end
local function drawQueue(p, b, x, y, w, u)
	local K, C = api.sectionKit, api.trail.C
	local waiting = b.up == true
	local label = waiting and b.label:gsub(" queue", "", 1) or b.label
	local r = row(p, b.key, x, y, w, u, { timer = b, icon = waiting and b.icon or ICON.start, label = label,
		value = "", color = waiting and C.done or C.good, valueColor = waiting and C.big or C.good })
	if waiting then
		local est = p:text("line", 0.95, "", C.label)
		est:SetPoint("BOTTOMLEFT", r.value, "BOTTOMRIGHT", 5 * u, u)
		live[#live + 1] = { timer = b, ring = r.ring, paint = function()
			r.ring.arc:Set(frac(b), C.done)
			setText(r.value, clock(b.frozen or (now() - b.start)))
			setText(est, b.dur > 0 and ("/ ~" .. clock(b.dur)) or "")
		end }
	else
		-- its time is read again each second: the longest one seen is the whole ring
		live[#live + 1] = { timer = b, ring = r.ring, paint = function(_, l)
			b.whole = math.max(b.whole or 0, b.dur)
			local late = l <= 15 and animOk("bgqueue") -- 3.2: red in its last 15 s
			local c = late and C.bad or C.good
			r.ring.arc:Set(l / b.whole, c)
			K.color(r.value, c)
			r.ring:Glow(c)
			setText(r.value, clock(l))
			pulse(r.ring, b, l, 15, "bgqueue")
		end }
		if not b.bounced then
			b.bounced = true
			if api.animBgBounce then api.animBgBounce(r.ring) end
		end
	end
end
-- a flag: who holds it with their health when the game tells it, or "dropped"
local function drawFlag(p, flag, x, y, w, u)
	local K, C = api.sectionKit, api.trail.C
	local who = carriers[flag]
	local r = row(p, "carrier:" .. flag, x, y, w, u, { icon = ICON[flag] or ICON.flag, label = flag == "Flag" and "Flag" or flag .. " flag",
		value = who or "dropped", valueColor = who and C.head or C.bad })
	carrierFs[flag] = r.value
	if not who then
		if dropPinged[flag] ~= dropped[flag] then
			dropPinged[flag] = dropped[flag]
			if api.animBgDrop then api.animBgDrop(r.value) end
		end
		return
	end
	local hp = p:text("line", 0.88, "", C.quiet)
	hp:SetPoint("LEFT", r.label, "RIGHT", 7 * u, 0)
	local shown
	r.ring.ftpHealth = function()
		local h = health[flag]
		local pc = h and math.floor(h * 100 + 0.5) or false
		if shown == pc then return end
		shown = pc
		local low = h and h < 0.35
		r.ring.arc:Set(h or 0, low and C.bad or C.good)
		r.ring:Glow(low and SIDE.Horde or nil)
		hp:SetText(pc and (pc .. "% health") or "")
		K.color(hp, low and C.bad or C.quiet)
		K.color(r.value, C.head)
	end
	r.ring.ftpHealth()
end
paintHealth = function()
	if not (view and view:IsShown()) then return end
	for flag in pairs(carriers) do
		local r = rings["carrier:" .. flag]
		if r and r.ftpUsed and r.ftpHealth then r.ftpHealth() end
	end
end
-- the next resurrection wave, and the two after it
local function drawRez(p, b, x, y, w, u)
	local C = api.trail.C
	local size, mid = 50 * u, y + 25 * u
	local hit = p:area(x, y, w, size)
	mouse(hit, b)
	local r = ring("rez", size, x + size / 2, mid)
	own(r, b)
	r:EnableMouse(false)
	r:Look({ size = size, icon = b.icon, alpha = pictureAlpha(), share = 0, color = C.good, glow = C.good })
	local tx = x + size + 9 * u
	local small = 31 * u
	local label = p:text("title", 1, b.label, C.head, x + w - tx)
	label:SetPoint("LEFT", view, "TOPLEFT", tx, -(mid - 14 * u))
	local big, bigW = p:text("title", 2, "0:00", WAVE)
	big:SetPoint("LEFT", view, "TOPLEFT", tx, -(mid + 7 * u))
	-- the two waves after it; a narrow tracker with big text has room for one, or none
	local after, room = {}, x + w - tx - bigW - 6 * u
	local count = room >= small + 34 * u and 2 or room >= small and 1 or 0
	for i = 1, count do
		local d = i == 1 and small or 27 * u
		local cx = x + w - (i == 2 and d / 2 or count == 2 and 34 * u + d / 2 or d / 2)
		local n = ring("rez" .. i, d, cx, mid + 7 * u)
		n:Look({ size = d, ring = C.todo })
		n:EnableMouse(false)
		after[i] = n
	end
	if count == 2 then p:rect(x + w - 34 * u, mid + 7 * u, 7 * u, 1, C.line) end
	local K = api.sectionKit
	for i, n in ipairs(after) do
		n.arc:Show(); n.arc:Set(0) -- (its text stands on it)
		n.arc.back:Hide()
		K.color(n.text, i == 1 and C.head or C.quiet)
	end
	live[#live + 1] = { timer = b, ring = r, paint = function(_, l)
		r.arc:Set(l / b.dur, C.good)
		setText(big, clock(l))
		for i, n in ipairs(after) do
			local text = clock(l + i * REZ_WAVE)
			if n.ftpText ~= text or n.ftpFor ~= b then
				n.ftpText, n.ftpFor = text, b
				K.fit(n.text, "line", i == 1 and 0.85 or 0.72, text, (i == 1 and small or 27 * u) - 7 * u)
			end
		end
	end }
	return y + size
end

-- the big number: when the battle begins, else who wins and when
local function drawHead(p, b, x, y, w, u)
	local K, C = api.sectionKit, api.trail.C
	local _, size = K.font("title", 2.6)
	local big = p:text("title", 2.6, b.dur >= 600 and "00:00" or "0:00", C.big)
	local bw = K.textWidth(big)
	big:SetPoint("LEFT", view, "TOPLEFT", x, -(y + size / 2))
	local tx = x + bw + 9 * u
	local what, score = b.label, nil
	if b.key == "score" then what, score = b.label:match("^(.-) (%d+%-%d+)$") end
	what = what or b.label
	local fs = p:text("title", 1.15, what, SIDE_TEXT[b.side] or C.head, x + w - tx)
	fs:SetPoint("LEFT", view, "TOPLEFT", tx, -(y + size / 2 - (score and 8 * u or 0)))
	local sub = score and p:text("title", 0.95, score, C.head, x + w - tx)
	if sub then sub:SetPoint("LEFT", view, "TOPLEFT", tx, -(y + size / 2 + 9 * u)) end
	mouse(p:area(x, y, w, size), b)
	live[#live + 1] = { timer = b, paint = function(_, l)
		setText(big, clock(l))
		if sub then -- (the end score can change without a new layout)
			local now2 = b.label:match("(%d+%-%d+)$")
			if now2 then setText(sub, now2) end
		end
	end }
	return y + size + 2 * u
end

paintLive = function()
	if not (view and view:IsShown()) then return end
	for _, e in ipairs(live) do
		local b, l = e.timer, left(e.timer)
		e.paint(b, l)
		local r = e.ring
		if r then
			if b.ending and r.ftpCaptured ~= b then
				r.ftpCaptured = b
				if api.animBgCaptured then api.animBgCaptured(r.fx, b.side) end
			end
			if b.waveAt and r.ftpWave ~= b.waveAt then
				r.ftpWave = b.waveAt
				if api.animBgWave then api.animBgWave(r.fx, now() - b.waveAt) end
			end
			if b.key:find("^node:") then pulse(r, b, l, 10, "bgpulse") end
		end
		if b.swapAt and b.swapShown ~= b.swapAt then
			b.swapShown = b.swapAt
			for _, s in ipairs(scoreRows or {}) do
				if s.side == b.side and now() - b.swapAt < 1 and api.animBgSwap then api.animBgSwap(s.strip, b.swapFrom) end
			end
		end
	end
	if fallsFs and fallsFs.bar then
		local s = math.ceil(left(fallsFs.bar))
		setText(fallsFs, ("%s falls in %d second%s!"):format(fallsFs.bar.label, s, s == 1 and "" or "s"))
	end
end
api.bgViewForTests = function() return view, rings, live, function() return scoreRows end, function() return fallsFs end end

api.sectionDrawers = api.sectionDrawers or {}
api.sectionDrawers.ownBgCollapsed = function(host, width, top, entries)
	local T, K = api.trail, api.sectionKit
	for i = #live, 1, -1 do live[i] = nil end
	scoreRows, fallsFs = nil, nil
	for _, r in pairs(rings) do r.ftpUsed, r.ftpHealth = nil, nil end
	if not host or not T or not K or not entries or #entries == 0 then if view then view:Hide() end return nil end
	view = view or K.view(host)
	view:Place(host, width, top)
	local p, u, C = view.pool, K.unit(), T.C
	local x, w = K.PAD, width - 2 * K.PAD
	local y, e = 3 * u, entries[1]
	local inMatch = bg ~= nil and e.item == bg
	local byKey, rows, any = {}, {}, false
	for _, l in ipairs(e.lines) do if l.bar then byKey[l.bar.key] = l.bar end end
	if not inMatch then
		for _, l in ipairs(e.lines) do if l.bar then drawQueue(p, l.bar, x, y, w, u); y = y + 38 * u end end
	else
		local head = byKey.start or byKey.score
		if head then y = drawHead(p, head, x, y, w, u); any = true end
		if cur and kindOn("score") then y = drawScores(p, x, y, w, u) + 4 * u; any = true end
		local bases = kindOn("node") and baseList(byKey) or {}
		if #bases > 0 then
			y = drawBases(p, bases, x, y + 3 * u, w, u)
			any = true
			-- the base of yours that falls first, in its last 10 s
			local falls
			for _, b in ipairs(bases) do
				if b.bar and b.bar.warn and not b.bar.ending and left(b.bar) <= 10 and (not falls or left(b.bar) < left(falls)) then falls = b.bar end
			end
			if falls and db().ownBgWarn ~= false then
				p:picture(ART .. "Icons\\Warning", 16 * u, x, y)
				fallsFs = p:text("title", 1, ("%s falls in 10 seconds!"):format(falls.label), SIDE_TEXT.Horde, w - 21 * u)
				fallsFs:SetPoint("LEFT", view, "TOPLEFT", x + 21 * u, -(y + 8 * u))
				fallsFs.bar = falls
				y = y + 20 * u
			end
		end
		for _, l in ipairs(e.lines) do
			local extra = l.extra
			if type(extra) == "table" and extra.carrier then drawFlag(p, extra.carrier, x, y, w, u); y = y + 38 * u; any = true end
		end
		-- the short timers two on a line
		for _, l in ipairs(e.lines) do
			local b = l.bar
			if b and b ~= head and b.key ~= "rez" and not b.key:find("^node:") then rows[#rows + 1] = b end
		end
		for i, b in ipairs(rows) do
			local alone = #rows == 1
			local right = i % 2 == 0
			drawTimer(p, b, right and x + w / 2 or x, y, alone and w or w / 2 - 4 * u, u)
			if right or i == #rows then y = y + 38 * u end
			any = true
		end
		if byKey.rez then
			if any then p:rect(x, y + 2 * u, w, 1, C.gold, 0.35); y = y + 8 * u end
			y = drawRez(p, byKey.rez, x, y, w, u) + 4 * u
			any = true
		end
		if not any then
			p:text("line", 1, "No timers running", C.quiet, w, x, y)
			y = y + 15 * u
		end
	end
	p:done()
	for _, r in pairs(rings) do if not r.ftpUsed then own(r, nil); r:Hide() end end
	paintLive()
	view:SetHeight(y)
	return y, inMatch and "Battleground" or "", e.title
end
paintCur = paintScores

-- moves the bars on; a finished timer leaves and the section is drawn again; our node 10 s from lost: a warning
ticker = CreateFrame("Frame")
ticker:Hide()
local acc = 0
ticker:SetScript("OnUpdate", function(self, elapsed)
	acc = acc + (elapsed or 0)
	if acc < 0.1 then return end
	acc = 0
	for i = 1, used do paint(widgets[i]) end
	paintLive()
	local gone = false
	for i = #bars, 1, -1 do
		local b = bars[i]
		local l = left(b)
		-- 3.3.4: the resurrection bar starts again for the next wave (after a loading screen: the wave of now)
		if l <= 0 and b.loop then
			local past = now() - (b.start + b.dur)
			b.start, b.dur = now() - past % b.loop, b.loop
			l = left(b)
			gone = true
			if past < 1 then rezWave(b) end
		end
		if b.warn and not b.warned and l <= 10 and l > 0 then
			b.warned = true
			gone = true -- (the line "... falls in 10 seconds!" needs its room)
			warn(("%s falls in 10 seconds!"):format(b.label))
		end
		if l <= 0 then
			if not endWithFlash(b) and (not b.ending or now() - b.ending > 0.8) then table.remove(bars, i); gone = true end
		end
	end
	if gone then changed() end
	if #bars == 0 and #queues == 0 then
		for i = 1, used do if api.animBgPulse then api.animBgPulse(widgets[i], false) end end
		self:Hide()
	end
end)
api.bgTickForTests = function() local f = ticker:GetScript("OnUpdate"); f(ticker, 1) end

-- once a second in a battleground or a queue: queues, score, time left
poller = CreateFrame("Frame")
poller:Hide()
local pacc, sacc = 0, 0
poller:SetScript("OnUpdate", function(self, elapsed)
	pacc = pacc + (elapsed or 0)
	-- 3.2: the score 5 times a second, so the time of each score step is known closely (the win timer)
	sacc = sacc + (elapsed or 0)
	if bg and sacc >= 0.2 and pacc < 1 then sacc = 0; scoreTick(); rezTeam() end
	if pacc < 1 then return end
	pacc, sacc = 0, 0
	readQueues()
	if bg then scoreTick(); rezTeam(); timeTick(); carrierTick(); resultTick() end
	if not bg and #queues == 0 then self:Hide() end
end)

local events = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "AREA_POIS_UPDATED", "START_TIMER",
	"CHAT_MSG_BG_SYSTEM_NEUTRAL", "CHAT_MSG_BG_SYSTEM_ALLIANCE", "CHAT_MSG_BG_SYSTEM_HORDE",
	"UPDATE_BATTLEFIELD_STATUS", "AREA_SPIRIT_HEALER_IN_RANGE", "AREA_SPIRIT_HEALER_OUT_OF_RANGE", "PLAYER_UNGHOST",
	"GROUP_ROSTER_UPDATE", "PVP_MATCH_STATE_CHANGED" }) do
	pcall(events.RegisterEvent, events, e)
end
events:SetScript("OnEvent", ftpTimed("Tracker/Own/Battleground", function(_, event, a1, a2)
	if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
		enter()
	elseif event == "AREA_POIS_UPDATED" then
		scanNodes(false)
	elseif event == "UPDATE_BATTLEFIELD_STATUS" then
		readQueues()
		if #queues > 0 then poller:Show() end
	elseif event == "START_TIMER" then
		-- timerType, timeRemaining, totalTime
		local s = tonumber(a2)
		if bg and s and not isSecret(a2) and s > 0 then newMatch(); startBar("start", "Battle begins", "none", s, { icon = ICON.start }) end
	elseif event:find("^CHAT_MSG") then
		onSystem(event, a1)
	else
		rezEvent(event)
	end
end))

---------------------------------------------------------------------------------------------------------------------
-- /qt bg: what the game reports here (user: to learn a new battleground's numbers)
if api.addSlash then api.addSlash("bg", "list what the game reports in a battleground (instance, map, nodes, widgets, timers)", function(_, say)
	local name, itype, _, _, _, _, _, id
	if GetInstanceInfo then name, itype, _, _, _, _, _, id = GetInstanceInfo() end
	local p = readPlace()
	say(("instance %s, type %s, ID %s: %s"):format(tostring(name), tostring(itype), tostring(id),
		p and ("battleground kind " .. p.kind) or "not a known battleground"))
	local list, map = mapPOIs()
	say(("map %s, %d nodes"):format(tostring(map), #list))
	for _, n in ipairs(list) do
		say(("  %s (POI %s) art %s%s%s"):format(n.name, tostring(n.id), tostring(n.art),
			n.atlas and (" atlas " .. tostring(n.atlas)) or "", CONTESTED[n.art] and (" = taken by " .. CONTESTED[n.art]) or ""))
	end
	local a, h, max, wid = readScore()
	say(a and ("score widget %s: Alliance %d, Horde %d of %d"):format(wid, a, h, max) or "no score widget found")
	local ba, bh = readBases()
	say(ba and ("bases widget %d: Alliance %d, Horde %d held"):format(basesWidget(), ba, bh) or "no bases widget found")
	local w = C_UIWidgetManager
	if w and w.GetTopCenterWidgetSetID and w.GetAllWidgetsBySetID then
		local okS, set = pcall(w.GetTopCenterWidgetSetID)
		local okW, wl = pcall(w.GetAllWidgetsBySetID, okS and set or 0)
		for _, wi in ipairs(okW and type(wl) == "table" and wl or {}) do
			local text = ""
			if w.GetIconAndTextWidgetVisualizationInfo then
				local ok, info = pcall(w.GetIconAndTextWidgetVisualizationInfo, wi.widgetID)
				if ok and type(info) == "table" and type(info.text) == "string" then text = " text \"" .. info.text .. "\"" end
			end
			say(("  widget %s type %s%s"):format(tostring(wi.widgetID), tostring(wi.widgetType), text))
		end
	end
	for flag, who in pairs(carriers) do say(("  %s held by %s"):format(flag, who)) end
	local okR, rs = try(GetAreaSpiritHealerTime)
	local okM, ms = try(C_PvP and C_PvP.GetActiveMatchState)
	say(("spirit healer time %s, match state %s"):format(okR and not isSecret(rs) and tostring(rs) or "?", okM and not isSecret(ms) and tostring(ms) or "?"))
	if #bars == 0 and #queues == 0 then say("no timers running") end
	for _, b in ipairs(bars) do say(("  timer %s (%s): %s left"):format(b.label, b.side, clock(left(b)))) end
	for _, b in ipairs(queues) do say(("  queue %s: %s"):format(b.label, b.up and ("waited " .. clock(now() - b.start)) or (clock(left(b)) .. " to enter"))) end
end) end
