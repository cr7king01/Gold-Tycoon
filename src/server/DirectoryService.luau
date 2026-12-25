--!strict
-- Verbindung des Weltservers zum Verzeichnis im MemoryStore.
-- Nur auf reservierten Servern aktiv. Ein Ausfall stört das Spiel nicht, nur neue Beitritte.

local MemoryStoreService = game:GetService("MemoryStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Directory = require(ReplicatedStorage.Shared.Logic.Directory)
local Lobby = require(ReplicatedStorage.Shared.Config.Lobby)

local DirectoryService = {}

local serverId = game.PrivateServerId
local isActive = serverId ~= "" and game.PrivateServerOwnerId == 0

function DirectoryService.isActive(): boolean
	return isActive
end

-- Besitzer dieses reservierten Servers. nil, wenn er sich nicht ermitteln lässt.
function DirectoryService.findOwner(): number?
	local attempt = 0
	while true do
		local ok, value = pcall(function(): any
			return MemoryStoreService:GetHashMap(Lobby.serverMapName):GetAsync(serverId)
		end)
		if ok then
			return if type(value) == "number" then value else nil
		end
		warn(`Besitzer nicht abrufbar: {value}`)
		attempt += 1
		local delay = Lobby.lookupDelays[attempt]
		if delay == nil then
			return nil
		end
		task.wait(delay)
	end
end

local function update(ownerId: number, transform: (raw: any) -> Directory.Entry?)
	local ok, err = pcall(function()
		MemoryStoreService
			:GetHashMap(Lobby.worldMapName)
			:UpdateAsync(tostring(ownerId), transform, Lobby.entryLifetime)
	end)
	if not ok then
		warn(`Verzeichnis nicht aktualisiert: {err}`)
	end
end

function DirectoryService.publish(ownerId: number, playerCount: number, isClosed: boolean)
	if isActive then
		update(ownerId, function(raw)
			return Directory.heartbeat(raw, serverId, playerCount, isClosed, os.time())
		end)
	end
end

function DirectoryService.finish(ownerId: number)
	if isActive then
		update(ownerId, function(raw)
			return Directory.finish(raw, serverId, os.time())
		end)
	end
end

return DirectoryService
