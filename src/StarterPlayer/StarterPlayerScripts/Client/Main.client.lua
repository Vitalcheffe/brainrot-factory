--[[
        Brainrot Factory - Client entry point (LocalScript)
        Boots sound / notifications / HUD, polls RF_GetStats for the initial
        stats payload, then wires every server-pushed remote to the UI.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Shared contract modules
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Util = require(Shared:WaitForChild("Util"))

-- Wait for the remotes folder plus every remote declared in Config.Remotes
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local remotes = {}
for remoteName in pairs(Config.Remotes) do
        remotes[remoteName] = Remotes:WaitForChild(remoteName)
end

-- Client controllers (siblings inside the Modules folder)
local UIController = require(script.Parent.Modules.UIController)
local Notifications = require(script.Parent.Modules.Notifications)
local SoundController = require(script.Parent.Modules.SoundController)

SoundController.Init()
Notifications.Init()
UIController.Init()

-- Initial stats: poll RF_GetStats for up to 15s until the server has data ready.
task.spawn(function()
        local deadline = os.clock() + 15
        while os.clock() < deadline do
                local ok, payload = pcall(function()
                        return remotes.RF_GetStats:InvokeServer()
                end)
                if ok and payload ~= nil and typeof(payload) == "table" then
                        UIController.UpdateStats(payload)
                        break
                end
                task.wait(0.5)
        end
end)

-- Live stat refreshes
remotes.RE_StatsUpdated.OnClientEvent:Connect(function(payload)
        UIController.UpdateStats(payload)
end)

-- Plot lifecycle: sound + toast per type; "claimed" also flags the HUD.
remotes.RE_PlotUpdated.OnClientEvent:Connect(function(payload)
        if typeof(payload) ~= "table" then
                return
        end
        if payload.type == "claimed" then
                UIController.SetClaimed()
                SoundController.Play("steal")
                Notifications.Show("Base claim!", "success")
        elseif payload.type == "rebirth" then
                SoundController.Play("rebirth")
                Notifications.Show("REBIRTH! Revenu x2!", "success")
        end
        -- "purchased" (V1 leftover) is intentionally ignored in V2.
end)

-- Server-pushed notifications (kind whitelisted, default info)
remotes.RE_Notify.OnClientEvent:Connect(function(payload)
        if typeof(payload) ~= "table" then
                return
        end
        local kind = payload.kind
        if kind ~= "info" and kind ~= "success" and kind ~= "error" then
                kind = "info"
        end
        Notifications.Show(tostring(payload.text or ""), kind)
end)
