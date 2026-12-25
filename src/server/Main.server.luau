--!strict
-- Startreihenfolge und Servertick.

local FieldService = require(script.Parent.FieldService)
local MapBuilder = require(script.Parent.MapBuilder)
local PlayerState = require(script.Parent.PlayerState)

local TICK_SECONDS = 1

PlayerState.start()
FieldService.start(MapBuilder.build())

-- Fester Takt: Verspätet sich ein Tick, werden die fehlenden nachgeholt.
local nextTick = os.clock() + TICK_SECONDS
while true do
	task.wait(nextTick - os.clock())
	while os.clock() >= nextTick do
		nextTick += TICK_SECONDS
		FieldService.step()
	end
	PlayerState.syncAll()
end
