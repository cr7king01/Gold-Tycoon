--!strict
-- Käufe von Upgrades und Maschinen. Der Client nennt nur die ID, alles andere bestimmt der Server.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Balance = require(ReplicatedStorage.Shared.Config.Balance)
local Interaction = require(script.Parent.Interaction)
local PlayerState = require(script.Parent.PlayerState)
local SessionService = require(script.Parent.SessionService)
local StateSync = require(script.Parent.StateSync)
local StationService = require(script.Parent.StationService)
local Upgrades = require(ReplicatedStorage.Shared.Logic.Upgrades)
local WorldState = require(script.Parent.WorldState)

local PurchaseService = {}

local function onRequest(player: Player, itemId: unknown)
	local data = PlayerState.get(player)
	if data == nil or typeof(itemId) ~= "string" then
		return
	end
	if not Interaction.tryUse(player, "purchase", Balance.purchaseCooldownSeconds) then
		return
	end
	local result = Upgrades.purchase(WorldState.get(), data, itemId)
	if result == "ok" then
		SessionService.requestSave()
		Interaction.notify(player, "purchased")
		StationService.refresh()
		StateSync.toAll()
	elseif result ~= "unknownItem" then
		Interaction.notify(player, result)
	end
end

function PurchaseService.start()
	ReplicatedStorage.Remotes.RequestPurchase.OnServerEvent:Connect(onRequest)
end

return PurchaseService
