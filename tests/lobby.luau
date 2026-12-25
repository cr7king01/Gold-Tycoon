--!nocheck
-- Lobby allein und zusammen mit echten Weltservern, in der nachgebauten Umgebung.
-- Start im Projektordner: lune run tests/lobby
local process = require("@lune/process")

local mock = require("./mock")

local LOBBY, WORLD = 111, 222
local SPOT = { x = 0, z = 0 }
local passed, failed = 0, 0
local scenario = ""
local function check(name, actual, expected)
	if actual == expected then
		passed += 1
	else
		failed += 1
		print(`FEHLER {scenario} / {name}: erwartet {expected}, war {actual}`)
	end
end

local function setPlaces(realm, worldId)
	local places = realm.load("shared/Config/Places")
	places.lobby, places.world = LOBBY, worldId or WORLD
end
local lobby
local function reset(name, worldId)
	scenario = name
	table.clear(mock.stores)
	table.clear(mock.memory.maps)
	table.clear(mock.teleport.log)
	mock.memory.fail, mock.friendsFail, mock.isStudio = false, false, false
	mock.teleport.failCalls, mock.teleport.failInit, mock.teleport.failReason, mock.teleport.stuck = 0, 0, "Failure", false
	mock.dataStore.latency = 0.2
	lobby = mock.createServer(nil, true)
	setPlaces(lobby, worldId)
	lobby.start()
end
local function newPlayers()
	return mock.createPlayer(SPOT), mock.createPlayer(SPOT), mock.createPlayer(SPOT)
end
local function befriend(first, second)
	first.friends[second.UserId], second.friends[first.UserId] = true, true
end
local function enterLobby(player)
	local client = lobby.createClient(player, setPlaces)
	lobby.join(player)
	mock.advance(0.5)
	return client
