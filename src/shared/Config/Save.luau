--!strict
-- Zeiten und Namen rund um das Speichern. Alle Zeiten in Sekunden.

return {
	-- Studio benutzt eigene Datenspeicher, damit Tests keine echten Spielstände berühren.
	storeNames = {
		world = "World",
		player = "Player",
	},
	studioSuffix = "_Studio",

	autosaveInterval = 60,
	-- Nach einem Kauf wird früher gespeichert, aber höchstens in diesem Abstand.
	minSaveInterval = 10,
	-- So lange gilt die Sperre eines Servers nach seinem letzten Speichern, etwa nach einem Absturz.
	-- Muss deutlich über autosaveInterval liegen.
	lockDuration = 300,

	-- Wartezeiten zwischen Versuchen bei Fehlern. Zusammen unter den 30 s, die BindToClose erlaubt.
	retryDelays = { 1, 2, 4, 8 },
	-- Wartezeiten, wenn der Spielstand noch gesperrt ist, etwa bei schnellem Wiederbeitritt
	lockedDelays = { 5, 5, 5, 5, 5, 5 },
}
