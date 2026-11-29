-- ForeverTrackerPlus: newer version notice (3.2.1, user: "Version notice"; idea from pfQuest-epoch, our own code).
-- Every copy of this addon tells the group and the guild its version over the hidden addon channel (prefix
-- "FTPVersion"). When someone has a newer version, one chat line says so, once a session. A copy that hears an
-- older version answers with its own, so the one who has the old copy learns of the new one too.
-- WoW Forever: C_ChatInfo.SendAddonMessage / RegisterAddonMessagePrefix and CHAT_MSG_ADDON (the old global
-- SendAddonMessage of 3.3.5 is not used). Switch: db.versionNoticeOff (Basics > Main).
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api
local db

local PREFIX = "FTPVersion"
local SEND_GAP = 60 -- seconds between two sends on one channel
local lastSend = {} -- [channel] = time
local told -- the version we told the player about this session

local function now() return GetTime and GetTime() or 0 end
local function isSecret(v) return issecretvalue and issecretvalue(v) or false end

local function myVersion()
	local f = C_AddOns and C_AddOns.GetAddOnMetadata or rawget(_G, "GetAddOnMetadata")
	if not f then return nil end
	local ok, v = pcall(f, ADDON, "Version")
	return ok and type(v) == "string" and v or nil
end

-- "3.2.1" -> { 3, 2, 1 }; anything else (too long, letters, an empty part) -> nil
local function parse(v)
	if type(v) ~= "string" or #v > 12 or not v:match("^%d+%.%d+[%.%d]*$") or v:find("..", 1, true) or v:sub(-1) == "." then
		return nil
	end
	local t = {}
	for n in v:gmatch("%d+") do t[#t + 1] = tonumber(n) end
	return t
end

-- -1: a is older, 0: the same, 1: a is newer, nil: one cannot be read
local function compare(a, b)
	local x, y = parse(a), parse(b)
	if not x or not y then return nil end
	for i = 1, math.max(#x, #y) do
		local p, q = x[i] or 0, y[i] or 0
		if p ~= q then return p > q and 1 or -1 end
	end
	return 0
end
api.versionCompare = compare

local function off() return not db or db.versionNoticeOff end

local function groupChannel()
	if IsInGroup and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) and not IsInGroup(LE_PARTY_CATEGORY_HOME) then return "INSTANCE_CHAT" end
	if IsInRaid and IsInRaid() then return "RAID" end
	if IsInGroup and IsInGroup() then return "PARTY" end
	return nil
end

local function send(channel, force)
	if off() or not channel or not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return false end
	local v = myVersion()
	if not parse(v) then return false end
	if not force and lastSend[channel] and now() - lastSend[channel] < SEND_GAP then return false end
	lastSend[channel] = now()
	pcall(C_ChatInfo.SendAddonMessage, PREFIX, "V:" .. v, channel)
	return true
end
api.versionSend = send

local function isMe(sender)
	if type(sender) ~= "string" then return true end
	if not UnitName then return false end
	local me, surname = UnitName("player")
	if not me then return false end
	-- WoW Forever: UnitName's second value is the surname and senders are "Ana Smith"; elsewhere "Ana-Realm"
	local full = type(surname) == "string" and surname ~= "" and (me .. " " .. surname) or me
	local short = sender:match("^([^%-]+)") or sender
	return sender == me or sender == full or short == me
end

local function tell(theirs, mine)
	told = theirs
	DEFAULT_CHAT_FRAME:AddMessage(("|cff33ff99ForeverTrackerPlus|r A newer version is out: |cffffd100%s|r (you have %s). "
		.. "Get it on CurseForge."):format(theirs, mine))
end

-- one message from another player
local function receive(sender, message, channel)
	if off() or type(message) ~= "string" or isSecret(message) or isMe(sender) then return nil end
	local theirs = message:match("^V:(.+)$")
	local mine = myVersion()
	local c = compare(theirs, mine)
	if not c then return nil end
	if c > 0 then
		if not told or compare(theirs, told) > 0 then tell(theirs, mine) end
		return "newer"
	elseif c < 0 then
		send(channel) -- they have an older copy: tell them ours (at most once a minute here)
		return "older"
	end
	return "same"
end
api.versionReceive = receive
api.versionTold = function() return told end
api.versionForget = function() told = nil; wipe(lastSend) end

ns.onLogin[#ns.onLogin + 1] = function()
	db = ns.db
	if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX) end
	local frame = CreateFrame("Frame")
	for _, e in ipairs({ "CHAT_MSG_ADDON", "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD" }) do
		pcall(frame.RegisterEvent, frame, e)
	end
	local guildDone, wasGrouped
	frame:SetScript("OnEvent", ftpTimed("Tracker/VersionCheck", function(_, event, prefix, message, channel, sender)
		if event == "CHAT_MSG_ADDON" then
			if prefix == PREFIX then pcall(receive, sender, message, channel) end
		elseif event == "GROUP_ROSTER_UPDATE" then
			-- someone joined (or we did): a few seconds later, so the group is set up
			C_Timer.After(5, function() send(groupChannel()) end)
		elseif event == "PLAYER_ENTERING_WORLD" then
			if not guildDone then
				guildDone = true
				C_Timer.After(15, function() if IsInGuild and IsInGuild() then send("GUILD") end end)
			end
			local g = groupChannel()
			if g and not wasGrouped then C_Timer.After(8, function() send(groupChannel()) end) end
			wasGrouped = g ~= nil
		end
	end))
end
