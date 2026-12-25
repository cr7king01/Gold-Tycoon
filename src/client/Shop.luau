--!strict
-- Kaufmenü. Zeigt die Angebote des Servers und sendet nur die ID des gewünschten Gegenstands.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared:WaitForChild("Logic"):WaitForChild("Format"))
local Types = require(Shared:WaitForChild("Types"))

local Shop = {}

type ItemText = {
	title: string,
	formatValue: (value: number) -> string,
}
type Row = {
	title: TextLabel,
	detail: TextLabel,
	button: TextButton,
}

local ITEM_TEXTS: { [string]: ItemText } = {
	inventory = {
		title = "Inventar",
		formatValue = function(value)
			return `{value} Sand`
		end,
	},
	collectAmount = {
		title = "Schaufel",
		formatValue = function(value)
			return `{value} Sand pro Druck`
		end,
	},
	sieveSpeed = {
		title = "Siebtempo",
		formatValue = function(value)
			return `{value} Sand/s`
		end,
	},
	goldYield = {
		title = "Goldausbeute",
		formatValue = function(value)
			return `{Format.oneDecimal(value / 100)} %`
		end,
	},
	collector = {
		title = "Sammelmaschine",
		formatValue = function(value)
			return `{value} Sand/s`
		end,
	},
}
local SCOPE_TEXTS: { [Types.Scope]: string } = {
	personal = "nur für dich",
	world = "für alle",
}

local ROW_HEIGHT = 62
local HEADER_HEIGHT = 44
local PADDING = 10
local BUTTON_WIDTH = 120
local PANEL_COLOR = Color3.fromRGB(30, 25, 20)
local ROW_COLOR = Color3.fromRGB(58, 48, 38)
local TEXT_COLOR = Color3.fromRGB(255, 255, 255)
local DETAIL_COLOR = Color3.fromRGB(205, 190, 165)
local BUY_COLOR = Color3.fromRGB(70, 140, 70)
local LOCKED_COLOR = Color3.fromRGB(95, 90, 85)

local gui = Instance.new("ScreenGui")
gui.Name = "Shop"
gui.ResetOnSpawn = false

local function styleText(label: TextLabel | TextButton, size: number)
	label.Font = Enum.Font.GothamBold
	label.TextSize = size
	label.TextColor3 = TEXT_COLOR
	label.BorderSizePixel = 0
end

local function createLabel(name: string, size: number, parent: Instance): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = parent
	styleText(label, size)
	return label
end

local function createButton(name: string, text: string, parent: Instance): TextButton
	local button = Instance.new("TextButton")
	button.Name = name
	button.Text = text
	button.BackgroundColor3 = BUY_COLOR
	button.Parent = parent
	styleText(button, 16)
	return button
end

-- Direkt unter der Anzeigetafel des HUD
local toggleButton = createButton("Toggle", "Upgrades", gui)
toggleButton.Position = UDim2.new(0, 12, 0.4, 96)
toggleButton.Size = UDim2.fromOffset(270, 40)

local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.new(0, 480, 0.85, 0)
panel.BackgroundColor3 = PANEL_COLOR
panel.BackgroundTransparency = 0.1
panel.BorderSizePixel = 0
panel.Visible = false
panel.Parent = gui

local sizeLimit = Instance.new("UISizeConstraint")
sizeLimit.Parent = panel

local header = createLabel("Header", 20, panel)
header.Position = UDim2.fromOffset(PADDING, 0)
header.Size = UDim2.new(1, -HEADER_HEIGHT - PADDING, 0, HEADER_HEIGHT)
header.Text = "Upgrades"

local closeButton = createButton("Close", "X", panel)
closeButton.AnchorPoint = Vector2.new(1, 0)
closeButton.Position = UDim2.new(1, -6, 0, 6)
closeButton.Size = UDim2.fromOffset(32, 32)
closeButton.BackgroundColor3 = LOCKED_COLOR

-- Auf kleinen Bildschirmen lässt sich die Liste scrollen.
local list = Instance.new("ScrollingFrame")
list.Name = "List"
list.Position = UDim2.fromOffset(PADDING, HEADER_HEIGHT)
list.Size = UDim2.new(1, -PADDING * 2, 1, -HEADER_HEIGHT - PADDING)
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.ScrollBarThickness = 6
list.Parent = panel

local rows: { [string]: Row } = {}
local rowCount = 0

local function createRow(itemId: string, onBuy: (itemId: string) -> ()): Row
	local frame = Instance.new("Frame")
	frame.Name = itemId
	frame.Position = UDim2.fromOffset(0, rowCount * ROW_HEIGHT)
	frame.Size = UDim2.new(1, -8, 0, ROW_HEIGHT - 6)
	frame.BackgroundColor3 = ROW_COLOR
	frame.BorderSizePixel = 0
	frame.Parent = list

	rowCount += 1
	list.CanvasSize = UDim2.fromOffset(0, rowCount * ROW_HEIGHT)
	sizeLimit.MaxSize = Vector2.new(480, HEADER_HEIGHT + PADDING + rowCount * ROW_HEIGHT)

	local textWidth = UDim2.new(1, -BUTTON_WIDTH - PADDING * 3, 0, 24)
	local title = createLabel("Title", 16, frame)
	title.Position = UDim2.fromOffset(PADDING, 5)
	title.Size = textWidth
	local detail = createLabel("Detail", 14, frame)
	detail.Position = UDim2.fromOffset(PADDING, 28)
	detail.Size = textWidth
	detail.TextColor3 = DETAIL_COLOR

	local button = createButton("Buy", "", frame)
	button.AnchorPoint = Vector2.new(1, 0.5)
	button.Position = UDim2.new(1, -PADDING, 0.5, 0)
	button.Size = UDim2.fromOffset(BUTTON_WIDTH, 38)
	button.Activated:Connect(function()
		onBuy(itemId)
	end)

	return { title = title, detail = detail, button = button }
end

local function showOffer(row: Row, offer: Types.Offer, money: number)
	local text = ITEM_TEXTS[offer.id]
	local scope = SCOPE_TEXTS[offer.scope]
	row.title.Text = if offer.maxLevel > 1
		then `{text.title} {offer.level}/{offer.maxLevel} ({scope})`
		else `{text.title} ({scope})`

	local price = offer.price
	if price == nil then
		row.detail.Text = text.formatValue(offer.value)
		row.button.Text = if offer.maxLevel > 1 then "Maximum" else "Gekauft"
		row.button.BackgroundColor3 = LOCKED_COLOR
	else
		row.detail.Text = `{text.formatValue(offer.value)} > {text.formatValue(offer.nextValue)}`
		row.button.Text = `{Format.integer(price)} Geld`
		row.button.BackgroundColor3 = if money >= price then BUY_COLOR else LOCKED_COLOR
	end
end

local buyHandler: (itemId: string) -> () = function() end

function Shop.show(state: Types.ClientState)
	for _, offer in state.offers do
		local row = rows[offer.id]
		if row == nil then
			row = createRow(offer.id, function(itemId)
				buyHandler(itemId)
			end)
			rows[offer.id] = row
		end
		showOffer(row, offer, state.money)
	end
	header.Text = `Upgrades - {Format.integer(state.money)} Geld`
end

function Shop.start(onBuy: (itemId: string) -> ())
	buyHandler = onBuy
	toggleButton.Activated:Connect(function()
		panel.Visible = not panel.Visible
	end)
	closeButton.Activated:Connect(function()
		panel.Visible = false
	end)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

return Shop
