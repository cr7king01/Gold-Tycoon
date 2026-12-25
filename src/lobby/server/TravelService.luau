--!strict
-- Bringt Spieler in ihre eigene Welt oder in die eines Freundes.
-- Clients senden nur Absichten. Freundschaft, Platz und Server-ID prüft und kennt nur der Server.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Directory = require(ReplicatedStorage.Shared.Logic.Directory)
local DirectoryStore = require(ServerScriptService.Common.DirectoryStore)
local Guards = require(ReplicatedStorage.Shared.Logic.Guards)
local Lobby = require(ReplicatedStorage.Shared.Config.Lobby)
local Places = require(ReplicatedStorage.Shared.Config.Places)
local Teleporter = require(ServerScriptService.Common.Teleporter)
local Types = require(ReplicatedStorage.Shared.Types)

local TravelService = {}

local remotes = ReplicatedStorage.Remotes

type Usage = { isBusy: boolean, lastTravel: number?, lastList: number? }
local usages: { [Player]: Usage } = {}

local function getUsage(player: Player): Usage
	local existing = usages[player]
	if existing then
		return existing
	end
	local usage: Usage = { isBusy = false, lastTravel = nil, lastList = nil }
	usages[player] = usage
	return usage
end

local function report(player: Player, status: Types.TravelStatus)
	remotes.TravelStatus:FireClient(player, status)
end

-- nil: Roblox antwortet gerade nicht
local function isFriend(player: Player, ownerId: number): boolean?
	local ok, result = pcall(function()
		return player:IsFriendsWithAsync(ownerId)
	end)
	if not ok then
		warn(`Freundschaft nicht prüfbar: {result}`)
		return nil
	end
	return result
end

-- resolve liefert die Server-ID der Zielwelt oder den Grund, warum es nicht geht. Darf warten.
local function travel(player: Player, resolve: () -> (string?, Types.TravelStatus?))
	local usage = getUsage(player)
	local now = os.clock()
	if
		usage.isBusy
		or Teleporter.isTraveling(player)
		or not Guards.isCooldownOver(usage.lastTravel, now, Lobby.travelCooldown)
	then
		return
	end
	usage.lastTravel = now
	if Places.world == 0 then
		report(player, "notSetUp")
		return
	end

	usage.isBusy = true
	report(player, "traveling")
	local serverId, problem = resolve()
	usage.isBusy = false
	if usages[player] ~= usage then
		return -- inzwischen gegangen
	end
	if serverId == nil then
		report(player, problem or "unavailable")
		return
	end
	Teleporter.send(player, {
		placeId = Places.world,
		serverId = serverId,
		-- Nur Studio braucht das, weil PrivateServerId dort nicht stimmt.
		data = if RunService:IsStudio() then { serverId = serverId } else nil,
		onFailed = function(reason: string)
			report(player, if reason == "GameFull" then "full" else "failed")
		end,
	})
end

local function onRequestOwnWorld(player: Player)
	travel(player, function()
		return DirectoryStore.claim(player.UserId, HttpService:GenerateGUID(false)), nil
	end)
end

local function onRequestJoin(player: Player, ownerId: unknown)
	if type(ownerId) ~= "number" or ownerId % 1 ~= 0 then
		return
	end
	travel(player, function(): (string?, Types.TravelStatus?)
		local friend = isFriend(player, ownerId)
		if friend == nil then
			return nil, "unavailable"
		end
		local ok, raw = DirectoryStore.get(ownerId)
		if not ok then
			return nil, "unavailable"
		end
		local now = os.time()
		local result = Directory.checkJoin(raw, friend, now)
		if result ~= "ok" then
			return nil, result :: Types.TravelStatus
		end
		local entry = Directory.read(raw, now)
		return entry and entry.serverId, nil
	end)
end

-- Der Client nennt Freunde, die online sind. Zurück kommen nur laufende Welten bestätigter Freunde.
local function onRequestFriendWorlds(player: Player, value: unknown)
	local usage = getUsage(player)
	local now = os.clock()
	if not Guards.isCooldownOver(usage.lastList, now, Lobby.friendWorldsCooldown) then
		return
	end
	usage.lastList = now

	local worlds: { Types.FriendWorld } = {}
	local open = 0
	for _, ownerId in Guards.readUserIds(value, Lobby.maxFriendLookups) do
		open += 1
		task.spawn(function()
			local _, raw = DirectoryStore.get(ownerId)
			-- Erst das Verzeichnis: Die Freundschaft muss nur bei laufenden Welten geprüft werden.
			local entry = Directory.read(raw, os.time())
			if entry and isFriend(player, ownerId) then
				local result = Directory.checkJoin(raw, true, os.time())
				if result == "ok" or result == "closed" or result == "full" then
					table.insert(worlds, { ownerId = ownerId, playerCount = entry.playerCount, status = result })
				end
			end
			open -= 1
		end)
	end
	while open > 0 do
		task.wait(0.1)
	end
	if usages[player] == usage then
		table.sort(worlds, function(first: Types.FriendWorld, second: Types.FriendWorld)
			return first.ownerId < second.ownerId
		end)
		remotes.FriendWorlds:FireClient(player, worlds)
	end
end

function TravelService.start()
	remotes.RequestOwnWorld.OnServerEvent:Connect(onRequestOwnWorld)
	remotes.RequestJoin.OnServerEvent:Connect(onRequestJoin)
	remotes.RequestFriendWorlds.OnServerEvent:Connect(onRequestFriendWorlds)
	Players.PlayerRemoving:Connect(function(player: Player)
		usages[player] = nil
	end)
end

return TravelService
