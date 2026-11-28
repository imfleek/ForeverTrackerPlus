-- 3.2.1 (user: "Version notice"): tell the player once when a group or guild member has a newer ForeverTrackerPlus.
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end

local sent, said, clock = {}, {}, 1000
local version = "3.2.1"
local ns = { api = {}, onLogin = {}, db = {} }
local env = setmetatable({
	C_AddOns = { GetAddOnMetadata = function(_, f) return f == "Version" and version or nil end },
	C_ChatInfo = { SendAddonMessage = function(p, m, c) sent[#sent + 1] = { p, m, c } end, RegisterAddonMessagePrefix = function() end },
	C_Timer = { After = function(_, fn) fn() end },
	CreateFrame = function() return { RegisterEvent = function() end, SetScript = function() end } end,
	DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) said[#said + 1] = m end },
	UnitName = function() return "Ana", "Smith" end,
	GetTime = function() return clock end,
	wipe = function(t) for k in pairs(t) do t[k] = nil end end,
}, { __index = _G })
env._G = env
assert(loadfile(dir .. "/Tracker/VersionCheck.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
for _, fn in ipairs(ns.onLogin) do fn() end
local api = ns.api

local c = api.versionCompare
check("newer", c("3.2.2", "3.2.1") == 1 and c("3.10.0", "3.9.9") == 1 and c("4.0", "3.9.9") == 1)
check("older and same", c("3.2.0", "3.2.1") == -1 and c("3.2", "3.2.0") == 0)
check("junk is not a version", c("3.2.1-dev", "3.2.1") == nil and c("hello", "3.2.1") == nil and c("3..2", "3.2") == nil
	and c("1.2.3.4.5.6.7", "3.2") == nil)

check("send: our version", api.versionSend("PARTY") == true and sent[1][1] == "FTPVersion" and sent[1][2] == "V:3.2.1")
check("not twice in a minute", api.versionSend("PARTY") == false)
clock = clock + 61
check("after a minute again", api.versionSend("PARTY") == true)

check("same version: nothing", api.versionReceive("Bob", "V:3.2.1", "PARTY") == "same" and #said == 0)
check("newer: one line", api.versionReceive("Bob", "V:3.2.2", "PARTY") == "newer" and #said == 1
	and said[1]:find("3.2.2", 1, true) ~= nil)
api.versionReceive("Cid", "V:3.2.2", "GUILD")
check("the same newer version again: no second line", #said == 1)
api.versionReceive("Dee", "V:3.3.0", "GUILD")
check("an even newer one: a new line", #said == 2 and api.versionTold() == "3.3.0")
local n = #sent
clock = clock + 61
check("older: we answer with ours", api.versionReceive("Eve", "V:3.1.0", "GUILD") == "older" and #sent == n + 1
	and sent[#sent][3] == "GUILD")
check("our own message: nothing", api.versionReceive("Ana", "V:9.0.0", "PARTY") == nil)
check("our own (with surname): nothing", api.versionReceive("Ana Smith", "V:9.0.0", "PARTY") == nil)
check("another Ana is not us", api.versionReceive("Ana Jones", "V:3.2.5", "PARTY") == "newer")
check("not our message: nothing", api.versionReceive("Bob", "hello", "PARTY") == nil)

api.versionForget(); said = {}
ns.db.versionNoticeOff = true
check("switched off: no line, no send", api.versionReceive("Bob", "V:3.2.2", "PARTY") == nil and #said == 0
	and api.versionSend("PARTY") == false)

print(pass and "ALL OK" or "SOME FAILED")
