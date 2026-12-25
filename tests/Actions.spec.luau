--!strict
local Actions = require("../src/shared/Logic/Actions")
local Balance = require("../src/shared/Config/Balance")
local State = require("../src/shared/Logic/State")
local expect = require("./expect")

return {
	["Sammeln verschiebt Sand vom Feld ins Inventar"] = function()
		local player, field = State.newPlayer(), State.newField()
		expect.equal(Actions.collect(player, field), 1)
		expect.equal(player.sand, 1)
		expect.equal(field.sand, Balance.fieldCapacity - 1)
	end,
	["volles Inventar lässt das Feld unberührt"] = function()
		local player, field = State.newPlayer(), State.newField()
		player.sand = Balance.upgrades.inventory.baseValue
		expect.equal(Actions.collect(player, field), 0)
		expect.equal(field.sand, Balance.fieldCapacity)
	end,
	["leeres Feld gibt nichts"] = function()
		local player = State.newPlayer()
		local field = { sand = 0 }
		expect.equal(Actions.collect(player, field), 0)
		expect.equal(player.sand, 0)
	end,
	["Sammelmenge steigt mit der Stufe, begrenzt durch das Feld"] = function()
		local player = State.newPlayer()
		player.upgrades.collectAmount = 4
		local field = { sand = 7 }
		expect.equal(Actions.collect(player, field), 5)
		expect.equal(Actions.collect(player, field), 2)
	end,
	["Abgeben: Überschuss bleibt beim Spieler"] = function()
		local world, player = State.newWorld(), State.newPlayer()
		world.sieveBuffer = Balance.sieveBufferCapacity - 5
		player.sand = 20
		expect.equal(Actions.deposit(world, player), 5)
		expect.equal(player.sand, 15)
		expect.equal(world.sieveBuffer, Balance.sieveBufferCapacity)
	end,
	["Verkaufen ist nicht doppelt möglich"] = function()
		local world = State.newWorld()
		world.gold = 3
		expect.equal(Actions.sell(world), 3 * Balance.goldPrice)
		expect.equal(Actions.sell(world), 0)
		expect.equal(world.money, 3 * Balance.goldPrice)
		expect.equal(world.gold, 0)
	end,
	["Feld wächst nur bis zur Kapazität nach"] = function()
		local field = { sand = Balance.fieldCapacity - 1 }
		Actions.regrowField(field)
		Actions.regrowField(field)
		expect.equal(field.sand, Balance.fieldCapacity)
	end,
}
