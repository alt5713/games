--!nonstrict
--[[
	--!strict 타입 검사(luau-analyze). Roblox API 가 없는 공용 모듈(src/shared)만 검사한다.
	luau-analyze 는 Roblox 식 require(script.Parent.X)를 모르므로, build/typecheck 에 복사하면서
	문자열 require("./X")로 바꿔 모듈 사이의 타입까지 따라가게 한다.
	서버·클라이언트 코드는 Roblox 타입 정의가 필요해서 Studio(또는 luau-lsp)에서 검사한다(README 참고).
	사용: lune run scripts/typecheck.luau
]]

local fs = require("@lune/fs")
local process = require("@lune/process")

local SOURCE = "src/shared"
local TARGET = "build/typecheck"

-- ".Parent.Parent.Game.Config" → 부모 개수 2, 나머지 { "Game", "Config" }
local function splitChain(chain: string): (number, { string })
	local parents, rest = 0, {}
	for part in chain:gmatch("[%w_]+") do
		if part == "Parent" and #rest == 0 then
			parents += 1
		else
			table.insert(rest, part)
		end
	end
	return parents, rest
end

local function toPath(parents: number, rest: { string }): string?
	if parents < 1 then
		return nil
	end
	local prefix = if parents == 1 then "./" else string.rep("../", parents - 1)
	return prefix .. table.concat(rest, "/")
end

local function rewrite(text: string): string
	local aliases: { [string]: { parents: number, rest: { string } } } = {}
	for name, chain in text:gmatch("local%s+([%w_]+)%s*=%s*script([%.%w_]*)%s*\n") do
		local parents, rest = splitChain(chain)
		aliases[name] = { parents = parents, rest = rest }
	end
	text = text:gsub("require%(script([%.%w_]+)%)", function(chain)
		local parents, rest = splitChain(chain)
		local path = toPath(parents, rest)
		return if path then ('require("%s")'):format(path) else nil
	end)
	text = text:gsub("require%(([%w_]+)([%.%w_]+)%)", function(alias, chain)
		local base = aliases[alias]
		if base == nil then
			return nil
		end
		local rest = table.clone(base.rest)
		for part in chain:gmatch("[%w_]+") do
			table.insert(rest, part)
		end
		local path = toPath(base.parents, rest)
		return if path then ('require("%s")'):format(path) else nil
	end)
	-- require 에만 쓰던 별칭 줄은 지운다(script 전역이 없으므로)
	text = text:gsub("local%s+([%w_]+)%s*=%s*script[%.%w_]*%s*\n", "\n")
	return text
end

local files = {}
local function copy(dir: string, out: string)
	if not fs.isDir(out) then
		fs.writeDir(out)
	end
	for _, entry in fs.readDir(dir) do
		local path = dir .. "/" .. entry
		local target = out .. "/" .. entry
		if fs.isDir(path) then
			copy(path, target)
		elseif entry:match("%.luau$") then
			fs.writeFile(target, rewrite(fs.readFile(path)))
			table.insert(files, target)
		end
	end
end

if fs.isDir(TARGET) then
	fs.removeDir(TARGET)
end
fs.writeDir(TARGET)
copy(SOURCE, TARGET)
table.sort(files)

local run = process.exec or (process :: any).spawn
local result = run("luau-analyze", { "--mode=strict", "--formatter=plain", table.unpack(files) })
local output = (result.stdout or "") .. (result.stderr or "")
if output ~= "" then
	print(output)
end
print(("typechecked %d shared modules (strict)"):format(#files))
-- luau-analyze 는 일부 타입 오류를 경고(W0)로만 내고 0 으로 끝나므로 출력도 본다
local failed = not result.ok or output:find("TypeError") ~= nil or output:find("SyntaxError") ~= nil
process.exit(if failed then 1 else 0)
