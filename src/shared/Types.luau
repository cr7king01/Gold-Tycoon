--!strict
-- Gemeinsame Typen. Alle Mengen sind ganze Zahlen.

export type WorldData = {
	money: number,
	gold: number,
	goldRemainder: number, -- in Zehntausendstel Gold
	sieveBuffer: number,
	upgrades: { [string]: number },
	machines: { [string]: number },
}

export type PlayerData = {
	sand: number,
	upgrades: { [string]: number },
}

export type FieldState = {
	sand: number,
}

export type TickReport = {
	machineSand: number,
	sievedSand: number,
	goldGained: number,
}

return {}
