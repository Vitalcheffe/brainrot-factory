--[[
        Cash Factory Tycoon - Global leaderboards
        Two physical boards flanking the plaza, backed by OrderedDataStores.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Util = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Util"))
local DataManager = require(script.Parent:WaitForChild("DataManager"))

local LeaderboardService = {}

local CASH_STORE = "BrainrotCashGlobal_v1"
local REBIRTH_STORE = "BrainrotRebirthGlobal_v1"
local ROW_COUNT = 10
local UPLOAD_INTERVAL = 120 -- seconds between SetAsync uploads of online players
local REFRESH_INTERVAL = 60 -- seconds between ranking refreshes
local RETRIES = 3

local orderedStores = {} -- [storeName] = OrderedDataStore
local boards = {} -- array of { store = OrderedDataStore?, rows = {TextLabel,...} }
local nameCache = {} -- [userId] = username, resolved once per session

local function getOrderedStore(storeName)
	local ok, result = pcall(function()
		return DataStoreService:GetOrderedDataStore(storeName)
	end)
	if ok then
		return result
	end
	warn("[LeaderboardService] GetOrderedDataStore('" .. storeName .. "') failed: " .. tostring(result))
	return nil
end

local function resolveName(key)
	local userId = tonumber(key)
	if not userId then
		return "???"
	end
	local cached = nameCache[userId]
	if cached then
		return cached
	end
	local ok, name = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	if ok and type(name) == "string" and name ~= "" then
		nameCache[userId] = name
		return name
	end
	warn("[LeaderboardService] Name lookup failed for userId " .. tostring(userId))
	return "Player" .. tostring(userId)
end

-- Builds one board part (12x8x1) with title + 10 row labels, Front face toward the plaza.
local function buildBoard(folder, def)
	local part = Util.Make("Part", {
		Name = def.name,
		Anchored = true,
		Size = Vector3.new(12, 8, 1),
		Material = Enum.Material.SmoothPlastic,
		Color = Color3.fromRGB(30, 30, 38),
		CFrame = CFrame.new(def.x, 4, 0) * CFrame.Angles(0, math.rad(def.yaw), 0),
	})
	part.Parent = folder

	local gui = Util.Make("SurfaceGui", {
		Name = "BoardGui",
		Face = Enum.NormalId.Front,
		SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
		PixelsPerStud = 50,
	})
	gui.Parent = part

	local title = Util.Make("TextLabel", {
		Name = "Title",
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 10, 0, 8),
		Size = UDim2.new(1, -20, 0, 64),
		Font = Enum.Font.GothamBlack,
		Text = def.title,
		TextColor3 = Color3.fromRGB(255, 170, 0),
		TextScaled = true,
	})
	title.Parent = gui

	local rowsFrame = Util.Make("Frame", {
		Name = "Rows",
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 16, 0, 80),
		Size = UDim2.new(1, -32, 1, -90),
	})
	rowsFrame.Parent = gui

	local layout = Util.Make("UIListLayout", {
		FillDirection = Enum.FillDirection.Vertical,
		Padding = UDim.new(0, 4),
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
	layout.Parent = rowsFrame

	local rows = {}
	for i = 1, ROW_COUNT do
		local row = Util.Make("TextLabel", {
			Name = "Row" .. tostring(i),
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 26),
			Font = Enum.Font.Gotham,
			Text = tostring(i) .. ". -",
			TextColor3 = Color3.fromRGB(255, 255, 255),
			TextSize = 22,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			LayoutOrder = i,
		})
		row.Parent = rowsFrame
		rows[i] = row
	end

	return {
		store = orderedStores[def.storeName],
		rows = rows,
	}
end

-- SetAsync with retries.
local function uploadStat(storeName, userId, value)
	local ds = orderedStores[storeName]
	if not ds then
		return false
	end
	for attempt = 1, RETRIES do
		local ok, err = pcall(function()
			ds:SetAsync(tostring(userId), value)
		end)
		if ok then
			return true
		end
		warn("[LeaderboardService] SetAsync failed for '" .. storeName .. "' (attempt " .. attempt .. "/" .. RETRIES .. "): " .. tostring(err))
		if attempt < RETRIES then
			task.wait(1)
		end
	end
	return false
end

-- Loop 1 body: upload every online player whose data has loaded.
local function uploadOnlinePlayers()
	for _, player in ipairs(Players:GetPlayers()) do
		local data = DataManager.GetData(player)
		if data then
			uploadStat(CASH_STORE, player.UserId, math.floor(data.Cash))
			uploadStat(REBIRTH_STORE, player.UserId, math.floor(data.Rebirths))
		end
	end
end

-- Loop 2 body: pull one ranking and write the 10 row labels.
local function refreshBoard(board)
	local ds = board.store
	if not ds then
		return
	end
	local ok, pagesOrErr = pcall(function()
		return ds:GetSortedAsync(false, ROW_COUNT)
	end)
	if not ok then
		warn("[LeaderboardService] GetSortedAsync failed: " .. tostring(pagesOrErr))
		return
	end
	local okPage, page = pcall(function()
		return pagesOrErr:GetCurrentPage()
	end)
	if not okPage then
		warn("[LeaderboardService] GetCurrentPage failed: " .. tostring(page))
		return
	end
	for i = 1, ROW_COUNT do
		local row = board.rows[i]
		if row then
			local entry = page[i]
			if entry then
				row.Text = tostring(i) .. ". " .. resolveName(entry.key) .. " - $" .. Util.FormatNumber(entry.value)
			else
				row.Text = tostring(i) .. ". -"
			end
		end
	end
end

local function refreshBoards()
	for _, board in ipairs(boards) do
		refreshBoard(board)
	end
end

function LeaderboardService.Init()
	orderedStores[CASH_STORE] = getOrderedStore(CASH_STORE)
	orderedStores[REBIRTH_STORE] = getOrderedStore(REBIRTH_STORE)

	local folder = Instance.new("Folder")
	folder.Name = "GlobalLeaderboards"
	folder.Parent = Workspace

	-- Boards sit past both street ends, Front face rotated toward the street center.
	local pos = Config.Game.LeaderboardPositions
	local defs = {
		{ name = "TopCashBoard", x = pos[1].X, yaw = -90, title = "TOP CASH", storeName = CASH_STORE },
		{ name = "TopRebirthsBoard", x = pos[2].X, yaw = 90, title = "TOP REBIRTHS", storeName = REBIRTH_STORE },
	}
	for _, def in ipairs(defs) do
		table.insert(boards, buildBoard(folder, def))
	end

	print("[LeaderboardService] Ready - 2 boards built (upload every " .. UPLOAD_INTERVAL .. "s, refresh every " .. REFRESH_INTERVAL .. "s)")

	-- Loop 1: online players -> OrderedDataStores (early first pass, then every 120s).
	task.spawn(function()
		task.wait(15)
		while true do
			uploadOnlinePlayers()
			task.wait(UPLOAD_INTERVAL)
		end
	end)

	-- Loop 2: OrderedDataStores -> board rows (just after the first upload, then every 60s).
	task.spawn(function()
		task.wait(20)
		while true do
			refreshBoards()
			task.wait(REFRESH_INTERVAL)
		end
	end)
end

return LeaderboardService
