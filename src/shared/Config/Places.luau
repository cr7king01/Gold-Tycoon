--!strict
-- IDs der beiden Places aus Studio (print(game.PlaceId)). 0 bedeutet: noch nicht angelegt.
-- Solange lobby 0 ist, werden Spieler am Ende einer Sitzung wie bisher mit Hinweis getrennt.

local places: { lobby: number, world: number } = {
	lobby = 0,
	world = 0,
}

return places
