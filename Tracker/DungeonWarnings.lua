-- 3.2.1 (user: "Yes, add the dungeon quest warnings"): the dungeon card shows DungeonJournal's warnings for the quests
-- in your log for this dungeon ("Complete this quest before killing the last boss.", "Solo job: ...").
-- Read live from ForeverDungeonJournal_NS while it is loaded (nothing copied): its DB[dungeon].quests[i].warning and
-- QUEST_PREREQ_DETAILS[id].warning, in your language through its LocalizeQuestField when it has one.
-- "OPTIONAL, not required" is left out (a label, not a warning).
-- A quest counts for this dungeon when DungeonJournal lists it under the dungeon, or Questie's zone of it is the dungeon.
-- Quest list > "Dungeon quest warnings" (db.dungeonWarnings, on by default).
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function fdj()
	local t = rawget(_G, "ForeverDungeonJournal_NS")
	return type(t) == "table" and t or nil
end

local SKIP = { ["optional, not required"] = true }
local function clean(text)
	if type(text) ~= "string" or isSecret(text) then return nil end
	text = text:gsub("^%s+", ""):gsub("%s+$", "")
	if text == "" or SKIP[text:lower()] then return nil end
	return text
end

-- quest id -> its English warning, and dungeon name -> { quest ids }; built once (DungeonJournal's data is fixed)
local index, byDungeon
local function build(f)
	index, byDungeon = {}, {}
	if type(f.DB) == "table" then
		for dungeon, d in pairs(f.DB) do
			local ids = {}
			if type(d) == "table" and type(d.quests) == "table" then
				for _, q in ipairs(d.quests) do
					local id = type(q) == "table" and tonumber(q.id)
					if id then
						ids[#ids + 1] = id
						index[id] = index[id] or clean(q.warning)
					end
				end
			end
			byDungeon[dungeon] = ids
		end
	end
	if type(f.QUEST_PREREQ_DETAILS) == "table" then
		for id, d in pairs(f.QUEST_PREREQ_DETAILS) do
			if type(id) == "number" and type(d) == "table" and not index[id] then index[id] = clean(d.warning) end
		end
	end
end

function api.dungeonQuestWarning(id)
	local f = fdj()
	-- 3.2.6: without ForeverDungeonJournal, our copy of its warnings (DungeonQuestData.lua, used with permission)
	if not f and type(id) == "number" then
		local d = ns.dungeonQuestData
		local e = d and type(d.q) == "table" and d.q[id]
		return e and clean(e.w) or nil
	end
	if not (f and type(id) == "number") then return nil end
	if not index then build(f) end
	local text = index[id]
	if not text then return nil end
	if type(f.LocalizeQuestField) == "function" then
		local ok, l = pcall(f.LocalizeQuestField, id, "warning", text)
		l = ok and clean(l)
		if l then text = l end
	end
	return text
end
api.dungeonWarningsReset = function() index, byDungeon = nil, nil end -- (tests)

local function inLog(id)
	local fn = C_QuestLog and C_QuestLog.GetLogIndexForQuestID
	if not fn then return false end
	local ok, i = pcall(fn, id)
	return ok and type(i) == "number" and i > 0
end
local function title(id)
	local t = C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(id)
	if type(t) == "string" and not isSecret(t) and t ~= "" then return t end
	if api.questieGet then
		local ok, n = pcall(api.questieGet, "Quest", id, "name")
		if ok and type(n) == "string" then return n end
	end
	return "Quest " .. tostring(id)
end

-- { { id, title, warning } } for the quests in your log here
-- 3.2.6: without ForeverDungeonJournal: our copied quests of the dungeon with that name (DungeonQuestData.lua)
local function ourWarnings(name)
	local d, ld = ns.dungeonQuestData, ns.lootData
	if not (d and ld and type(name) == "string") then return {} end
	local function norm(s) return (s:lower():gsub("^the ", ""):gsub("[^%w]", "")) end
	local want, out = norm(name), {}
	for key, e in pairs(ld.instances) do
		if type(e.name) == "string" and norm(e.name):find(want, 1, true) == 1 then
			for _, id in ipairs(d.byInst[key] or {}) do
				local w = d.q[id] and clean(d.q[id].w)
				if w and inLog(id) then out[#out + 1] = { id = id, title = title(id), warning = w } end
			end
		end
	end
	local seen, uniq = {}, {}
	for _, x in ipairs(out) do if not seen[x.id] then seen[x.id] = true; uniq[#uniq + 1] = x end end
	table.sort(uniq, function(a, b) return a.title < b.title end)
	return uniq
end
api.dungeonOurWarnings = ourWarnings -- (tests)
function api.dungeonWarnings(name, isHere)
	local f = fdj()
	if not f then return ourWarnings(name) end
	if not index then build(f) end
	local dungeon = api.dungeonJournalName and api.dungeonJournalName(name) or name
	local seen, out = {}, {}
	local function add(id)
		if seen[id] then return end
		seen[id] = true
		local w = inLog(id) and api.dungeonQuestWarning(id)
		if w then out[#out + 1] = { id = id, title = title(id), warning = w } end
	end
	for _, id in ipairs(byDungeon[dungeon] or byDungeon[name] or {}) do add(id) end
	-- quests in your log whose zone is this dungeon (Questie), also when DungeonJournal lists them elsewhere
	if isHere and C_QuestLog and C_QuestLog.GetNumQuestLogEntries then
		for i = 1, C_QuestLog.GetNumQuestLogEntries() or 0 do
			local info = C_QuestLog.GetInfo(i)
			if info and not info.isHeader and info.questID and index[info.questID] and isHere(info.questID) then add(info.questID) end
		end
	end
	table.sort(out, function(a, b) return a.title < b.title end)
	return out
end

-- the card's line (DungeonPlus.lua entries)
function api.dungeonWarningEntry(name, isHere)
	local db = ns.db
	if not db or db.dungeonWarnings == false then return nil end
	local list = api.dungeonWarnings(name, isHere)
	if #list == 0 then return nil end
	local text = #list == 1 and ("|cffff9933! %s|r  (hover)"):format(list[1].title)
		or ("|cffff9933! %d quest warnings|r  (hover)"):format(#list)
	return { text = text, tip = function()
		local tip = { { "Quest warnings", 1, 0.6, 0.2 } }
		for _, w in ipairs(list) do
			tip[#tip + 1] = { w.title, 1, 0.82, 0 }
			tip[#tip + 1] = { w.warning, 1, 1, 1 }
		end
		tip[#tip + 1] = { "From DungeonJournal.", 0.6, 0.6, 0.6 }
		return tip
	end }
end
