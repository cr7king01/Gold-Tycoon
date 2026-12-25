--!strict
-- Kosten, Wirkung und Kauf von Upgrades und Maschinen.

local Balance = require("../Config/Balance")
local Resources = require("./Resources")
local Types = require("../Types")

local Upgrades = {}

export type PurchaseResult = "ok" | "unknownItem" | "maxLevel" | "notEnoughMoney"

function Upgrades.getCost(upgradeId: string, level: number): number
	local def = Balance.upgrades[upgradeId]
	assert(def, `Unbekanntes Upgrade: {upgradeId}`)
	return math.ceil(def.baseCost * def.costFactor ^ level)
end

function Upgrades.getValue(upgradeId: string, level: number): number
	local def = Balance.upgrades[upgradeId]
	assert(def, `Unbekanntes Upgrade: {upgradeId}`)
	return def.baseValue + def.valuePerLevel * level
end

local function levelsFor(world: Types.WorldData, player: Types.PlayerData, upgradeId: string): { [string]: number }
	return if Balance.upgrades[upgradeId].scope == "world" then world.upgrades else player.upgrades
end

-- Nächster Preis eines Upgrades oder einer Maschine, nil wenn unbekannt oder nicht mehr kaufbar.
function Upgrades.getNextPrice(world: Types.WorldData, player: Types.PlayerData, itemId: string): number?
	local upgrade = Balance.upgrades[itemId]
	if upgrade then
		local level = levelsFor(world, player, itemId)[itemId] or 0
		return if level < upgrade.maxLevel then Upgrades.getCost(itemId, level) else nil
	end
	local machine = Balance.machines[itemId]
	if machine then
		return if (world.machines[itemId] or 0) == 0 then machine.price else nil
	end
	return nil
end

-- Bezahlt wird immer aus der gemeinsamen Kasse, auch bei persönlichen Upgrades.
function Upgrades.purchase(world: Types.WorldData, player: Types.PlayerData, itemId: string): PurchaseResult
	local isUpgrade = Balance.upgrades[itemId] ~= nil
	if not isUpgrade and Balance.machines[itemId] == nil then
		return "unknownItem"
	end
	local price = Upgrades.getNextPrice(world, player, itemId)
	if price == nil then
		return "maxLevel"
	end
	local money, paid = Resources.spend(world.money, price)
	if not paid then
		return "notEnoughMoney"
	end
	world.money = money
	local levels = if isUpgrade then levelsFor(world, player, itemId) else world.machines
	levels[itemId] = (levels[itemId] or 0) + 1
	return "ok"
end

return Upgrades
