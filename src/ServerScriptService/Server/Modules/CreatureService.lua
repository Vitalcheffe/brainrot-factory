--[[
        Brainrot Factory - CreatureService
        Street construction, procedural creature models (no meshes), street
        spawn + walk loops and the touch-to-buy flow. Base/slot logic lives
        in BaseService; this module only consumes its exported functions.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Util = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Util"))

local RemoteService = require(script.Parent.RemoteService)
local DataManager = require(script.Parent:WaitForChild("DataManager"))
local BaseService = require(script.Parent:WaitForChild("BaseService"))

local CreatureService = {}

-- Live street creatures: { model, x, z, alive, busy, def }. Exported for the walk loop.
CreatureService.streetCreatures = {}
local streetCreatures = CreatureService.streetCreatures

local creaturesFolder = nil

-- Model front is -Z, so yaw +90 turns that front toward -X (the walk direction).
local WALK_ROTATION = CFrame.Angles(0, math.rad(90), 0)

local rarityCumulative = {} -- { { rarity = string, cum = number } }
local rarityTotal = 0

-- =====================================================================
-- Shared helpers
-- =====================================================================

-- Toast to one player (Fire is pcall-safe inside RemoteService).
local function notify(player, text, kind)
        RemoteService.Fire(player, Config.Remotes.RE_Notify, { text = text, kind = kind })
end

-- Resolves the player behind a touching part: direct character part, or a
-- part nested inside an accessory/tool worn by the character.
local function hitToPlayer(hitPart)
        if typeof(hitPart) ~= "Instance" or hitPart.Parent == nil then
                return nil
        end
        local player = Players:GetPlayerFromCharacter(hitPart.Parent)
        if player ~= nil then
                return player
        end
        local model = hitPart:FindFirstAncestorOfClass("Model")
        local hops = 0
        while model ~= nil and hops < 5 do
                player = Players:GetPlayerFromCharacter(model)
                if player ~= nil then
                        return player
                end
                model = model:FindFirstAncestorOfClass("Model")
                hops = hops + 1
        end
        return nil
end

-- Mutation roll at acquisition: Or 5% / Diamant 1% / Arc-en-ciel 0.2%, else Normal.
local function rollMutation()
        local r = math.random()
        local acc = 0
        for _, m in ipairs(Config.Mutations) do
                acc = acc + m.chance
                if r < acc then
                        return m.id
                end
        end
        return "Normal"
end

-- Cumulative rarity weights, built once in Init (sorted for a stable fallback).
local function buildRarityTable()
        rarityCumulative = {}
        rarityTotal = 0
        for rarity, weight in pairs(Config.RarityWeights) do
                rarityTotal = rarityTotal + weight
                table.insert(rarityCumulative, { rarity = rarity, cum = rarityTotal })
        end
        table.sort(rarityCumulative, function(a, b)
                return a.cum < b.cum
        end)
end

local function pickRarity()
        if rarityTotal <= 0 or #rarityCumulative == 0 then
                return nil
        end
        local r = math.random() * rarityTotal
        for _, entry in ipairs(rarityCumulative) do
                if r <= entry.cum then
                        return entry.rarity
                end
        end
        return rarityCumulative[#rarityCumulative].rarity
end

-- =====================================================================
-- Street construction
-- =====================================================================

local function makeStreetPart(name, size, cf, color, material, canCollide)
        local part = Util.Make("Part", {
                Name = name,
                Anchored = true,
                CanCollide = canCollide,
                TopSurface = Enum.SurfaceType.Smooth,
                BottomSurface = Enum.SurfaceType.Smooth,
                Size = size,
                CFrame = cf,
                Color = color,
                Material = material,
        })
        return part
end

-- Big floating sign attached to a street part.
local function makeSign(part, text, color, size, offset, maxDistance)
        local gui = Util.Make("BillboardGui", {
                Name = "Sign" .. text,
                Size = size,
                AlwaysOnTop = false,
                MaxDistance = maxDistance,
                StudsOffset = offset,
                Adornee = part,
        })
        gui.Parent = part
        local label = Util.Make("TextLabel", {
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 1, 0),
                Font = Enum.Font.GothamBlack,
                Text = text,
                TextColor3 = color,
                TextScaled = true,
                TextStrokeTransparency = 0,
        })
        label.Parent = gui
        return gui
end

-- Floor + neon edges + spawn arch + despawn strip + dashed center line.
local function buildStreet(parent)
        local halfWidth = Config.Game.StreetWidth / 2
        local spawnX = Config.Game.SpawnX
        local despawnX = Config.Game.DespawnX

        -- Floor: top surface exactly at y = 0 so feet land on the ground.
        local floor = makeStreetPart(
                "StreetFloor",
                Vector3.new(Config.Game.StreetLength, 1, Config.Game.StreetWidth),
                CFrame.new(0, -0.5, 0),
                Config.Theme.Street,
                Enum.Material.Asphalt,
                true
        )
        floor.Parent = parent

        -- Neon edge strips along z = -7 / +7.
        for _, side in ipairs({ 1, -1 }) do
                local strip = makeStreetPart(
                        "EdgeStrip" .. tostring(side),
                        Vector3.new(Config.Game.StreetLength, 0.2, 0.4),
                        CFrame.new(0, 0.1, side * halfWidth),
                        Config.Theme.StreetLine,
                        Enum.Material.Neon,
                        false
                )
                strip.Parent = parent
        end

        -- Spawn arch at the +X end: two pillars + top beam + SPAWN sign.
        local pillarN = makeStreetPart(
                "SpawnPillarN",
                Vector3.new(0.8, 8, 0.8),
                CFrame.new(spawnX, 4, -halfWidth),
                Config.Theme.Portal,
                Enum.Material.Neon,
                true
        )
        pillarN.Parent = parent
        local pillarS = makeStreetPart(
                "SpawnPillarS",
                Vector3.new(0.8, 8, 0.8),
                CFrame.new(spawnX, 4, halfWidth),
                Config.Theme.Portal,
                Enum.Material.Neon,
                true
        )
        pillarS.Parent = parent
        local beam = makeStreetPart(
                "SpawnBeam",
                Vector3.new(0.8, 0.8, halfWidth * 2 + 0.8),
                CFrame.new(spawnX, 8.4, 0),
                Config.Theme.Portal,
                Enum.Material.Neon,
                true
        )
        beam.Parent = parent
        makeSign(beam, "SPAWN", Config.Theme.Portal, UDim2.new(10, 0, 3, 0), Vector3.new(0, 2.5, 0), 300)

        -- Despawn zone strip at the -X end + SORTIE sign.
        local despawn = makeStreetPart(
                "DespawnZone",
                Vector3.new(4, 0.3, Config.Game.StreetWidth),
                CFrame.new(despawnX, 0.15, 0),
                Config.Theme.Despawn,
                Enum.Material.Neon,
                false
        )
        despawn.Parent = parent
        makeSign(despawn, "SORTIE", Config.Theme.Despawn, UDim2.new(8, 0, 2, 0), Vector3.new(0, 3, 0), 300)

        -- Dashed center line: 20 dashes every 10 studs along x.
        local dashColor = Config.Theme.StreetLine:Lerp(Color3.new(0, 0, 0), 0.5)
        local dashCount = 20
        local dashStep = 10
        local firstX = despawnX + dashStep / 2
        for i = 0, dashCount - 1 do
                local dash = makeStreetPart(
                        "CenterDash" .. tostring(i + 1),
                        Vector3.new(2, 0.2, 0.5),
                        CFrame.new(firstX + i * dashStep, 0.1, 0),
                        dashColor,
                        Enum.Material.Neon,
                        false
                )
                dash.Parent = parent
        end
end

-- =====================================================================
-- Creature model builder (procedural, no meshes)
-- =====================================================================

-- One billboard text line inside the creature billboard.
local function makeBillboardLine(parent, order, heightShare, text, color)
        local label = Util.Make("TextLabel", {
                Name = "Line" .. tostring(order),
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, heightShare, 0),
                Font = Enum.Font.GothamBold,
                Text = text,
                TextColor3 = color,
                TextScaled = true,
                TextStrokeTransparency = 0.4,
                LayoutOrder = order,
        })
        label.Parent = parent
        return label
end

-- Builds a creature around the origin with FEET at y = 0 (model pivot sits at
-- ground level), so PivotTo(CFrame.new(x, 0, z)) places it on the street/slot.
function CreatureService.BuildCreatureModel(speciesId, forSlot, mutation)
        local def = Config.GetSpecies(speciesId)
        if def == nil then
                warn("[CreatureService] BuildCreatureModel: unknown species '" .. tostring(speciesId) .. "'")
                return nil
        end

        local mutationColor = nil
        if mutation ~= nil and mutation ~= "Normal" then
                mutationColor = Config.MutationColors[mutation]
        end

        local model = Instance.new("Model")
        model.Name = def.name

        local function makePart(name, size, cf, color, material)
                local part = Util.Make("Part", {
                        Name = name,
                        Anchored = true,
                        CanCollide = false,
                        TopSurface = Enum.SurfaceType.Smooth,
                        BottomSurface = Enum.SurfaceType.Smooth,
                        Size = size,
                        CFrame = cf,
                        Color = color,
                        Material = material or Enum.Material.SmoothPlastic,
                })
                part.Parent = model
                return part
        end

        -- Body: torso 1..3, head 3..4.5, legs 0..1 (total height ~4.5).
        local torso = makePart("Torso", Vector3.new(2, 2, 2), CFrame.new(0, 2, 0), def.bodyColor)
        makePart("Head", Vector3.new(1.5, 1.5, 1.5), CFrame.new(0, 3.75, -0.2), def.headColor)
        makePart("EyeL", Vector3.new(0.25, 0.25, 0.25), CFrame.new(-0.3, 3.9, -0.95), Color3.fromRGB(255, 255, 255), Enum.Material.Neon)
        makePart("EyeR", Vector3.new(0.25, 0.25, 0.25), CFrame.new(0.3, 3.9, -0.95), Color3.fromRGB(255, 255, 255), Enum.Material.Neon)
        makePart("LegL", Vector3.new(0.9, 1, 0.9), CFrame.new(-0.55, 0.5, 0), def.bodyColor)
        makePart("LegR", Vector3.new(0.9, 1, 0.9), CFrame.new(0.55, 0.5, 0), def.bodyColor)

        -- Rarity ring: 4 thin neon bars around the feet.
        local ringColor = Config.RarityColors[def.rarity]
        if ringColor == nil then
                ringColor = Color3.fromRGB(255, 255, 255)
        end
        makePart("RingN", Vector3.new(1.6, 0.15, 0.15), CFrame.new(0, 0.075, -0.8), ringColor, Enum.Material.Neon)
        makePart("RingS", Vector3.new(1.6, 0.15, 0.15), CFrame.new(0, 0.075, 0.8), ringColor, Enum.Material.Neon)
        makePart("RingW", Vector3.new(0.15, 0.15, 1.6), CFrame.new(-0.8, 0.075, 0), ringColor, Enum.Material.Neon)
        makePart("RingE", Vector3.new(0.15, 0.15, 1.6), CFrame.new(0.8, 0.075, 0), ringColor, Enum.Material.Neon)

        -- Accessory, one of four procedural shapes.
        local accent = Config.Theme.Cash
        if def.accessory == "cone" then
                makePart("ConeBase", Vector3.new(1.4, 0.5, 1.4), CFrame.new(0, 4.75, -0.2), accent, Enum.Material.Neon)
                makePart("ConeMid", Vector3.new(1, 0.5, 1), CFrame.new(0, 5.25, -0.2), accent, Enum.Material.Neon)
                makePart("ConeTip", Vector3.new(0.6, 0.5, 0.6), CFrame.new(0, 5.75, -0.2), accent, Enum.Material.Neon)
        elseif def.accessory == "antenna" then
                makePart("AntennaStick", Vector3.new(0.2, 1.2, 0.2), CFrame.new(0, 5.1, -0.2), accent)
                makePart("AntennaBall", Vector3.new(0.4, 0.4, 0.4), CFrame.new(0, 5.9, -0.2), accent, Enum.Material.Neon)
        elseif def.accessory == "wings" then
                local wingL = CFrame.new(-1.1, 2.2, 0.95) * CFrame.Angles(0, math.rad(30), 0)
                local wingR = CFrame.new(1.1, 2.2, 0.95) * CFrame.Angles(0, math.rad(-30), 0)
                makePart("WingL", Vector3.new(1.6, 0.8, 0.15), wingL, def.headColor)
                makePart("WingR", Vector3.new(1.6, 0.8, 0.15), wingR, def.headColor)
        elseif def.accessory == "crown" then
                makePart("CrownSpikeL", Vector3.new(0.3, 0.9, 0.3), CFrame.new(-0.45, 4.95, -0.2), accent, Enum.Material.Neon)
                makePart("CrownSpikeM", Vector3.new(0.3, 0.9, 0.3), CFrame.new(0, 4.95, -0.2), accent, Enum.Material.Neon)
                makePart("CrownSpikeR", Vector3.new(0.3, 0.9, 0.3), CFrame.new(0.45, 4.95, -0.2), accent, Enum.Material.Neon)
        end

        -- Billboard: name + price (street) or income + sell tag (slot).
        local sellValue = math.floor(def.price * Config.GetMutationMult(mutation) * Config.Economy.SellRatio)
        local rarityColor = Config.RarityColors[def.rarity]
        if rarityColor == nil then
                rarityColor = Color3.fromRGB(255, 255, 255)
        end

        local lines = {}
        table.insert(lines, { text = def.name, color = rarityColor })
        if forSlot then
                table.insert(lines, { text = "$" .. Util.FormatNumber(def.income) .. "/s", color = Config.Theme.Cash })
                table.insert(lines, { text = "VENDE $" .. Util.FormatNumber(sellValue), color = Color3.fromRGB(235, 235, 235) })
        else
                table.insert(lines, { text = "$" .. Util.FormatNumber(def.price) .. "  ($" .. Util.FormatNumber(def.income) .. "/s)", color = Config.Theme.Cash })
        end
        if mutationColor ~= nil then
                table.insert(lines, { text = "MUTATION: " .. tostring(mutation), color = mutationColor })
        end

        local billboard = Util.Make("BillboardGui", {
                Name = "CreatureBillboard",
                Size = UDim2.new(8, 0, 3, 0),
                AlwaysOnTop = false,
                MaxDistance = 120,
                StudsOffset = Vector3.new(0, 4.8, 0),
                Adornee = torso,
        })
        billboard.Parent = torso

        local linesFrame = Util.Make("Frame", {
                Name = "Lines",
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 1, 0),
        })
        linesFrame.Parent = billboard
        Util.Make("UIListLayout", {
                FillDirection = Enum.FillDirection.Vertical,
                SortOrder = Enum.SortOrder.LayoutOrder,
        }).Parent = linesFrame

        local heightShare = 1 / #lines
        for order, line in ipairs(lines) do
                makeBillboardLine(linesFrame, order, heightShare, line.text, line.color)
        end

        -- Mutation tint: recolor every part of the model.
        if mutationColor ~= nil then
                for _, inst in ipairs(model:GetDescendants()) do
                        if inst:IsA("BasePart") then
                                inst.Color = mutationColor
                        end
                end
        end

        model.PrimaryPart = torso
        model.PivotOffset = CFrame.new(0, -2, 0) -- pivot at ground level between the feet
        return model
