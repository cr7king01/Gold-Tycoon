--!strict
-- Siebanlage (Sand einfüllen) und Verkaufsstelle.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Balance = require(ReplicatedStorage.Shared.Config.Balance)
local Interaction = require(script.Parent.Interaction)
local MapBuilder = require(script.Parent.MapBuilder)
local StateSync = require(script.Parent.StateSync)
local Types = require(ReplicatedStorage.Shared.Types)
local World = require(ReplicatedStorage.Shared.Config.World)
local WorldState = require(script.Parent.WorldState)

local StationService = {}

local view: MapBuilder.MapView? = nil

local function onDeposit(player: Player, data: Types.PlayerData)
	if data.sand == 0 then
		Interaction.notify(player, "inventoryEmpty")
	elseif WorldState.deposit(data) == 0 then
		Interaction.notify(player, "bufferFull")
	end
end

local function onSell(player: Player)
	local earned = WorldState.sell()
	if earned == 0 then
		Interaction.notify(player, "noGold")
	else
		Interaction.notify(player, "sold", earned)
	end
end

-- Puffer und Goldbestand an den Anlagen anzeigen.
function StationService.refresh()
	if view then
		local world = WorldState.get()
		MapBuilder.showSieve(view.sieve, world.sieveBuffer, Balance.sieveBufferCapacity)
		MapBuilder.showShop(view.shop, world.gold, Balance.goldPrice)
	end
end

function StationService.start(map: MapBuilder.MapView)
	view = map
	StationService.refresh()

	local cooldown = Balance.stationCooldownSeconds
	Interaction.connect(map.sieve.prompt, "deposit", World.sieve, cooldown, function(player, data)
		onDeposit(player, data)
		StationService.refresh()
		StateSync.toAll()
	end)
	Interaction.connect(map.shop.prompt, "sell", World.shop, cooldown, function(player)
		onSell(player)
		StationService.refresh()
		StateSync.toAll()
	end)
end

return StationService
