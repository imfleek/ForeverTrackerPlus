-- 3.2.6: reading SpecBisTooltip (DungeonLoot.lua; user: "All specbistooltip integration should be dynamic and update to
-- their updates/bis changes"): its lines as version 1.2.5 writes them (the spec's icon first), your spec's best items
-- for a slot, and what we read is forgotten when its settings change.
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end

local now = 100
local SBT = "|T136031:20:20:0:0|t"
local MINE, OTHER = "|T132355:20:20:0:0|t", "|T132347:20:20:0:0|t"
local function link(id) return ("|cffa335ee|Hitem:%d::::::::60:::::|h[Item %d]|h|r"):format(id, id) end
-- the lines SpecBisTooltip puts on each test item: { left, right }
local LINES = {
	[101] = { { MINE .. ": " .. link(500), "Source: Baron (Stratholme)[Dungeon] " .. SBT }, { MINE .. " |cff90ee90BiS (Phase 1)", SBT },
		{ OTHER .. " |cffffff4bPre-BiS (Phase 1)", SBT } },
	[102] = { { MINE .. ": " .. link(500), SBT }, { MINE .. " |cffff4b47Not BiS", SBT }, { OTHER .. " |cff90ee90BiS (Phase 1)", SBT } },
	[103] = { { MINE .. ": " .. link(500), SBT }, { MINE .. " |cffffff4bPre-BiS (Phase 2)", SBT } },
	[104] = { { MINE .. ": " .. link(600), SBT }, { MINE .. ": " .. link(601), SBT }, { OTHER .. ": " .. link(700), SBT } },
	-- (user: "Why is Blackhand's Breadth not showing in our list"): an item not loaded yet: its bare number
	[106] = { { MINE .. " (Feral DPS): 13965", SBT }, { MINE .. " (Feral DPS): " .. link(602), SBT }, { MINE .. " |cff90ee90BiS (Phase 1)", SBT } },
}
local env
local function fs() local f = { text = nil }; f.GetText = function(self) return self.text end; return f end
local function frame(name)
	local f = {}
	return setmetatable(f, { __index = function(_, k)
		if k == "SetItemByID" then
			return function(self, id)
				local list = LINES[id] or {}
				self.n = #list + 1
				env[name .. "TextLeft1"], env[name .. "TextRight1"] = fs(), fs()
				env[name .. "TextLeft1"].text = "Item " .. id
				for i, x in ipairs(list) do
					env[name .. "TextLeft" .. (i + 1)], env[name .. "TextRight" .. (i + 1)] = fs(), fs()
					env[name .. "TextLeft" .. (i + 1)].text, env[name .. "TextRight" .. (i + 1)].text = x[1], x[2]
				end
			end
		end
		if k == "NumLines" then return function(self) return self.n or 0 end end
		return function() end
	end })
end
local ns = { api = {}, onLogin = {}, db = {} }
local api = ns.api
env = setmetatable({
	CreateFrame = function(_, name) return frame(name or "x") end,
	UIParent = {}, GetTime = function() return now end,
	C_AddOns = { IsAddOnLoaded = function(n) return n == "SpecBisTooltip" end,
		GetAddOnMetadata = function(n, f) if f == "IconTexture" then return "136031" end if f == "Version" then return "1.2.5" end end },
	GetItemInfo = function(id) return "Item " .. id end,
	C_Item = { GetItemInfoInstant = function() return 1, "Armor", "Plate", "INVTYPE_HEAD" end },
	wipe = function(t) for k in pairs(t) do t[k] = nil end return t end,
	issecretvalue = function() return false end,
	SBTTAB = { SHOWPREBIS = true }, SBTTABPC = {},
}, { __index = _G })
env._G = env
assert(loadfile(dir .. "/Tracker/DungeonLoot.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })

check("1.2.5 lines: your spec's green line: best in slot", api.dungeonLootReadSbt(101) == "bis")
check("your spec red, another spec green: not for you", api.dungeonLootReadSbt(102) == false)
check("your spec yellow: pre-best in slot", api.dungeonLootReadSbt(103) == "pre")
check("no lines: not best", api.dungeonLootReadSbt(105) == false)
local bis = api.sbtBisFor(104)
check("your spec's best items for the slot (both rings), not the other spec's", bis and #bis == 2 and bis[1] == 600 and bis[2] == 601)
check("kept: the loot journal's word", api.lootVerdict(101) == "bis")
-- SpecBisTooltip changes its answer (a new version of its lists, or you pick another spec in it)
LINES[101][2][1] = MINE .. " |cffff4b47Not BiS"
check("still kept a moment", api.lootVerdict(101) == "bis")
now = now + 3
env.SBTTABPC.SPEC = 2
local refreshed = false
api.lootWindowRefresh = function() refreshed = true end
check("its settings changed: read again", api.lootVerdict(101) == nil)
check("the loot journal is drawn again", refreshed)
LINES[101][2][1] = MINE .. " |cff90ee90BiS (Phase 2)"
now = now + 3
check("no change: kept", api.lootVerdict(101) == nil)
now = now + 125
check("2 minutes later: read again (its lists may be new)", api.lootVerdict(101) == "bis")
LINES[104][1][1] = MINE .. ": " .. link(650)
now = now + 3
env.SBTTABPC.INVTYPE_FINGER1 = 650 -- your own pick in SpecBisTooltip
check("your own best item in SpecBisTooltip: read again", api.sbtBisFor(104)[1] == 650)
local asked = {}
env.C_Item.RequestLoadItemDataByID = function(id) asked[id] = true end
local b6 = api.sbtBisFor(106)
check("an item not loaded yet (its bare number): still on the list, first, and asked to load", b6 and #b6 == 2
	and b6[1] == 13965 and b6[2] == 602 and asked[13965])
check("a bare-number line is not read as a word on the item", api.dungeonLootReadSbt(106) == "bis")
print(pass and "PASS" or "FAILED")
