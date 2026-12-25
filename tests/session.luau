--!nocheck
-- Speichern, Laden und Sitzungsende mit dem echten Servercode in der nachgebauten Umgebung.
-- Start im Projektordner: lune run tests/session
local process = require("@lune/process")

local mock = require("./mock")

local FIELD = { x = 0, z = 0 }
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
local function reset(name)
	scenario = name
	table.clear(mock.stores)
	table.clear(mock.warnings)
	mock.dataStore.fail = false
	mock.dataStore.failAfterWrite = 0
	mock.dataStore.latency = 0.2
	mock.dataStore.isPublished = true
end
local function startServer(...)
	local server = mock.createServer()
	server.start()
	for _, player in { ... } do
		server.join(player)
		mock.advance(1)
	end
	return server
end
local function worldOf(server)
	return server.load("server/WorldState").get()
end
local function dataOf(server, player)
	return server.load("server/PlayerState").get(player)
end
local function statusOf(server, player)
	return server.load("server/SessionService").getSaveStatus(player)
end
local function savedWorld(player)
	return mock.read("World", player.UserId)
end
local function savedPlayer(player)
	return mock.read("Player", player.UserId)
end
local function findLabel(client, name)
	for _, instance in client.instances do
		if instance.Name == name and instance.ClassName == "TextLabel" then
			return instance
		end
	end
	return nil
end

reset("Speichern und Wiederkommen")
local a, b = mock.createPlayer(FIELD), mock.createPlayer(FIELD)
local server = startServer(a, b)
check("Status", `{statusOf(server, a)},{statusOf(server, b)}`, "ok,ok")
worldOf(server).money = 500
dataOf(server, a).sand = 7
dataOf(server, b).upgrades.inventory = 2
server.leave(b)
mock.advance(1)
check("Gast gespeichert und entsperrt", `{savedPlayer(b).data.upgrades.inventory},{savedPlayer(b).lock}`, "2,nil")
check("Gast hat keine Welt angelegt", savedWorld(b), nil)
check("Sitzung läuft weiter", statusOf(server, a), "ok")
server.leave(a)
mock.advance(1)
check("Welt gespeichert und entsperrt", `{savedWorld(a).data.money},{savedWorld(a).lock}`, "500,nil")
server = startServer(a)
check("Welt geladen", worldOf(server).money, 500)
check("Inventar geladen", dataOf(server, a).sand, 7)

reset("Besitzer geht, Gäste bleiben zurück")
server = startServer(a, b)
worldOf(server).money = 42
dataOf(server, b).sand = 9
server.leave(a)
mock.advance(1)
check("Besitzer gespeichert und entsperrt", savedPlayer(a).lock, nil)
check("Gast spielt in der Schonfrist weiter", dataOf(server, b).sand, 9)
mock.advance(175)
check("kurz vor Ablauf noch offen", b.kickMessage, nil)
mock.advance(6)
check("danach kann der Gast nichts mehr tun", dataOf(server, b), nil)
check("Hinweis an Gast", b.kickMessage, "Der Besitzer der Welt hat das Spiel verlassen, die Sitzung ist beendet. Der Fortschritt wurde gespeichert.")
check("beides gespeichert", `{savedWorld(a).data.money},{savedPlayer(b).data.sand}`, "42,9")
check("Sperren gelöst", `{savedWorld(a).lock},{savedPlayer(a).lock},{savedPlayer(b).lock}`, "nil,nil,nil")
server.join(a)
mock.advance(1)
check("Rückkehr auf beendeten Server", a.kickMessage, "Diese Sitzung wurde gerade beendet. Bitte tritt neu bei.")
check("beendeter Server sperrt nichts", savedWorld(a).lock, nil)

reset("Offline-Fortschritt")
server = startServer(a)
worldOf(server).machines.collector = 1
server.leave(a)
mock.advance(1)
local goldBefore = savedWorld(a).data.gold
mock.epoch += 24 * 60 * 60
server = mock.createServer()
server.start()
table.insert(server.players, a)
local client = server.createClient(a)
server.playerAdded:Fire(a)
mock.advance(2)
check("höchstens 8 Stunden zu 20 %", worldOf(server).gold - goldBefore, 288)
check("kein Geld offline", worldOf(server).money, 0)
check("Hinweis", findLabel(client, "Notice").Text, "Während du weg warst: +288 Gold")
server.leave(a)
mock.advance(1)
server = startServer(a)
check("Offline-Gold gibt es nur einmal", worldOf(server).gold - goldBefore, 288)

