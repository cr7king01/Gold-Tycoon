--!strict
-- Zugriff auf den DataStore: Laden mit Sperre, Speichern, Wiederholungen.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local SaveConfig = require(ReplicatedStorage.Shared.Config.Save)
local SaveSchema = require(ReplicatedStorage.Shared.Logic.SaveSchema)

local SaveService = {}

-- Ein geladener und gesperrter Spielstand
export type Record = {
	store: DataStore,
	userId: number,
	isBusy: boolean,
	isFailing: boolean, -- letztes Speichern ist fehlgeschlagen
}
export type LoadError = SaveSchema.LoadError | "unavailable"
export type SaveResult = "ok" | "lockLost" | "failed"

local sessionId = HttpService:GenerateGUID(false)

local function getKey(userId: number): string
	return tostring(userId)
end

-- Verknüpft den Eintrag mit dem Konto. Testspieler in Studio haben keine echten Konten.
local function getUserIds(userId: number): { number }
	return if userId > 0 then { userId } else {}
end

-- Ohne Studio-Zugriff auf die API-Dienste sind weitere Versuche zwecklos.
local function isPermanent(err: string): boolean
	return string.find(err, "StudioAccessToApisNotAllowed", 1, true) ~= nil or string.find(err, "403:", 1, true) ~= nil
end

function SaveService.open(kind: SaveSchema.Kind, userId: number): (Record?, SaveSchema.Loaded?, LoadError?)
	local name = if kind == "world" then SaveConfig.storeNames.world else SaveConfig.storeNames.player
	if RunService:IsStudio() then
		name ..= SaveConfig.studioSuffix
	end
	-- In einem nie veröffentlichten Place schlägt schon GetDataStore fehl.
	local hasStore, store = pcall(function()
		return DataStoreService:GetDataStore(name)
	end)
	if not hasStore then
		warn(`Kein Datenspeicher verfügbar: {store}`)
		return nil, nil, "unavailable"
	end

	local errorCount, lockedCount = 0, 0
	while true do
		local loaded: SaveSchema.Loaded? = nil
		local loadError: SaveSchema.LoadError? = nil
		local ok, err = pcall(function()
			store:UpdateAsync(getKey(userId), function(raw: any)
				local envelope
				envelope, loaded, loadError =
					SaveSchema.acquire(kind, raw, sessionId, os.time(), SaveConfig.lockDuration)
				if envelope == nil then
					return nil
				end
				return envelope, getUserIds(userId)
			end)
		end)

		local delay: number?
		if not ok then
			warn(`Laden fehlgeschlagen ({kind} {userId}): {err}`)
			errorCount += 1
			delay = if isPermanent(tostring(err)) then nil else SaveConfig.retryDelays[errorCount]
			if delay == nil then
				return nil, nil, "unavailable"
			end
		elseif loaded then
			return { store = store, userId = userId, isBusy = false, isFailing = false }, loaded, nil
		elseif loadError == "locked" then
			lockedCount += 1
			delay = SaveConfig.lockedDelays[lockedCount]
			if delay == nil then
				return nil, nil, "locked"
			end
		else
			warn(`Spielstand nicht lesbar ({kind} {userId}): {loadError}`)
			return nil, nil, loadError or "unavailable"
		end
		task.wait(delay)
	end
end

-- Automatisches Speichern versucht es einmal, der nächste Durchlauf folgt ohnehin.
-- isFinal: mit Wiederholungen, danach ist die Sperre gelöst.
function SaveService.save(record: Record, data: any, isFinal: boolean): SaveResult
	local snapshot = SaveSchema.copy(data)
	if record.isBusy and not isFinal then
		return "ok"
	end
	-- Ein laufendes Speichern darf das letzte nicht überholen.
	while record.isBusy do
		task.wait(0.1)
	end
	record.isBusy = true

	local result: SaveResult = "failed"
	local attempt = 0
	while true do
		local written = false
		local ok, err = pcall(function()
			record.store:UpdateAsync(getKey(record.userId), function(raw: any)
				local envelope =
					SaveSchema.write(raw, sessionId, snapshot, os.time(), SaveConfig.lockDuration, isFinal)
				written = envelope ~= nil
				if envelope == nil then
					return nil
				end
				return envelope, getUserIds(record.userId)
			end)
		end)
		attempt += 1
		if ok then
			result = if written then "ok" else "lockLost"
			break
		end
		warn(`Speichern fehlgeschlagen ({record.userId}): {err}`)
		local delay = if isFinal then SaveConfig.retryDelays[attempt] else nil
		if delay == nil then
			break
		end
		task.wait(delay)
	end

	record.isFailing = result ~= "ok"
	record.isBusy = false
	return result
end

return SaveService
