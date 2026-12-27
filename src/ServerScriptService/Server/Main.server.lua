--[[
        Brainrot Factory - Server entry point
        Requires every server module and boots them in the contract-defined order.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = script.Parent:WaitForChild("Modules")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

print("=====================================================")
print("   " .. Config.Game.Name .. " | server starting...")
print("=====================================================")

-- Requires a sibling module; warns and returns nil when unavailable so boot can continue.
local function requireModule(name)
        local ok, result = pcall(function()
                return require(Modules:WaitForChild(name, 60))
        end)
        if ok then
                return result
        end
        warn("[Main] Could not require module '" .. name .. "': " .. tostring(result))
        return nil
end

-- Contract boot order: RemoteService -> DataManager -> BaseService -> CreatureService
-- -> StealService -> MonetizationService -> LeaderboardService.
local RemoteService = requireModule("RemoteService")
local DataManager = requireModule("DataManager")
local BaseService = requireModule("BaseService")
local CreatureService = requireModule("CreatureService")
local StealService = requireModule("StealService")
local MonetizationService = requireModule("MonetizationService")
local LeaderboardService = requireModule("LeaderboardService")

-- Calls svc.Init() guarded; a failed service never blocks the rest of the boot sequence.
local function tryInit(name, svc)
        if type(svc) ~= "table" or type(svc.Init) ~= "function" then
                warn("[Main] Skipping " .. name .. " (module unavailable)")
                return
        end
        print("[Main] Initializing " .. name .. "...")
        local ok, err = pcall(svc.Init)
        if ok then
                print("[Main] " .. name .. " ready")
        else
                warn("[Main] " .. name .. " Init failed: " .. tostring(err))
        end
end

tryInit("RemoteService", RemoteService)
tryInit("DataManager", DataManager)
tryInit("BaseService", BaseService)
tryInit("CreatureService", CreatureService)
tryInit("StealService", StealService)
tryInit("MonetizationService", MonetizationService)
tryInit("LeaderboardService", LeaderboardService)

print("[Main] " .. Config.Game.Name .. " startup sequence complete")
