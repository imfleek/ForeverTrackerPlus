-- ForeverTrackerPlus 3.2 (user): the big quest item button. When the closest tracked quest with a quest item is
-- near (you stand where the item is used), one large button with that item shows at the bottom middle of the screen,
-- in the Trail look: round, with a gold ring, its name under it and its key on the ring. On cooldown a blue ring fills
-- and the seconds left stand on it. Ctrl+right-drag moves it.
--
--   which quest  the tracked quests (api.ownQuestIDs) that are not complete and have an item (api.questItemFor);
--                the closest of them by api.questDirection (Questie's spawns, the quest's map marker, the game's own
--                distance). Shown while it is within db.questActionRange yards (default 100). Not on a flight path,
--                not inside an instance (no map position there).
--   settings     Helpers > On screen > Quest items: db.questAction (on), db.questActionRange, db.questActionPos.
--   key          Key Bindings > AddOns: "Use the nearby quest item" (Bindings.xml).
--
-- CONSTRAINT: the button is secure (SecureActionButtonTemplate, type "item"): it cannot be shown, hidden, moved or
-- changed in combat. In combat a button that is no longer wanted goes to opacity 0, and every change waits for
-- PLAYER_REGEN_ENABLED. Ctrl+right-click is "rxpftnone" (no type), so a move never uses the item.
-- PERFORMANCE: the quest list is read again only after a quest log or watch change; a timer (0.5 s) only measures
-- the distance to those quests, and does nothing when none has an item.
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api
local db

local SIZE = 56
local NAME = "ForeverTrackerPlusQuestAction"
local TEX = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\"
local GOLD = { 0.788, 0.635, 0.29 }
local GOLD_LIGHT = { 1, 0.8, 0.38 }
local DARK = { 0.086, 0.071, 0.055 }
local WAIT = { 0.561, 0.753, 0.941 } -- the cooldown ring
local SHORT = 1.5 -- seconds: the wait after any spell is not shown

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end

local function inCombat() return InCombatLockdown and InCombatLockdown() end
local function on() return db and db.questAction ~= false end
local function range()
	local r = tonumber(db and db.questActionRange) or 100
	return math.min(math.max(r, 30), 300)
end
api.questActionRange = range

local button
local pending = false
local updateKey -- (below)
local candidates, dirty = {}, true

---------------------------------------------------------------------------------------------------------------------
-- The look
-- a thin gold line that fades out away from the button (side: "LEFT" or "RIGHT")
local function streak(b, side)
	local t = b:CreateTexture(nil, "BACKGROUND", nil, 2)
	t:SetSize(110, 1.5)
	if side == "LEFT" then t:SetPoint("RIGHT", b, "LEFT", 1, 0) else t:SetPoint("LEFT", b, "RIGHT", -1, 0) end
	t:SetColorTexture(1, 1, 1, 1)
	local strong, faint = CreateColor and CreateColor(GOLD_LIGHT[1], GOLD_LIGHT[2], GOLD_LIGHT[3], 0.9),
		CreateColor and CreateColor(GOLD[1], GOLD[2], GOLD[3], 0)
	local ok = strong and t.SetGradient and pcall(t.SetGradient, t, "HORIZONTAL",
		side == "LEFT" and faint or strong, side == "LEFT" and strong or faint)
	if not ok then t:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.5) end
	return t
end

local function savePos()
	if not button then return end
	local p, _, rp, x, y = button:GetPoint(1)
	if not p then return end
	db.questActionPos = { p, rp, math.floor((x or 0) + 0.5), math.floor((y or 0) + 0.5) }
end
local function placeButton()
	button:ClearAllPoints()
	local pos = type(db.questActionPos) == "table" and db.questActionPos
	if pos and pos[1] then button:SetPoint(pos[1], UIParent, pos[2] or pos[1], pos[3] or 0, pos[4] or 0)
	else button:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 290) end
end

