--!strict
-- Einziger Besitzer der persönlichen Daten aller Spieler auf dem Server.
-- Ein Spieler ohne Daten (lädt noch oder verlässt das Spiel) kann nichts tun.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)

local PlayerState = {}

local dataByPlayer: { [Player]: Types.PlayerData } = {}

function PlayerState.get(player: Player): Types.PlayerData?
	return dataByPlayer[player]
end

function PlayerState.getAll(): { [Player]: Types.PlayerData }
	return dataByPlayer
end

function PlayerState.set(player: Player, data: Types.PlayerData?)
	dataByPlayer[player] = data
end

return PlayerState
