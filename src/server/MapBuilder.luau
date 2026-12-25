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

export type SieveView = {
	fill: Part,
	prompt: ProximityPrompt,
}

export type ShopView = {
	prompt: ProximityPrompt,
}

export type CollectorView = {
	model: Folder,
	parent: Instance,
}

export type MapView = {
	fields: { FieldView },
	sieve: SieveView,
	shop: ShopView,
	collector: CollectorView,
}

local GROUND_COLOR = Color3.fromRGB(214, 178, 112)
local WALL_COLOR = Color3.fromRGB(168, 120, 72)
local FIELD_COLOR = Color3.fromRGB(190, 145, 80)
local MOUND_COLOR = Color3.fromRGB(240, 205, 120)
local METAL_COLOR = Color3.fromRGB(110, 118, 128)
local DARK_METAL_COLOR = Color3.fromRGB(62, 68, 76)
local GOLD_COLOR = Color3.fromRGB(255, 200, 40)
local GROUND_THICKNESS = 4
local FIELD_THICKNESS = 0.2
local PLATE_THICKNESS = 0.4
local SIEVE_FILL_BOTTOM = 7
local SIEVE_FILL_HEIGHT = 9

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

local function createMetal(name: string, size: Vector3, position: Vector3, color: Color3, parent: Instance): Part
	local part = createPart(name, size, position, color, parent)
	part.Material = Enum.Material.Metal
	return part
end

local function createPrompt(actionText: string, parent: Instance): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = actionText
	prompt.MaxActivationDistance = World.promptReach
	prompt.RequiresLineOfSight = false
	prompt.Parent = parent
	return prompt
end

-- Schwebende Beschriftung
local function createSign(text: string, height: number, parent: Instance)
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "Sign"
	billboard.Size = UDim2.fromScale(14, 3)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, height, 0)
	billboard.Parent = parent

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	label.TextStrokeTransparency = 0.4
	label.Text = text
	label.Parent = billboard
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

	return { mound = mound, prompt = createPrompt("Sand sammeln", base) }
end

-- Turm auf vier Beinen. Die Säule hinter Glas zeigt den Siebpuffer.
local function buildSieve(parent: Instance): SieveView
	local x, z = World.sieve.x, World.sieve.z
	local base = createMetal("Sieve", Vector3.new(16, PLATE_THICKNESS, 16), Vector3.new(x, PLATE_THICKNESS / 2, z), METAL_COLOR, parent)

	for _, corner in { { -5, -5 }, { -5, 5 }, { 5, -5 }, { 5, 5 } } do
		createMetal("Leg", Vector3.new(1, 20, 1), Vector3.new(x + corner[1], 10, z + corner[2]), DARK_METAL_COLOR, base)
	end
	createMetal("Screen", Vector3.new(11, 1, 11), Vector3.new(x, 6.5, z), DARK_METAL_COLOR, base)
	createMetal("Funnel", Vector3.new(4, 2, 4), Vector3.new(x, 5, z), METAL_COLOR, base)
	createMetal("Roof", Vector3.new(13, 1, 13), Vector3.new(x, 20.5, z), METAL_COLOR, base)
	createMetal("Beacon", Vector3.new(3, 5, 3), Vector3.new(x, 23.5, z), GOLD_COLOR, base)

	local glass = createMetal(
		"Glass",
		Vector3.new(8, SIEVE_FILL_HEIGHT, 8),
		Vector3.new(x, SIEVE_FILL_BOTTOM + SIEVE_FILL_HEIGHT / 2, z),
		Color3.fromRGB(200, 225, 235),
		base
	)
	glass.Material = Enum.Material.Glass
	glass.Transparency = 0.7

	local fill = createPart("Fill", Vector3.new(7, 1, 7), Vector3.new(x, SIEVE_FILL_BOTTOM, z), MOUND_COLOR, base)
	createSign("Siebanlage", 28, base)
	return { fill = fill, prompt = createPrompt("Sand einfüllen", base) }
end

local function buildShop(parent: Instance): ShopView
	local x, z = World.shop.x, World.shop.z
	local base = createMetal("Shop", Vector3.new(14, PLATE_THICKNESS, 10), Vector3.new(x, PLATE_THICKNESS / 2, z), METAL_COLOR, parent)
	createMetal("Counter", Vector3.new(10, 3, 2), Vector3.new(x, 1.9, z), DARK_METAL_COLOR, base)
	for _, corner in { { -6, -4 }, { -6, 4 }, { 6, -4 }, { 6, 4 } } do
		createMetal("Post", Vector3.new(0.6, 10, 0.6), Vector3.new(x + corner[1], 5, z + corner[2]), DARK_METAL_COLOR, base)
	end
	createMetal("Roof", Vector3.new(15, 0.6, 11), Vector3.new(x, 10.3, z), GOLD_COLOR, base)
	createSign("Verkauf", 13, base)
	return { prompt = createPrompt("Gold verkaufen", base) }
end

-- Wird gebaut, aber erst nach dem Kauf in die Karte gehängt.
local function buildCollector(parent: Instance): CollectorView
	local model = Instance.new("Folder")
	model.Name = "Collector"

	local x, z = World.collector.x, World.collector.z
	local base = createMetal("Body", Vector3.new(8, 5, 6), Vector3.new(x, 3.5, z), METAL_COLOR, model)
	createMetal("Tracks", Vector3.new(9, 1, 7), Vector3.new(x, 0.5, z), DARK_METAL_COLOR, model)
	createMetal("Scoop", Vector3.new(2, 2, 7), Vector3.new(x - 5, 1.5, z), GOLD_COLOR, model)

	-- Rohr vom Gehäuse zum Glasbehälter der Siebanlage
	local pipeStart, pipeEnd = x + 2, World.sieve.x - 4
	createMetal("PipeUp", Vector3.new(1, 8, 1), Vector3.new(pipeStart, 10, z), DARK_METAL_COLOR, model)
	createMetal(
		"PipeAcross",
		Vector3.new(pipeEnd - pipeStart, 1, 1),
		Vector3.new((pipeStart + pipeEnd) / 2, 13.5, z),
		DARK_METAL_COLOR,
		model
	)
	createSign("Sammelmaschine", 14, base)
	return { model = model, parent = parent }
end

function MapBuilder.build(): MapView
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

	local sieve = buildSieve(map)
	local shop = buildShop(map)

	local collector = buildCollector(map)

	map.Parent = Workspace
	return { fields = fields, sieve = sieve, shop = shop, collector = collector }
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

function MapBuilder.showSieve(view: SieveView, buffer: number, capacity: number)
	local height = math.max(SIEVE_FILL_HEIGHT * buffer / capacity, 0.05)
	local fill = view.fill
	fill.Size = Vector3.new(fill.Size.X, height, fill.Size.Z)
	fill.Position = Vector3.new(fill.Position.X, SIEVE_FILL_BOTTOM + height / 2, fill.Position.Z)
	fill.Transparency = if buffer == 0 then 1 else 0
	view.prompt.ObjectText = `Siebpuffer {buffer}/{capacity}`
end

function MapBuilder.showShop(view: ShopView, gold: number, price: number)
	view.prompt.ObjectText = `{gold} Gold zu je {price} Geld`
end

function MapBuilder.showCollector(view: CollectorView, isOwned: boolean)
	view.model.Parent = if isOwned then view.parent else nil
end

return MapBuilder
