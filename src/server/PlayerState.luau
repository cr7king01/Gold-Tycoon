--!strict
-- Einziger Besitzer der persönlichen Daten aller Spieler auf dem Server.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local State = require(ReplicatedStorage.Shared.Logic.State)
local Types = require(ReplicatedStorage.Shared.Types)

local PlayerState = {}

local dataByPlayer: { [Player]: Types.PlayerData } = {}

function PlayerState.get(player: Player): Types.PlayerData?
	return dataByPlayer[player]
end

function PlayerState.getAll(): { [Player]: Types.PlayerData }
	return dataByPlayer
end

local function onPlayerAdded(player: Player)
	if dataByPlayer[player] == nil then
		dataByPlayer[player] = State.newPlayer()
	end
end

function PlayerState.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player: Player)
		dataByPlayer[player] = nil
	end)
	-- Spieler, die vor dem Verbinden schon da waren
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
end

return PlayerState
