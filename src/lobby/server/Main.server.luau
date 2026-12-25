--!strict
-- Startreihenfolge der Lobby.

local ServerScriptService = game:GetService("ServerScriptService")

local LobbyMap = require(script.Parent.LobbyMap)
local Teleporter = require(ServerScriptService.Common.Teleporter)
local TravelService = require(script.Parent.TravelService)

LobbyMap.build()
Teleporter.start()
TravelService.start()
