-- ForeverTrackerPlus: our own path finder (3.3.7, user: "Build paths in"). It finds the way on foot between two places of a continent, round mountains, walls and cliffs.
-- The map (Tracker/PathMap<map>.lua, made from the game's own land and buildings): cells of 8.33 yards, 64 x 64 a tile.
--   One byte a cell: how many separate floors it has (0-4: a bridge over a road, a cave under a hill) + 8 water + 16 joined
--   to the cell in the east + 32 to the one in the south (floor 1 to floor 1) + 64 more bytes follow + 128 floor 1 is cut
--   off from the main land. After the 4096 cells, 5 bytes for each cell with 64, in order: water (bits 0-3) and cut off
--   (bits 4-7) by floor, then east and south as 16 bits each: bit (i - 1) * 4 + (j - 1) joins floor i to floor j there.
--   Last, 4 bytes for each way down a cliff (a slide or a jump, one way only): row, column, (i - 1) * 4 + (j - 1), then
--   rows + 7 and (columns + 7) * 16 to where you land. No fall is over 14 yards (from about 14.5 it hurts), 30 into deep water.
-- The search is A* over the cells, a little each frame (less in combat); then the line is pulled straight where the
-- ground lets it. A Hardcore character never slides or jumps down a cliff (api.pathDrops): it
-- gets the way round. Swimming counts 1.5 times as far (4.72 yards a second against 7).
-- 3.3.8 (user: "go around towns of the other faction"): the ground of the other side's towns and camps
-- (Tracker/PathFoes.lua) counts FOE times as far, so the way goes round it unless that is much longer, or it is where
-- you go. Switch: db.pathFoes (on): Quest list > Distance > "Go round towns of the other faction".
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local _, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api
local floor, sqrt, byte, abs, min, max = math.floor, math.sqrt, string.byte, math.abs, math.min, math.max

local TOP, CELL, SIDE = 17066.6666, 533.33333 / 64, 4096 -- the map's north west corner, a cell in yards, cells across
local SWIM = 1.5
local BUDGET, FIGHT_BUDGET = 2, 0.7 -- milliseconds a frame
local MOST = 400000   -- cells looked at before it gives up (3.3.8: was 80000, too few for some ways across Kalimdor)
local LEAN, FAR_LEAN = 1.03, 1.15 -- the search leans a little to the goal, more when that is FAR yards off: much less work,
local FAR = 1000      -- and the way is at most that much longer (0.2 % over 119 trips)
local FOE = 3         -- a yard in a town of the other side counts as this many
local REACH = 4       -- no floor at the place itself: the nearest one within this many cells
local QUEUE = 12
-- lifts, both ways: { map, x, y, x, y } (world yards): the Undercity, the Great Lift, Thunder Bluff
local LIFTS = {
	{ 0, 1544, 241, 1552, 241 }, { 0, 1595, 189, 1595, 197 }, { 0, 1596, 284, 1596, 292 },
	{ 1, -4661, -1828, -4667, -1824 }, { 1, -4667, -1851, -4670, -1846 },
	{ 1, -1030, -31, -1032, -27 }, { 1, -1036, -53, -1042, -48 }, { 1, -1283, 193, -1285, 186 }, { 1, -1308, 181, -1312, 183 },
}
local LIFT_COST = 70 -- yards: the wait
local DROP_COST = 25 -- yards: a way down must save at least this much

local function maps() return root.pathMap end
-- may the way slide and jump down cliffs? Not for a Hardcore character, and not when we cannot tell
function api.pathDrops() return api.hardcore ~= nil and not api.hardcore() end
-- the other side's ground on a continent: { [row] = { [column] = true } } in squares of 33.33 yards, or nil
local SIDES = { Alliance = 1, Horde = 2 }
local foes, foesFor = {}, nil
local function foesOf(map)
	if ns.db and ns.db.pathFoes == false then return nil end
	local ok, faction = pcall(UnitFactionGroup or function() end, "player")
	local side = ok and SIDES[faction]
	local runs = side and root.pathFoes and root.pathFoes[map] and root.pathFoes[map][side]
	if not runs then return nil end
	if foesFor ~= side then foes, foesFor = {}, side end
	local out = foes[map]
	if not out then
		out = {}
		for _, run in ipairs(runs) do -- (row * 1024 + first column) * 16 + how many more
			local more = run % 16
			local place = (run - more) / 16
			local col = place % 1024
			local row = (place - col) / 1024
			local l = out[row]
			if not l then l = {}; out[row] = l end
			for c = col, col + more do l[c] = true end
		end
		foes[map] = out
	end
	return out
end
-- what the ways depend on (a kept way is only good for the same text): cliffs, the other side's towns
function api.pathRules(map) return (api.pathDrops() and "j" or "") .. (foesOf(map) and "f" or "") end
function api.pathReady(map) local m = maps(); return m ~= nil and m[map] ~= nil end

---------------------------------------------------------------------------------------------------------------------
-- The map
---------------------------------------------------------------------------------------------------------------------
local open = {}   -- [map] = { [tile] = { s = the bytes, more = { [cell] = where its 5 bytes start } } or false }
local lastUse = 0
local function unzip(text)
	local u = C_EncodingUtil
	local how = Enum and Enum.CompressionMethod and Enum.CompressionMethod.Zlib
	if not (u and u.DecompressString and how) then return nil end
	local ok, s = pcall(u.DecompressString, text, how)
	return ok and type(s) == "string" and #s >= 4096 and s or nil
end
local function tileOf(map, key)
	local o = open[map]
	if not o then o = {}; open[map] = o end
	local t = o[key]
	if t == nil then
		local text = maps()[map][key]
		local s = text and unzip(text)
		t = false
		if s then
			t = { s = s, more = {}, down = {} }
			local at = 4097
			for i = 1, 4096 do
				if byte(s, i) % 128 >= 64 then t.more[i] = at; at = at + 5 end
			end
			for k = at, #s - 3, 4 do
				local row, col, ij, to = byte(s, k, k + 3)
				local node = (row * 64 + col) * 4 + floor(ij / 4)
				local l = t.down[node]
				if not l then l = {}; t.down[node] = l end
				l[#l + 1] = to % 16 - 7
				l[#l + 1] = floor(to / 16) - 7
				l[#l + 1] = ij % 4 + 1
			end
		end
		o[key] = t
	end
	return t
end

-- a search's own view of the map: value(row, col) and the longer links
local function viewOf(map)
	local v = {}
	local keys = {}
	local function tile(row, col)
		local key = floor(row / 64) * 64 + floor(col / 64)
		local t = keys[key]
		if t == nil then t = tileOf(map, key); keys[key] = t end
		return t, (row % 64) * 64 + col % 64 + 1
	end
	function v.at(row, col)
		if row < 0 or col < 0 or row >= SIDE or col >= SIDE then return 0 end
		local t, i = tile(row, col)
		return t and byte(t.s, i) or 0
	end
	-- the 5 bytes of a cell: water and cut off by floor, east, south
	function v.more(row, col)
		local t, i = tile(row, col)
		local w, e1, e2, s1, s2 = byte(t.s, t.more[i], t.more[i] + 4)
		return w, e1 + e2 * 256, s1 + s2 * 256
	end
	-- the ways down from a floor: { rows, columns, floor there, ... } or nil
	function v.down(row, col, p)
		local t, i = tile(row, col)
		return t and t.down[(i - 1) * 4 + p - 1]
	end
	return v
end
local function bit(mask, k) return floor(mask / 2 ^ k) % 2 == 1 end

local function joins(view, row, col, south, i, j) -- floor i of the cell to floor j of the next one east (or south)
	local a = view.at(row, col)
	if a % 128 < 64 then
		return i == 1 and j == 1 and floor(a / (south and 32 or 16)) % 2 == 1
	end
	local _, e, s = view.more(row, col)
	return bit(south and s or e, (i - 1) * 4 + j - 1)
end
-- from floor p of a cell one step (dr, dc: one of them 0) -> joined to floor q there?
local function linked(view, row, col, p, dr, dc, q)
	if dr == 1 then return joins(view, row, col, true, p, q)
	elseif dr == -1 then return joins(view, row - 1, col, true, q, p)
	elseif dc == 1 then return joins(view, row, col, false, p, q) end
	return joins(view, row, col - 1, false, q, p)
end
local function isWet(view, row, col, p)
	local a = view.at(row, col)
	if a % 128 < 64 then return p == 1 and floor(a / 8) % 2 == 1 end
	return bit((view.more(row, col)), p - 1)
end
local function isCutOff(view, row, col, p)
	local a = view.at(row, col)
	if p == 1 or a % 128 < 64 then return a >= 128 end
	return bit((view.more(row, col)), p + 3)
end

local function cellOf(x, y) return floor((TOP - x) / CELL), floor((TOP - y) / CELL) end
local function middle(row, col) return TOP - (row + 0.5) * CELL, TOP - (col + 0.5) * CELL end

-- the floors at a place, or at the nearest cell that has some: { { row, col, floor, extra cost } }
local function floorsAt(view, x, y)
	local row, col = cellOf(x, y)
	local best, br, bc
	for r = 0, REACH do
		for dr = -r, r do
			for dc = -r, r do
				if max(abs(dr), abs(dc)) == r and view.at(row + dr, col + dc) % 8 > 0 then
					local mx, my = middle(row + dr, col + dc)
					local d = sqrt((mx - x) ^ 2 + (my - y) ^ 2)
					if not best or d < best then best, br, bc = d, row + dr, col + dc end
				end
			end
		end
		if best then break end
	end
	local out = {}
	if best then
		-- (the height is not known: the widest floor first, the others count as a little further)
		for p = 1, view.at(br, bc) % 8 do out[p] = { br, bc, p, (p - 1) * 15 } end
	end
	return out
end

---------------------------------------------------------------------------------------------------------------------
-- The search
---------------------------------------------------------------------------------------------------------------------
local ROOT2 = sqrt(2)
local function search(map, x1, y1, x2, y2, drops, foe, breathe)
	local view = viewOf(map)
	local at = view.at
	local from, to = floorsAt(view, x1, y1), floorsAt(view, x2, y2)
	if #from == 0 then return nil, "no ground at the start" end
	if #to == 0 then return nil, "no ground at the goal" end
	-- both on the main land, or both cut off (then maybe on the same piece), or a jump down from a cut off place
	local same = false
	for _, a in ipairs(from) do
		for _, b in ipairs(to) do
			local high = isCutOff(view, a[1], a[2], a[3])
			if high == isCutOff(view, b[1], b[2], b[3]) or high and drops then same = true end
		end
	end
	if not same then return nil, "no way on foot" end

	local gr, gc = to[1][1], to[1][2]
	local lean = (x1 - x2) ^ 2 + (y1 - y2) ^ 2 > FAR * FAR and FAR_LEAN or LEAN
	local lifts = {}
	for _, l in ipairs(LIFTS) do
		if l[1] == map then
			for k = 0, 1 do
				local a = floorsAt(view, l[2 + 2 * k], l[3 + 2 * k])
				local b = floorsAt(view, l[4 - 2 * k], l[5 - 2 * k])
				for _, p in ipairs(a) do
					lifts[(p[1] * SIDE + p[2]) * 4 + p[3] - 1] = b
				end
				breathe() -- (it may have opened a tile)
			end
		end
	end
	local function guess(row, col)
		local dr, dc = abs(row - gr), abs(col - gc)
		return (dr > dc and dr + (ROOT2 - 1) * dc or dc + (ROOT2 - 1) * dr) * lean
	end
	local function hostile(row, col)
		local l = foe and foe[floor(row / 4)]
		return l and l[floor(col / 4)] or false
	end
	-- by row of the map, so that no table gets big (a big one grows in one long step: a stutter). cost: -1 - g when done
	local cost, back = {}, {}
	local keys, nodes, n = {}, {}, 0 -- the heap
	local function push(node, key)
		n = n + 1
		local i = n
		while i > 1 do
			local up = (i - i % 2) / 2
			if keys[up] <= key then break end
			keys[i], nodes[i] = keys[up], nodes[up]
			i = up
		end
		keys[i], nodes[i] = key, node
	end
	local function pull()
		local node = nodes[1]
		local key, last = keys[n], nodes[n]
		keys[n], nodes[n] = nil, nil
		n = n - 1
		if n > 0 then
			local i = 1
			while true do
				local c = 2 * i
				if c > n then break end
				if c < n and keys[c + 1] < keys[c] then c = c + 1 end
				if keys[c] >= key then break end
				keys[i], nodes[i] = keys[c], nodes[c]
				i = c
			end
			keys[i], nodes[i] = key, last
		end
		return node
	end
	local function reach(row, col, p, g, parent)
		if foe and hostile(row, col) then g = g + FOE - 1 end
		local costs, k = cost[row], col * 4 + p - 1
		if not costs then costs = {}; cost[row], back[row] = costs, {} end
		local old = costs[k]
		if not old or g < old - 1e-9 then -- (done: below 0)
			costs[k], back[row][k] = g, parent
			push(row * SIDE * 4 + k, g + guess(row, col))
		end
	end
	for _, a in ipairs(from) do reach(a[1], a[2], a[3], a[4] / CELL, nil) end
	local goals = {}
	for _, b in ipairs(to) do goals[(b[1] * SIDE + b[2]) * 4 + b[3] - 1] = b[4] / CELL end

	local looked, found = 0, nil
	while n > 0 do
		local node = pull()
		local k = node % (SIDE * 4)
		local row = (node - k) / (SIDE * 4)
		local g = cost[row][k]
		if g >= 0 then
			cost[row][k] = -1 - g
			if goals[node] then found = node break end
			looked = looked + 1
			if looked > MOST then return nil, "too far" end
			if looked % 40 == 0 then breathe() end
			local p = k % 4 + 1
			local col = (k - p + 1) / 4
			local c = at(row, col)
			local wet = c % 128 < 64 and c % 16 >= 8
			local pace = wet and SWIM or 1
			local north, west, east, south = at(row - 1, col), at(row, col - 1), at(row, col + 1), at(row + 1, col)
			if c % 128 < 64 and north % 128 < 64 and west % 128 < 64 and east % 128 < 64 and south % 128 < 64 then
				-- one floor here and around (nearly always): the bits say it all
				local toE, toS, toW, toN = c % 32 >= 16, c % 64 >= 32, west % 32 >= 16, north % 64 >= 32
				if toE then reach(row, col + 1, 1, g + (pace + (east % 16 >= 8 and SWIM or 1)) / 2, node) end
				if toS then reach(row + 1, col, 1, g + (pace + (south % 16 >= 8 and SWIM or 1)) / 2, node) end
				if toW then reach(row, col - 1, 1, g + (pace + (west % 16 >= 8 and SWIM or 1)) / 2, node) end
				if toN then reach(row - 1, col, 1, g + (pace + (north % 16 >= 8 and SWIM or 1)) / 2, node) end
				-- across a corner: only when both ways round it are open
				if toE and toS and east % 64 >= 32 and south % 32 >= 16 then reach(row + 1, col + 1, 1, g + ROOT2 * pace, node) end
				if toN and toE and north % 32 >= 16 and at(row - 1, col + 1) % 64 >= 32 then reach(row - 1, col + 1, 1, g + ROOT2 * pace, node) end
				if toS and toW and west % 64 >= 32 and at(row + 1, col - 1) % 32 >= 16 then reach(row + 1, col - 1, 1, g + ROOT2 * pace, node) end
				if toN and toW then
					if at(row - 1, col - 1) % 64 >= 48 then reach(row - 1, col - 1, 1, g + ROOT2 * pace, node) end
				end
			else
				if c % 128 >= 64 then pace = isWet(view, row, col, p) and SWIM or 1 end
				for d = 1, 4 do
					local dr, dc = d == 1 and 1 or d == 2 and -1 or 0, d == 3 and 1 or d == 4 and -1 or 0
					local there = d == 1 and south or d == 2 and north or d == 3 and east or west
					for q = 1, there % 8 do
						if linked(view, row, col, p, dr, dc, q) then
							reach(row + dr, col + dc, q, g + (pace + (isWet(view, row + dr, col + dc, q) and SWIM or 1)) / 2, node)
						end
					end
				end
			end
			local down = drops and view.down(row, col, p)
			if down then
				for k = 1, #down, 3 do
					local dr, dc = down[k], down[k + 1]
					reach(row + dr, col + dc, down[k + 2], g + sqrt(dr * dr + dc * dc) + DROP_COST / CELL, node)
				end
			end
			local lift = lifts[node]
			if lift then
				for _, b in ipairs(lift) do reach(b[1], b[2], b[3], g + LIFT_COST / CELL, node) end
			end
		end
	end
	if not found then return nil, "no way on foot" end

	-- the cells of the way, first to last
	local way = {}
	while found do
		way[#way + 1] = found
		local k = found % (SIDE * 4)
		found = back[(found - k) / (SIDE * 4)][k]
	end
	for i = 1, floor(#way / 2) do way[i], way[#way + 1 - i] = way[#way + 1 - i], way[i] end
	local rows, cols, floors, wets, bad = {}, {}, {}, { [0] = 0 }, { [0] = 0 }
	local jumps = 0
	for i, node in ipairs(way) do
		local p = node % 4 + 1
		local place = (node - p + 1) / 4
		cols[i] = place % SIDE
		rows[i] = (place - cols[i]) / SIDE
		floors[i] = p
		local down = i > 1 and drops and view.down(rows[i - 1], cols[i - 1], floors[i - 1])
		for k = 1, down and #down or 0, 3 do
			if rows[i - 1] + down[k] == rows[i] and cols[i - 1] + down[k + 1] == cols[i] and down[k + 2] == p then jumps = jumps + 1 break end
		end
		wets[i] = wets[i - 1] + (isWet(view, rows[i], cols[i], p) and 1 or 0)
		bad[i] = bad[i - 1] + (hostile(rows[i], cols[i]) and 1 or 0)
	end
	-- one step of the straight line; -> the floor there, or nil
	local function stepTo(row, col, p, dr, dc)
		for q = 1, at(row + dr, col + dc) % 8 do
			if linked(view, row, col, p, dr, dc, q) then return q end
		end
	end
	-- can you go straight from cell i to cell j of the way? (not through more water or hostile ground than the way itself)
	local function clear(i, j)
		local row, col, p = rows[i], cols[i], floors[i]
		local dr, dc = rows[j] - row, cols[j] - col
		local sr, sc = dr > 0 and 1 or -1, dc > 0 and 1 or -1
		dr, dc = abs(dr), abs(dc)
		local water, most = 0, wets[j] - wets[i]
		local danger, limit = 0, (bad[j] - bad[i]) * 2 -- (the way steps across corners, this line does not)
		local a, b = 0, 0 -- steps made
		while a < dr or b < dc do
			-- the next border: rows at (2a + 1) / 2dr of the line, columns at (2b + 1) / 2dc
			local side = (2 * a + 1) * dc - (2 * b + 1) * dr
			local q
			if a < dr and (side < 0 or b >= dc) then
				q = stepTo(row, col, p, sr, 0)
				if not q then return false end
				row, p, a = row + sr, q, a + 1
			elseif b < dc and (side > 0 or a >= dr) then
				q = stepTo(row, col, p, 0, sc)
				if not q then return false end
				col, p, b = col + sc, q, b + 1
			else -- right through a corner: both ways round it
				local r = stepTo(row, col, p, sr, 0)
				q = r and stepTo(row + sr, col, r, 0, sc)
				local s = stepTo(row, col, p, 0, sc)
				local q2 = s and stepTo(row, col + sc, s, sr, 0)
				if not q or q ~= q2 then return false end
				row, col, p, a, b = row + sr, col + sc, q, a + 1, b + 1
			end
			if isWet(view, row, col, p) then
				water = water + 1
				if water > most then return false end
			end
			if foe and hostile(row, col) then
				danger = danger + 1
				if danger > limit then return false end
			end
		end
		return p == floors[j]
	end
	local points = { { x1, y1 } }
	local i, last = 1, #way
	while i < last do
		local far, miss = i + 1, 0
		local j = i + 2
		while j <= last and miss < 6 do
			if clear(i, j) then far, miss = j, 0 else miss = miss + 1 end
			j = j + (j - i > 40 and 4 or 1)
			breathe()
		end
		if j > last and far < last and clear(i, last) then far = last end
		i = far
		if i < last then points[#points + 1] = { middle(rows[i], cols[i]) } end
	end
	points[#points + 1] = { x2, y2 }
	local yards = 0
	for k = 2, #points do
		yards = yards + sqrt((points[k][1] - points[k - 1][1]) ^ 2 + (points[k][2] - points[k - 1][2]) ^ 2)
	end
	return { points = points, yards = yards, looked = looked, drops = jumps }
end

---------------------------------------------------------------------------------------------------------------------
-- The questions, one after the other, a little each frame
---------------------------------------------------------------------------------------------------------------------
local jobs, job, worker = {}, nil, nil
local started, budget = 0, BUDGET
local function ms() return debugprofilestop and debugprofilestop() or 0 end
local function breathe() if ms() - started > budget then coroutine.yield() end end
local function step()
	if not job then
		job = table.remove(jobs, 1)
		if not job then
			-- (a minute without a question: the opened tiles go)
			if GetTime() - lastUse > 60 then open = {}; if worker then worker:Hide() end end
			return
		end
		job.co = coroutine.create(search)
	end
	budget = InCombatLockdown ~= nil and InCombatLockdown() and FIGHT_BUDGET or BUDGET
	started, lastUse = ms(), GetTime()
	local j = job
	local ok, walk, why = coroutine.resume(j.co, j[1], j[2], j[3], j[4], j[5], j[6], j[7] or nil, breathe)
	if ok and coroutine.status(j.co) ~= "dead" then return end
	job = nil
	if not ok then
		if geterrorhandler then geterrorhandler()(walk) end
		walk, why = nil, "error"
	end
	j.done(walk, why)
end
api.pathStep = step -- (tests)
function api.pathBusy() return job ~= nil or #jobs > 0 end

-- The way on foot on a continent, world yards. done(walk, why): walk = { points = { { x, y }, ... } from place to place,
-- yards, drops = how many cliffs it goes down (then it is not the way back) }, or nil. -> true when it is on its way, else false and why not
function api.pathFind(map, x1, y1, x2, y2, done)
	if not api.pathReady(map) then return false, "no map" end
	if #jobs >= QUEUE then return false, "queue full" end
	jobs[#jobs + 1] = { map, x1, y1, x2, y2, api.pathDrops(), foesOf(map) or false, done = done }
	lastUse = GetTime()
	if not worker then
		worker = CreateFrame("Frame")
		worker:SetScript("OnUpdate", ftpTimed("Tracker/PathFind", step))
	end
	worker:Show()
	return true
end
