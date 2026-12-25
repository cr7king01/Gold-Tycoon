--!strict
-- Schickt jedem Spieler den Zustand, den er anzeigen darf.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Balance = require(ReplicatedStorage.Shared.Config.Balance)
local PlayerState = require(script.Parent.PlayerState)
local SessionService = require(script.Parent.SessionService)
local Types = require(ReplicatedStorage.Shared.Types)
local Upgrades = require(ReplicatedStorage.Shared.Logic.Upgrades)
local WorldState = require(script.Parent.WorldState)

local StateSync = {}

function StateSync.toPlayer(player: Player)
	local data = PlayerState.get(player)
	if data == nil then
		return
	end
	local world = WorldState.get()
	local clientState: Types.ClientState = {
		sand = data.sand,
		inventoryCapacity = Upgrades.getValue("inventory", data.upgrades.inventory),
		money = world.money,
		gold = world.gold,
		sieveBuffer = world.sieveBuffer,
		sieveCapacity = Balance.sieveBufferCapacity,
		goldPerMinute = WorldState.getGoldPerMinute(),
		bottleneck = WorldState.getBottleneck(),
		offers = Upgrades.getOffers(world, data),
		saveStatus = SessionService.getSaveStatus(player),
		ownerReturnSeconds = SessionService.getOwnerReturnSeconds(),
		canCloseWorld = SessionService.canCloseWorld(player),
		isWorldClosed = SessionService.isWorldClosed(),
		offlineGold = SessionService.getOfflineGold(player),
	}
	ReplicatedStorage.Remotes.StateSync:FireClient(player, clientState)
end

function StateSync.toAll()
	for player in PlayerState.getAll() do
		StateSync.toPlayer(player)
	end
end

return StateSync
