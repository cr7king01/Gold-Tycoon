--!strict
-- Offline-Fortschritt: nur Maschinen und Sieb laufen, verkauft wird nichts.

local Balance = require("../Config/Balance")
local Production = require("./Production")
local Types = require("../Types")

local Offline = {}

-- Anzahl der Produktionsschritte für eine Abwesenheit in Sekunden.
function Offline.getSteps(elapsedSeconds: number): number
	-- Der Vergleich fängt auch NaN und eine rückwärts laufende Uhr ab.
	if not (elapsedSeconds > 0) then
		return 0
	end
	local limited = math.min(elapsedSeconds, Balance.offlineMaxSeconds)
	return math.floor(limited * Balance.offlineEfficiencyPercent / 100)
end

-- Verändert die Welt und gibt das gewonnene Gold zurück.
-- Höchstens 5760 Schritte, deshalb genügt die normale Tick-Berechnung.
function Offline.apply(world: Types.WorldData, elapsedSeconds: number): number
	local gained = 0
	for _ = 1, Offline.getSteps(elapsedSeconds) do
		gained += Production.step(world).goldGained
	end
	return gained
end

return Offline
