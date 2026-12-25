--!strict
local Format = require("../src/shared/Logic/Format")
local RollingAverage = require("../src/shared/Logic/RollingAverage")
local expect = require("./expect")

return {
	["Tausenderpunkte"] = function()
		for value, text in { [0] = "0", [999] = "999", [1000] = "1.000", [123456] = "123.456", [1234567] = "1.234.567" } do
			expect.equal(Format.integer(value), text)
		end
	end,
	["Kommazahl"] = function()
		expect.equal(Format.oneDecimal(6), "6,0")
		expect.equal(Format.oneDecimal(12.34), "12,3")
	end,
	["Mittelwert vergisst alte Werte"] = function()
		local average = RollingAverage.new(3)
		expect.equal(RollingAverage.get(average), 0, "ohne Werte")
		RollingAverage.push(average, 30)
		expect.equal(RollingAverage.get(average), 30)
		for _ = 1, 3 do
			RollingAverage.push(average, 6)
		end
		expect.equal(RollingAverage.get(average), 6)
	end,
}
