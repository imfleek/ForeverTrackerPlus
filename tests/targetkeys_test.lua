-- 3.3.2: key bindings for the RXP Tracker's first four target buttons (Action.lua setKeys, Bindings.xml)
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end
local function read(f) return (io.open(dir .. f, "rb"):read("a"):gsub("\r\n", "\n")) end

local body = read("/Objectives/circle/Action.lua"):match("(local KEY_NAME, KEY_COUNT.-)\nlocal function armed")
check("the key code found", body ~= nil)
local made, sets = {}, 0
local function secure(name)
	local b = { name = name, attrs = {}, SetSize = function() end, SetPoint = function() end }
	function b:SetAttribute(k, v) self.attrs[k] = v; sets = sets + 1 end
	if name then made[name] = b end
	return b
end
local buttons = {}
local env = setmetatable({ ns = { newSecureButton = secure }, buttons = buttons, UIParent = {},
	GetBindingKey = function(cmd) return cmd == "CLICK ForeverTrackerPlusTarget2:LeftButton" and "SHIFT-G" or nil end,
	GetBindingText = function(k) return "<" .. k .. ">" end }, { __index = _G })
local setKeys, boundKey = assert(load(body .. "\nreturn setKeys, boundKey", "k", "t", env))()
local function show(list)
	for i, u in ipairs(list) do
		buttons[i] = { use = u, GetAttribute = function() return "/targetexact " .. tostring(u.name) end }
	end
	setKeys(#list)
end
local function macro(i) local b = made["ForeverTrackerPlusTarget" .. i]; return b and b.attrs.macrotext end
local function unit(n) return { type = "unit", name = n } end
show({ unit("A"), { type = "item", id = 5 }, unit("B"), unit("A") })
check("units only, in order", macro(1) == "/targetexact A" and macro(2) == "/targetexact B" and macro(3) == nil)
check("a unit on two lines has one key", buttons[1].keySlot == 1 and buttons[4].keySlot == 1 and buttons[2].keySlot == nil)
check("the tooltip's key", boundKey(2) == "<SHIFT-G>" and boundKey(1) == nil and boundKey(nil) == nil)
local before = sets
show({ unit("A"), unit("B") })
check("nothing changed: nothing set", sets == before)
show({ unit("A"), unit("B"), unit("C"), unit("D"), unit("E") })
check("four keys at most", macro(4) == "/targetexact D" and made.ForeverTrackerPlusTarget5 == nil and buttons[5].keySlot == nil)
show({ unit("C") })
check("a step with fewer units: the other keys do nothing", macro(1) == "/targetexact C" and macro(2) == nil and macro(4) == nil)
show({})
check("no units: no key acts", macro(1) == nil)

local xml, names = read("/Bindings.xml"), read("/Tracker/Questing.lua")
for i = 1, 4 do check("in Bindings.xml: " .. i, xml:find('"CLICK ForeverTrackerPlusTarget' .. i .. ':LeftButton"', 1, true) ~= nil) end
check("with a name", names:find("BINDING_NAME_CLICK ForeverTrackerPlusTarget", 1, true) ~= nil)
print(pass and "PASS" or "FAILED")
