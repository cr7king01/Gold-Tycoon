--!strict
-- Menü der Lobby. Zeigt nur an und meldet Klicks weiter.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Lobby = require(Shared:WaitForChild("Config"):WaitForChild("Lobby"))
local Types = require(Shared:WaitForChild("Types"))

local Menu = {}

export type Handlers = {
	onOwnWorld: () -> (),
	onJoin: (ownerId: number) -> (),
	onRefresh: () -> (),
}
type Row = { frame: Frame, title: TextLabel, button: TextButton, ownerId: number }

local STATUS_TEXTS: { [Types.TravelStatus]: string } = {
	traveling = "Du wirst in die Welt gebracht ...",
	failed = "Der Wechsel hat nicht geklappt. Bitte versuche es noch einmal.",
	unavailable = "Roblox antwortet gerade nicht. Bitte versuche es gleich noch einmal.",
	notSetUp = "Der Welt-Place ist noch nicht eingetragen.",
	notRunning = "Diese Welt ist nicht mehr offen.",
	notFriend = "Du kannst nur Welten deiner Roblox-Freunde betreten.",
	closed = "Diese Welt ist geschlossen.",
	full = "Diese Welt ist voll.",
}
local EMPTY_TEXT = "Gerade hat keiner deiner Freunde eine Welt offen."
local LOADING_TEXT = "Suche Welten deiner Freunde ..."
local ERROR_TEXT = "Freunde konnten nicht geladen werden."

local PADDING = 14
local ROW_HEIGHT = 50
local LIST_TOP = 178
local PANEL_SIZE = Vector2.new(460, 420)
local PANEL_COLOR = Color3.fromRGB(30, 25, 20)
local ROW_COLOR = Color3.fromRGB(58, 48, 38)
local TEXT_COLOR = Color3.fromRGB(255, 255, 255)
local HINT_COLOR = Color3.fromRGB(205, 190, 165)
local ACTIVE_COLOR = Color3.fromRGB(70, 140, 70)
local LOCKED_COLOR = Color3.fromRGB(95, 90, 85)

local gui = Instance.new("ScreenGui")
gui.Name = "LobbyMenu"
gui.ResetOnSpawn = false

local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromScale(0.92, 0.9)
panel.BackgroundColor3 = PANEL_COLOR
panel.BackgroundTransparency = 0.1
panel.BorderSizePixel = 0
panel.Parent = gui

local sizeLimit = Instance.new("UISizeConstraint")
sizeLimit.MaxSize = PANEL_SIZE
sizeLimit.Parent = panel

local function createLabel(name: string, textSize: number, color: Color3, parent: Instance): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = textSize
	label.TextColor3 = color
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = parent
	return label
end

local function createButton(name: string, text: string, textSize: number, parent: Instance): TextButton
	local button = Instance.new("TextButton")
	button.Name = name
	button.Text = text
	button.Font = Enum.Font.GothamBold
	button.TextSize = textSize
	button.TextColor3 = TEXT_COLOR
	button.BackgroundColor3 = ACTIVE_COLOR
	button.BorderSizePixel = 0
	button.Parent = parent
	return button
end

local title = createLabel("Title", 24, TEXT_COLOR, panel)
title.Position = UDim2.fromOffset(PADDING, 8)
title.Size = UDim2.new(1, -PADDING * 2, 0, 32)
title.Text = "Gold-Tycoon"

-- Hinweise und Fehler, bis zu zwei Zeilen
local statusLabel = createLabel("Status", 14, HINT_COLOR, panel)
statusLabel.Position = UDim2.fromOffset(PADDING, 40)
statusLabel.Size = UDim2.new(1, -PADDING * 2, 0, 36)
statusLabel.Text = ""

local ownButton = createButton("OwnWorld", "Meine Welt", 20, panel)
ownButton.Position = UDim2.fromOffset(PADDING, 80)
ownButton.Size = UDim2.new(1, -PADDING * 2, 0, 50)

local friendsLabel = createLabel("FriendsTitle", 16, TEXT_COLOR, panel)
friendsLabel.Position = UDim2.fromOffset(PADDING, 140)
friendsLabel.Size = UDim2.new(1, -PADDING * 3 - 130, 0, 32)
friendsLabel.Text = "Welten deiner Freunde"

