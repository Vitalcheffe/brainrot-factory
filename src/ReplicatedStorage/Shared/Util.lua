--[[
	Cash Factory Tycoon - Shared utilities (server + client)
]]

local Util = {}

local SUFFIXES = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp" }

-- Formats 1234 -> "1.23K", 5200000 -> "5.20M", etc.
function Util.FormatNumber(n)
	if typeof(n) ~= "number" then
		return "0"
	end
	n = math.floor(n + 0.5)
	if n < 1000 then
		return tostring(n)
	end
	local tier = math.floor(math.log(n, 10) / 3)
	if tier > #SUFFIXES - 1 then
		tier = #SUFFIXES - 1
	end
	local scaled = n / (1000 ^ tier)
	local str
	if scaled >= 100 then
		str = string.format("%.0f", scaled)
	elseif scaled >= 10 then
		str = string.format("%.1f", scaled)
	else
		str = string.format("%.2f", scaled)
	end
	return str .. SUFFIXES[tier + 1]
end

-- Generic instance builder: Util.Make("Part", { Name = "X", Anchored = true })
function Util.Make(className, props)
	local inst = Instance.new(className)
	if props then
		for k, v in pairs(props) do
			inst[k] = v
		end
	end
	return inst
end

function Util.Round(n, digits)
	local mult = 10 ^ (digits or 0)
	return math.floor(n * mult + 0.5) / mult
end

function Util.Clamp(n, min, max)
	if n < min then
		return min
	end
	if n > max then
		return max
	end
	return n
end

function Util.Lerp(a, b, t)
	return a + (b - a) * t
end

function Util.DeepCopy(t)
	local copy = {}
	for k, v in pairs(t) do
		if typeof(v) == "table" then
			copy[k] = Util.DeepCopy(v)
		else
			copy[k] = v
		end
	end
	return copy
end

return Util
