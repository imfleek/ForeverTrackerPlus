-- ForeverTrackerPlus 3.3.4: leveling helpers (user: "Start group 2").
--   XP in the bank      a strip in the tracker (Reminders.lua entries): "3 turn-ins: 8,400 XP", "That is level 24"
--                       (db.xpBank, on by default): with two or more finished quests, or when one gives you the level
--   Was it worth it     the run summary (DungeonRuns.lua) says the run's experience an hour, with the quests you finished
--                       in it, next to your questing (Stats.lua api.questingRate)
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function ask(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, v = pcall(fn, ...)
	if not ok or isSecret(v) then return nil end
	return v
end
local function big(n) return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n) end
api.levelingBig = big

---------------------------------------------------------------------------------------------------------------------
-- XP in the bank
---------------------------------------------------------------------------------------------------------------------
local bank -- nil: read again
-- { xp, n, list = { { title, xp } } the most first }: your finished quests that still wait for their hand-in
function api.xpBank()
	if bank then return bank end
	local out = { xp = 0, n = 0, list = {} }
	local C = C_QuestLog
	local count = C and tonumber(ask(C.GetNumQuestLogEntries)) or 0
	for i = 1, count do
		local info = ask(C.GetInfo, i)
		local id = type(info) == "table" and not info.isHeader and not isSecret(info.questID) and info.questID
		if id and ask(C.IsComplete, id) then
			local xp = tonumber(api.questXPReward and ask(api.questXPReward, id)) or 0
			if xp > 0 then
				out.xp, out.n = out.xp + xp, out.n + 1
				out.list[#out.list + 1] = { title = type(info.title) == "string" and not isSecret(info.title) and info.title or "Quest " .. id, xp = xp }
			end
		end
	end
	table.sort(out.list, function(a, b) if a.xp ~= b.xp then return a.xp > b.xp end return a.title < b.title end)
	bank = out
	return out
end
-- what that much experience does: levels up (true) and the words for it. The game tells only this level's length, so past
-- the next level it says the level, not how far into it
function api.xpBankText(xp)
	local have, max, level = tonumber(ask(UnitXP, "player")), tonumber(ask(UnitXPMax, "player")), tonumber(ask(UnitLevel, "player"))
	if not (have and max and level) or max <= 0 then return false, nil end
	if have + xp >= max then return true, ("That is level %d"):format(level + 1) end
	return false, ("Then %d%% of level %d is done"):format(math.floor((have + xp) / max * 100), level)
end
-- the strip (Reminders.lua entries), or nil
function api.xpBankEntry()
	local db = ns.db
	if not db or db.xpBank == false then return nil end
	local b = api.xpBank()
	if b.n == 0 then return nil end
	local ding, text = api.xpBankText(b.xp)
	if not text or (b.n < 2 and not ding) then return nil end
	local title = ("%d turn-in%s: %s XP"):format(b.n, b.n == 1 and "" or "s", big(b.xp))
	local tip = { "Finished quests to hand in" }
	for i, q in ipairs(b.list) do
		if i > 10 then tip[#tip + 1] = ("and %d more"):format(#b.list - 10) break end
		tip[#tip + 1] = ("%s: %s XP"):format(q.title, big(q.xp))
	end
	return { ("|cffb58cff%s|r  %s"):format(title, text), nil, num = b.n, title = title, hint = text, tip = tip, ding = ding }
end

---------------------------------------------------------------------------------------------------------------------
-- Was it worth it?
---------------------------------------------------------------------------------------------------------------------
-- a run's experience an hour (with the quests finished in it) and the words with your questing next to it: text, better
-- (true / false / nil: not known); nil for a run with no experience or shorter than 5 minutes
local function short(n)
	if n >= 10000 then return ("%dk"):format(math.floor(n / 1000 + 0.5)) end
	return big(math.floor(n + 0.5))
end
function api.dungeonWorth(r)
	local xp, sec = (tonumber(r.xp) or 0) + (tonumber(r.questXP) or 0), tonumber(r.dur) or 0
	if xp <= 0 or sec < 300 then return nil end
	local rate, quest = xp / sec * 3600, tonumber(r.questRate)
	local text = ("%s XP an hour%s"):format(short(rate), (tonumber(r.questXP) or 0) > 0 and " with its quests" or "")
	if not quest or quest <= 0 then return text, nil end
	local share = math.floor((rate / quest - 1) * 100 + 0.5)
	local word = math.abs(share) < 5 and "about the same" or share > 0 and ("%d%% better"):format(share) or ("%d%% slower"):format(-share)
	return ("%s, questing gives you %s: %s"):format(text, short(quest), word), share >= -4
end

---------------------------------------------------------------------------------------------------------------------
-- Refresh
---------------------------------------------------------------------------------------------------------------------
local waiting, last = false, nil
local function fresh()
	waiting = false
	bank = nil
	local e = api.xpBankEntry()
	local now = e and e.title .. e.hint or ""
	-- (laid out again only when the strip changes)
	if now ~= last then
		last = now
		if api.applyLayout then api.applyLayout() end
	end
end
api.xpBankFresh = fresh -- (tests)
ns.onLogin[#ns.onLogin + 1] = function()
	local f = CreateFrame("Frame")
	for _, e in ipairs({ "QUEST_LOG_UPDATE", "QUEST_TURNED_IN", "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "PLAYER_ENTERING_WORLD" }) do
		pcall(f.RegisterEvent, f, e)
	end
	f:SetScript("OnEvent", ftpTimed("Tracker/Leveling", function()
		if waiting or not (C_Timer and C_Timer.After) then return end
		waiting = true
		C_Timer.After(0.5, fresh)
	end))
end
