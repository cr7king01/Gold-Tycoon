--!strict
local Resources = require("../src/shared/Logic/Resources")
local expect = require("./expect")

return {
	["add hält die Kapazität ein"] = function()
		local value, accepted = Resources.add(95, 20, 100)
		expect.equal(value, 100)
		expect.equal(accepted, 5)
	end,
	["add nimmt nichts an, wenn der Bestand über der Kapazität liegt"] = function()
		local value, accepted = Resources.add(120, 5, 100)
		expect.equal(value, 120)
		expect.equal(accepted, 0)
	end,
	["take wird nie negativ"] = function()
		local value, taken = Resources.take(3, 10)
		expect.equal(value, 0)
		expect.equal(taken, 3)
	end,
	["spend bezahlt ganz oder gar nicht"] = function()
		local money, paid = Resources.spend(9, 10)
		expect.equal(money, 9)
		expect.equal(paid, false)
		money, paid = Resources.spend(10, 10)
		expect.equal(money, 0)
		expect.equal(paid, true)
	end,
	["ungültige Mengen lösen Fehler aus"] = function()
		for _, bad in { -1, 0.5, 0 / 0, math.huge } do
			expect.throws(function()
				Resources.add(0, bad)
			end)
			expect.throws(function()
				Resources.take(10, bad)
			end)
			expect.throws(function()
				Resources.spend(10, bad)
			end)
		end
	end,
}
