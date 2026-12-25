--!strict
-- Alle Balancing-Werte. Nur ganze Zahlen für Mengen, damit nichts durch Rundung entsteht oder verschwindet.

export type UpgradeDef = {
	scope: "world" | "personal",
	baseCost: number,
	costFactor: number,
	maxLevel: number,
	baseValue: number, -- Wert auf Stufe 0
	valuePerLevel: number,
}

export type MachineDef = {
	price: number,
	sandPerSecond: number,
}

local upgrades: { [string]: UpgradeDef } = {
	-- Sand pro Sammelaktion
	collectAmount = {
		scope = "personal",
		baseCost = 40,
		costFactor = 1.35,
		maxLevel = 10,
		baseValue = 1,
		valuePerLevel = 1,
	},
	-- Sand, den ein Spieler tragen kann
	inventory = {
		scope = "personal",
		baseCost = 25,
		costFactor = 1.3,
		maxLevel = 10,
		baseValue = 20,
		valuePerLevel = 10,
	},
	-- Sand pro Sekunde
	sieveSpeed = {
		scope = "world",
		baseCost = 100,
		costFactor = 1.35,
		maxLevel = 20,
		baseValue = 2,
		valuePerLevel = 1,
	},
	-- Zehntausendstel Gold pro Sand (500 = 5 %)
	goldYield = {
		scope = "world",
		baseCost = 100,
		costFactor = 1.35,
		maxLevel = 15,
		baseValue = 500,
		valuePerLevel = 50,
	},
}

local machines: { [string]: MachineDef } = {
	collector = {
		price = 380,
		sandPerSecond = 1,
	},
}

return {
	upgrades = upgrades,
	machines = machines,
	shopOrder = { "inventory", "collectAmount", "sieveSpeed", "goldYield", "collector" },

	collectCooldownSeconds = 0.5,
	stationCooldownSeconds = 0.25, -- Einfüllen und Verkaufen
	purchaseCooldownSeconds = 0.2,
	sieveBufferCapacity = 100,
	-- Erreicht die gemittelte Sandzufuhr diesen Anteil des Siebtempos, gilt das Sieb als Engpass
	bottleneckLoadPercent = 90,
	inflowAverageSeconds = 30,
	goldPrice = 20,

	-- Teiler für goldRemainder und goldYield
	goldUnit = 10000,

	fieldCapacity = 40,
	fieldRegrowPerSecond = 1,

	offlineMaxSeconds = 8 * 60 * 60,
	offlineEfficiencyPercent = 20,
}
