--!strict
-- Positionen und Maße der Karte in Studs. Reine Zahlen, damit auch die Simulation sie nutzen kann.
-- y = 0 ist die Oberfläche des Wüstenbodens.

export type Point = { x: number, z: number }

local groundSize = 200
local fieldRadius = 56 -- Abstand der Felder von der Siebanlage in der Mitte

-- Felder im Halbkreis um die Siebanlage
local function createFields(count: number): { Point }
	local fields: { Point } = {}
	for index = 1, count do
		local angle = math.pi * (index - 0.5) / count
		fields[index] = {
			x = math.round(math.cos(angle) * fieldRadius),
			z = math.round(math.sin(angle) * fieldRadius),
		}
	end
	return fields
end

return {
	groundSize = groundSize,
	wallHeight = 24,
	wallThickness = 4,

	spawn = { x = 0, z = 28 } :: Point,
	fields = createFields(8),
	fieldSize = 14,
	moundMaxHeight = 3,

	-- Gebaut werden Sieb und Verkaufsstelle in M3. Die Simulation nutzt die Plätze schon jetzt.
	sieve = { x = 0, z = 0 } :: Point,
	shop = { x = 0, z = -36 } :: Point,

	-- Reichweite, in der die Taste angezeigt wird
	promptReach = 12,
	-- Zuschlag bei der Serverprüfung, weil die Position des Spielers verzögert ankommt
	reachTolerance = 6,
}
