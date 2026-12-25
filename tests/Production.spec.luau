--!strict
local Balance = require("../src/shared/Config/Balance")
local Production = require("../src/shared/Logic/Production")
local State = require("../src/shared/Logic/State")
local expect = require("./expect")

return {
	["Gold entsteht exakt nach Ausbeute, ohne Rundungsverlust"] = function()
		local world = State.newWorld()
		local sand = 0
		while sand < 2000 do
			world.sieveBuffer += 10
			sand += 10
			while world.sieveBuffer > 0 do
				Production.step(world)
			end
		end
		expect.equal(world.gold, 2000 * Balance.upgrades.goldYield.baseValue // Balance.goldUnit)
		expect.equal(world.goldRemainder, 0)
	end,
	["leerer Puffer erzeugt nichts"] = function()
		local world = State.newWorld()
		local report = Production.step(world)
		expect.equal(report.sievedSand, 0)
		expect.equal(world.gold, 0)
		expect.equal(world.goldRemainder, 0)
	end,
	["Maschine überfüllt den Puffer nicht"] = function()
		local world = State.newWorld()
		world.machines.collector = 1
		world.sieveBuffer = Balance.sieveBufferCapacity
		local report = Production.step(world)
		expect.equal(report.machineSand, 0)
		expect.equal(world.sieveBuffer, Balance.sieveBufferCapacity - Production.getSieveSpeed(world))
	end,
	["Gold pro Minute"] = function()
		-- 2 Sand/s bei 5 % sind 0,1 Gold/s
		expect.equal(Production.getGoldPerMinute(State.newWorld(), 2), 6)
	end,
	["Engpass richtet sich nach der Auslastung des Siebs"] = function()
		local world = State.newWorld()
		local speed = Production.getSieveSpeed(world)
		expect.equal(Production.getBottleneck(world, 0), "sand", "keine Zufuhr")
		expect.equal(Production.getBottleneck(world, speed / 2), "sand", "halb ausgelastet")
		expect.equal(Production.getBottleneck(world, speed), "sieve", "Puffer voll, Spieler warten")
		world.sieveBuffer = Balance.sieveBufferCapacity
		expect.equal(Production.getBottleneck(world, speed / 2), "sand", "einzelne große Lieferung")
	end,
}
