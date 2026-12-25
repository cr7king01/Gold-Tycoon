--!strict
-- Einzige Stelle, an der Mengen verändert werden. Nie negativ, nie über Kapazität.

local Resources = {}

local MAX_SAFE_INTEGER = 2 ^ 53

local function assertAmount(value: number, name: string)
	-- NaN besteht den Vergleich value >= 0 nicht.
	assert(value >= 0 and value <= MAX_SAFE_INTEGER and value % 1 == 0, `{name} ist keine gültige Menge: {value}`)
end

-- Fügt so viel hinzu, wie Platz ist. Gibt neuen Bestand und angenommene Menge zurück.
function Resources.add(current: number, amount: number, capacity: number?): (number, number)
	assertAmount(current, "current")
	assertAmount(amount, "amount")
	local limit = capacity or MAX_SAFE_INTEGER
	assertAmount(limit, "capacity")
	local accepted = math.min(amount, math.max(limit - current, 0))
	return current + accepted, accepted
end

-- Nimmt so viel, wie vorhanden ist. Gibt neuen Bestand und entnommene Menge zurück.
function Resources.take(current: number, amount: number): (number, number)
	assertAmount(current, "current")
	assertAmount(amount, "amount")
	local taken = math.min(current, amount)
	return current - taken, taken
end

-- Bezahlt ganz oder gar nicht.
function Resources.spend(current: number, cost: number): (number, boolean)
	assertAmount(current, "current")
	assertAmount(cost, "cost")
	if current < cost then
		return current, false
	end
	return current - cost, true
end

return Resources
