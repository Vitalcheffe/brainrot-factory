--[[
        Cash Factory Tycoon - Toast notifications (ModuleScript)
        Stacked top-right toasts, max 5 (oldest dropped instantly), slide + fade
        in over 0.25s, auto fade-out after 3s then destroy. All pure code UI.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Util = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Util"))

local Notifications = {}

local MAX_TOASTS = 5
local TOAST_HEIGHT = 44
local TOAST_GAP = 6
local SLIDE_IN_OFFSET = 60
local SHOW_TIME = 3

local COLORS = {
        info = Color3.fromRGB(40, 60, 90),
        success = Color3.fromRGB(30, 90, 50),
        error = Color3.fromRGB(90, 30, 30),
}

local container = nil
local activeToasts = {}
local layoutOrder = 0

local function RemoveFromActive(toast)
        for i, t in ipairs(activeToasts) do
                if t == toast then
                        table.remove(activeToasts, i)
                        break
                end
        end
end

-- Fades everything to full transparency over 0.4s, then removes the toast.
local function FadeOut(toast, label, stroke)
        if not toast.Parent then
                return
        end
        local info = TweenInfo.new(0.4, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
        local bgTween = TweenService:Create(toast, info, { BackgroundTransparency = 1 })
        local textTween = TweenService:Create(label, info, { TextTransparency = 1 })
        local strokeTween = TweenService:Create(stroke, info, { Transparency = 1 })
        bgTween:Play()
        textTween:Play()
        strokeTween:Play()
        bgTween.Completed:Connect(function()
                RemoveFromActive(toast)
                toast:Destroy()
        end)
end

function Notifications.Init()
        local player = Players.LocalPlayer
        local playerGui = player:WaitForChild("PlayerGui")

        local gui = Util.Make("ScreenGui", {
                Name = "CashFactoryNotifs",
                ResetOnSpawn = false,
                DisplayOrder = 20,
        })
        gui.Parent = playerGui

        container = Util.Make("Frame", {
                Name = "Container",
                AnchorPoint = Vector2.new(1, 0),
                Position = UDim2.fromScale(0.99, 0.02),
                Size = UDim2.fromScale(0.30, 0.5),
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
        })
        container.Parent = gui

        Util.Make("UIListLayout", {
                FillDirection = Enum.FillDirection.Vertical,
                Padding = UDim.new(0, TOAST_GAP),
                SortOrder = Enum.SortOrder.LayoutOrder,
                VerticalAlignment = Enum.VerticalAlignment.Top,
                HorizontalAlignment = Enum.HorizontalAlignment.Right,
        }).Parent = container
end

function Notifications.Show(text, kind)
        if container == nil then
                return
        end
        local color = COLORS[kind]
        if color == nil then
                color = COLORS.info
        end

        -- Hard cap: drop the oldest toast instantly beyond MAX_TOASTS.
        while #activeToasts >= MAX_TOASTS do
                local oldest = table.remove(activeToasts, 1)
                oldest:Destroy()
        end

        layoutOrder = layoutOrder + 1

        local toast = Util.Make("Frame", {
                Name = "Toast",
                Size = UDim2.new(1, 0, 0, TOAST_HEIGHT),
                BackgroundColor3 = color,
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                LayoutOrder = layoutOrder,
        })
        Util.Make("UICorner", { CornerRadius = UDim.new(0, 10) }).Parent = toast
        local stroke = Util.Make("UIStroke", { Thickness = 1, Transparency = 1 })
        stroke.Parent = toast

        local label = Util.Make("TextLabel", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.new(0.5, 0, 0.5, 0),
                Size = UDim2.new(1, -12, 1, -12),
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                Font = Enum.Font.GothamBold,
                Text = tostring(text or ""),
                TextSize = 16,
                TextScaled = false,
                TextColor3 = Color3.fromRGB(255, 255, 255),
                TextWrapped = true,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTransparency = 1,
        })
        label.Parent = toast

        table.insert(activeToasts, toast)
        local myIndex = #activeToasts
        toast.Parent = container

        -- Slide + fade in from the right (0.25s Quart). Target Y mirrors what the
        -- UIListLayout computes (Top aligned, fixed stride) so they always agree.
        task.defer(function()
                if not toast.Parent then
                        return
                end
                local y = (myIndex - 1) * (TOAST_HEIGHT + TOAST_GAP)
                toast.Position = UDim2.fromOffset(SLIDE_IN_OFFSET, y)
                local inInfo = TweenInfo.new(0.25, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
                local slideTween = TweenService:Create(toast, inInfo, {
                        Position = UDim2.fromOffset(0, y),
                        BackgroundTransparency = 0.15,
                })
                local textTween = TweenService:Create(label, inInfo, { TextTransparency = 0 })
                local strokeTween = TweenService:Create(stroke, inInfo, { Transparency = 0.5 })
                slideTween:Play()
                textTween:Play()
                strokeTween:Play()
        end)

        task.delay(SHOW_TIME, function()
                FadeOut(toast, label, stroke)
        end)
end

return Notifications
