-- 3.3.2: names RestedXP 4.11.43 changed: v2:IsEnabled, targeting.activeTargetWindow; the older names still work
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end
local function read(f) return (io.open(dir .. f, "rb"):read("a"):gsub("\r\n", "\n")) end
local function run(body, env) env = setmetatable(env, { __index = _G }); return assert(load(body, "b", "t", env))() end

local body = read("/Objectives/Core.lua"):match("(function ns%.v2Enabled%(%).-\nend)")
local function v2(t) return run("local ns = {}\n" .. body .. "\nreturn ns.v2Enabled()", { RXP = { v2 = t } }) end
check("new name, on", v2({ IsEnabled = function() return true end }) == true)
check("new name, off", v2({ IsEnabled = function() return nil end }) == false)
check("old name", v2({ IsGuideWindowEnabled = function() return true end }) == true)
check("neither: off, no error", v2({}) == false and v2(nil) == false)

local action = read("/Objectives/circle/Action.lua")
local slot = action:match("(local function rxpTargetSlot%(name%).-\nend)")
local function find(targeting) return run(slot .. "\nreturn rxpTargetSlot('Wolf')",
	{ RXP = { targeting = targeting }, TARGET_LISTS = { "friendlyTargetButtons", "enemyTargetButtons" } }) end
local button = { IsShown = function() return true end, targetData = { name = "Wolf", kind = "mob" } }
local window = { friendlyTargetButtons = {}, enemyTargetButtons = { button } }
local kind, index = find({ activeTargetWindow = window })
check("the new target window", kind == "mob" and index == 1)
check("the old target frame", find({ activeTargetFrame = window }) == "mob")
check("no window yet, or no lists: nothing, no error", find({}) == nil and find({ activeTargetWindow = {} }) == nil)
print(pass and "PASS" or "FAILED")
