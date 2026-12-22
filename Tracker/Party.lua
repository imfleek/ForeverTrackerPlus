-- Party quest progress in the quest tooltip.
--
-- The game does not give other players' objective counts to addons. Every party member who also runs this addon
-- sends their quest progress over the hidden addon channel (prefix "QTScroll"); the tooltip shows those counts.
-- Party members without this addon: their progress as Questie shares it (Questie's party sync, QuestieComms
-- remoteQuestLogs: objectives with fulfilled/required), when both of you run Questie. Only when neither shares counts
-- does the line fall back to whether they are on the quest at all (C_QuestLog.IsUnitOnQuest).
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api
local db

local PREFIX = "QTScroll"
local progress = {} -- [sender name] = { [questID] = { "3/8", "1/1", ... } }

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end

local function shortName(name)
	if type(name) ~= "string" then return nil end
	return (name:match("^([^%-]+)")) or name
end

-- R106-72: WoW Forever's characters carry a surname (user: show players' last names). There UnitName's second value is
-- the surname, where other clients give the realm; the player's own name may already hold it ("Ana Smith"). Chat and
-- addon-message senders are "Ana Smith" (the separator: Constants.CharacterNameSeparatorConsts, a space).
local function separator()
	local c = Constants and Constants.CharacterNameSeparatorConsts
	local sep = c and c.CHARACTERNAME_SURNAME_SEPARATOR
	return type(sep) == "string" and sep ~= "" and sep or " "
end
local surnamesCached
local function surnames()
	if surnamesCached ~= nil then return surnamesCached end
	-- 3.2: the same test as api.playerName (Core.lua): a second value that is not the realm is a surname
	if not api.playerName then -- (tests without Core.lua) the old test: any second value
		local name, second = UnitName("player")
		if isSecret(name) or isSecret(second) then return false end
		surnamesCached = (type(second) == "string" and second ~= "") or (type(name) == "string" and name:find(separator(), 1, true) ~= nil)
		return surnamesCached
	end
	local full, first = api.playerName()
	if not full then return false end
	surnamesCached = full ~= first or full:find(separator(), 1, true) ~= nil
	return surnamesCached
end
-- a unit's name with its surname on Forever ("Ana Smith"), else its name; and its first name
local function fullName(unit)
	if unit == "player" and api.playerName then return api.playerName() end
	local name, second = UnitName(unit)
	if type(name) ~= "string" or isSecret(name) or isSecret(second) then return nil end
	local sep = separator()
	if name:find(sep, 1, true) then return name, name:sub(1, name:find(sep, 1, true) - 1) end
	if surnames() and type(second) == "string" and second ~= "" then return name .. sep .. second, name end
	return name, name
end
api.partyFullName = fullName