local refreshButton = createButton("Refresh", "Aktualisieren", 14, panel)
refreshButton.AnchorPoint = Vector2.new(1, 0)
refreshButton.Position = UDim2.new(1, -PADDING, 0, 140)
refreshButton.Size = UDim2.fromOffset(130, 30)
refreshButton.BackgroundColor3 = LOCKED_COLOR

local list = Instance.new("ScrollingFrame")
list.Name = "List"
list.Position = UDim2.fromOffset(PADDING, LIST_TOP)
list.Size = UDim2.new(1, -PADDING * 2, 1, -LIST_TOP - PADDING)
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.ScrollBarThickness = 6
list.Parent = panel

local emptyLabel = createLabel("Empty", 14, HINT_COLOR, list)
emptyLabel.Size = UDim2.new(1, -8, 0, 40)
emptyLabel.Text = LOADING_TEXT

local rows: { Row } = {}
local isTraveling = false
local joinHandler: (ownerId: number) -> () = function() end

local function getRow(index: number): Row
	local existing = rows[index]
	if existing then
		return existing
	end
	local frame = Instance.new("Frame")
	frame.Name = `World{index}`
	frame.Position = UDim2.fromOffset(0, (index - 1) * ROW_HEIGHT)
	frame.Size = UDim2.new(1, -8, 0, ROW_HEIGHT - 6)
	frame.BackgroundColor3 = ROW_COLOR
	frame.BorderSizePixel = 0
	frame.Parent = list

	local rowTitle = createLabel("Name", 15, TEXT_COLOR, frame)
	rowTitle.Position = UDim2.fromOffset(10, 0)
	rowTitle.Size = UDim2.new(1, -140, 1, 0)
	rowTitle.TextTruncate = Enum.TextTruncate.AtEnd

	local button = createButton("Join", "", 14, frame)
	button.AnchorPoint = Vector2.new(1, 0.5)
	button.Position = UDim2.new(1, -8, 0.5, 0)
	button.Size = UDim2.fromOffset(110, 32)

	local row: Row = { frame = frame, title = rowTitle, button = button, ownerId = 0 }
	button.Activated:Connect(function()
		if not isTraveling then
			joinHandler(row.ownerId)
		end
	end)
	rows[index] = row
	return row
end

function Menu.showWorlds(worlds: { Types.FriendWorld }, names: { [number]: string })
	for index, world in worlds do
		local row = getRow(index)
		row.ownerId = world.ownerId
		row.title.Text = `{names[world.ownerId] or "Freund"} ({world.playerCount}/{Lobby.maxPlayersPerWorld})`
		row.button.Text = if world.status == "ok"
			then "Beitreten"
			elseif world.status == "full" then "Voll"
			else "Geschlossen"
		row.button.BackgroundColor3 = if world.status == "ok" then ACTIVE_COLOR else LOCKED_COLOR
		row.frame.Visible = true
	end
	for index = #worlds + 1, #rows do
		rows[index].frame.Visible = false
	end
	list.CanvasSize = UDim2.fromOffset(0, #worlds * ROW_HEIGHT)
	emptyLabel.Text = EMPTY_TEXT
	emptyLabel.Visible = #worlds == 0
end

function Menu.showFriendsError()
	Menu.showWorlds({}, {})
	emptyLabel.Text = ERROR_TEXT
end

function Menu.showMessage(text: string)
	statusLabel.Text = text
end

function Menu.showStatus(status: Types.TravelStatus)
	isTraveling = status == "traveling"
	statusLabel.Text = STATUS_TEXTS[status]
	ownButton.BackgroundColor3 = if isTraveling then LOCKED_COLOR else ACTIVE_COLOR
end

function Menu.start(handlers: Handlers)
	joinHandler = handlers.onJoin
	ownButton.Activated:Connect(function()
		if not isTraveling then
			handlers.onOwnWorld()
		end
	end)
	refreshButton.Activated:Connect(function()
		handlers.onRefresh()
	end)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

return Menu
