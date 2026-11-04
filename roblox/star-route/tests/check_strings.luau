--!nonstrict
--[[
	문자열 키·이펙트 이름 검사 (Quality Phase 3)
	1) 코드에 글자로 쓴 문자열 키가 한국어(ko)·영어(en) 표에 모두 있는지 본다.
	   (Strings.get 은 키가 없으면 키를 그대로 보여 주므로, 오타가 나면 화면에 "ui.sel" 같은 글자가 뜬다)
	   - 대상 파일: C 의 src/** + default.project.json 이 ../space-collector 에서 가져오는 공유 파일(엔진 서비스·UI)
	   - 대상 키: PREFIXES 로 시작하고 점 뒤에 글자가 더 있는 문자열("err." .. reason 처럼 이어 붙이는 키는
	     접두사만 보이므로 빠지고, 대신 스펙(Text.spec·Feel.spec 등)이 검사한다)
	2) 서버가 보내는 이펙트 이름(NetService.effect(player, "이름" …))이 모두 Config/Juice.SERVER_EVENTS 에 있는지 본다.
	사용: lune run tests/check_strings.luau
]]

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local serde = require("@lune/serde")
local process = require("@lune/process")

local Strings = luau.load(fs.readFile("src/shared/Game/Locale/Strings.luau"), { debugName = "Strings" })()

local PREFIXES = {
	"ui",
	"msg",
	"err",
	"btn",
	"tut",
	"onb",
	"quest",
	"shop",
	"pass",
	"product",
	"trail",
	"goal",
	"ret",
	"daily",
	"safety",
	"role",
	"rarity",
	"contract",
	"game",
}
local prefixSet = {}
for _, p in PREFIXES do
	prefixSet[p] = true
end

local ko = Strings.all("ko")
local en = Strings.all("en")
local missing = {}
local used = {}
local files = 0
local effectNames = {}

local function scan(path: string)
	local source = fs.readFile(path)
	files += 1
	for literal in source:gmatch('"([%w_%.]+)"') do
		local prefix, rest = literal:match("^(%a+)%.([%w_%.]+)$")
		if prefix and prefixSet[prefix] and rest ~= "" and not literal:match("%.$") then
			if not used[literal] then
				used[literal] = path
			end
		end
	end
	for name in source:gmatch('NetService%.effect%(%s*[%w_]+%s*,%s*"([%w_]+)"') do
		effectNames[name] = path
	end
end

local function walk(dir: string)
	if not fs.isDir(dir) then
		if fs.isFile(dir) and dir:match("%.luau$") then
			scan(dir)
		end
		return
	end
	for _, entry in fs.readDir(dir) do
		local path = dir .. "/" .. entry
		if fs.isDir(path) then
			walk(path)
		elseif entry:match("%.luau$") then
			scan(path)
		end
	end
end

walk("src")
-- default.project.json 이 공통 엔진 폴더에서 가져오는 파일·폴더
local project = serde.decode("json", fs.readFile("default.project.json"))
local function mounts(node)
	for key, value in node do
		if key == "$path" and type(value) == "string" and value:sub(1, 3) == "../" then
			walk(value)
		elseif type(value) == "table" then
			mounts(value)
		end
	end
end
mounts(project.tree)

local names = {}
for key in used do
	table.insert(names, key)
end
table.sort(names)
for _, key in names do
	if ko[key] == nil or en[key] == nil then
		table.insert(
			missing,
			("%s (%s%s) in %s"):format(
				key,
				if ko[key] == nil then "ko " else "",
				if en[key] == nil then "en" else "",
				used[key]
			)
		)
	end
end

-- 이펙트 이름
local Juice = luau.load(fs.readFile("src/shared/Game/Config/Juice.luau"), { debugName = "Juice" })()
local known = {}
for _, name in Juice.SERVER_EVENTS do
	known[name] = true
end
local badEffects = {}
local effectCount = 0
for name, path in effectNames do
	effectCount += 1
	if not known[name] then
		table.insert(badEffects, ("%s in %s"):format(name, path))
	end
end

if #missing > 0 or #badEffects > 0 then
	for _, line in missing do
		print("missing string key: " .. line)
	end
	for _, line in badEffects do
		print("effect not in Juice.SERVER_EVENTS: " .. line)
	end
	process.exit(1)
end
print(
	("strings check: %d files, %d keys, 0 missing · effects: %d names, all in Juice"):format(
		files,
		#names,
		effectCount
	)
)
