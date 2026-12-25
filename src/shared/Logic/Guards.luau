--!strict
-- Prüfungen, die der Server vor jeder Handlung ausführt.

local World = require("../Config/World")

local Guards = {}

-- Waagerechter Abstand, die Höhe spielt auf der flachen Karte keine Rolle.
function Guards.isInReach(playerX: number, playerZ: number, target: World.Point): boolean
	local dx, dz = playerX - target.x, playerZ - target.z
	local reach = World.promptReach + World.reachTolerance
	-- Bei NaN ist der Vergleich falsch, also gilt der Spieler als nicht in Reichweite.
	return dx * dx + dz * dz <= reach * reach
end

function Guards.isCooldownOver(lastUse: number?, now: number, cooldownSeconds: number): boolean
	return lastUse == nil or now - lastUse >= cooldownSeconds
end

return Guards
