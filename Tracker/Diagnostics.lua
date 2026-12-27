-- 3.2.2 (user picked idea 3): tools for bug reports: an error journal kept after a reload, a debug capture of the
-- game's own logs, and a speed table. Shown in the bug report (/ftp bug, BugReport.lua) and by /ftp perf.
--
-- Adapted from ForeverCore's Core/SafeCall.lua (the journal), Core/Capture.lua (the capture) and Core/Performance.lua
-- (the speed table), Copyright (C) 2026 cjber (https://github.com/cjber/forever-core), GPL-3.0-or-later.
--
-- Journal (db.errorJournal, 30 entries at most): our errors (their message or stack names this addon's folder) from
-- BugGrabber's callback, or from the game's error handler when BugGrabber is not there (the handler is chained: the
-- error still goes on to whoever had it), and ADDON_ACTION_BLOCKED / ADDON_ACTION_FORBIDDEN for this addon. One
-- entry per error (numbers left out of its key), with a count and the session it was last seen in.
-- Capture (/ftp capture on|off): turns on the taint log, advanced combat logging, chat and combat logging (as
-- !!DevSessionLog does); the values before are saved (db.debugCapture) and put back by /ftp capture off or the next
-- login (a reload keeps it on). The logs stay in the game's Logs folder; nothing is sent anywhere.
-- Speed table: the game's own addon profiler (C_AddOnProfiler) for this addon and for all addons, and our memory,
-- read only when asked for (a report or /ftp perf): nothing runs in the background.
-- (speed) nothing here runs unless an error, a blocked action or a request comes.
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api
local db

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function str(v)
	if isSecret(v) then return "?" end
	local ok, s = pcall(tostring, v)
	return ok and s or "?"
end

-- the journal -----------------------------------------------------------------------------------------------------
local MAX_ENTRIES, MAX_MESSAGE, STACK_LINES = 30, 300, 4
local session = 0
local ours = { "AddOns/" .. ADDON .. "/", "AddOns\\" .. ADDON .. "\\", "[string \"@Interface/AddOns/" .. ADDON }
-- a line naming our folder; this file's own lines do not count (the chained handler below is in every stack it reads)
local function isOurs(text)
	if type(text) ~= "string" then return false end
	for line in text:gmatch("[^\n]+") do
		if not line:find("Diagnostics.lua", 1, true) then
			for _, p in ipairs(ours) do if line:find(p, 1, true) then return true end end
		end
	end
	return false
end
local function journal()
	if type(db) ~= "table" then return nil end
	if type(db.errorJournal) ~= "table" then db.errorJournal = {} end
	return db.errorJournal
end
local function shortStack(stack)
	if type(stack) ~= "string" then return "" end
	local out = {}
	for line in stack:gmatch("[^\n]+") do
		out[#out + 1] = line
		if #out >= STACK_LINES then break end
	end
	return table.concat(out, "\n")
end
local function record(kind, message, stack)
	local list = journal()
	if not list then return end
	message = str(message):sub(1, MAX_MESSAGE)
	local key = kind .. ":" .. message:gsub("%d+", "#")
	local now = time and time() or 0
	for i, e in ipairs(list) do
		if e.key == key then
			e.n, e.last, e.session = (e.n or 1) + 1, now, session
			if i > 1 then table.remove(list, i); table.insert(list, 1, e) end
			return
		end
	end
	table.insert(list, 1, { key = key, kind = kind, message = message, stack = shortStack(stack), n = 1, first = now,
		last = now, session = session })
	while #list > MAX_ENTRIES do table.remove(list) end
end
api.journalRecord = record -- (tests)

-- this session's first, then earlier ones; each { kind, message, stack, n, thisSession }
-- sessions: only what was last seen in this many sessions, this one included (nil: all)
function api.errorJournal(max, sessions)
	local list, out = journal() or {}, {}
	for pass = 1, 2 do
		for _, e in ipairs(list) do
			local now = e.session == session
			if (pass == 1) == now and not (sessions and session - (tonumber(e.session) or 0) >= sessions) then
				out[#out + 1] = { kind = e.kind, message = e.message, stack = e.stack, n = e.n or 1, thisSession = now }
				if max and #out >= max then return out end
			end
		end
	end
	return out
end
function api.clearErrorJournal() if db then db.errorJournal = {} end end

local function fromBugGrabber(_, err)
	if type(err) ~= "table" then return end
	local msg, stack = err.message, err.stack
	if isOurs(msg) or isOurs(stack) then record("error", msg, stack) end
end
local attached, chained = false, false
local function attach()
	if attached then return end
	local bg = rawget(_G, "BugGrabber")
	local reg = rawget(_G, "EventRegistry")
	if type(bg) == "table" and type(reg) == "table" and type(reg.RegisterCallback) == "function" then
		attached = true
		pcall(reg.RegisterCallback, reg, "BugGrabber.BugGrabbed", fromBugGrabber, ours)
		return
	end
	-- no BugGrabber: chain the game's error handler (once)
	if chained or type(geterrorhandler) ~= "function" or type(seterrorhandler) ~= "function" then return end
	chained = true
	local previous = geterrorhandler()
	local inside = false
	seterrorhandler(function(message, ...)
		if not inside then
			inside = true
			local stack = debugstack and debugstack(2) or ""
			if isOurs(message) or isOurs(stack) then pcall(record, "error", message, stack) end
			inside = false
		end
		if previous then return previous(message, ...) end
	end)
end

-- the debug capture ---------------------------------------------------------------------------------------------------
local CVARS = { { name = "taintLog", value = "1" }, { name = "advancedCombatLogging", value = "1" } }
local function readCVar(name)
	local ok, v = pcall(GetCVar, name)
	if ok and type(v) == "string" and not isSecret(v) then return v end
end
local function readLogging(name)
	local f = rawget(_G, name)
	if type(f) ~= "function" then return nil end
	local ok, v = pcall(f)
	if ok and type(v) == "boolean" then return v end
end
local function setLogging(name, v)
	local f = rawget(_G, name)
	if type(f) == "function" then pcall(f, v) end
end
local function apply(state)
	for _, c in ipairs(CVARS) do if state[c.name] ~= nil and SetCVar then pcall(SetCVar, c.name, c.value) end end
	if state.chat ~= nil then setLogging("LoggingChat", true) end
	if state.combat ~= nil then setLogging("LoggingCombat", true) end
end
local function restore(state)
	for _, c in ipairs(CVARS) do
		if type(state[c.name]) == "string" and SetCVar then pcall(SetCVar, c.name, state[c.name]) end
	end
	if type(state.chat) == "boolean" then setLogging("LoggingChat", state.chat) end
	if type(state.combat) == "boolean" then setLogging("LoggingCombat", state.combat) end
end
function api.captureOn() return type(db) == "table" and type(db.debugCapture) == "table" and db.debugCapture.on == true end
function api.startCapture()
	if type(db) ~= "table" then return false end
	local state = db.debugCapture
	if not (type(state) == "table" and state.on == true) then
		state = { on = true }
		for _, c in ipairs(CVARS) do state[c.name] = readCVar(c.name) end
		state.chat, state.combat = readLogging("LoggingChat"), readLogging("LoggingCombat")
		db.debugCapture = state
	end
	apply(state)
	return true
end
function api.stopCapture()
	if not api.captureOn() then return false end
	restore(db.debugCapture)
	db.debugCapture = nil
	return true
end

-- the speed table -----------------------------------------------------------------------------------------------------
local METRICS = { { "SessionAverageTime", "avg" }, { "RecentAverageTime", "recent" }, { "PeakTime", "peak" },
	{ "CountTimeOver5Ms", ">5ms" }, { "CountTimeOver50Ms", ">50ms" } }
local function metric(read, id, name)
	if type(read) ~= "function" then return nil end
	local ok, v
	if name then ok, v = pcall(read, name, id) else ok, v = pcall(read, id) end
	if ok and type(v) == "number" and not isSecret(v) then return v end
end
local function row(label, read, name)
	local enum = rawget(_G, "Enum") and Enum.AddOnProfilerMetric
	local parts = { ("%-18s"):format(label) }
	for _, m in ipairs(METRICS) do
		local id = type(enum) == "table" and enum[m[1]]
		local v = id and metric(read, id, name)
		local text = not v and "-" or (m[2]:find("ms", 1, true) and m[2]:sub(1, 1) == ">" and ("%d"):format(math.floor(v + 0.5))) or ("%.2f"):format(v)
		parts[#parts + 1] = ("%s %s"):format(m[2], text)
	end
	return table.concat(parts, "  ")
end
function api.speedLines()
	local lines = {}
	local p = rawget(_G, "C_AddOnProfiler")
	local enabled = type(p) == "table" and type(p.IsEnabled) == "function" and select(2, pcall(p.IsEnabled)) == true
	if enabled and type(p.GetAddOnMetric) == "function" then
		lines[#lines + 1] = "Times in ms a frame (the game's addon profiler):"
		lines[#lines + 1] = row(ADDON, p.GetAddOnMetric, ADDON)
		if type(p.GetOverallMetric) == "function" then lines[#lines + 1] = row("All addons", p.GetOverallMetric) end
	else
		lines[#lines + 1] = "The game's addon profiler is off or missing here."
	end
	if UpdateAddOnMemoryUsage and GetAddOnMemoryUsage then
		pcall(UpdateAddOnMemoryUsage)
		local ok, kb = pcall(GetAddOnMemoryUsage, ADDON)
		if ok and type(kb) == "number" and not isSecret(kb) then lines[#lines + 1] = ("Memory: %.1f MB"):format(kb / 1024) end
	end
	-- 3.2.2 (the stutter report names the addon, not the part): our slow handlers and timers this session (Bootstrap.lua)
	local list = {}
	for key, w in pairs(type(root.slowWorst) == "table" and root.slowWorst or {}) do list[#list + 1] = { key = key, n = w.n, max = w.max } end
	table.sort(list, function(a, b) if a.max ~= b.max then return a.max > b.max end return a.key < b.key end)
	if #list == 0 then
		lines[#lines + 1] = "Slow parts this session: none (nothing of ours took 15 ms or more)."
	else
		lines[#lines + 1] = "Slow parts this session (15 ms or more), worst first:"
		for i = 1, math.min(#list, 12) do
			local w = list[i]
			lines[#lines + 1] = ("  %s: %d time%s, worst %d ms"):format(w.key, w.n, w.n == 1 and "" or "s", math.floor(w.max + 0.5))
		end
		local log = type(root.slowLog) == "table" and root.slowLog or {}
		lines[#lines + 1] = "The last ones:"
		for i = #log, math.max(#log - 9, 1), -1 do
			local e = log[i]
			lines[#lines + 1] = ("  %s  %d ms  %s  (%s%s)"):format(e.at, math.floor(e.ms + 0.5), e.key, e.zone, e.combat and ", in combat" or "")
		end
	end
	return lines
end

ns.onLogin[#ns.onLogin + 1] = function()
	db = ns.db
	db.errorSession = (tonumber(db.errorSession) or 0) + 1
	session = db.errorSession
	attach()
	local f = CreateFrame("Frame")
	f:RegisterEvent("ADDON_ACTION_BLOCKED")
	f:RegisterEvent("ADDON_ACTION_FORBIDDEN")
	f:RegisterEvent("ADDON_LOADED")
	f:RegisterEvent("PLAYER_ENTERING_WORLD")
	f:SetScript("OnEvent", ftpTimed("Tracker/Diagnostics", function(_, event, a, b)
		if event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
			if a == ADDON then
				local blocked = event == "ADDON_ACTION_BLOCKED"
				record(blocked and "blocked" or "forbidden", (blocked and "Blocked: " or "Forbidden: ") .. str(b), nil)
			end
		elseif event == "ADDON_LOADED" then
			if a == "!BugGrabber" then attach() end
		elseif event == "PLAYER_ENTERING_WORLD" then
			-- the capture ends at the next login and lasts through a reload
			if a then api.stopCapture() elseif b and api.captureOn() then apply(db.debugCapture) end
		end
	end))
	if api.addSlash then
		api.addSlash("capture", "on|off: the game's taint, combat and chat logs, for a bug report (off again at the next login)",
			function(arg, say)
				if arg == "off" then
					say(api.stopCapture() and "debug capture off: the game's log settings are back" or "debug capture was not on")
				else
					api.startCapture()
					say("debug capture on: play until the problem comes, then /reload or log out, and add the files in the game's Logs folder to your report. /ftp capture off stops it")
				end
			end)
		api.addSlash("perf", "how much time and memory ForeverTrackerPlus uses", function(_, say)
			local lines = api.speedLines()
			if api.showDebugWindow then api.showDebugWindow(lines) else for _, l in ipairs(lines) do say(l) end end
		end)
	end
end
