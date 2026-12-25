--!nocheck
-- Zufallstest: Zwei Spieler spielen über echte Tasten und das echte Kaufmenü.
-- Eine unabhängige Buchführung prüft, dass nichts verschwindet oder doppelt entsteht.
-- Start im Projektordner: lune run tests/coop
local process = require("@lune/process")

local mock = require("./mock")

local RUNS = 8
local STEPS = 4000
local STEP_SECONDS = 0.25

local function findButtons(client)
	local buttons = {}
	for _, instance in client.instances do
		if instance.ClassName == "TextButton" and instance.Name == "Buy" then
			buttons[instance.Parent.Name] = instance
		end
	end
	return buttons
end

local function runOnce(seed)
	local random = function(count)
		return math.random(1, count)
	end
	math.randomseed(seed)
	table.clear(mock.stores)
	mock.dataStore.latency = 0.2

	local owner, guest = mock.createPlayer({ x = 0, z = 0 }), mock.createPlayer({ x = 0, z = 0 })
	local server = mock.createServer()
	server.start()
	local clients = {}
	local function join(player)
		clients[player] = server.createClient(player)
		server.join(player)
		mock.advance(1)
	end
	join(owner)
	join(guest)

	local World = server.load("shared/Config/World")
	local Balance = server.load("shared/Config/Balance")
	local Upgrades = server.load("shared/Logic/Upgrades")
	local Actions = server.load("shared/Logic/Actions")
	local Production = server.load("shared/Logic/Production")
	local PlayerState = server.load("server/PlayerState")
	local world = server.load("server/WorldState").get()

	local prompts = {}
	for _, instance in server.instances do
		if instance.ClassName == "ProximityPrompt" then
			prompts[instance.Parent.Name] = instance
		end
	end

	-- Buchführung an den Grenzen des Systems
	local collected, machineSand, sieved, goldMade, goldSold, spent = 0, 0, 0, 0, 0, 0
	local originalCollect, originalStep = Actions.collect, Production.step
	local originalSell, originalPurchase = Actions.sell, Upgrades.purchase
	Actions.collect = function(data, field)
		local before = field.sand
		local result = originalCollect(data, field)
		collected += before - field.sand
		return result
	end
	Production.step = function(data)
		local report = originalStep(data)
		machineSand += report.machineSand
		sieved += report.sievedSand
		goldMade += report.goldGained
		return report
	end
	Actions.sell = function(data)
		goldSold += data.gold
		return originalSell(data)
	end
	Upgrades.purchase = function(data, player, itemId)
		local price = Upgrades.getNextPrice(data, player, itemId)
		local result = originalPurchase(data, player, itemId)
		if result == "ok" then
			spent += price
		end
		return result
	end

	local rejoins, purchases = 0, 0
	local takenAway = 0 -- Sand im Inventar des gegangenen Besitzers
	local function verify(step)
		local carried = takenAway
		for player, data in PlayerState.getAll() do
			carried += data.sand
			local capacity = Upgrades.getValue("inventory", data.upgrades.inventory)
			assert(data.sand >= 0 and data.sand <= capacity, `Schritt {step}: Inventar außerhalb der Grenzen`)
		end
		assert(world.money >= 0 and world.sieveBuffer >= 0 and world.gold >= 0, `Schritt {step}: negativer Bestand`)
		assert(world.sieveBuffer <= Balance.sieveBufferCapacity, `Schritt {step}: Puffer übervoll`)
		assert(collected + machineSand == carried + world.sieveBuffer + sieved, `Schritt {step}: Sandbilanz falsch`)
		assert(goldMade == world.gold + goldSold, `Schritt {step}: Goldbilanz falsch`)
		assert(world.money == goldSold * Balance.goldPrice - spent, `Schritt {step}: Geldbilanz falsch`)
	end

	local plans = {}
	local function act(player)
		-- Wie Menschen: eine Weile an einem Ort bleiben, dann weiter
		local plan = plans[player]
		if not plan or plan.left == 0 then
			local names = { `Field{random(#World.fields)}`, "Sieve", "Shop", `Field{random(#World.fields)}`, "Sieve" }
			plan = { name = names[random(#names)], left = random(40) }
			plans[player] = plan
			local index = tonumber(string.match(plan.name, "%d+"))
			mock.moveTo(player, if index then World.fields[index] elseif plan.name == "Sieve" then World.sieve else World.shop)
		end
		plan.left -= 1
		prompts[plan.name].Triggered:Fire(player)
		if random(12) == 1 then
			local ids = Balance.shopOrder
			local money = world.money
			findButtons(clients[player])[ids[random(#ids)]].Activated:Fire()
			purchases += if world.money < money then 1 else 0
		end
	end

	for step = 1, STEPS do
		act(owner)
		act(guest)
		mock.advance(STEP_SECONDS)
		verify(step)
		if step % 1000 == 0 then
			-- Gast geht und kommt mit denselben persönlichen Daten zurück.
			local before = PlayerState.get(guest)
			local expected = `{before.sand},{before.upgrades.inventory},{before.upgrades.collectAmount}`
			server.leave(guest)
			guest = mock.createPlayer({ x = 0, z = 0 }, guest.UserId)
			join(guest)
			mock.advance(1)
			local after = PlayerState.get(guest)
			local actual = `{after.sand},{after.upgrades.inventory},{after.upgrades.collectAmount}`
			assert(expected == actual, `Schritt {step}: Gast hat {actual} statt {expected}`)
			rejoins += 1
			verify(step)
		end
	end

	-- Ende: Der gespeicherte Stand muss dem letzten Stand entsprechen.
	-- Der Besitzer geht, der Gast erntet in der Schonfrist noch weiter.
	takenAway = PlayerState.get(owner).sand
	server.leave(owner)
	for step = 1, 600 do
		act(guest)
		mock.advance(STEP_SECONDS)
		verify(`Schonfrist {step}`)
	end
	mock.advance(40)
	local money, gold = world.money, world.gold
	local saved = mock.read("World", owner.UserId)
	assert(saved.data.money == money and saved.data.gold == gold and saved.lock == nil, "Endstand falsch gespeichert")
	assert(guest.kickMessage, "Gast wurde nicht weggeschickt")
	assert(goldSold > 0 and purchases > 0 and rejoins > 0, "Zufallstest hat kaum etwas ausprobiert")
	return purchases, goldSold
end

local failed = 0
for seed = 1, RUNS do
	local ok, purchases, goldSold = pcall(runOnce, seed)
	if ok then
		print(`Lauf {seed}: ok, {purchases} Käufe, {goldSold} Gold verkauft`)
	else
		failed += 1
		print(`FEHLER Lauf {seed}: {purchases}`)
	end
end
process.exit(if failed == 0 then 0 else 1)
