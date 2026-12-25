--!strict
-- Baut die Karte aus einfachen Parts.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local World = require(ReplicatedStorage.Shared.Config.World)

local MapBuilder = {}

export type FieldView = {
	mound: Part,
	prompt: ProximityPrompt,
}

local GROUND_COLOR = Color3.fromRGB(214, 178, 112)
local WALL_COLOR = Color3.fromRGB(168, 120, 72)
local FIELD_COLOR = Color3.fromRGB(190, 145, 80)
local MOUND_COLOR = Color3.fromRGB(240, 205, 120)
local GROUND_THICKNESS = 4
local FIELD_THICKNESS = 0.2

local function createPart(name: string, size: Vector3, position: Vector3, color: Color3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.Position = position
	part.Color = color
	part.Material = Enum.Material.Sand
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function buildWalls(parent: Instance)
	local size, height, thickness = World.groundSize, World.wallHeight, World.wallThickness
	local offset = (size - thickness) / 2
	local alongX = Vector3.new(size, height, thickness)
	local alongZ = Vector3.new(thickness, height, size)
	createPart("WallNorth", alongX, Vector3.new(0, height / 2, -offset), WALL_COLOR, parent)
	createPart("WallSouth", alongX, Vector3.new(0, height / 2, offset), WALL_COLOR, parent)
	createPart("WallWest", alongZ, Vector3.new(-offset, height / 2, 0), WALL_COLOR, parent)
	createPart("WallEast", alongZ, Vector3.new(offset, height / 2, 0), WALL_COLOR, parent)
end

local function buildField(index: number, point: World.Point, parent: Instance): FieldView
	local size = World.fieldSize
	local base = createPart(
		`Field{index}`,
		Vector3.new(size, FIELD_THICKNESS, size),
		Vector3.new(point.x, FIELD_THICKNESS / 2, point.z),
		FIELD_COLOR,
		parent
	)

	-- Der Sandhaufen zeigt nur den Füllstand und blockiert niemanden.
	local mound = createPart(
		"Mound",
		Vector3.new(size - 2, World.moundMaxHeight, size - 2),
		Vector3.new(point.x, World.moundMaxHeight / 2, point.z),
		MOUND_COLOR,
		base
	)
	mound.CanCollide = false

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Sand sammeln"
	prompt.MaxActivationDistance = World.promptReach
	prompt.RequiresLineOfSight = false
	prompt.Parent = base

	return { mound = mound, prompt = prompt }
end

function MapBuilder.build(): { FieldView }
	local map = Instance.new("Folder")
	map.Name = "Map"

	local size = World.groundSize
	createPart(
		"Ground",
		Vector3.new(size, GROUND_THICKNESS, size),
		Vector3.new(0, -GROUND_THICKNESS / 2, 0),
		GROUND_COLOR,
		map
	)
	buildWalls(map)

	local spawnLocation = Instance.new("SpawnLocation")
	spawnLocation.Name = "Spawn"
	spawnLocation.Anchored = true
	spawnLocation.Size = Vector3.new(10, 1, 10)
	spawnLocation.Position = Vector3.new(World.spawn.x, 0.5, World.spawn.z)
	spawnLocation.Color = Color3.fromRGB(120, 130, 140)
	spawnLocation.Material = Enum.Material.Metal
	spawnLocation.Parent = map

	local fields: { FieldView } = {}
	for index, point in World.fields do
		fields[index] = buildField(index, point, map)
	end

	map.Parent = Workspace
	return fields
end

-- Höhe des Sandhaufens und Text der Taste an den Füllstand anpassen.
function MapBuilder.showField(view: FieldView, sand: number, capacity: number)
	local height = math.max(World.moundMaxHeight * sand / capacity, 0.05)
	local mound = view.mound
	mound.Size = Vector3.new(mound.Size.X, height, mound.Size.Z)
	mound.Position = Vector3.new(mound.Position.X, FIELD_THICKNESS + height / 2, mound.Position.Z)
	mound.Transparency = if sand == 0 then 1 else 0
	view.prompt.ObjectText = `Sandfeld {sand}/{capacity}`
end

return MapBuilder
