--!strict
local Balance = require("../src/shared/Config/Balance")
local State = require("../src/shared/Logic/State")
local Upgrades = require("../src/shared/Logic/Upgrades")
local expect = require("./expect")

return {
	["Kosten folgen der Formel und steigen"] = function()
		for id, def in Balance.upgrades do
			expect.equal(Upgrades.getCost(id, 0), def.baseCost, id)
			expect.equal(Upgrades.getCost(id, 2), math.ceil(def.baseCost * def.costFactor * def.costFactor), id)
			for level = 1, def.maxLevel do
				assert(Upgrades.getCost(id, level) > Upgrades.getCost(id, level - 1), id)
			end
		end
	end,
	["Startzustand enthält jedes Upgrade und jede Maschine"] = function()
		local world, player = State.newWorld(), State.newPlayer()
		for id, def in Balance.upgrades do
			local levels = if def.scope == "world" then world.upgrades else player.upgrades
			expect.equal(levels[id], 0, id)
		end
		for id in Balance.machines do
			expect.equal(world.machines[id], 0, id)
		end
	end,
	["Kauf bucht genau den Preis ab"] = function()
		local world, player = State.newWorld(), State.newPlayer()
		local cost = Upgrades.getCost("inventory", 0)
		world.money = cost + 7
		expect.equal(Upgrades.purchase(world, player, "inventory"), "ok")
		expect.equal(world.money, 7)
		expect.equal(player.upgrades.inventory, 1)
		expect.equal(world.upgrades.inventory, nil)
	end,
	["zu wenig Geld ändert nichts"] = function()
		local world, player = State.newWorld(), State.newPlayer()
		world.money = Upgrades.getCost("sieveSpeed", 0) - 1
		expect.equal(Upgrades.purchase(world, player, "sieveSpeed"), "notEnoughMoney")
		expect.equal(world.money, Upgrades.getCost("sieveSpeed", 0) - 1)
		expect.equal(world.upgrades.sieveSpeed, 0)
	end,
	["Maximalstufe ist nicht überschreitbar"] = function()
		local world, player = State.newWorld(), State.newPlayer()
		world.money = 1e12
		local maxLevel = Balance.upgrades.goldYield.maxLevel
		for _ = 1, maxLevel do
			expect.equal(Upgrades.purchase(world, player, "goldYield"), "ok")
		end
		local money = world.money
		expect.equal(Upgrades.purchase(world, player, "goldYield"), "maxLevel")
		expect.equal(world.money, money)
		expect.equal(world.upgrades.goldYield, maxLevel)
	end,
	["Maschine ist genau einmal kaufbar"] = function()
		local world, player = State.newWorld(), State.newPlayer()
		world.money = Balance.machines.collector.price * 2
		expect.equal(Upgrades.purchase(world, player, "collector"), "ok")
		expect.equal(Upgrades.purchase(world, player, "collector"), "maxLevel")
		expect.equal(world.money, Balance.machines.collector.price)
	end,
	["Kaufmenü enthält alles genau einmal und zeigt die echten Preise"] = function()
		local world, player = State.newWorld(), State.newPlayer()
		player.upgrades.inventory = 1
		local seen: { [string]: boolean } = {}
		for _, offer in Upgrades.getOffers(world, player) do
			expect.equal(seen[offer.id], nil, offer.id)
			seen[offer.id] = true
			expect.equal(offer.price, Upgrades.getNextPrice(world, player, offer.id), offer.id)
			assert(offer.nextValue > offer.value, offer.id)
			if offer.id == "inventory" then
				expect.equal(`{offer.level},{offer.value},{offer.nextValue}`, "1,30,40")
			end
		end
		for _, defs in { Balance.upgrades, Balance.machines } :: { { [string]: unknown } } do
			for id in defs do
				expect.equal(seen[id], true, id)
			end
		end
	end,
	["Kaufmenü ohne Preis bei Maximum"] = function()
		local world, player = State.newWorld(), State.newPlayer()
		world.upgrades.sieveSpeed = Balance.upgrades.sieveSpeed.maxLevel
		world.machines.collector = 1
		for _, offer in Upgrades.getOffers(world, player) do
			if offer.id == "sieveSpeed" or offer.id == "collector" then
				expect.equal(offer.price, nil, offer.id)
				expect.equal(offer.nextValue, offer.value, offer.id)
			end
		end
	end,
	["unbekannte IDs werden abgelehnt"] = function()
		local world, player = State.newWorld(), State.newPlayer()
		world.money = 1000
		expect.equal(Upgrades.purchase(world, player, "banane"), "unknownItem")
		expect.equal(world.money, 1000)
	end,
}
