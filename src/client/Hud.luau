--!strict
-- Anzeige. Rechnet nichts, zeigt nur den Zustand vom Server.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Types"))

local Hud = {}

local NOTICE_SECONDS = 2
local NOTICE_TEXTS: { [Types.NoticeId]: string } = {
	inventoryFull = "Inventar voll",
	fieldEmpty = "Dieses Feld ist leer und wächst nach",
}
local NORMAL_COLOR = Color3.fromRGB(255, 255, 255)
local FULL_COLOR = Color3.fromRGB(255, 190, 80)

local function createLabel(name: string, position: UDim2, anchor: Vector2, parent: Instance): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.AnchorPoint = anchor
	label.Position = position
	label.Size = UDim2.fromOffset(300, 44)
	label.BackgroundColor3 = Color3.fromRGB(30, 25, 20)
	label.BackgroundTransparency = 0.3
	label.BorderSizePixel = 0
	label.Font = Enum.Font.GothamBold
	label.TextSize = 20
	label.TextColor3 = NORMAL_COLOR
	label.Text = ""
	label.Parent = parent
	return label
end

local gui = Instance.new("ScreenGui")
gui.Name = "Hud"
gui.ResetOnSpawn = false

local inventoryLabel = createLabel("Inventory", UDim2.new(0.5, 0, 0, 12), Vector2.new(0.5, 0), gui)
inventoryLabel.Text = "Sand: wird geladen"
local noticeLabel = createLabel("Notice", UDim2.new(0.5, 0, 0, 64), Vector2.new(0.5, 0), gui)
noticeLabel.Size = UDim2.fromOffset(420, 40)
noticeLabel.Visible = false

local noticeCount = 0

function Hud.show(state: Types.ClientState)
	inventoryLabel.Text = `Sand: {state.sand} / {state.inventoryCapacity}`
	inventoryLabel.TextColor3 = if state.sand >= state.inventoryCapacity then FULL_COLOR else NORMAL_COLOR
end

function Hud.notify(notice: Types.NoticeId)
	noticeCount += 1
	local current = noticeCount
	noticeLabel.Text = NOTICE_TEXTS[notice]
	noticeLabel.Visible = true
	task.delay(NOTICE_SECONDS, function()
		-- Nur ausblenden, wenn inzwischen kein neuer Hinweis kam
		if noticeCount == current then
			noticeLabel.Visible = false
		end
	end)
end

function Hud.start()
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

return Hud