local function build()
	if button then return button end
	local b = CreateFrame("Button", NAME, UIParent, "SecureActionButtonTemplate")
	b:SetSize(SIZE, SIZE)
	b:SetFrameStrata("MEDIUM")
	b:SetMovable(true)
	b:SetClampedToScreen(true)
	b:RegisterForClicks("AnyUp", "AnyDown")
	b:SetAttribute("type", "item")
	b:SetAttribute("ctrl-type2", "rxpftnone") -- Ctrl+right: move, never use the item
	-- the light behind: a soft glow (pulses, Animations.lua) and a thin gold line to each side
	b.flare = b:CreateTexture(nil, "BACKGROUND", nil, 0)
	b.flare:SetTexture(TEX .. "MarkerGlow")
	b.flare:SetBlendMode("ADD")
	b.flare:SetVertexColor(GOLD_LIGHT[1], GOLD_LIGHT[2], GOLD_LIGHT[3], 1)
	b.flare:SetPoint("CENTER")
	b.flare:SetSize(SIZE * 2.2, SIZE * 2.2)
	b.streaks = { streak(b, "LEFT"), streak(b, "RIGHT") }
	-- the item in a round, with a gold ring. CONSTRAINT: all of it is textures, text and plain child frames that nothing
	-- secure hangs on, so it may change in combat; the button itself may not
	local T = api.trail
	if T then
		b.face = T.icon(b, SIZE)
		b.face:SetPoint("CENTER")
		b.icon = b.face.pic
		b.arc = T.arc(b, SIZE)
		b.arc:SetPoint("CENTER")
		b.arc:SetFrameLevel(b.face:GetFrameLevel() + 1)
		b.arc:Hide()
	else
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetAllPoints()
		b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	end
	local top = CreateFrame("Frame", nil, b)
	top:SetAllPoints()
	if b.arc then top:SetFrameLevel(b.arc:GetFrameLevel() + 2) end
	b.top = top
	local function text(font, r, g, bl)
		local fs = top:CreateFontString(nil, "OVERLAY", font)
		fs:SetTextColor(r, g, bl)
		fs:SetShadowOffset(1, -1)
		fs:SetWordWrap(false)
		return fs
	end
	b.count = text("NumberFontNormal", 0.953, 0.875, 0.659)
	b.count:SetPoint("BOTTOMRIGHT", -4, 3)
	b.left = text("GameFontNormalLarge", 1, 1, 1) -- the cooldown's seconds
	b.left:SetPoint("CENTER")
	b.name = text("GameFontNormal", 0.949, 0.902, 0.784)
	b.name:SetPoint("TOP", b, "BOTTOM", 0, -4)
	-- its key, on the ring's top right
	b.keyEdge = top:CreateTexture(nil, "ARTWORK")
	b.keyEdge:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
	b.keyBack = top:CreateTexture(nil, "ARTWORK", nil, 1)
	b.keyBack:SetColorTexture(DARK[1], DARK[2], DARK[3], 1)
	b.keyBack:SetPoint("TOPLEFT", b.keyEdge, "TOPLEFT", 1, -1)
	b.keyBack:SetPoint("BOTTOMRIGHT", b.keyEdge, "BOTTOMRIGHT", -1, 1)
	b.keyEdge:SetPoint("CENTER", b, "TOPRIGHT", -7, -7)
	b.key = text("GameFontNormalSmall", 0.949, 0.902, 0.784)
	b.key:SetPoint("CENTER", b.keyEdge, "CENTER", 0, 0)
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetTexture(TEX .. "CircleHD")
	hl:SetBlendMode("ADD")
	hl:SetVertexColor(1, 0.9, 0.6, 0.18)
	b:RegisterForDrag("RightButton")
	b:SetScript("OnDragStart", function(self)
		if IsControlKeyDown and IsControlKeyDown() and not inCombat() then self:StartMoving() self.moving = true end
	end)
	b:SetScript("OnDragStop", function(self)
		if not self.moving then return end
		self.moving = nil
		self:StopMovingOrSizing()
		savePos()
	end)
	b:SetScript("OnEnter", function(self)
		if self:GetAlpha() == 0 then return end
		self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_TOP")
		if self.link then pcall(GameTooltip.SetHyperlink, GameTooltip, self.link) else GameTooltip:SetText("Quest item button") end
		if self.title then GameTooltip:AddLine(self.title, 1, 0.82, 0) end
		GameTooltip:AddLine("Ctrl+right-drag: move this button", 0.6, 0.6, 0.6)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function(self) if GameTooltip:GetOwner() == self then GameTooltip:Hide() end end)
	b:Hide()
	button = b
	placeButton()
	updateKey()
	return b
end

local function setPicture(file)
	if button.face then button.face:Set(file, GOLD_LIGHT) else button.icon:SetTexture(file) end
end

