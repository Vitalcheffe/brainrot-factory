--[[
        Brainrot Factory - BaseService
        Builds the 8 procedural bases around the street and owns the core tycoon
        loop: claim, slot placement, income, locks, shields, selling, rebirth,
        stats push and base release. Everything procedural (Util.Make only).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Util = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Util"))

local RemoteService = require(script.Parent.RemoteService)
local DataManager = require(script.Parent:WaitForChild("DataManager"))

local BaseService = {}

-- ============================================================
-- CONSTANTS (layout facts from INTERFACES.md not covered by Config)
-- ============================================================
local SLOT_COUNT = 10 -- creature slots per base
local SLOT_COLS = 5 -- 2 rows x 5 columns of slot pads
local SLOT_ROWS = 2
local SLOT_COL_X = { -20, -10, 0, 10, 20 } -- spread across the base width
local SLOT_ROW_Z = { 18, 6 } -- street-side half, scaled by street direction
local WALL_HEIGHT = 12
local SIGN_X = -24 -- back-left corner (relative to base center)
local SIGN_Z = 25
local SHIELD_PAD_X = -12 -- near the sign
local SHIELD_PAD_Z = 22
local CLAIM_PAD_Z = 26 -- street-side edge center
local CREATURE_LIFT = 3 -- first-guess pivot height above the pad, then bbox-dropped

-- ============================================================
-- STATE
-- ============================================================
local bases = {} -- [baseIndex] = base table
local basesByOwner = {} -- [Player] = base table
local basesFolder = nil

local statsLast = {} -- [Player] = last stats fire os.clock()
local statsPending = {} -- [Player] = true while a delayed fire is scheduled

-- ============================================================
-- LAZY SIBLING MODULE ACCESS
-- BaseService <-> CreatureService / StealService reference each other, so
-- these requires are resolved lazily (pcall'd) instead of at load time.
-- ============================================================
local creatureService = nil
local stealService = nil

local function getCreatureService()
	if creatureService ~= nil then
		return creatureService
	end
	local ok, module = pcall(function()
		return require(script.Parent.CreatureService)
	end)
	if ok and type(module) == "table" then
		creatureService = module
		return module
	end
	return nil
end

local function getStealService()
	if stealService ~= nil then
		return stealService
	end
	local ok, module = pcall(function()
		return require(script.Parent.StealService)
	end)
	if ok and type(module) == "table" then
		stealService = module
		return module
	end
	return nil
end

-- ============================================================
-- SMALL HELPERS
-- ============================================================

-- Resolves the player behind a touched part (character or accessory part).
local function hitToPlayer(hit)
	if hit == nil then
		return nil
	end
	local parent = hit.Parent
	if parent == nil then
		return nil
	end
	local player = Players:GetPlayerFromCharacter(parent)
	if player ~= nil then
		return player
	end
	if parent.Parent ~= nil then
		player = Players:GetPlayerFromCharacter(parent.Parent)
	end
	return player
end

local function notify(player, text, kind)
	RemoteService.Fire(player, Config.Remotes.RE_Notify, { text = text, kind = kind })
end

-- Stacked text billboard above a pad part.
local function makeBillboard(parent, lines, offsetY, width, height)
	local billboard = Util.Make("BillboardGui", {
		Name = "PadBillboard",
		Parent = parent,
		AlwaysOnTop = true,
		MaxDistance = 90,
		LightInfluence = 0,
		Size = UDim2.new(0, width, 0, height),
		StudsOffset = Vector3.new(0, offsetY, 0),
	})
	local count = #lines
	for idx, line in ipairs(lines) do
		Util.Make("TextLabel", {
			Name = "Line" .. tostring(idx),
			Parent = billboard,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Size = UDim2.new(1, 0, 1 / count, 0),
			Position = UDim2.new(0, 0, (idx - 1) / count, 0),
			Font = line.font or Enum.Font.GothamBold,
			Text = line.text,
			TextScaled = true,
			TextColor3 = line.color or Color3.new(1, 1, 1),
		})
	end
	return billboard
end

-- Lock price for a slot index (1-based): LockBaseCost * LockGrowth^slotIndex.
local function lockCost(slotIndex)
	return math.floor(Config.Economy.LockBaseCost * (Config.Economy.LockGrowth ^ slotIndex))
end

-- ============================================================
-- INCOME MATH + SIGN
-- ============================================================

-- income/sec of one base: sum(speciesIncome * mutationMult) * 2^Rebirths * passMult.
local function computeIncome(base, data)
	local total = 0
	for i = 1, SLOT_COUNT do
		local slot = base.slots[i]
		if slot ~= nil and slot.creature ~= nil then
			local def = Config.GetSpecies(slot.creature.speciesId)
			if def ~= nil then
				total = total + def.income * Config.GetMutationMult(slot.creature.mutation)
			end
		end
	end
	local rebirthMult = 2 ^ (data.Rebirths or 0)
	local passMult = 1
	if data.Gamepasses ~= nil then
		if data.Gamepasses.DoubleCash == true then
			passMult = passMult * Config.DoubleCashMultiplier
		end
		if data.Gamepasses.VIP == true then
			passMult = passMult * Config.VIPCashMultiplier
		end
	end
	return total * rebirthMult * passMult
end

local function setSignIncome(base, income)
	if base.signIncomeLabel ~= nil then
		base.signIncomeLabel.Text = "income: $" .. Util.FormatNumber(income) .. "/s"
	end
end

-- Recomputes the live income label from the owner's current data.
local function refreshSign(base)
	local income = 0
	local owner = base.owner
	if owner ~= nil then
		local data = DataManager.GetData(owner)
		if data ~= nil then
			income = computeIncome(base, data)
		end
	end
	setSignIncome(base, income)
end

-- ============================================================
-- CAGE BARS (slot locks)
-- ============================================================

-- 4 vertical neon bars around a locked slot pad.
local function buildCageBars(base, slotIndex)
	local slot = base.slots[slotIndex]
	if slot == nil or slot.cageParts == nil then
		return
	end
	for _, part in ipairs(slot.cageParts) do
		part:Destroy()
	end
	slot.cageParts = {}
	local pad = slot.pad
	if pad == nil then
		return
	end
	local center = pad.Position
	local specs = {
		{ size = Vector3.new(6, 6, 0.3), offset = Vector3.new(0, 3, 3) },
		{ size = Vector3.new(6, 6, 0.3), offset = Vector3.new(0, 3, -3) },
		{ size = Vector3.new(0.3, 6, 6), offset = Vector3.new(3, 3, 0) },
		{ size = Vector3.new(0.3, 6, 6), offset = Vector3.new(-3, 3, 0) },
	}
	for _, spec in ipairs(specs) do
		local bar = Util.Make("Part", {
			Name = "CageBar_" .. tostring(slotIndex),
			Parent = base.folder,
			Anchored = true,
			Size = spec.size,
			Position = center + spec.offset,
			Color = Config.Theme.Lock,
			Material = Enum.Material.Neon,
		})
		table.insert(slot.cageParts, bar)
	end
end

-- ============================================================
-- SELL + STEAL DISPATCH (one Touched per placed creature)
-- ============================================================

local function dispatchSteal(player, base, slotIndex)
	local steal = getStealService()
	if steal == nil then
		return
	end
	local ok, err = pcall(function()
		steal.TrySteal(player, base, slotIndex)
	end)
	if not ok then
		warn("[BaseService] TrySteal dispatch failed: " .. tostring(err))
	end
end

local function sellCreature(base, slotIndex, player)
	local slot = base.slots[slotIndex]
	if slot == nil or slot.creature == nil then
		return
	end
	local creature = slot.creature
	local def = Config.GetSpecies(creature.speciesId)
	if def == nil then
		BaseService.RemoveCreature(base, slotIndex)
		return
	end
	local sellValue = math.floor(def.price * Config.GetMutationMult(creature.mutation) * Config.Economy.SellRatio)
	BaseService.RemoveCreature(base, slotIndex)
	DataManager.AddCash(player, sellValue, "sell")
	notify(player, "Vendu $" .. Util.FormatNumber(sellValue) .. "!", "success")
	BaseService.FireStats(player)
end

-- ONE Touched per creature: owner = sell, non-owner = steal attempt.
local function wireCreatureTouch(base, slotIndex, model)
	local torso = model.PrimaryPart
	if torso == nil then
		torso = model:FindFirstChild("Torso", true)
	end
	if torso == nil or not torso:IsA("BasePart") then
		return
	end
	torso.Touched:Connect(function(hit)
		local player = hitToPlayer(hit)
		if player == nil then
			return
		end
		if not base.claimed or base.owner == nil then
			return
		end
		local slot = base.slots[slotIndex]
		if slot == nil or slot.creature == nil or slot.creature.model ~= model then
			return
		end
		if player == base.owner then
			-- owner touch = sell (blocked while carrying a stolen creature)
			local carrying = false
			local steal = getStealService()
			if steal ~= nil then
				pcall(function()
					carrying = (steal.GetCarried(player) ~= nil)
				end)
			end
			if not carrying then
				sellCreature(base, slotIndex, player)
			end
			return
		end
		-- non-owner touch = steal (StealService validates everything)
		dispatchSteal(player, base, slotIndex)
	end)
end

-- ============================================================
-- CREATURE PLACEMENT
-- ============================================================

-- Stands a creature model on its slot pad facing the street. The pivot is
-- dropped onto the pad via the model bounding box so any internal layout works.
local function placeCreatureModel(base, slotIndex, model)
	local slot = base.slots[slotIndex]
	if slot == nil or slot.pad == nil then
		return
	end
	local pad = slot.pad
	local yaw = (base.center.Z > 0) and 0 or math.pi
	local padTop = pad.Position + Vector3.new(0, pad.Size.Y / 2 + CREATURE_LIFT - 1, 0)
	model:PivotTo(CFrame.new(padTop) * CFrame.Angles(0, yaw, 0))
	local ok, bbCF, bbSize = pcall(model.GetBoundingBox, model)
	if ok and bbCF ~= nil and bbSize ~= nil then
		local shift = (pad.Position.Y + pad.Size.Y / 2) - (bbCF.Position.Y - bbSize.Y / 2)
		model:PivotTo(model:GetPivot() * CFrame.new(0, shift, 0))
	end
end

-- Builds + registers a creature on a specific slot; persists when asked.
local function placeCreatureAt(base, slotIndex, speciesId, mutation, persist)
	local slot = base.slots[slotIndex]
	if slot == nil then
		return nil
	end
	local creatureModule = getCreatureService()
	if creatureModule == nil then
		return nil
	end
	local ok, model = pcall(function()
		return creatureModule.BuildCreatureModel(speciesId, true, mutation)
	end)
	if not ok or model == nil then
		return nil
	end
	model.Name = "Creature_" .. tostring(slotIndex)
	model.Parent = base.folder
	placeCreatureModel(base, slotIndex, model)
	local income = 0
	local def = Config.GetSpecies(speciesId)
	if def ~= nil then
		income = def.income * Config.GetMutationMult(mutation)
	end
	slot.creature = {
		model = model,
		speciesId = speciesId,
		mutation = mutation,
		income = income,
	}
	wireCreatureTouch(base, slotIndex, model)
	if persist then
		local data = DataManager.GetData(base.owner)
		if data ~= nil then
			if data.Slots == nil then
				data.Slots = {}
			end
			data.Slots[slotIndex] = { speciesId = speciesId, mutation = mutation }
		end
	end
	return slotIndex
end

-- ============================================================
-- INCOME LOOP (per claimed base, generation-guarded)
-- ============================================================
local function startIncomeLoop(base)
	local gen = base.gen
	task.spawn(function()
		while base.claimed and base.gen == gen do
			task.wait(1)
			if not base.claimed or base.gen ~= gen then
				break
			end
			local owner = base.owner
			if owner == nil or owner.Parent == nil then
				break
			end
			local data = DataManager.GetData(owner)
			if data ~= nil then
				local income = computeIncome(base, data)
				if income > 0 then
					DataManager.AddCash(owner, income, "base")
				end
				setSignIncome(base, income)
			end
		end
	end)
end

-- ============================================================
-- CLAIM
-- ============================================================
local function tryClaim(player, base)
	-- wait for player data (max 10s), bail if the player leaves
	local data = DataManager.GetData(player)
	local elapsed = 0
	while data == nil and elapsed < 10 do
		if player.Parent == nil then
			return
		end
		task.wait(0.25)
		elapsed = elapsed + 0.25
		data = DataManager.GetData(player)
	end
	if data == nil or player.Parent == nil then
		return
	end
	if basesByOwner[player] ~= nil then
		notify(player, "Tu as deja une base.", "info")
		return
	end
	if base.claimed or base.owner ~= nil then
		return
	end
	-- assign ownership
	base.owner = player
	base.claimed = true
	basesByOwner[player] = base
	base.shieldedUntil = 0
	base.lastShield = 0
	if base.claimPad ~= nil then
		base.claimPad:Destroy()
		base.claimPad = nil
	end
	if base.signOwnerLabel ~= nil then
		base.signOwnerLabel.Text = "Owner: " .. player.DisplayName
		if data.Gamepasses ~= nil and data.Gamepasses.VIP == true then
			base.signOwnerLabel.TextColor3 = Config.Theme.Cash
		end
	end
	-- restore persisted creatures
	for i = 1, SLOT_COUNT do
		local entry = nil
		if data.Slots ~= nil then
			entry = data.Slots[i]
		end
		if entry ~= nil and entry.speciesId ~= nil then
			placeCreatureAt(base, i, entry.speciesId, entry.mutation, false)
		end
	end
	-- restore persisted locks
	for i = 1, SLOT_COUNT do
		local lockedFlag = false
		if data.Locks ~= nil and data.Locks[i] == true then
			lockedFlag = true
		end
		if lockedFlag then
			base.slots[i].locked = true
			buildCageBars(base, i)
		end
	end
	refreshSign(base)
	-- income loop
	base.gen = base.gen + 1
	startIncomeLoop(base)
	-- remotes
	RemoteService.Fire(player, Config.Remotes.RE_PlotUpdated, { type = "claimed" })
	notify(player, "Base claim! Les creatures generent du cash.", "success")
	BaseService.FireStats(player)
end

-- ============================================================
-- LOCK PURCHASE
-- ============================================================
local function purchaseLock(player, base, slotIndex)
	local slot = base.slots[slotIndex]
	if slot == nil then
		return
	end
	local data = DataManager.GetData(player)
	if data == nil then
		return
	end
	if slot.locked then
		notify(player, "Slot " .. tostring(slotIndex) .. " deja verrouille.", "info")
		return
	end
	local cost = lockCost(slotIndex)
	local spent = DataManager.SpendCash(player, cost)
	if spent ~= true then
		notify(player, "Il te faut $" .. Util.FormatNumber(cost) .. " pour verrouiller.", "error")
		return
	end
	slot.locked = true
	if data.Locks == nil then
		data.Locks = {}
	end
	data.Locks[slotIndex] = true
	buildCageBars(base, slotIndex)
	notify(player, "Slot " .. tostring(slotIndex) .. " verrouille!", "success")
	BaseService.FireStats(player)
end

-- ============================================================
-- SHIELD PURCHASE
-- ============================================================
local function purchaseShield(player, base)
	local data = DataManager.GetData(player)
	if data == nil then
		return
	end
	local now = os.clock()
	if now < base.shieldedUntil then
		notify(player, "Bouclier deja actif.", "info")
		return
	end
	if now < base.lastShield + Config.Economy.ShieldCooldown then
		notify(player, "Bouclier en recharge.", "info")
		return
	end
	local spent = DataManager.SpendCash(player, Config.Economy.ShieldCost)
	if spent ~= true then
		notify(player, "Il te faut $" .. Util.FormatNumber(Config.Economy.ShieldCost) .. " pour le bouclier.", "error")
		return
	end
	base.shieldedUntil = now + Config.Economy.ShieldDuration
	base.lastShield = now
	-- transparent neon sphere over the base for the duration
	local bubble = Util.Make("Part", {
		Name = "ShieldBubble",
		Parent = base.folder,
		Anchored = true,
		CanCollide = false,
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(70, 70, 70),
		Position = Vector3.new(base.center.X, 20, base.center.Z),
		Transparency = 0.55,
		Color = Config.Theme.Shield,
		Material = Enum.Material.Neon,
	})
	task.delay(Config.Economy.ShieldDuration, function()
		if bubble ~= nil and bubble.Parent ~= nil then
			bubble:Destroy()
		end
	end)
	notify(player, "Bouclier " .. tostring(Config.Economy.ShieldDuration) .. "s!", "success")
	BaseService.FireStats(player)
end

-- ============================================================
-- BASE CONSTRUCTION (procedural layout)
-- ============================================================

local function buildWalls(base, folder, backDir)
	-- back wall spans the width on the far side from the street
	Util.Make("Part", {
		Name = "BackWall",
		Parent = folder,
		Anchored = true,
		Size = Vector3.new(Config.Game.BaseSize, WALL_HEIGHT, 1),
		Position = Vector3.new(base.center.X, WALL_HEIGHT / 2, base.center.Z + backDir * 29.5),
		Color = Config.Theme.Wall,
		Material = Enum.Material.SmoothPlastic,
	})
	-- side walls span the base depth (street side stays open = entrance)
	for _, xOff in ipairs({ -29.5, 29.5 }) do
		Util.Make("Part", {
			Name = "SideWall",
			Parent = folder,
			Anchored = true,
			Size = Vector3.new(1, WALL_HEIGHT, Config.Game.BaseSize),
			Position = Vector3.new(base.center.X + xOff, WALL_HEIGHT / 2, base.center.Z),
			Color = Config.Theme.Wall,
			Material = Enum.Material.SmoothPlastic,
		})
	end
end

local function buildSign(base, folder, backDir)
	-- pole + panel at the back-left corner, panel faces the street
	local polePos = base.center + Vector3.new(SIGN_X, 4, backDir * SIGN_Z)
	Util.Make("Part", {
		Name = "SignPole",
		Parent = folder,
		Anchored = true,
		Size = Vector3.new(0.8, 8, 0.8),
		Position = polePos,
		Color = Config.Theme.Wall,
		Material = Enum.Material.SmoothPlastic,
	})
	local panelPos = base.center + Vector3.new(SIGN_X, 10.5, backDir * SIGN_Z)
	local panel = Util.Make("Part", {
		Name = "SignPanel",
		Parent = folder,
		Anchored = true,
		Size = Vector3.new(10, 4, 0.5),
		CFrame = CFrame.lookAt(panelPos, Vector3.new(panelPos.X, panelPos.Y, 0)),
		Color = Config.Theme.Base,
		Material = Enum.Material.SmoothPlastic,
	})
	local gui = Util.Make("SurfaceGui", {
		Name = "SignGui",
		Parent = panel,
		Face = Enum.NormalId.Front,
		SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
		PixelsPerStud = 50,
		LightInfluence = 0,
	})
	local ownerLabel = Util.Make("TextLabel", {
		Name = "OwnerLabel",
		Parent = gui,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0.6, 0),
		Position = UDim2.new(0, 0, 0, 0),
		Font = Enum.Font.GothamBold,
		Text = "Owner: -",
		TextScaled = true,
		TextColor3 = Color3.new(1, 1, 1),
	})
	base.signOwnerLabel = ownerLabel
	local incomeLabel = Util.Make("TextLabel", {
		Name = "IncomeLabel",
		Parent = gui,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0.4, 0),
		Position = UDim2.new(0, 0, 0.6, 0),
		Font = Enum.Font.Gotham,
		Text = "income: $0/s",
		TextScaled = true,
		TextColor3 = Config.Theme.Cash,
	})
	base.signIncomeLabel = incomeLabel
end

local function buildShieldPad(base, folder, backDir)
	local pos = base.center + Vector3.new(SHIELD_PAD_X, 0.2, backDir * SHIELD_PAD_Z)
	local pad = Util.Make("Part", {
		Name = "ShieldPad",
		Parent = folder,
		Anchored = true,
		Size = Vector3.new(6, 0.4, 6),
		Position = pos,
		Color = Config.Theme.Shield,
		Material = Enum.Material.Neon,
	})
	makeBillboard(pad, {
		{ text = "BOUCLIER $" .. Util.FormatNumber(Config.Economy.ShieldCost) .. " - " .. tostring(Config.Economy.ShieldDuration) .. "s", color = Config.Theme.Shield },
	}, 3.5, 200, 45)
	pad.Touched:Connect(function(hit)
		local player = hitToPlayer(hit)
		if player == nil then
			return
		end
		if base.owner == nil or player ~= base.owner then
			return
		end
		if not RemoteService.Throttled(player, "shield", 1) then
			return
		end
		purchaseShield(player, base)
	end)
end

local function buildSlots(base, folder, streetDir)
	base.slots = {}
	local slotIndex = 0
	for row = 1, SLOT_ROWS do
		for col = 1, SLOT_COLS do
			slotIndex = slotIndex + 1
			local xOff = SLOT_COL_X[col]
			local padPos = base.center + Vector3.new(xOff, 0.2, streetDir * SLOT_ROW_Z[row])
			local pad = Util.Make("Part", {
				Name = "SlotPad_" .. tostring(slotIndex),
				Parent = folder,
				Anchored = true,
				Size = Vector3.new(6, 0.4, 6),
				Position = padPos,
				Color = Config.Theme.Slot,
				Material = Enum.Material.SmoothPlastic,
			})
			-- small lock pad beside the slot (outward on the x axis)
			local outward = (xOff >= 0) and 5 or -5
			local lockPos = base.center + Vector3.new(xOff + outward, 0.15, streetDir * SLOT_ROW_Z[row])
			local lockPad = Util.Make("Part", {
				Name = "LockPad_" .. tostring(slotIndex),
				Parent = folder,
				Anchored = true,
				Size = Vector3.new(3, 0.3, 3),
				Position = lockPos,
				Color = Config.Theme.Lock,
				Material = Enum.Material.Neon,
			})
			makeBillboard(lockPad, {
				{ text = "LOCK $" .. Util.FormatNumber(lockCost(slotIndex)), color = Config.Theme.Lock },
			}, 2.5, 120, 40)
			local capturedIndex = slotIndex
			lockPad.Touched:Connect(function(hit)
				local player = hitToPlayer(hit)
				if player == nil then
					return
				end
				if base.owner == nil or player ~= base.owner then
					return
				end
				if not RemoteService.Throttled(player, "lock", 0.5) then
					return
				end
				purchaseLock(player, base, capturedIndex)
			end)
			base.slots[slotIndex] = {
				locked = false,
				pad = pad,
				lockPad = lockPad,
				cageParts = {},
				creature = nil,
			}
		end
	end
end

local function buildClaimPad(base, folder, streetDir)
	local pos = base.center + Vector3.new(0, 0.25, streetDir * CLAIM_PAD_Z)
	local pad = Util.Make("Part", {
		Name = "ClaimPad",
		Parent = folder,
		Anchored = true,
		Size = Vector3.new(8, 0.5, 8),
		Position = pos,
		Color = Config.Theme.Claim,
		Material = Enum.Material.Neon,
	})
	makeBillboard(pad, {
		{ text = "CLAIM CETTE BASE", color = Config.Theme.Claim },
		{ text = "Touche le pad", color = Color3.new(1, 1, 1), font = Enum.Font.Gotham },
	}, 4, 170, 70)
	pad.Touched:Connect(function(hit)
		local player = hitToPlayer(hit)
		if player == nil then
			return
		end
		if not RemoteService.Throttled(player, "claim", 1) then
			return
		end
		task.spawn(tryClaim, player, base)
	end)
	base.claimPad = pad
end

-- (Re)builds the full unclaimed base shell inside a fresh folder.
local function buildBaseContents(base)
	local workspace = game:GetService("Workspace")
	local folder = Instance.new("Folder")
	folder.Name = "Base_" .. tostring(base.index)
	folder.Parent = basesFolder
	base.folder = folder
	local streetDir = (base.center.Z > 0) and -1 or 1
	local backDir = -streetDir
	-- floor: top face at y = 0
	Util.Make("Part", {
		Name = "Floor",
		Parent = folder,
		Anchored = true,
		Size = Vector3.new(Config.Game.BaseSize, 1, Config.Game.BaseSize),
		Position = Vector3.new(base.center.X, -0.5, base.center.Z),
		Color = Config.Theme.Base,
		Material = Enum.Material.SmoothPlastic,
	})
	buildWalls(base, folder, backDir)
	buildSign(base, folder, backDir)
	buildShieldPad(base, folder, backDir)
	buildSlots(base, folder, streetDir)
	buildClaimPad(base, folder, streetDir)
end

local function createBase(index)
	local row = (index - 1) % 2
	local colIndex = math.floor((index - 1) / 2) + 1
	local z = (row == 0) and -Config.Game.BaseRowZ or Config.Game.BaseRowZ
	local x = Config.Game.BaseColsX[colIndex]
	local base = {
		index = index,
		center = Vector3.new(x, 0, z),
		owner = nil,
		claimed = false,
		slots = {},
		signIncomeLabel = nil,
		signOwnerLabel = nil,
		gen = 0,
		shieldedUntil = 0,
		lastShield = 0,
		folder = nil,
		claimPad = nil,
	}
	buildBaseContents(base)
	return base
end

-- ============================================================
-- STATS PAYLOAD (RE_StatsUpdated contract)
-- ============================================================
local function buildStatsPayload(player)
	local data = DataManager.GetData(player)
	local payload = {
		Cash = 0,
		Rebirths = 0,
		IncomePerSec = 0,
		CashMult = 1,
		RebirthCost = Config.GetRebirthCost(0),
		CanRebirth = false,
		Carried = nil,
		Filled = 0,
		Total = SLOT_COUNT,
		Locked = 0,
		Gamepasses = { DoubleCash = false, VIP = false, SpeedBoost = false },
	}
	if data ~= nil then
		payload.Cash = data.Cash or 0
		payload.Rebirths = data.Rebirths or 0
		payload.RebirthCost = Config.GetRebirthCost(data.Rebirths or 0)
		payload.CanRebirth = payload.Cash >= payload.RebirthCost
		local passMult = 1
		if data.Gamepasses ~= nil then
			payload.Gamepasses.DoubleCash = data.Gamepasses.DoubleCash == true
			payload.Gamepasses.VIP = data.Gamepasses.VIP == true
			payload.Gamepasses.SpeedBoost = data.Gamepasses.SpeedBoost == true
			if data.Gamepasses.DoubleCash == true then
				passMult = passMult * Config.DoubleCashMultiplier
			end
			if data.Gamepasses.VIP == true then
				passMult = passMult * Config.VIPCashMultiplier
			end
		end
		payload.CashMult = (2 ^ payload.Rebirths) * passMult
	end
	local base = basesByOwner[player]
	if base ~= nil and data ~= nil then
		for i = 1, SLOT_COUNT do
			local slot = base.slots[i]
			if slot ~= nil then
				if slot.creature ~= nil then
					payload.Filled = payload.Filled + 1
				end
				if slot.locked == true then
					payload.Locked = payload.Locked + 1
				end
			end
		end
		payload.IncomePerSec = computeIncome(base, data)
	end
	-- carried creature (StealService) - pcall'd for load-order safety
	local carried = nil
	local steal = getStealService()
	if steal ~= nil then
		pcall(function()
			carried = steal.GetCarried(player)
		end)
	end
	payload.Carried = carried
	return payload
end

function BaseService.FireStats(player)
	if player == nil then
		return
	end
	RemoteService.Fire(player, Config.Remotes.RE_StatsUpdated, buildStatsPayload(player))
end

-- Per-player throttled stats push on every cash change (V1 QueueStats pattern).
local function queueStats(player)
	if player == nil or player.Parent == nil then
		return
	end
	local now = os.clock()
	local last = statsLast[player]
	if last == nil or (now - last) >= Config.Economy.StatsThrottle then
		statsLast[player] = now
		BaseService.FireStats(player)
		return
	end
	if statsPending[player] == true then
		return
	end
	statsPending[player] = true
	local remaining = Config.Economy.StatsThrottle - (now - last)
	if remaining < 0.05 then
		remaining = 0.05
	end
	task.delay(remaining, function()
		statsPending[player] = nil
		if player.Parent ~= nil then
			statsLast[player] = os.clock()
			BaseService.FireStats(player)
		end
	end)
end

-- ============================================================
-- REBIRTH
-- ============================================================
local function requestRebirth(player)
	if not RemoteService.Throttled(player, "rebirth", 2) then
		return false, "Ralentis un peu."
	end
	local data = DataManager.GetData(player)
	if data == nil then
		return false, "Donnees en chargement..."
	end
	local base = basesByOwner[player]
	if base == nil then
		return false, "Claim une base d'abord."
	end
	local cost = Config.GetRebirthCost(data.Rebirths or 0)
	if (data.Cash or 0) < cost then
		return false, "Il te faut $" .. Util.FormatNumber(cost)
	end
	-- wipe every creature + lock, slot pads return to unlocked state
	for i = 1, SLOT_COUNT do
		local slot = base.slots[i]
		if slot ~= nil then
			if slot.cageParts ~= nil then
				for _, part in ipairs(slot.cageParts) do
					part:Destroy()
				end
				slot.cageParts = {}
			end
			slot.locked = false
			if slot.creature ~= nil then
				if slot.creature.model ~= nil then
					slot.creature.model:Destroy()
				end
				slot.creature = nil
			end
		end
	end
	DataManager.ApplyRebirth(player)
	refreshSign(base)
	local newRebirths = 0
	local fresh = DataManager.GetData(player)
	if fresh ~= nil then
		newRebirths = fresh.Rebirths or 0
	end
	RemoteService.Fire(player, Config.Remotes.RE_PlotUpdated, { type = "rebirth", rebirths = newRebirths })
	notify(player, "REBIRTH! Revenu x2 permanent.", "success")
	BaseService.FireStats(player)
	return true
end

-- ============================================================
-- PUBLIC SLOT API (used by CreatureService + StealService)
-- ============================================================

function BaseService.GetBaseByOwner(player)
	if player == nil then
		return nil
	end
	return basesByOwner[player]
end

function BaseService.FindEmptySlot(base)
	if base == nil then
		return nil
	end
	for i = 1, SLOT_COUNT do
		local slot = base.slots[i]
		if slot ~= nil and slot.creature == nil then
			return i
		end
	end
	return nil
end

function BaseService.PlaceCreature(player, speciesId, mutation)
	local base = BaseService.GetBaseByOwner(player)
	if base == nil then
		return nil
	end
	local slotIndex = BaseService.FindEmptySlot(base)
	if slotIndex == nil then
		return nil
	end
	local placed = placeCreatureAt(base, slotIndex, speciesId, mutation, true)
	if placed == nil then
		return nil
	end
	refreshSign(base)
	return placed
end

function BaseService.RemoveCreature(base, slotIndex)
	if base == nil then
		return
	end
	local slot = base.slots[slotIndex]
	if slot == nil or slot.creature == nil then
		return
	end
	local creature = slot.creature
	slot.creature = nil
	if creature.model ~= nil then
		pcall(function()
			creature.model:Destroy()
		end)
	end
	-- keep the lock state, persist the emptied slot for the owner
	local owner = base.owner
	if owner ~= nil then
		local data = DataManager.GetData(owner)
		if data ~= nil and data.Slots ~= nil then
			data.Slots[slotIndex] = nil
		end
	end
	refreshSign(base)
end

function BaseService.RequestRebirth(player)
	return requestRebirth(player)
end

-- ============================================================
-- BASE RELEASE (player leaving)
-- ============================================================
local function releaseBase(player)
	local base = basesByOwner[player]
	if base == nil then
		return
	end
	basesByOwner[player] = nil
	base.owner = nil
	base.claimed = false
	base.gen = base.gen + 1 -- stop the income loop
	base.shieldedUntil = 0
	base.lastShield = 0
	if base.folder ~= nil then
		base.folder:Destroy()
	end
	buildBaseContents(base) -- fresh unclaimed base + new claim pad
end

-- ============================================================
-- INIT
-- ============================================================
function BaseService.Init()
	local workspace = game:GetService("Workspace")
	basesFolder = workspace:FindFirstChild("Bases")
	if basesFolder == nil then
		basesFolder = Instance.new("Folder")
		basesFolder.Name = "Bases"
		basesFolder.Parent = workspace
	end
	for i = 1, Config.Game.BaseCount do
		bases[i] = createBase(i)
	end
	-- throttled stats push on every cash change
	DataManager.OnCashChanged(function(player)
		queueStats(player)
	end)
	-- remote handlers
	RemoteService.SetHandler(Config.Remotes.RF_GetStats, function(player)
		return buildStatsPayload(player)
	end)
	RemoteService.SetHandler(Config.Remotes.RF_Rebirth, function(player)
		if not RemoteService.Throttled(player, "rfrebirth", 1) then
			return false, "Ralentis un peu."
		end
		local ok, result, reason = pcall(requestRebirth, player)
		if not ok then
			warn("[BaseService] rebirth handler error: " .. tostring(result))
			return false, "Erreur interne."
		end
		return result, reason
	end)
	-- release bases when owners leave
	Players.PlayerRemoving:Connect(function(player)
		releaseBase(player)
		statsLast[player] = nil
		statsPending[player] = nil
	end)
	print("[BaseService] Ready - " .. tostring(Config.Game.BaseCount) .. " bases built")
end

return BaseService
