-- 3.3.10: SetGuard: the question before an item of a saved gear set is sold, the offer to buy it back, the delete question.
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c and true or false end

local sets = { [0] = { "Tank", { [1] = 100, [2] = -1, [11] = 0 } }, [3] = { "Heal", { [1] = 100, [5] = 200 } } }
local bags = { [1] = { itemID = 100, hyperlink = "|Hitem:100|h[Helm]|h" }, [2] = { itemID = 300, hyperlink = "|Hitem:300|h[Junk]|h" }, [3] = { itemID = 200, hyperlink = "|Hitem:200|h[Chest]|h" } }
local buyback, shown, hidden, used, bought, afters, frames, hooks, notes = {}, {}, {}, {}, {}, {}, {}, {}, {}
local shift, combat, over, cursor, merchant = false, false, true, nil, true
local function frame()
	local f = { shown = true, scripts = {} }
	function f:RegisterEvent() end
	function f:SetScript(k, fn) self.scripts[k] = fn end
	function f:Show() self.shown = true end
	function f:Hide() self.shown = false end
	frames[#frames + 1] = f
	return f
end
local env = setmetatable({
	CreateFrame = frame, StaticPopupDialogs = {},
	StaticPopup_Show = function(which, a, b, data) shown[#shown + 1] = { which, a, b, data }; if hooks.StaticPopup_Show then hooks.StaticPopup_Show(which) end end,
	StaticPopup_Hide = function(which) hidden[#hidden + 1] = which end,
	hooksecurefunc = function(a, b, c) if c then hooks[b] = c else hooks[a] = b end end,
	GameTooltip = { SetBagItem = function() end },
	MerchantFrame = { selectedTab = 1, IsShown = function() return merchant end },
	C_Container = { GetContainerItemInfo = function(_, slot) return bags[slot] end, UseContainerItem = function(_, slot) used[#used + 1] = slot end },
	C_EquipmentSet = { GetEquipmentSetIDs = function() return { 0, 3 } end, GetEquipmentSetInfo = function(i) return sets[i][1] end,
		GetItemIDs = function(i) return sets[i][2] end, GetItemLocations = function() error("crashes the Forever client") end },
	GetNumBuybackItems = function() return #buyback end,
	GetBuybackItemLink = function(i) return "|Hitem:" .. buyback[i] .. "|h[x" .. buyback[i] .. "]|h" end,
	BuybackItem = function(i) bought[#bought + 1] = table.remove(buyback, i) end,
	GetCursorInfo = function() if cursor then return "item", cursor end end,
	IsShiftKeyDown = function() return shift end, IsControlKeyDown = function() return false end, IsAltKeyDown = function() return false end,
	InCombatLockdown = function() return combat end,
	C_Timer = { After = function(_, fn) afters[#afters + 1] = fn end },
}, { __index = _G })
env._G = env
local flashed = {}
local ns = { api = { animSetSellFlash = function(b) flashed[#flashed + 1] = b end, popupNote = function(which, t) notes[#notes + 1] = which .. ": " .. t end }, onLogin = {}, db = {} }
assert(loadfile(dir .. "/Tracker/SetGuard.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
for _, fn in ipairs(ns.onLogin) do fn() end
local events = frames[1].scripts.OnEvent
local function fire(e) events(nil, e); local a = afters; afters = {}; for _, fn in ipairs(a) do fn() end end

local function button(slot)
	local b = { clicks = "Left Right", scripts = {} }
	function b:RegisterForClicks(...) self.clicks = table.concat({ ... }, " "):gsub("ButtonUp", "") end
	function b:GetBagID() return 0 end
	function b:GetID() return slot end
	function b:OnModifiedClick() end
	function b:HookScript(k, fn) self.scripts[k] = fn end
	function b:IsVisible() return true end
	function b:IsMouseOver() return over end
	function b:IsProtected() return true end
	return b
end
local function hover(b) hooks.SetBagItem({ GetOwner = function() return b end }, 0, b:GetID()) end
local function tick() local w = frames[2]; if w and w.shown then w.scripts.OnUpdate(w) end end

check("the names of both sets, empty slots left out", ns.api.gearSetsOf(100):find("Tank") and ns.api.gearSetsOf(100):find("Heal") and ns.api.gearSetsOf(200) == "Heal" and not ns.api.gearSetsOf(0) and not ns.api.gearSetsOf(-1))
fire("MERCHANT_SHOW")
local junk, helm = button(2), button(1)
hover(junk)
check("an item of no set: its button is left alone", junk.clicks == "Left Right" and not junk.scripts.OnMouseUp)
hover(helm)
check("a gear set item: no right click", helm.clicks == "Left")
helm.scripts.OnMouseUp(helm, "LeftButton")
check("a left click asks nothing", #shown == 0)
helm.scripts.OnMouseUp(helm, "RightButton")
local q = shown[1]
check("a right click asks and names the item", q and q[1] == "FTP_SET_SELL" and q[2]:find("Helm") and q[3]:find("Tank") and #used == 0)
env.StaticPopupDialogs.FTP_SET_SELL.OnAccept(nil, q[4])
check("its bag slot flashes once", #flashed == 1 and flashed[1] == helm)
check("Sell: it is sold", used[1] == 1)
buyback = { 100 }
fire("MERCHANT_UPDATE")
check("sold after our question: no offer to buy it back", #shown == 1)
bags[1] = { itemID = 300 }
env.StaticPopupDialogs.FTP_SET_SELL.OnAccept(nil, q[4])
check("another item is there now: nothing is sold", #used == 1)
bags[1] = { itemID = 100, hyperlink = "|Hitem:100|h[Helm]|h" }

shift = true; tick()
check("Shift held: the click belongs to the game", helm.clicks == "Left Right")
shift = false; tick()
check("Shift let go: held again", helm.clicks == "Left")
combat, over = true, false; tick()
check("in combat a protected button is not touched", helm.clicks == "Left")
combat = false; tick()
check("the mouse is away: both clicks are back", helm.clicks == "Left Right" and not frames[2].shown)
over = true
hover(helm); fire("MERCHANT_CLOSED")
check("the merchant closes: both clicks are back, the questions close", helm.clicks == "Left Right" and #hidden >= 2)
merchant = false; hover(helm)
check("no merchant: nothing is held", helm.clicks == "Left Right")

merchant = true; fire("MERCHANT_SHOW")
check("what was on the Buyback tab before is not offered", #shown == 1)
buyback = { 100, 300, 200 }
fire("BAG_UPDATE_DELAYED")
check("sold another way: buy it back?", #shown == 2 and shown[2][1] == "FTP_SET_BUYBACK" and shown[2][2]:find("x200") and not shown[2][2]:find("x300"))
buyback = { 100, 300, 200, 100 }
fire("BAG_UPDATE_DELAYED")
env.StaticPopupDialogs.FTP_SET_BUYBACK.OnCancel(nil, nil, "override")
check("a second one: one question for both", #shown == 3 and shown[3][2]:find("x200") and shown[3][2]:find("x100"))
env.StaticPopupDialogs.FTP_SET_BUYBACK.OnAccept()
check("Buy back: only those two", #bought == 2 and #buyback == 2 and buyback[1] == 100 and buyback[2] == 300)
fire("MERCHANT_UPDATE")
check("then it is quiet", #shown == 3)
buyback = { 100, 300, 200 }; fire("MERCHANT_UPDATE")
buyback = { 100, 300 }; hidden = {}; fire("MERCHANT_UPDATE")
check("bought back by hand: the question closes", #shown == 4 and hidden[1] == "FTP_SET_BUYBACK")

cursor = 200; env.StaticPopup_Show("DELETE_GOOD_ITEM")
check("the delete question names the set", notes[1] == "DELETE_GOOD_ITEM: In your gear set: Heal")
cursor = 300; env.StaticPopup_Show("DELETE_ITEM")
check("not for other items", #notes == 1)

sets[3][2] = {}; fire("EQUIPMENT_SETS_CHANGED")
check("a set changed: read again", ns.api.gearSetsOf(200) == nil and ns.api.gearSetsOf(100) == "Tank")
hover(helm); ns.api.setGearSetGuard(false)
check("turned off: the click is back, no names", helm.clicks == "Left Right" and ns.api.gearSetsOf(100) == nil)
hover(helm)
check("turned off: nothing is held", helm.clicks == "Left Right")
print(pass and "ALL OK" or "SOME FAILED")
