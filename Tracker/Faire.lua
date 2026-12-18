-- ForeverTrackerPlus 3.3.3 (user: "Yes, add it"): the Darkmoon Faire on item tooltips. An item the Faire takes says how
-- many it wants, for how many prize tickets, and when the Faire is open (db.faireTooltip, on by default; /qt >
-- Tooltips > Items). LootExtras.lua calls api.faireTipLines, above "Drops from".
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api

local FACTION, TICKET = 909, 19182
-- [tier] = { tickets, level, the quest is gone from this much reputation on }
local TIERS = { { 1, 1, 600 }, { 4, 10, 1100 }, { 8, 20, 1700 }, { 12, 30, 2500 }, { 20, 40 } }
-- [itemID] = { how many, tier, its own reputation limit }
local ITEMS = {
	-- Yebb Neblegear
	[5134] = { 5, 1, 500 }, [11407] = { 5, 2 }, [4582] = { 5, 3 }, [5117] = { 5, 4 }, [11404] = { 10, 5 }, [19933] = { 10, 5 },
	-- Kerri Hicks
	[3240] = { 10, 1 }, [3486] = { 7, 2 }, [3835] = { 3, 3 }, [7945] = { 1, 4 }, [12644] = { 8, 5 },
	-- Chronos
	[2309] = { 3, 1 }, [2314] = { 3, 2 }, [5739] = { 3, 3 }, [8185] = { 1, 4 }, [15564] = { 8, 5 },
	-- Rinling
	[4363] = { 5, 1 }, [4375] = { 7, 2 }, [9313] = { 36, 3 }, [11590] = { 6, 4 }, [15994] = { 6, 5 },
}
api.faireItems = ITEMS -- (tests)

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function plain(v) return type(v) == "number" and not isSecret(v) and v or nil end

-- the Faire opens on the Monday after the month's first Friday, 4:00 realm time, for 7 days
local DAY = 86400
local MONTHS = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October",
	"November", "December" }
local function opening(year, month)
	local first = date("*t", time({ year = year, month = month, day = 1, hour = 12 })).wday -- 1: Sunday, 6: Friday
	local day = 1 + (6 - first) % 7 + 3
	return time({ year = year, month = month, day = day, hour = 4, min = 0 }), day
end
local function realmNow()
	local DT = rawget(_G, "C_DateAndTime")
	if type(DT) == "table" and DT.GetCurrentCalendarTime then
		local ok, t = pcall(DT.GetCurrentCalendarTime)
		if ok and type(t) == "table" and plain(t.year) and plain(t.month) and plain(t.monthDay) then
			return t.year, t.month, time({ year = t.year, month = t.month, day = t.monthDay, hour = plain(t.hour) or 0,
				min = plain(t.minute) or 0 })
		end
	end
	local t = date("*t")
	return t.year, t.month, time()
end
local function days(sec)
	local n = math.ceil(sec / DAY)
	if n <= 1 then return "less than a day" end
	return n .. " days"
end
-- -> is it open?, the text
function api.faireWhen()
	local year, month, now = realmNow()
	local start, day = opening(year, month)
	if now >= start and now < start + 7 * DAY then
		return true, ("open now, for %s more"):format(days(start + 7 * DAY - now))
	end
	if now >= start then
		month = month + 1
		if month > 12 then year, month = year + 1, 1 end
		start, day = opening(year, month)
	end
	return false, ("opens %s %d, in %s"):format(MONTHS[month], day, days(start - now))
end

local function reputation()
	local CR = rawget(_G, "C_Reputation")
	if not (type(CR) == "table" and CR.GetFactionDataByID) then return nil end
	local ok, d = pcall(CR.GetFactionDataByID, FACTION)
	return ok and type(d) == "table" and plain(d.currentStanding) or nil
end

function api.faireTipLines(tip, id)
	local db = ns.db
	if not db or db.faireTooltip == false or not plain(id) then return end
	local it = ITEMS[id]
	if not it and id ~= TICKET then return end
	if it then
		local tier = TIERS[it[2]]
		local text = ("|cffc080ffDarkmoon Faire:|r %d for %d ticket%s"):format(it[1], tier[1], tier[1] == 1 and "" or "s")
		local level, rep, cap = plain(UnitLevel("player")), reputation(), it[3] or tier[3]
		if level and level < tier[2] then
			text = text .. ("  |cffff7060from level %d|r"):format(tier[2])
		elseif cap and rep and rep >= cap then
			text = text .. "  |cff999999(your reputation is too high for this one)|r"
		end
		tip:AddLine(text, 0.85, 0.85, 0.85)
	end
	local open, when = api.faireWhen()
	if not it then when = "|cffc080ffDarkmoon Faire:|r " .. when else when = when:sub(1, 1):upper() .. when:sub(2) end
	if open then tip:AddLine(when, 0.4, 1, 0.4) else tip:AddLine(when, 0.7, 0.7, 0.7) end
end

api.tooltipRows = api.tooltipRows or {}
api.tooltipRows[#api.tooltipRows + 1] = { tab = "items", declare = function(k)
	local db = ns.db
	k.check("Darkmoon Faire on item tooltips", function() return db.faireTooltip ~= false end,
		function(v) db.faireTooltip = v and true or false end)
	k.help("hover an item the Faire takes: how many it wants, for how many tickets, and when the Faire is open")
end }
