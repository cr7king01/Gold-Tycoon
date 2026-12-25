--!strict
-- Regeln für Lobby und Weltserver. Alle Zeiten in Sekunden.

return {
	-- Muss mit der maximalen Spielerzahl des Place "Welt" im Creator Dashboard übereinstimmen.
	maxPlayersPerWorld = 4,

	-- So lange läuft die Welt weiter, wenn der Besitzer weg ist und noch Gäste da sind.
	ownerGrace = 180,

	-- Der Weltserver meldet sich in diesem Abstand. Ohne Meldung gilt er nach entryLifetime als beendet.
	heartbeatInterval = 20,
	entryLifetime = 90,
	-- Zuordnung Server -> Besitzer. Wird nur beim Start des Weltservers gelesen.
	serverLifetime = 600,

	-- Namen der Hash Maps im MemoryStore
	worldMapName = "Worlds",
	serverMapName = "Servers",
	lookupDelays = { 1, 2, 4 },

	teleportAttempts = 3,
	teleportRetryDelay = 2,
	teleportFloodDelay = 15, -- wenn Roblox zu viele Teleports meldet
	-- Ist ein Spieler danach noch da, gilt der Teleport als gescheitert.
	teleportTimeout = 25,
	closedCooldown = 1,

	-- Lobby
	travelCooldown = 1,
	friendWorldsCooldown = 3,
	friendWorldsInterval = 30, -- so lange hält Roblox die Liste der Freunde vor
	maxFriendLookups = 20,
	platformSize = 60,
	wallHeight = 5,
}
