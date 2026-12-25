--!nocheck
-- Lässt den echten Server- und Client-Code in einer nachgebauten Roblox-Umgebung laufen.
-- Start im Projektordner: lune run tests/server
-- Ersetzt keinen Test in Studio: Netzwerk, Physik und Darstellung fehlen hier.
local process = require("@lune/process")

local mock = require("./mock")

local server = mock.createRealm(nil)
local load, moveTo, sent = server.load, mock.moveTo, mock.sent

local World = load("shared/Config/World")
local Balance = load("shared/Config/Balance")

-- Spieler a ist schon da, bevor der Server startet, b kommt später dazu.
local a, b = mock.createPlayer(World.fields[1]), mock.createPlayer(World.fields[1])
mock.players.list = { a }
local main = coroutine.create(function()
	load("server/Main")
end)
local function resume()
	local ok, err = coroutine.resume(main)
	assert(ok, err)
end
local clientA, clientB = mock.createRealm(a), mock.createRealm(b)
clientA.load("client/Main")
resume()
mock.players.PlayerAdded:Fire(b)
clientB.load("client/Main")

local prompts = {}
for _, instance in server.instances do
	if instance.ClassName == "ProximityPrompt" then
		local name = instance.Parent.Name
		prompts[name] = instance
	end
end
local PlayerState, WorldState = load("server/PlayerState"), load("server/WorldState")
local dataA, dataB, world = PlayerState.get(a), PlayerState.get(b), WorldState.get()

local passed, failed = 0, 0
local function check(name, actual, expected)
	if actual == expected then
		passed += 1
	else
		failed += 1
		print(`FEHLER {name}: erwartet {expected}, war {actual}`)
	end
end
local function trigger(prompt, player)
	prompts[prompt].Triggered:Fire(player)
end
local function tick(seconds)
	for _ = 1, seconds do
		mock.now += 1
		resume()
	end
end
local function lastNotice()
	for index = #sent, 1, -1 do
		if sent[index].name == "Notify" then
			return sent[index]
		end
	end
	return { args = {} }
end

-- Sammeln
trigger("Field1", a)
check("Sammeln", dataA.sand, 1)
trigger("Field1", a)
check("Abklingzeit beim Sammeln", dataA.sand, 1)
trigger("Field1", b)
check("Inventare sind getrennt", `{dataA.sand},{dataB.sand}`, "1,1")
check("Feldanzeige", prompts.Field1.ObjectText, `Sandfeld {Balance.fieldCapacity - 2}/{Balance.fieldCapacity}`)
mock.now += 1
trigger("Field8", a)
check("zu weit entfernt", dataA.sand, 1)
a.humanoid.Health = 0
trigger("Field1", a)
check("tote Figur", dataA.sand, 1)
a.humanoid.Health = 100
for _ = 1, 30 do
	mock.now += 0.5
	trigger("Field1", a)
