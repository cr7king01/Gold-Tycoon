--!strict
-- Ablauf einer Sitzung: Besitzer, Laden, automatisches Speichern, Verlassen, Ende.
-- Die Welt gehört dem ersten Spieler. Geht er, wird gespeichert und die Sitzung für alle beendet.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Offline = require(ReplicatedStorage.Shared.Logic.Offline)
local PlayerState = require(script.Parent.PlayerState)
local SaveConfig = require(ReplicatedStorage.Shared.Config.Save)
local SaveService = require(script.Parent.SaveService)
local State = require(ReplicatedStorage.Shared.Logic.State)
local Types = require(ReplicatedStorage.Shared.Types)
local WorldState = require(script.Parent.WorldState)

local SessionService = {}

type Session = {
	record: SaveService.Record?,
	loadError: SaveService.LoadError?,
}

local OWNER_LEFT = "Der Besitzer der Welt hat das Spiel verlassen, die Sitzung ist beendet."
local ALREADY_ENDED = "Diese Sitzung wurde gerade beendet. Bitte tritt neu bei."
local LOCK_LOST = "Dein Spielstand wurde auf einem anderen Server geöffnet. Bitte tritt neu bei."
local SAVED = " Der Fortschritt wurde gespeichert."
local NOT_SAVED = " Der letzte Fortschritt konnte nicht gespeichert werden."

local sessions: { [Player]: Session } = {}
local owner: Player? = nil
local worldRecord: SaveService.Record? = nil
local worldError: SaveService.LoadError? = nil
local isWorldLoaded = false
local isClosing = false
local hasEnded = false
local offlineGold = 0
local pending = 0 -- laufende Lade- und Speichervorgänge, auf die das Ende warten muss
local wantsEarlySave = false

local function loadWorld(userId: number)
	pending += 1
	local record, loaded, loadError = SaveService.open("world", userId)
	if record and loaded then
		local world: Types.WorldData = loaded.data
		offlineGold = Offline.apply(world, os.time() - loaded.savedAt)
		WorldState.start(world)
		worldRecord = record
	else
		-- Mit leerer Welt spielbar, aber ohne worldRecord wird nie etwas geschrieben.
		worldError = loadError
		WorldState.start(State.newWorld())
	end
	isWorldLoaded = true
	pending -= 1
end

local function loadPlayer(player: Player, session: Session)
	-- Ohne speicherbare Welt werden auch persönliche Daten weder geladen noch gespeichert.
	if worldRecord == nil then
		session.loadError = worldError
		PlayerState.set(player, State.newPlayer())
		return
	end
	pending += 1
	local record, loaded, loadError = SaveService.open("player", player.UserId)
	if record and loaded then
		if sessions[player] == session and not isClosing then
			session.record = record
			PlayerState.set(player, loaded.data)
		else
			-- Während des Ladens gegangen: Sperre wieder lösen.
			SaveService.save(record, loaded.data, true)
		end
	elseif sessions[player] == session and not isClosing then
		session.loadError = loadError
		PlayerState.set(player, State.newPlayer())
	end
	pending -= 1
end

-- Nimmt dem Spieler die Daten weg und speichert sie ein letztes Mal. Gibt false bei Datenverlust zurück.
local function closePlayer(player: Player): boolean
	local session = sessions[player]
	local data = PlayerState.get(player)
	sessions[player] = nil
	PlayerState.set(player, nil)
	if session == nil or session.record == nil or data == nil then
		return true
	end
	pending += 1
	local result = SaveService.save(session.record, data, true)
	pending -= 1
	return result == "ok"
end

-- Speichert alles, löst die Sperren und schickt alle verbliebenen Spieler mit Hinweis weg.
local function endSession(reason: string)
	if isClosing then
		-- Läuft schon, etwa wenn der Server direkt nach dem Besitzer schließt.
		while not hasEnded do
			task.wait(0.1)
		end
		return
	end
	isClosing = true
	WorldState.stop()

	local allSaved = true
	for player in table.clone(sessions) do
		task.spawn(function()
			allSaved = closePlayer(player) and allSaved
		end)
	end
	-- Lädt die Welt noch, entsteht worldRecord erst danach.
	while not isWorldLoaded and owner ~= nil do
		task.wait(0.1)
	end
	local record = worldRecord
	if record then
		pending += 1
		allSaved = SaveService.save(record, WorldState.get(), true) == "ok" and allSaved
		pending -= 1
	end
	while pending > 0 do
		task.wait(0.1)
	end
	hasEnded = true

	local wasSaving = record ~= nil
	local message = reason .. (if not wasSaving then "" elseif allSaved then SAVED else NOT_SAVED)
	for _, player in Players:GetPlayers() do
		player:Kick(message)
	end
end

local function onPlayerAdded(player: Player)
	if sessions[player] then
		return
	end
	if isClosing then
		player:Kick(ALREADY_ENDED)
		return
	end
	local session: Session = { record = nil, loadError = nil }
	sessions[player] = session
	if owner == nil then
		owner = player
		loadWorld(player.UserId)
	end
	while not isWorldLoaded do
		task.wait(0.1)
	end
	if sessions[player] == session and not isClosing then
		loadPlayer(player, session)
	end
end

local function onPlayerRemoving(player: Player)
	if player == owner then
		endSession(OWNER_LEFT)
	else
		closePlayer(player)
	end
end

local function autosave()
	local record = worldRecord
	if record == nil then
		return
	end
	task.spawn(function()
		if SaveService.save(record, WorldState.get(), false) == "lockLost" and not isClosing then
			-- Ein anderer Server hat die Welt übernommen. Dieser darf nichts mehr schreiben.
			worldRecord = nil
			endSession(LOCK_LOST)
		end
	end)
	for player, session in sessions do
		local playerRecord, data = session.record, PlayerState.get(player)
		if playerRecord and data then
			task.spawn(function()
				local result = SaveService.save(playerRecord, data, false)
				if result == "lockLost" and sessions[player] == session then
					session.record = nil
					player:Kick(LOCK_LOST)
				end
			end)
		end
	end
end

-- Nach einem Kauf: Geld (Welt) und Upgrade (Spieler) zeitnah gemeinsam sichern.
function SessionService.requestSave()
	wantsEarlySave = true
end

function SessionService.getSaveStatus(player: Player): Types.SaveStatus
	local session = sessions[player]
	local record = session and session.record
	if worldRecord == nil or record == nil then
		local loadError = worldError or (session and session.loadError)
		return if loadError == "locked" then "locked" else "unavailable"
	end
	return if worldRecord.isFailing or record.isFailing then "retrying" else "ok"
end

function SessionService.getOfflineGold(player: Player): number
	return if player == owner then offlineGold else 0
end

function SessionService.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	-- Spieler, die vor dem Verbinden schon da waren
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	game:BindToClose(function()
		endSession("Der Server wird beendet.")
	end)

	task.spawn(function()
		local lastSave = os.clock()
		while not isClosing do
			task.wait(1)
			local elapsed = os.clock() - lastSave
			local isDue = elapsed >= SaveConfig.autosaveInterval
				or (wantsEarlySave and elapsed >= SaveConfig.minSaveInterval)
			if isDue and not isClosing then
				lastSave = os.clock()
				wantsEarlySave = false
				autosave()
			end
		end
	end)
end

return SessionService
