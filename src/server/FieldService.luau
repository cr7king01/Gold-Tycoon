--!strict
-- Bestand der Sandfelder und das Sammeln.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Actions = require(ReplicatedStorage.Shared.Logic.Actions)
local Balance = require(ReplicatedStorage.Shared.Config.Balance)
local Interaction = require(script.Parent.Interaction)
local MapBuilder = require(script.Parent.MapBuilder)
local State = require(ReplicatedStorage.Shared.Logic.State)
local StateSync = require(script.Parent.StateSync)
local Types = require(ReplicatedStorage.Shared.Types)
local World = require(ReplicatedStorage.Shared.Config.World)

local FieldService = {}

type Field = {
	state: Types.FieldState,
	view: MapBuilder.FieldView,
}

local fields: { Field } = {}

local function show(field: Field)
	MapBuilder.showField(field.view, field.state.sand, Balance.fieldCapacity)
end

local function onCollect(player: Player, data: Types.PlayerData, field: Field)
	if field.state.sand == 0 then
		Interaction.notify(player, "fieldEmpty")
	elseif Actions.collect(data, field.state) == 0 then
		Interaction.notify(player, "inventoryFull")
	else
		show(field)
		StateSync.toPlayer(player)
	end
end

-- Einmal pro Sekunde
function FieldService.step()
	for _, field in fields do
		if field.state.sand < Balance.fieldCapacity then
			Actions.regrowField(field.state)
			show(field)
		end
	end
end

function FieldService.start(views: { MapBuilder.FieldView })
	for index, view in views do
		local field: Field = { state = State.newField(), view = view }
		fields[index] = field
		show(field)
		Interaction.connect(
			view.prompt,
			"collect",
			World.fields[index],
			Balance.collectCooldownSeconds,
			function(player: Player, data: Types.PlayerData)
				onCollect(player, data, field)
			end
		)
	end
end

return FieldService
