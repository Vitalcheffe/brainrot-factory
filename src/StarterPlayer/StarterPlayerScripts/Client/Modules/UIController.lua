--[[
        Brainrot Factory - Client HUD controller (ModuleScript)
        Code-only HUD: stats panel (top-left), carried-creature banner
        (top-center) and rebirth button (bottom-center). Cash counts up on
        RenderStepped; the button reads the last payload + the claim flag.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Util = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Util"))
local Notifications = require(script.Parent.Notifications)

-- Remotes (Main guarantees the folder + instances exist before requiring us)
local remotesFolder = ReplicatedStorage:WaitForChild("Remotes")
local rebirthRF = remotesFolder:WaitForChild(Config.Remotes.RF_Rebirth)

local UIController = {}

-- Rebirth button palette
local COLOR_READY = Color3.fromRGB(60, 200, 100)     -- CanRebirth == true
local COLOR_NEED_CASH = Color3.fromRGB(120, 60, 20)  -- owns a base, cash below cost
local COLOR_UNCLAIMED = Color3.fromRGB(45, 45, 55)   -- no base claimed yet
local COLOR_BLOCKED = Color3.fromRGB(60, 60, 60)     -- server refuses (rare)

-- Gamepass badge definitions for the PASS label
local PASS_DEFS = {
        { key = "DoubleCash", label = "x2 CASH" },
        { key = "VIP", label = "VIP" },
        { key = "SpeedBoost", label = "SPEED" },
}

-- Instances (created in Init)
local screenGui = nil
local cashLabel = nil
local incomeLabel = nil
local slotsLabel = nil
local passLabel = nil
local carriedBanner = nil
local carriedLabel = nil
local rebirthButton = nil

local state = {
        lastPayload = nil,  -- last RE_StatsUpdated / RF_GetStats payload
        claimed = false,    -- true once a claim event or a filled slot is seen
        displayedCash = 0,  -- smoothly animated cash value
        targetCash = 0, animConn = nil, lastRebirthAttempt = 0,
}

-- Safe string extraction with a fallback (payloads may be partial).
local function SafeText(value, fallback)
        if typeof(value) == "string" and #value > 0 then
                return value
        end
        return fallback
end

-- Rebuilds rebirth button text + color from the last known payload.
local function UpdateButtonState()
        if rebirthButton == nil then
                return
        end
        local p = state.lastPayload
        local cost = tonumber(p and p.RebirthCost) or 0
        local cash = tonumber(p and p.Cash) or 0
        local text
        local bg
        if p == nil then
                text = "REBIRTH - claim une base"
                bg = COLOR_UNCLAIMED
        elseif p.CanRebirth == true then
                text = "REBIRTH NOW ($" .. Util.FormatNumber(cost) .. ")"
                bg = COLOR_READY
        elseif state.claimed ~= true then
                -- No claim event seen and no filled slots: base-less player.
                text = "REBIRTH - claim une base"
                bg = COLOR_UNCLAIMED
        elseif cash < cost then
                text = "REBIRTH - il te faut $" .. Util.FormatNumber(cost)
                bg = COLOR_NEED_CASH
        else
                -- Rich enough but the server still refuses: neutral state.
                text = "REBIRTH - indisponible"
                bg = COLOR_BLOCKED
        end
        rebirthButton.Text = text
        rebirthButton.BackgroundColor3 = bg
end

-- Keeps the cash label lerping toward the target (factor 0.15, stops when close).
local function StartCashCount()
        if state.animConn then
                state.animConn:Disconnect()
                state.animConn = nil
        end
        if cashLabel == nil then
                return
        end
        state.animConn = RunService.RenderStepped:Connect(function()
                local diff = math.abs(state.targetCash - state.displayedCash)
                if diff < 0.5 then
                        state.displayedCash = state.targetCash
                        state.animConn:Disconnect()
                        state.animConn = nil
                else
                        state.displayedCash = Util.Lerp(state.displayedCash, state.targetCash, 0.15)
                end
                cashLabel.Text = "CASH $" .. Util.FormatNumber(state.displayedCash)
        end)
end

-- Rebirth click: 3s debounce, server is authoritative; failures toast the reason.
local function OnRebirthClick()
        local now = os.clock()
        if now - state.lastRebirthAttempt < 3 then
                return
        end
        state.lastRebirthAttempt = now
        task.spawn(function()
                local ok, callOk, reason = pcall(function()
                        return rebirthRF:InvokeServer()
                end)
                if not ok then
                        return
                end
                if callOk == false then
                        local msg = "Rebirth impossible"
                        if typeof(reason) == "string" and #reason > 0 then
                                msg = reason
                        end
                        Notifications.Show(msg, "error")
                end
        end)
end

function UIController.Init()
        local player = Players.LocalPlayer
        local playerGui = player:WaitForChild("PlayerGui")

        screenGui = Util.Make("ScreenGui", {
                Name = "BrainrotHUD", ResetOnSpawn = false,
                IgnoreGuiInset = false, DisplayOrder = 10,
        })
        screenGui.Parent = playerGui

        -- Top-left stats panel
        local panel = Util.Make("Frame", {
                Name = "StatsPanel",
                Position = UDim2.fromScale(0.012, 0.02), Size = UDim2.fromScale(0.30, 0.14),
                BackgroundColor3 = Color3.fromRGB(0, 0, 0),
                BackgroundTransparency = 0.35, BorderSizePixel = 0,
        })
        panel.Parent = screenGui
        Util.Make("UICorner", { CornerRadius = UDim.new(0, 14) }).Parent = panel
        Util.Make("UIStroke", {
                Color = Config.Theme.Accent, Thickness = 2, Transparency = 0.4,
        }).Parent = panel

        -- Padding frame hosting the vertically stacked labels
        local content = Util.Make("Frame", {
                Name = "Content", Size = UDim2.fromScale(1, 1),
                BackgroundTransparency = 1, BorderSizePixel = 0,
        })
        content.Parent = panel
        Util.Make("UIPadding", {
                PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8),
                PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10),
        }).Parent = content
        Util.Make("UIListLayout", {
                FillDirection = Enum.FillDirection.Vertical, Padding = UDim.new(0, 4),
                SortOrder = Enum.SortOrder.LayoutOrder,
                HorizontalAlignment = Enum.HorizontalAlignment.Left,
        }).Parent = content
        cashLabel = Util.Make("TextLabel", {
                Name = "CashLabel", Size = UDim2.new(1, 0, 0.30, 0),
                BackgroundTransparency = 1, BorderSizePixel = 0,
                Font = Enum.Font.GothamBlack, Text = "CASH $0", TextSize = 30,
                TextScaled = false, TextXAlignment = Enum.TextXAlignment.Left,
                TextColor3 = Config.Theme.Cash, LayoutOrder = 1,
        })
        cashLabel.Parent = content
        incomeLabel = Util.Make("TextLabel", {
                Name = "IncomeLabel", Size = UDim2.new(1, 0, 0.26, 0),
                BackgroundTransparency = 1, BorderSizePixel = 0,
                Font = Enum.Font.GothamBold, Text = "$0 / sec", TextSize = 18,
                TextScaled = false, TextXAlignment = Enum.TextXAlignment.Left,
                TextColor3 = Color3.fromRGB(255, 255, 255), LayoutOrder = 2,
        })
        incomeLabel.Parent = content
        slotsLabel = Util.Make("TextLabel", {
                Name = "SlotsLabel", Size = UDim2.new(1, 0, 0.24, 0),
                BackgroundTransparency = 1, BorderSizePixel = 0,
                Font = Enum.Font.Gotham,
                Text = "x1 - Rebirths: 0 - Slots: 0/10 (0 verrouilles)",
                TextSize = 14, TextScaled = false,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextColor3 = Color3.fromRGB(200, 200, 200),
                TextTruncate = Enum.TextTruncate.AtEnd, LayoutOrder = 3,
        })
        slotsLabel.Parent = content

        -- Gamepass badge line (hidden while no pass is owned)
        passLabel = Util.Make("TextLabel", {
                Name = "PassLabel", Size = UDim2.new(1, 0, 0.20, 0),
                BackgroundTransparency = 1, BorderSizePixel = 0,
                Font = Enum.Font.Gotham, Text = "PASS: -", TextSize = 12,
                TextScaled = false, TextXAlignment = Enum.TextXAlignment.Left,
                TextColor3 = Color3.fromRGB(170, 190, 220),
                TextTruncate = Enum.TextTruncate.AtEnd, LayoutOrder = 4,
                Visible = false,
        })
        passLabel.Parent = content

        -- Top-center banner: visible only while carrying a stolen creature
        carriedBanner = Util.Make("Frame", {
                Name = "CarriedBanner", AnchorPoint = Vector2.new(0.5, 0),
                Position = UDim2.fromScale(0.5, 0.12), Size = UDim2.fromScale(0.5, 0.07),
                BackgroundColor3 = Color3.fromRGB(0, 0, 0),
                BackgroundTransparency = 0.25, BorderSizePixel = 0,
                Visible = false,
        })
        carriedBanner.Parent = screenGui
        Util.Make("UICorner", { CornerRadius = UDim.new(0, 12) }).Parent = carriedBanner
        Util.Make("UIStroke", {
                Color = Config.Theme.Cash, Thickness = 2, Transparency = 0.25,
        }).Parent = carriedBanner
        carriedLabel = Util.Make("TextLabel", {
                Name = "CarriedLabel", AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.new(0.5, 0, 0.5, 0),
                Size = UDim2.new(1, -16, 1, -8),
                BackgroundTransparency = 1, BorderSizePixel = 0,
                Font = Enum.Font.GothamBold, Text = "",
                TextScaled = true, TextWrapped = true,
                TextColor3 = Config.Theme.Cash,
        })
        carriedLabel.Parent = carriedBanner
        Util.Make("UITextSizeConstraint", { MaxTextSize = 22 }).Parent = carriedLabel

        -- Bottom-center rebirth button
        rebirthButton = Util.Make("TextButton", {
                Name = "RebirthButton", AnchorPoint = Vector2.new(0.5, 1),
                Position = UDim2.fromScale(0.5, 0.9), Size = UDim2.fromScale(0.24, 0.075),
                BackgroundColor3 = COLOR_UNCLAIMED, BorderSizePixel = 0,
                Font = Enum.Font.GothamBlack, Text = "REBIRTH - claim une base",
                TextColor3 = Color3.fromRGB(255, 255, 255),
                TextScaled = true, AutoButtonColor = true,
        })
        rebirthButton.Parent = screenGui
        Util.Make("UICorner", { CornerRadius = UDim.new(0, 16) }).Parent = rebirthButton
        Util.Make("UIStroke", {
                Color = Color3.fromRGB(255, 255, 255), Thickness = 2, Transparency = 0.6,
        }).Parent = rebirthButton
        Util.Make("UITextSizeConstraint", { MaxTextSize = 24 }).Parent = rebirthButton

        rebirthButton.MouseButton1Click:Connect(OnRebirthClick)
        UpdateButtonState()
