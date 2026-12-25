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

-- Was die Goldproduktion gerade begrenzt
export type Bottleneck = "sieve" | "sand"

-- Zustand, den ein Client anzeigen darf
export type ClientState = {
	sand: number,
	inventoryCapacity: number,
	money: number,
	gold: number,
	sieveBuffer: number,
	sieveCapacity: number,
	goldPerMinute: number,
	bottleneck: Bottleneck,
}

export type NoticeId = "inventoryFull" | "inventoryEmpty" | "fieldEmpty" | "bufferFull" | "noGold" | "sold"

return {}
