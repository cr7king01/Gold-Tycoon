--!strict
-- Eintrag dieses Weltservers im Verzeichnis. Ein Ausfall stört das Spiel nicht, nur neue Beitritte.

local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local DirectoryStore = require(ServerScriptService.Common.DirectoryStore)

local DirectoryService = {}

-- nil: kein reservierter Server
local serverId: string? = nil

-- Stellt fest, ob dies ein reservierter Server ist.
function DirectoryService.start(firstPlayer: Player)
	if RunService:IsStudio() then
		-- In Studio ist PrivateServerId leer oder weicht ab. Die Lobby schickt die ID dort als Teleportdaten mit.
		local data: any = firstPlayer:GetJoinData().TeleportData
		if type(data) == "table" and type(data.serverId) == "string" then
			serverId = data.serverId
		end
	elseif game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0 then
		serverId = game.PrivateServerId
	end
end

function DirectoryService.isActive(): boolean
	return serverId ~= nil
end

function DirectoryService.findOwner(): number?
	return if serverId then DirectoryStore.findOwner(serverId) else nil
end

function DirectoryService.publish(ownerId: number, playerCount: number, isClosed: boolean)
	if serverId then
		DirectoryStore.publish(ownerId, serverId, playerCount, isClosed)
	end
end

function DirectoryService.finish(ownerId: number)
	if serverId then
		DirectoryStore.finish(ownerId, serverId)
	end
end

return DirectoryService
