--!strict
-- Ein Produktionsschritt entspricht einer Sekunde.

local Balance = require("../Config/Balance")
local Resources = require("./Resources")
local Types = require("../Types")
local Upgrades = require("./Upgrades")

local Production = {}

function Production.getMachineRate(world: Types.WorldData): number
	local rate = 0
	for machineId, def in Balance.machines do
		rate += def.sandPerSecond * (world.machines[machineId] or 0)
	end
	return rate
end

function Production.getSieveSpeed(world: Types.WorldData): number
	return Upgrades.getValue("sieveSpeed", world.upgrades.sieveSpeed)
end

function Production.step(world: Types.WorldData): Types.TickReport
	local buffer, machineSand =
		Resources.add(world.sieveBuffer, Production.getMachineRate(world), Balance.sieveBufferCapacity)
	local remaining, sieved = Resources.take(buffer, Production.getSieveSpeed(world))

	-- Bruchteile bleiben als Rest erhalten, bis eine ganze Einheit Gold entsteht.
	local units = world.goldRemainder + sieved * Upgrades.getValue("goldYield", world.upgrades.goldYield)
	local gold, goldGained = Resources.add(world.gold, units // Balance.goldUnit)

	world.sieveBuffer = remaining
	world.goldRemainder = units % Balance.goldUnit
	world.gold = gold

	return { machineSand = machineSand, sievedSand = sieved, goldGained = goldGained }
end

function Production.getGoldPerMinute(world: Types.WorldData, sievedPerSecond: number): number
	return sievedPerSecond * 60 * Upgrades.getValue("goldYield", world.upgrades.goldYield) / Balance.goldUnit
end

-- sandPerSecond: Sand, der tatsächlich in den Puffer kam (Hand und Maschinen), gemittelt über
-- Balance.inflowAverageSeconds. Der Pufferstand taugt nicht als Maß: Er springt bei jeder Lieferung.
function Production.getBottleneck(world: Types.WorldData, sandPerSecond: number): Types.Bottleneck
	local threshold = Production.getSieveSpeed(world) * Balance.bottleneckLoadPercent / 100
	return if sandPerSecond >= threshold then "sieve" else "sand"
end

return Production
