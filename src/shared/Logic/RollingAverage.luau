--!strict
-- Mittelwert der letzten Messwerte.

local RollingAverage = {}

export type RollingAverage = {
	values: { number },
	size: number,
	sum: number,
}

function RollingAverage.new(size: number): RollingAverage
	assert(size >= 1, "size muss mindestens 1 sein")
	return { values = {}, size = size, sum = 0 }
end

function RollingAverage.push(average: RollingAverage, value: number)
	table.insert(average.values, value)
	average.sum += value
	if #average.values > average.size then
		average.sum -= table.remove(average.values, 1) :: number
	end
end

function RollingAverage.get(average: RollingAverage): number
	return if #average.values == 0 then 0 else average.sum / #average.values
end

return RollingAverage
