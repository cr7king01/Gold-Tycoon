--!nocheck
-- Nachgebaute Roblox-Umgebung für tests/server.
-- Echte Instanzen aus Lune prüfen Eigenschaften und Datentypen. Netzwerk, Physik und Darstellung fehlen.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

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

local function createSignal()
	local signal = { handlers = {} }
	function signal:Connect(handler)
		table.insert(self.handlers, handler)
	end
	function signal:Fire(...)
		for _, handler in self.handlers do
			handler(...)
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

local mock = { now = 0, sent = {} }

-- Verbindungen vom Server zum jeweiligen Client
local clientSignals = {}
local function clientSignal(player, name)
	clientSignals[player] = clientSignals[player] or {}
	clientSignals[player][name] = clientSignals[player][name] or createSignal()
	return clientSignals[player][name]
end
local serverSignals = {}
for _, name in { "StateSync", "Notify", "RequestPurchase" } do
	serverSignals[name] = createSignal()
end

local function createRemotes(player)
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
					table.insert(mock.sent, { name = name, player = target, args = { ... } })
					clientSignal(target, name):Fire(...)
				end,
			}
	end
	function remotes:WaitForChild(name)
		return assert(self[name], name)
	end
	return remotes
end

function mock.getRemotes(player)
	return createRemotes(player)
end

mock.players = { PlayerAdded = createSignal(), PlayerRemoving = createSignal(), list = {} }

-- Eigene Welt für Server (player = nil) oder einen Client: eigene Modulinstanzen, eigene Objekte.
function mock.createRealm(player)
	local realm = { instances = {}, delayed = {} }
	local replicatedStorage = { Shared = node("shared"), Remotes = createRemotes(player) }
	function replicatedStorage:WaitForChild(name)
		return assert(self[name], name)
	end
	local services = {
		Players = {
			PlayerAdded = mock.players.PlayerAdded,
			PlayerRemoving = mock.players.PlayerRemoving,
			LocalPlayer = player,
			GetPlayers = function()
				return mock.players.list
			end,
		},
		Workspace = wrap(roblox.Instance.new("Folder")),
		ReplicatedStorage = replicatedStorage,
	}

	local loaded = {}
	function realm.load(path)
		if loaded[path] == nil then
			local environment = {
				game = {
					GetService = function(_, name)
						return assert(services[name], name)
					end,
				},
				script = node(path),
				Instance = {
					new = function(class)
						local instance = wrap(roblox.Instance.new(class))
						table.insert(realm.instances, instance)
						return instance
					end,
				},
				os = {
					clock = function()
						return mock.now
					end,
				},
				task = {
					wait = coroutine.yield,
					delay = function(_, callback)
						table.insert(realm.delayed, callback)
					end,
				},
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
			environment.typeof = typeof
			local source = assert(sources[path], `Modul fehlt: {path}`)
			loaded[path] = luau.load(source, { debugName = path, environment = environment })() or true
		end
		return loaded[path]
	end
	return realm
end

function mock.createPlayer(point)
	local root = {
		Position = roblox.Vector3.new(point.x, 3, point.z),
		IsA = function()
			return true
		end,
	}
	local humanoid = { Health = 100 }
	local playerGui = wrap(roblox.Instance.new("Folder"))
	return {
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
