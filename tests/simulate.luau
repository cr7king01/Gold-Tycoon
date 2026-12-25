--!strict
-- Balancing-Simulation. Start: lune run tests/simulate
local process = require("@lune/process")

local simulate = require("./simulation")

type Strategy = simulate.Strategy

-- Zielwerte solo in Sekunden
local FIRST_UPGRADE_MAX = 120
local MACHINE_MIN = 5 * 60
local MACHINE_MAX = 10 * 60
local MAX_SECONDS = 4 * 60 * 60

-- Spart direkt auf die Maschine und kauft vorher bewusst kein Upgrade
local SKIPS_UPGRADES: Strategy = "Maschine"
-- Nur zur Information, ohne Wertung:
-- Solo kaufen diese Spielweisen nie gezielt auf die Maschine hin.
local INFO_SOLO: { [string]: boolean } = { Engpass = true, ["Günstig"] = true }
-- Im Koop kaufen diese ohne Blick auf den Engpass und verbrauchen das gemeinsame Geld für persönliche Upgrades.
local INFO_COOP: { [string]: boolean } = { Maschine = true, ["Günstig"] = true }

local function formatTime(seconds: number?): string
	return if seconds then string.format("%d:%02d", seconds // 60, seconds % 60) else "-"
end

local failures = 0
local soloEarned: { [string]: number } = {}

print("Spieler | Tempo | Kauf | 1. Upgrade | Maschine | alles Max | Erlös 30 min | Sieb voll | Ziel")
for _, playerCount in { 1, 4 } do
	for _, slack in { 1, 1.5 } do
		for _, strategy in { "Maschine", "Mischung", "Engpass", "Günstig" } :: { Strategy } do
			local r = simulate(playerCount, strategy, slack, MAX_SECONDS)
			local key = `{strategy}{slack}`
			local ok
			if playerCount == 1 then
				soloEarned[key] = r.earned
				ok = r.machine ~= nil and r.machine >= MACHINE_MIN and r.machine <= MACHINE_MAX
				if strategy ~= SKIPS_UPGRADES then
					ok = ok and r.firstUpgrade ~= nil and r.firstUpgrade < FIRST_UPGRADE_MAX
				end
			else
				-- Für 4 Spieler gibt es keine Zeitvorgabe. Geprüft wird, dass Mitspieler mehr einbringen als solo.
				ok = r.earned > soloEarned[key]
			end
			local infoOnly = (if playerCount == 1 then INFO_SOLO else INFO_COOP)[strategy] == true
			failures += if ok or infoOnly then 0 else 1
			local columns = {
				tostring(playerCount),
				tostring(slack),
				strategy,
				formatTime(r.firstUpgrade),
				formatTime(r.machine),
				formatTime(r.allMax),
				tostring(r.earned),
				`{math.round(r.sieveShare * 100)} %`,
				if ok then "ok" elseif infoOnly then "nicht erreicht (nur Info)" else "VERFEHLT",
			}
			print(table.concat(columns, " | "))
		end
	end
end
process.exit(if failures == 0 then 0 else 1)