end

-- =====================================================================
-- Touch-to-buy (street creatures only)
-- =====================================================================

local function onStreetCreatureTouched(otherPart, entry, def)
        if entry == nil or entry.alive ~= true or entry.busy == true then
                return
        end
        if entry.model == nil or entry.model.Parent == nil then
                entry.alive = false
                return
        end
        local player = hitToPlayer(otherPart)
        if player == nil then
                return
        end
        if not RemoteService.Throttled(player, "buy", 0.3) then
                return
        end

        -- Must own a base.
        local okBase, base = pcall(function()
                return BaseService.GetBaseByOwner(player)
        end)
        if not okBase then
                warn("[CreatureService] GetBaseByOwner failed: " .. tostring(base))
                return
        end
        if base == nil then
                if RemoteService.Throttled(player, "needbase", 3) then
                        notify(player, "Claim une base avant d'acheter!", "error")
                end
                return
        end

        -- Base must have an empty slot (locked slots still fillable by the owner).
        local okSlot, emptySlot = pcall(function()
                return BaseService.FindEmptySlot(base)
        end)
        if not okSlot then
                warn("[CreatureService] FindEmptySlot failed: " .. tostring(emptySlot))
                return
        end
        if emptySlot == nil then
                notify(player, "Base pleine! Vends une creature.", "error")
                return
        end

        -- Cash check.
        local price = def.price
        local spent = false
        local okSpend = pcall(function()
                spent = DataManager.SpendCash(player, price)
        end)
        if not okSpend then
                warn("[CreatureService] SpendCash failed for " .. tostring(player))
                return
        end
        if spent ~= true then
                if RemoteService.Throttled(player, "poor", 1.5) then
                        notify(player, "Pas assez de cash ($" .. Util.FormatNumber(price) .. ")", "error")
                end
                return
        end

        -- Commit: block overlapping touches while the slot is being filled.
        entry.busy = true

        local mutation = rollMutation()
        local placed = nil
        local okPlace, placeErr = pcall(function()
                placed = BaseService.PlaceCreature(player, def.id, mutation)
        end)
        if not okPlace or placed == nil then
                entry.busy = false
                if not okPlace then
                        warn("[CreatureService] PlaceCreature failed: " .. tostring(placeErr))
                end
                pcall(function()
                        DataManager.AddCash(player, price, "refund")
                end)
                notify(player, "Base pleine! Vends une creature.", "error")
                return
        end

        -- Sold: retire the street model (the walk loop reaps the entry).
        entry.alive = false
        entry.busy = false
        pcall(function()
                entry.model:Destroy()
        end)

        local message = def.name .. " achete!"
        if mutation ~= "Normal" then
                message = message .. " - MUTATION " .. mutation .. "!"
        end
        notify(player, message, "success")

        pcall(function()
                BaseService.FireStats(player)
        end)
