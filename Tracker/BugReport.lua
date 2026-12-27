-- ForeverTrackerPlus: error report button (3.2, user idea 24).
-- One button (Basics > Main, or /ftp bug) puts all a bug report needs into a box to copy: the addon's version, the
-- game's build, the addons that work with ours (loaded or not), our last errors from BugGrabber (only the ones that
-- name this addon) and the settings that are not the default. Nothing is sent anywhere: you paste it yourself.
-- 3.3.4 (the Trail look): three stops show where you are: all selected, Ctrl+C, paste it in your report.
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api

local FRIENDS = { "RXPGuides", "Questie", "ForeverDungeonJournal", "DungeonJournal", "AtlasLootClassic",
	"EllesmereUI", "EllesmereUIQuestTracker", "ElvUI", "BugSack", "!BugGrabber", "Details", "BigWigs", "Leatrix_Plus" }
local MAX_ERRORS, MAX_SETTINGS = 8, 60
local MAX_SESSIONS = 20 -- (user) only errors of the last 20 sessions, this one included

local function meta(name, field)
	local f = C_AddOns and C_AddOns.GetAddOnMetadata or rawget(_G, "GetAddOnMetadata")
	if not f then return nil end
	local ok, v = pcall(f, name, field)
	return ok and v or nil
end
local function loaded(name)
	local f = C_AddOns and C_AddOns.IsAddOnLoaded or rawget(_G, "IsAddOnLoaded")
	if not f then return false end
	local ok, v = pcall(f, name)
	return ok and v and true or false
end

