--!strict
-- Gemeinsame Prüfung aller Tasten (ProximityPrompts): Daten geladen, Figur lebt, Reichweite, Abklingzeit.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Guards = require(ReplicatedStorage.Shared.Logic.Guards)
local PlayerState = require(script.Parent.PlayerState)
local Types = require(ReplicatedStorage.Shared.Types)
local World = require(ReplicatedStorage.Shared.Config.World)

local Interaction = {}

export type Kind = "collect" | "deposit" | "sell" | "purchase" | "setClosed"

local lastUse: { [Player]: { [Kind]: number } } = {}

-- Position der lebenden Spielfigur, sonst nil
local function getPosition(player: Player): Vector3?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root.Position
	end
	return nil
end

-- Prüft die Abklingzeit und startet sie neu, wenn sie abgelaufen ist.
function Interaction.tryUse(player: Player, kind: Kind, cooldownSeconds: number): boolean
	local uses = lastUse[player] or {}
	local now = os.clock()
	if not Guards.isCooldownOver(uses[kind], now, cooldownSeconds) then
		return false
	end
	uses[kind] = now
	lastUse[player] = uses
	return true
end

-- Die Abklingzeit gilt je Spieler und Art, also für alle Sandfelder zusammen.
function Interaction.connect(
	prompt: ProximityPrompt,
	kind: Kind,
	point: World.Point,
	cooldownSeconds: number,
	handler: (player: Player, data: Types.PlayerData) -> ()
)
	prompt.Triggered:Connect(function(player: Player)
		local data = PlayerState.get(player)
		local position = getPosition(player)
		if data == nil or position == nil or not Guards.isInReach(position.X, position.Z, point) then
			return
		end
		if Interaction.tryUse(player, kind, cooldownSeconds) then
			handler(player, data)
		end
	end)
end

function Interaction.notify(player: Player, notice: Types.NoticeId, amount: number?)
	ReplicatedStorage.Remotes.Notify:FireClient(player, notice, amount)
end

function Interaction.start()
	Players.PlayerRemoving:Connect(function(player: Player)
		lastUse[player] = nil
	end)
end

return Interaction
