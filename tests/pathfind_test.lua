-- 3.3.7: our own path finder (Tracker/PathFind.lua): a small made-up map, then the real one (Tracker/PathMap*.lua).
local dir = arg[1]
local pass = true
local function check(l, c, got) print((c and "ok   " or "FAIL ") .. l .. (c and "" or "  got: " .. tostring(got))); pass = pass and c end
local inflate = dofile("inflate.lua")
local root = { tracker = { api = {} } }
local plain = {} -- (the made-up tiles are not packed)
local ticks = 0
local worker
local faction = nil
local env = setmetatable({
	GetTime = function() return 0 end, debugprofilestop = function() ticks = ticks + 0.05 return ticks end,
	CreateFrame = function() worker = { SetScript = function() end, Show = function() end, Hide = function() end } return worker end,
	Enum = { CompressionMethod = { Zlib = 1 } }, C_EncodingUtil = { DecompressString = function(t) return plain[t] or inflate(t) end },
	UnitFactionGroup = function() return faction end,
	geterrorhandler = function() return function(e) check("no error", false, e) end end,
}, { __index = _G })
env._G = env
for _, f in ipairs({ "PathMap0", "PathMap1", "PathMap2991", "PathFoes", "PathFind" }) do
	assert(loadfile(dir .. "/Tracker/" .. f .. ".lua", nil, env))("ForeverTrackerPlus", root)
end
local api = root.tracker.api
local hard = false
api.hardcore = function() return hard end
local steps
local function go(map, x1, y1, x2, y2)
	local w, why
	local ok, no = api.pathFind(map, x1, y1, x2, y2, function(a, b) w, why = a, b end)
	if not ok then return nil, no end
	steps = 0
	while api.pathBusy() do api.pathStep(); steps = steps + 1 end
	return w, why
end
local function straight(x1, y1, x2, y2) return math.sqrt((x1 - x2) ^ 2 + (y1 - y2) ^ 2) end

