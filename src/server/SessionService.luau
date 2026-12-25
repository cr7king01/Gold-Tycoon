--!strict
-- Ablauf einer Sitzung: Besitzer, Laden, automatisches Speichern, Verlassen, Ende.
-- Besitzer ist auf einem reservierten Server, wer im Verzeichnis steht, sonst der erste Spieler.
-- Fehlt er, läuft die Welt für verbliebene Gäste noch eine Schonfrist weiter und endet dann für alle.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local DirectoryService = require(script.Parent.DirectoryService)
local ExitService = require(script.Parent.ExitService)
local Interaction = require(script.Parent.Interaction)
local Lobby = require(ReplicatedStorage.Shared.Config.Lobby)
local Offline = require(ReplicatedStorage.Shared.Logic.Offline)
local OwnerGrace = require(ReplicatedStorage.Shared.Logic.OwnerGrace)
local Places = require(ReplicatedStorage.Shared.Config.Places)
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
local OWNER_UNKNOWN = "Diese Welt konnte nicht zugeordnet werden. Bitte versuche es noch einmal."
local WORLD_FULL = "Diese Welt ist voll."
local ALREADY_ENDED = "Diese Sitzung wurde gerade beendet. Bitte tritt neu bei."
local LOCK_LOST = "Dein Spielstand wurde auf einem anderen Server geöffnet. Bitte tritt neu bei."
local SAVED = " Der Fortschritt wurde gespeichert."
local NOT_SAVED = " Der letzte Fortschritt konnte nicht gespeichert werden."

local sessions: { [Player]: Session } = {}
local ownerId: number? = nil
local ownerLeftAt: number? = nil -- os.clock, seit wann der Besitzer fehlt
local hasStarted = false
local worldRecord: SaveService.Record? = nil
local worldError: SaveService.LoadError? = nil
local isWorldLoaded = false
local isClosing = false
local hasEnded = false
local offlineGold = 0
local pending = 0 -- laufende Lade- und Speichervorgänge, auf die das Ende warten muss
local wantsEarlySave = false
local wantsPublish = false
local isWorldClosed = false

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
-- isShutdown: Der Server schließt, für einen Teleport ist keine Zeit mehr.
local function endSession(reason: string, isShutdown: boolean?)
	if isClosing then
		-- Läuft schon, etwa wenn der Server direkt nach dem Besitzer schließt.
		while not hasEnded do
			task.wait(0.1)
		end
		return
	end
	isClosing = true
	WorldState.stop()

	-- Zuerst austragen: Ab jetzt schickt die Lobby niemanden mehr hierher.
	local endingOwner = ownerId
	if endingOwner then
		pending += 1
		task.spawn(function()
			DirectoryService.finish(endingOwner)
			pending -= 1
		end)
	end

	local allSaved = true
	for player in table.clone(sessions) do
		task.spawn(function()
			allSaved = closePlayer(player) and allSaved
		end)
	end
	-- Lädt die Welt noch, entsteht worldRecord erst danach.
	while hasStarted and not isWorldLoaded do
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
		if isShutdown then
			player:Kick(message)
		else
			ExitService.send(player, message)
		end
	end
end

local function countGuests(): (number, boolean)
	local guests, isOwnerPresent = 0, false
	for player in sessions do
		if player.UserId == ownerId then
			isOwnerPresent = true
		else
			guests += 1
		end
	end
	return guests, isOwnerPresent
end

-- Beendet die Sitzung, wenn der Besitzer zu lange fehlt oder niemand mehr da ist.
local function checkOwner()
	if isClosing or ownerId == nil then
		return
	end
	local guests, isOwnerPresent = countGuests()
	if isOwnerPresent then
		ownerLeftAt = nil
		return
	end
	if ownerLeftAt == nil then
		ownerLeftAt = os.clock()
		offlineGold = 0 -- Der Hinweis gilt nur für den ersten Beitritt
	end
	if OwnerGrace.getRemaining(ownerLeftAt, guests, os.clock()) == 0 then
		endSession(OWNER_LEFT)
	end
