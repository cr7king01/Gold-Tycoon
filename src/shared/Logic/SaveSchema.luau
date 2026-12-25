--!strict
-- Aufbau, Prüfung, Migration und Sperre der Spielstände.
-- acquire und write sind für UpdateAsync gedacht: Sie warten nie und verändern ihre Eingaben nicht.

local Balance = require("../Config/Balance")
local State = require("./State")
local Types = require("../Types")

local SaveSchema = {}

export type Kind = "world" | "player"
export type Lock = { sessionId: string, expiresAt: number }
export type Envelope = {
	schemaVersion: number,
	savedAt: number,
	lock: Lock?,
	data: any,
}
export type LoadError = "locked" | "damaged" | "newer"
export type Migration = (data: any) -> any
export type Loaded = { data: any, savedAt: number }

SaveSchema.VERSION = 1

-- migrations[n] macht aus Daten der Version n Daten der Version n + 1.
local MIGRATIONS: { [Kind]: { [number]: Migration } } = {
	world = {},
	player = {},
}

local MAX_SAFE_INTEGER = 2 ^ 53

function SaveSchema.copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local result = {}
	for key, child in value do
		result[key] = SaveSchema.copy(child)
	end
	return result
end

function SaveSchema.migrate(data: any, fromVersion: number, toVersion: number, migrations: { [number]: Migration }): any
	local result = SaveSchema.copy(data)
	for version = fromVersion, toVersion - 1 do
		local migration = migrations[version]
		assert(migration, `Migration von Version {version} fehlt`)
		result = migration(result)
	end
	return result
end

local function readAmount(value: any): number
	assert(
		type(value) == "number" and value >= 0 and value <= MAX_SAFE_INTEGER and value % 1 == 0,
		"ungültige Zahl im Spielstand"
	)
	return value
end

-- Übernimmt nur bekannte IDs. Neue IDs beginnen bei 0, zu hohe Stufen werden auf das Maximum gesetzt.
local function readLevels(raw: any, defaults: { [string]: number }, getMax: (id: string) -> number): { [string]: number }
	assert(type(raw) == "table", "Stufen fehlen im Spielstand")
	local result: { [string]: number } = {}
	for id in defaults do
		result[id] = if raw[id] == nil then 0 else math.min(readAmount(raw[id]), getMax(id))
	end
	return result
end

local function upgradeMax(id: string): number
	return Balance.upgrades[id].maxLevel
end

local function machineMax(_id: string): number
	return 1
end

function SaveSchema.readWorld(raw: any): Types.WorldData
	assert(type(raw) == "table", "Weltdaten fehlen")
	local defaults = State.newWorld()
	return {
		money = readAmount(raw.money),
		gold = readAmount(raw.gold),
		goldRemainder = readAmount(raw.goldRemainder),
		sieveBuffer = readAmount(raw.sieveBuffer),
		upgrades = readLevels(raw.upgrades, defaults.upgrades, upgradeMax),
		machines = readLevels(raw.machines, defaults.machines, machineMax),
	}
end

function SaveSchema.readPlayer(raw: any): Types.PlayerData
	assert(type(raw) == "table", "Spielerdaten fehlen")
	return {
		sand = readAmount(raw.sand),
		upgrades = readLevels(raw.upgrades, State.newPlayer().upgrades, upgradeMax),
	}
end

local function read(kind: Kind, raw: any): any
	return if kind == "world" then SaveSchema.readWorld(raw) else SaveSchema.readPlayer(raw)
end

local function isEnvelope(raw: any): boolean
	return type(raw) == "table"
		and type(raw.schemaVersion) == "number"
		and raw.schemaVersion >= 1
		and raw.schemaVersion % 1 == 0
		and type(raw.savedAt) == "number"
		and type(raw.data) == "table"
end

local function createLock(sessionId: string, now: number, duration: number): Lock
	return { sessionId = sessionId, expiresAt = now + duration }
end

-- Lädt und sperrt in einem Schritt. Ohne ersten Rückgabewert darf nichts geschrieben werden.
-- savedAt bleibt unverändert: Stürzt der Server vor dem ersten Speichern ab, geht keine Offline-Zeit verloren.
function SaveSchema.acquire(
	kind: Kind,
	raw: any,
	sessionId: string,
	now: number,
	lockDuration: number
): (Envelope?, Loaded?, LoadError?)
	local lock = createLock(sessionId, now, lockDuration)
	if raw == nil then
		local data: any = if kind == "world" then State.newWorld() else State.newPlayer()
		local envelope: Envelope = { schemaVersion = SaveSchema.VERSION, savedAt = now, lock = lock, data = data }
		return envelope, { data = SaveSchema.copy(data), savedAt = now }, nil
	end
	if not isEnvelope(raw) then
		return nil, nil, "damaged"
	end
	if raw.schemaVersion > SaveSchema.VERSION then
		return nil, nil, "newer"
	end
	local current = raw.lock
	if type(current) == "table" and current.sessionId ~= sessionId then
		if type(current.expiresAt) ~= "number" then
			return nil, nil, "damaged"
		elseif current.expiresAt > now then
			return nil, nil, "locked"
		end
	end
	local ok, data = pcall(function(): any
		return read(kind, SaveSchema.migrate(raw.data, raw.schemaVersion, SaveSchema.VERSION, MIGRATIONS[kind]))
	end)
	if not ok then
		return nil, nil, "damaged"
	end
	local envelope: Envelope =
		{ schemaVersion = SaveSchema.VERSION, savedAt = raw.savedAt, lock = lock, data = SaveSchema.copy(data) }
	return envelope, { data = data, savedAt = raw.savedAt }, nil
end

-- Schreibt nur, wenn die Sperre noch diesem Server gehört. nil bedeutet: nicht schreiben.
function SaveSchema.write(
	raw: any,
	sessionId: string,
	data: any,
	now: number,
	lockDuration: number,
	release: boolean
): Envelope?
	if not isEnvelope(raw) or type(raw.lock) ~= "table" or raw.lock.sessionId ~= sessionId then
		return nil
	end
	return {
		schemaVersion = SaveSchema.VERSION,
		savedAt = now,
		lock = if release then nil else createLock(sessionId, now, lockDuration),
		data = SaveSchema.copy(data),
	}
end

return SaveSchema
