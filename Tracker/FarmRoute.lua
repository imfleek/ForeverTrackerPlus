-- ForeverTrackerPlus: a farming route on the world map (3.2.10, user: "Add an option to add routing between nodes for
-- farming. It should be the most efficient route."): a gold loop through the spots of everything the database shows on
-- a map (units, objects and item sources; not vendors or quest givers). Database.lua draws it with its pins.
--
-- The loop: spots within 20 yards are one stop (you see both from there). The nearest stop after the nearest stop gives
-- a first loop; then it is made shorter until nothing helps (2-opt: turn a part round; Or-opt: move up to 3 stops), and
-- then small random changes are tried, each kept only when the loop gets shorter. Distances are yards in the world.
-- With Shortest Path (the Forever addon) loaded, its public API measures the real walk between near stops (round
-- mountains and water), the loop is made again with those, and each line follows the walk. Without it: straight lines.
-- All of it runs a little each frame, in combat too (user: "Are you sure you can't show map pins and routing in
-- combat?"), with half the time there. Shortest Path itself rests in combat: its walks are asked for after it.
-- Switch: db.farmRoute (off by default): Basics > Main, the Route
-- button in the database window, or Alt-click a pin.
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local _, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api

local JOIN, MAX_STOPS = 20, 200
local NEAR = 10         -- the near stops looked at for each stop
local BUDGET, FIGHT_BUDGET = 2, 1 -- milliseconds a frame, and in combat
local MAX_WALKS = 80    -- at most this many stops are measured with Shortest Path
local OWNER = "ForeverTrackerPlus"
local FARM = { unit = true, object = true }

---------------------------------------------------------------------------------------------------------------------
-- The shortest loop
---------------------------------------------------------------------------------------------------------------------
-- D: distances, D[(a - 1) * n + b]. breathe() is called often (it may wait for the next frame). Returns the loop (a
-- list of stops) and its length.
local function shortestLoop(n, D, breathe, rounds)
	breathe = breathe or function() end
	local function d(a, b) return D[(a - 1) * n + b] end
	local tour = {}
	if n <= 3 then
		for i = 1, n do tour[i] = i end
		local len = 0
		for i = 1, n do len = len + d(tour[i], tour[i % n + 1]) end
		return tour, n > 1 and len or 0
	end
	-- each stop's near stops, nearest first
	local near = {}
	for a = 1, n do
		local l = {}
		for b = 1, n do if b ~= a then l[#l + 1] = b end end
		table.sort(l, function(x, y)
			local dx, dy = d(a, x), d(a, y)
			if dx ~= dy then return dx < dy end
			return x < y
		end)
		for i = #l, NEAR + 1, -1 do l[i] = nil end
		near[a] = l
		breathe()
	end
	local used = { [1] = true }
	tour[1] = 1
	for i = 2, n do
		local best, bd = nil, math.huge
		for b = 1, n do
			local v = not used[b] and d(tour[i - 1], b)
			if v and v < bd then best, bd = b, v end
		end
		tour[i], used[best] = best, true
	end
	breathe()
	local pos = {}
	for i = 1, n do pos[tour[i]] = i end
	local function at(i) return tour[(i - 1) % n + 1] end
	-- turns round the part from place i to place j (going forward)
	local function turn(i, j)
		local count = math.floor(((j - i) % n + 1) / 2)
		for _ = 1, count do
			local a, b = (i - 1) % n + 1, (j - 1) % n + 1
			tour[a], tour[b] = tour[b], tour[a]
			pos[tour[a]], pos[tour[b]] = a, b
			i, j = i + 1, j - 1
		end
	end
	local EPS = 1e-7
	local function twoOpt(a)
		local pa = pos[a]
		local sa, ra = at(pa + 1), at(pa - 1)
		local das, dar = d(a, sa), d(a, ra)
		for _, c in ipairs(near[a]) do
			local dac = d(a, c)
			if dac >= das and dac >= dar then break end
			local pc = pos[c]
			local sc, rc = at(pc + 1), at(pc - 1)
			if dac < das and c ~= sa and dac + d(sa, sc) < das + d(c, sc) - EPS then
				turn(pa + 1, pc)
				return sa, c, sc
			end
			if dac < dar and c ~= ra and dac + d(ra, rc) < dar + d(c, rc) - EPS then
				turn(pa, pc - 1)
				return ra, c, rc
			end
		end
	end
	-- a part of 1 to 3 stops that starts or ends at a, moved between a near stop c and its neighbour e
	local function orOpt(a)
		for len = 1, math.min(3, n - 3) do
			for side = 1, 2 do
				local first = side == 1 and pos[a] or pos[a] - len + 1
				local s1, s2 = at(first), at(first + len - 1)
				local p, q = at(first - 1), at(first + len)
				local gain = d(p, s1) + d(s2, q) - d(p, q)
				if gain > EPS then
					local other = a == s1 and s2 or s1
					for _, c in ipairs(near[a]) do
						local dac = d(a, c)
						if dac >= gain then break end
						if (pos[c] - first) % n >= len then -- (not in the part itself)
							for way = 1, 2 do
								local e = at(pos[c] + (way == 1 and 1 or -1))
								if (pos[e] - first) % n >= len and dac + d(other, e) - d(c, e) < gain - EPS then
									local part, rest = {}, {}
									for i = 0, len - 1 do part[i + 1] = at(first + i) end
									for i = 0, n - len - 1 do rest[i + 1] = at(first + len + i) end
									-- the part goes in after x; a must touch c
									local x = way == 1 and c or e
									local flip = (x == c) ~= (part[1] == a)
									local k = 0
									for i = 1, #rest do
										k = k + 1; tour[k] = rest[i]
										if rest[i] == x then
											for m = 1, len do k = k + 1; tour[k] = part[flip and len - m + 1 or m] end
										end
									end
									for i = 1, n do pos[tour[i]] = i end
									return p, q, c, e, a, other
								end
							end
						end
					end
				end
			end
		end
	end
	local function improve(todo)
		local waiting = {}
		for _, a in ipairs(todo) do waiting[a] = true end
		while #todo > 0 do
			local a = table.remove(todo)
			waiting[a] = nil
			local moved = { twoOpt(a) }
			if #moved == 0 then moved = { orOpt(a) } end
			if #moved > 0 then
				moved[#moved + 1] = a
				for _, b in ipairs(moved) do
					if not waiting[b] then waiting[b] = true; todo[#todo + 1] = b end
				end
			end
			breathe()
		end
	end
	local function length()
		local len = 0
		for i = 1, n do len = len + d(tour[i], at(i + 1)) end
		return len
	end
	local all = {}
	for i = 1, n do all[i] = tour[i] end
	improve(all)
	local best = length()
	if n >= 5 then
		-- two parts beside each other change places and the loop is made shorter again there; kept when it is shorter
		local seed = 7
		local function rnd(k) seed = (seed * 16807) % 2147483647; return seed % k + 1 end
		local keep = {}
		local most = math.max(1, math.min(12, math.floor((n - 2) / 2)))
		for _ = 1, rounds or math.min(60 * n, 3000) do
			for i = 1, n do keep[i] = tour[i] end
			local from, l1, l2 = rnd(n), rnd(most), rnd(most)
			local part = {}
			for i = 0, l2 - 1 do part[#part + 1] = at(from + l1 + i) end
			for i = 0, l1 - 1 do part[#part + 1] = at(from + i) end
			local ends = { at(from - 1), at(from + l1 + l2), part[1], part[l2], part[l2 + 1], part[#part] }
			for i = 1, #part do
				local k = (from + i - 2) % n + 1
				tour[k] = part[i]
				pos[part[i]] = k
			end
			improve(ends)
			local len = length()
			if len < best - EPS then best = len
			elseif len > best + EPS then
				for i = 1, n do tour[i] = keep[i]; pos[keep[i]] = i end
			end
			breathe()
		end
	end
	return tour, best
end
api.farmRouteLoop = shortestLoop -- (tests)

---------------------------------------------------------------------------------------------------------------------
-- The stops of a map
---------------------------------------------------------------------------------------------------------------------
local function on() return ns.db ~= nil and ns.db.farmRoute == true end
api.farmRouteOn = on
-- 3.2.10 (user: "Control-click a pin to remove that specific node from the route"): db.farmSkip[key] = true
local function nodeKey(p) return ("%d:%d:%d"):format(p[1], math.floor(p[2] * 10000 + 0.5), math.floor(p[3] * 10000 + 0.5)) end
local function skipped(p)
	local l = ns.db and ns.db.farmSkip
	return type(l) == "table" and FARM[p[4]] ~= nil and l[nodeKey(p)] == true
end
-- { x, y (on the map), wx, wy (yards) } for each stop of the map, and whether the yards are real
local function stopsOf(map, points)
	local raw, yards = {}, true
	for _, p in ipairs(points) do
		if p[1] == map and FARM[p[4]] and not skipped(p) then
			local c, wx, wy
			if api.minimapWorld then c, wx, wy = api.minimapWorld(p[1], p[2], p[3]) end
			if not c then yards = false end
			raw[#raw + 1] = { x = p[2], y = p[3], wx = wx, wy = wy }
		end
	end
	if not yards then for _, r in ipairs(raw) do r.wx, r.wy = r.x * 4500, r.y * 3000 end end -- (a map is 3 : 2)
	local join, out = JOIN, nil
	repeat
		out = {}
		for _, r in ipairs(raw) do
			local hit
			for _, s in ipairs(out) do
				if (s.wx - r.wx) ^ 2 + (s.wy - r.wy) ^ 2 < join * join then hit = s break end
			end
			if hit then
				local k = hit.n
				hit.x, hit.y = (hit.x * k + r.x) / (k + 1), (hit.y * k + r.y) / (k + 1)
				hit.wx, hit.wy = (hit.wx * k + r.wx) / (k + 1), (hit.wy * k + r.wy) / (k + 1)
				hit.n = k + 1
			else
				out[#out + 1] = { x = r.x, y = r.y, wx = r.wx, wy = r.wy, n = 1 }
			end
		end
		join = join * 1.5
	until #out <= MAX_STOPS
	return out, yards
end
api.farmRouteStops = stopsOf -- (tests)

---------------------------------------------------------------------------------------------------------------------
-- The routes, made in the background
---------------------------------------------------------------------------------------------------------------------
local routes = {} -- [map] = { map, sig, stops, yards, tour, len, legs = { [i] = { { map, x, y }, ... } }, walked }
-- the route to draw: while a changed one is made, the one before it
local function ready(r) return r and (r.tour and r or r.old) or nil end
-- Shortest Path's answers of this session: taking out one spot asks only for what is new
local walkCosts, walkLegs = {}, {} -- [from .. ">" .. to] = yards or false ; the straightened path or false
local worker
local jobs = {} -- routes to make
local current -- { co, route }
local started = 0
local function ms() return debugprofilestop and debugprofilestop() or 0 end
local function fighting() return InCombatLockdown ~= nil and InCombatLockdown() and true or false end
local budget = BUDGET
local function breathe()
	if ms() - started > budget then coroutine.yield() end
end
local function redraw() if api.dbDrawPins then api.dbDrawPins() end end

local function walkAPI()
	local sp = rawget(_G, "ShortestPathForever")
	local a = type(sp) == "table" and sp.API
	return type(a) == "table" and type(a.EstimateWalks) == "function" and type(a.WalkPath) == "function" and a or nil
end
-- one question to Shortest Path, waited for frame by frame. Its "not now" (loading, combat) is asked again for a while;
-- any other "no" ends it. -> ok, answer
local function askWalk(fn, from, to)
	for _ = 1, 20 do
		while fighting() do coroutine.yield() end
		local done, answer = false, nil
		local ok, cancel, why = pcall(fn, OWNER, from, to, function(a) done, answer = true, a end)
		if not ok then return false end
		if cancel or done then
			local t = GetTime()
			while not done do
				if fighting() then t = GetTime() end -- (it rests in combat: that time does not count)
				if GetTime() - t > 20 then
					if type(cancel) == "function" then pcall(cancel) end
					return false
				end
				coroutine.yield()
			end
			return true, answer
		end
		if why ~= "loading" and why ~= "combat" and why ~= "unavailable" then return false end
		local t = GetTime()
		while GetTime() - t < 3 do coroutine.yield() end
	end
	return false
end

-- (user, of a bent line over open ground: "Why isnt it a straight line from the bottom right map pin to the top left?")
-- Shortest Path walks on a grid, so its paths can bend where nothing is in the way. Each bend is tested: the straight
-- line between two points of the path, in hops of 40 yards. When each hop's walk is about as long as the hop (a grid
-- walk is up to 8% longer), the ground is clear and the bends between go. points: { map, x, y, wx, wy }
local HOP, MOST_HOPS, MOST_ASKS = 40, 24, 60
local GRID = 1.09
local function straighten(walk, points)
	local asks = 0
	local function clear(a, b)
		local long = math.sqrt((a[4] - b[4]) ^ 2 + (a[5] - b[5]) ^ 2)
		local hops = math.min(math.max(math.ceil(long / HOP), 1), MOST_HOPS)
		local hop = long / hops
		local from = { map = a[1], x = a[2], y = a[3] }
		for i = 1, hops do
			if asks >= MOST_ASKS then return false end
			asks = asks + 1
			local to = { map = a[1], x = a[2] + (b[2] - a[2]) * i / hops, y = a[3] + (b[3] - a[3]) * i / hops }
			local ok, costs = askWalk(walk.EstimateWalks, from, { to })
			local c = ok and type(costs) == "table" and costs[1]
			if type(c) ~= "number" or c > hop * GRID + 6 then return false end
			from = to
		end
		return true
	end
	local out, i = { points[1] }, 1
	while i < #points do
		local to = i + 1
		for j = #points, i + 2, -1 do
			if clear(points[i], points[j]) then to = j break end
		end
		out[#out + 1] = points[to]
		i = to
	end
	return out
end

local function make(r)
	local n, s = #r.stops, r.stops
	local D = {}
	for a = 1, n do
		for b = 1, n do D[(a - 1) * n + b] = math.sqrt((s[a].wx - s[b].wx) ^ 2 + (s[a].wy - s[b].wy) ^ 2) end
		breathe()
	end
	r.tour, r.len = shortestLoop(n, D, breathe)
	r.old = nil
	redraw()
	local walk = walkAPI()
	if not walk or not r.yards or n > MAX_WALKS then return end
	local function place(i) return { map = r.map, x = s[i].x, y = s[i].y } end
	local function pair(a, b) return ("%d:%.5f:%.5f>%.5f:%.5f"):format(r.map, s[a].x, s[a].y, s[b].x, s[b].y) end
	-- the real walks from each stop to its 8 nearest stops and its neighbours in the loop
	local M, got, beside = {}, 0, {}
	for i, a in ipairs(r.tour) do beside[a] = { r.tour[i % n + 1], r.tour[(i - 2) % n + 1] } end
	for a = 1, n do
		local l, want, has, list = {}, {}, {}, {}
		for b = 1, n do if b ~= a then l[#l + 1] = b end end
		table.sort(l, function(x, y) return D[(a - 1) * n + x] < D[(a - 1) * n + y] end)
		for i = 1, math.min(8, #l) do want[i] = l[i]; has[l[i]] = true end
		for _, b in ipairs(beside[a]) do if not has[b] then has[b] = true; want[#want + 1] = b end end
		local new = {}
		for _, b in ipairs(want) do
			if walkCosts[pair(a, b)] == nil then new[#new + 1] = b; list[#list + 1] = place(b) end
		end
		if #new > 0 then
			local ok, costs = askWalk(walk.EstimateWalks, place(a), list)
			if not ok then return end -- (no walking data here: the straight loop stays)
			for i, b in ipairs(new) do
				local c = type(costs) == "table" and costs[i]
				walkCosts[pair(a, b)] = type(c) == "number" and c or false
			end
		end
		for _, b in ipairs(want) do
			local c = walkCosts[pair(a, b)]
			local straight = D[(a - 1) * n + b]
			if type(c) == "number" then
				got = got + 1
				c = c <= straight * GRID and straight or c -- (open ground: the grid's own extra is not real)
			else c = straight * 4 + 300 end -- (no walk found: only when nothing else is left)
			M[(a - 1) * n + b] = c
		end
	end
	if got == 0 then return end
	-- a walk that was not measured counts as a third longer than straight
	local W = {}
	for a = 1, n do
		for b = 1, n do
			local ab, ba = M[(a - 1) * n + b], M[(b - 1) * n + a]
			W[(a - 1) * n + b] = a == b and 0 or (ab and ba and (ab + ba) / 2) or ab or ba or D[(a - 1) * n + b] * 1.33
		end
		breathe()
	end
	r.tour, r.len = shortestLoop(n, W, breathe)
	redraw()
	for i = 1, n do
		local a, b = r.tour[i], r.tour[i % n + 1]
		local known = walkLegs[pair(a, b)]
		local ok, path = true, nil
		if known then r.legs[i] = known
		elseif known == nil then
			ok, path = askWalk(walk.WalkPath, place(a), place(b))
			if ok then walkLegs[pair(a, b)] = false end
		end
		if not ok then break end
		if type(path) == "table" and type(path.waypoints) == "table" then
			-- (every point as a place on this map, so that the straight lines between them can be tested)
			local leg, whole = {}, true
			local function add(map, x, y)
				if map ~= r.map then x, y = api.journalProject(map, x, y, r.map) end
				local c, wx, wy
				if x then c, wx, wy = api.minimapWorld(r.map, x, y) end
				if not c then whole = false return end
				local last = leg[#leg]
				if not last or (last[4] - wx) ^ 2 + (last[5] - wy) ^ 2 > 4 then leg[#leg + 1] = { r.map, x, y, wx, wy } end
			end
			add(r.map, s[a].x, s[a].y)
			for _, w in ipairs(path.waypoints) do add(w.map, w.x, w.y) end
			add(r.map, s[b].x, s[b].y)
			if whole and #leg > 1 then
				if #leg > 2 then leg = straighten(walk, leg) end
				r.legs[i] = leg
				walkLegs[pair(a, b)] = leg
			end
		end
	end
	-- the length of what is drawn
	local len = 0
	for i = 1, n do
		local leg = r.legs[i]
		if leg then
			for k = 2, #leg do len = len + math.sqrt((leg[k][4] - leg[k - 1][4]) ^ 2 + (leg[k][5] - leg[k - 1][5]) ^ 2) end
		else
			len = len + W[(r.tour[i] - 1) * n + r.tour[i % n + 1]]
		end
	end
	r.len = len
	r.walked = true
	redraw()
end

local function step()
	budget = fighting() and FIGHT_BUDGET or BUDGET
	started = ms()
	if not current then
		local r = table.remove(jobs, 1)
		if not r then
			if worker then worker:Hide() end
			return
		end
		if routes[r.map] ~= r then return end -- (something else is on the map by now)
		current = { route = r, co = coroutine.create(make) }
	end
	if routes[current.route.map] ~= current.route or not on() then current = nil return end
	local co = current.co
	local ok, err = coroutine.resume(co, current.route)
	if not ok then
		current = nil
		if geterrorhandler then geterrorhandler()(err) end
	elseif coroutine.status(co) == "dead" then
		current = nil
	end
end
api.farmRouteStep = step -- (tests)
function api.farmRouteBusy() return current ~= nil or #jobs > 0 end

-- the route of a map for these points; made in the background when they changed. nil: under 3 stops
local function routeFor(map, points)
	local parts, seen, out = {}, {}, {}
	for _, p in ipairs(points) do
		local e = p[7]
		if p[1] == map and FARM[p[4]] and e and not seen[e] then
			seen[e] = true
			parts[#parts + 1] = tostring(e.key) .. ":" .. tostring(e.id)
		end
		if p[1] == map and skipped(p) then out[#out + 1] = nodeKey(p) end
	end
	if #parts == 0 then routes[map] = nil return nil end
	table.sort(parts)
	table.sort(out)
	local sig = table.concat(parts, "|") .. "-" .. table.concat(out, "|")
	local r = routes[map]
	if not r or r.sig ~= sig then
		local stops, yards = stopsOf(map, points)
		r = { map = map, sig = sig, stops = stops, yards = yards, legs = {}, old = ready(r) }
		if r.old then r.old.old = nil end
		routes[map] = r
		if #stops >= 3 then
			jobs[#jobs + 1] = r
			if not worker then
				worker = CreateFrame("Frame")
				worker:SetScript("OnUpdate", ftpTimed("Tracker/FarmRoute", step))
			end
			worker:Show()
		end
	end
	return #r.stops >= 3 and r or nil
end

---------------------------------------------------------------------------------------------------------------------
-- The lines (on the database pins' layer, under the pins)
---------------------------------------------------------------------------------------------------------------------
local lines, shown = {}, 0
local THICK = 2.4 -- screen pixels
local function line(layer, i)
	local l = lines[i]
	if l then return l end
	l = { back = layer:CreateLine(nil, "BACKGROUND"), front = layer:CreateLine(nil, "BORDER") }
	l.back:SetColorTexture(0, 0, 0, 0.6)
	l.front:SetColorTexture(1, 0.82, 0.3, 0.9)
	lines[i] = l
	return l
end
-- the zoom changed: the lines keep their size on the screen
function api.farmRouteResize()
	if shown == 0 then return end
	local t = (api.dbScreenSize and api.dbScreenSize(THICK, 2) or 2) * (api.dbMapFactor and api.dbMapFactor() or 1)
	for i = 1, shown do
		lines[i].front:SetThickness(t)
		lines[i].back:SetThickness(t * 2)
	end
end
-- the animation (Animations.lua "routedraw"): only the first part of the loop shows, part 0 to 1. A redraw while it
-- runs keeps the part. fresh: the route was just turned on, so it plays when the loop is first seen
local part, fresh = 1, false
local function reveal(k)
	part = k
	local total = 0
	for i = 1, shown do total = total + lines[i].len end
	local left = total * k
	for i = 1, shown do
		local l = lines[i]
		local f = k >= 1 and 1 or math.min(math.max(left / l.len, 0), 1)
		left = left - l.len
		for _, t in ipairs({ l.back, l.front }) do
			if f > 0 then
				t:SetEndPoint("TOPLEFT", l.layer, l.x1 + (l.x2 - l.x1) * f, l.y1 + (l.y2 - l.y1) * f)
				t:Show()
			else
				t:Hide()
			end
		end
	end
end
local function drawRoute(layer, r, id, w, h, om)
	local n, s = #r.tour, r.stops
	for i = 1, n do
		local a, b = s[r.tour[i]], s[r.tour[i % n + 1]]
		local lx, ly
		for _, p in ipairs(r.legs[i] or { { r.map, a.x, a.y }, { r.map, b.x, b.y } }) do
			local px, py = api.journalProject(p[1], p[2], p[3], id, om)
			if px then
				px, py = px * w, -py * h
				if lx and math.abs(px - lx) + math.abs(py - ly) > 0.01 then
					shown = shown + 1
					local l = line(layer, shown)
					l.layer, l.x1, l.y1, l.x2, l.y2 = layer, lx, ly, px, py
					l.len = math.sqrt((px - lx) ^ 2 + (py - ly) ^ 2)
					for _, t in ipairs({ l.back, l.front }) do
						t:SetStartPoint("TOPLEFT", layer, lx, ly)
						t:SetEndPoint("TOPLEFT", layer, px, py)
						t:Show()
					end
				end
			end
			lx, ly = px, py
		end
	end
end
-- the same routes on the minimap (MinimapPins.lua), sent again only when a route changed
local sent = "" -- what the minimap has
local function toMinimap()
	if not (api.minimapLinesSet and api.minimapWorld) then return end
	local maps, key = {}, {}
	for map, r in pairs(routes) do if ready(r) and #r.stops >= 3 then maps[#maps + 1] = map end end
	table.sort(maps)
	for i, map in ipairs(maps) do
		local r = ready(routes[map])
		r.made = r.made or {} -- (its own mark: another route of the same map is another mark)
		key[i] = tostring(r.made) .. ":" .. tostring(r.tour) .. tostring(r.walked)
	end
	local now = table.concat(key, "|")
	if now == sent then return end
	sent = now
	local out = {}
	for _, map in ipairs(maps) do
		local r = ready(routes[map])
		local n, s = #r.tour, r.stops
		for i = 1, n do
			local a, b = s[r.tour[i]], s[r.tour[i % n + 1]]
			local lc, lx, ly
			for _, p in ipairs(r.legs[i] or { { r.map, a.x, a.y }, { r.map, b.x, b.y } }) do
				local c, x, y = api.minimapWorld(p[1], p[2], p[3])
				if c and c == lc then out[#out + 1] = { c = c, x1 = lx, y1 = ly, x2 = x, y2 = y } end
				lc, lx, ly = c, x, y
			end
		end
	end
	api.minimapLinesSet(out)
end

-- draws the routes that show on the map id; points: every point of the database's pins (Database.lua drawPins)
function api.farmRouteDraw(layer, points, id, w, h, om)
	shown = 0
	if not on() or #points == 0 then
		routes, jobs, current = {}, {}, nil
	elseif layer and layer.CreateLine and type(id) == "number" and w > 0 then
		routeFor(id, points)
		-- the zone you are in too, for the minimap
		local ok, here = pcall(function() return C_Map.GetBestMapForUnit("player") end)
		if ok and type(here) == "number" and not (issecretvalue and issecretvalue(here)) then routeFor(here, points) end
		local maps = {}
		for map in pairs(routes) do maps[#maps + 1] = map end
		for _, map in ipairs(maps) do
			local r = ready(routeFor(map, points))
			if r then drawRoute(layer, r, id, w, h, om) end
		end
		api.farmRouteResize()
		if fresh and shown > 0 and layer:IsVisible() then
			fresh = false
			if api.animRouteDraw then api.animRouteDraw(reveal) end
		elseif part < 1 then
			reveal(part)
		end
	end
	for i = shown + 1, #lines do lines[i].back:Hide(); lines[i].front:Hide() end
	toMinimap()
end
-- another zone: its route is made, also with the map closed
ns.onLogin[#ns.onLogin + 1] = function()
	local f = CreateFrame("Frame")
	pcall(f.RegisterEvent, f, "ZONE_CHANGED_NEW_AREA")
	f:SetScript("OnEvent", ftpTimed("Tracker/FarmRoute zone", function()
		if on() and api.dbTracked and #api.dbTracked() > 0 then redraw() end
	end))
end
api.farmRouteLines = function() return lines, shown end -- (tests)

-- the pin's tooltip: the route's line, and what Alt-click does (nil: not a thing you farm)
function api.farmRouteTip(p)
	if not (p and FARM[p[4]]) then return nil end
	if not on() then return nil, "Alt-click: show the farm route" end
	local hint = "Alt-click: hide the farm route"
	if skipped(p) then return "This spot is not in the farm route", hint, "Ctrl-click: put it back in the route" end
	local node = "Ctrl-click: take this spot out of the route"
	local r = routes[p[1]]
	if not r then return nil, hint, node end
	if #r.stops < 3 then return "Farm route: needs 3 places or more", hint, node end
	if not r.tour then return "Farm route: working it out", hint, node end
	local text = ("Farm route: %d stops"):format(#r.stops)
	if r.yards then
		text = text .. (", %d yards %s"):format(math.floor(r.len + 0.5), r.walked and "on foot" or "in straight lines")
	end
	return text, hint, node
end
-- a pin that is out of the route while the route shows (Database.lua draws it half clear)
function api.farmRouteSkips(p) return on() and skipped(p) end
-- Ctrl-click: out of the route, or back in. Only while the route shows
function api.farmRouteToggleNode(p)
	if not (on() and p and FARM[p[4]]) then return false end
	local db = ns.db
	db.farmSkip = type(db.farmSkip) == "table" and db.farmSkip or {}
	local key = nodeKey(p)
	db.farmSkip[key] = not db.farmSkip[key] and true or nil
	redraw()
	return true
end
function api.setFarmRoute(v)
	if not ns.db then return end
	ns.db.farmRoute = v and true or false
	fresh = ns.db.farmRoute
	walkCosts, walkLegs = {}, {} -- (off and on again asks Shortest Path again)
	redraw()
	if api.dbRouteButton then api.dbRouteButton() end
end
