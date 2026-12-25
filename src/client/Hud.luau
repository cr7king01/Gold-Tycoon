--!strict
-- Anzeige. Rechnet nichts, zeigt nur den Zustand vom Server.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared:WaitForChild("Logic"):WaitForChild("Format"))
local Types = require(Shared:WaitForChild("Types"))

local Hud = {}

local NOTICE_SECONDS = 2
local OFFLINE_NOTICE_SECONDS = 8
local NOTICE_TEXTS: { [Types.NoticeId]: string } = {
	inventoryFull = "Inventar voll. Bring den Sand zur Siebanlage.",
	inventoryEmpty = "Du hast keinen Sand dabei",
	fieldEmpty = "Dieses Feld ist leer und wächst nach",
	bufferFull = "Siebpuffer ist voll",
	noGold = "Noch kein Gold zum Verkaufen",
	sold = "Gold verkauft: +%s Geld",
	purchased = "Gekauft",
	notEnoughMoney = "Nicht genug Geld",
	maxLevel = "Nicht weiter ausbaubar",
}
local BOTTLENECK_TEXTS: { [Types.Bottleneck]: string } = {
	sieve = "Sieb zu langsam",
	sand = "zu wenig Sand",
}
local SAVE_TEXTS: { [Types.SaveStatus]: string } = {
	ok = "",
	retrying = "Speichern gerade nicht möglich, neuer Versuch läuft",
	locked = "Der Spielstand ist noch auf einem anderen Server aktiv.\nHier wird nichts gespeichert. Tritt in 5 Minuten neu bei.",
	unavailable = "Der Spielstand konnte nicht geladen werden.\nIn dieser Sitzung wird nichts gespeichert.",
}
local ROW_HEIGHT = 26
local PANEL_WIDTH = 270
local PADDING = 10
local NORMAL_COLOR = Color3.fromRGB(255, 255, 255)
local WARN_COLOR = Color3.fromRGB(255, 190, 80)
local NAME_COLOR = Color3.fromRGB(205, 190, 165)
local PANEL_COLOR = Color3.fromRGB(30, 25, 20)

local gui = Instance.new("ScreenGui")
gui.Name = "Hud"
gui.ResetOnSpawn = false

local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.AnchorPoint = Vector2.new(0, 0.5)
panel.Position = UDim2.new(0, 12, 0.4, 0)
panel.BackgroundColor3 = PANEL_COLOR
panel.BackgroundTransparency = 0.3
panel.BorderSizePixel = 0
panel.Parent = gui

local function createText(name: string, parent: Instance): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Font = Enum.Font.GothamBold
	label.TextSize = 16
	label.TextColor3 = NORMAL_COLOR
	label.Parent = parent
	return label
end

local rowCount = 0
local function createRow(title: string): TextLabel
	local y = PADDING + rowCount * ROW_HEIGHT
	rowCount += 1
	panel.Size = UDim2.fromOffset(PANEL_WIDTH, PADDING * 2 + rowCount * ROW_HEIGHT)

	local name = createText(`{title}Name`, panel)
	name.Position = UDim2.fromOffset(PADDING, y)
	name.Size = UDim2.fromOffset(100, ROW_HEIGHT)
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.TextColor3 = NAME_COLOR
	name.Text = title

	local value = createText(`{title}Value`, panel)
	value.Position = UDim2.fromOffset(PADDING + 100, y)
	value.Size = UDim2.fromOffset(PANEL_WIDTH - PADDING * 2 - 100, ROW_HEIGHT)
	value.TextXAlignment = Enum.TextXAlignment.Right
	value.Text = "..."
	return value
end

local moneyValue = createRow("Geld")
local goldValue = createRow("Gold")
local rateValue = createRow("Produktion")
local sieveValue = createRow("Siebpuffer")
local inventoryValue = createRow("Dein Sand")
local bottleneckValue = createRow("Engpass")

