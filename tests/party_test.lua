local dir = arg[1]
_G.C_AddOns = { IsAddOnLoaded = function(n) return n == "Questie" end }
_G.IsInGroup = function() return true end
_G.IsInRaid = function() return false end
_G.GetNumSubgroupMembers = function() return 4 end
local names = { party1 = "Buoy", party2 = "Critt", party3 = "Toast", party4 = "Shichimiya" }
_G.UnitExists = function(u) return names[u] ~= nil end
_G.UnitName = function(u) return names[u] or "Me" end
_G.C_QuestLog = { IsUnitOnQuest = function(u) return u == "party1" or u == "party2" or u == "party4" end,
	GetLogIndexForQuestID = function() return 1 end }
_G.QuestieLoader = { ImportModule = function(_, n)
	if n == "QuestieComms" then
		return { remoteQuestLogs = { [42] = {
			["Buoy-Forever"] = { { fulfilled = 7, required = 12, finished = false } },
			Critt = { { fulfilled = 12, required = 12, finished = true } },
		} } }
	end
end }
local api = {}
local ns = { api = api, onLogin = {}, db = { tooltips = true } }
assert(loadfile(dir .. "/Tracker/Party.lua"))("x", { tracker = ns })
local tip = { AddLine = function(_, t) print(t) end, AddDoubleLine = function(_, a, b, _, _, _, r, g, bb) print(("%-12s %s  (%.1f %.1f %.1f)"):format(a, b, r, g, bb)) end }
api.addPartyProgress(tip, 42)
-- 3.3.4: on our own quest tooltip the party is a card with bars, nothing is written into the tooltip
do
	local function check(l, c) print((c and "ok   " or "FAIL ") .. l) end
	local M = {}
	local function obj() return setmetatable({ shown = true, hooks = {} }, { __index = function(_, k) return M[k] or function() end end }) end
	M.SetText = function(s, t) s.txt = t end
	M.Show = function(s) s.shown = true end
	M.Hide = function(s) s.shown = false end
	M.IsShown = function(s) return s.shown end
	M.SetShown = function(s, v) s.shown = v and true or false end
	M.GetWidth = function() return 200 end
	M.GetHeight = function() return 100 end
	M.GetEffectiveScale = function() return 1 end
	M.GetBottom = function() return 500 end
	M.HookScript = function(s, k, fn) s.hooks[k] = fn end
	M.CreateTexture = obj; M.CreateFontString = obj; M.CreateMaskTexture = obj
	local frames = {}
	_G.CreateFrame = function(_, name) local f = obj(); if name then frames[name] = f end return f end
	_G.GameTooltip = obj()
	local ownerHook
	_G.hooksecurefunc = function(_, k, fn) if k == "SetOwner" then ownerHook = fn end end
	assert(loadfile(dir .. "/Tracker/Trail.lua"))("x", { tracker = ns })
	local wrote = 0
	_G.GameTooltip.AddLine = function() wrote = wrote + 1 end
	_G.GameTooltip.AddDoubleLine = function() wrote = wrote + 1 end
	api.addPartyProgress(_G.GameTooltip, 42)
	local card = frames.ForeverTrackerPlusPartyCard
	check("the card shows, the tooltip is left alone", card and card.shown and wrote == 0)
	check("first letter, count and share", card.rows[1].node.text.txt == "B" and card.rows[1].count.txt == "7/12"
		and math.abs(card.rows[1].bar.share - 7 / 12) < 0.001)
	check("done: a full bar", card.rows[2].count.txt == "done" and card.rows[2].bar.share == 1)
	check("not on the quest: an empty bar", card.rows[3].count.txt == "not on quest" and card.rows[3].bar.share == 0)
	check("on it, nothing shared: said so", card.rows[4].count.txt == "on quest, not shared")
	ownerHook()
	check("the tooltip taken by something else: the card goes", not card.shown)
	api.addPartyProgress(_G.GameTooltip, 42)
	_G.GameTooltip.hooks.OnHide()
	check("the tooltip closed: the card goes", not card.shown)
	check("the share of more goals", api.partyShare({ "5/10", "1/1" }) == 0.75 and api.partyShare({}) == 1)
end
