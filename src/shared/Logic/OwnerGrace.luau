--!strict
-- Schonfrist: Wie lange läuft eine Welt ohne ihren Besitzer weiter?

local Lobby = require("../Config/Lobby")

local OwnerGrace = {}

-- Verbleibende Sekunden, 0 bedeutet Sitzung beenden, nil bedeutet Besitzer ist da.
-- ownerLeftAt: Zeitpunkt, seit dem der Besitzer fehlt
function OwnerGrace.getRemaining(ownerLeftAt: number?, guestCount: number, now: number): number?
	if ownerLeftAt == nil then
		return nil
	end
	-- Ohne Gäste gibt es niemanden, für den die Welt offen bleiben müsste.
	if guestCount == 0 then
		return 0
	end
	return math.max(math.ceil(ownerLeftAt + Lobby.ownerGrace - now), 0)
end

return OwnerGrace
