--!strict
-- Einziger Besitzer der gemeinsamen Daten: Geld, Gold, Siebpuffer, Anlagen.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Actions = require(ReplicatedStorage.Shared.Logic.Actions)
local Balance = require(ReplicatedStorage.Shared.Config.Balance)
local Production = require(ReplicatedStorage.Shared.Logic.Production)
local RollingAverage = require(ReplicatedStorage.Shared.Logic.RollingAverage)
local State = require(ReplicatedStorage.Shared.Logic.State)
local Types = require(ReplicatedStorage.Shared.Types)

local WorldState = {}

local world = State.newWorld()
local isRunning = false
local depositedSinceStep = 0
local inflow = RollingAverage.new(Balance.inflowAverageSeconds)
local sieved = RollingAverage.new(Balance.inflowAverageSeconds)

function WorldState.get(): Types.WorldData
	return world
end

-- Beginnt die Produktion mit geladenen Daten.
function WorldState.start(data: Types.WorldData)
	world = data
	isRunning = true
end

-- Hält die Produktion an, damit sich beim letzten Speichern nichts mehr ändert.
function WorldState.stop()
	isRunning = false
end

function WorldState.deposit(data: Types.PlayerData): number
	local accepted = Actions.deposit(world, data)
	depositedSinceStep += accepted
	return accepted
end

function WorldState.sell(): number
	return Actions.sell(world)
end

-- Einmal pro Sekunde
function WorldState.step()
	if not isRunning then
		return
	end
	local report = Production.step(world)
	RollingAverage.push(inflow, depositedSinceStep + report.machineSand)
	RollingAverage.push(sieved, report.sievedSand)
	depositedSinceStep = 0
end

function WorldState.getGoldPerMinute(): number
	return Production.getGoldPerMinute(world, RollingAverage.get(sieved))
end

function WorldState.getBottleneck(): Types.Bottleneck
	return Production.getBottleneck(world, RollingAverage.get(inflow))
end

return WorldState
