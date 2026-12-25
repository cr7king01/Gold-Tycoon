--!strict
-- Schickt Spieler zurück in die Lobby. Gelingt das nicht, werden sie mit demselben Hinweis getrennt.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Places = require(ReplicatedStorage.Shared.Config.Places)
local Teleporter = require(ServerScriptService.Common.Teleporter)

local ExitService = {}

function ExitService.send(player: Player, message: string)
	-- Zweiter Fall: Der Weltcode wurde versehentlich im Place der Lobby veröffentlicht.
	if Places.lobby == 0 or game.PlaceId == Places.lobby then
		player:Kick(message)
		return
	end
	Teleporter.send(player, {
		placeId = Places.lobby,
		serverId = nil,
		data = { message = message },
		onFailed = function()
			player:Kick(message)
		end,
	})
end

return ExitService
