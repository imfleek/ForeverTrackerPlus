-- 3.3.10 (user: "All plus the warning", 28 Dec): a question before an item of a saved gear set is sold, an offer to buy it
-- back when it was sold another way, and a line in the game's delete question. Switch: db.setGuard (on by default).
--   Selling: while the mouse is on such an item at an open merchant, its bag button takes no right click; the click asks.
--   The net: a gear set item that turns up on the Buyback tab without our question (dropped on the merchant, another
--   addon, a gamepad) can be bought back with one click.
-- CONSTRAINTS:
--   C_EquipmentSet.GetItemLocations crashes the WoW Forever client for some sets: only GetItemIDs is used here.
--   Nothing of the game's code is replaced and no field of its buttons is written (taint). RegisterForClicks is put back as
--   the game's bag buttons have it when the mouse leaves, the merchant closes or a key like Shift is held.
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api
local db

local function on() return db and db.setGuard ~= false end

-- item ID -> the names of the sets it is in
local setItems
local function readSets()
	local out = {}
	local E = rawget(_G, "C_EquipmentSet")
	if type(E) ~= "table" or not (E.GetEquipmentSetIDs and E.GetItemIDs and E.GetEquipmentSetInfo) then return out end
	for _, set in ipairs(E.GetEquipmentSetIDs() or {}) do
		local name = E.GetEquipmentSetInfo(set)
		local seen = {}
		for _, id in pairs(E.GetItemIDs(set) or {}) do
			if type(id) == "number" and id > 1 and type(name) == "string" and not seen[id] then
				seen[id] = true
				out[id] = out[id] and (out[id] .. ", " .. name) or name
			end
		end
	end
	return out
end
local function setsOf(id)
	if not (id and on()) then return nil end
	if not setItems then
		local ok, r = pcall(readSets)
		setItems = ok and r or {}
	end
	return setItems[id]
end
api.gearSetsOf = setsOf

local function merchantOpen()
	local m = rawget(_G, "MerchantFrame")
	return type(m) == "table" and m:IsShown() and true or false
end
local function selling() return merchantOpen() and (MerchantFrame.selectedTab or 1) == 1 end
local function slotInfo(bag, slot)
	local info = C_Container and C_Container.GetContainerItemInfo and C_Container.GetContainerItemInfo(bag, slot)
	return type(info) == "table" and info or nil
end
-- bought with tokens and can still be given back: the game asks by itself
local function refundable(bag, slot)
	local get = C_Container.GetContainerItemPurchaseInfo
	local p = get and get(bag, slot, false)
	return type(p) == "table" and ((p.money or 0) > 0 or (p.itemCount or 0) > 0 or (p.currencyCount or 0) > 0)
end

---------------------------------------------------------------------------------------------------------------------
-- The question before a sale
---------------------------------------------------------------------------------------------------------------------
local allowed = {} -- item ID -> how many sales had their "Sell"
StaticPopupDialogs["FTP_SET_SELL"] = {
	text = "%s\n\nis in your gear set: |cffffd100%s|r\n\nDo you really want to sell it?", button1 = "Sell", button2 = CANCEL or "Cancel",
	OnAccept = function(_, d)
		local info = d and selling() and slotInfo(d.bag, d.slot)
		if not (info and info.itemID == d.id) or (SpellIsTargeting and SpellIsTargeting()) then return end
		allowed[d.id] = (allowed[d.id] or 0) + 1
		C_Container.UseContainerItem(d.bag, d.slot)
	end,
	timeout = 0, whileDead = 1, hideOnEscape = 1, showAlert = 1, preferredIndex = 3,
}

local held -- { button, bag, slot, id, open }: the bag button that takes no right click now
local watch
local hooked = setmetatable({}, { __mode = "k" })
local function modifier() return IsShiftKeyDown() or IsControlKeyDown() or IsAltKeyDown() end
local function clicks(button, right)
	if InCombatLockdown() and button.IsProtected and button:IsProtected() then return false end
	if right then button:RegisterForClicks("LeftButtonUp", "RightButtonUp") else button:RegisterForClicks("LeftButtonUp") end
	return true
