--!strict
local Balance = require("../src/shared/Config/Balance")
local Save = require("../src/shared/Config/Save")
local SaveSchema = require("../src/shared/Logic/SaveSchema")
local State = require("../src/shared/Logic/State")
local expect = require("./expect")

local LOCK = 300

local function envelope(data: any, lock: SaveSchema.Lock?): any
	return { schemaVersion = SaveSchema.VERSION, savedAt = 1000, lock = lock, data = data }
end

local function expectLoadError(raw: any, expected: string)
	local written, loaded, loadError = SaveSchema.acquire("world", raw, "s1", 2000, LOCK)
	expect.equal(written, nil, "darf nicht schreiben")
	expect.equal(loaded, nil)
	expect.equal(loadError, expected)
end

return {
	["neuer Spielstand wird angelegt und gesperrt"] = function()
		local written, loaded = SaveSchema.acquire("world", nil, "s1", 2000, LOCK)
		assert(written and loaded and written.lock)
		expect.equal(written.lock.sessionId, "s1")
		expect.equal(written.lock.expiresAt, 2300)
		expect.equal(loaded.savedAt, 2000)
		expect.equal(loaded.data.money, 0)
	end,
	["Laden behält savedAt und Daten"] = function()
		local world = State.newWorld()
		world.money = 77
		world.upgrades.sieveSpeed = 3
		local written, loaded = SaveSchema.acquire("world", envelope(world), "s1", 2000, LOCK)
		assert(written and loaded)
		expect.equal(written.savedAt, 1000)
		expect.equal(loaded.data.money, 77)
		expect.equal(loaded.data.upgrades.sieveSpeed, 3)
	end,
	["fremde Sperre"] = function()
		local world = State.newWorld()
		expectLoadError(envelope(world, { sessionId = "s2", expiresAt = 2001 }), "locked")
		for _, lock in { { sessionId = "s2", expiresAt = 2000 }, { sessionId = "s1", expiresAt = 9999 } } do
			local written = SaveSchema.acquire("world", envelope(world, lock), "s1", 2000, LOCK)
			assert(written and written.lock)
			expect.equal(written.lock.sessionId, "s1", "abgelaufene oder eigene Sperre")
		end
	end,
	["beschädigte Stände werden nie überschrieben"] = function()
		expectLoadError("text", "damaged")
		expectLoadError({}, "damaged")
		expectLoadError(envelope({}), "damaged")
		for _, bad in { -1, 0.5, 0 / 0, math.huge, "5" } :: { any } do
			local world: any = State.newWorld()
			world.money = bad
			expectLoadError(envelope(world), "damaged")
			world = State.newWorld()
			world.upgrades.goldYield = bad
			expectLoadError(envelope(world), "damaged")
		end
		local newer = envelope(State.newWorld())
		newer.schemaVersion = SaveSchema.VERSION + 1
		expectLoadError(newer, "newer")
	end,
	["unbekannte, fehlende und zu hohe Stufen"] = function()
		local player: any = State.newPlayer()
		player.upgrades = { inventory = 999, laser = 4 }
		local data = SaveSchema.readPlayer(player)
		expect.equal(data.upgrades.inventory, Balance.upgrades.inventory.maxLevel)
		expect.equal(data.upgrades.collectAmount, 0)
		expect.equal(data.upgrades.laser, nil)
	end,
	["Schreiben nur mit eigener Sperre"] = function()
		local world = State.newWorld()
		local own = envelope(world, { sessionId = "s1", expiresAt = 0 })
		local kept = SaveSchema.write(own, "s1", world, 2000, LOCK, false)
		assert(kept and kept.lock)
		expect.equal(kept.savedAt, 2000)
		expect.equal(kept.lock.expiresAt, 2300)
		local released = SaveSchema.write(own, "s1", world, 2000, LOCK, true)
		assert(released)
		expect.equal(released.lock, nil)
		expect.equal(SaveSchema.write(own, "s2", world, 2000, LOCK, false), nil)
		expect.equal(SaveSchema.write(envelope(world), "s1", world, 2000, LOCK, false), nil)
		expect.equal(SaveSchema.write(nil, "s1", world, 2000, LOCK, false), nil)
	end,
	["Migrationen laufen der Reihe nach und verändern das Original nicht"] = function()
		local original = { value = 1 }
		local migrations: { [number]: SaveSchema.Migration } = {
			[1] = function(data)
				data.value += 10
				return data
			end,
			[2] = function(data)
				data.value *= 2
				return data
			end,
		}
		expect.equal(SaveSchema.migrate(original, 1, 3, migrations).value, 22)
		expect.equal(original.value, 1)
		expect.throws(function()
			SaveSchema.migrate(original, 1, 4, migrations)
		end)
	end,
	["Zeiten passen zusammen"] = function()
		assert(Save.lockDuration >= 3 * Save.autosaveInterval, "Sperre läuft zu früh ab")
		local total = 0
		for _, delay in Save.retryDelays do
			total += delay
		end
		assert(total <= 20, "Wiederholungen passen nicht in die 30 s von BindToClose")
	end,
}
