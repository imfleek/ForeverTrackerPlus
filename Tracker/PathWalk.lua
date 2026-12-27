-- ForeverTrackerPlus: the arrows and yards after quest titles follow the way on foot (3.3.7, user: "quest general directions
-- systems"), round mountains, walls and cliffs, not through them. Extras.lua asks api.walkWay; the paths are our own
-- (PathFind.lua). Without a path (a place the map does not have, a dungeon) all is a straight line, as before.
-- Switch: db.walkArrows (on by default): Quest list > Distance > "Follow the way on foot".
local _, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api
local atan2 = math.atan2 or math.atan
local function between(x1, y1, x2, y2) return math.sqrt((x1 - x2) ^ 2 + (y1 - y2) ^ 2) end

---------------------------------------------------------------------------------------------------------------------
-- The arrows after quest titles
---------------------------------------------------------------------------------------------------------------------
-- Straight below CLOSE yards (you see the place) and over FAR (you fly there). One question at a time, one every GAP
-- seconds, the same quest again after AGAIN seconds.
local CLOSE, FAR = 40, 3000
local GAP, AGAIN, NONE_AGAIN, GIVE_UP = 2, 10, 60, 90
local SAME = 15    -- the quest's place moved by less: the same path
local OFF = 25     -- further from the path than this: a new one is asked for
local LOOK = 20    -- the arrow points this far ahead on the path
local ways = {}    -- [quest ID] = { c, x, y, points, seg, asked, none }
local rules        -- what these ways were made for (PathFind.lua api.pathRules: cliffs, the other side's towns)
local waiting, lastAsk -- { since } while a question is open

local function on() return not (ns.db and ns.db.walkArrows == false) end

local function ask(id, me, x, y)
	local now = GetTime()
	if waiting and now - waiting.since < GIVE_UP or lastAsk and now - lastAsk < GAP then return end
	local w = ways[id]
	if w and w.asked and now - w.asked < (w.none and NONE_AGAIN or AGAIN) then return end
	local mine = { since = now }
	waiting, lastAsk = mine, now
	if not w then w = {}; ways[id] = w end
	w.asked, w.none = now, nil
	local asked, why = api.pathFind(me.continent, me.x, me.y, x, y, function(walk, no)
		if waiting ~= mine then return end -- (too late: given up)
		waiting = nil
		if walk then
			w.c, w.x, w.y, w.points, w.seg = me.continent, x, y, walk.points, 1
		else
			w.points = nil
			w.none = true
		end
	end)
	if not asked then
		if waiting == mine then waiting = nil end
		w.none = why == "no map" or nil
	end
end

-- where you are on the path -> yards from it, yards left from there, the place LOOK yards ahead. Only the part near the
-- last place is looked at, so that a path that comes back beside itself is not cut short.
local function follow(w, me)
	local p = w.points
	local best, seg, bx, by
	local ahead = 0
	for i = math.max(w.seg - 1, 1), #p - 1 do
		local a, b = p[i], p[i + 1]
		local dx, dy = b[1] - a[1], b[2] - a[2]
		local long = dx * dx + dy * dy
		local t = long > 0 and math.min(math.max(((me.x - a[1]) * dx + (me.y - a[2]) * dy) / long, 0), 1) or 0
		local x, y = a[1] + dx * t, a[2] + dy * t
		local off = between(me.x, me.y, x, y)
		if not best or off < best then best, seg, bx, by = off, i, x, y end
		ahead = ahead + math.sqrt(long)
		if i > w.seg and ahead > 80 then break end
	end
	if not best then return nil end
	w.seg = seg
	local left, ax, ay = 0, nil, nil
	local x, y = bx, by
	for i = seg + 1, #p do
		local step = between(x, y, p[i][1], p[i][2])
		if not ax and left + step >= LOOK then
			local k = (LOOK - left) / step
			ax, ay = x + (p[i][1] - x) * k, y + (p[i][2] - y) * k
		end
		left = left + step
		x, y = p[i][1], p[i][2]
	end
	return best, left, ax or x, ay or y
end

-- the straight yards and angle to a quest (ZoneSort.lua api.questDirection) -> the same along the path, when known
function api.walkWay(id, me, yards, angle)
	if not (yards and angle and me) or yards < CLOSE or yards > FAR or not on() or not api.pathReady(me.continent) then return yards, angle end
	if UnitOnTaxi and UnitOnTaxi("player") then return yards, angle end
	local x, y = me.x + yards * math.cos(angle), me.y + yards * math.sin(angle)
	local now = api.pathRules(me.continent)
	if now ~= rules then ways, waiting, rules = {}, nil, now end
	local w = ways[id]
	if w and w.points and w.c == me.continent and between(w.x, w.y, x, y) <= SAME then
		local off, left, ax, ay = follow(w, me)
		if off then
			if off > OFF then ask(id, me, x, y) end
			-- (a little off the path, or a new one is on its way: back to it. Far off it: straight)
			if off <= OFF * 3 then return off + left, atan2(ay - me.y, ax - me.x) end
		end
	else
		ask(id, me, x, y)
	end
	return yards, angle
end