end
local function release()
	if not held then return end
	if clicks(held.button, true) then held = nil; watch:Hide() end -- (a protected button in combat: put back right after it)
end
local function same(button, bag, slot) return button:GetBagID() == bag and button:GetID() == slot end
local function onMouseUp(self, mouse)
	if mouse ~= "RightButton" or not held or held.button ~= self or held.open then return end
	if not (self:IsMouseOver() and same(self, held.bag, held.slot) and selling()) then return end
	local info = slotInfo(held.bag, held.slot)
	local sets = info and info.itemID == held.id and setsOf(held.id)
	if not sets then return end
	StaticPopup_Show("FTP_SET_SELL", info.hyperlink or "This item", sets, { bag = held.bag, slot = held.slot, id = held.id })
	if api.animSetSellFlash then api.animSetSellFlash(self) end
end
local function hold(button, bag, slot, id)
	if not watch then
		watch = CreateFrame("Frame"); watch:Hide()
		watch:SetScript("OnUpdate", function() -- (runs only while a button is held)
			local h = held
			if not h then watch:Hide() return end
			local info = slotInfo(h.bag, h.slot)
			if not (h.button:IsVisible() and h.button:IsMouseOver() and selling() and same(h.button, h.bag, h.slot) and info and info.itemID == h.id) then
				release()
				return
			end
			local open = modifier() and true or false
			if open ~= h.open and clicks(h.button, open) then h.open = open end
		end)
	end
	if not hooked[button] then
		hooked[button] = true
		button:HookScript("OnMouseUp", function(...) pcall(onMouseUp, ...) end)
	end
	local open = modifier() and true or false
	if not clicks(button, open) then return end
	held = { button = button, bag = bag, slot = slot, id = id, open = open }
	watch:Show()
end
-- the tooltip of a bag slot opened (the game sets it again while the mouse stays: the same item is left as it is)
local function overSlot(tip, bag, slot)
	if held then
		if held.bag == bag and held.slot == slot and held.button == tip:GetOwner() then return end
		release()
		if held then return end
	end
	if not (on() and selling()) or (SpellIsTargeting and SpellIsTargeting()) then return end
	local button = tip:GetOwner()
	-- only buttons made like the game's bag buttons: their clicks are known
	if not (button and button.RegisterForClicks and button.GetBagID and button.OnModifiedClick and same(button, bag, slot)) then return end
	local info = slotInfo(bag, slot)
	if not info or info.hasNoValue or not setsOf(info.itemID) or refundable(bag, slot) then return end
	hold(button, bag, slot, info.itemID)
end

---------------------------------------------------------------------------------------------------------------------
-- The net: sold without the question
---------------------------------------------------------------------------------------------------------------------
local seen -- item ID -> how many are on the Buyback tab; nil = no merchant
local pending = {} -- { id, link }: sold, the offer is open
local function buybackID(i)
	local M = rawget(_G, "C_MerchantFrame")
	local id = type(M) == "table" and M.GetBuybackItemID and M.GetBuybackItemID(i)
	if id then return id end
	local link = GetBuybackItemLink and GetBuybackItemLink(i)
	return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
end
local function buybackList()
	local count, links = {}, {}
	for i = 1, GetNumBuybackItems and GetNumBuybackItems() or 0 do
		local id = buybackID(i)
		if id then
			count[id] = (count[id] or 0) + 1
			links[id] = GetBuybackItemLink and GetBuybackItemLink(i) or links[id]
		end
	end
	return count, links
