--!strict
-- Start: lune run tests/run
local process = require("@lune/process")

type Suite = { [string]: () -> () }
local suites: { [string]: Suite } = {
	Resources = require("./Resources.spec") :: Suite,
	SaveSchema = require("./SaveSchema.spec") :: Suite,
	Upgrades = require("./Upgrades.spec") :: Suite,
	Actions = require("./Actions.spec") :: Suite,
	Production = require("./Production.spec") :: Suite,
	Directory = require("./Directory.spec") :: Suite,
	Display = require("./Display.spec") :: Suite,
	Guards = require("./Guards.spec") :: Suite,
	Offline = require("./Offline.spec") :: Suite,
}

local passed, failed = 0, 0
for suiteName, suite in suites do
	for testName, test in suite do
		local ok, err = pcall(test)
		if ok then
			passed += 1
		else
			failed += 1
			print(`FEHLER {suiteName}: {testName}\n  {err}`)
		end
	end
end

print(`{passed} bestanden, {failed} fehlgeschlagen`)
process.exit(if failed == 0 and passed > 0 then 0 else 1)
