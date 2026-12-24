-- ForeverTrackerPlus: RestedXP guide steps in the objective tracker (the AllObjectives RXP half, Objectives/) and a
-- scrollable tracker with zone sorting, rewards and tooltips (the tracker half, Tracker/), in one addon.
-- Each half keeps its own private namespace so their fields (both use ns.db, ns.say, ...) never collide:
--   root.objectives  every file under Objectives/
--   root.tracker     every file under Tracker/
local ADDON, root = ...
root.objectives, root.tracker = {}, {}
root.BRAND = "ForeverTrackerPlus"

-- 3.3.4: the first font of every text we make (plain, white, no shadow, as a text without one). In the game, text before a
-- font is an error ("Font not set"): it stopped the quest list at its first quest. Each text sets its own font after.
if type(CreateFont) == "function" then
	local first = CreateFont("ForeverTrackerPlusFirstFont")
	first:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 12, "")
	if first.SetTextColor then first:SetTextColor(1, 1, 1) end
end

-- 3.2.10: QuestieDB's library, asked for by name (GetLibQuestieDB, contract 6). QuestieDB 1.1.12 says its
-- LibQuestieDB global is going away; an older QuestieDB has only the global. Asked once QuestieDB is there: a refused
-- contract (QuestieDB tells the player) gives nil and is not asked again.
local QUESTIEDB_CONTRACT = 6
local questieLib, questieAsked
function root.questieLib()
	if questieAsked then return questieLib end
	local get = rawget(_G, "GetLibQuestieDB")
	if type(get) == "function" then
		questieAsked = true
		local ok, lib = pcall(get, QUESTIEDB_CONTRACT, ADDON)
		questieLib = ok and type(lib) == "table" and lib or nil
		return questieLib
	end
	local lib = rawget(_G, "LibQuestieDB")
	return type(lib) == "table" and lib or nil
end

-- 3.2.2 (user: "What about other icons? Are they also centered properly"): two game icons we use have their shape off
-- the middle of their own picture (measured from the game files: tests/icon_centre.py). The gossip "?" (16 px) sits
-- 1 px right; the gossip "!" sits half a pixel right and half a pixel up. root.centreIcon(tex, path) sets the texture
-- and moves the picture by that much (texture coordinates), so the shape sits in the middle of where we put it. Any
-- other path gets the full picture (0, 1, 0, 1), so a reused texture never keeps an old shift.
local ICON_SHIFT = {
	["interface\\gossipframe\\activequesticon"] = { 1 / 16, 0 },
	["interface\\gossipframe\\availablequesticon"] = { 0.5 / 16, -0.5 / 16 },
}
function root.iconShift(path)
	local s = type(path) == "string" and ICON_SHIFT[path:lower():gsub("/", "\\"):gsub("%.blp$", "")]
	if s then return s[1], s[2] end
	return 0, 0
end
function root.centreIcon(tex, path)
	if not tex then return end
	tex:SetTexture(path)
	if tex.SetTexCoord then
		local dx, dy = root.iconShift(path)
		tex:SetTexCoord(dx, 1 + dx, dy, 1 + dy)
	end
end

-- 3.3.3: the game's own map pin, with its arrow. In a fight the game can block it ("action blocked": the map makes its
-- pin from our code), so it waits: the last pin asked for is set when the fight ends. -> true: set now, false: waits
local pinWaits, pinFrame
local function pinNow(map, x, y)
	C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(map, x, y))
	if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
end
function root.setPin(map, x, y)
	if not (type(InCombatLockdown) == "function" and InCombatLockdown()) then
		pinWaits = nil
		pinNow(map, x, y)
		return true
	end
	pinWaits = { map, x, y }
	if not pinFrame then
		pinFrame = CreateFrame("Frame")
		pinFrame:SetScript("OnEvent", function(self)
			self:UnregisterEvent("PLAYER_REGEN_ENABLED")
			local p = pinWaits
			pinWaits = nil
			if p then pinNow(p[1], p[2], p[3]) end
		end)
	end
	pinFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
	return false
end

-- 3.2.2 (user's 4th stutter report: it names the addon, not which part of it): every event handler of ours is
-- wrapped by root.timedFn (each file: ftpTimed), and a few timers by root.timedCall. Two clock reads per call; a call
-- of SLOW_MS or more is written down: root.slowLog (the last 30: name, event, ms, time, zone) and root.slowWorst
-- (per name and event: count, worst ms). Shown by /ftp perf and in the bug report. Kept for this session only.
local SLOW_MS, SLOW_KEEP = 15, 30
root.slowLog, root.slowWorst = {}, {}
local function noteSlow(name, event, ms)
	-- (3.3.4: an OnUpdate's 2nd value is a time, not an event: each slow call got a line of its own)
	local key = type(event) == "string" and (name .. " " .. event) or name
	local w = root.slowWorst[key]
	if not w then w = { n = 0, max = 0 }; root.slowWorst[key] = w end
	w.n = w.n + 1
	if ms > w.max then w.max = ms end
	local log = root.slowLog
	local zone = type(GetZoneText) == "function" and select(2, pcall(GetZoneText)) or nil
	if type(zone) ~= "string" or (issecretvalue and issecretvalue(zone)) then zone = "?" end
	log[#log + 1] = { key = key, ms = ms, at = type(date) == "function" and date("%H:%M:%S") or "", zone = zone,
		combat = type(InCombatLockdown) == "function" and InCombatLockdown() and true or false }
	if #log > SLOW_KEEP then table.remove(log, 1) end
end
root.noteSlowForTests = noteSlow
function root.timedFn(name, fn)
	if type(fn) ~= "function" then return fn end
	return function(self, event, ...)
		local clock = debugprofilestop
		if type(clock) ~= "function" then return fn(self, event, ...) end
		local t0 = clock()
		fn(self, event, ...)
		local ms = clock() - t0
		if ms >= SLOW_MS then noteSlow(name, event, ms) end
	end
end
function root.timedCall(name, fn, ...)
	local clock = debugprofilestop
	if type(clock) ~= "function" then return fn(...) end
	local t0 = clock()
	fn(...)
	local ms = clock() - t0
	if ms >= SLOW_MS then noteSlow(name, nil, ms) end
end

-- 3.2 (user): every sound of the addon goes through here, so one switch mutes them all (Settings: "Sounds",
-- db.sounds; on by default). Called as (root.playSound or pcall)(PlaySound, id): the files work without it too.
-- 3.2 (user's BugSack: "ForeverTrackerPlus tried to call the protected function" in SendChatMessage): text for the
-- chat box goes only into a chat box you opened yourself (Enter). Opening it from addon code (ChatFrame_OpenChat)
-- left the box tainted, and your own Enter press was then blocked. Returns true when the text went in; otherwise
-- it says to press Enter first, as the game's own item links do.
function root.chatInsert(text)
	if type(text) ~= "string" or text == "" then return false end
	local get = (ChatFrameUtil and ChatFrameUtil.GetActiveWindow) or ChatEdit_GetActiveWindow
	local box = type(get) == "function" and get() or nil
	if box and box.Insert then
		box:Insert(text)
		return true
	end
	if UIErrorsFrame and UIErrorsFrame.AddMessage then
		UIErrorsFrame:AddMessage("Press Enter to open the chat box, then Shift-click again.", 1, 0.82, 0)
	end
	return false
end

function root.playSound(play, id, ...)
	local t = root.tracker
	if t and t.db and t.db.sounds == false then return end
	if type(play) == "function" and id ~= nil then return pcall(play, id, ...) end
end
