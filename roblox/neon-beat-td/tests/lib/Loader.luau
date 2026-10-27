--!strict
-- Rojo 트리를 Lune 에서 흉내 내는 모듈 로더.
-- src/ 코드는 Roblox 관용구(`require(script.Parent.X)`, `game:GetService(...)`)를 그대로 쓰고,
-- 테스트에서는 이 로더가 파일시스템 경로를 Instance 처럼 보이는 프록시로 감싸 실행한다.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local task = require("@lune/task")

local Signal = require("../mocks/Signal")

local Loader = {}
Loader.__index = Loader

-- Rojo 매핑 (default.project.json 과 동일하게 유지)
local ROOT = "."
local MOUNTS = {
	ReplicatedStorage = { Shared = ROOT .. "/src/shared" },
	ServerScriptService = { Server = ROOT .. "/src/server" },
	StarterPlayerScripts = { Client = ROOT .. "/src/client" },
}

-- Lune 의 fs 는 yield 하므로 메타메서드(__index) 안에서 쓸 수 없다.
-- 시작 시 src 트리를 한 번 훑어 경로/소스를 메모리에 색인한다.
local DIRS: { [string]: boolean } = {}
local FILES: { [string]: string } = {}
local CHILDREN: { [string]: { string } } = {}

local function scan(path: string)
	DIRS[path] = true
	local entries = fs.readDir(path)
	table.sort(entries)
	CHILDREN[path] = entries
	for _, entry in entries do
		local full = path .. "/" .. entry
		if fs.isDir(full) then
			scan(full)
		elseif string.match(entry, "%.luau?$") then
			FILES[full] = fs.readFile(full)
		end
	end
end

for _, mount in MOUNTS do
	for _, path in mount do
		if fs.isDir(path) then
			scan(path)
		end
	end
end

local function isDir(path: string): boolean
	return DIRS[path] == true
end

local function isFile(path: string): boolean
	return FILES[path] ~= nil
end

local SCRIPT_SUFFIXES = { ".luau", ".server.luau", ".client.luau", ".lua" }

export type Options = {
	services: { [string]: any }?,
	placeId: number?,
	jobId: string?,
	globals: { [string]: any }?,
	-- 서비스 컨테이너에 추가로 둘 자식 (예: ReplicatedStorage.Remotes 폴더)
	extraChildren: { [string]: { [string]: any } }?,
}

function Loader.new(options: Options?)
	local opts = options or {}
	local self = setmetatable({}, Loader) :: any
	self._cache = {} :: { [string]: any }
	self._proxies = {} :: { [string]: any }
	self._loading = {} :: { [string]: boolean }
	self.closeCallbacks = {} :: { () -> () }

	local services: { [string]: any } = table.clone(opts.services or {})

	local game = {}
	game.PlaceId = opts.placeId or 0
	game.JobId = opts.jobId or "test-job"
	game.Name = "Game"
	function game.GetService(_, name: string)
		local svc = services[name]
		if svc then
			return svc
		end
		local mount = MOUNTS[name]
		if mount then
			svc = self:_container(name, mount)
			services[name] = svc
			return svc
		end
		error("[Loader] 모킹되지 않은 서비스: " .. name, 2)
	end
	function game.BindToClose(_, fn: () -> ())
		table.insert(self.closeCallbacks, fn)
	end
	self.game = game
	self.services = services
	self.globals = opts.globals or {}
	self.extraChildren = opts.extraChildren or {}
	return self
end

-- 서비스 같은 컨테이너 (자식으로 마운트된 디렉터리를 가짐)
function Loader:_container(name: string, mount: { [string]: string })
	local container = { Name = name, ClassName = name, ChildAdded = Signal.new() }
	local extra = self.extraChildren[name] or {}
	return setmetatable(container, {
		__index = function(_, key)
			if key == "FindFirstChild" or key == "WaitForChild" then
				return function(_, child: string)
					if extra[child] then
						return extra[child]
					end
					local p = mount[child]
					return p and self:_proxy(p, container) or nil
				end
			end
			if extra[key] then
				return extra[key]
			end
			local p = mount[key]
			if p then
				return self:_proxy(p, container)
			end
			error(tostring(key) .. " is not a valid member of " .. name, 2)
		end,
	})
end