end

-- =====================================================================
-- Spawn + walk loops
-- =====================================================================

-- Builds and registers one street creature at the spawn arch.
local function spawnStreetCreature()
        local rarity = pickRarity()
        if rarity == nil then
                return
        end
        local pool = Config.SpeciesByRarity[rarity]
        if pool == nil or #pool == 0 then
                return
        end
        local speciesId = pool[math.random(1, #pool)]
        local def = Config.GetSpecies(speciesId)
        if def == nil then
                return
        end
        local model = CreatureService.BuildCreatureModel(speciesId, false)
        if model == nil then
                return
        end
        model.Parent = creaturesFolder

        local lane = math.random() * 8 - 4 -- z in -4..4
        local startX = Config.Game.SpawnX - 3
        local entry = { model = model, x = startX, z = lane, alive = true, busy = false, def = def }
        table.insert(streetCreatures, entry)
        model:PivotTo(CFrame.new(startX, 0, lane) * WALK_ROTATION)

        -- Touch-buy wiring on the torso (PrimaryPart).
        local torso = model.PrimaryPart
        if torso ~= nil then
                torso.Touched:Connect(function(otherPart)
                        onStreetCreatureTouched(otherPart, entry, def)
                end)
        end
end

function CreatureService.Init()
        buildRarityTable()

        local folder = Instance.new("Folder")
        folder.Name = "Street"
        folder.Parent = Workspace

        creaturesFolder = Instance.new("Folder")
        creaturesFolder.Name = "StreetCreatures"
        creaturesFolder.Parent = folder

        buildStreet(folder)

        -- Spawn loop: one creature per interval, capped by MaxStreetCreatures.
        task.spawn(function()
                while true do
                        task.wait(Config.Economy.SpawnInterval)
                        if #streetCreatures < Config.Game.MaxStreetCreatures then
                                spawnStreetCreature()
                        end
                end
        end)

        -- Walk loop: one global Heartbeat moving every creature toward -X.
        local walkSpeed = Config.Game.WalkSpeed
        local despawnX = Config.Game.DespawnX
        RunService.Heartbeat:Connect(function(dt)
                local now = os.clock()
                local i = 1
                while i <= #streetCreatures do
                        local entry = streetCreatures[i]
                        if entry.alive ~= true or entry.model == nil or entry.model.Parent == nil then
                                entry.alive = false
                                table.remove(streetCreatures, i)
                        else
                                entry.x = entry.x - walkSpeed * dt
                                if entry.x <= despawnX then
                                        entry.alive = false
                                        pcall(function()
                                                entry.model:Destroy()
                                        end)
                                        table.remove(streetCreatures, i)
                                else
                                        local bob = 0.05 * math.sin(now * 6)
                                        local moved = pcall(function()
                                                entry.model:PivotTo(CFrame.new(entry.x, bob, entry.z) * WALK_ROTATION)
                                        end)
                                        if moved then
                                                i = i + 1
                                        else
                                                entry.alive = false
                                                table.remove(streetCreatures, i)
                                        end
                                end
                        end
                end
        end)

        print("[CreatureService] Ready - street " .. Config.Game.StreetLength .. "x" .. Config.Game.StreetWidth
                .. ", spawn every " .. Config.Economy.SpawnInterval .. "s, max " .. Config.Game.MaxStreetCreatures .. " street creatures")
end

-- Species definition lookup (Config.Species entry or nil).
function CreatureService.GetSpeciesDef(speciesId)
        return Config.GetSpecies(speciesId)
end

return CreatureService
