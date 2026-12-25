--!nocheck
-- Nachgebaute Roblox-Umgebung für tests/server.
-- Echte Instanzen aus Lune prüfen Eigenschaften und Datentypen. Netzwerk, Physik und Darstellung fehlen.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local SOURCE = "src/"

-- Quelltexte vorab laden, weil das Lesen Coroutinen unterbricht
local sources = {}
local function scan(folder)
	for _, name in fs.readDir(SOURCE .. folder) do
		local path = folder .. name
		if fs.isDir(SOURCE .. path) then
			scan(path .. "/")
		else
			local key = path:gsub("%.luau$", ""):gsub("%.server$", ""):gsub("%.client$", "")
			sources[key] = fs.readFile(SOURCE .. path)
		end
	end
end
scan("")

-- Wie im Original läuft jeder Empfänger in einem eigenen Thread.
local spawnHandler
local function createSignal()
	local signal = { handlers = {} }
	function signal:Connect(handler)
		table.insert(self.handlers, handler)
	end
	function signal:Fire(...)
		for _, handler in self.handlers do
			spawnHandler(handler, ...)
		end
	end
	return signal
end

local EVENTS = { Triggered = true, Activated = true }
local realByProxy = {}
local function wrap(instance)
	local events = {}
	local proxy = setmetatable({}, {
		__index = function(_, key)
			if EVENTS[key] then
				events[key] = events[key] or createSignal()
				return events[key]
			end
			return instance[key]
		end,
		__newindex = function(_, key, value)
			instance[key] = if key == "Parent" then realByProxy[value] else value
		end,
	})
	realByProxy[proxy] = instance
	return proxy
end

-- Steht für ein ModuleScript, script.Parent und Ordner
local function node(path)
	return setmetatable({ path = path }, {
		__index = function(_, key)
			if key == "Parent" then
				return node((path:gsub("/[^/]+$", "")))
			elseif key == "WaitForChild" then
				return function(_, name)
					return node(`{path}/{name}`)
				end
			end
			return node(`{path}/{key}`)
		end,
	})
end

-- now: Sekunden seit Start (os.clock), epoch + now: Uhrzeit (os.time)
local mock = { now = 0, epoch = 1_000_000, warnings = {}, isStudio = false }

-- Kleiner Scheduler mit eigener Uhr, damit Wartezeiten sofort vergehen
local queue = {}
local order = 0
local function schedule(at, thread, ...)
	order += 1
	local entry = { at = at, order = order, thread = thread, args = { ... }, server = nil }
	table.insert(queue, entry)
	return entry
end
local function resumeThread(thread, ...)
	local ok, err = coroutine.resume(thread, ...)
	if not ok then
		error(debug.traceback(thread, tostring(err)), 0)
	end
end
local function spawn(callback, ...)
	local thread = coroutine.create(callback)
	resumeThread(thread, ...)
	return thread
end
spawnHandler = spawn

-- Führt alles aus, was bis jetzt fällig ist.
function mock.run()
	while true do
		local best
		for index, entry in queue do
			local other = best and queue[best]
			if entry.at <= mock.now and (not other or entry.at < other.at or (entry.at == other.at and entry.order < other.order)) then
				best = index
			end
		end
		if not best then
			return
		end
		local entry = table.remove(queue, best)
		-- Abgestürzte Server führen nichts mehr aus.
		if not (entry.server and entry.server.hasCrashed) then
			resumeThread(entry.thread, table.unpack(entry.args))
		end
	end
end

-- Lässt Zeit in kleinen Schritten vergehen.
function mock.advance(seconds)
	local target = mock.now + seconds
	while mock.now < target do
		mock.now = math.min(mock.now + 0.05, target)
		mock.run()
	end
end

-- Datenspeicher, den sich alle Server teilen. Werte gehen wie im Original als JSON hin und her.
mock.stores = {}
mock.dataStore = {
	fail = false, -- true: jeder Aufruf schlägt fehl
	failAfterWrite = 0, -- so viele Aufrufe schreiben, melden aber trotzdem einen Fehler
	latency = 0,
	calls = 0,
	isPublished = true,
}
local function createStore(name)
	mock.stores[name] = mock.stores[name] or {}
	local values = mock.stores[name]
	return {
		UpdateAsync = function(_, key, transform)
			local control = mock.dataStore
			control.calls += 1
			if control.latency > 0 then
				schedule(mock.now + control.latency, coroutine.running())
				coroutine.yield()
			end
			if control.fail then
				error(if control.fail == true then "502: InternalError" else control.fail, 0)
			end
			local old = values[key] and serde.decode("json", values[key])
			local new = transform(old)
			if new ~= nil then
				values[key] = serde.encode("json", new)
			end
			if control.failAfterWrite > 0 then
				control.failAfterWrite -= 1
				error("502: Antwort verloren", 0)
			end
		end,
	}
end
function mock.read(store, key)
	local value = mock.stores[store] and mock.stores[store][tostring(key)]
	return value and serde.decode("json", value)
