-- R106-100: the dungeon card's instance line (user picked the idea): new instances entered this hour
-- against the game's hourly limit, when the next one frees up, and the saved lockout of the dungeon you are in:
--   "Instances this hour: 3/5 · Saved 2/5, resets 2d 4h"     (red count and "next in 12m" once at the limit)
-- Hover: the instances counted, newest first. Option: Dungeon card > "Instances this hour and saved lockout"
-- (db.instanceCap, on by default).
-- Count: our own log (3.2: no other addon is read, user)
-- (db.instanceRuns, account-wide like the limit): a run starts on entering a dungeon or raid, unless it is the same
-- copy as the last run (same map, no reset message since); it counts for the hour from
-- the time it was left (or now, while inside). Limit: 5 an hour (3.2, user: "Wow forever updated so it's only 5
-- instances per hour now"; it was 10).
-- CONSTRAINT: GetNumSavedInstances / GetSavedInstanceInfo / RequestRaidInfo are the old global API (not in the
-- generated Forever docs; other addons call them on Forever): each is type-checked and pcall'd.
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api
local db

local LIMIT = 5
local HOUR, DAY = 3600, 86400

local function now() return (GetServerTime and GetServerTime()) or time() end
local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function enabled() return db and db.instanceCap ~= false end
api.instanceCapOn = enabled

local function runs()
	if type(db.instanceRuns) ~= "table" then db.instanceRuns = {} end
	return db.instanceRuns
end

local function prune()
	local list, cut = runs(), now() - DAY
	for i = #list, 1, -1 do
		local r = list[i]
		if type(r) ~= "table" or ((r.left or r.entered or 0) < cut) then table.remove(list, i) end
	end
end

local function current()
	local list = runs()
	local last = list[#list]
	if last and not last.left then return last end
end

local function startRun(name, mapID)
	local list = runs()
	list[#list + 1] = { name = name, mapID = mapID, entered = now(), char = api.playerKey and api.playerKey() or nil }
	prune()
end

-- entering or leaving a dungeon / raid
local function onWorld()
	if not db then return end
	local inside, kind = IsInInstance()
	if inside and (kind == "party" or kind == "raid") then
		local name, _, _, _, _, _, _, mapID = GetInstanceInfo()
		if isSecret(name) or isSecret(mapID) then return end
		local list = runs()
		local last = list[#list]
		-- (reset while you were inside: your copy stays until you leave it)
		-- (3.3.4: another character of yours has its own copy)
		local mine = not (last and last.char and api.playerKey) or last.char == api.playerKey()
		if last and last.mapID == mapID and mine and not (last.reset and last.left) then
			last.left = nil -- back into the same copy: still that run
		else
			if last and not last.left then last.left = now() end
			startRun(name, mapID)
		end
	else
		local cur = current()
		if cur then cur.left = now() end
	end
end

-- 3.3.4 (user: "Fix the count"): a creature's GUID no longer tells a new copy: on Forever its zone number is random for
-- each creature, so every mob you looked at could count as one more instance.

-- "<dungeon> has been reset.": its earlier runs are other copies
-- 3.3.4 (user: "When I exit dungeon and reset instances, the dungeon card did not reset when re-entering"): also "Cannot
-- reset <dungeon>. There are players still inside the instance.": who is outside gets a new copy all the same. Both tell
-- the card's run (DungeonPlus.lua). Not the "offline" and "zoning" refusals: those reset nothing.
local resetPatterns
local function onSystem(text)
	if type(text) ~= "string" or isSecret(text) then return end
	if not resetPatterns then
		resetPatterns = {}
		for i, fmt in ipairs({ rawget(_G, "INSTANCE_RESET_SUCCESS") or "%s has been reset.",
			rawget(_G, "INSTANCE_RESET_FAILED") or "Cannot reset %s.  There are players still inside the instance." }) do
			resetPatterns[i] = "^" .. fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%s", "(.+)") .. "$"
		end
	end
	local name = text:match(resetPatterns[1]) or text:match(resetPatterns[2])
	if not name then return end
	if api.dungeonRunWasReset then pcall(api.dungeonRunWasReset, name) end
	local function plain(s) return type(s) == "string" and (s:lower():gsub("^the%s+", "")) or nil end
	for _, r in ipairs(runs()) do
		if plain(r.name) == plain(name) then r.reset = true end
	end
end

-- count, limit, seconds until the next instance frees up (nil while under the limit), the source, the runs counted
function api.instanceCap()
	local t, count, oldest, counted = now(), 0, nil, {}
	for i = #runs(), 1, -1 do
		local r = runs()[i]
		local at = r.left or t
		if at > t - HOUR then
			count = count + 1
			counted[#counted + 1] = r
			if not oldest or at < oldest then oldest = at end
		end
	end
	local wait = (count >= LIMIT and oldest) and math.max(HOUR - (t - oldest), 0) or nil
	return count, LIMIT, wait, ADDON, counted
end

-- the saved lockout of a dungeon by name: { progress, total, reset (seconds) } or nil
function api.savedLockout(name)
	if type(name) ~= "string" or type(GetNumSavedInstances) ~= "function" or type(GetSavedInstanceInfo) ~= "function" then
		return nil
	end
	local okN, n = pcall(GetNumSavedInstances)
	for i = 1, (okN and tonumber(n) or 0) do
		local ok, sName, _, reset, _, locked, _, _, _, _, _, total, progress = pcall(GetSavedInstanceInfo, i)
		if ok and sName == name and locked then
			return { progress = tonumber(progress) or 0, total = tonumber(total) or 0, reset = tonumber(reset) or 0 }
		end
	end
end

-- 3.3.4 (user, image: a saved raid with 9 dead bosses, the card said "0 of 13"): the bosses of this instance (our names,
-- from the list) that are dead in your lock. Each fight is asked by its ID (C_RaidLocks), then the lock's own boss list
-- (GetSavedInstanceEncounterInfo) is read: its names are the fights', so some differ from ours
local LOCK_NAMES = { ["Priestess of the Eclipse"] = "Anara Chillwind", ["The Restoration of Ala'ro"] = "Elder Minderel",
	["Sylvestris and Stormwraith"] = "Sylvestris Dusksong" }
local LOCK_FIRST = { [2981] = 3337 } -- the fight ID of the first line of the lock's list, the others follow (Hyjal)
function api.savedBossKills(name, map, bosses)
	local dead, ours = {}, {}
	for _, b in ipairs(bosses or {}) do ours[b.name] = true end
	local fights = ns.lootData and ns.lootData.encounters or {}
	local function mark(e)
		if ours[e[1]] then dead[e[1]] = true end
		for _, other in ipairs(e.also or {}) do if ours[other] then dead[other] = true end end
	end
	pcall(function()
		local complete = C_RaidLocks and C_RaidLocks.IsEncounterComplete
		if type(complete) ~= "function" or type(map) ~= "number" then return end
		local difficulty = select(3, GetInstanceInfo())
		for id, e in pairs(fights) do
			if ours[e[1]] then
				local ok, done = pcall(complete, map, id, difficulty)
				if ok and done == true then mark(e) end
			end
		end
	end)
	pcall(function()
		if type(GetSavedInstanceEncounterInfo) ~= "function" then return end
		for i = 1, tonumber((GetNumSavedInstances())) or 0 do
			local sName, _, _, _, locked, _, _, _, _, _, total = GetSavedInstanceInfo(i)
			if sName == name and locked then
				for j = 1, tonumber(total) or 0 do
					local boss, _, done = GetSavedInstanceEncounterInfo(i, j)
					if done == true and type(boss) == "string" then
						local found = LOCK_NAMES[boss] or boss
						if not ours[found] then
							found = nil
							for n in pairs(ours) do
								if boss:sub(1, #n) == n or n:sub(1, #boss) == boss then found = n end
							end
						end
						if found and ours[found] then dead[found] = true
						elseif LOCK_FIRST[map] and fights[LOCK_FIRST[map] + j - 1] then mark(fights[LOCK_FIRST[map] + j - 1]) end
					end
				end
			end
		end
	end)
	return dead
end

local function short(seconds)
	seconds = math.max(math.floor(seconds or 0), 0)
	local d, h, m = math.floor(seconds / DAY), math.floor(seconds % DAY / HOUR), math.floor(seconds % HOUR / 60)
	if d > 0 then return ("%dd %dh"):format(d, h) end
	if h > 0 then return ("%dh %dm"):format(h, m) end
	return ("%dm"):format(math.max(m, 1))
end
api.instanceTimeShort = short

-- the card's line for the dungeon you are in
function api.instanceCapText(name)
	local count, limit, wait = api.instanceCap()
	local full = count >= limit
	local text = ("Instances this hour: %s%d/%d|r"):format(full and "|cffff4040" or "|cffffffff", count, limit)
	if full and wait then text = text .. (" · next in %s"):format(short(wait)) end
	local saved = api.savedLockout(name)
	if saved and saved.total > 0 then
		text = text .. (" · Saved %d/%d, resets %s"):format(saved.progress, saved.total, short(saved.reset))
	end
	return text
end

-- its tooltip: what was counted
function api.instanceCapTooltip(tip)
	local count, limit, wait, source, counted = api.instanceCap()
	tip:AddLine(("Instances this hour: %d of %d"):format(count, limit), 1, 0.82, 0)
	if wait then tip:AddLine("The next one frees up in " .. short(wait) .. ".", 1, 0.4, 0.4, true) end
	if type(counted) == "table" then
		local t = now()
		for _, r in ipairs(counted) do
			local ago = r.left and ("left " .. short(t - r.left) .. " ago") or "you are in it"
			tip:AddDoubleLine(r.name or "?", ago, 1, 1, 1, 0.7, 0.7, 0.7)
		end
	end
	if api.hardcoreTip then api.hardcoreTip(tip) end -- (3.3.4: a Hardcore character's locked dungeons)
	tip:AddLine("Counted by " .. (source == ADDON and "ForeverTrackerPlus" or source) .. ".", 0.6, 0.6, 0.6)
end

ns.onLogin[#ns.onLogin + 1] = function()
	db = ns.db
	prune()
	local f = CreateFrame("Frame")
	for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "CHAT_MSG_SYSTEM", "UPDATE_INSTANCE_INFO" }) do
		pcall(f.RegisterEvent, f, e)
	end
	f:SetScript("OnEvent", ftpTimed("Tracker/InstanceCap", function(_, event, arg)
		if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
			onWorld()
			if type(RequestRaidInfo) == "function" then pcall(RequestRaidInfo) end
		elseif event == "CHAT_MSG_SYSTEM" then
			onSystem(arg)
		elseif event == "UPDATE_INSTANCE_INFO" then
			if api.dungeonSavedRefresh then api.dungeonSavedRefresh() end
			if api.applyLayout and api.dungeonInstance and api.dungeonInstance() then api.applyLayout() end
		end
	end))
end