-- a made-up tile: 64 x 64 open cells, a wall from the west side to column 50 between rows 19 and 20, water in rows 40-49
local TOP, CELL = 17066.6666, 533.33333 / 64
local function at(row, col) return TOP - (row + 0.5) * CELL, TOP - (col + 0.5) * CELL end
local function tile(change)
	local t, extra = {}, {}
	for row = 0, 63 do
		for col = 0, 63 do
			local v = 1 + (col < 63 and 16 or 0) + (row < 63 and 32 or 0)
			if row == 19 and col <= 50 then v = v - 32 end
			if row >= 40 and row < 50 then v = v + 8 end
			if change then local more; v, more = change(row, col, v); if more then extra[#extra + 1] = more end end
			t[#t + 1] = string.char(v)
		end
	end
	return table.concat(t) .. table.concat(extra)
end
plain.a = tile()
root.pathMap[5] = { [0] = "a" }
local function way(r1, c1, r2, c2)
	local x1, y1 = at(r1, c1); local x2, y2 = at(r2, c2)
	return go(5, x1, y1, x2, y2)
end
local w = way(5, 5, 15, 45)
check("open ground: one straight line", w and #w.points == 2 and math.abs(w.yards - math.sqrt(10 ^ 2 + 40 ^ 2) * CELL) < 0.01, w and #w.points)
w = way(10, 10, 30, 10)
check("a wall: round its end, few points", w and w.yards > 82 * CELL and w.yards < 90 * CELL and #w.points <= 5, w and (w.yards / CELL .. " " .. #w.points))
check("a little each frame", steps >= 3, steps)
w = way(39, 5, 52, 5)
check("over water: you swim", w and #w.points == 2)
plain.b = tile(function(row, col, v) if row >= 40 and row < 50 and col > 30 then v = v - 8 end return v end)
root.pathMap[6] = { [0] = "b" }
do
	local x1, y1 = at(39, 28); local x2, y2 = at(50, 28)
	w = go(6, x1, y1, x2, y2)
	check("a dry way right beside the water: taken", w and #w.points > 2 and w.yards < 16 * CELL, w and w.yards / CELL)
end
-- a bridge: row 30 has floor 1 (the road below, north to south) and floor 2 (the bridge, west to east) at column 30
do
	local function s16(n) return string.char(n % 256, math.floor(n / 256)) end
	plain.c = tile(function(row, col, v)
		if row == 30 and col == 30 then return 2 + 32 + 64, string.char(0) .. s16(2 ^ 4) .. s16(1) end -- floor 2 east, floor 1 south
		if row == 30 and col == 29 then return 1 + 64, string.char(0) .. s16(2) .. s16(0) end -- to the bridge only
		if row == 30 then return v % 32 end      -- (the bridge's row: only west and east)
		if row == 29 and col ~= 30 then return v - 32 end
		return v
	end)
	root.pathMap[7] = { [0] = "c" }
	local x1, y1 = at(28, 30); local x2, y2 = at(33, 30)
	w = go(7, x1, y1, x2, y2)
	check("under the bridge: straight through", w and w.yards < 5.1 * CELL, w and w.yards / CELL)
	x1, y1 = at(30, 27); x2, y2 = at(30, 34)
	w = go(7, x1, y1, x2, y2)
	check("over the bridge: straight across", w and w.yards < 7.1 * CELL, w and w.yards / CELL)
	x1, y1 = at(30, 27); x2, y2 = at(33, 30)
	check("not from the bridge down to the road", go(7, x1, y1, x2, y2) == nil)
end
-- ways down: a cliff along row 19 (closed to the west and east), one jump from (19, 10) to (21, 11)
local cliff = tile(function(row, col, v) return row == 19 and v % 32 or v end)
plain.e = cliff .. string.char(19, 10, 0, 2 + 7 + (1 + 7) * 16)
root.pathMap[9] = { [0] = "e" }
do
	local x1, y1 = at(10, 10); local x2, y2 = at(30, 10)
	w = go(9, x1, y1, x2, y2)
	check("a cliff: down the jump", w and w.drops == 1 and w.yards < 22 * CELL and #w.points >= 4, w and w.yards / CELL)
	check("never up a jump", go(9, x2, y2, x1, y1) == nil)
	hard = true
	check("a Hardcore character does not jump", go(9, x1, y1, x2, y2) == nil and not api.pathDrops())
	hard = false
	local h = api.hardcore
	api.hardcore = nil
	check("cannot tell if Hardcore: no jumps", not api.pathDrops() and go(9, x1, y1, x2, y2) == nil)
	api.hardcore = h
	-- from a cut off place down to the main land
	plain.f = tile(function(row, col, v) if row <= 19 then v = (row == 19 and v % 32 or v) + 128 end return v end) .. string.char(19, 10, 0, 2 + 7 + (1 + 7) * 16)
	root.pathMap[10] = { [0] = "f" }
	w = go(10, x1, y1, x2, y2)
	check("down from a cut off place", w and w.drops == 1)
	check("not up to it", go(10, x2, y2, x1, y1) == nil and steps == 1)
end
-- cut off: known at once
plain.d = tile(function(row, col, v) if row <= 19 then v = (row == 19 and v % 32 or v) + 128 end return v end)
root.pathMap[8] = { [0] = "d" }
do
	local x1, y1 = at(30, 30); local x2, y2 = at(5, 30)
	local a, why = go(8, x1, y1, x2, y2)
	check("a place cut off from the main land: no way, at once", a == nil and why == "no way on foot" and steps == 1, why)
	check("no map: not asked", select(2, go(99, 0, 0, 1, 1)) == "no map")
	check("nothing near: no ground", select(2, go(8, 0, 0, x1, y1)) == "no ground at the start")
end

-- towns of the other side: a town of 2 x 2 squares (8 x 8 cells) at rows 8-15, columns 24-31 of the open ground
do
	plain.g = tile(function(row, col) return 1 + (col < 63 and 16 or 0) + (row < 63 and 32 or 0) end)
	root.pathMap[11] = { [0] = "g" }
	root.pathFoes[11] = { { (2 * 1024 + 6) * 16 + 1, (3 * 1024 + 6) * 16 + 1 }, {} }
	local x1, y1 = at(12, 10); local x2, y2 = at(12, 50)
	local function through(w)
		for i = 2, #w.points do
			for k = 0, 200 do
				local a, b = w.points[i - 1], w.points[i]
				local row, col = (TOP - a[1] - (b[1] - a[1]) * k / 200) / CELL, (TOP - a[2] - (b[2] - a[2]) * k / 200) / CELL
				if row > 8.01 and row < 15.99 and col > 24.01 and col < 31.99 then return true end
			end
		end
		return false
	end
	w = go(11, x1, y1, x2, y2)
	check("no side: straight through the town", w and #w.points == 2)
	faction = "Horde"
	w = go(11, x1, y1, x2, y2)
	check("its own side: straight through", w and #w.points == 2 and api.pathRules(11) == "jf")
	faction = "Alliance"
	w = go(11, x1, y1, x2, y2)
	check("the other side: round the town, few points", w and not through(w) and w.yards < 43 * CELL and #w.points <= 5, w and #w.points)
	local x3, y3 = at(12, 28)
	w = go(11, x1, y1, x3, y3)
	check("a place in that town: still a way, straight", w and #w.points <= 3 and w.yards < 18.5 * CELL, w and #w.points)
	root.tracker.db = { pathFoes = false }
	w = go(11, x1, y1, x2, y2)
	check("switched off: straight through", w and #w.points == 2 and api.pathRules(11) == "j")
	root.tracker.db = nil
	faction = nil
end

-- the real world
local function trip(name, map, x1, y1, x2, y2, least, most)
	local r, why = go(map, x1, y1, x2, y2)
	local s = straight(x1, y1, x2, y2)
	check(("%s: %d yards (straight %d)"):format(name, math.floor(r and r.yards or -1), math.floor(s)), r and r.yards >= least and r.yards <= most, why)
end
trip("Goldshire to Northshire", 0, -9460, 60, -8914, -135, 600, 900)
trip("Crossroads to Ratchet", 1, -440, -2590, -1000, -3650, 1150, 1500)
trip("Durotar to Orgrimmar's bank", 1, 1300, -4400, 1630, -4430, 330, 700)
trip("up the lift to Thunder Bluff", 1, -1400, 100, -1200, 100, 200, 900)
trip("across Kalimdor: a far one", 1, 4554.2, -3387.5, 4179.2, -5354.2, 14000, 15500)
faction = "Horde"
trip("a Horde character past Astranaar", 1, 2300, -1500, 3100, 700, 2300, 4500)
faction = nil
trip("down the Great Lift", 1, -4600, -1800, -4750, -1900, 100, 900)
print(pass and "ALL OK" or "SOME FAILED")
if not pass then os.exit(1) end