end
check("Inventar ist begrenzt", dataA.sand, 20)
check("Hinweis Inventar voll", lastNotice().args[1], "inventoryFull")
table.clear(sent)
resume()
check("Ticks werden nachgeholt", prompts.Field1.ObjectText, `Sandfeld {40 - 21 + 16}/{Balance.fieldCapacity}`)
check("Zustand geht an beide", #sent, 2)

-- Siebanlage
trigger("Sieve", a)
check("Einfüllen aus der Ferne", dataA.sand, 20)
moveTo(a, World.sieve)
trigger("Sieve", a)
check("Einfüllen", `{dataA.sand},{world.sieveBuffer}`, "0,20")
mock.now += 0.3
trigger("Sieve", a)
check("Hinweis kein Sand", lastNotice().args[1], "inventoryEmpty")
mock.now = math.floor(mock.now)
tick(4)
check("Sieb arbeitet 2 Sand/s", world.sieveBuffer, 12)
check("Siebanzeige", prompts.Sieve.ObjectText, `Siebpuffer 12/{Balance.sieveBufferCapacity}`)
tick(6)
check("20 Sand ergeben 1 Gold", `{world.sieveBuffer},{world.gold}`, "0,1")

-- Puffer voll
dataA.sand, world.sieveBuffer = 20, Balance.sieveBufferCapacity - 5
trigger("Sieve", a)
check("Rest bleibt im Inventar", `{dataA.sand},{world.sieveBuffer}`, `15,{Balance.sieveBufferCapacity}`)
mock.now += 0.5
trigger("Sieve", a)
check("Hinweis Puffer voll", lastNotice().args[1], "bufferFull")
check("voller Puffer nimmt nichts", dataA.sand, 15)

-- Verkauf: beide Spieler gleichzeitig
world.gold = 3
trigger("Shop", a)
check("Verkauf aus der Ferne", world.gold, 3)
moveTo(a, World.shop)
moveTo(b, World.shop)
trigger("Shop", a)
trigger("Shop", b)
check("Gold wird nur einmal verkauft", `{world.gold},{world.money}`, `0,{3 * Balance.goldPrice}`)
check("Hinweis kein Gold", lastNotice().args[1], "noGold")
check("Hinweis geht an b", lastNotice().player, b)

-- Anzeige-Zustand
table.clear(sent)
mock.now = math.floor(mock.now)
tick(1)
local state = sent[#sent].args[1]
check("gemeinsames Geld in der Anzeige", state.money, 3 * Balance.goldPrice)
check("Produktionsrate wird angezeigt", state.goldPerMinute > 0, true)

-- Kaufmenü und Käufe über den echten Client-Code
local function findAll(realm, class)
	local found = {}
	for _, instance in realm.instances do
		if instance.ClassName == class then
			found[`{instance.Parent.Name}/{instance.Name}`] = instance
		end
	end
	return found
end
local buttonsA, labelsA, labelsB = findAll(clientA, "TextButton"), findAll(clientA, "TextLabel"), findAll(clientB, "TextLabel")
local function buy(button)
	mock.now += 0.5
	button.Activated:Fire()
end
local function findPart(name)
	for _, instance in server.instances do
		if instance.Name == name then
			return instance
		end
	end
	return nil
end
check("HUD zeigt Geld", labelsA["Panel/GeldValue"].Text, "60")
check("Preis im Menü", buttonsA["inventory/Buy"].Text, "25 Geld")
check("Wirkung im Menü", labelsA["goldYield/Detail"].Text, "5,0 % > 5,5 %")
local panel = findAll(clientA, "Frame")["Shop/Panel"]
check("Menü ist zu", panel.Visible, false)
buy(buttonsA["Shop/Toggle"])
check("Menü geht auf", panel.Visible, true)

buy(buttonsA["inventory/Buy"])
check("Kauf bucht ab", world.money, 35)
check("persönliches Upgrade nur für a", `{dataA.upgrades.inventory},{dataB.upgrades.inventory}`, "1,0")
check("Menü von a", labelsA["inventory/Title"].Text, "Inventar 1/10 (nur für dich)")
check("Menü von b", labelsB["inventory/Title"].Text, "Inventar 0/10 (nur für dich)")
check("Geld bei b aktualisiert", labelsB["Panel/GeldValue"].Text, "35")
buy(buttonsA["collector/Buy"])
check("zu wenig Geld", `{world.money},{world.machines.collector}`, "35,0")
check("Hinweis zu wenig Geld", labelsA["Hud/Notice"].Text, "Nicht genug Geld")
check("Maschine noch unsichtbar", findPart("Collector").Parent, nil)

world.money = 2 * Balance.machines.collector.price
buy(buttonsA["collector/Buy"])
check("Maschine gekauft", `{world.money},{world.machines.collector}`, `{Balance.machines.collector.price},1`)
check("Maschine sichtbar", findPart("Collector").Parent.Name, "Map")
check("Menü zeigt gekauft", `{buttonsA["collector/Buy"].Text},{labelsB["collector/Detail"].Text}`, "Gekauft,1 Sand/s")
buy(buttonsA["collector/Buy"])
check("Maschine nicht doppelt", `{world.money},{world.machines.collector}`, `{Balance.machines.collector.price},1`)
buy(buttonsA["sieveSpeed/Buy"])
check("Anlagen-Upgrade gilt für alle", labelsB["sieveSpeed/Title"].Text, "Siebtempo 1/20 (für alle)")

-- Maschine liefert ohne Spieler: 20 Sand ergeben 1 Gold
world.sieveBuffer, world.gold, world.goldRemainder = 0, 0, 0
mock.now = math.floor(mock.now)
resume()
world.gold, world.goldRemainder = 0, 0
tick(20)
check("Maschine produziert allein", world.gold, 1)

-- Manipulierte Aufrufe
local remotes = mock.getRemotes(a)
local money = world.money
for _, bad in { 5, true, {}, "banane", "", 0 / 0 } do
	mock.now += 0.5
	remotes.RequestPurchase:FireServer(bad)
end
mock.now += 0.5
remotes.RequestPurchase:FireServer()
check("ungültige Käufe ändern nichts", world.money, money)
world.money = 1000
mock.now += 0.5
remotes.RequestPurchase:FireServer("inventory", 0, -500)
local afterFirst = world.money
check("mitgeschickte Preise werden ignoriert", afterFirst, 1000 - 33)
remotes.RequestPurchase:FireServer("inventory")
check("Abklingzeit beim Kauf", world.money, afterFirst)

-- Verlassen
mock.players.PlayerRemoving:Fire(b)
check("Daten entfernt", PlayerState.get(b), nil)
trigger("Shop", b)
tick(1)

print(`{passed} bestanden, {failed} fehlgeschlagen`)
process.exit(if failed == 0 then 0 else 1)
