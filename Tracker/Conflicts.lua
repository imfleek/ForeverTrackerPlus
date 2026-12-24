-- Another quest tracker addon: 8 seconds after entering the world, ask which one to disable.
--
-- ForeverTrackerPlus has its own quest tracker (Tracker/Own); a second one shows every quest twice, and both
-- together hide or overlap each other. Choices: disable ForeverTrackerPlus, disable the other addon (for Questie: turn
-- off only its tracker) (both reload the UI), or keep both (not asked again for that addon). Escape and the close button do nothing.
-- 3.3.4 (the Trail look): asked in a window of our own (Menu.lua api.tools); the game's popup when the tracker half is off.
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker

local DELAY = 8
-- Addons that replace or hide the default quest tracker. Questie only when its own tracker is switched on.
local KNOWN = { "!KalielsTracker", "KalielsTracker", "BetterQuestList", "SorhaQuestLog", "QuestGuru_Tracker", "Questie",
	"EllesmereUIQuestTracker" }
-- R106-45: addons that keep Blizzard's tracker but restyle its text (font, size, outline) on every quest update, a
-- frame after Blizzard: with this addon's own font on the same text the look switched back and forth several times a
-- second while the world map was open (user's video; EllesmereUI Quest Tracker 9.9.1, _Skin.lua StyleFontStringSized
-- on QUEST_LOG_UPDATE). Only that part of the suite is disabled; the rest of it keeps working.
local RESTYLERS = { EllesmereUIQuestTracker = true }

local function questieTrackerOn()
	local questie = _G.Questie
	local ok, on = pcall(function() return questie.db.profile.trackerEnabled end)
	return ok and on and true or false
end

local function titleOf(name)
	local title = C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(name, "Title") or name
	return (tostring(title or name):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

local function findOther(db)
	for _, name in ipairs(KNOWN) do
		if C_AddOns.IsAddOnLoaded(name) and not (db.conflictKept and db.conflictKept[name]) then
			if name ~= "Questie" or questieTrackerOn() then return name end
		end
	end
end

-- Questie: only its tracker is turned off (the rest of Questie stays), as its own "Enable Tracker" option does:
-- QuestieTracker:Disable() (Modules/Tracker/QuestieTracker.lua, Questie 12.7.0) sets the profile option and reloads.
-- When that module cannot be reached (a later Questie), the same profile option is set here and the UI reloads.
local function disableQuestieTracker()
	local loader = _G.QuestieLoader
	local ok, tracker = pcall(function() return loader:ImportModule("QuestieTracker") end)
	if ok and type(tracker) == "table" and type(tracker.Disable) == "function" and pcall(tracker.Disable, tracker) then
		return -- it reloads the UI itself
	end
	pcall(function() _G.Questie.db.profile.trackerEnabled = false end)
	ReloadUI()
end

local function disable(name)
	if name == "Questie" then return disableQuestieTracker() end
	pcall(C_AddOns.DisableAddOn, name)
	ReloadUI()
end

local window
local function showWindow(d, text)
	local tools = ns.api and ns.api.tools
	if not tools then return false end
	if not window then
		local f = tools.window("ForeverTrackerPlusConflict", 380, 240, "Another quest tracker", "Icons\\Warning")
		f:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
		f.text = tools.text(f, 1, { 0.86, 0.83, 0.77 })
		f.text:SetPoint("TOPLEFT", 16, -f.top - 4)
		f.text:SetWidth(348)
		if f.text.SetSpacing then f.text:SetSpacing(2) end
		f.buttons = {}
		for i = 1, 3 do
			f.buttons[i] = tools.button(f, "", 348, function() f:Hide(); f.run[i]() end)
		end
		window = f
	end
	local f = window
	f.run = { d.OnAccept, function() d.OnCancel(nil, nil, "clicked") end, d.OnAlt }
	f.text:SetText(text)
	f:Show()
	local y = f.top + 4 + tools.height(f.text) + 14
	for i, label in ipairs({ d.button1, d.button2, d.button3 }) do
		local b = f.buttons[i]
		b.label:SetText(label)
		b:Fit()
		b:ClearAllPoints()
		b:SetPoint("TOP", f, "TOP", 0, -y)
		local h = b:GetHeight()
		y = y + (type(h) == "number" and h or 26) + 6
	end
	f:SetHeight(y + 10)
	return true
end

local function ask()
	local db = ns.db
	if not db then return end
	if InCombatLockdown() then C_Timer.After(DELAY, ask) return end
	local other = findOther(db)
	if not other then return end
	local otherTitle = titleOf(other)
	local questie = other == "Questie"
	local restyler = RESTYLERS[other]
	local dialog = {
		text = restyler and (root.BRAND .. " found %s.\n\nIt restyles the same quest tracker text as " .. root.BRAND
			.. " (font, size, outline) on every quest update; with both on, the text flickers between two looks, "
			.. "most of all while the world map is open.\n\nDisable one of them? Only %s is disabled, the rest of "
			.. "that addon suite keeps working. The UI reloads.")
			or questie and (root.BRAND .. " found Questie's own quest tracker switched on.\n\n" .. root.BRAND
			.. " has its own quest tracker. With both on, you see your quests twice and they can "
			.. "overlap each other.\n\nTurn off Questie's tracker (the rest of Questie keeps working), or "
			.. "disable " .. root.BRAND .. "? The UI reloads.")
			or (root.BRAND .. " found another quest tracker addon: %s.\n\n" .. root.BRAND .. " has its "
			.. "own quest tracker, and so has %s. With both on, you see your quests twice and they can "
			.. "overlap each other.\n\nDisable one of them? The UI reloads."),
		button1 = "Disable " .. root.BRAND,
		button2 = questie and "Turn off Questie's tracker" or ("Disable " .. otherTitle),
		button3 = "Keep both",
		OnAccept = function() disable(ADDON) end,
		OnCancel = function(_, _, reason)
			if reason == "clicked" then disable(other) end
		end,
		OnAlt = function()
			db.conflictKept = db.conflictKept or {}
			db.conflictKept[other] = true
		end,
		timeout = 0,
		whileDead = true,
		hideOnEscape = false,
		noCancelOnEscape = true,
		preferredIndex = 3,
	}
	if showWindow(dialog, dialog.text:format(otherTitle, otherTitle)) then return end
	StaticPopupDialogs.FOREVERTRACKERPLUS_OTHER_TRACKER = dialog
	StaticPopup_Show("FOREVERTRACKERPLUS_OTHER_TRACKER", otherTitle, otherTitle)
end

-- Runs even when the tracker half is off (no default tracker to attach to is exactly this case).
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", ftpTimed("Tracker/Conflicts", function(self, _, isLogin, isReload)
	if isLogin == false and isReload == false then return end -- a zone change, not a login or reload
	self:UnregisterEvent("PLAYER_ENTERING_WORLD")
	C_Timer.After(DELAY, function()
		if not ns.db then
			_G.ForeverTrackerPlusDB = type(_G.ForeverTrackerPlusDB) == "table" and _G.ForeverTrackerPlusDB or {}
			ns.db = _G.ForeverTrackerPlusDB
		end
		ask()
	end)
end))
