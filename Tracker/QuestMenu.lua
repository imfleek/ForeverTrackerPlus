-- R106-85: "Wowhead URL" in the quest tracker's right-click menu (user's reference: a green "Wowhead URL" line in the
-- quest's menu). It opens a small box with the quest's Wowhead link already selected; Ctrl+C copies it and the box
-- closes by itself (Escape or the X close it too).
--
-- The menu is Blizzard's (Menu.ModifyMenu with its tag MENU_QUEST_OBJECTIVE_TRACKER). The menu does not say which quest
-- it is for, so the quest is the block the mouse went down on (Own/Rows.lua records it, api.lastQuestPressed), else the
-- quest block under the mouse (a block knows its section, parentModule, and its quest, id).
-- The link: WoW Forever's own pages on Wowhead, https://www.wowhead.com/forever/quest=<id>.
-- 3.3.4 (the Trail look): in our own menu (Menu.lua) the lines get signs and an order: "Find a group" first (the same as
-- Ctrl+click), then the harmless ones, under a line Stop tracking and Abandon quest (red). Blizzard's own menu, where it
-- still shows, only gets the Wowhead line: nothing else in it is touched.
-- The box is the addon's own frame, not a StaticPopup (an addon's StaticPopup can taint the game's popups).
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api

local URL = "https://www.wowhead.com/forever/quest=%d"
local GREEN = "|cff1eff00"

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function questNumber(v)
	if isSecret(v) or type(v) ~= "number" or v <= 0 or v % 1 ~= 0 then return nil end
	return v
end

function api.wowheadQuestURL(id)
	id = questNumber(id)
	return id and URL:format(id) or nil
end

-- the quest the menu is for
local function menuQuest()
	local pressed = api.lastQuestPressed
	if type(pressed) == "table" and pressed.at and GetTime() - pressed.at < 2 then
		local id = questNumber(pressed.id)
		if id then return id end
	end
	if not GetMouseFoci then return nil end
	for _, focus in ipairs(GetMouseFoci()) do
		local frame = focus
		while frame do
			if frame.IsForbidden and frame:IsForbidden() then break end
			if frame.parentModule then
				local id = questNumber(frame.id)
				if id then return id end
			end
			frame = frame.GetParent and frame:GetParent()
		end
	end
end

-- the copy box ------------------------------------------------------------------------------------------------------
local box
local function createBox()
	local tools = api.tools
	box = tools.window("ForeverTrackerPlusCopyURL", 360, 112, "Wowhead URL", "Icons\\Letter", true)
	box:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
	local field = CreateFrame("Frame", nil, box)
	field:SetPoint("TOPLEFT", 14, -box.top)
	field:SetPoint("TOPRIGHT", -14, -box.top)
	field:SetHeight(26)
	tools.field(field)
	local edit = CreateFrame("EditBox", nil, field)
	edit:SetAutoFocus(false)
	edit:SetPoint("TOPLEFT", 8, 0)
	edit:SetPoint("BOTTOMRIGHT", -8, 0)
	edit:SetFontObject(ChatFontNormal)
	-- the two keys, then what they do
	local ctrl, c = tools.key(box, "Ctrl"), tools.key(box, "C")
	ctrl:SetPoint("BOTTOMLEFT", 14, 12)
	c:SetPoint("LEFT", ctrl, "RIGHT", 4, 0)
	box.hint = tools.text(box, 0.95, { 0.64, 0.604, 0.537 })
	box.hint:SetPoint("LEFT", c, "RIGHT", 8, 0)
	box.hint:SetText("to copy. Escape closes.")
	-- the link cannot be changed: any typing puts it back, selected
	edit:SetScript("OnTextChanged", function(self, user)
		if user and box.url and self:GetText() ~= box.url then
			self:SetText(box.url)
			self:HighlightText()
		end
	end)
	edit:SetScript("OnEscapePressed", function() box:Hide() end)
	edit:SetScript("OnEnterPressed", function() box:Hide() end)
	-- Ctrl+C: the game copies the selection, then the box closes
	edit:SetScript("OnKeyDown", function(_, key)
		if key == "C" and IsControlKeyDown() then
			C_Timer.After(0.05, function() box:Hide() end)
		end
	end)
	edit:SetScript("OnMouseUp", function(self) self:HighlightText() end)
	box.edit = edit
	box:SetScript("OnHide", function() edit:ClearFocus() end)
end

