-- 3.3.3: the Darkmoon Faire on item tooltips (Tracker/Faire.lua). Run: texlua faire_test.lua ..
local fails = 0
local function check(what, ok) print((ok and "ok   " or "FAIL ") .. what); if not ok then fails = fails + 1 end end
_G.time, _G.date = os.time, os.date
local now, level, rep = { year = 2026, month = 12, monthDay = 14, hour = 15, minute = 0 }, 60, nil
_G.UnitLevel = function() return level end
_G.C_DateAndTime = { GetCurrentCalendarTime = function() return now end }
_G.C_Reputation = { GetFactionDataByID = function(id) return id == 909 and rep and { currentStanding = rep } or nil end }
local api = {}
local ns = { api = api, db = {} }
local dir = arg[1] or ".."
assert(loadfile(dir .. "/Tracker/Faire.lua"))("ForeverTrackerPlus", { tracker = ns })
local lines
local tip = { AddLine = function(_, t) lines[#lines + 1] = t end }
local function hover(id) lines = {}; api.faireTipLines(tip, id); return table.concat(lines, "\n") end
local function has(s, w) return s:find(w, 1, true) ~= nil end
local function at(y, m, d, h) now = { year = y, month = m, monthDay = d, hour = h or 12, minute = 0 } end

local t = hover(5134)
check("5 Small Furry Paws for 1 ticket", has(t, "Darkmoon Faire:|r 5 for 1 ticket") and not has(t, "tickets"))
check("closed: the next one over the new year", has(t, "Opens January 4, in 21 days"))
check("more tickets", has(hover(9313), "36 for 8 tickets"))
check("another item: no line", hover(6948) == "")
check("a prize ticket: only when", #lines == 0 and has(hover(19182), "Darkmoon Faire:|r opens January 4") and #lines == 1)
-- the known dates: 9 Nov, 7 Dec 2026, 4 Jan, 8 Feb, 8 Mar, 5 Apr 2027
local good = true
for _, d in ipairs({ { 2026, 11, 9 }, { 2026, 12, 7 }, { 2027, 1, 4 }, { 2027, 2, 8 }, { 2027, 3, 8 }, { 2027, 4, 5 } }) do
	at(d[1], d[2], d[3], 3); if api.faireWhen() then good = false end
	at(d[1], d[2], d[3], 5); if not api.faireWhen() then good = false end
	at(d[1], d[2], d[3] + 7, 3); if not api.faireWhen() then good = false end
	at(d[1], d[2], d[3] + 7, 5); if api.faireWhen() then good = false end
end
check("the known Faire weeks: open from Monday 4:00 for 7 days", good)
at(2026, 12, 8)
check("open: says so", has(hover(5134), "Open now, for 6 days more"))
at(2026, 12, 14, 1)
check("the last hours", has(hover(5134), "less than a day"))
level = 12
check("too low a level", has(hover(5117), "from level 30") and not has(hover(11407), "from level"))
level, rep = 60, 1100
check("too much reputation", has(hover(11407), "reputation is too high") and not has(hover(4582), "too high") and not has(hover(15994), "too high"))
_G.issecretvalue = function(v) return v == rep or v == level end
check("hidden values: no error, still the line", has(hover(11407), "5 for 4 tickets") and not has(hover(11407), "too high"))
_G.issecretvalue = nil
_G.C_DateAndTime, _G.C_Reputation = nil, nil
check("no calendar, no reputation: no error", has(hover(5134), "5 for 1 ticket"))
local row = api.tooltipRows[1]
local set
row.declare({ check = function(_, get, s) set = s; check("the switch is on by default", get() == true) end, help = function() end })
set(false)
check("switched off: no line", hover(5134) == "" and row.tab == "items")
print(fails == 0 and "ALL PASSED" or "SOME FAILED")
os.exit(fails == 0 and 0 or 1)
