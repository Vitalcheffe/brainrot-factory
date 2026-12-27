--[[
        Brainrot Factory - StealService
        The competitive heart: steal creatures from other bases, carry them home
        (floating model above the thief's head), let the victim tag the thief
        to recover, deposit stolen creatures on your own slot pads.
        Naming contract with BaseService: Workspace.Bases -> Base_i folders,
        slot pads named "SlotPad_i". Steal itself is dispatched by BaseService's
        single creature Touched connection calling StealService.TrySteal.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Util = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Util"))

local RemoteService = require(script.Parent.RemoteService)
local DataManager = require(script.Parent:WaitForChild("DataManager"))
local CreatureService = require(script.Parent:WaitForChild("CreatureService"))
local BaseService = require(script.Parent:WaitForChild("BaseService"))

local StealService = {}

local NORMAL_WALK_SPEED = 16 -- base character WalkSpeed (Config.Economy comment)
local CARRY_HEIGHT = 3.5 -- studs above the thief's head

-- ============================================================
-- STATE
-- ============================================================
-- [thief Player] = { speciesId, mutation, victim, model, conn }
local carried = {}
local carriedFolder = nil

-- ============================================================
-- HELPERS
-- ============================================================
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

local function getHumanoid(player)
	local character = player.Character
	if character == nil then
		return nil
	end
	return character:FindFirstChildOfClass("Humanoid")
end

local function getSpeedMult(player)
	local mult = 1
	local data = DataManager.GetData(player)
	if data ~= nil and data.Gamepasses ~= nil and data.Gamepasses.SpeedBoost == true then
		mult = Config.SpeedBoostMultiplier
	end
	return mult
end

local function setCarrySpeed(player)
	local humanoid = getHumanoid(player)
	if humanoid == nil then
		return
	end
	humanoid.WalkSpeed = Config.Economy.CarrySpeed * getSpeedMult(player)
end

local function restoreThiefSpeed(player)
	local humanoid = getHumanoid(player)
	if humanoid == nil then
		return
	end
	humanoid.WalkSpeed = NORMAL_WALK_SPEED * getSpeedMult(player)
end

local function speciesName(speciesId)
	local def = Config.GetSpecies(speciesId)
	if def == nil then
		return "Creature"
	end
	return def.name
end

-- ============================================================
-- RECOVER (defend, thief death, thief leave, deposit cleanup)
-- ============================================================

-- Returns the stolen creature to the victim: re-placed on their first empty
-- slot, or auto-sold when their base is full. Stuns the thief when caught.
local function recoverToVictim(thief, entry, stun)
	if carried[thief] ~= entry then
		return
	end
	carried[thief] = nil
	if entry.conn ~= nil then
		entry.conn:Disconnect()
	end
	if entry.model ~= nil then
		entry.model:Destroy()
	end
	local victim = entry.victim
	local speciesId = entry.speciesId
	local mutation = entry.mutation
	-- thief: stun briefly then restore speed (skip if already gone)
	if thief.Parent ~= nil then
		if stun == true then
			local humanoid = getHumanoid(thief)
			if humanoid ~= nil then
				humanoid.WalkSpeed = 0
			end
			task.delay(Config.Economy.StunDuration, function()
				restoreThiefSpeed(thief)
			end)
			notify(thief, "Attrape! La creature retourne a son proprietaire.", "error")
		else
			restoreThiefSpeed(thief)
		end
	end
	-- creature back home
	if victim.Parent ~= nil then
		local placed = nil
		if BaseService.GetBaseByOwner(victim) ~= nil then
			placed = BaseService.PlaceCreature(victim, speciesId, mutation)
		end
		if placed ~= nil then
			notify(victim, "Recupere! " .. speciesName(speciesId) .. " est de retour.", "success")
		else
			local def = Config.GetSpecies(speciesId)
			local price = 0
			if def ~= nil then
				price = def.price
			end
			local sellValue = math.floor(price * Config.GetMutationMult(mutation) * Config.Economy.SellRatio)
			DataManager.AddCash(victim, sellValue, "recover")
			notify(victim, "Base pleine - vendu $" .. Util.FormatNumber(sellValue) .. "!", "success")
		end
		BaseService.FireStats(victim)
	end
	if thief.Parent ~= nil then
		BaseService.FireStats(thief)
	end
end

-- ============================================================
-- STEAL
-- ============================================================
function StealService.TrySteal(player, base, slotIndex)
	if player == nil or base == nil then
		return
	end
	if not base.claimed or base.owner == nil then
		return
	end
	if base.owner == player then
		return
	end
	-- thief must own a base and not already carry something
	if BaseService.GetBaseByOwner(player) == nil then
		return
	end
	if carried[player] ~= nil then
		return
	end
	local slot = base.slots[slotIndex]
	if slot == nil or slot.creature == nil then
		return
	end
	-- locked slots cannot be stolen from
	if slot.locked == true then
		if RemoteService.Throttled(player, "lockedtoast", 1) then
			notify(player, "Slot verrouille!", "error")
		end
		return
	end
	-- shielded bases are protected
	if os.clock() < base.shieldedUntil then
		if RemoteService.Throttled(player, "shieldtoast", 1) then
			notify(player, "Bouclier actif!", "error")
		end
		return
	end
	if not RemoteService.Throttled(player, "steal", 0.5) then
		return
	end
	local victim = base.owner
	local creature = slot.creature
	local speciesId = creature.speciesId
	local mutation = creature.mutation
	local def = Config.GetSpecies(speciesId)
	if def == nil then
		return
	end
	-- remove from the victim's slot (persists their data)
	BaseService.RemoveCreature(base, slotIndex)
	-- build the floating carried model
	local ok, model = pcall(function()
		return CreatureService.BuildCreatureModel(speciesId, true, mutation)
	end)
	if not ok or model == nil then
		return
	end
	-- pure CFrame animation: no physics on the carried model
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("BasePart") then
			descendant.CanCollide = false
		end
	end
	model.Name = "Carried_" .. player.Name
	model.Parent = carriedFolder
	local entry = {
		speciesId = speciesId,
		mutation = mutation,
		victim = victim,
		model = model,
		conn = nil,
	}
	carried[player] = entry
	-- defend hitbox: ONLY the victim touching the carried model recovers it
	local torso = model.PrimaryPart
	if torso == nil then
		torso = model:FindFirstChild("Torso", true)
	end
	if torso ~= nil and torso:IsA("BasePart") then
		entry.conn = torso.Touched:Connect(function(hit)
			if carried[player] ~= entry then
				return
			end
			local toucher = hitToPlayer(hit)
			if toucher == nil or toucher ~= victim then
				return
			end
			task.spawn(recoverToVictim, player, entry, true)
		end)
	end
	-- thief slows down while carrying
	setCarrySpeed(player)
	notify(victim, player.DisplayName .. " vole ton " .. def.name .. "!", "error")
	notify(player, "Tu voles " .. def.name .. "! Ramene-le a ta base!", "success")
	BaseService.FireStats(victim)
	BaseService.FireStats(player)
end

-- ============================================================
-- DEPOSIT (thief touches an empty slot pad of their own base)
-- ============================================================
local function tryDeposit(player, baseIndex, slotIndex)
	local entry = carried[player]
	if entry == nil then
		return
	end
	local base = BaseService.GetBaseByOwner(player)
	if base == nil or base.index ~= baseIndex then
		return
	end
	if not RemoteService.Throttled(player, "deposit", 0.5) then
		return
	end
	local slot = base.slots[slotIndex]
	if slot == nil then
		return
	end
	if slot.creature ~= nil then
		if BaseService.FindEmptySlot(base) == nil then
			notify(player, "Base pleine!", "error")
		else
			if RemoteService.Throttled(player, "slotbusy", 1) then
				notify(player, "Slot occupe.", "error")
			end
		end
		return
	end
	local placed = BaseService.PlaceCreature(player, entry.speciesId, entry.mutation)
	if placed == nil then
		notify(player, "Base pleine!", "error")
		return
	end
	-- clear the carried state
	carried[player] = nil
	if entry.conn ~= nil then
		entry.conn:Disconnect()
	end
	if entry.model ~= nil then
		entry.model:Destroy()
	end
	restoreThiefSpeed(player)
	notify(player, "Depose! " .. speciesName(entry.speciesId) .. " travaille pour toi maintenant.", "success")
	BaseService.FireStats(player)
end

-- Wires every slot pad of every base for deposit touches (pads are static).
local function wireSlotPads()
	local workspace = game:GetService("Workspace")
	local basesFolder = workspace:FindFirstChild("Bases")
	if basesFolder == nil then
		return false
	end
	local wired = 0
	for _, baseFolder in ipairs(basesFolder:GetChildren()) do
		local baseIndex = tonumber(string.match(baseFolder.Name, "Base_(%d+)"))
		if baseIndex ~= nil then
			for _, child in ipairs(baseFolder:GetChildren()) do
				if child:IsA("BasePart") then
					local slotIndex = tonumber(string.match(child.Name, "SlotPad_(%d+)"))
					if slotIndex ~= nil then
						child.Touched:Connect(function(hit)
							local player = hitToPlayer(hit)
							if player == nil then
								return
							end
							tryDeposit(player, baseIndex, slotIndex)
						end)
						wired = wired + 1
					end
				end
			end
		end
	end
	if wired == 0 then
		return false
	end
	return true
end

-- ============================================================
-- CARRIED INDICATOR DATA (stats payload)
-- ============================================================
function StealService.GetCarried(player)
	local entry = carried[player]
	if entry == nil then
		return nil
	end
	local def = Config.GetSpecies(entry.speciesId)
	if def == nil then
		return nil
	end
	local mutation = entry.mutation
	if mutation == nil then
		mutation = "Normal"
	end
	return { name = def.name, rarity = def.rarity, mutation = mutation }
end

-- ============================================================
-- INIT
-- ============================================================
function StealService.Init()
	local workspace = game:GetService("Workspace")
	carriedFolder = workspace:FindFirstChild("Carried")
	if carriedFolder == nil then
		carriedFolder = Instance.new("Folder")
		carriedFolder.Name = "Carried"
		carriedFolder.Parent = workspace
	end
	-- deposit wiring: bases must exist (BaseService.Init runs first)
	local waited = 0
	while waited < 10 do
		if wireSlotPads() == true then
			break
		end
		task.wait(0.5)
		waited = waited + 0.5
	end
	if waited >= 10 then
		warn("[StealService] no slot pads found - deposit wiring skipped")
	end
	-- one global animation loop for every carrier
	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		for thief, entry in pairs(carried) do
			local character = thief.Character
			local head = nil
			if character ~= nil then
				head = character:FindFirstChild("Head")
				if head == nil then
					head = character:FindFirstChild("HumanoidRootPart")
				end
			end
			if head ~= nil and entry.model ~= nil then
				entry.model:PivotTo(head.CFrame * CFrame.new(0, CARRY_HEIGHT, 0) * CFrame.Angles(0, now, 0))
			end
		end
	end)
	-- thief dies (or respawns): return the creature to the victim, no stun
	local function hookPlayer(player)
		player.CharacterRemoving:Connect(function()
			local entry = carried[player]
			if entry ~= nil then
				task.spawn(recoverToVictim, player, entry, false)
			end
		end)
	end
	Players.PlayerAdded:Connect(hookPlayer)
	for _, player in ipairs(Players:GetPlayers()) do
		hookPlayer(player)
	end
	-- thief leaves: same recovery, no stun
	Players.PlayerRemoving:Connect(function(player)
		local entry = carried[player]
		if entry ~= nil then
			task.spawn(recoverToVictim, player, entry, false)
		end
	end)
	print("[StealService] Ready - steal/defend/deposit wired")
end

return StealService
