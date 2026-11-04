--!nonstrict
--[[
	모든 소스(.luau)가 Luau 로 컴파일되는지 확인한다(문법 오류 검사).
	서버·클라이언트 스크립트는 Roblox API 를 써서 Lune 에서 실행할 수 없으므로 컴파일만 본다.
	정적 검사도 함께 한다.
	  - 모호한 호출: 줄이 `(` 로 시작하고 앞 문장이 식으로 끝나면 Luau 가 앞 식을 함수로 부른다
	    (예전 client/Net.luau 의 `assert(...)` 다음 줄 `(folder:WaitForChild(...))` 버그). 그런 줄을 찾으면 실패.
	  - 문구 키: src 에 문자열로 쓴 "err.* / msg.* / shop.* / ui.* / tut.*" 키가 Strings 표에 모두 있는지.
	사용: lune run tests/check_compile.luau
]]

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

local failures = 0
local count = 0

-- 앞 줄이 이렇게 끝나면 다음 줄의 `(` 는 새 문장/식의 시작이라 안전하다.
local SAFE_ENDINGS = {
	"then",
	"do",
	"else",
	"repeat",
	"(",
	"{",
	",",
	"=",
	"..",
	"and",
	"or",
	"not",
	"return",
	"[",
	"+",
	"-",
	"*",
	"/",
}

