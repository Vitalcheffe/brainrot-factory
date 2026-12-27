--[[
        Brainrot Factory - Player data layer (DataStore backed)
        Server-authoritative cache keyed by Player; leaderstats mirror Cash/Rebirths.
        Persisted shape (INTERFACES.md): Cash, Rebirths, TotalCollected,
        Slots (10-nil array), Locks (10 booleans), Gamepasses.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Util = require(Shared:WaitForChild("Util"))

local DataManager = {}

local DATASTORE_NAME = "BrainrotFactory_v1"
local KEY_PREFIX = "p_"
local RETRIES = 3 -- retries per DataStore call
local MAX_LOAD_TRIES = 5 -- outer retry cap for the load loop
local SLOT_COUNT = 10 -- base slots per player (INTERFACES.md)

local store = nil -- DataStore handle, resolved lazily
local cache = {} -- [Player] = { Cash, Rebirths, TotalCollected, Slots, Locks, Gamepasses }
local listeners = {} -- OnCashChanged callbacks

local function getStore()
        if store then
                return store
        end
        local ok, result = pcall(function()
                return DataStoreService:GetDataStore(DATASTORE_NAME)
        end)
        if ok then
                store = result
                return store
        end
        warn("[DataManager] GetDataStore failed: " .. tostring(result))
        return nil
end

-- Fresh all-false lock array, one entry per base slot.
local function buildLocks()
        local locks = {}
        for i = 1, SLOT_COUNT do
                locks[i] = false
        end
        return locks
end

local function defaultData()
        return {
                Cash = Config.Economy.StartingCash,
                Rebirths = 0,
                TotalCollected = 0,
                Slots = {}, -- 10-nil array: only filled indices hold creatures
                Locks = buildLocks(),
                Gamepasses = { DoubleCash = false, VIP = false, SpeedBoost = false },
        }
end

-- GetAsync with retries. Returns (true, savedOrNil) on a clean call or (false, reason).
local function loadData(userId)
        local ds = getStore()
        if not ds then
                return false, "no datastore"
        end
        local key = KEY_PREFIX .. tostring(userId)
        for attempt = 1, RETRIES do
                local ok, result = pcall(function()
                        return ds:GetAsync(key)
                end)
                if ok then
                        return true, result
                end
                warn("[DataManager] GetAsync failed (attempt " .. attempt .. "/" .. RETRIES .. "): " .. tostring(result))
                if attempt < RETRIES then
                        task.wait(1)
                end
        end
        return false, "retries exhausted"
end

-- Normalizes one saved slot entry; nil when the entry must be dropped.
local function sanitizeSlot(entry)
        if typeof(entry) ~= "table" or typeof(entry.speciesId) ~= "string" then
                return nil
        end
        local mutation = entry.mutation
        if typeof(mutation) ~= "string" then
                mutation = "Normal"
        end
        return { speciesId = entry.speciesId, mutation = mutation }
end

-- Fills missing fields from defaults and sanitizes Slots/Locks so older
-- or partially-shaped saves load cleanly.
local function mergeData(saved)
        local data = defaultData()
        if typeof(saved) == "table" then
                if typeof(saved.Cash) == "number" then
                        data.Cash = saved.Cash
                end
                if typeof(saved.Rebirths) == "number" then
                        data.Rebirths = saved.Rebirths
                end
                if typeof(saved.TotalCollected) == "number" then
                        data.TotalCollected = saved.TotalCollected
                end
                -- Slots: sparse 10-nil array; non-table entries dropped, capped at 10.
                if typeof(saved.Slots) == "table" then
                        for i = 1, SLOT_COUNT do
                                data.Slots[i] = sanitizeSlot(saved.Slots[i])
                        end
                end
                -- Locks: always a 10-entry boolean array; invalid entries stay false.
                if typeof(saved.Locks) == "table" then
                        for i = 1, SLOT_COUNT do
                                if typeof(saved.Locks[i]) == "boolean" then
                                        data.Locks[i] = saved.Locks[i]
                                end
                        end
                end
                if typeof(saved.Gamepasses) == "table" then
                        for passName in pairs(data.Gamepasses) do
                                if typeof(saved.Gamepasses[passName]) == "boolean" then
                                        data.Gamepasses[passName] = saved.Gamepasses[passName]
                                end
                        end
                end
        end
        return data
end

local function setLeaderstat(player, statName, value)
        local leaderstats = player:FindFirstChild("leaderstats")
        if not leaderstats then
                return
        end
        local stat = leaderstats:FindFirstChild(statName)
        if stat then
                stat.Value = value
        end
end

local function fireCallbacks(player)
        for _, fn in ipairs(listeners) do
                local ok, err = pcall(fn, player)
                if not ok then
                        warn("[DataManager] OnCashChanged callback error: " .. tostring(err))
                end
        end
end

local function onboardPlayer(player)
        -- Load loop: retry until data is non-nil (max 5 tries).
        -- A clean nil means brand-new player (no saved data yet) and resolves to defaults at once.
        local data = nil
        for attempt = 1, MAX_LOAD_TRIES do
                local ok, saved = loadData(player.UserId)
                if ok then
                        data = mergeData(saved)
                        break
                end
                warn("[DataManager] Load failed for " .. player.Name .. " (attempt " .. attempt .. "/" .. MAX_LOAD_TRIES .. ")")
                if attempt < MAX_LOAD_TRIES then
                        task.wait(1)
                end
        end
        if not data then
                warn("[DataManager] Falling back to default data for " .. player.Name)
                data = defaultData()
        end
        if not player.Parent then
                return -- player left while loading
        end
        cache[player] = data

        local leaderstats = Instance.new("Folder")
        leaderstats.Name = "leaderstats"
        leaderstats.Parent = player

        local cashStat = Instance.new("IntValue")
        cashStat.Name = "Cash"
        cashStat.Value = data.Cash
        cashStat.Parent = leaderstats

        local rebirthStat = Instance.new("IntValue")
        rebirthStat.Name = "Rebirths"
        rebirthStat.Value = data.Rebirths
        rebirthStat.Parent = leaderstats
end

-- UpdateAsync with retries; only players still present in the cache are written.
function DataManager.SaveNow(player)
        local data = cache[player]
        if not data then
                return false
        end
        local ds = getStore()
        if not ds then
                return false
        end
        local payload = Util.DeepCopy(data) -- isolate the write from live cache edits
        local key = KEY_PREFIX .. tostring(player.UserId)
        for attempt = 1, RETRIES do
                local ok, err = pcall(function()
                        ds:UpdateAsync(key, function(old)
                                return payload
                        end)
                end)
                if ok then
                        return true
                end
                warn("[DataManager] UpdateAsync failed (attempt " .. attempt .. "/" .. RETRIES .. "): " .. tostring(err))
                if attempt < RETRIES then
                        task.wait(1)
                end
        end
        return false
end

function DataManager.GetData(player)
        return cache[player] -- nil while loading
end

function DataManager.OnCashChanged(fn)
        table.insert(listeners, fn)
end

-- Callers apply multipliers BEFORE calling. Returns the new total.
function DataManager.AddCash(player, amount, source)
        local data = cache[player]
        if not data then
                warn("[DataManager] AddCash: no data loaded for " .. player.Name)
                return nil
        end
        if typeof(amount) ~= "number" then
                warn("[DataManager] AddCash rejected non-number amount from " .. tostring(source))
                return data.Cash
        end
        -- Positive finite numbers only; NaN fails the math.abs equality check.
        if amount ~= math.abs(amount) or amount <= 0 or amount == math.huge then
                warn("[DataManager] AddCash rejected invalid amount (" .. tostring(amount) .. ") from " .. tostring(source))
                return data.Cash
        end
        data.Cash = data.Cash + amount
        data.TotalCollected = data.TotalCollected + amount
        setLeaderstat(player, "Cash", data.Cash)
        fireCallbacks(player)
        return data.Cash
end

function DataManager.SpendCash(player, amount)
        local data = cache[player]
        if not data then
                return false
        end
        if typeof(amount) ~= "number" or amount <= 0 or amount == math.huge or amount ~= math.abs(amount) then
                warn("[DataManager] SpendCash rejected invalid amount " .. tostring(amount))
                return false
        end
        if data.Cash < amount then
                return false
        end
        data.Cash = data.Cash - amount
        setLeaderstat(player, "Cash", data.Cash)
        fireCallbacks(player)
        return true
end

-- Rebirth: wipes cash, creatures and locks for the permanent x2 income tier.
function DataManager.ApplyRebirth(player)
        local data = cache[player]
        if not data then
                warn("[DataManager] ApplyRebirth: no data loaded for " .. player.Name)
                return false
        end
        data.Rebirths = data.Rebirths + 1
        data.Cash = 0 -- TotalCollected is intentionally kept
        data.Slots = {} -- creatures wiped by rebirth
        data.Locks = buildLocks() -- all locks reset to false
        setLeaderstat(player, "Cash", data.Cash)
        setLeaderstat(player, "Rebirths", data.Rebirths)
        fireCallbacks(player)
        return true
end

function DataManager.Init()
        Players.PlayerAdded:Connect(onboardPlayer)

        Players.PlayerRemoving:Connect(function(player)
                pcall(DataManager.SaveNow, player)
                cache[player] = nil
        end)

        -- Players who joined before Init ran.
        for _, player in ipairs(Players:GetPlayers()) do
                if not cache[player] then
                        task.spawn(onboardPlayer, player)
                end
        end

        -- Autosave loop.
        task.spawn(function()
                while true do
                        task.wait(Config.Economy.AutosaveInterval)
                        local snapshot = {}
                        for p in pairs(cache) do
                                table.insert(snapshot, p)
                        end
                        for _, p in ipairs(snapshot) do
                                if cache[p] then
                                        pcall(DataManager.SaveNow, p)
                                end
                        end
                end
        end)

        -- Flush all cached saves on shutdown; shorter wait in Studio so stop stays snappy.
        game:BindToClose(function()
                local snapshot = {}
                for p in pairs(cache) do
                        table.insert(snapshot, p)
                end
                for _, p in ipairs(snapshot) do
                        pcall(DataManager.SaveNow, p)
                end
                if RunService:IsStudio() then
                        task.wait(1)
                else
                        task.wait(3)
                end
        end)

        print("[DataManager] Ready - store '" .. DATASTORE_NAME .. "', autosave every "
                .. Config.Economy.AutosaveInterval .. "s, " .. SLOT_COUNT .. " slots + locks persisted")
end

return DataManager
