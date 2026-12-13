local _, root = ...; local ns = root.objectives
if not ns.rxp then return end

local db = ns.db

-- Target circles show the unit's picture before it has been seen. A unit's own portrait (SetPortraitTexture) needs the
-- unit in sight (target, mouseover, a nameplate: Circle.lua onUnitSighting); until then a circle shows the creature's
-- flat portrait (3.3.2, user: "Instead of animated 3d models for our rxp buttons, use the 2d portraits"), from its NPC
-- id and that NPC's display ID (Tracker/NpcFaces.lua api.npcDisplay):
--   * ids seen: every wanted unit sighted once (any unit token) leaves its npc id, kept across sessions (db.npcIds);
--   * Questie's database (LibQuestieDB Npc.IdsByName, its name index built a slice per frame, once, on first need).
-- The unit's own portrait replaces it as soon as one is drawn; with no id or display the "unseen" mark stays.

local INDEX_SLICE = 250 -- Questie ids per frame while its name index is built

if type(db.npcIds) ~= "table" then db.npcIds = {} end
local npcIds = db.npcIds
local wantedNames = {} -- names a circle asked a picture for

-- npc id from a creature GUID ("Creature-0-server-instance-zone-npcID-spawn"); nil for players, pets, secrets
local function npcIdOf(guid)
	if type(guid) ~= "string" or ns.isSecret(guid) then return nil end
	local kind, _, _, _, _, id = strsplit("-", guid)
	if kind ~= "Creature" and kind ~= "Vehicle" then return nil end
	return tonumber(id)
end
ns.npcIdOf = npcIdOf

-- Questie's npc name index, built in slices; nil until ready, false when there is none
local questieIndex
local building = false
local pendingFaces = {}
local refreshFaces

local function questieNpc()
	local lib = root.questieLib and root.questieLib() or rawget(_G, "LibQuestieDB")
	local npc = type(lib) == "table" and lib.Npc
	if type(npc) ~= "table" or type(npc.IdsByName) ~= "function" or type(npc.BuildNameIndexAsync) ~= "function" then
		return nil
	end
	local trackerApi = root.tracker and root.tracker.api
	if trackerApi and trackerApi.questieOn and not trackerApi.questieOn() then return nil end
	return npc
end

local function buildQuestieIndex()
	if questieIndex ~= nil or building then return end
	local npc = questieNpc()
	if not npc then return end
	building = true
	local job = coroutine.create(function() npc.BuildNameIndexAsync(INDEX_SLICE) end)
	local function step()
		local ok, err = coroutine.resume(job)
		if not ok then
			building, questieIndex = false, false
			geterrorhandler()(err)
		elseif coroutine.status(job) == "dead" then
			building, questieIndex = false, npc
			refreshFaces()
		else
			C_Timer.After(0, step)
		end
	end
	step()
end

function ns.npcIdFor(name)
	if type(name) ~= "string" then return nil end
	local id = npcIds[name]
	if id then return id end
	if questieIndex then
		local ok, ids = pcall(questieIndex.IdsByName, name)
		id = ok and type(ids) == "table" and tonumber(ids[1]) or nil
		if id then return id end
	elseif questieIndex == nil then
		buildQuestieIndex()
	end
	return nil
end

-- a wanted unit in sight: remember its id
local function unitSeen(token)
	if not token or not UnitExists(token) then return end
	local name = ns.rxp.GetUnitName and ns.rxp.GetUnitName(token)
	if not (name and wantedNames[name]) or ns.isSecret(name) then return end
	local id = npcIdOf(UnitGUID(token))
	if id and npcIds[name] ~= id then
		npcIds[name] = id
		refreshFaces()
	end
end
ns.onUnitSighting(unitSeen)

function ns.hideCircleFace(button)
	pendingFaces[button] = nil
	button.faceDisplay = nil
	if button.face then button.face:Hide() end
end

-- the display ID of an npc, or nil (asked for: ns.npcDisplayReady runs when it is known)
local function displayOf(id)
	local api = root.tracker and root.tracker.api
	return api and api.npcDisplay and api.npcDisplay(id) or nil
end

-- The creature's portrait for a unit circle without one of its own; true when one is shown.
function ns.showCircleFace(button, name)
	if not name or not button.face then
		ns.hideCircleFace(button)
		return false
	end
	wantedNames[name] = true
	local id = ns.npcIdFor(name)
	local display = id and displayOf(id)
	if not display then
		ns.hideCircleFace(button)
		pendingFaces[button] = name
		return false
	end
	pendingFaces[button] = nil
	if button.faceDisplay ~= display then
		if not pcall(SetPortraitTextureFromCreatureDisplayID, button.face, display) then
			ns.hideCircleFace(button)
			return false
		end
		button.faceDisplay = display
	end
	button.face:Show()
	return true
end

-- ids or displays that became known: circles that waited for one get their portrait
function refreshFaces()
	local waiting = {}
	for button, name in pairs(pendingFaces) do waiting[button] = name end
	for button, name in pairs(waiting) do
		pendingFaces[button] = nil
		if button:IsShown() and not button.portrait and button.use and button.use.name == name then
			if ns.showCircleFace(button, name) then ns.setMark(button, button.use, nil) end
		end
	end
end
ns.npcDisplayReady = refreshFaces
