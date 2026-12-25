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

export type Scope = "world" | "personal"

-- Eine Zeile im Kaufmenü
export type Offer = {
	id: string,
	scope: Scope,
	level: number,
	maxLevel: number,
	value: number, -- Wirkung jetzt
	nextValue: number, -- Wirkung nach dem Kauf
	price: number?, -- nil: nicht mehr kaufbar
}

-- ok: wird gespeichert
-- retrying: letztes Speichern schlug fehl, es wird weiter versucht
-- locked, unavailable: nicht geladen, in dieser Sitzung wird nichts gespeichert
export type SaveStatus = "ok" | "retrying" | "locked" | "unavailable"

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
	offers: { Offer },
	saveStatus: SaveStatus,
	ownerReturnSeconds: number?, -- Restzeit der Schonfrist, nil: Besitzer ist da
	canCloseWorld: boolean, -- Besitzer auf einem reservierten Server
	isWorldClosed: boolean,
	offlineGold: number, -- Ertrag seit dem letzten Besuch, nur beim Besitzer über 0
}

export type NoticeId =
	"inventoryFull"
	| "inventoryEmpty"
	| "fieldEmpty"
	| "bufferFull"
	| "noGold"
	| "sold"
	| "purchased"
	| "notEnoughMoney"
	| "maxLevel"

-- Lobby: Stand der Reise eines Spielers
export type TravelStatus =
	"traveling"
	| "failed"
	| "unavailable"
	| "notSetUp"
	| "notRunning"
	| "notFriend"
	| "closed"
	| "full"
-- Lobby: laufende Welt eines Freundes
export type FriendWorld = {
	ownerId: number,
	playerCount: number,
	status: "ok" | "closed" | "full",
}

return {}