-- 파일/디렉터리를 Instance 처럼 보이게 하는 프록시
function Loader:_proxy(path: string, parent: any)
	local cached = self._proxies[path]
	if cached then
		return cached
	end
	local name = string.match(path, "([^/]+)$") :: string
	for _, suffix in SCRIPT_SUFFIXES do
		if string.sub(name, -#suffix) == suffix then
			name = string.sub(name, 1, -#suffix - 1)
			break
		end
	end
	local dir = isDir(path)
	local source: string? = nil
	if dir then
		for _, suffix in SCRIPT_SUFFIXES do
			if isFile(path .. "/init" .. suffix) then
				source = path .. "/init" .. suffix
				break
			end
		end
	else
		source = path
	end

	local proxy = { __path = path, __source = source, Name = name }
	local function child(key: string): any
		if not dir then
			return nil
		end
		if isDir(path .. "/" .. key) then
			return self:_proxy(path .. "/" .. key, proxy)
		end
		for _, suffix in SCRIPT_SUFFIXES do
			local p = path .. "/" .. key .. suffix
			if isFile(p) then
				return self:_proxy(p, proxy)
			end
		end
		return nil
	end
	setmetatable(proxy, {
		__index = function(_, key)
			if key == "Parent" then
				return parent
			elseif key == "FindFirstChild" or key == "WaitForChild" then
				return function(_, n: string)
					local c = child(n)
					if c == nil and key == "WaitForChild" then
						error("[Loader] WaitForChild 실패: " .. path .. "/" .. n, 2)
					end
					return c
				end
			elseif key == "GetChildren" then
				return function()
					local list = {}
					if dir then
						for _, entry in CHILDREN[path] or {} do
							if not string.match(entry, "^init%.") then
								local c = child(
									(
										string
											.gsub(entry, "%.server%.luau$", "")
											:gsub("%.client%.luau$", "")
											:gsub("%.luau$", "")
									)
								)
								if c then
									table.insert(list, c)
								end
							end
						end
					end
					return list
				end
			elseif key == "IsA" then
				return function(_, className: string)
					if className == "ModuleScript" then
						return source ~= nil
					end
					return className == "Folder" and dir
				end
			end
			local c = child(key)
			if c ~= nil then
				return c
			end
			error(tostring(key) .. " is not a valid member of " .. path, 2)
		end,
	})
	self._proxies[path] = proxy
	return proxy
end

function Loader:_require(target: any): any
	if type(target) ~= "table" or rawget(target, "__source") == nil then
		error("[Loader] require 대상이 모듈 프록시가 아님: " .. tostring(target), 2)
	end
	local sourcePath = rawget(target, "__source") :: string
	local cached = self._cache[sourcePath]
	if cached ~= nil then
		return cached
	end
	if self._loading[sourcePath] then
		error("[Loader] 순환 require: " .. sourcePath, 2)
	end
	self._loading[sourcePath] = true

	local env: { [string]: any } = {
		script = target,
		game = self.game,
		workspace = self.services.Workspace,
		require = function(t)
			return self:_require(t)
		end,
		task = task,
		Vector3 = roblox.Vector3,
		Vector2 = roblox.Vector2,
		CFrame = roblox.CFrame,
		Color3 = roblox.Color3,
		UDim = roblox.UDim,
		UDim2 = roblox.UDim2,
		Enum = roblox.Enum,
		Instance = roblox.Instance,
		NumberRange = roblox.NumberRange,
		tick = os.clock,
		typeof = typeof,
	}
	for k, v in self.globals do
		env[k] = v
	end

	local chunk = luau.load(FILES[sourcePath], {
		debugName = sourcePath,
		environment = env,
	})
	local ok, result = pcall(chunk)
	self._loading[sourcePath] = nil
	if not ok then
		error("[Loader] " .. sourcePath .. " 로드 실패: " .. tostring(result), 2)
	end
	self._cache[sourcePath] = result
	return result
end

-- 색인된 소스 파일 (정적 검사 테스트용): 경로 → 내용
function Loader.sources(): { [string]: string }
	return table.clone(FILES)
end

-- 편의 함수: ctx:shared("Sim/Path") == require(ReplicatedStorage.Shared.Sim.Path)
function Loader:_resolve(serviceName: string, mountName: string, rel: string)
	local node = self.game:GetService(serviceName)[mountName]
	for part in string.gmatch(rel, "[^/]+") do
		node = node[part]
	end
	return self:_require(node)
end

function Loader:shared(rel: string)
	return self:_resolve("ReplicatedStorage", "Shared", rel)
end

function Loader:server(rel: string)
	return self:_resolve("ServerScriptService", "Server", rel)
end

function Loader:client(rel: string)
	return self:_resolve("StarterPlayerScripts", "Client", rel)
end

return Loader