end

-- Flags base ownership; called by Main on RE_PlotUpdated type == "claimed".
function UIController.SetClaimed()
        state.claimed = true
        UpdateButtonState()
end

-- Updates every label, the banner and the rebirth button.
-- Guards against nil / partial payloads on every key.
function UIController.UpdateStats(payload)
        if typeof(payload) ~= "table" then
                UpdateButtonState()
                return
        end
        if cashLabel == nil or incomeLabel == nil or slotsLabel == nil
                or passLabel == nil or carriedBanner == nil or carriedLabel == nil then
                return
        end
        state.lastPayload = payload

        -- Cash: animate toward the new total
        local cash = tonumber(payload.Cash)
        if cash then
                state.targetCash = cash
        end

        incomeLabel.Text = "$" .. Util.FormatNumber(tonumber(payload.IncomePerSec) or 0) .. " / sec"

        -- Income multiplier: integers via FormatNumber, fractional keeps one decimal
        local mult = tonumber(payload.CashMult) or 1
        local multText
        if mult == math.floor(mult) then
                multText = Util.FormatNumber(mult)
        else
                multText = string.format("%.1f", mult)
        end

        local rebirths = Util.FormatNumber(tonumber(payload.Rebirths) or 0)
        local filled = Util.FormatNumber(tonumber(payload.Filled) or 0)
        local total = Util.FormatNumber(tonumber(payload.Total) or 10)
        local locked = Util.FormatNumber(tonumber(payload.Locked) or 0)
        slotsLabel.Text = "x" .. multText .. " - Rebirths: " .. rebirths
                .. " - Slots: " .. filled .. "/" .. total
                .. " (" .. locked .. " verrouilles)"

        -- Filled slots prove base ownership even without a claim event (rejoin case)
        if (tonumber(payload.Filled) or 0) > 0 then
                state.claimed = true
        end

        -- Gamepass badges (hidden while none are owned)
        local passes = {}
        local gp = payload.Gamepasses
        if typeof(gp) == "table" then
                for _, def in ipairs(PASS_DEFS) do
                        if gp[def.key] == true then
                                table.insert(passes, def.label)
                        end
                end
        end
        if #passes > 0 then
                passLabel.Text = "PASS: " .. table.concat(passes, " + ")
                passLabel.Visible = true
        else
                passLabel.Visible = false
        end

        -- Carried creature banner: visible only while Carried is a table
        if typeof(payload.Carried) == "table" then
                local carriedName = SafeText(payload.Carried.name, "creature")
                local carriedMutation = SafeText(payload.Carried.mutation, "Normal")
                carriedBanner.Visible = true
                carriedLabel.Text = "PORTE: " .. carriedName .. " - " .. carriedMutation
                        .. " - ramene-la sur un slot libre!"
        else
                carriedBanner.Visible = false
        end

        UpdateButtonState()
        StartCashCount()
end

return UIController
