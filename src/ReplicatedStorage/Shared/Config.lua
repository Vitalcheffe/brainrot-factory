--[[
	Brainrot Factory - Central Configuration
	Every tunable number in the game lives here. Change values, not code.
]]

local Config = {}

Config.Game = {
	Name = "Brainrot Factory",
	BaseCount = 8, -- 2 rows x 4 cols around the street
	BaseSize = 60,
	BaseRowZ = 43, -- z of each base row center (street half-width 7 + gap 6 + half base 30)
	BaseColsX = { -75, -25, 25, 75 },
	StreetLength = 200, -- street runs x = -100 .. +100
	StreetWidth = 14,
	SpawnX = 100, -- creatures spawn here and walk toward -X
	DespawnX = -100,
	WalkSpeed = 2.5, -- studs/second along the street
	MaxStreetCreatures = 24,
	LeaderboardPositions = { Vector3.new(112, 4, 0), Vector3.new(-112, 4, 0) }, -- past the two street ends
}

Config.Economy = {
	StartingCash = 50, -- enough for the cheapest creature immediately
	SpawnInterval = 5, -- seconds between street spawns
	AutosaveInterval = 60,
	StatsThrottle = 0.25,
	SellRatio = 0.6, -- selling refunds 60% of price * mutation mult
	RebirthBaseCost = 750000, -- cash THRESHOLD to rebirth (cash resets anyway)
	RebirthCostMultiplier = 1.9, -- threshold growth per rebirth
	RebirthIncomeMultiplier = 2, -- income x2 per rebirth, permanent
	LockBaseCost = 200, -- slot lock cost = LockBaseCost * LockGrowth^slotIndex
	LockGrowth = 1.6,
	ShieldCost = 5000,
	ShieldDuration = 60, -- seconds of steal protection
	ShieldCooldown = 300, -- seconds before the shield pad can be used again
	CarrySpeed = 10, -- thief walkspeed while carrying (normal is 16)
	StunDuration = 1.5, -- thief stun after being caught by the owner
}

-- ============ RARITIES ============
-- Spawn weights and aura colors per rarity tier.
Config.RarityWeights = { Commun = 58, Rare = 26, Epique = 12, Legendaire = 4 }
Config.RarityColors = {
	Commun = Color3.fromRGB(190, 190, 200),
	Rare = Color3.fromRGB(80, 150, 255),
	Epique = Color3.fromRGB(170, 80, 255),
	Legendaire = Color3.fromRGB(255, 200, 40),
}

-- ============ MUTATIONS (rolled at acquisition: buy or steal) ============
Config.Mutations = {
	{ id = "Or", chance = 0.05, mult = 4 },
	{ id = "Diamant", chance = 0.01, mult = 9 },
	{ id = "Arc-en-ciel", chance = 0.002, mult = 20 },
}
Config.MutationColors = {
	Normal = nil, -- species colors
	Or = Color3.fromRGB(255, 215, 0),
	Diamant = Color3.fromRGB(120, 240, 255),
	["Arc-en-ciel"] = Color3.fromRGB(255, 80, 200),
}

-- ============ SPECIES (12, procedural looks, original names) ============
-- rarity: Commun (buy 50-120 / 2-5 per sec) ... Legendaire (10000+ / 320+ per sec)
-- accessory: "cone" | "antenna" | "wings" | "crown"
Config.Species = {
	{ id = "pomodoro_sprinto", name = "Pomodoro Sprinto", rarity = "Commun", price = 50, income = 2, bodyColor = Color3.fromRGB(200, 60, 50), headColor = Color3.fromRGB(90, 170, 60), accessory = "antenna" },
	{ id = "banane_eclair", name = "Banane Eclair", rarity = "Commun", price = 80, income = 3, bodyColor = Color3.fromRGB(255, 220, 60), headColor = Color3.fromRGB(120, 90, 50), accessory = "cone" },
	{ id = "gnome_turbo", name = "Gnome Turbo", rarity = "Commun", price = 120, income = 5, bodyColor = Color3.fromRGB(70, 110, 220), headColor = Color3.fromRGB(240, 240, 240), accessory = "antenna" },
	{ id = "panda_fritto", name = "Panda Fritto", rarity = "Rare", price = 300, income = 12, bodyColor = Color3.fromRGB(245, 245, 245), headColor = Color3.fromRGB(30, 30, 34), accessory = "wings" },
	{ id = "taco_tornado", name = "Taco Tornado", rarity = "Rare", price = 500, income = 18, bodyColor = Color3.fromRGB(255, 160, 60), headColor = Color3.fromRGB(210, 70, 60), accessory = "cone" },
	{ id = "flamingo_disco", name = "Flamingo Disco", rarity = "Rare", price = 800, income = 25, bodyColor = Color3.fromRGB(255, 130, 190), headColor = Color3.fromRGB(255, 230, 240), accessory = "wings" },
	{ id = "pieuvre_elastique", name = "Pieuvre Elastique", rarity = "Epique", price = 1500, income = 55, bodyColor = Color3.fromRGB(150, 80, 220), headColor = Color3.fromRGB(60, 180, 190), accessory = "antenna" },
	{ id = "rhino_girafe", name = "Rhino-Girafe", rarity = "Epique", price = 2500, income = 80, bodyColor = Color3.fromRGB(130, 130, 135), headColor = Color3.fromRGB(255, 200, 80), accessory = "crown" },
	{ id = "micro_onde_samourai", name = "Micro-Onde Samourai", rarity = "Epique", price = 4000, income = 120, bodyColor = Color3.fromRGB(60, 60, 68), headColor = Color3.fromRGB(200, 205, 215), accessory = "crown" },
	{ id = "dino_fritte", name = "Dino Fritte", rarity = "Legendaire", price = 10000, income = 320, bodyColor = Color3.fromRGB(90, 180, 90), headColor = Color3.fromRGB(255, 150, 50), accessory = "wings" },
	{ id = "cactus_roi", name = "Cactus Roi", rarity = "Legendaire", price = 16000, income = 480, bodyColor = Color3.fromRGB(60, 140, 70), headColor = Color3.fromRGB(255, 200, 40), accessory = "crown" },
	{ id = "champignon_volant", name = "Champignon Volant", rarity = "Legendaire", price = 25000, income = 750, bodyColor = Color3.fromRGB(240, 238, 230), headColor = Color3.fromRGB(220, 60, 60), accessory = "wings" },
}

