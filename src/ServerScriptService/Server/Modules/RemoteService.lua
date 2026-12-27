--[[
        Cash Factory Tycoon - Remote management
        Builds ReplicatedStorage.Remotes from Config.Remotes and safe-wraps all traffic.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local RemoteService = {}

local remotesFolder = nil
local throttleTable = {} -- [Player] = { [key] = last allowed os.clock() }

local function ensureFolder()
	if remotesFolder and remotesFolder.Parent then
		return remotesFolder
	end
	remotesFolder = Instance.new("Folder")
	remotesFolder.Name = "Remotes"
	remotesFolder.Parent = ReplicatedStorage
	return remotesFolder
end

-- Returns the remote instance, creating it on demand if missing.
function RemoteService.Get(name)
	local folder = ensureFolder()
	local existing = folder:FindFirstChild(name)
	if existing then
		return existing
	end
	local className
	local prefix = string.sub(name, 1, 3)
	if prefix == "RE_" then
		className = "RemoteEvent"
	elseif prefix == "RF_" then
		className = "RemoteFunction"
	else
		warn("[RemoteService] Unknown remote name '" .. tostring(name) .. "', creating RemoteEvent")
		className = "RemoteEvent"
	end
	local remote = Instance.new(className)
	remote.Name = name
	remote.Parent = folder
	return remote
end

function RemoteService.Init()
	local folder = ensureFolder()
	local count = 0
	for name in pairs(Config.Remotes) do
		RemoteService.Get(name)
		count = count + 1
	end
	-- Free throttle buckets when players leave.
	Players.PlayerRemoving:Connect(function(player)
		throttleTable[player] = nil
	end)
	print("[RemoteService] Ready - " .. count .. " remotes created in ReplicatedStorage.Remotes")
end

-- Sets OnServerInvoke wrapped in pcall; handler errors warn and return nil to the client.
function RemoteService.SetHandler(rfName, handler)
	local remote = RemoteService.Get(rfName)
	if not remote:IsA("RemoteFunction") then
		warn("[RemoteService] SetHandler: '" .. rfName .. "' is not a RemoteFunction")
		return false
	end
	remote.OnServerInvoke = function(player, ...)
		local results = table.pack(pcall(handler, player, ...))
		if not results[1] then
			warn("[RemoteService] '" .. rfName .. "' handler error: " .. tostring(results[2]))
			return nil
		end
		return table.unpack(results, 2, results.n)
	end
	return true
end

-- FireClient guarded: missing remotes or departed players never throw.
function RemoteService.Fire(player, reName, payload)
	local remote = RemoteService.Get(reName)
	if not remote:IsA("RemoteEvent") then
		warn("[RemoteService] Fire: '" .. reName .. "' is not a RemoteEvent")
		return false
	end
	if not player or not player.Parent then
		return false -- player already gone
	end
	local ok, err = pcall(function()
		remote:FireClient(player, payload)
	end)
	if not ok then
		warn("[RemoteService] FireClient failed for '" .. reName .. "': " .. tostring(err))
		return false
	end
	return true
end

-- Per-player cooldown gate. true = allowed (timestamp updated), false = still cooling.
function RemoteService.Throttled(player, key, cooldown)
	if not player then
		return false
	end
	local now = os.clock()
	local bucket = throttleTable[player]
	if not bucket then
		bucket = {}
		throttleTable[player] = bucket
	end
	local last = bucket[key]
	if last ~= nil and (now - last) < (cooldown or 0) then
		return false
	end
	bucket[key] = now
	return true
end

return RemoteService