end
function mock.write(store, key, value)
	mock.stores[store] = mock.stores[store] or {}
	mock.stores[store][tostring(key)] = serde.encode("json", value)
end

-- MemoryStore, ebenfalls von allen Servern geteilt
mock.memory = { maps = {}, fail = false }
local function createHashMap(name)
	mock.memory.maps[name] = mock.memory.maps[name] or {}
	local values = mock.memory.maps[name]
	local function get(key)
		local item = values[key]
		return if item and item.expiresAt > mock.now then serde.decode("json", item.value) else nil
	end
	return {
		GetAsync = function(_, key)
			assert(not mock.memory.fail, "MemoryStore ausgefallen")
			return get(key)
		end,
		SetAsync = function(self, key, value, expiration)
			self:UpdateAsync(key, function()
				return value
			end, expiration)
		end,
		UpdateAsync = function(_, key, transform, expiration)
			assert(not mock.memory.fail, "MemoryStore ausgefallen")
			local new = transform(get(key))
			if new ~= nil then
				values[key] = { value = serde.encode("json", new), expiresAt = mock.now + expiration }
			end
		end,
	}
end
mock.getHashMap = createHashMap

-- failCalls: so viele Aufrufe werfen Fehler; failInit: so viele Teleports brechen danach ab; stuck: niemand kommt an
mock.teleport = { failCalls = 0, failInit = 0, failReason = "Failure", stuck = false, log = {} }

local guidCount = 0

-- Eigene Modulinstanzen und Objekte für einen Server oder einen Client
local function createRealm(server, player)
	local realm = { instances = {} }
	local remotes = server.createRemotes(player)
	local replicatedStorage = { Shared = node("shared"), Remotes = remotes }
	function replicatedStorage:WaitForChild(name)
		return assert(self[name], name)
	end
	local services = {
		Players = {
			PlayerAdded = server.playerAdded,
			PlayerRemoving = server.playerRemoving,
			LocalPlayer = player,
			GetPlayers = function()
				return table.clone(server.players)
			end,
		},
		Workspace = wrap(roblox.Instance.new("Folder")),
		ReplicatedStorage = replicatedStorage,
		RunService = {
			IsStudio = function()
				return mock.isStudio
			end,
		},
		ServerScriptService = { Common = node("common") },
		HttpService = {
			GenerateGUID = function()
				guidCount += 1
				return `guid-{guidCount}`
			end,
		},
		MemoryStoreService = {
			GetHashMap = function(_, name)
				return createHashMap(name)
			end,
		},
		TeleportService = {
			TeleportInitFailed = server.teleportInitFailed,
			GetLocalPlayerTeleportData = function()
				return player.teleportData
			end,
			TeleportAsync = function(_, placeId, players, options)
				local control = mock.teleport
				if control.failCalls > 0 then
					control.failCalls -= 1
					error("Teleport nicht möglich", 0)
				end
				for _, target in players do
					table.insert(control.log, { placeId = placeId, player = target, data = options.data, serverId = options.ReservedServerId })
					if control.failInit > 0 then
						control.failInit -= 1
						local reason = control.failReason
						schedule(mock.now + 0.5, coroutine.create(function()
							server.teleportInitFailed:Fire(target, { Name = reason }, "Attrappe")
						end))
					elseif not control.stuck then
						schedule(mock.now + 1, coroutine.create(server.leave), target)
					end
				end
			end,
		},
		DataStoreService = {
			GetDataStore = function(_, name)
				assert(mock.dataStore.isPublished, "You must publish this place to the web to access DataStore.")
				return createStore(name)
			end,
		},
	}

	local loaded = {}
	function realm.load(path)
		if loaded[path] == nil then
			local environment = {
				game = {
					PlaceId = server.placeId,
					PrivateServerId = server.privateServerId,
					PrivateServerOwnerId = 0,
					GetService = function(_, name)
						return assert(services[name], name)
					end,
					BindToClose = function(_, callback)
						table.insert(server.closeCallbacks, callback)
					end,
				},
				script = node(path),
				Instance = {
					new = function(class)
						if class == "TeleportOptions" then
							return {
								SetTeleportData = function(self, data)
									self.data = data
								end,
							}
						end
						local instance = wrap(roblox.Instance.new(class))
						table.insert(realm.instances, instance)
						return instance
					end,
				},
				os = {
					clock = function()
						return mock.now
					end,
					time = function()
						return math.floor(mock.epoch + mock.now)
					end,
				},
				task = {
					wait = function(seconds)
						local start = mock.now
						schedule(mock.now + math.max(seconds or 0, 0), coroutine.running()).server = server
						coroutine.yield()
						return mock.now - start
					end,
					delay = function(seconds, callback, ...)
						schedule(mock.now + seconds, coroutine.create(callback), ...)
					end,
					spawn = spawn,
				},
				warn = function(message)
					table.insert(mock.warnings, message)
				end,
				typeof = typeof,
				require = function(target)
					if type(target) == "table" then
						return realm.load(target.path)
					end
					local folder = path:gsub("/[^/]+$", "")
					while target:sub(1, 3) == "../" do
						folder, target = folder:gsub("/[^/]+$", ""), target:sub(4)
					end
					return realm.load(`{folder}/{target:gsub("^%./", "")}`)
				end,
			}
			for _, name in { "Vector3", "Vector2", "UDim2", "Color3", "Enum" } do
				environment[name] = roblox[name]
			end
			local source = assert(sources[path], `Modul fehlt: {path}`)
			loaded[path] = luau.load(source, { debugName = path, environment = environment })() or true
		end
		return loaded[path]
	end
	return realm