end
StaticPopupDialogs["FTP_SET_BUYBACK"] = {
	text = "You sold %s from your gear sets.\n\nBuy it back?", button1 = "Buy back", button2 = NO or "No",
	OnAccept = function()
		local want = {}
		for _, p in ipairs(pending) do want[p.id] = (want[p.id] or 0) + 1 end
		pending = {}
		if not merchantOpen() then return end
		for i = GetNumBuybackItems() or 0, 1, -1 do -- (from the end: the list moves up)
			local id = buybackID(i)
			if id and (want[id] or 0) > 0 then want[id] = want[id] - 1; BuybackItem(i) end
		end
	end,
	OnCancel = function(_, _, reason) if reason ~= "override" then pending = {} end end,
	timeout = 0, whileDead = 1, hideOnEscape = 1, showAlert = 1, preferredIndex = 3,
}
local function look()
	if not (seen and on() and merchantOpen()) then return end
	local count, links = buybackList()
	local new = false
	for id, n in pairs(count) do
		local more = n - (seen[id] or 0)
		while more > 0 do
			more = more - 1
			if (allowed[id] or 0) > 0 then allowed[id] = allowed[id] - 1
			elseif setsOf(id) then pending[#pending + 1] = { id = id, link = links[id] or "an item" }; new = true end
		end
	end
	seen = count
	if #pending == 0 then return end
	-- bought back by hand: no longer offered
	local left, open = {}, {}
	for id, n in pairs(count) do left[id] = n end
	for _, p in ipairs(pending) do
		if (left[p.id] or 0) > 0 then left[p.id] = left[p.id] - 1; open[#open + 1] = p end
	end
	local fewer = #open < #pending
	pending = open
	if #pending == 0 then StaticPopup_Hide("FTP_SET_BUYBACK") return end
	if new or fewer then
		local names = {}
		for i, p in ipairs(pending) do names[i] = p.link end
		StaticPopup_Show("FTP_SET_BUYBACK", table.concat(names, ", "))
	end
end
local queued = false
local function lookSoon()
	if queued or not seen then return end
	queued = true
	C_Timer.After(0.3, function() queued = false; look() end)
end

---------------------------------------------------------------------------------------------------------------------
-- Destroying: the game asks by itself; its question names the set
---------------------------------------------------------------------------------------------------------------------
local DELETE = { DELETE_ITEM = true, DELETE_GOOD_ITEM = true }
local function onPopup(which)
	if not (DELETE[which] and on() and GetCursorInfo) then return end
	local kind, id = GetCursorInfo()
	local sets = kind == "item" and type(id) == "number" and setsOf(id)
	if sets and api.popupNote then api.popupNote(which, "In your gear set: " .. sets) end
end

function api.setGearSetGuard(v)
	if db then db.setGuard = v and true or false end
	if not v then release() end
	setItems = nil
end

ns.onLogin[#ns.onLogin + 1] = function()
	db = ns.db
	local f = CreateFrame("Frame")
	for _, e in ipairs({ "EQUIPMENT_SETS_CHANGED", "MERCHANT_SHOW", "MERCHANT_CLOSED", "MERCHANT_UPDATE", "BAG_UPDATE_DELAYED" }) do pcall(f.RegisterEvent, f, e) end
	f:SetScript("OnEvent", ftpTimed("Tracker/SetGuard", function(_, event)
		if event == "EQUIPMENT_SETS_CHANGED" then setItems = nil
		elseif event == "MERCHANT_SHOW" then
			setItems, allowed, pending = nil, {}, {}
			seen = buybackList()
		elseif event == "MERCHANT_CLOSED" then
			seen, pending = nil, {}
			release()
			StaticPopup_Hide("FTP_SET_SELL"); StaticPopup_Hide("FTP_SET_BUYBACK")
		else lookSoon() end
	end))
	if hooksecurefunc then
		if GameTooltip and GameTooltip.SetBagItem then hooksecurefunc(GameTooltip, "SetBagItem", function(...) pcall(overSlot, ...) end) end
		if StaticPopup_Show then hooksecurefunc("StaticPopup_Show", function(which) pcall(onPopup, which) end) end
	end
end
