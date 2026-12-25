--!nocheck
-- Weltserver mit Verzeichnis, Schonfrist und Rückkehr in die Lobby, in der nachgebauten Umgebung.
-- Start im Projektordner: lune run tests/world
local process = require("@lune/process")

local mock = require("./mock")

local LOBBY = 111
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

local serverCount = 0
local function reset(name)
	scenario = name
	table.clear(mock.stores)
	table.clear(mock.memory.maps)
	table.clear(mock.teleport.log)
	mock.memory.fail = false
	mock.teleport.failCalls, mock.teleport.failInit, mock.teleport.stuck = 0, 0, false
	mock.dataStore.fail, mock.dataStore.latency = false, 0.2
end
-- Trägt den Besitzer ein, wie es später die Lobby macht.
local function createWorld(owner, lobbyId)
	serverCount += 1
	local id = `reserviert-{serverCount}`
	if owner then
		mock.getHashMap("Servers"):UpdateAsync(id, function()
			return owner.UserId
		end, 600)
	end
	local server = mock.createServer(id)
	server.load("shared/Config/Places").lobby = lobbyId or LOBBY
	server.start()
	return server
end
local function join(server, player)
	local client = server.createClient(player)
	server.join(player)
	mock.advance(1.5)
	return client
end
local function entryOf(owner)
	return mock.getHashMap("Worlds"):GetAsync(tostring(owner.UserId))
end
local function describe(owner)
	local entry = entryOf(owner)
	return entry and `{entry.phase},{entry.playerCount},{entry.isClosed}`
end
local function find(client, name)
	for _, instance in client.instances do
		if instance.Name == name then
			return instance
		end
	end
	return nil
end
local function isHere(server, player)
	return table.find(server.players, player) ~= nil
end
local function worldOf(server)
	return server.load("server/WorldState").get()
end

reset("Besitzer aus dem Verzeichnis")
local a, b, c = mock.createPlayer(SPOT), mock.createPlayer(SPOT), mock.createPlayer(SPOT)
local server = createWorld(a)
local clientB = join(server, b)
check("Gast kommt zuerst: Welt gehört trotzdem dem Besitzer", mock.read("World", a.UserId) ~= nil, true)
check("keine Welt für den Gast", mock.read("World", b.UserId), nil)
check("Schonfrist läuft", find(clientB, "SaveStatus").Visible, true)
local clientA = join(server, a)
check("Besitzer da, kein Hinweis mehr", find(clientB, "SaveStatus").Visible, false)
check("Verzeichnis", describe(a), "running,2,false")
mock.advance(300)
check("Eintrag bleibt frisch", describe(a), "running,2,false")

scenario = "Welt schließen"
check("Knopf nur beim Besitzer", `{find(clientA, "WorldClosed").Visible},{find(clientB, "WorldClosed").Visible}`, "true,false")
find(clientA, "WorldClosed").Activated:Fire()
mock.advance(2)
check("geschlossen", describe(a), "running,2,true")
check("Anzeige", find(clientA, "WorldClosed").Text, "Welt: geschlossen")
server.createRemotes(b).RequestSetClosed:FireServer(false)
mock.advance(2)
check("Gast kann nicht öffnen", describe(a), "running,2,true")
for _, bad in { "false", 0, {} } do
	server.createRemotes(a).RequestSetClosed:FireServer(bad)
	mock.advance(1.1)
end
check("ungültige Werte", describe(a), "running,2,true")
find(clientA, "WorldClosed").Activated:Fire()
mock.advance(2)
check("wieder offen", describe(a), "running,2,false")

scenario = "Besitzer kommt in der Schonfrist zurück"
worldOf(server).money = 70
server.leave(a)
mock.advance(60)
check("Welt läuft weiter, Platz bleibt reserviert", describe(a), "running,2,false")
check("Hinweis mit Restzeit", string.match(find(clientB, "SaveStatus").Text, "endet die Sitzung in 2:0%d") ~= nil, true)
join(server, a)
mock.advance(200)
check("Sitzung läuft nach Ablauf der alten Frist weiter", `{isHere(server, a)},{isHere(server, b)}`, "true,true")
check("Geld unverändert", worldOf(server).money, 70)

