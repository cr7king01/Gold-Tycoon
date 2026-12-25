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

-- Liste von UserIds aus einer Client-Anfrage: höchstens max Einträge, nur ganze Zahlen, keine doppelten.
function Guards.readUserIds(value: unknown, max: number): { number }
	local ids: { number } = {}
	if type(value) ~= "table" then
		return ids
	end
	for index = 1, max do
		local id = (value :: any)[index]
		if id == nil then
			break
		end
		if type(id) == "number" and id % 1 == 0 and not table.find(ids, id) then
			table.insert(ids, id)
		end
	end
	return ids
end

return Guards