end
-- Startet den Weltserver, zu dem der letzte Teleport führt
local worlds = {}
local function arrive(player)
	local trip = mock.teleport.log[#mock.teleport.log]
	assert(trip.player == player and trip.placeId == WORLD, "kein Teleport in die Welt")
	local server = worlds[trip.serverId]
	if server == nil then
		server = mock.createServer(if mock.isStudio then "" else trip.serverId)
		setPlaces(server)
		server.start()
		worlds[trip.serverId] = server
	end
	player.teleportData = trip.data
	server.join(player)
	mock.advance(1.5)
	return server, trip.serverId
end
local function find(client, name)
	for _, instance in client.instances do
		if instance.Name == name then
			return instance
		end
	end
	return nil
end
local function statusOf(client)
	return find(client, "Status").Text
end
local function click(client, name)
	find(client, name).Activated:Fire()
end
local function putWorld(owner, count, isClosed)
	mock.getHashMap("Worlds"):SetAsync(tostring(owner.UserId), {
		serverId = `welt-{owner.UserId}`,
		phase = "running",
		playerCount = count,
		isClosed = isClosed == true,
		updatedAt = math.floor(mock.epoch + mock.now),
	}, 90)
end
local function online(player, placeId)
	return { VisitorId = player.UserId, DisplayName = `Freund{player.UserId}`, UserName = "x", PlaceId = placeId }
end

reset("Eigene Welt, Freund, Rückkehr")
local a, b, c = newPlayers()
befriend(a, b)
local clientA = enterLobby(a)
check("noch keine Freunde", find(clientA, "Empty").Text, "Gerade hat keiner deiner Freunde eine Welt offen.")
click(clientA, "OwnWorld")
check("Status", statusOf(clientA), "Du wirst in die Welt gebracht ...")
click(clientA, "OwnWorld")
mock.advance(1.5)
check("Doppelklick: ein Teleport", #mock.teleport.log, 1)
check("keine Teleportdaten außerhalb von Studio", mock.teleport.log[1].data, nil)
local world, worldId = arrive(a)
check("Welt gehört a", mock.read("World", a.UserId).lock ~= nil, true)
b.onlineFriends = { online(a, WORLD), online(c, 999), { VisitorId = 77, DisplayName = "Website" } }
local clientB = enterLobby(b)
check("Liste", `{find(clientB, "Name").Text},{find(clientB, "Join").Text},{find(clientB, "World2")}`, `Freund{a.UserId} (1/4),Beitreten,nil`)
click(clientB, "Join")
mock.advance(1.5)
local sameWorld, sameId = arrive(b)
check("gleicher Server", `{sameWorld == world},{sameId == worldId}`, "true,true")
check("keine eigene Welt für den Gast", mock.read("World", b.UserId), nil)

-- Besitzer verliert die Verbindung und kommt über die Lobby zurück.
world.leave(a)
mock.advance(20)
clientA = enterLobby(a)
click(clientA, "OwnWorld")
mock.advance(1.5)
local _, returnId = arrive(a)
check("Besitzer kommt in die laufende Welt zurück", returnId, worldId)
check("Schonfrist beendet", world.load("server/SessionService").getOwnerReturnSeconds(), nil)

world.leave(a)
mock.advance(186)
local back = mock.teleport.log[#mock.teleport.log]
check("Gast wird in die Lobby geschickt", `{back.placeId},{back.serverId},{back.player == b}`, `{LOBBY},nil,true`)
b.teleportData = back.data
clientB = enterLobby(b)
check("Hinweis in der Lobby", statusOf(clientB), "Der Besitzer der Welt hat das Spiel verlassen, die Sitzung ist beendet. Der Fortschritt wurde gespeichert.")
clientA = enterLobby(a)
click(clientA, "OwnWorld")
mock.advance(1.5)
local newWorld, newId = arrive(a)
check("neue Sitzung, neuer Server", newId ~= worldId, true)
check("Spielstand geladen", newWorld.load("server/SessionService").getSaveStatus(a), "ok")

reset("Beitritt wird geprüft")
a, b, c = newPlayers()
befriend(a, b)
local requests = lobby.createRemotes(b)
clientB = enterLobby(b)
local function tryJoin(ownerId)
	mock.advance(1.1)
	requests.RequestJoin:FireServer(ownerId)
	mock.advance(0.2)
	return statusOf(clientB)
end
putWorld(c, 1)
check("fremde Welt", tryJoin(c.UserId), "Du kannst nur Welten deiner Roblox-Freunde betreten.")
check("Freund ohne Welt", tryJoin(a.UserId), "Diese Welt ist nicht mehr offen.")
putWorld(a, 4)
check("voll", tryJoin(a.UserId), "Diese Welt ist voll.")
putWorld(a, 2, true)
check("geschlossen", tryJoin(a.UserId), "Diese Welt ist geschlossen.")
find(clientB, "Status").Text = ""
for _, bad in { "1", 1.5, 0 / 0, {}, true } do
	check(`ungültig {bad}`, tryJoin(bad), "")
end
putWorld(a, 2)
mock.friendsFail = true
check("Freundesdienst fällt aus", tryJoin(a.UserId), "Roblox antwortet gerade nicht. Bitte versuche es gleich noch einmal.")
mock.friendsFail = false
mock.memory.fail = true
check("Verzeichnis fällt aus", tryJoin(a.UserId), "Roblox antwortet gerade nicht. Bitte versuche es gleich noch einmal.")
mock.memory.fail = false
check("bis hier kein Teleport", #mock.teleport.log, 0)
tryJoin(a.UserId)
check("danach klappt es", mock.teleport.log[1].serverId, `welt-{a.UserId}`)

reset("Liste verrät nichts über Fremde")
a, b, c = newPlayers()
befriend(a, b)
putWorld(a, 4)
putWorld(c, 1)
clientB = enterLobby(b)
local function lastList()
	for index = #lobby.sent, 1, -1 do
		if lobby.sent[index].name == "FriendWorlds" then
			return lobby.sent[index].args[1]
		end
	end
	return nil
end
mock.advance(3)
lobby.createRemotes(b).RequestFriendWorlds:FireServer({ a.UserId, c.UserId, "x", 1.5 })
mock.advance(0.3)
check("nur der Freund", `{#lastList()},{lastList()[1].ownerId},{lastList()[1].status}`, `1,{a.UserId},full`)
check("keine Server-ID an den Client", lastList()[1].serverId, nil)
check("Knopf", find(clientB, "Join").Text, "Voll")
local count = #lobby.sent
for _ = 1, 20 do
	lobby.createRemotes(b).RequestFriendWorlds:FireServer({ a.UserId })
end
check("Abklingzeit der Liste", #lobby.sent, count)
mock.advance(3)
lobby.createRemotes(b).RequestFriendWorlds:FireServer("kaputt")
mock.advance(0.3)
check("unsinnige Anfrage", #lastList(), 0)
check("Zeile verschwindet", find(clientB, "World1").Visible, false)

reset("Teleport scheitert")
a = newPlayers()
clientA = enterLobby(a)
mock.teleport.failCalls = 99
click(clientA, "OwnWorld")
mock.advance(10)
check("Meldung", statusOf(clientA), "Der Wechsel hat nicht geklappt. Bitte versuche es noch einmal.")
mock.teleport.failCalls = 0
click(clientA, "OwnWorld")
mock.advance(1.5)
check("neuer Versuch klappt", table.find(lobby.players, a), nil)

reset("Welt wurde gerade voll")
a, b = newPlayers()
befriend(a, b)
putWorld(a, 3)
clientB = enterLobby(b)
mock.teleport.failInit, mock.teleport.failReason = 99, "GameFull"
lobby.createRemotes(b).RequestJoin:FireServer(a.UserId)
mock.advance(12)
check("Meldung", statusOf(clientB), "Diese Welt ist voll.")

reset("Teleport bleibt hängen")
a = newPlayers()
clientA = enterLobby(a)
mock.teleport.stuck = true
click(clientA, "OwnWorld")
mock.advance(26)
check("Zeitlimit", statusOf(clientA), "Der Wechsel hat nicht geklappt. Bitte versuche es noch einmal.")

reset("Altes Zeitlimit trifft keine neue Reise")
a = newPlayers()
clientA = enterLobby(a)
mock.teleport.failCalls = 3
click(clientA, "OwnWorld")
mock.advance(6)
check("erste Reise gescheitert", statusOf(clientA), "Der Wechsel hat nicht geklappt. Bitte versuche es noch einmal.")
mock.teleport.stuck = true
click(clientA, "OwnWorld")
mock.advance(21)
check("zweite Reise läuft noch", statusOf(clientA), "Du wirst in die Welt gebracht ...")
mock.advance(6)
check("bis zu ihrem eigenen Zeitlimit", statusOf(clientA), "Der Wechsel hat nicht geklappt. Bitte versuche es noch einmal.")

reset("Roblox meldet zu viele Teleports")
a = newPlayers()
clientA = enterLobby(a)
mock.teleport.failInit, mock.teleport.failReason = 1, "Flooded"
click(clientA, "OwnWorld")
mock.advance(14)
check("wartet länger", #mock.teleport.log, 1)
mock.advance(5)
check("dann klappt es", `{#mock.teleport.log},{table.find(lobby.players, a)}`, "2,nil")

reset("Verzeichnis fällt aus")
a = newPlayers()
clientA = enterLobby(a)
mock.memory.fail = true
click(clientA, "OwnWorld")
mock.advance(8)
check("Meldung statt Teleport", `{statusOf(clientA)},{#mock.teleport.log}`, "Roblox antwortet gerade nicht. Bitte versuche es gleich noch einmal.,0")

reset("Place-ID der Welt fehlt", 0)
a = newPlayers()
clientA = enterLobby(a)
click(clientA, "OwnWorld")
mock.advance(1)
check("Hinweis", statusOf(clientA), "Der Welt-Place ist noch nicht eingetragen.")

reset("Spieler geht während der Anfrage")
a = newPlayers()
clientA = enterLobby(a)
mock.memory.fail = true
click(clientA, "OwnWorld")
lobby.leave(a)
mock.memory.fail = false
mock.advance(5)
check("kein Teleport", #mock.teleport.log, 0)

reset("Studio ohne PrivateServerId")
mock.isStudio = true
a, b = newPlayers()
befriend(a, b)
clientA = enterLobby(a)
click(clientA, "OwnWorld")
mock.advance(1.5)
world = arrive(a)
check("Besitzer über das Verzeichnis", mock.read("World_Studio", a.UserId) ~= nil, true)
check("Knopf zum Schließen nutzbar", world.load("server/SessionService").canCloseWorld(a), true)

reset("An der Lobby vorbei in den Welt-Place")
a = newPlayers()
local public = mock.createServer()
setPlaces(public)
public.start()
public.join(a)
mock.advance(3)
check("zurück in die Lobby", mock.teleport.log[1].placeId, LOBBY)
check("keine Welt angelegt", mock.read("World", a.UserId), nil)

reset("Weltcode im Place der Lobby")
a = newPlayers()
public = mock.createServer()
public.placeId = LOBBY
setPlaces(public)
public.start()
public.join(a)
mock.advance(3)
check("getrennt statt endlos teleportiert", `{a.kickMessage ~= nil},{#mock.teleport.log}`, "true,0")

reset("Vier Gäste gleichzeitig ohne Besitzer")
a = newPlayers()
mock.getHashMap("Servers"):SetAsync("voll", a.UserId, 600)
local full = mock.createServer("voll")
setPlaces(full)
full.start()
for _ = 1, 4 do
	full.join(mock.createPlayer(SPOT))
end
mock.advance(4)
check("Platz des Besitzers bleibt frei", #full.players, 3)
check("Hinweis", mock.teleport.log[1].data.message, "Diese Welt ist voll.")
full.join(a)
mock.advance(2)
check("Besitzer kommt hinein", full.load("server/PlayerState").get(a) ~= nil, true)

print(`{passed} bestanden, {failed} fehlgeschlagen`)
process.exit(if failed == 0 then 0 else 1)
