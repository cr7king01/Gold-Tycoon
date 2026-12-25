--!strict
local Directory = require("../src/shared/Logic/Directory")
local Lobby = require("../src/shared/Config/Lobby")
local OwnerGrace = require("../src/shared/Logic/OwnerGrace")
local Save = require("../src/shared/Config/Save")
local expect = require("./expect")

local NOW = 5000

local function entry(phase: Directory.Phase, playerCount: number?, isClosed: boolean?): any
	return {
		serverId = "s1",
		phase = phase,
		playerCount = playerCount or 1,
		isClosed = isClosed == true,
		updatedAt = NOW - 10,
	}
end

return {
	["erste Welt bekommt einen neuen Server"] = function()
		local claimed = Directory.claim(nil, "neu", NOW)
		expect.equal(`{claimed.serverId},{claimed.phase},{claimed.updatedAt}`, "neu,starting,5000")
	end,
	["Besitzer kehrt auf den laufenden Server zurück"] = function()
		expect.equal(Directory.claim(entry("running"), "neu", NOW).serverId, "s1")
	end,
	["zweiter Klick während des Teleports erzeugt keinen zweiten Server"] = function()
		local claimed = Directory.claim(entry("starting"), "neu", NOW)
		expect.equal(claimed.serverId, "s1")
		expect.equal(claimed.updatedAt, NOW)
	end,
	["schließender oder verschwundener Server wird ersetzt"] = function()
		expect.equal(Directory.claim(entry("ending"), "neu", NOW).serverId, "neu")
		local old = entry("running")
		old.updatedAt = NOW - Lobby.entryLifetime
		expect.equal(Directory.claim(old, "neu", NOW).serverId, "neu")
	end,
	["unlesbare Einträge zählen wie keine"] = function()
		for _, bad in { "text", 5, {}, { serverId = "s1" } } :: { any } do
			expect.equal(Directory.read(bad, NOW), nil)
			expect.equal(Directory.claim(bad, "neu", NOW).serverId, "neu")
		end
		local odd = entry("running")
		odd.phase = "kaputt"
		expect.equal(Directory.read(odd, NOW), nil)
	end,
	["Meldung des Weltservers"] = function()
		local first = Directory.heartbeat(entry("starting"), "s1", 2, true, NOW)
		assert(first)
		expect.equal(`{first.phase},{first.playerCount},{first.isClosed},{first.updatedAt}`, "running,2,true,5000")
		assert(Directory.heartbeat(nil, "s1", 1, false, NOW), "nach Ablauf neu eintragen")
	end,
	["alter Server verdrängt keinen neueren und öffnet sich nicht wieder"] = function()
		expect.equal(Directory.heartbeat(entry("running"), "s0", 1, false, NOW), nil)
		expect.equal(Directory.finish(entry("running"), "s0", NOW), nil)
		expect.equal(Directory.heartbeat(entry("ending"), "s1", 1, false, NOW), nil)
	end,
	["Ablauf einer Sitzung"] = function()
		local current: any = Directory.claim(nil, "a", NOW)
		expect.equal(Directory.checkJoin(current, true, NOW), "notRunning", "unterwegs")
		current = Directory.heartbeat(current, "a", 1, false, NOW + 5)
		expect.equal(Directory.checkJoin(current, true, NOW + 6), "ok", "läuft")
		current = Directory.finish(current, "a", NOW + 10)
		expect.equal(Directory.checkJoin(current, true, NOW + 11), "notRunning", "schließt")
		current = Directory.claim(current, "b", NOW + 12)
		expect.equal(current.serverId, "b")
		expect.equal(Directory.finish(current, "a", NOW + 13), nil, "alter Server stört den neuen nicht")
	end,
	["Beitritt"] = function()
		expect.equal(Directory.checkJoin(entry("running", 3), true, NOW), "ok")
		expect.equal(Directory.checkJoin(entry("running", Lobby.maxPlayersPerWorld), true, NOW), "full")
		expect.equal(Directory.checkJoin(entry("running", 1, true), true, NOW), "closed")
		expect.equal(Directory.checkJoin(nil, true, NOW), "notRunning")
		expect.equal(Directory.checkJoin(entry("running"), false, NOW), "notFriend")
		expect.equal(Directory.checkJoin(nil, false, NOW), "notFriend", "verrät Fremden nichts")
	end,
	["Funktionen verändern den alten Eintrag nicht"] = function()
		local original = entry("starting")
		Directory.claim(original, "neu", NOW)
		Directory.heartbeat(original, "s1", 4, true, NOW)
		Directory.finish(original, "s1", NOW)
		expect.equal(`{original.phase},{original.playerCount},{original.updatedAt}`, `starting,1,{NOW - 10}`)
	end,
	["Schonfrist"] = function()
		expect.equal(OwnerGrace.getRemaining(nil, 3, NOW), nil, "Besitzer da")
		expect.equal(OwnerGrace.getRemaining(NOW, 0, NOW), 0, "keine Gäste")
		expect.equal(OwnerGrace.getRemaining(NOW, 1, NOW), Lobby.ownerGrace)
		expect.equal(OwnerGrace.getRemaining(NOW, 1, NOW + Lobby.ownerGrace - 0.5), 1)
		expect.equal(OwnerGrace.getRemaining(NOW, 1, NOW + Lobby.ownerGrace), 0)
		expect.equal(OwnerGrace.getRemaining(NOW, 1, NOW + 99999), 0)
	end,
	["Zeiten passen zusammen"] = function()
		assert(Lobby.entryLifetime >= 3 * Lobby.heartbeatInterval, "Eintrag läuft zwischen zwei Meldungen ab")
		assert(Lobby.serverLifetime > Lobby.entryLifetime, "Besitzer wäre beim Start nicht mehr auffindbar")
		-- Ein neuer Server muss warten können, bis der alte fertig gespeichert hat.
		local waiting, retrying = 0, 0
		for _, delay in Save.lockedDelays do
			waiting += delay
		end
		for _, delay in Save.retryDelays do
			retrying += delay
		end
		assert(waiting > retrying, "neuer Server gibt zu früh auf")
	end,
}