-- "CTRL-SHIFT-F" is too long for the small key: "csF"
function updateKey()
	if not button then return end
	local key = GetBindingKey and GetBindingKey("CLICK " .. NAME .. ":LeftButton")
	if type(key) ~= "string" or key == "" then key = nil end
	if key then
		local held, last = key:match("^(.*%-)(.+)$")
		if not last then held, last = "", key end
		key = held:gsub("CTRL%-", "c"):gsub("SHIFT%-", "s"):gsub("ALT%-", "a"):gsub("META%-", "m")
			.. (GetBindingText and GetBindingText(last) or last)
	end
	if key then
		button.key:SetText(key)
		button.keyEdge:SetSize(math.max((button.key:GetStringWidth() or 0) + 8, 18), 18)
	end
	for _, part in ipairs({ button.key, button.keyEdge, button.keyBack }) do part:SetShown(key ~= nil) end
end

local function itemName(item)
	local name = type(item.link) == "string" and item.link:match("%[(.-)%]")
	if not name and C_Item and C_Item.GetItemNameByID then
		local ok, known = pcall(C_Item.GetItemNameByID, item.itemID)
		name = ok and type(known) == "string" and not isSecret(known) and known or nil
	end
	return name or ""
end

-- the ring, the picture and the seconds of a cooldown; start nil: ready. The timer calls it too, so only changes are set
local function showCooldown(start, duration)
	local b = button
	local left = start and start + duration - GetTime() or 0
	local wait = left > 0
	if b.waiting ~= wait then
		b.waiting = wait
		b.icon:SetAlpha(wait and 0.35 or 1)
		if b.face then b.face.ring:SetShown(not wait) end
		if b.arc then b.arc:SetShown(wait) end
	end
	if wait and (b.cdStart ~= start or b.cdDuration ~= duration) then
		b.cdStart, b.cdDuration = start, duration
		if b.arc then b.arc:Run(start, duration, WAIT) end
	elseif not wait then
		b.cdStart, b.cdDuration = nil, nil
	end
	local text = not wait and "" or left > 90 and math.ceil(left / 60) .. "m" or tostring(math.ceil(left))
	if b.leftText ~= text then b.leftText = text; b.left:SetText(text) end
end

local function updateCount()
	if not (button and button:IsShown() and button.itemID) then return end
	local getCount = (C_Item and C_Item.GetItemCount) or GetItemCount
	local ok, n = false, nil
	if getCount then ok, n = pcall(getCount, button.itemID) end
	n = ok and not isSecret(n) and tonumber(n) or 0
	button.count:SetText(n > 0 and tostring(n) or "")
	local getCd = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
	if getCd then
		local okCd, start, duration, enable = pcall(getCd, button.itemID)
		-- (a secret answer says nothing: what is shown stays)
		if isSecret(start) or isSecret(duration) or isSecret(enable) then return end
		if okCd and type(start) == "number" and type(duration) == "number" and duration > SHORT and enable ~= 0 and enable ~= false then
			showCooldown(start, duration)
		else
			showCooldown(nil)
		end
	end
end