local noticeLabel = createText("Notice", gui)
noticeLabel.AnchorPoint = Vector2.new(0.5, 0)
noticeLabel.Position = UDim2.new(0.5, 0, 0, 16)
noticeLabel.Size = UDim2.fromOffset(440, 40)
noticeLabel.BackgroundColor3 = PANEL_COLOR
noticeLabel.BackgroundTransparency = 0.3
noticeLabel.Text = "Spielstand wird geladen"

local saveLabel = createText("SaveStatus", gui)
saveLabel.AnchorPoint = Vector2.new(0.5, 0)
saveLabel.Position = UDim2.new(0.5, 0, 0, 62)
saveLabel.Size = UDim2.fromOffset(520, 48)
saveLabel.BackgroundColor3 = Color3.fromRGB(130, 40, 30)
saveLabel.BackgroundTransparency = 0.1
saveLabel.Visible = false

-- Nur für den Besitzer, unter dem Knopf des Kaufmenüs
local closedButton = Instance.new("TextButton")
closedButton.Name = "WorldClosed"
closedButton.Position = UDim2.new(0, 12, 0.4, 142)
closedButton.Size = UDim2.fromOffset(270, 34)
closedButton.BackgroundColor3 = Color3.fromRGB(95, 90, 85)
closedButton.BorderSizePixel = 0
closedButton.Font = Enum.Font.GothamBold
closedButton.TextSize = 14
closedButton.TextColor3 = NORMAL_COLOR
closedButton.Visible = false
closedButton.Parent = gui

local isWorldClosed = false
local hasState = false
local noticeCount = 0

local function showFillState(label: TextLabel, amount: number, capacity: number)
	label.Text = `{Format.integer(amount)} / {Format.integer(capacity)}`
	label.TextColor3 = if amount >= capacity then WARN_COLOR else NORMAL_COLOR
end

local function showNotice(text: string, seconds: number)
	noticeCount += 1
	local current = noticeCount
	noticeLabel.Text = text
	noticeLabel.Visible = true
	task.delay(seconds, function()
		-- Nur ausblenden, wenn inzwischen kein neuer Hinweis kam
		if noticeCount == current then
			noticeLabel.Visible = false
		end
	end)
end

-- Probleme beim Speichern gehen vor, danach die Schonfrist.
local function showBanner(state: Types.ClientState)
	local seconds = state.ownerReturnSeconds
	if state.saveStatus ~= "ok" then
		saveLabel.Text = SAVE_TEXTS[state.saveStatus]
		saveLabel.Visible = true
	elseif seconds then
		saveLabel.Text = string.format(
			"Der Besitzer ist weg. Kommt er nicht zurück, endet die Sitzung in %d:%02d.",
			seconds // 60,
			seconds % 60
		)
		saveLabel.Visible = true
	else
		saveLabel.Visible = false
	end
end

function Hud.show(state: Types.ClientState)
	moneyValue.Text = Format.integer(state.money)
	goldValue.Text = Format.integer(state.gold)
	rateValue.Text = `{Format.oneDecimal(state.goldPerMinute)} Gold/min`
	showFillState(sieveValue, state.sieveBuffer, state.sieveCapacity)
	showFillState(inventoryValue, state.sand, state.inventoryCapacity)
	bottleneckValue.Text = BOTTLENECK_TEXTS[state.bottleneck]
	showBanner(state)
	closedButton.Visible = state.canCloseWorld
	closedButton.Text = if state.isWorldClosed then "Welt: geschlossen" else "Welt: offen für Freunde"
	isWorldClosed = state.isWorldClosed

	if not hasState then
		hasState = true
		noticeLabel.Visible = false
		if state.offlineGold > 0 then
			showNotice(`Während du weg warst: +{Format.integer(state.offlineGold)} Gold`, OFFLINE_NOTICE_SECONDS)
		end
	end
end

function Hud.notify(notice: Types.NoticeId, amount: number?)
	local text = NOTICE_TEXTS[notice]
	showNotice(if amount then string.format(text, Format.integer(amount)) else text, NOTICE_SECONDS)
end

function Hud.start(onSetClosed: (value: boolean) -> ())
	closedButton.Activated:Connect(function()
		onSetClosed(not isWorldClosed)
	end)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

return Hud
