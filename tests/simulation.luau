--!strict
-- Spielsimulation für tests/simulate.
-- Benutzt die echte Spiellogik. Nur das Verhalten der Spieler ist angenommen.

local Actions = require("../src/shared/Logic/Actions")
local Balance = require("../src/shared/Config/Balance")
local Production = require("../src/shared/Logic/Production")
local State = require("../src/shared/Logic/State")
local Types = require("../src/shared/Types")
local Upgrades = require("../src/shared/Logic/Upgrades")
local World = require("../src/shared/Config/World")

-- Annahmen über Spieler
local STEPS_PER_SECOND = 10
local WALK_SPEED = 16 -- Studs/s, Standardwert von Roblox
local EARNED_AT = 30 * 60
local MIX_PRICE_SHARE = 0.25

-- Engpass: kauft das Günstigste, das den angezeigten Engpass behebt
-- Günstig: kauft immer das Günstigste
-- Maschine: spart zuerst nur auf die Maschine
-- Mischung: wie Engpass, kauft vor der Maschine aber nur Upgrades bis zu einem Viertel des Maschinenpreises
export type Strategy = "Engpass" | "Günstig" | "Maschine" | "Mischung"
type Agent = {
	data: Types.PlayerData,
	field: number,
	place: "field" | "sieve" | "shop",
	busyUntil: number,
}
export type Result = {
	firstUpgrade: number?, -- Sekunden
	machine: number?,
	allMax: number?,
	earned: number, -- Verkaufserlös bis EARNED_AT
	sieveShare: number, -- Anteil der Zeit mit ausgelastetem Sieb
}

local SAND_ITEMS = { "inventory", "collectAmount", "collector" }
local SIEVE_ITEMS = { "sieveSpeed", "goldYield" }
local ALL_ITEMS = { "inventory", "collectAmount", "sieveSpeed", "goldYield", "collector" }

-- slack: Faktor auf alle Zeiten, 1 = perfekter Spieler
-- Laufweg zwischen zwei Orten. Am Ziel reicht es, in Reichweite zu stehen.
local function walkDistance(from: World.Point, to: World.Point): number
	local dx, dz = to.x - from.x, to.z - from.z
	return math.max(math.sqrt(dx * dx + dz * dz) - World.promptReach, 0)
end

local function simulate(playerCount: number, strategy: Strategy, slack: number, maxSeconds: number): Result
	local world = State.newWorld()
	local fields: { Types.FieldState } = {}
	for index in World.fields do
		fields[index] = State.newField()
	end
	local agents: { Agent } = {}
	for index = 1, playerCount do
		agents[index] = { data = State.newPlayer(), field = index, place = "field", busyUntil = 0 }
	end

	local result: Result = { firstUpgrade = nil, machine = nil, allMax = nil, earned = 0, sieveShare = 0 }
	local sieveLimited, ticks = 0, 0
	local depositedThisSecond = 0
	local inflow: { number } = {}
	local inflowSum = 0

	local function findCheapest(items: { string }): (string?, number, Agent)
		local bestId: string?, bestPrice, bestAgent = nil, math.huge, agents[1]
		for _, agent in agents do
			for _, id in items do
				local price = Upgrades.getNextPrice(world, agent.data, id)
				if price and price < bestPrice then
					bestId, bestPrice, bestAgent = id, price, agent
				end
			end
		end
		return bestId, bestPrice, bestAgent
	end

	local function nextTarget(): (string?, number, Agent)
		if strategy == "Maschine" and world.machines.collector == 0 then
			return findCheapest({ "collector" })
		elseif strategy == "Engpass" or strategy == "Mischung" then
			local average = inflowSum / math.max(#inflow, 1)
			local items = if Production.getBottleneck(world, average) == "sieve" then SIEVE_ITEMS else SAND_ITEMS
			local id, price, buyer = findCheapest(items)
			local saving = strategy == "Mischung" and world.machines.collector == 0
			if saving and price > Balance.machines.collector.price * MIX_PRICE_SHARE then
				return findCheapest({ "collector" })
			elseif id then
				return id, price, buyer
			end
		end
		return findCheapest(ALL_ITEMS)
	end

	local function buyAll(now: number)
		while true do
			local id, _, buyer = nextTarget()
			if id == nil then
				result.allMax = result.allMax or now
				return
			end
			if Upgrades.purchase(world, buyer.data, id) ~= "ok" then
				return
			end
			if id == "collector" then
				result.machine = now
			else
				result.firstUpgrade = result.firstUpgrade or now
			end
		end
	end

	for step = 1, maxSeconds * STEPS_PER_SECOND do
		local now = step / STEPS_PER_SECOND
		for _, agent in agents do
			if now < agent.busyUntil then
				continue
			end
			local distance = 0
			if agent.place == "field" then
				local capacity = Upgrades.getValue("inventory", agent.data.upgrades.inventory)
				if agent.data.sand >= capacity then
					agent.place = "sieve"
					distance = walkDistance(World.fields[agent.field], World.sieve)
				else
					if Actions.collect(agent.data, fields[agent.field]) == 0 then
						local previous = agent.field
						agent.field = previous % #fields + 1 -- nächstes Feld
						distance = walkDistance(World.fields[previous], World.fields[agent.field])
					else
						agent.busyUntil = now + Balance.collectCooldownSeconds * slack
					end
				end
			elseif agent.place == "sieve" then
				depositedThisSecond += Actions.deposit(world, agent.data)
				local _, price = nextTarget()
				local affordable = world.money + world.gold * Balance.goldPrice >= price
				if world.gold > 0 and affordable then
					agent.place = "shop"
					distance = walkDistance(World.sieve, World.shop)
				elseif agent.data.sand > 0 then
					agent.busyUntil = now + 1 -- Puffer voll: warten
				else
					agent.place = "field"
					distance = walkDistance(World.sieve, World.fields[agent.field])
				end
			else
				local earned = Actions.sell(world)
				result.earned += if now <= EARNED_AT then earned else 0
				buyAll(now)
				agent.place = "field"
				distance = walkDistance(World.shop, World.fields[agent.field])
			end
			if distance > 0 then
				agent.busyUntil = now + distance / WALK_SPEED * slack
			end
		end
		if step % STEPS_PER_SECOND == 0 then
			local report = Production.step(world)
			local sandIn = depositedThisSecond + report.machineSand
			depositedThisSecond = 0
			table.insert(inflow, sandIn)
			inflowSum += sandIn
			if #inflow > Balance.inflowAverageSeconds then
				inflowSum -= table.remove(inflow, 1) :: number
			end
			for _, field in fields do
				Actions.regrowField(field)
			end
			ticks += 1
			if report.sievedSand >= Production.getSieveSpeed(world) then
				sieveLimited += 1
			end
			if result.allMax then
				break
			end
		end
	end
	result.sieveShare = sieveLimited / ticks
	return result
end

return simulate
