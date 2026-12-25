--!strict
-- Kleine Plattform der Lobby aus einfachen Parts. Die Wände verhindern, dass jemand herunterfällt.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Lobby = require(ReplicatedStorage.Shared.Config.Lobby)

local LobbyMap = {}

local GROUND_COLOR = Color3.fromRGB(214, 178, 112)
local WALL_COLOR = Color3.fromRGB(168, 120, 72)
local THICKNESS = 2

local function createPart(name: string, size: Vector3, position: Vector3, color: Color3, parent: Instance)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.Position = position
	part.Color = color
	part.Material = Enum.Material.Sand
	part.Parent = parent
end

function LobbyMap.build()
	local map = Instance.new("Folder")
	map.Name = "Map"

	local size, height = Lobby.platformSize, Lobby.wallHeight
	createPart("Ground", Vector3.new(size, THICKNESS, size), Vector3.new(0, -THICKNESS / 2, 0), GROUND_COLOR, map)
	-- Sichtbar niedrig, darüber eine unsichtbare Wand gegen Hinüberspringen
	local offset = (size - THICKNESS) / 2
	for _, side in { { 0, -1 }, { 0, 1 }, { -1, 0 }, { 1, 0 } } do
		local x, z = side[1], side[2]
		local length = if x == 0 then size else THICKNESS
		local depth = if x == 0 then THICKNESS else size
		createPart("Wall", Vector3.new(length, height, depth), Vector3.new(x * offset, height / 2, z * offset), WALL_COLOR, map)

		local barrier = Instance.new("Part")
		barrier.Name = "Barrier"
		barrier.Anchored = true
		barrier.Transparency = 1
		barrier.Size = Vector3.new(length, height * 10, depth)
		barrier.Position = Vector3.new(x * offset, height * 6, z * offset)
		barrier.Parent = map
	end

	local spawnLocation = Instance.new("SpawnLocation")
	spawnLocation.Name = "Spawn"
	spawnLocation.Anchored = true
	spawnLocation.Size = Vector3.new(16, 1, 16)
	spawnLocation.Position = Vector3.new(0, 0.5, 0)
	spawnLocation.Color = Color3.fromRGB(120, 130, 140)
	spawnLocation.Material = Enum.Material.Metal
	spawnLocation.Parent = map

	map.Parent = Workspace
end

return LobbyMap
