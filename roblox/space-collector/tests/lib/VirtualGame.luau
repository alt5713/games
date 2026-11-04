--!nonstrict
--[[
	Lune 헤드리스 테스트용 가상 DataModel.

	test.project.json 을 읽어 Rojo 와 같은 규칙으로 파일을 가상 Instance 트리로 만든다.
	각 모듈은 `script` 와 instance 방식 `require` 가 주입된 환경에서 로드되므로,
	게임 코드는 Roblox 와 똑같이 `require(script.Parent.Foo)` 를 쓸 수 있다.
]]

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local serde = require("@lune/serde")

local VirtualGame = {}

local Node = {}

local methods = {}

function methods:GetChildren()
	local list = {}
	for _, child in rawget(self, "_children") do
		table.insert(list, child)
	end
	table.sort(list, function(a, b)
		return a.Name < b.Name
	end)
	return list
end

function methods:GetDescendants()
	local list = {}
	local function walk(node)
		for _, child in node:GetChildren() do
			table.insert(list, child)
			walk(child)
		end
	end
	walk(self)
	return list
end

function methods:FindFirstChild(name)
	return rawget(self, "_children")[name]
end

function methods:WaitForChild(name)
	local child = rawget(self, "_children")[name]
	if child == nil then
		error(("Infinite yield: %s is not a child of %s"):format(name, self.Name), 2)
	end
	return child
end

function methods:IsA(className)
	if className == "Instance" then
		return true
	end
	if className == "LuaSourceContainer" then
		return self.ClassName == "ModuleScript"
			or self.ClassName == "Script"
			or self.ClassName == "LocalScript"
	end
	return self.ClassName == className
end

function methods:GetFullName()
	local parts = {}
	local node = self
	while node ~= nil and node.ClassName ~= "DataModel" do
		table.insert(parts, 1, node.Name)
		node = node.Parent
	end
	return table.concat(parts, ".")
end

function methods:GetService(name)
	local child = rawget(self, "_children")[name]
	if child == nil then
		child = VirtualGame._newNode(name, name, self)
	end
	return child
end

Node.__index = function(self, key)
	local method = methods[key]
	if method ~= nil then
		return method
	end
	local child = rawget(self, "_children")[key]
	if child ~= nil then
		return child
	end
	error(("%s is not a valid member of %s"):format(tostring(key), rawget(self, "Name")), 2)
end

Node.__tostring = function(self)
	return rawget(self, "Name")
end

function VirtualGame._newNode(name: string, className: string, parent)
	local node = setmetatable({
		Name = name,
		ClassName = className,
		Parent = parent,
		_children = {},
		_source = nil,
		_filePath = nil,
	}, Node)
	if parent ~= nil then
		rawget(parent, "_children")[name] = node
	end
	return node
end

-- Rojo 파일명 규칙: Foo.server.luau → Script "Foo", Foo.client.luau → LocalScript, Foo.luau → ModuleScript
local function classifyFile(fileName: string): (string?, string?)
	local base = fileName:match("^(.*)%.luau$") or fileName:match("^(.*)%.lua$")
	if base == nil then
		return nil, nil
	end
	local serverName = base:match("^(.*)%.server$")
	if serverName then
		return serverName, "Script"
	end
	local clientName = base:match("^(.*)%.client$")
	if clientName then
		return clientName, "LocalScript"
	end
	return base, "ModuleScript"
end

local function mountPath(parent, name: string, path: string)
	if fs.isFile(path) then
		local fileName = path:match("[^/]+$") or path
		local _, className = classifyFile(fileName)
		local node = VirtualGame._newNode(name, className or "ModuleScript", parent)
		rawset(node, "_filePath", path)
		return node
	end

	local entries = fs.readDir(path)
	table.sort(entries)
	local initFile = nil
	for _, entry in entries do
		if entry == "init.luau" or entry == "init.lua" then
			initFile = path .. "/" .. entry
		end
	end

	local folder = VirtualGame._newNode(name, if initFile then "ModuleScript" else "Folder", parent)
	if initFile then
		rawset(folder, "_filePath", initFile)
	end

	for _, entry in entries do
		local full = path .. "/" .. entry
		if fs.isDir(full) then
			mountPath(folder, entry, full)
		elseif entry ~= "init.luau" and entry ~= "init.lua" then
			local childName, className = classifyFile(entry)
			if childName then
				local node = VirtualGame._newNode(childName, className :: string, folder)
				rawset(node, "_filePath", full)
			end
		end
	end
	return folder
end

local function mountTree(parent, name: string, spec, root: string)
	local node
	if spec["$path"] then
		node = mountPath(parent, name, root .. "/" .. spec["$path"])
	else
		node = VirtualGame._newNode(name, spec["$className"] or name, parent)
	end
	for key, child in spec do
		if type(key) == "string" and key:sub(1, 1) ~= "$" and type(child) == "table" then
			mountTree(node, key, child, root)
		end
	end
	return node
end

--[[
	projectFile 을 마운트한 가상 game 을 만든다.
	globals 는 모든 모듈 환경에 추가로 주입할 값(예: tick, TestService 목)이다.
]]
function VirtualGame.create(root: string, projectFile: string, globals: { [string]: any }?)
	local project = serde.decode("json", fs.readFile(root .. "/" .. projectFile))
	local game = VirtualGame._newNode("game", "DataModel", nil)
	for key, child in project.tree do
		if key:sub(1, 1) ~= "$" then
			mountTree(game, key, child, root)
		end
	end

	local cache = {}
	local loading = {}

	local requireModule
	requireModule = function(target)
		if type(target) ~= "table" or getmetatable(target) ~= Node then
			error("virtual require expects a virtual ModuleScript, got " .. tostring(target), 2)
		end
		local filePath = rawget(target, "_filePath")
		if filePath == nil or target.ClassName ~= "ModuleScript" then
			error(("%s is not a ModuleScript"):format(target:GetFullName()), 2)
		end
		if cache[target] ~= nil then
			return cache[target].value
		end
		if loading[target] then
			error("cyclic require: " .. target:GetFullName(), 2)
		end
		loading[target] = true

		local env = {
			script = target,
			require = requireModule,
			game = game,
		}
		if globals then
			for key, value in globals do
				env[key] = value
			end
		end

		local chunk = luau.load(fs.readFile(filePath), {
			debugName = filePath,
			environment = env,
			injectGlobals = true,
		})
		local value = chunk()
		loading[target] = nil
		cache[target] = { value = value }
		return value
	end

	return game, requireModule
end

return VirtualGame