---------------------------------------------------------------------------------------------------------------------
-- Which quest
local function readCandidates()
	for k in pairs(candidates) do candidates[k] = nil end
	dirty = false
	for _, id in ipairs(api.ownQuestIDs and api.ownQuestIDs() or {}) do
		local complete = C_QuestLog and C_QuestLog.IsComplete and C_QuestLog.IsComplete(id)
		local item = not complete and api.questItemFor and api.questItemFor(id)
		if item then
			local title = C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(id)
			candidates[#candidates + 1] = { id = id, item = item, title = type(title) == "string" and title or nil }
		end
	end
end

-- the closest tracked quest with an item, when you stand within range of where it is done; nil else
local function pick()
	if not on() then return nil end
	if dirty then readCandidates() end
	if #candidates == 0 then return nil end
	if UnitOnTaxi and UnitOnTaxi("player") then return nil end
	local me = api.playerWorldPos and api.playerWorldPos()
	local measure = api.questActionDistance or api.questDirection
	if not (me and measure) then return nil end
	local best, bestD
	for _, c in ipairs(candidates) do
		-- 3.2.2: only where the item is still needed (open objectives, not inside a dungeon: ZoneSort.lua)
		local ok, d = pcall(measure, c.id, me)
		if ok and type(d) == "number" and (not bestD or d < bestD) then best, bestD = c, d end
	end
	if best and bestD <= range() then return best, bestD end
	return nil, bestD
end
api.questActionPick = pick

local preview = false
local function apply(c)
	if inCombat() then
		pending = true
		if button and button:IsShown() then
			button:SetAlpha(c and button.itemID == c.item.itemID and 1 or 0)
		end
		return
	end
	pending = false
	if not c then
		if button and button:IsShown() then
			button:Hide()
			if api.animQuestAction then api.animQuestAction(button.flare, false) end
		end
		return
	end
	build()
	if button.itemID ~= c.item.itemID then
		button:SetAttribute("item", "item:" .. c.item.itemID)
		setPicture(c.item.icon or "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Question")
		button.itemID = c.item.itemID
		button.named = nil
		showCooldown(nil)
	end
	button.link, button.title, button.questID = c.item.link, c.title, c.id
	if not button.named then
		local name = itemName(c.item)
		button.name:SetText(name)
		button.named = name ~= "" -- (the game may not know the name yet: asked again)
	end
	button:SetAlpha(1)
	if not button:IsShown() then
		button:Show()
		if api.animQuestAction then api.animQuestAction(button.flare, true) end
	end
	updateCount()
end

local function refresh()
	if preview then return end
	apply((pick()))
end
api.refreshQuestAction = refresh
function api.questActionButton() return button end -- (tests)
function api.questActionDirty() dirty = true end

-- Settings: show the button for 15 s (with a sample icon, no item) so you can move it
function api.questActionPreview()
	if inCombat() then return end
	build()
	preview = true
	button:SetAttribute("item", nil)
	button.itemID, button.link, button.title = nil, nil, "Ctrl+right-drag to move it"
	setPicture("Interface\\AddOns\\ForeverTrackerPlus\\Textures\\LootBag")
	button.count:SetText("")
	button.name:SetText("Quest item")
	showCooldown(nil)
	button:SetAlpha(1)
	button:Show()
	if api.animQuestAction then api.animQuestAction(button.flare, true) end
	if C_Timer and C_Timer.After then C_Timer.After(15, function() preview = false; refresh() end) end
end
function api.resetQuestAction()
	db.questActionPos = nil
	if button and not inCombat() then placeButton() end
end

---------------------------------------------------------------------------------------------------------------------
-- Events and the timer
local events = CreateFrame("Frame")
events:SetScript("OnEvent", ftpTimed("Tracker/QuestAction", function(_, event)
	if event == "QUEST_LOG_UPDATE" or event == "QUEST_WATCH_LIST_CHANGED" or event == "PLAYER_ENTERING_WORLD" then
		dirty = true
	elseif event == "PLAYER_REGEN_ENABLED" then
		if pending then refresh() end
	elseif event == "UPDATE_BINDINGS" then
		updateKey()
	else -- BAG_UPDATE_COOLDOWN, BAG_UPDATE_DELAYED
		updateCount()
	end
end))
ns.onLogin[#ns.onLogin + 1] = function()
	db = ns.db
	for _, e in ipairs({ "QUEST_LOG_UPDATE", "QUEST_WATCH_LIST_CHANGED", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED",
		"BAG_UPDATE_COOLDOWN", "BAG_UPDATE_DELAYED", "UPDATE_BINDINGS" }) do
		pcall(events.RegisterEvent, events, e)
	end
	if C_Timer and C_Timer.NewTicker then
		C_Timer.NewTicker(0.5, ftpTimed("Tracker/QuestAction timer", function()
			if not on() then
				if button and button:IsShown() and not preview then apply(nil) end
				return
			end
			-- the seconds left, in combat too (text only)
			if button and button.waiting and button:IsShown() then showCooldown(button.cdStart, button.cdDuration) end
			if not dirty and #candidates == 0 and not (button and button:IsShown()) then return end
			local ok, err = pcall(refresh)
			if not ok and geterrorhandler then geterrorhandler()(err) end
		end))
	end
end

-- the key binding's name (Bindings.xml)
_G["BINDING_NAME_CLICK " .. NAME .. ":LeftButton"] = "Use the nearby quest item"

-- Settings > Helpers > On screen > Quest items (Questing.lua's page calls this)
function api.declareQuestActionSettings(k)
	k.check("Big quest item button", function() return db.questAction ~= false end,
		function(v) db.questAction = v and true or false; refresh() end)
	k.help("near the place your closest tracked quest's item is used, a big button with it shows at the bottom middle. "
		.. "Ctrl+right-drag to move it. Key: Key Bindings > AddOns")
	if k.slider then
		k.slider("Show it within (yards)", 30, 300, 10, "%d", function() return range() end,
			function(v) db.questActionRange = v; refresh() end, function() return db.questAction ~= false end, 24)
	end
	k.buttons("Show it to move it", {
		{ "Show it to move it", function() api.questActionPreview() end, 160 },
		{ "Reset its position", function() api.resetQuestAction() end, 160 },
	})
end