end

-- Meldet den Stand ans Verzeichnis. Der Platz des Besitzers zählt immer mit, damit er zurückkommen kann.
local function publish()
	local currentOwner = ownerId
	if currentOwner and isWorldLoaded and not isClosing then
		DirectoryService.publish(currentOwner, countGuests() + 1, isWorldClosed)
	end
end

local function findOwner(firstPlayer: Player): number?
	DirectoryService.start(firstPlayer)
	if DirectoryService.isActive() then
		return DirectoryService.findOwner()
	elseif Places.lobby ~= 0 and not RunService:IsStudio() then
		-- An der Lobby vorbei beigetreten: Fremde könnten sonst in derselben Welt landen.
		return nil
	end
	return firstPlayer.UserId
end

local function startWorld(firstPlayer: Player)
	pending += 1
	ownerId = findOwner(firstPlayer)
	pending -= 1
	if ownerId then
		loadWorld(ownerId)
		wantsPublish = true
		checkOwner()
	else
		isWorldLoaded = true
		endSession(OWNER_UNKNOWN)
	end
end

local function onPlayerAdded(player: Player)
	if sessions[player] then
		return
	end
	if isClosing then
		ExitService.send(player, ALREADY_ENDED)
		return
	end
	local session: Session = { record = nil, loadError = nil }
	sessions[player] = session
	wantsPublish = true
	if not hasStarted then
		hasStarted = true
		startWorld(player)
	end
	while not isWorldLoaded do
		task.wait(0.1)
	end
	if sessions[player] ~= session or isClosing then
		return
	end
	-- Ein Platz bleibt für den Besitzer frei. Das Verzeichnis kann bei gleichzeitigen Beitritten hinterherhinken.
	if player.UserId ~= ownerId and countGuests() >= Lobby.maxPlayersPerWorld then
		closePlayer(player)
		ExitService.send(player, WORLD_FULL)
		return
	end
	loadPlayer(player, session)
end

local function onPlayerRemoving(player: Player)
	if sessions[player] == nil then
		return
	end
	task.spawn(closePlayer, player)
	wantsEarlySave = true
	wantsPublish = true
	checkOwner()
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
					-- Bis zum Teleport darf er nichts mehr tun, denn gespeichert würde es nicht.
					session.record = nil
					closePlayer(player)
					wantsPublish = true
					ExitService.send(player, LOCK_LOST)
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
	return if player.UserId == ownerId then offlineGold else 0
end

function SessionService.getOwnerReturnSeconds(): number?
	return OwnerGrace.getRemaining(ownerLeftAt, countGuests(), os.clock())
end

function SessionService.canCloseWorld(player: Player): boolean
	return DirectoryService.isActive() and player.UserId == ownerId
end

function SessionService.isWorldClosed(): boolean
	return isWorldClosed
end

local function onSetClosed(player: Player, value: unknown)
	if typeof(value) ~= "boolean" or not SessionService.canCloseWorld(player) then
		return
	end
	if Interaction.tryUse(player, "setClosed", Lobby.closedCooldown) then
		isWorldClosed = value
		wantsPublish = true
	end
end

function SessionService.start()
	ReplicatedStorage.Remotes.RequestSetClosed.OnServerEvent:Connect(onSetClosed)
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	-- Spieler, die vor dem Verbinden schon da waren
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	game:BindToClose(function()
		endSession("Der Server wird beendet.", true)
	end)

	task.spawn(function()
		local lastSave, lastPublish = os.clock(), os.clock()
		while not isClosing do
			task.wait(1)
			checkOwner()
			if wantsPublish and not isWorldLoaded then
				lastPublish = os.clock() -- erst melden, wenn die Welt bereit ist
			elseif wantsPublish or os.clock() - lastPublish >= Lobby.heartbeatInterval then
				lastPublish = os.clock()
				wantsPublish = false
				task.spawn(publish)
			end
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
