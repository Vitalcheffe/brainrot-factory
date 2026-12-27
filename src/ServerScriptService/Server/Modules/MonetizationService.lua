--[[
        Cash Factory Tycoon - MonetizationService
        Gamepass ownership sync (join + mid-session) and developer product
        receipt processing. Server authoritative; marketplace calls pcall'd.
        IDs of 0 in Config are disabled and skipped silently.
]]

local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Util = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Util"))

local RemoteService = require(script.Parent.RemoteService)
local DataManager = require(script.Parent.DataManager)

local MonetizationService = {}

local LOG_PREFIX = "[MonetizationService]"

-- Writes a gamepass flag into player data. Data can still be loading after
-- join, so poll up to 10 seconds, then retry once after a 3s grace window.
-- Returns true when the flag was written, false when player/data vanished.
local function setPassFlag(player, passName, value)
	local data = DataManager.GetData(player)
	local elapsed = 0
	while data == nil and elapsed < 10 do
		task.wait(0.25)
		elapsed = elapsed + 0.25
		if player.Parent == nil then
			return false -- player left while data was loading
		end
		data = DataManager.GetData(player)
	end
	if data == nil then
		task.wait(3)
		if player.Parent == nil then
			return false
		end
		data = DataManager.GetData(player)
	end
	if data ~= nil and data.Gamepasses ~= nil then
		data.Gamepasses[passName] = value
		return true
	end
	warn(LOG_PREFIX .. " could not apply gamepass '" .. tostring(passName) .. "' (player data unavailable)")
	return false
end

-- Checks every configured gamepass (id > 0 only) and flags owned ones.
local function syncGamepasses(player)
	task.spawn(function()
		for passName, passId in pairs(Config.Gamepasses) do
			if passId > 0 then
				local ok, owned = pcall(function()
					return MarketplaceService:UserOwnsGamePassAsync(player.UserId, passId)
				end)
				if ok and owned == true then
					setPassFlag(player, passName, true)
				end
			end
		end
	end)
end

function MonetizationService.Init()
	-- One-time guard: report how many monetization IDs are still unset.
	local unsetCount = 0
	for _, id in pairs(Config.Gamepasses) do
		if id == 0 then
			unsetCount = unsetCount + 1
		end
	end
	for _, id in pairs(Config.DevProducts) do
		if id == 0 then
			unsetCount = unsetCount + 1
		end
	end
	if unsetCount > 0 then
		warn(LOG_PREFIX .. ": " .. tostring(unsetCount) .. " monetization ID(s) unset (0 = disabled); those entries are skipped")
	end

	-- Ownership check on join, including players already present at init time.
	Players.PlayerAdded:Connect(syncGamepasses)
	for _, player in ipairs(Players:GetPlayers()) do
		syncGamepasses(player)
	end

	-- Purchase finished mid-session: apply flag immediately + success toast.
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, gamePassId, wasPurchased)
		if not wasPurchased then
			return
		end
		for passName, passId in pairs(Config.Gamepasses) do
			if passId > 0 and passId == gamePassId then
				task.spawn(function()
					setPassFlag(player, passName, true)
					RemoteService.Fire(player, Config.Remotes.RE_Notify, {
						text = "Gamepass active: " .. passName .. "!",
						kind = "success",
					})
				end)
				return
			end
		end
	end)

	-- Developer product receipts. Yielding here is allowed; returning
	-- NotProcessedYet makes Roblox re-deliver the receipt until it is granted.
	MarketplaceService.ProcessReceipt = function(receiptInfo)
		local productKey = nil
		for key, id in pairs(Config.DevProducts) do
			if id > 0 and id == receiptInfo.ProductId then
				productKey = key
				break
			end
		end
		if productKey == nil then
			warn(LOG_PREFIX .. ": receipt for unknown ProductId " .. tostring(receiptInfo.ProductId))
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end

		-- Resolve the buyer; if they left, Roblox retries the receipt later.
		local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
		local waited = 0
		while player == nil and waited < 10 do
			task.wait(0.5)
			waited = waited + 0.5
			player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
		end
		if player == nil then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end

		-- Data must exist: the rebirth count scales the reward.
		local data = DataManager.GetData(player)
		waited = 0
		while data == nil and waited < 10 do
			task.wait(0.5)
			waited = waited + 0.5
			data = DataManager.GetData(player)
		end
		if data == nil then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end

		local reward = Config.DevProductRewards[productKey]
		if type(reward) ~= "number" then
			warn(LOG_PREFIX .. ": no reward configured for product '" .. tostring(productKey) .. "'")
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end

		local grant = math.floor(reward * (2 ^ (data.Rebirths or 0)))
		local ok, err = pcall(function()
			DataManager.AddCash(player, grant, "devproduct")
		end)
		if not ok then
			warn(LOG_PREFIX .. ": AddCash failed for '" .. tostring(productKey) .. "': " .. tostring(err))
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end

		RemoteService.Fire(player, Config.Remotes.RE_Notify, {
			text = "+" .. Util.FormatNumber(grant) .. " cash pack!",
			kind = "success",
		})
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
end

-- True only when the flag is explicitly set in loaded player data.
function MonetizationService.IsOwned(player, passName)
	local data = DataManager.GetData(player)
	if data ~= nil and data.Gamepasses ~= nil and data.Gamepasses[passName] == true then
		return true
	end
	return false
end

return MonetizationService
