--!strict
-- Schickt Spieler zurück in die Lobby. Gelingt das nicht, werden sie mit demselben Hinweis getrennt.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")

local Lobby = require(ReplicatedStorage.Shared.Config.Lobby)
local Places = require(ReplicatedStorage.Shared.Config.Places)

local ExitService = {}

-- Spieler auf dem Weg in die Lobby und ihr Hinweis
local leaving: { [Player]: string } = {}
local attempts: { [Player]: number } = {}

local function kick(player: Player)
	local message = leaving[player]
	if message then
		leaving[player] = nil
		player:Kick(message)
	end
end

local function tryTeleport(player: Player)
	while leaving[player] do
		attempts[player] = (attempts[player] or 0) + 1
		local ok, err = pcall(function()
			local options = Instance.new("TeleportOptions")
			options:SetTeleportData({ message = leaving[player] })
			TeleportService:TeleportAsync(Places.lobby, { player }, options)
		end)
		if ok then
			return
		end
		warn(`Rückkehr in die Lobby fehlgeschlagen: {err}`)
		if attempts[player] >= Lobby.teleportAttempts then
			kick(player)
			return
		end
		task.wait(Lobby.teleportRetryDelay)
	end
end

-- Einzeln statt als Gruppe, damit ein Problem bei einem Spieler die anderen nicht aufhält.
function ExitService.send(player: Player, message: string)
	if leaving[player] then
		return
	end
	leaving[player] = message
	if Places.lobby == 0 then
		kick(player)
		return
	end
	task.spawn(tryTeleport, player)
	task.delay(Lobby.teleportTimeout, kick, player)
end

function ExitService.start()
	-- Der Aufruf gelang, aber der Spieler ist trotzdem noch hier.
	TeleportService.TeleportInitFailed:Connect(function(player: Player, result: Enum.TeleportResult, err: string)
		if leaving[player] == nil then
			return
		end
		warn(`Teleport abgebrochen ({result.Name}): {err}`)
		if attempts[player] >= Lobby.teleportAttempts then
			kick(player)
		else
			task.wait(Lobby.teleportRetryDelay)
			tryTeleport(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		leaving[player] = nil
		attempts[player] = nil
	end)
end

return ExitService
