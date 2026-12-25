--!strict
-- Bestand der Sandfelder und das Sammeln.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Actions = require(ReplicatedStorage.Shared.Logic.Actions)
local Balance = require(ReplicatedStorage.Shared.Config.Balance)
local Guards = require(ReplicatedStorage.Shared.Logic.Guards)
local MapBuilder = require(script.Parent.MapBuilder)
local PlayerState = require(script.Parent.PlayerState)
local State = require(ReplicatedStorage.Shared.Logic.State)
local Types = require(ReplicatedStorage.Shared.Types)
local World = require(ReplicatedStorage.Shared.Config.World)

local FieldService = {}

type Field = {
	state: Types.FieldState,
	view: MapBuilder.FieldView,
	point: World.Point,
}

local fields: { Field } = {}
local lastCollect: { [Player]: number } = {}

local function notify(player: Player, notice: Types.NoticeId)
	ReplicatedStorage.Remotes.Notify:FireClient(player, notice)
end

local function show(field: Field)
	MapBuilder.showField(field.view, field.state.sand, Balance.fieldCapacity)
end

-- Position der lebenden Spielfigur, sonst nil
local function getPosition(player: Player): Vector3?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root.Position
	end
	return nil
end

local function onCollect(player: Player, field: Field)
	local data = PlayerState.get(player)
	local position = getPosition(player)
	local now = os.clock()
	if data == nil or position == nil then
		return
	end
	if not Guards.isInReach(position.X, position.Z, field.point) then
		return
	end
	if not Guards.isCooldownOver(lastCollect[player], now, Balance.collectCooldownSeconds) then
		return
	end
	lastCollect[player] = now

	if field.state.sand == 0 then
		notify(player, "fieldEmpty")
	elseif Actions.collect(data, field.state) == 0 then
		notify(player, "inventoryFull")
	else
		show(field)
		PlayerState.sync(player)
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
		local field: Field = { state = State.newField(), view = view, point = World.fields[index] }
		fields[index] = field
		show(field)
		view.prompt.Triggered:Connect(function(player: Player)
			onCollect(player, field)
		end)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		lastCollect[player] = nil
	end)
end

return FieldService
