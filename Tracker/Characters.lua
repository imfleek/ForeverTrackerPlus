-- ForeverTrackerPlus 3.3.4: all your characters (user: "and then group 5"). /ftp chars
--   Lockouts   the raids and dungeons each character is locked to, and when each lock ends
--   Crafters   each character's professions; an item's tooltip says who of you can craft it (db.crafterTooltip): the
--              recipes are read while a profession window is open (GoldFarm.lua db.goldRecipes)
--   Legacy     each character's Legacy points, and the open challenges with the character that can do each one
--   Race       your time played at your level against each other character of yours (Stats.lua): "12 min ahead of Ana";
--              a line in chat at each level (db.ghostLine)
-- db.charBook[character] = { name, class, level, at, locks = { { name, ends, note } }, profs = { [skill line] = { rank, max } },
-- legacy = { free, spent } }: each character writes its own part when you play it.
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api
local TEX = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\Icons\\"

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function ask(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, a, b, c = pcall(fn, ...)
	if not ok or isSecret(a) then return nil end
	return a, b, c
end
local function now() return time and time() or 0 end
local function me() return api.playerKey and api.playerKey() or nil end
local function shortKey(key) return (tostring(key):gsub("%-[^%-]*$", "")) end
local function span(sec)
	sec = math.max(math.floor(sec), 0)
	local d, h, m = math.floor(sec / 86400), math.floor(sec / 3600) % 24, math.floor(sec / 60) % 60
	if d > 0 then return ("%d d %d h"):format(d, h) end
	if h > 0 then return ("%d h %d min"):format(h, m) end
	return ("%d min"):format(m)
end
api.charSpan = span -- (tests)
local function classColor(token)
	local c = type(RAID_CLASS_COLORS) == "table" and token and RAID_CLASS_COLORS[token]
	return c and { c.r, c.g, c.b } or nil
end

---------------------------------------------------------------------------------------------------------------------
-- The book
---------------------------------------------------------------------------------------------------------------------
local function book()
	local db = ns.db
	if not db then return {} end
	if type(db.charBook) ~= "table" then db.charBook = {} end
	return db.charBook
end
local TREES = { 1189, 1188, 1187 } -- (Progression, Adventure, Professions: they share one currency)
local CURRENCY = 4225
local function legacyPoints()
	local T = C_Traits
	if not T then return nil end
	for _, tree in ipairs(TREES) do
		local config = ask(T.GetConfigIDByTreeID, tree)
		local list = type(config) == "number" and ask(T.GetTreeCurrencyInfo, config, tree, true)
		for _, c in ipairs(type(list) == "table" and list or {}) do
			if type(c) == "table" and not isSecret(c.quantity) and tonumber(c.quantity) and (c.traitCurrencyID == CURRENCY or #list == 1) then
				return { free = c.quantity, spent = not isSecret(c.spent) and tonumber(c.spent) or 0 }
			end
		end
	end
end
local function record()
	local key = me()
	if not (ns.db and key) then return end
	local e = type(book()[key]) == "table" and book()[key] or {}
	book()[key] = e
	local _, class = ask(UnitClass, "player")
	e.name, e.class = shortKey(key), type(class) == "string" and class or e.class
	e.level, e.at = tonumber(ask(UnitLevel, "player")) or e.level, now()
	-- the locks
	e.locks = {}
	for i = 1, tonumber(ask(GetNumSavedInstances)) or 0 do
		local ok, name, _, reset, _, locked, _, _, _, _, diff, total, progress = pcall(GetSavedInstanceInfo, i)
		if ok and type(name) == "string" and not isSecret(name) and locked and (tonumber(reset) or 0) > 0 then
			e.locks[#e.locks + 1] = { name = name, ends = now() + reset,
				note = (tonumber(total) or 0) > 0 and ("%d of %d bosses"):format(tonumber(progress) or 0, total) or type(diff) == "string" and diff or nil }
		end
	end
	if #e.locks == 0 then
		for _, l in ipairs(api.hardcoreLocks and api.hardcoreLocks() or {}) do
			e.locks[#e.locks + 1] = { name = l.name, ends = now() + l.left, note = l.about and "about (from your run log)" or nil }
		end
	end
	-- the professions
	local si, profs, any = C_SkillInfo, {}, false
	for id in pairs(api.guideProfessions or {}) do
		local info = si and ask(si.GetSkillLineInfoByID, id)
		local rank = type(info) == "table" and not isSecret(info.rank) and tonumber(info.rank)
		if rank and rank > 0 then
			profs[id], any = { rank = rank, max = not isSecret(info.maxRank) and tonumber(info.maxRank) or nil }, true
		end
	end
	if any or type(e.profs) ~= "table" then e.profs = profs end
	e.legacy = legacyPoints() or e.legacy
end
api.charRecord = record -- (tests)
-- every character, this one first, then the last played: { { key, e } }
local function everyone()
	local out, mine = {}, me()
	for key, e in pairs(book()) do if type(e) == "table" then out[#out + 1] = { key = key, e = e, me = key == mine } end end
	table.sort(out, function(a, b)
		if a.me ~= b.me then return a.me end
		if (a.e.at or 0) ~= (b.e.at or 0) then return (a.e.at or 0) > (b.e.at or 0) end
		return a.key < b.key
	end)
	return out
end
local function headOf(c) return ("%s, level %d%s"):format(c.e.name or shortKey(c.key), c.e.level or 0, c.me and " (you)" or "") end

---------------------------------------------------------------------------------------------------------------------
-- Lockouts
---------------------------------------------------------------------------------------------------------------------
function api.charLockRows()
	local rows, none = {}, {}
	for _, c in ipairs(everyone()) do
		local open = {}
		for _, l in ipairs(type(c.e.locks) == "table" and c.e.locks or {}) do if (tonumber(l.ends) or 0) > now() then open[#open + 1] = l end end
		if #open == 0 then none[#none + 1] = c.e.name or shortKey(c.key) else
			table.sort(open, function(a, b) if a.ends ~= b.ends then return a.ends < b.ends end return a.name < b.name end)
			rows[#rows + 1] = { head = headOf(c) }
			for _, l in ipairs(open) do
				local place = api.runPlace and api.runPlace({ name = l.name })
				rows[#rows + 1] = { place = place, icon = not place and TEX .. "Gate" or nil, title = l.name, sub = l.note or "locked",
					right = span(l.ends - now()), rightSub = date and date("%a %H:%M", l.ends) or nil, color = classColor(c.e.class) }
			end
		end
	end
	if #none > 0 then
		rows[#rows + 1] = { head = "No locks" }
		rows[#rows + 1] = { icon = TEX .. "Gate", title = table.concat(none, ", "), sub = "free for every raid and dungeon" }
	end
	return rows
end

---------------------------------------------------------------------------------------------------------------------
-- Crafters
---------------------------------------------------------------------------------------------------------------------
local crafters, craftersAt
-- who of you knows a recipe for an item: { { key, prof } }, this character first
function api.crafterOf(id)
	if not crafters or GetTime() - craftersAt > 60 then
		crafters, craftersAt = {}, GetTime()
		local all = ns.db and type(ns.db.goldRecipes) == "table" and ns.db.goldRecipes or {}
		local keys = {}
		for key in pairs(all) do keys[#keys + 1] = key end
		local mine = me()
		table.sort(keys, function(a, b) if (a == mine) ~= (b == mine) then return a == mine end return tostring(a) < tostring(b) end)
		for _, key in ipairs(keys) do
			for _, p in pairs(type(all[key]) == "table" and all[key] or {}) do
				local seen = {}
				for _, r in pairs(type(p) == "table" and type(p.list) == "table" and p.list or {}) do
					local out = type(r) == "table" and r.o
					if out and not seen[out] then
						seen[out] = true
						crafters[out] = crafters[out] or {}
						table.insert(crafters[out], { key = key, prof = p.name, me = key == mine })
					end
				end
			end
		end
	end
	return crafters[id]
end
function api.crafterForget() crafters = nil end
function api.crafterTipLines(tip, id)
	if not (ns.db and ns.db.crafterTooltip ~= false) then return end
	local list = api.crafterOf(id)
	if not list then return end
	local names = {}
	for i, c in ipairs(list) do
		if i > 3 then names[#names + 1] = ("%d more"):format(#list - 3) break end
		names[#names + 1] = ("%s (%s)"):format(c.me and "you" or shortKey(c.key), tostring(c.prof or "?"))
	end
	tip:AddLine("|cfff0c060Can craft this:|r " .. table.concat(names, ", "), 0.85, 0.85, 0.85, true)
end
function api.charCraftRows()
	local rows = {}
	local all = ns.db and type(ns.db.goldRecipes) == "table" and ns.db.goldRecipes or {}
	for _, c in ipairs(everyone()) do
		local list = {}
		for id, p in pairs(type(c.e.profs) == "table" and c.e.profs or {}) do
			local saved, n = type(all[c.key]) == "table" and all[c.key][id], 0
			for _ in pairs(type(saved) == "table" and type(saved.list) == "table" and saved.list or {}) do n = n + 1 end
			list[#list + 1] = { icon = TEX .. "Anvil", title = tostring((api.guideProfessions or {})[id] or "?"),
				sub = n > 0 and ("%d recipe%s known"):format(n, n == 1 and "" or "s") or "open its window once on this character: its recipes are read then",
				right = p.max and ("%d / %d"):format(p.rank, p.max) or tostring(p.rank), color = classColor(c.e.class) }
		end
		if #list > 0 then
			table.sort(list, function(a, b) return a.title < b.title end)
			rows[#rows + 1] = { head = headOf(c) }
			for _, r in ipairs(list) do rows[#rows + 1] = r end
		end
	end
	return rows
end

---------------------------------------------------------------------------------------------------------------------
-- Legacy
---------------------------------------------------------------------------------------------------------------------
local function pointsFor(id)
	local n = C_Traits and ask(C_Traits.GetTraitCurrencyForAchievement, CURRENCY, id)
	return tonumber(n) or 0
end
-- another character that has what a challenge needs (its professions, one of its classes), or nil
local function whoCan(a)
	for _, c in ipairs(everyone()) do
		if not c.me then
			local ok = not a.classTokens or a.classTokens[c.e.class or ""] == true
			for _, id in ipairs(a.needIDs or {}) do if not (type(c.e.profs) == "table" and c.e.profs[id]) then ok = false end end
			if ok then return c end
		end
	end
end
-- the open challenges: { { a, points, who = nil (this character) or another one } }, the best first: the most points for
-- the least that is left
function api.legacyPlan()
	local out = {}
	for _, cat in ipairs(api.guideLegacyData and api.guideLegacyData().categories or {}) do
		for _, a in ipairs(cat.list) do
			if not a.done then
				local mine = #a.needs == 0 and #a.blocked == 0
				local who = not mine and (a.otherClass or #a.needs > 0) and (a.otherClass and #a.blocked == 1 or #a.blocked == 0) and whoCan(a) or nil
				if mine or who then
					local part = (a.need or 0) > 0 and a.have / a.need or 0
					local points = pointsFor(a.id)
					out[#out + 1] = { a = a, points = points, who = who, part = part, score = math.max(points, 0.5) * (0.25 + (mine and part or 0)) }
				end
			end
		end
	end
	table.sort(out, function(x, y)
		if x.score ~= y.score then return x.score > y.score end
		return x.a.id < y.a.id
	end)
	return out
end
function api.charLegacyRows()
	local rows, some = {}, false
	for _, c in ipairs(everyone()) do
		local l = c.e.legacy
		if type(l) == "table" then
			if not some then rows[1], some = { head = "Legacy points" }, true end
			rows[#rows + 1] = { icon = TEX .. "Star", title = headOf(c), sub = ("%d points spent"):format(l.spent or 0), color = classColor(c.e.class),
				right = ("%d to spend"):format(l.free or 0), rightColor = (l.free or 0) > 0 and { 0.45, 0.95, 0.45 } or nil }
		end
	end
	local plan, parts = api.legacyPlan(), { { "Next for this character", nil }, { "Better on another character", true } }
	for _, p in ipairs(parts) do
		local n = 0
		for _, x in ipairs(plan) do
			if (x.who ~= nil) == (p[2] == true) and n < 12 then
				n = n + 1
				if n == 1 then rows[#rows + 1] = { head = p[1] } end
				local a = x.a
				local tracked = api.legacyIsTracked and api.legacyIsTracked(a.id)
				local canTrack = not x.who and api.legacySetTracked
				rows[#rows + 1] = { icon = a.icon or TEX .. "Star", title = tostring(a.name), right = x.points > 0 and ("%d point%s"):format(x.points, x.points == 1 and "" or "s") or nil,
					sub = x.who and ("%s can do it"):format(x.who.e.name or shortKey(x.who.key)) or tostring(a.category),
					rightSub = not x.who and ((a.need or 0) > 1 and ("%d of %d%s"):format(a.have, a.need, tracked and ", tracked" or "") or tracked and "tracked") or nil,
					tip = { tostring(a.name), type(a.desc) == "string" and a.desc or "", canTrack and "Click: track it, or stop" or nil },
					click = canTrack and function() api.legacySetTracked(a.id, not api.legacyIsTracked(a.id)) end or nil }
			end
		end
	end
	return rows
end

---------------------------------------------------------------------------------------------------------------------
-- The race
---------------------------------------------------------------------------------------------------------------------
-- a record's time played at a level and a part of it (0-1), or nil: not known
local function playedAt(r, level, part)
	local a, b = tonumber(r.reached and r.reached[level]), tonumber(r.reached and r.reached[level + 1])
	if level == 1 and not a then a = 0 end
	if not a then return nil end
	if part <= 0 then return a end
	return b and a + (b - a) * part or nil
end
-- against each of your other characters: { { name, class, diff } }: under 0: you are ahead; the closest first. at: right at
-- the start of your level (else where you are in it now)
function api.ghostRace(at)
	local runs, mine = ns.db and type(ns.db.statsRuns) == "table" and ns.db.statsRuns or {}, me()
	local r = mine and runs[mine]
	local level = tonumber(ask(UnitLevel, "player"))
	if not (type(r) == "table" and type(r.reached) == "table" and level) then return {}, level end
	local xp, max = tonumber(ask(UnitXP, "player")) or 0, tonumber(ask(UnitXPMax, "player")) or 0
	local part = not at and max > 0 and xp / max or 0
	local played = at and tonumber(r.reached[level]) or tonumber(r.played) and r.played + math.max(now() - (tonumber(r.updated) or now()), 0)
	local out = {}
	if not played then return out, level end
	for key, o in pairs(runs) do
		if key ~= mine and type(o) == "table" and type(o.reached) == "table" then
			local t = playedAt(o, level, part)
			if t then
				local name = shortKey((key:gsub(" %(previous%)$", ""))) .. (key:find("(previous)", 1, true) and " (before)" or "")
				out[#out + 1] = { key = key, name = name, class = o.class, diff = played - t, played = played, theirs = t }
			end
		end
	end
	table.sort(out, function(a, b)
		if math.abs(a.diff) ~= math.abs(b.diff) then return math.abs(a.diff) < math.abs(b.diff) end
		return a.key < b.key
	end)
	return out, level
end
local function raceText(x) return ("%s %s"):format(span(math.abs(x.diff)), x.diff <= 0 and "ahead of" or "behind") end
function api.charRaceRows()
	local rows = {}
	local list, level = api.ghostRace()
	for i, x in ipairs(list) do
		rows[i] = { icon = TEX .. "Hourglass", title = ("%s %s"):format(raceText(x), x.name), color = classColor(x.class),
			sub = ("%s was here after %s played"):format(x.name, span(x.theirs)), right = ("level %d"):format(level or 0),
			rightColor = x.diff <= 0 and { 0.45, 0.95, 0.45 } or { 1, 0.54, 0.46 }, rightSub = "you: " .. span(x.played) }
	end
	return rows
end
-- at a new level, once its /played answer is in: one line against the closest
local function levelLine()
	if not (ns.db and ns.db.ghostLine ~= false) then return end
	local list, level = api.ghostRace(true)
	local x = list[1]
	if x and DEFAULT_CHAT_FRAME then
		DEFAULT_CHAT_FRAME:AddMessage(("|cff33ff99ForeverTrackerPlus|r: level %d, %s %s."):format(level, raceText(x), x.name))
	end
end
api.ghostLevelLine = levelLine -- (tests)

---------------------------------------------------------------------------------------------------------------------
local window
local function win()
	window = window or api.listWindow({ name = "ForeverTrackerPlusCharacters", title = "My characters", icon = "Icons\\Star",
		events = { "UPDATE_INSTANCE_INFO", "PLAYER_XP_UPDATE" }, tabs = {
			{ key = "locks", label = "Lockouts", rows = api.charLockRows, empty = "No character yet.", foot = "Each character writes its part when you play it." },
			{ key = "craft", label = "Crafters", rows = api.charCraftRows, empty = "No professions yet. Log in once with each character.",
				foot = "An item's tooltip says who of you can craft it." },
			{ key = "legacy", label = "Legacy", rows = api.charLegacyRows, empty = "The game gives no Legacy data now.",
				foot = "The most points for the least work first. Click: track a challenge." },
			{ key = "race", label = "Race", rows = api.charRaceRows,
				empty = "No race yet: this needs another character that was at your level while this addon counted.",
				foot = "Your time played against your other characters." } } })
	return window
end
function api.openCharacters(tab) win().open(tab) end

ns.onLogin[#ns.onLogin + 1] = function()
	if api.addSlash then api.addSlash("chars", "all your characters: lockouts, crafters, Legacy points and the race", function() win().toggle() end) end
	local f, queued = CreateFrame("Frame"), false
	for _, e in ipairs({ "UPDATE_INSTANCE_INFO", "SKILL_LINES_CHANGED", "TRAIT_CONFIG_UPDATED", "TRADE_SKILL_LIST_UPDATE", "PLAYER_LEVEL_UP" }) do
		pcall(f.RegisterEvent, f, e)
	end
	f:SetScript("OnEvent", ftpTimed("Tracker/Characters", function(_, event)
		if event == "TRADE_SKILL_LIST_UPDATE" then crafters = nil return end
		if event == "PLAYER_LEVEL_UP" then C_Timer.After(8, levelLine) end
		if queued then return end
		queued = true
		C_Timer.After(2, function() queued = false; record() end)
	end))
	C_Timer.After(6, function()
		record()
		if type(RequestRaidInfo) == "function" then pcall(RequestRaidInfo) end
	end)
end
api.tooltipRows = api.tooltipRows or {}
api.tooltipRows[#api.tooltipRows + 1] = { tab = "items", declare = function(k)
	local db = ns.db
	k.check("Who of your characters can craft it", function() return db.crafterTooltip ~= false end,
		function(v) db.crafterTooltip = v and true or false end)
	k.help("on an item one of your characters knows the recipe of. Open each profession window once: its recipes are read then")
end }