end

-- Ein Spielserver. start() führt den echten Servercode aus.
-- privateServerId angeben für einen reservierten Server
-- isLobby: Code aus src/lobby statt aus src
function mock.createServer(privateServerId, isLobby)
	local root = if isLobby then "lobby/" else ""
	local server = {
		players = {},
		playerAdded = createSignal(),
		playerRemoving = createSignal(),
		closeCallbacks = {},
		teleportInitFailed = createSignal(),
		privateServerId = privateServerId or "",
		placeId = 0,
		sent = {},
		hasCrashed = false,
	}
	local serverSignals = {}
	for _, name in { "StateSync", "Notify", "RequestPurchase", "RequestSetClosed", "TravelStatus", "FriendWorlds", "RequestOwnWorld", "RequestFriendWorlds", "RequestJoin" } do
		serverSignals[name] = createSignal()
	end
	local clientSignals = {}
	local function clientSignal(player, name)
		clientSignals[player] = clientSignals[player] or {}
		clientSignals[player][name] = clientSignals[player][name] or createSignal()
		return clientSignals[player][name]
	end

	-- player = nil: Sicht des Servers
	function server.createRemotes(player)
		local remotes = {}
		for name, serverSignal in serverSignals do
			remotes[name] = if player
				then {
					OnClientEvent = clientSignal(player, name),
					FireServer = function(_, ...)
						serverSignal:Fire(player, ...)
					end,
				}
				else {
					OnServerEvent = serverSignal,
					FireClient = function(_, target, ...)
						table.insert(server.sent, { name = name, player = target, args = { ... } })
						clientSignal(target, name):Fire(...)
					end,
				}
		end
		function remotes:WaitForChild(name)
			return assert(self[name], name)
		end
		return remotes
	end

	local realm = createRealm(server, nil)
	server.load, server.instances = realm.load, realm.instances

	function server.start()
		spawn(realm.load, `{root}server/Main`)
	end
	function server.leave(player)
		local index = table.find(server.players, player)
		if index then
			table.remove(server.players, index)
			server.playerRemoving:Fire(player)
		end
	end
	function server.join(player)
		player.kickMessage = nil
		player.Kick = function(_, message)
			player.kickMessage = message
			-- Wie im Original folgt PlayerRemoving erst nach dem Aufruf.
			schedule(mock.now, coroutine.create(server.leave), player)
		end
		table.insert(server.players, player)
		server.playerAdded:Fire(player)
	end
	-- prepare(client): optional, läuft vor dem Clientcode
	function server.createClient(player, prepare)
		local client = createRealm(server, player)
		if prepare then
			prepare(client)
		end
		spawn(client.load, `{root}client/Main`)
		return client
	end
	-- Normales Herunterfahren. Gibt eine Funktion zurück, die sagt, ob alles fertig ist.
	function server.close()
		local open = #server.closeCallbacks
		for _, callback in server.closeCallbacks do
			spawn(function()
				callback()
				open -= 1
			end)
		end
		return function()
			return open == 0
		end
	end
	return server
end

local userIdCount = 0

-- userId angeben, wenn dasselbe Konto neu beitritt
function mock.createPlayer(point, userId)
	local root = {
		Position = roblox.Vector3.new(point.x, 3, point.z),
		IsA = function()
			return true
		end,
	}
	local humanoid = { Health = 100 }
	local playerGui = wrap(roblox.Instance.new("Folder"))
	if userId == nil then
		userIdCount += 1
		userId = userIdCount
	end
	return {
		UserId = userId,
		friends = {}, -- UserId -> true
		onlineFriends = {}, -- wie GetFriendsOnlineAsync
		IsFriendsWithAsync = function(self, id)
			assert(not mock.friendsFail, "Freunde nicht erreichbar")
			return self.friends[id] == true
		end,
		GetFriendsOnlineAsync = function(self)
			assert(not mock.friendsFail, "Freunde nicht erreichbar")
			return self.onlineFriends
		end,
		GetJoinData = function(self)
			return { TeleportData = self.teleportData }
		end,
		root = root,
		playerGui = playerGui,
		WaitForChild = function()
			return playerGui
		end,
		humanoid = humanoid,
		Character = {
			FindFirstChildOfClass = function()
				return humanoid
			end,
			FindFirstChild = function()
				return root
			end,
		},
	}
end

function mock.moveTo(player, point)
	player.root.Position = roblox.Vector3.new(point.x, 3, point.z)
end

return mock
