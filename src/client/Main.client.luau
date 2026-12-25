--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hud = require(script.Parent:WaitForChild("Hud"))
local Shop = require(script.Parent:WaitForChild("Shop"))

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local stateSync = remotes:WaitForChild("StateSync") :: RemoteEvent
local notify = remotes:WaitForChild("Notify") :: RemoteEvent
local requestSetClosed = remotes:WaitForChild("RequestSetClosed") :: RemoteEvent
local requestPurchase = remotes:WaitForChild("RequestPurchase") :: RemoteEvent

Hud.start(function(value: boolean)
	requestSetClosed:FireServer(value)
end)
Shop.start(function(itemId: string)
	requestPurchase:FireServer(itemId)
end)

stateSync.OnClientEvent:Connect(function(state)
	Hud.show(state)
	Shop.show(state)
end)
notify.OnClientEvent:Connect(Hud.notify)
