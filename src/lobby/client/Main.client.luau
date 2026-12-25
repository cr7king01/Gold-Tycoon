--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Lobby = require(Config:WaitForChild("Lobby"))
local Places = require(Config:WaitForChild("Places"))
local Menu = require(script.Parent:WaitForChild("Menu"))

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local travelStatus = remotes:WaitForChild("TravelStatus") :: RemoteEvent
local friendWorlds = remotes:WaitForChild("FriendWorlds") :: RemoteEvent
local requestOwnWorld = remotes:WaitForChild("RequestOwnWorld") :: RemoteEvent
local requestFriendWorlds = remotes:WaitForChild("RequestFriendWorlds") :: RemoteEvent
local requestJoin = remotes:WaitForChild("RequestJoin") :: RemoteEvent

local names: { [number]: string } = {}

-- Fragt den Server, welche Freunde gerade eine Welt offen haben.
local function refresh()
	local ok, friends = pcall(function(): any
		return Players.LocalPlayer:GetFriendsOnlineAsync()
	end)
	if not ok then
		warn(`Freunde nicht abrufbar: {friends}`)
		Menu.showFriendsError()
		return
	end
	local ids: { number } = {}
	for _, friend in friends do
		-- PlaceId fehlt, wenn der Freund nicht im Spiel ist.
		if friend.PlaceId ~= nil and (friend.PlaceId == Places.world or friend.PlaceId == Places.lobby) then
			table.insert(ids, friend.VisitorId)
			names[friend.VisitorId] = friend.DisplayName or friend.UserName
		end
	end
	requestFriendWorlds:FireServer(ids)
end

travelStatus.OnClientEvent:Connect(Menu.showStatus)
friendWorlds.OnClientEvent:Connect(function(worlds)
	Menu.showWorlds(worlds, names)
end)

Menu.start({
	onOwnWorld = function()
		requestOwnWorld:FireServer()
	end,
	onJoin = function(ownerId: number)
		requestJoin:FireServer(ownerId)
	end,
	onRefresh = refresh,
})

-- Hinweis aus der Welt, etwa warum die Sitzung zu Ende ist
local arrival: any = TeleportService:GetLocalPlayerTeleportData()
if type(arrival) == "table" and type(arrival.message) == "string" then
	Menu.showMessage(arrival.message)
end

while true do
	refresh()
	task.wait(Lobby.friendWorldsInterval)
end
