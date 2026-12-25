--!strict
-- Zahlen für die Anzeige, deutsche Schreibweise.

local Format = {}

-- 1234567 -> "1.234.567"
function Format.integer(value: number): string
	local digits = string.format("%d", value)
	local grouped = string.gsub(string.reverse(digits), "(%d%d%d)", "%1.")
	return (string.gsub(string.reverse(grouped), "^%.", ""))
end

-- 6.25 -> "6,3"
function Format.oneDecimal(value: number): string
	return (string.gsub(string.format("%.1f", value), "%.", ","))
end

return Format
