--!strict
-- Anfangszustand für Welt, Spieler und Sandfelder.

local Balance = require("../Config/Balance")
local Types = require("../Types")

local State = {}

function State.newWorld(): Types.WorldData
	return {
		money = 0,
		gold = 0,
		goldRemainder = 0,
		sieveBuffer = 0,
		upgrades = { sieveSpeed = 0, goldYield = 0 },
		machines = { collector = 0 },
	}
end

function State.newPlayer(): Types.PlayerData
	return {
		sand = 0,
		upgrades = { collectAmount = 0, inventory = 0 },
	}
end

function State.newField(): Types.FieldState
	return { sand = Balance.fieldCapacity }
end

return State
