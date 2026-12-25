--!strict
local Balance = require("../src/shared/Config/Balance")
local Offline = require("../src/shared/Logic/Offline")
local State = require("../src/shared/Logic/State")
local expect = require("./expect")

return {
	["Zeit ist auf das Maximum begrenzt und gedrosselt"] = function()
		local maxSteps = Balance.offlineMaxSeconds * Balance.offlineEfficiencyPercent // 100
		expect.equal(Offline.getSteps(Balance.offlineMaxSeconds), maxSteps)
		expect.equal(Offline.getSteps(Balance.offlineMaxSeconds * 100), maxSteps)
		expect.equal(Offline.getSteps(100), Balance.offlineEfficiencyPercent)
	end,
	["negative oder ungültige Zeit bringt nichts"] = function()
		expect.equal(Offline.getSteps(-500), 0)
		expect.equal(Offline.getSteps(0), 0)
		expect.equal(Offline.getSteps(0 / 0), 0)
	end,
	["ohne Maschine wird nur der vorhandene Puffer verarbeitet"] = function()
		local world = State.newWorld()
		world.sieveBuffer = 100
		expect.equal(Offline.apply(world, Balance.offlineMaxSeconds), 5)
		expect.equal(world.sieveBuffer, 0)
		expect.equal(world.money, 0)
	end,
	["mit Maschine: volle 8 Stunden"] = function()
		local world = State.newWorld()
		world.machines.collector = 1
		local gained = Offline.apply(world, Balance.offlineMaxSeconds)
		local sand = Offline.getSteps(Balance.offlineMaxSeconds) * Balance.machines.collector.sandPerSecond
		expect.equal(gained, sand * Balance.upgrades.goldYield.baseValue // Balance.goldUnit)
		expect.equal(world.gold, gained)
		expect.equal(world.money, 0)
	end,
}