scenario = "Schonfrist läuft ab"
server.leave(a)
mock.advance(182)
check("ausgetragen", entryOf(a).phase, "ending")
mock.advance(5)
check("Gast in der Lobby", `{isHere(server, b)},{b.kickMessage}`, "false,nil")
local last = mock.teleport.log[#mock.teleport.log]
check("Ziel", `{last.placeId},{last.player == b}`, `{LOBBY},true`)
check("Hinweis", last.data.message, "Der Besitzer der Welt hat das Spiel verlassen, die Sitzung ist beendet. Der Fortschritt wurde gespeichert.")
check("gespeichert", `{mock.read("World", a.UserId).data.money},{mock.read("World", a.UserId).lock}`, "70,nil")

reset("Letzter Gast geht in der Schonfrist")
server = createWorld(a)
join(server, a)
join(server, b)
server.leave(a)
mock.advance(5)
server.leave(b)
mock.advance(2)
check("endet sofort", `{entryOf(a).phase},{mock.read("World", a.UserId).lock}`, "ending,nil")

reset("Besitzer allein geht")
server = createWorld(a)
join(server, a)
server.leave(a)
mock.advance(2)
check("endet sofort", `{entryOf(a).phase},{mock.read("World", a.UserId).lock}`, "ending,nil")
server.join(a)
mock.advance(3)
check("Rückkehr auf den beendeten Server führt in die Lobby", mock.teleport.log[1].data.message, "Diese Sitzung wurde gerade beendet. Bitte tritt neu bei.")

reset("Neuer Server verdrängt den alten im Verzeichnis")
server = createWorld(a)
join(server, a)
join(server, b)
mock.getHashMap("Worlds"):UpdateAsync(tostring(a.UserId), function(old)
	old.serverId = "neuer"
	return old
end, 90)
mock.advance(45)
check("alter Server schreibt nicht mehr", entryOf(a).serverId, "neuer")

reset("Unbekannter Besitzer")
server = createWorld(nil)
join(server, a)
mock.advance(3)
check("zurück in die Lobby", mock.teleport.log[1].data.message, "Diese Welt konnte nicht zugeordnet werden. Bitte versuche es noch einmal.")
check("nichts gespeichert", mock.read("World", a.UserId), nil)

reset("MemoryStore fällt kurz aus")
server = createWorld(a)
mock.memory.fail = true
server.join(a)
mock.advance(2)
mock.memory.fail = false
mock.advance(8)
check("Besitzer nach Wiederholung gefunden", mock.read("World", a.UserId) ~= nil, true)
mock.memory.fail = true
worldOf(server).money = 8
mock.advance(120)
check("Spiel läuft ohne Verzeichnis weiter", mock.read("World", a.UserId).data.money, 8)
mock.memory.fail = false
mock.advance(25)
check("trägt sich wieder ein", describe(a), "running,1,false")

local function endWithGuest()
	server = createWorld(a)
	join(server, a)
	join(server, b)
	b.kickMessage = nil
	server.leave(a)
	mock.advance(181)
end
reset("Teleport scheitert zweimal")
endWithGuest()
mock.teleport.failCalls = 1
mock.teleport.failInit = 1
mock.advance(12)
check("kommt trotzdem an", `{isHere(server, b)},{b.kickMessage}`, "false,nil")

reset("Teleport scheitert immer")
mock.teleport.failCalls = 99
endWithGuest()
mock.advance(15)
check("wird mit Hinweis getrennt", string.find(b.kickMessage or "", "wurde gespeichert", 1, true) ~= nil, true)

reset("Teleport bleibt hängen")
mock.teleport.stuck = true
endWithGuest()
mock.advance(35)
check("wird mit Hinweis getrennt", b.kickMessage ~= nil, true)

reset("Gast verliert seine Sperre")
server = createWorld(a)
join(server, a)
join(server, b)
mock.teleport.stuck = true
b.kickMessage = nil
local stolen = mock.read("Player", b.UserId)
stolen.lock = { sessionId = "anderer", expiresAt = mock.epoch + mock.now + 9999 }
mock.write("Player", b.UserId, stolen)
mock.advance(62)
check("kann bis zum Teleport nichts mehr tun", server.load("server/PlayerState").get(b), nil)
check("Teleport mit Hinweis", mock.teleport.log[1].data.message, "Dein Spielstand wurde auf einem anderen Server geöffnet. Bitte tritt neu bei.")
check("Welt läuft weiter", describe(a), "running,1,false")

reset("Noch keine Lobby eingetragen")
server = createWorld(a, 0)
join(server, a)
join(server, c)
c.kickMessage = nil
server.leave(a)
mock.advance(185)
check("Trennung wie bisher", `{c.kickMessage ~= nil},{#mock.teleport.log}`, "true,0")

print(`{passed} bestanden, {failed} fehlgeschlagen`)
process.exit(if failed == 0 then 0 else 1)
