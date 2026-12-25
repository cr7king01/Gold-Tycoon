--!strict
local Guards = require("../src/shared/Logic/Guards")
local World = require("../src/shared/Config/World")
local expect = require("./expect")

return {
	["Reichweite"] = function()
		local target = { x = 10, z = -20 }
		local reach = World.promptReach + World.reachTolerance
		expect.equal(Guards.isInReach(10, -20, target), true)
		expect.equal(Guards.isInReach(10 + reach, -20, target), true)
		expect.equal(Guards.isInReach(10 + reach + 0.1, -20, target), false)
		expect.equal(Guards.isInReach(0 / 0, -20, target), false, "NaN")
	end,
	["Abklingzeit"] = function()
		expect.equal(Guards.isCooldownOver(nil, 5, 0.5), true)
		expect.equal(Guards.isCooldownOver(5, 5.4, 0.5), false)
		expect.equal(Guards.isCooldownOver(5, 5.5, 0.5), true)
	end,
	["Liste von UserIds"] = function()
		expect.equal(table.concat(Guards.readUserIds({ 5, 7, 5, -1 }, 20), ","), "5,7,-1")
		expect.equal(table.concat(Guards.readUserIds({ 1, 2, 3, 4 }, 3), ","), "1,2,3", "gekürzt")
		expect.equal(table.concat(Guards.readUserIds({ "1", 2.5, 0 / 0, math.huge, {}, 9 } :: any, 20), ","), "9")
		for _, bad in { "text", 5, true, { a = 1 } } :: { any } do
			expect.equal(#Guards.readUserIds(bad, 20), 0)
		end
	end,
	["Felder liegen auf der Karte und überlappen sich nicht"] = function()
		local limit = World.groundSize / 2 - World.fieldSize
		for index, field in World.fields do
			assert(math.abs(field.x) <= limit and math.abs(field.z) <= limit, `Feld {index} liegt am Rand`)
			for other = index + 1, #World.fields do
				local dx, dz = field.x - World.fields[other].x, field.z - World.fields[other].z
				assert(math.sqrt(dx * dx + dz * dz) > World.fieldSize * 1.42, `Felder {index} und {other} überlappen`)
			end
		end
	end,
}