-- "questID:f/r,f/r;questID:f/r" in messages of at most 250 bytes
local function encodeAll()
	local parts = {}
	for i = 1, C_QuestLog.GetNumQuestLogEntries() do
		local info = C_QuestLog.GetInfo(i)
		if info and not info.isHeader and info.questID then
			local ok, objectives = pcall(C_QuestLog.GetQuestObjectives, info.questID)
			local list = {}
			if ok and type(objectives) == "table" then
				for _, o in ipairs(objectives) do
					local f, r = tonumber(o.numFulfilled), tonumber(o.numRequired)
					if f and r and not isSecret(f) and not isSecret(r) then
						list[#list + 1] = f .. "/" .. r
					else
						list[#list + 1] = o.finished and "1/1" or "0/1"
					end
				end
			end
			parts[#parts + 1] = info.questID .. ":" .. table.concat(list, ",")
		end
	end
	local messages, current = {}, ""
	for _, part in ipairs(parts) do
		if #current + #part + 1 > 240 then messages[#messages + 1] = current; current = "" end
		current = (current == "" and part) or (current .. ";" .. part)
	end
	messages[#messages + 1] = "E" .. current -- "E" marks the last message: the sender's list is complete
	return messages
end

-- Sent only when the progress changed since the last send (quest log updates come every few seconds without any
-- change), or when the party changed (newcomers need the full list).
local lastSent
local function send(force)
	if not db or not db.tooltips or db.partyProgress == false or not IsInGroup() or IsInRaid() then lastSent = nil return end
	if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
	local channel = (IsInGroup(LE_PARTY_CATEGORY_INSTANCE) and not IsInGroup(LE_PARTY_CATEGORY_HOME)) and "INSTANCE_CHAT" or "PARTY"
	local messages = encodeAll()
	local all = table.concat(messages, "\n")
	if not force and all == lastSent then return end
	lastSent = all
	for _, message in ipairs(messages) do
		pcall(C_ChatInfo.SendAddonMessage, PREFIX, message, channel)
	end
end

local pending, pendingForce
local function scheduleSend(delay, force)
	if force then pendingForce = true end
	if pending then return end
	pending = true
	C_Timer.After(delay or 3, function()
		local f = pendingForce
		pending, pendingForce = nil, nil
		send(f)
	end)
end

local incoming = {}
local function receive(sender, message)
	local name = shortName(sender)
	if not name or name == UnitName("player") or name == fullName("player") then return end
	local last = message:sub(1, 1) == "E"
	if last then message = message:sub(2) end
	local into = incoming[name] or {}
	incoming[name] = into
	for part in message:gmatch("[^;]+") do
		local id, list = part:match("^(%d+):(.*)$")
		if id then
			local counts = {}
			for count in list:gmatch("[^,]+") do counts[#counts + 1] = count end
			into[tonumber(id)] = counts
		end
	end
	if last then
		progress[name] = into
		incoming[name] = nil
	end
end

-- Questie's party sync: QuestieComms.remoteQuestLogs[questID][playerName] = { { fulfilled, required, finished }, ... }
local function questieCounts(name, questID)
	local loader = _G.QuestieLoader
	if not (C_AddOns.IsAddOnLoaded("Questie") and type(loader) == "table" and type(loader.ImportModule) == "function") then
		return nil
	end
	local ok, comms = pcall(loader.ImportModule, loader, "QuestieComms")
	local logs = ok and type(comms) == "table" and comms.remoteQuestLogs
	local players = type(logs) == "table" and logs[questID]
	if type(players) ~= "table" then return nil end
	local objectives = players[name]
	if objectives == nil then
		for player, list in pairs(players) do -- "Name-Realm" keys
			if type(player) == "string" and shortName(player) == name then objectives = list break end
		end
	end
	if type(objectives) ~= "table" then return nil end
	local counts = {}
	for i = 1, #objectives do
		local o = objectives[i]
		local f, r = type(o) == "table" and tonumber(o.fulfilled), type(o) == "table" and tonumber(o.required)
		if f and r then counts[#counts + 1] = f .. "/" .. r
		elseif type(o) == "table" then counts[#counts + 1] = o.finished and "1/1" or "0/1" end
	end
	return counts
end

-- "3/8  1/1" from counts, and whether every objective is done
local function describe(counts)
	if #counts == 0 then return "nothing to collect", true end
	local done = true
	for _, count in ipairs(counts) do
		local f, r = count:match("(%d+)/(%d+)")
		if f and tonumber(f) < tonumber(r) then done = false end
	end
	if done then return "done (" .. table.concat(counts, "  ") .. ")", true end
	return table.concat(counts, "  "), false
end

local function onQuest(unit, questID)
	if C_QuestLog.IsUnitOnQuest then
		local ok, value = pcall(C_QuestLog.IsUnitOnQuest, unit, questID)
		if ok and type(value) == "boolean" then return value end
	end
	if _G.IsUnitOnQuest then
		local index = C_QuestLog.GetLogIndexForQuestID(questID)
		local ok, value = pcall(_G.IsUnitOnQuest, index, unit)
		if ok and value ~= nil then return value and value ~= 0 end
	end
end

-- 3.2 (DungeonPlus.lua): who in the party has which quest, for the quests want(id) accepts:
-- { [questID] = { "You", "Ana Smith", ... } }. From your log, this addon's party messages, Questie's party sync and
-- the game's IsUnitOnQuest (for quests in your own log).
function api.partyQuestHolders(want)
	local out, mineIds = {}, {}
	local function add(id, who)
		if type(id) == "number" and want(id) then
			out[id] = out[id] or {}
			table.insert(out[id], who)
		end
	end
	for i = 1, (C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetNumQuestLogEntries() or 0) do
		local info = C_QuestLog.GetInfo(i)
		if info and not info.isHeader and info.questID then mineIds[#mineIds + 1] = info.questID; add(info.questID, "You") end
	end
	local logs
	local loader = _G.QuestieLoader
	if C_AddOns.IsAddOnLoaded("Questie") and type(loader) == "table" and type(loader.ImportModule) == "function" then
		local ok, comms = pcall(loader.ImportModule, loader, "QuestieComms")
		logs = ok and type(comms) == "table" and type(comms.remoteQuestLogs) == "table" and comms.remoteQuestLogs or nil
	end
	if not IsInGroup() then return out end
	for i = 1, (GetNumSubgroupMembers and GetNumSubgroupMembers() or 4) do
		local unit = "party" .. i
		if UnitExists(unit) then
			local full, name = fullName(unit)
			if full then
				local seen = {}
				for id in pairs(progress[full] or progress[name] or {}) do seen[id] = true end
				for id, players in pairs(logs or {}) do
					if type(players) == "table" then
						for player in pairs(players) do
							if type(player) == "string" and (player == full or player == name or shortName(player) == name) then
								seen[id] = true
							end
						end
					end
				end
				for _, id in ipairs(mineIds) do if onQuest(unit, id) then seen[id] = true end end
				for id in pairs(seen) do add(id, full) end
			end
		end
	end
	return out
end

-- 3.3.4 (the Trail look, user picked the concept art): under the quest's tooltip a card of our own with each member's
-- first letter, count and a bar. It hangs on the game's tooltip and goes away with it; nothing is put into it.
local CARD_PAD, ROW_H = 12, 27
local card
-- the share done of all the counts, 0 to 1
local function shareOf(counts)
	local sum = 0
	for _, count in ipairs(counts) do
		local f, r = count:match("(%d+)/(%d+)")
		f, r = tonumber(f), tonumber(r)
		sum = sum + ((not r or r <= 0) and 1 or math.min(f / r, 1))
	end
	return #counts > 0 and sum / #counts or 1
end
api.partyShare = shareOf -- (tests)
local function hideCard() if card then card:Hide() end end
-- under the tooltip, or above it when the screen ends there (measured a frame later, once the tooltip stands)
local function placeCard()
	if not card or not card:IsShown() then return end
	local bottom = GameTooltip:GetBottom()
	local above = not isSecret(bottom) and type(bottom) == "number"
		and bottom * GameTooltip:GetEffectiveScale() < (card:GetHeight() + 8) * card:GetEffectiveScale()
	card:ClearAllPoints()
	if above then
		card:SetPoint("BOTTOMLEFT", GameTooltip, "TOPLEFT", 0, 4)
		card:SetPoint("BOTTOMRIGHT", GameTooltip, "TOPRIGHT", 0, 4)
	else
		card:SetPoint("TOPLEFT", GameTooltip, "BOTTOMLEFT", 0, -4)
		card:SetPoint("TOPRIGHT", GameTooltip, "BOTTOMRIGHT", 0, -4)
	end
end
local function cardFont(parent, object, c)
	local fs = parent:CreateFontString(nil, "OVERLAY", object)
	fs:SetWordWrap(false)
	fs:SetTextColor(c[1], c[2], c[3])
	return fs
end
local function makeCard(T)
	local C = T.C
	card = CreateFrame("Frame", "ForeverTrackerPlusPartyCard", UIParent)
	card:SetFrameStrata("TOOLTIP")
	local fit = T.card(card)
	card:SetScript("OnSizeChanged", function(_, w, h) if w and h and w > 0 and h > 0 then fit(w, h) end end)
	card.title = cardFont(card, "GameFontNormal", C.gold)
	card.title:SetPoint("TOPLEFT", CARD_PAD, -9)
	card.title:SetText(PARTY or "Party")
	card.quest = cardFont(card, "GameFontHighlightSmall", { 0.725, 0.737, 0.769 })
	card.quest:SetPoint("TOPRIGHT", -CARD_PAD, -11)
	card.quest:SetPoint("TOPLEFT", card.title, "TOPRIGHT", 12, -2)
	card.quest:SetJustifyH("RIGHT")
	card.rows = {}
	card:Hide()
	-- the tooltip is closed or taken by something else: the card goes too
	GameTooltip:HookScript("OnHide", hideCard)
	hooksecurefunc(GameTooltip, "SetOwner", hideCard)
end
local function cardRow(T, i)
	local r = card.rows[i]
	if r then return r end
	local C = T.C
	r = CreateFrame("Frame", nil, card)
	r:SetHeight(ROW_H)
	r:SetPoint("TOPLEFT", CARD_PAD, -30 - (i - 1) * ROW_H)
	r:SetPoint("TOPRIGHT", -CARD_PAD, -30 - (i - 1) * ROW_H)
	r.node = T.node(r, 21)
	r.node:SetPoint("LEFT", 0, 1)
	r.count = cardFont(r, "GameFontHighlightSmall", C.head)
	r.count:SetPoint("TOPRIGHT", 0, -3)
	r.name = cardFont(r, "GameFontHighlightSmall", C.head)
	r.name:SetPoint("TOPLEFT", 28, -3)
	r.name:SetPoint("TOPRIGHT", r.count, "TOPLEFT", -8, 0)
	r.name:SetJustifyH("LEFT")
	r.bar = T.bar(r, 4)
	r.bar:SetPoint("BOTTOMLEFT", 28, 4)
	r.bar:SetPoint("BOTTOMRIGHT", 0, 4)
	card.rows[i] = r
	return r
end
-- lines: { name, words, done, not on it, counts }
local function showCard(lines, questID)
	local T = api.trail
	if not card then makeCard(T) end
	local C = T.C
	local title = C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(questID)
	card.quest:SetText(type(title) == "string" and not isSecret(title) and title or "")
	for i, line in ipairs(lines) do
		local r = cardRow(T, i)
		local color = line[3] and C.good or line[5] and C.done or C.todo
		-- (the first letter, also when it is not a plain one)
		r.node:Set({ state = "todo", text = line[1]:match("^[%z\1-\127\194-\244][\128-\191]*") or "?", color = color })
		r.node.text:SetTextColor(C.head[1], C.head[2], C.head[3])
		r.name:SetText(line[1])
		local counts = line[5]
		local words = line[2]
		if counts and #counts > 0 then
			words = line[3] and "done" or table.concat(counts, "  ")
			if #counts > 3 and not line[3] then -- too many to show side by side
				local n = 0
				for _, count in ipairs(counts) do if shareOf({ count }) >= 1 then n = n + 1 end end
				words = n .. " of " .. #counts .. " goals"
			end
		end
		if words == "on quest (no progress shared)" then words = "on quest, not shared" end
		r.count:SetText(words)
		local tc = line[3] and C.good or line[4] and { 0.725, 0.737, 0.769 } or C.head
		r.count:SetTextColor(tc[1], tc[2], tc[3])
		local nc = line[4] and { 0.725, 0.737, 0.769 } or C.head
		r.name:SetTextColor(nc[1], nc[2], nc[3])
		r.bar:Set(counts and shareOf(counts) or 0, color)
		r:Show()
	end
	for i = #lines + 1, #card.rows do card.rows[i]:Hide() end
	card:SetHeight(30 + #lines * ROW_H + 8)
	card:Show()
	placeCard()
	if C_Timer and C_Timer.After then C_Timer.After(0, placeCard) end
end

function api.addPartyProgress(tip, questID)
	hideCard()
	if not IsInGroup() or IsInRaid() then return end
	local lines = {}
	for i = 1, (GetNumSubgroupMembers and GetNumSubgroupMembers() or 4) do
		local unit = "party" .. i
		if UnitExists(unit) then
			local full, name = fullName(unit)
			if full then
				-- their progress: from this addon, else from Questie's party sync (senders are "Ana Smith" on Forever)
				local mine = progress[full] or progress[name]
				local data = mine and mine[questID]
				if not data then data = questieCounts(full, questID) or (full ~= name and questieCounts(name, questID)) or nil end
				-- shown with the surname (R106-72)
				name = full
				if data then
					local text, done = describe(data)
					lines[#lines + 1] = { name, text, done, nil, data }
				elseif mine then
					lines[#lines + 1] = { name, "not on quest", nil, true }
				else
					local on = onQuest(unit, questID)
					if on == false then
						lines[#lines + 1] = { name, "not on quest", nil, true }
					elseif on then
						-- on the quest, but neither this addon nor Questie shares their counts
						lines[#lines + 1] = { name, "on quest (no progress shared)", nil, true }
					end
				end
			end
		end
	end
	if #lines == 0 then return end
	-- the card only for our tooltip look (Tooltips > "Our tooltip look"); else lines in the tooltip, as before
	if api.trail and tip == rawget(_G, "GameTooltip") and not (db and db.tooltipSkin == false) then
		showCard(lines, questID)
		return
	end
	tip:AddLine(" ")
	tip:AddLine(PARTY or "Party", 1, 0.82, 0)
	for _, line in ipairs(lines) do
		local r, g, b = 1, 1, 1
		if line[3] then r, g, b = 0.5, 0.9, 0.5 elseif line[4] then r, g, b = 0.6, 0.6, 0.6 end
		tip:AddDoubleLine(line[1], line[2], 0.8, 0.8, 0.8, r, g, b)
	end
end

ns.onLogin[#ns.onLogin + 1] = function()
	db = ns.db
	if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX) end
	local frame = CreateFrame("Frame")
	for _, e in ipairs({ "CHAT_MSG_ADDON", "QUEST_LOG_UPDATE", "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD" }) do
		pcall(frame.RegisterEvent, frame, e)
	end
	frame:SetScript("OnEvent", ftpTimed("Tracker/Party", function(_, event, prefix, message, _, sender)
		if event == "CHAT_MSG_ADDON" then
			if prefix == PREFIX and type(message) == "string" and not isSecret(message) then pcall(receive, sender, message) end
		elseif event == "GROUP_ROSTER_UPDATE" then
			for name in pairs(progress) do
				if not UnitInParty(name) then progress[name] = nil end
			end
			scheduleSend(2, true)
		elseif event == "PLAYER_ENTERING_WORLD" then
			scheduleSend(3, true)
		else
			scheduleSend(3)
		end
	end))
end
