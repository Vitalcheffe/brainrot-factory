--[[
        Cash Factory Tycoon - Client sound controller (ModuleScript)
        Fire-and-forget SFX using built-in rbxasset sounds only (no uploads).
]]

local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Util = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Util"))

local SoundController = {}

local SOUNDS = {
        purchase = "rbxasset://sounds/electronicpingshort.wav",
        claim = "rbxasset://sounds/swoosh.wav",
        rebirth = "rbxasset://sounds/victory.wav",
}

-- Intentional no-op, kept for contract symmetry with the other controllers.
function SoundController.Init()
end

function SoundController.Play(name)
        local id = SOUNDS[name]
        if id == nil then
                return
        end
        local sound = Util.Make("Sound", {
                Name = "CashFactorySFX_" .. name,
                SoundId = id,
                Volume = 0.5,
                PlaybackSpeed = 1,
        })
        sound.Parent = SoundService
        sound:Play()
        task.delay(3, function()
                sound:Destroy()
        end)
end

return SoundController
