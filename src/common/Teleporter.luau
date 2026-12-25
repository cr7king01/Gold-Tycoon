--!strict
-- Teleports mit Wiederholung und Zeitlimit, für Lobby und Weltserver.
-- Jeder Spieler reist einzeln, damit ein Problem die anderen nicht aufhält.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")

local Lobby = require(ReplicatedStorage.Shared.Config.Lobby)

local Teleporter = {}

export type Trip = {
	placeId: number,
	serverId: string?, -- reservierter Server, nil: beliebiger öffentlicher Server
	data: { [string]: any }?, -- für den Client sichtbar, nichts Vertrauliches
	onFailed: (reason: string) -> (), -- Spieler ist noch da. reason: Name aus Enum.TeleportResult oder "Timeout"
}
type Running = { trip: Trip, attempts: number }

local running: { [Player]: Running } = {}

local function fail(player: Player, current: Running, reason: string)
	-- Nur die aktuelle Reise, nicht eine spätere desselben Spielers
	if running[player] == current then
		running[player] = nil
		current.trip.onFailed(reason)
	end
end

local function try(player: Player, current: Running)
	local trip = current.trip
	while running[player] == current do
		current.attempts += 1
		local ok, err = pcall(function()
			local options = Instance.new("TeleportOptions")
			if trip.serverId then
				options.ReservedServerId = trip.serverId
			end
			if trip.data then
				options:SetTeleportData(trip.data)
			end
			TeleportService:TeleportAsync(trip.placeId, { player }, options)
		end)
		if ok then
			return
		end
		warn(`Teleport fehlgeschlagen: {err}`)
		if current.attempts >= Lobby.teleportAttempts then
			fail(player, current, "Failure")
			return
		end
		task.wait(Lobby.teleportRetryDelay)
	end
end

function Teleporter.isTraveling(player: Player): boolean
	return running[player] ~= nil
end

function Teleporter.send(player: Player, trip: Trip)
	if running[player] then
		return
	end
	local current: Running = { trip = trip, attempts = 0 }
	running[player] = current
	task.spawn(try, player, current)
	task.delay(Lobby.teleportTimeout, fail, player, current, "Timeout")
end

function Teleporter.start()
	-- Der Aufruf gelang, aber der Spieler ist trotzdem noch hier.
	TeleportService.TeleportInitFailed:Connect(function(player: Player, result: Enum.TeleportResult, err: string)
		local current = running[player]
		if current == nil then
			return
		end
		warn(`Teleport abgebrochen ({result.Name}): {err}`)
		if current.attempts >= Lobby.teleportAttempts then
			fail(player, current, result.Name)
			return
		end
		task.wait(if result.Name == "Flooded" then Lobby.teleportFloodDelay else Lobby.teleportRetryDelay)
		try(player, current)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		running[player] = nil
	end)
end

return Teleporter
