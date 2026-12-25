--!strict
-- Alle Zugriffe auf das Verzeichnis im MemoryStore, für Lobby und Weltserver.
-- Hash Map Worlds: UserId des Besitzers -> Eintrag. Hash Map Servers: Server-ID -> UserId des Besitzers.

local MemoryStoreService = game:GetService("MemoryStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Directory = require(ReplicatedStorage.Shared.Logic.Directory)
local Lobby = require(ReplicatedStorage.Shared.Config.Lobby)

local DirectoryStore = {}

-- Führt action aus und wiederholt bei Fehlern nach den angegebenen Wartezeiten.
local function call(delays: { number }, action: () -> any): (boolean, any)
	local attempt = 0
	while true do
		local ok, result = pcall(action)
		if ok then
			return true, result
		end
		warn(`Verzeichnis nicht erreichbar: {result}`)
		attempt += 1
		local delay = delays[attempt]
		if delay == nil then
			return false, nil
		end
		task.wait(delay)
	end
end

local function updateWorld(ownerId: number, transform: (raw: any) -> Directory.Entry?)
	MemoryStoreService
		:GetHashMap(Lobby.worldMapName)
		:UpdateAsync(tostring(ownerId), transform, Lobby.entryLifetime)
end

-- Lobby: Server-ID für die Welt des Besitzers. nil bei einem Ausfall.
function DirectoryStore.claim(ownerId: number, newServerId: string): string?
	local ok, result = call(Lobby.lookupDelays, function(): any
		local serverId = newServerId
		updateWorld(ownerId, function(raw)
			local entry = Directory.claim(raw, newServerId, os.time())
			serverId = entry.serverId
			return entry
		end)
		-- Vor dem Teleport, damit der Weltserver seinen Besitzer findet.
		MemoryStoreService:GetHashMap(Lobby.serverMapName):SetAsync(serverId, ownerId, Lobby.serverLifetime)
		return serverId
	end)
	return if ok then result else nil
end

-- Lobby: roher Eintrag für Directory.read und Directory.checkJoin. false bei einem Ausfall.
function DirectoryStore.get(ownerId: number): (boolean, any)
	return call({}, function(): any
		return MemoryStoreService:GetHashMap(Lobby.worldMapName):GetAsync(tostring(ownerId))
	end)
end

-- Weltserver: Besitzer dieses Servers. nil, wenn er sich nicht ermitteln lässt.
function DirectoryStore.findOwner(serverId: string): number?
	local _, value = call(Lobby.lookupDelays, function(): any
		return MemoryStoreService:GetHashMap(Lobby.serverMapName):GetAsync(serverId)
	end)
	return if type(value) == "number" then value else nil
end

-- Weltserver: regelmäßige Meldung. Scheitert sie, folgt ohnehin die nächste.
function DirectoryStore.publish(ownerId: number, serverId: string, playerCount: number, isClosed: boolean)
	call({}, function(): any
		updateWorld(ownerId, function(raw)
			return Directory.heartbeat(raw, serverId, playerCount, isClosed, os.time())
		end)
		return nil
	end)
end

function DirectoryStore.finish(ownerId: number, serverId: string)
	call({}, function(): any
		updateWorld(ownerId, function(raw)
			return Directory.finish(raw, serverId, os.time())
		end)
		return nil
	end)
end

return DirectoryStore
