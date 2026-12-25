--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hud = require(script.Parent:WaitForChild("Hud"))

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local stateSync = remotes:WaitForChild("StateSync") :: RemoteEvent
local notify = remotes:WaitForChild("Notify") :: RemoteEvent

Hud.start()
stateSync.OnClientEvent:Connect(Hud.show)
notify.OnClientEvent:Connect(Hud.notify)