function api.showCopyURL(url, heading)
	if type(url) ~= "string" or url == "" then return end
	if not box then
		if not api.tools then return end
		createBox()
	end
	box.url = url
	box.title:SetText(heading or "Wowhead URL")
	box.edit:SetText(url)
	box:Show()
	box.edit:SetFocus()
	box.edit:HighlightText()
	box.edit:SetCursorPosition(#url)
	box.edit:HighlightText()
end

-- the menu line -------------------------------------------------------------------------------------------------------
-- "Level 17 - 4 of 10": the quest's level and how far you are (one count, else how many of its goals are done)
local function questLine(id)
	local log = C_QuestLog
	if not log then return nil end
	local parts = {}
	local index = log.GetLogIndexForQuestID and log.GetLogIndexForQuestID(id)
	local info = index and log.GetInfo and log.GetInfo(index)
	local level = info and info.level
	if not isSecret(level) and type(level) == "number" and level > 0 then parts[1] = "Level " .. level end
	local ok, list = pcall(function() return log.GetQuestObjectives(id) end)
	if ok and type(list) == "table" and #list > 0 then
		local done = 0
		for _, o in ipairs(list) do
			if isSecret(o.finished) or isSecret(o.numFulfilled) or isSecret(o.numRequired) then return parts[1] end
			if o.finished then done = done + 1 end
		end
		local have, need = tonumber(list[1].numFulfilled), tonumber(list[1].numRequired)
		if done == #list then parts[#parts + 1] = "done"
		elseif #list > 1 then parts[#parts + 1] = done .. " of " .. #list .. " goals"
		elseif have and need and need > 1 then parts[#parts + 1] = have .. " of " .. need end
	end
	return #parts > 0 and table.concat(parts, " \194\183 ") or nil
end

-- our own menu, already filled by QuestClicks.lua: signs, colours and the order. A line it does not know stays, after
-- the ones it knows
local RED = { 1, 0.541, 0.478 }
local function dress(rootDescription, id)
	local items = rootDescription.items
	local stop, share, abandon = rawget(_G, "OBJECTIVES_STOP_TRACKING") or "Stop tracking", rawget(_G, "SHARE_QUEST") or "Share quest",
		rawget(_G, "ABANDON_QUEST") or "Abandon quest"
	local PLACE = { ["Find a group"] = { 1, "group" }, Focus = { 2, "focus" }, ["Stop focusing"] = { 2, "focus" },
		["Show on map"] = { 3, "map" }, ["Open in quest log"] = { 4, "book" }, [share] = { 5, "share" }, ["Wowhead URL"] = { 6, "link" },
		[stop] = { 9, "hide" }, [abandon] = { 10, "trash", RED } }
	local list, last = {}, false
	for i, item in ipairs(items) do
		local p = item.kind == "button" and PLACE[item.text]
		if item.kind == "title" then item.at, item.sub = 0, questLine(id) else item.at = p and p[1] or 7 end
		if p then item.icon, item.color = p[2], p[3] end
		item.was = i
		if item.kind ~= "divider" then list[#list + 1] = item end
		last = last or item.at >= 9
	end
	if last then list[#list + 1] = { kind = "divider", at = 8, was = 0 } end
	table.sort(list, function(a, b) if a.at ~= b.at then return a.at < b.at end return a.was < b.was end)
	for i = 1, math.max(#items, #list) do items[i] = list[i] end
end

-- id: the quest, when our own menu (QuestClicks.lua) adds the line; else the quest the mouse went down on
local function addWowhead(_, rootDescription, id)
	id = questNumber(id) or menuQuest()
	local url = api.wowheadQuestURL(id)
	if not url or not rootDescription or not rootDescription.CreateButton then return end
	local ours = rootDescription.ftpMenu == true -- (Menu.lua's root, not Blizzard's)
	rootDescription:CreateButton(ours and "Wowhead URL" or GREEN .. "Wowhead URL|r", function()
		api.showCopyURL(url, "Wowhead URL")
	end)
	if not ours then return end
	if api.findGroupForQuest and api.questGroupFinderOn and api.questGroupFinderOn() then
		rootDescription:CreateButton("Find a group", function() api.findGroupForQuest(id) end,
			{ note = "Ctrl+click", iconColor = { 0.941, 0.753, 0.376 } })
	end
	dress(rootDescription, id)
end
api.addWowheadMenuLine = addWowhead

ns.onLogin[#ns.onLogin + 1] = function()
	if Menu and Menu.ModifyMenu then
		pcall(Menu.ModifyMenu, "MENU_QUEST_OBJECTIVE_TRACKER", addWowhead)
	end
end
