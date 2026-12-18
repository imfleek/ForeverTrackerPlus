-- 3.1.1: OneForAll's reward coin or EllesmereUI's Flight Timer on as well as ours: the player is asked which to keep
-- (Helpers.lua). "Use ours" turns the other addon's switch off; "Keep theirs" turns ours off.
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end

local on, shown, said = {}, {}, {}
local ns = { api = {}, onLogin = {}, db = {} }
local env = setmetatable({
	CreateFrame = function() return setmetatable({}, { __index = function() return function() end end }) end,
	C_AddOns = { IsAddOnLoaded = function(n) return on[n] or false end },
	C_Timer = { NewTicker = function() return {} end, After = function() end },
	UIParent = {}, StaticPopupDialogs = {},
	StaticPopup_Show = function(which, text, _, data) shown[#shown + 1] = { which = which, text = text, data = data } end,
	DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) said[#said + 1] = m end },
}, { __index = _G })
env._G = env
assert(loadfile(dir .. "/Tracker/Helpers.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
for _, fn in ipairs(ns.onLogin) do pcall(fn) end
local api, popup = ns.api, env.StaticPopupDialogs.RXPFT_ADDON_CLASH
local function click(button) local s = table.remove(shown, 1); if button == 1 then popup.OnAccept(nil, s.data) else popup.OnCancel(nil, s.data, "clicked") end end

api.checkAddonClashes()
check("no other addon: nothing asked", #shown == 0)
on.OneForAll, on.EllesmereUIForeverEssentials = true, true
env.OneForAllDB = { qol = {} }
env.EllesmereUIDB = {}
api.checkAddonClashes()
check("both on: the coin is asked first", #shown == 1 and shown[1].text:find("OneForAll") ~= nil)
check("popup has the right buttons", popup.button1 == "Use ours" and popup.button2 == "Keep theirs")
click(1)
check("Use ours: OneForAll's coin off, ours still on", env.OneForAllDB.qol.questSellCoin == false and ns.db.rewardHint ~= false)
check("then the flight timer is asked", #shown == 1 and shown[1].text:find("EllesmereUI") ~= nil)
click(2)
check("Keep theirs: our flight times off, theirs untouched", ns.db.flightTimes == false and env.EllesmereUIDB.flightTimer == nil)
api.checkAddonClashes()
check("asked again later: nothing (one of each pair is off)", #shown == 0)
ns.db.flightTimes = true
api.checkAddonClashes("flightTimes")
check("our switch turned on again: asked again", #shown == 1)
popup.OnCancel(nil, table.remove(shown, 1).data, "override")
check("popup closed some other way: nothing changes", ns.db.flightTimes == true and env.EllesmereUIDB.flightTimer == nil)
env.OneForAllDB = "broken"
check("odd saved data: no error", pcall(api.checkAddonClashes))
-- 3.2.6: EllesmereUI 10's Most Valuable Reward (off by default there)
env.OneForAllDB = { qol = { questSellCoin = false } }
ns.db.rewardHint = true
-- the flight timer popup still open from above: closed
while #shown > 0 do popup.OnCancel(nil, table.remove(shown, 1).data, "override") end
api.checkAddonClashes("rewardHint")
check("EllesmereUI's reward mark off (its default): not asked", #shown == 0 and not api.addonClashOn("rewardHint"))
env.EllesmereUIDB.questRewards = { mode = "icon" }
check("its mark on: a clash, also with OneForAll's off", api.addonClashOn("rewardHint"))
api.checkAddonClashes("rewardHint")
check("asked about EllesmereUI's mark", #shown == 1 and shown[1].text:find("Most Valuable Reward", 1, true) ~= nil)
click(1)
check("Use ours: its mark off, ours on", env.EllesmereUIDB.questRewards.mode == "none" and ns.db.rewardHint ~= false
	and not api.addonClashOn("rewardHint"))

-- 3.3.3 (user: "remove the specbistooltip integration"): no question about SpecBisTooltip any more
while #shown > 0 do popup.OnCancel(nil, table.remove(shown, 1).data, "override") end
on.SpecBisTooltip = true
api.checkAddonClashes("gearItemTip")
check("SpecBisTooltip on: not asked, our best in slot lines stay on", #shown == 0 and ns.db.gearItemTip ~= false
	and not api.addonClashOn("gearItemTip"))

-- 3.2.10: Leatrix Plus's best reward mark: our coin stays away while it is on
on.Leatrix_Plus, env.LeaPlusDB = true, { AutomateQuests = "On", AutoQuestHighlightReward = "On" }
check("Leatrix Plus marks the reward: seen", api.leatrixMarksReward() == true)
env.LeaPlusDB.AutomateQuests = "Off"
check("its Automate quests off: no mark, our coin shows", api.leatrixMarksReward() == false)
env.LeaPlusDB, on.Leatrix_Plus = "broken", true
check("odd Leatrix data: no error, our coin shows", api.leatrixMarksReward() == false)

print(pass and "ALL OK" or "SOME FAILED")