reset("Automatisches Speichern")
server = startServer(a)
worldOf(server).money = 11
mock.advance(62)
check("nach einer Minute gespeichert", savedWorld(a).data.money, 11)
check("Sperre bleibt", savedWorld(a).lock ~= nil, true)
mock.advance(600)
check("Sperre wird verlängert", savedWorld(a).lock.expiresAt > mock.epoch + mock.now + 200, true)
worldOf(server).money = 25
server.createRemotes(a).RequestPurchase:FireServer("inventory")
mock.advance(12)
check("nach Kauf beide zeitnah gespeichert", `{savedWorld(a).data.money},{savedPlayer(a).data.upgrades.inventory}`, "0,1")

reset("Absturz und Sperre")
server = startServer(a)
worldOf(server).money = 77
mock.advance(62)
worldOf(server).money = 99
-- Der Server stürzt ab, der Besitzer landet auf einem neuen.
server.hasCrashed = true
server = startServer(a)
check("Welt ist gesperrt, es wird gewartet", dataOf(server, a), nil)
mock.advance(35)
check("Status gesperrt", statusOf(server, a), "locked")
check("ohne Speichern spielbar", dataOf(server, a) ~= nil, true)
worldOf(server).money = 12345
server.leave(a)
mock.advance(5)
check("gesperrter Stand unverändert", savedWorld(a).data.money, 77)
mock.advance(300)
server = startServer(a)
check("nach Ablauf der Sperre wieder da", `{statusOf(server, a)},{worldOf(server).money}`, "ok,77")

reset("Zwei Server gleichzeitig")
server = startServer(a)
worldOf(server).money = 5
mock.advance(62)
-- Sperre von außen übernehmen lassen, als wäre sie abgelaufen
local stolen = savedWorld(a)
stolen.lock = { sessionId = "anderer", expiresAt = mock.epoch + mock.now + 9999 }
stolen.data.money = 1000
mock.write("World", a.UserId, stolen)
mock.advance(62)
check("alter Server überschreibt nichts", savedWorld(a).data.money, 1000)
check("alter Server schickt den Spieler weg", string.find(a.kickMessage or "", "auf einem anderen Server", 1, true) ~= nil, true)
mock.advance(5)
check("fremde Sperre bleibt", savedWorld(a).lock.sessionId, "anderer")

reset("Schneller Wiederbeitritt")
server = startServer(a)
worldOf(server).money = 60
mock.dataStore.latency = 3
server.leave(a)
local second = mock.createServer()
second.start()
second.join(a)
mock.advance(20)
check("wartet auf den alten Server", worldOf(second).money, 60)
check("Status", statusOf(second, a), "ok")

reset("Laden schlägt fehl")
server = startServer(a)
worldOf(server).money = 800
server.leave(a)
mock.advance(1)
local before = savedWorld(a)
mock.dataStore.fail = true
server = mock.createServer()
server.start()
table.insert(server.players, a)
client = server.createClient(a)
server.playerAdded:Fire(a)
mock.advance(20)
check("Status", statusOf(server, a), "unavailable")
check("Warnung sichtbar", findLabel(client, "SaveStatus").Visible, true)
mock.dataStore.fail = false
worldOf(server).money = 3
mock.advance(130)
server.leave(a)
mock.advance(5)
check("alter Stand nicht überschrieben", savedWorld(a).data.money, 800)
check("savedAt unverändert", savedWorld(a).savedAt, before.savedAt)

reset("Kurzer Ausfall beim Laden")
mock.dataStore.fail = true
server = mock.createServer()
server.start()
server.join(a)
mock.advance(2)
mock.dataStore.fail = false
mock.advance(10)
check("Wiederholung gelingt", statusOf(server, a), "ok")

reset("Studio ohne API-Zugriff")
mock.dataStore.fail = "403: Cannot write to DataStore from studio if API access is not enabled."
server = startServer(a)
check("sofort spielbar, nichts wird gespeichert", statusOf(server, a), "unavailable")
reset("Place nicht veröffentlicht")
mock.dataStore.isPublished = false
server = startServer(a)
check("sofort spielbar, nichts wird gespeichert", statusOf(server, a), "unavailable")