Config.SpeciesByRarity = {
	Commun = { "pomodoro_sprinto", "banane_eclair", "gnome_turbo" },
	Rare = { "panda_fritto", "taco_tornado", "flamingo_disco" },
	Epique = { "pieuvre_elastique", "rhino_girafe", "micro_onde_samourai" },
	Legendaire = { "dino_fritte", "cactus_roi", "champignon_volant" },
}

-- ============ MONETIZATION (fill your own IDs, 0 = disabled / skipped) ============
Config.Gamepasses = {
	DoubleCash = 0, -- x2 all income
	VIP = 0, -- x1.5 income + gold name sign
	SpeedBoost = 0, -- +25% walk speed (normal & carrying)
}
Config.DoubleCashMultiplier = 2
Config.VIPCashMultiplier = 1.5
Config.SpeedBoostMultiplier = 1.25

Config.DevProducts = {
	CashPack1 = 0,
	CashPack2 = 0,
}
Config.DevProductRewards = {
	CashPack1 = 5000,
	CashPack2 = 25000,
}

-- ============ THEME (neon industriel - studio identity) ============
Config.Theme = {
	Accent = Color3.fromRGB(255, 170, 0),
	Cash = Color3.fromRGB(255, 200, 40),
	Creature = Color3.fromRGB(200, 60, 50),
	Street = Color3.fromRGB(40, 40, 48),
	StreetLine = Color3.fromRGB(255, 170, 0),
	Base = Color3.fromRGB(52, 52, 60),
	Wall = Color3.fromRGB(36, 36, 44),
	Slot = Color3.fromRGB(70, 74, 86),
	Lock = Color3.fromRGB(255, 170, 0),
	Shield = Color3.fromRGB(90, 200, 255),
	Claim = Color3.fromRGB(70, 255, 120),
	Despawn = Color3.fromRGB(255, 60, 60),
	Portal = Color3.fromRGB(160, 80, 255),
}

-- ============ REMOTES (single source of truth for client + server) ============
Config.Remotes = {
	RF_GetStats = "RF_GetStats",
	RF_Rebirth = "RF_Rebirth",
	RE_StatsUpdated = "RE_StatsUpdated",
	RE_PlotUpdated = "RE_PlotUpdated",
	RE_Notify = "RE_Notify",
}

-- ============ LOOKUPS ============
local byId = {}
for _, def in ipairs(Config.Species) do
	byId[def.id] = def
end

function Config.GetSpecies(id)
	return byId[id]
end

-- Mutation multiplier for a mutation id ("Normal" -> 1).
function Config.GetMutationMult(mutationId)
	if mutationId == nil or mutationId == "Normal" then
		return 1
	end
	for _, m in ipairs(Config.Mutations) do
		if m.id == mutationId then
			return m.mult
		end
	end
	return 1
end

-- Rebirth threshold for a given rebirth count (+0.5 guards against float wobble).
function Config.GetRebirthCost(rebirths)
	return math.floor(Config.Economy.RebirthBaseCost * (Config.Economy.RebirthCostMultiplier ^ rebirths) + 0.5)
end

return Config
