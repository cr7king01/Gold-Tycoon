--!strict
local expect = {}

function expect.equal(actual: unknown, expected: unknown, label: string?)
	if actual ~= expected then
		error(`{label or "Wert"}: erwartet {expected}, war {actual}`, 2)
	end
end

function expect.throws(callback: () -> ())
	if pcall(callback) then
		error("Fehler erwartet, aber keiner ausgelöst", 2)
	end
end

return expect