reset("Ausfall beim Speichern")
server = startServer(a)
mock.dataStore.fail = true
worldOf(server).money = 31
mock.advance(62)
check("Status", statusOf(server, a), "retrying")
mock.dataStore.fail = false
mock.advance(61)
check("holt nach", `{statusOf(server, a)},{savedWorld(a).data.money}`, "ok,31")
worldOf(server).money = 32
mock.dataStore.fail = true
server.leave(a)
mock.advance(4)
mock.dataStore.fail = false
mock.advance(12)
check("letztes Speichern wird wiederholt", `{savedWorld(a).data.money},{savedWorld(a).lock}`, "32,nil")

reset("Antwort geht verloren")
mock.dataStore.failAfterWrite = 1
server = startServer(a)
mock.advance(5)
check("eigene Sperre beim zweiten Versuch erkannt", statusOf(server, a), "ok")

reset("Beschädigter Spielstand")
mock.write("World", a.UserId, { schemaVersion = 1, savedAt = 1, data = { money = -5 } })
server = startServer(a)
mock.advance(130)
server.leave(a)
mock.advance(5)
check("bleibt zur Untersuchung erhalten", savedWorld(a).data.money, -5)

reset("Server fährt herunter")
server = startServer(a, b)
worldOf(server).money = 640
dataOf(server, b).sand = 3
local start = mock.now
local isDone = server.close()
while not isDone() and mock.now - start < 30 do
	mock.advance(0.1)
end
check("rechtzeitig fertig", isDone(), true)
check("alles gespeichert", `{savedWorld(a).data.money},{savedPlayer(b).data.sand},{savedWorld(a).lock}`, "640,3,nil")

reset("Besitzer geht, Server schließt sofort, Ausfall von 12 Sekunden")
server = startServer(a)
worldOf(server).money = 641
mock.dataStore.fail = true
start = mock.now
server.leave(a)
isDone = server.close()
mock.advance(12)
check("Herunterfahren wartet", isDone(), false)
mock.dataStore.fail = false
mock.advance(17)
check("fertig vor Ablauf der 30 Sekunden", isDone(), true)
check("gespeichert", savedWorld(a).data.money, 641)

reset("Verlassen während des Ladens")
mock.dataStore.latency = 3
server = mock.createServer()
server.start()
server.join(a)
mock.advance(1)
server.leave(a)
mock.advance(15)
check("keine Sperre bleibt zurück", `{savedWorld(a).lock},{savedPlayer(a)}`, "nil,nil")
reset("Gast geht während des Ladens")
server = startServer(a)
mock.dataStore.latency = 3
server.join(b)
mock.advance(1)
server.leave(b)
mock.advance(10)
check("Sperre des Gastes gelöst", savedPlayer(b).lock, nil)
check("Sitzung läuft weiter", statusOf(server, a), "ok")

reset("Gast kommt sofort zurück, während sein Speichern noch läuft")
server = startServer(a, b)
dataOf(server, b).sand = 15
mock.dataStore.fail = true
server.leave(b)
mock.advance(0.5)
mock.dataStore.fail = false
b = mock.createPlayer(FIELD, b.UserId)
server.join(b)
mock.advance(20)
check("lädt den neuen Stand", dataOf(server, b).sand, 15)
mock.advance(70)
check("behält seine Sperre", `{statusOf(server, b)},{b.kickMessage}`, "ok,nil")

reset("Gast bricht das Laden ab und kommt sofort zurück")
server = startServer(a)
mock.dataStore.latency = 2
server.join(b)
mock.advance(1)
server.leave(b)
b = mock.createPlayer(FIELD, b.UserId)
server.join(b)
mock.advance(80)
check("behält seine Sperre", `{statusOf(server, b)},{b.kickMessage}`, "ok,nil")

reset("Antwort beim letzten Speichern geht verloren")
server = startServer(a, b)
worldOf(server).money = 5
server.leave(a)
mock.advance(177)
mock.dataStore.failAfterWrite = 2
mock.advance(15)
check("Hinweis stimmt", string.find(b.kickMessage, "wurde gespeichert", 1, true) ~= nil, true)
check("Stand", `{savedWorld(a).data.money},{savedWorld(a).lock}`, "5,nil")

print(`{passed} bestanden, {failed} fehlgeschlagen`)
process.exit(if failed == 0 then 0 else 1)
