--!strict
-- Handlungen der Spieler. Distanz und Abklingzeit prüft der Server vor dem Aufruf.

local Balance = require("../Config/Balance")
local Resources = require("./Resources")
local Types = require("../Types")
local Upgrades = require("./Upgrades")

local Actions = {}

-- Sand vom Feld ins Inventar. Gibt die gesammelte Menge zurück.
function Actions.collect(player: Types.PlayerData, field: Types.FieldState): number
	local perAction = Upgrades.getValue("collectAmount", player.upgrades.collectAmount)
	local capacity = Upgrades.getValue("inventory", player.upgrades.inventory)
	local wanted = math.min(perAction, field.sand)
	local sand, accepted = Resources.add(player.sand, wanted, capacity)
	field.sand = Resources.take(field.sand, accepted)
	player.sand = sand
	return accepted
end

-- Sand aus dem Inventar in den Siebpuffer. Was nicht passt, bleibt beim Spieler.
function Actions.deposit(world: Types.WorldData, player: Types.PlayerData): number
	local buffer, accepted = Resources.add(world.sieveBuffer, player.sand, Balance.sieveBufferCapacity)
	player.sand = Resources.take(player.sand, accepted)
	world.sieveBuffer = buffer
	return accepted
end

-- Verkauft das gesamte gemeinsame Gold. Gibt den Erlös zurück.
function Actions.sell(world: Types.WorldData): number
	local gold, sold = Resources.take(world.gold, world.gold)
	local money, earned = Resources.add(world.money, sold * Balance.goldPrice)
	world.gold = gold
	world.money = money
	return earned
end

-- Einmal pro Sekunde je Feld.
function Actions.regrowField(field: Types.FieldState)
	field.sand = Resources.add(field.sand, Balance.fieldRegrowPerSecond, Balance.fieldCapacity)
end

return Actions
