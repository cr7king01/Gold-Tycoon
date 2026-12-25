--!strict
-- Startreihenfolge und Servertick.

local ServerScriptService = game:GetService("ServerScriptService")

local FieldService = require(script.Parent.FieldService)
local Interaction = require(script.Parent.Interaction)
local MapBuilder = require(script.Parent.MapBuilder)
local PurchaseService = require(script.Parent.PurchaseService)
local SessionService = require(script.Parent.SessionService)
local StateSync = require(script.Parent.StateSync)
local StationService = require(script.Parent.StationService)
local Teleporter = require(ServerScriptService.Common.Teleporter)
local WorldState = require(script.Parent.WorldState)

local TICK_SECONDS = 1

local map = MapBuilder.build()
Interaction.start()
FieldService.start(map.fields)
StationService.start(map)
PurchaseService.start()
Teleporter.start()
SessionService.start()

-- Fester Takt: Verspätet sich ein Tick, werden die fehlenden nachgeholt.
local nextTick = os.clock() + TICK_SECONDS
while true do
	task.wait(nextTick - os.clock())
	while os.clock() >= nextTick do
		nextTick += TICK_SECONDS
		FieldService.step()
		WorldState.step()
	end
	StationService.refresh()
	StateSync.toAll()
end