local function errors()
	local bg = rawget(_G, "BugGrabber")
	if type(bg) ~= "table" or type(bg.GetDB) ~= "function" then return nil end
	local ok, list = pcall(bg.GetDB, bg)
	if not ok or type(list) ~= "table" then return nil end
	-- 3.2.6 (user: a report with errors from old builds, their line numbers no longer right): each error says when it
	-- was, from BugGrabber's own session number ("this session", "3 sessions ago") and time
	local okS, now = pcall(function() return bg.GetSessionId and bg:GetSessionId() end)
	now = okS and tonumber(now) or nil
	local function when(e)
		local s = tonumber(e.session)
		local parts = {}
		if s and now then
			local ago = now - s
			parts[#parts + 1] = ago <= 0 and "this session" or ago == 1 and "last session" or (ago .. " sessions ago")
		end
		if type(e.time) == "string" and e.time ~= "" then parts[#parts + 1] = e.time end
		return #parts > 0 and ("  (" .. table.concat(parts, ", ") .. ")") or ""
	end
	local function tooOld(e)
		local s = tonumber(e.session)
		return s and now and now - s >= MAX_SESSIONS or false
	end
	local out = {}
	for i = #list, 1, -1 do
		local e = list[i]
		local text = type(e) == "table" and (tostring(e.message or "") .. "\n" .. tostring(e.stack or "")) or ""
		if text:find(ADDON, 1, true) and not tooOld(e) then
			out[#out + 1] = ("x%d%s  %s\n%s"):format(tonumber(e.counter) or 1, when(e), tostring(e.message or "?"),
				tostring(e.stack or ""):sub(1, 900))
			if #out >= MAX_ERRORS then break end
		end
	end
	return out
end

local function changedSettings()
	local db, defaults = ns.db, api.DEFAULTS
	local out = {}
	if type(db) ~= "table" then return out end
	for key, v in pairs(db) do
		local t = type(v)
		if t == "boolean" or t == "number" or t == "string" then
			local d = type(defaults) == "table" and defaults[key]
			if (d ~= nil and v ~= d) or (d == nil and v == false) then out[#out + 1] = ("%s=%s"):format(key, tostring(v)) end
		end
	end
	table.sort(out)
	while #out > MAX_SETTINGS do table.remove(out) end
	return out
end

function api.bugReportText()
	local lines = { "**ForeverTrackerPlus bug report**" }
	local version = meta(ADDON, "Version") or "?"
	local build, number, _, toc = "?", "?", nil, "?"
	if GetBuildInfo then build, number, _, toc = GetBuildInfo() end
	lines[#lines + 1] = ("Version %s, game %s (%s, toc %s), %s"):format(version, tostring(build), tostring(number),
		tostring(toc), GetLocale and GetLocale() or "?")
	local on, off = {}, {}
	for _, name in ipairs(FRIENDS) do
		if loaded(name) then on[#on + 1] = name .. " " .. tostring(meta(name, "Version") or "") end
	end
	lines[#lines + 1] = "Addons: " .. (#on > 0 and table.concat(on, ", ") or "none of the ones we work with")
	lines[#lines + 1] = ""
	lines[#lines + 1] = "What happened: (write it here)"
	lines[#lines + 1] = ""
	local list = errors()
	if not list then
		lines[#lines + 1] = "Errors: BugSack is not installed (install it to add our errors here)"
	elseif #list == 0 then
		lines[#lines + 1] = ("Errors: none of ours in the last %d sessions"):format(MAX_SESSIONS)
	else
		lines[#lines + 1] = ("Errors (the last %d of ours, from the last %d sessions):"):format(#list, MAX_SESSIONS)
		for _, e in ipairs(list) do lines[#lines + 1] = "```\n" .. e .. "\n```" end
	end
	-- 3.2.2 (idea 3, Diagnostics.lua): the journal (kept after a reload, with blocked and forbidden actions), the
	-- debug capture and the speed table
	if api.errorJournal then
		local j = api.errorJournal(8, MAX_SESSIONS)
		if #j == 0 then
			lines[#lines + 1] = ("Journal: empty for the last %d sessions"):format(MAX_SESSIONS)
		else
			lines[#lines + 1] = "Journal (kept after a reload, newest first):"
			for _, e in ipairs(j) do
				lines[#lines + 1] = ("- [%s x%d%s] %s"):format(e.kind, e.n, e.thisSession and "" or ", earlier session", e.message)
			end
		end
	end
	if api.captureOn then
		lines[#lines + 1] = api.captureOn() and "Debug capture: ON (add the files in the game's Logs folder)"
			or "Debug capture: off (/ftp capture on, then make the problem happen)"
	end
	if api.speedLines then
		for _, l in ipairs(api.speedLines()) do lines[#lines + 1] = l end
	end
	local changed = changedSettings()
	lines[#lines + 1] = "Settings not at the default: " .. (#changed > 0 and table.concat(changed, ", ") or "none")
	return table.concat(lines, "\n")
end

-- the box --------------------------------------------------------------------------------------------------------
local box
local STEPS = 340 -- the trail's length
-- the stop you are at: 1 select the text, 2 copy it, 3 paste it
local function setStep(n)
	local f = box
	if not (f and f.trail) or f.step == n then return end
	f.step = n
	local list = {}
	for i = 1, 3 do list[i] = { state = i < n and "done" or i == n and "next" or "todo", text = tostring(i) } end
	for i = 1, n - 1 do list[i].text = nil end -- (a done stop is the check)
	f.trail:Set(list, STEPS, { size = 22, nextSize = 28 })
	f.pick.label:SetText(n == 1 and "|cff8fc0f0Select all|r" or "All selected")
	f.pick:EnableMouse(n == 1)
end
local function selectAll()
	box.edit:SetFocus()
	box.edit:HighlightText()
	setStep(2)
end
local function build()
	local tools = api.tools
	if not tools then return nil end
	local quiet = { 0.86, 0.83, 0.77 }
	local f = tools.window("ForeverTrackerPlusBugReport", 560, 450, "Bug report", "Icons\\Letter", true)
	f:SetPoint("CENTER", 0, 30)
	local top = f.top
	local T = api.trail
	if T and T.row then
		f.trail = T.row(f)
		f.trail:SetPoint("TOP", 0, -top)
		-- under each stop: what to do there
		local function under(w, i) w:SetPoint("TOP", f, "TOP", (i - 2) * (STEPS - 28) / 2, -top - 34) end
		f.pick = CreateFrame("Button", nil, f)
		f.pick:SetSize(130, 20)
		f.pick.label = tools.text(f.pick, 1, quiet)
		f.pick.label:SetPoint("CENTER")
		f.pick:SetScript("OnClick", selectAll)
		under(f.pick, 1)
		local keys = CreateFrame("Frame", nil, f)
		local ctrl, c = tools.key(keys, "Ctrl"), tools.key(keys, "C")
		local w1, w2 = ctrl:GetWidth(), c:GetWidth()
		keys:SetSize((type(w1) == "number" and w1 or 30) + (type(w2) == "number" and w2 or 20) + 4, 20)
		ctrl:SetPoint("LEFT")
		c:SetPoint("RIGHT")
		under(keys, 2)
		local paste = CreateFrame("Frame", nil, f)
		paste:SetSize(130, 20)
		paste.label = tools.text(paste, 1, quiet)
		paste.label:SetPoint("CENTER")
		paste.label:SetText("Paste in your report")
		under(paste, 3)
		top = top + 64
	else
		f.title:SetText("Bug report: Ctrl+A, then Ctrl+C to copy")
	end
	local field = CreateFrame("Frame", nil, f)
	field:SetPoint("TOPLEFT", 14, -top)
	field:SetPoint("BOTTOMRIGHT", -14, 50)
	tools.field(field)
	local scroll = CreateFrame("ScrollFrame", nil, field, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 10, -8)
	scroll:SetPoint("BOTTOMRIGHT", -28, 8)
	local edit = CreateFrame("EditBox", nil, scroll)
	edit:SetMultiLine(true)
	edit:SetAutoFocus(false)
	edit:SetFontObject(ChatFontNormal or GameFontHighlight)
	edit:SetWidth(490)
	edit:SetScript("OnEscapePressed", function() f:Hide() end)
	-- the stops follow what you do: a click or typing drops the selection, Ctrl+A brings it back, Ctrl+C copies it
	edit:SetScript("OnMouseUp", function() setStep(1) end)
	edit:SetScript("OnTextChanged", function(_, user) if user then setStep(1) end end)
	edit:SetScript("OnKeyDown", function(_, key)
		if not (IsControlKeyDown and IsControlKeyDown()) then return end
		if key == "A" then setStep(2) elseif key == "C" and f.step == 2 then setStep(3) end
	end)
	scroll:SetScrollChild(edit)
	f.edit = edit
	local ok = tools.button(f, "Close", 100, function() f:Hide() end)
	ok:SetPoint("BOTTOMLEFT", 14, 12)
	ok:Fit()
	local again = tools.button(f, "Make it again", 130, function() edit:SetText(api.bugReportText()); selectAll() end)
	again:SetPoint("BOTTOMRIGHT", -14, 12)
	again:Fit()
	box = f
	return f
end

function api.showBugReport()
	if not box and not build() then return end
	box.edit:SetText(api.bugReportText())
	box:Show()
	selectAll()
end

if api.addSlash then
	api.addSlash("bug", "make a bug report to copy (version, addons, our errors, changed settings)", function() api.showBugReport() end)
end
