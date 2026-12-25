--!strict
-- Verzeichnis der laufenden Welten: ein Eintrag je Besitzer.
-- claim, heartbeat und finish sind für UpdateAsync gedacht: Sie warten nie und verändern ihre Eingaben nicht.
-- Das Verzeichnis dient nur der Vermittlung. Vor doppeltem Laden schützt die Sperre in SaveSchema.

local Lobby = require("../Config/Lobby")

local Directory = {}

-- starting: Besitzer ist unterwegs, der Server hat sich noch nicht gemeldet
-- running: nimmt Spieler an
-- ending: speichert und schließt
export type Phase = "starting" | "running" | "ending"
export type Entry = {
	serverId: string,
	phase: Phase,
	playerCount: number,
	isClosed: boolean,
	updatedAt: number,
}
export type JoinResult = "ok" | "notRunning" | "notFriend" | "closed" | "full"

-- Unlesbare oder abgelaufene Einträge zählen wie keine.
function Directory.read(raw: any, now: number): Entry?
	if
		type(raw) ~= "table"
		or type(raw.serverId) ~= "string"
		or raw.serverId == ""
		or type(raw.playerCount) ~= "number"
		or type(raw.isClosed) ~= "boolean"
		or type(raw.updatedAt) ~= "number"
		or (raw.phase ~= "starting" and raw.phase ~= "running" and raw.phase ~= "ending")
	then
		return nil
	end
	if now - raw.updatedAt >= Lobby.entryLifetime then
		return nil
	end
	return {
		serverId = raw.serverId,
		phase = raw.phase,
		playerCount = raw.playerCount,
		isClosed = raw.isClosed,
		updatedAt = raw.updatedAt,
	}
end

-- Lobby: Der Besitzer will in seine Welt. Läuft sie noch, kommt er auf denselben Server zurück.
-- Ein schließender Server nimmt niemanden mehr an, dann beginnt ein neuer mit newServerId.
function Directory.claim(raw: any, newServerId: string, now: number): Entry
	local entry = Directory.read(raw, now)
	if entry and entry.phase == "running" then
		return entry
	elseif entry and entry.phase == "starting" then
		-- Noch unterwegs, etwa nach einem gescheiterten Teleport: gleicher Server, neue Frist
		entry.updatedAt = now
		return entry
	end
	return { serverId = newServerId, phase = "starting", playerCount = 0, isClosed = false, updatedAt = now }
end

-- Weltserver: regelmäßige Meldung. nil bedeutet: Ein neuerer Server ist eingetragen, nicht schreiben.
function Directory.heartbeat(raw: any, serverId: string, playerCount: number, isClosed: boolean, now: number): Entry?
	local entry = Directory.read(raw, now)
	if entry and (entry.serverId ~= serverId or entry.phase == "ending") then
		return nil
	end
	return { serverId = serverId, phase = "running", playerCount = playerCount, isClosed = isClosed, updatedAt = now }
end

-- Weltserver: Ab jetzt darf niemand mehr hierher geschickt werden.
function Directory.finish(raw: any, serverId: string, now: number): Entry?
	local entry = Directory.read(raw, now)
	if entry and entry.serverId ~= serverId then
		return nil
	end
	return { serverId = serverId, phase = "ending", playerCount = 0, isClosed = true, updatedAt = now }
end

-- Darf ein Gast beitreten? isFriend: Roblox-Freund des Besitzers, vom Server abgefragt.
function Directory.checkJoin(raw: any, isFriend: boolean, now: number): JoinResult
	-- Zuerst die Freundschaft: Fremde erfahren nicht, ob eine Welt gerade läuft.
	if not isFriend then
		return "notFriend"
	end
	local entry = Directory.read(raw, now)
	if entry == nil or entry.phase ~= "running" then
		return "notRunning"
	elseif entry.isClosed then
		return "closed"
	elseif entry.playerCount >= Lobby.maxPlayersPerWorld then
		return "full"
	end
	return "ok"
end

return Directory