local function endsSafely(line: string): boolean
	local trimmed = line:gsub("%-%-.*$", ""):gsub("%s+$", "")
	if trimmed == "" then
		return true
	end
	-- 함수 머리(`function f(a): T`) 다음 줄은 몸통의 첫 문장이다
	if
		trimmed:match("^%s*local%s+function[%s%(]")
		or trimmed:match("^%s*function[%s%(]")
		or trimmed:match("function%s*%(.*%)[^%)]*$")
	then
		return true
	end
	for _, ending in SAFE_ENDINGS do
		if trimmed:sub(-#ending) == ending then
			local before = trimmed:sub(-#ending - 1, -#ending - 1)
			-- 키워드는 단어 경계여야 한다(예: "undo" 가 "do" 로 끝나는 것으로 보지 않게)
			if not ending:match("^%a+$") or before == "" or not before:match("[%w_]") then
				return true
			end
		end
	end
	return false
end

local function checkAmbiguousCalls(path: string, source: string)
	local previous = ""
	local inBlockComment = false
	for lineNumber, line in source:split("\n") do
		if inBlockComment then
			if line:find("]]", 1, true) then
				inBlockComment = false
			end
			continue
		end
		if line:match("^%s*%-%-%[%[") then
			inBlockComment = not line:find("]]", 1, true)
			continue
		end
		if line:match("^%s*%-%-") or line:match("^%s*$") then
			continue
		end
		-- StyLua 가 이어 붙인 모양: `assert(...)(` — 값을 돌려주지 않는 내장 함수의 결과를 다시 부른다
		for _, builtin in { "assert", "print", "warn", "error" } do
			local rest = line:match("^%s*" .. builtin .. "(%b().*)$")
			if rest and rest:match("^%b()%s*%(") then
				failures += 1
				print(("AMBIGUOUS CALL %s:%d: result of %s(...) is called"):format(path, lineNumber, builtin))
			end
		end
		if line:match("^%s*%(") and not endsSafely(previous) then
			failures += 1
			print(("AMBIGUOUS CALL %s:%d: line starts with '(' after an expression"):format(path, lineNumber))
		end
		previous = line
	end
end

local function walk(dir: string)
	for _, entry in fs.readDir(dir) do
		local path = dir .. "/" .. entry
		if fs.isDir(path) then
			walk(path)
		elseif entry:match("%.luau$") then
			count += 1
			local source = fs.readFile(path)
			local ok, err = pcall(luau.compile, source)
			if not ok then
				failures += 1
				print("COMPILE ERROR " .. path .. ": " .. tostring(err))
			end
			checkAmbiguousCalls(path, source)
		end
	end
end

walk("src")
for _, entry in fs.readDir("tests") do
	if entry:match("%.luau$") then
		count += 1
		local ok, err = pcall(luau.compile, fs.readFile("tests/" .. entry))
		if not ok then
			failures += 1
			print("COMPILE ERROR tests/" .. entry .. ": " .. tostring(err))
		end
	end
end
walk("tests/mocks")
walk("tests/lib")
walk("scripts")

-- 문구 키 검사
local stringsSource = fs.readFile("src/shared/Game/Locale/Strings.luau")
local known: { [string]: boolean } = {}
for key in stringsSource:gmatch('%["([%w_%.]+)"%]%s*=') do
	known[key] = true
end
local missingKeys = 0
local function scanKeys(dir: string)
	for _, entry in fs.readDir(dir) do
		local path = dir .. "/" .. entry
		if fs.isDir(path) then
			scanKeys(path)
		elseif entry:match("%.luau$") and path ~= "src/shared/Game/Locale/Strings.luau" then
			for key in fs.readFile(path):gmatch('"((%a+)%.[%w_%.]+)"') do
				local prefix = key:match("^(%a+)%.")
				local isMessage = prefix == "err"
					or prefix == "msg"
					or prefix == "shop"
					or prefix == "ui"
					or prefix == "tut"
					or prefix == "kick"
					or prefix == "btn"
					or prefix == "fx"
					or prefix == "onb"
					or prefix == "quest"
					or prefix == "goal"
				-- "ui.stage_" .. x 처럼 이어 붙이는 접두사는 건너뛴다
				if isMessage and not key:match("[_%.]$") and not known[key] then
					missingKeys += 1
					print(("MISSING STRING %s: %s"):format(path, key))
				end
			end
		end
	end
end
scanKeys("src")
failures += missingKeys

-- 원격 등록 검사(보안): 클라→서버 원격은 모두 서버에서 정확히 한 번 NetService.on 으로 등록돼야 하고
-- (= RemoteGuard 레이트 리밋 + 인자 검증을 거침), OnServerEvent 를 직접 연결하는 곳은 NetService 뿐이어야 한다.
-- RemoteFunction(서버가 클라이언트 응답을 기다림)은 쓰지 않는다.
local remotesSource = fs.readFile("src/shared/Game/Net/Remotes.luau")
local toServerBlock = remotesSource:match("Remotes%.ToServer = table%.freeze%((%b{})%)")
local handled: { [string]: number } = {}
local remoteProblems = 0
local function scanServer(dir: string)
	for _, entry in fs.readDir(dir) do
		local path = dir .. "/" .. entry
		if fs.isDir(path) then
			scanServer(path)
		elseif entry:match("%.luau$") then
			local source = fs.readFile(path)
			for name in source:gmatch('NetService%.on%(%s*"([%w_]+)"') do
				handled[name] = (handled[name] or 0) + 1
			end
			if source:find("OnServerEvent:Connect", 1, true) and not path:match("NetService%.luau$") then
				remoteProblems += 1
				print(
					"REMOTE " .. path .. ": connects OnServerEvent directly (must go through NetService.on)"
				)
			end
		end
	end
end
scanServer("src/server")
local remoteCount = 0
for name in (toServerBlock or ""):gmatch("([%w_]+)%s*=") do
	remoteCount += 1
	if handled[name] ~= 1 then
		remoteProblems += 1
		print(
			("REMOTE %s is registered %d time(s) on the server (expected 1)"):format(name, handled[name] or 0)
		)
	end
end
for _, dir in { "src/server", "src/client", "src/shared" } do
	local function scanRF(d: string)
		for _, entry in fs.readDir(d) do
			local path = d .. "/" .. entry
			if fs.isDir(path) then
				scanRF(path)
			elseif
				entry:match("%.luau$") and fs.readFile(path):find('Instance.new("RemoteFunction")', 1, true)
			then
				remoteProblems += 1
				print("REMOTE " .. path .. ": RemoteFunction is not allowed")
			end
		end
	end
	scanRF(dir)
end
if remoteCount == 0 then
	remoteProblems += 1
	print("REMOTE could not read Remotes.ToServer")
end
print(("remotes: %d client->server, all guarded once: %s"):format(remoteCount, tostring(remoteProblems == 0)))
failures += remoteProblems
print(("compiled %d files, %d failure(s)"):format(count, failures))
process.exit(if failures > 0 then 1 else 0)
