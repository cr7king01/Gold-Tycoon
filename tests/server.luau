--!nocheck
-- Lässt den echten Servercode in einer nachgebauten Roblox-Umgebung laufen.
-- Start im Projektordner: lune run tests/server
-- Ersetzt keinen Test in Studio: Netzwerk, Physik und Darstellung fehlen hier.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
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

-- Echte Instanzen von Lune prüfen Eigenschaften und Datentypen. Nur Events werden ergänzt.
local instances, realByProxy = {}, {}
local function wrap(instance)
	local triggered = createSignal()
	local proxy = setmetatable({}, {
		__index = function(_, key)
			return if key == "Triggered" then triggered else instance[key]
		end,
		__newindex = function(_, key, value)
			instance[key] = if key == "Parent" then realByProxy[value] else value
		end,
	})
	realByProxy[proxy] = instance
	return proxy
end

local sent = {}
local function createRemote(name)
	return {
		FireClient = function(_, player, ...)
			table.insert(sent, { name = name, player = player, args = { ... } })
		end,
	}
end

-- Steht für ein ModuleScript, script.Parent und Ordner
local function node(path)
	return setmetatable({ path = path }, {
		__index = function(_, key)
			return if key == "Parent" then node((path:gsub("/[^/]+$", ""))) else node(`{path}/{key}`)
		end,
	})
end

local now = 0
local players = { PlayerAdded = createSignal(), PlayerRemoving = createSignal(), list = {} }
function players:GetPlayers()
	return self.list
end
local services = {
	Players = players,
	Workspace = wrap(roblox.Instance.new("Folder")),
	ReplicatedStorage = {
		Shared = node("shared"),
		Remotes = { StateSync = createRemote("StateSync"), Notify = createRemote("Notify") },
	},
}

local loaded = {}
local function load(path)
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
					table.insert(instances, instance)
					return instance
				end,
			},
			os = {
				clock = function()
					return now
				end,
			},
			task = { wait = coroutine.yield },
			require = function(target)
				if type(target) == "table" then
					return load(target.path)
				end
				local folder = path:gsub("/[^/]+$", "")
				while target:sub(1, 3) == "../" do
					folder, target = folder:gsub("/[^/]+$", ""), target:sub(4)
				end
				return load(`{folder}/{target:gsub("^%./", "")}`)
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

local function createPlayer(point)
	local root = {
		Position = roblox.Vector3.new(point.x, 3, point.z),
		IsA = function()
			return true
		end,
	}
	local humanoid = { Health = 100 }
	return {
		root = root,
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

local World = load("shared/Config/World")
local Balance = load("shared/Config/Balance")

-- Spieler a ist schon da, bevor der Server startet, b kommt später dazu.
local a, b = createPlayer(World.fields[1]), createPlayer(World.fields[1])
players.list = { a }
local main = coroutine.create(function()
	load("server/Main")
end)
local function resume()
	local ok, err = coroutine.resume(main)
	assert(ok, err)
end
resume()
players.PlayerAdded:Fire(b)

local prompts = {}
for _, instance in instances do
	if instance.ClassName == "ProximityPrompt" then
		local name = instance.Parent.Name
		prompts[name] = instance
	end
end
local PlayerState, WorldState = load("server/PlayerState"), load("server/WorldState")
local dataA, dataB, world = PlayerState.get(a), PlayerState.get(b), WorldState.get()

local passed, failed = 0, 0
local function check(name, actual, expected)
	if actual == expected then
		passed += 1
	else
		failed += 1
		print(`FEHLER {name}: erwartet {expected}, war {actual}`)
	end
end
local function trigger(prompt, player)
	prompts[prompt].Triggered:Fire(player)
end
local function moveTo(player, point)
	player.root.Position = roblox.Vector3.new(point.x, 3, point.z)
end
local function tick(seconds)
	for _ = 1, seconds do
		now += 1
		resume()
	end
end
local function lastNotice()
	for index = #sent, 1, -1 do
		if sent[index].name == "Notify" then
			return sent[index]
		end
	end
	return { args = {} }
end

-- Sammeln
trigger("Field1", a)
check("Sammeln", dataA.sand, 1)
trigger("Field1", a)
check("Abklingzeit beim Sammeln", dataA.sand, 1)
trigger("Field1", b)
check("Inventare sind getrennt", `{dataA.sand},{dataB.sand}`, "1,1")
check("Feldanzeige", prompts.Field1.ObjectText, `Sandfeld {Balance.fieldCapacity - 2}/{Balance.fieldCapacity}`)
now += 1
trigger("Field8", a)
check("zu weit entfernt", dataA.sand, 1)
a.humanoid.Health = 0
trigger("Field1", a)
check("tote Figur", dataA.sand, 1)
a.humanoid.Health = 100
for _ = 1, 30 do
	now += 0.5
	trigger("Field1", a)
end
check("Inventar ist begrenzt", dataA.sand, 20)
check("Hinweis Inventar voll", lastNotice().args[1], "inventoryFull")
sent = {}
resume()
check("Ticks werden nachgeholt", prompts.Field1.ObjectText, `Sandfeld {40 - 21 + 16}/{Balance.fieldCapacity}`)
check("Zustand geht an beide", #sent, 2)

-- Siebanlage
trigger("Sieve", a)
check("Einfüllen aus der Ferne", dataA.sand, 20)
moveTo(a, World.sieve)
trigger("Sieve", a)
check("Einfüllen", `{dataA.sand},{world.sieveBuffer}`, "0,20")
now += 0.3
trigger("Sieve", a)
check("Hinweis kein Sand", lastNotice().args[1], "inventoryEmpty")
now = math.floor(now)
tick(4)
check("Sieb arbeitet 2 Sand/s", world.sieveBuffer, 12)
check("Siebanzeige", prompts.Sieve.ObjectText, `Siebpuffer 12/{Balance.sieveBufferCapacity}`)
tick(6)
check("20 Sand ergeben 1 Gold", `{world.sieveBuffer},{world.gold}`, "0,1")

-- Puffer voll
dataA.sand, world.sieveBuffer = 20, Balance.sieveBufferCapacity - 5
trigger("Sieve", a)
check("Rest bleibt im Inventar", `{dataA.sand},{world.sieveBuffer}`, `15,{Balance.sieveBufferCapacity}`)
now += 0.5
trigger("Sieve", a)
check("Hinweis Puffer voll", lastNotice().args[1], "bufferFull")
check("voller Puffer nimmt nichts", dataA.sand, 15)

-- Verkauf: beide Spieler gleichzeitig
world.gold = 3
trigger("Shop", a)
check("Verkauf aus der Ferne", world.gold, 3)
moveTo(a, World.shop)
moveTo(b, World.shop)
trigger("Shop", a)
trigger("Shop", b)
check("Gold wird nur einmal verkauft", `{world.gold},{world.money}`, `0,{3 * Balance.goldPrice}`)
check("Hinweis kein Gold", lastNotice().args[1], "noGold")
check("Hinweis geht an b", lastNotice().player, b)

-- Anzeige-Zustand
sent = {}
now = math.floor(now)
tick(1)
local state = sent[#sent].args[1]
check("gemeinsames Geld in der Anzeige", state.money, 3 * Balance.goldPrice)
check("Produktionsrate wird angezeigt", state.goldPerMinute > 0, true)

-- Verlassen
players.PlayerRemoving:Fire(b)
check("Daten entfernt", PlayerState.get(b), nil)
trigger("Shop", b)
tick(1)

print(`{passed} bestanden, {failed} fehlgeschlagen`)
process.exit(if failed == 0 then 0 else 1)
