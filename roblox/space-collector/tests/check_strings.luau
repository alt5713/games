--!nonstrict
--[[
	문자열 키 검사: 코드(src/**)에 글자로 쓴 문자열 키가 한국어(ko)·영어(en) 표에 모두 있는지 본다.
	(Strings.get 은 키가 없으면 키를 그대로 보여 주므로, 오타가 나면 화면에 "ui.sel" 같은 글자가 뜬다)
	  - 대상: "ui.", "msg.", "err.", "btn.", "tut.", "onb.", "quest.", "shop.", "pass.", "product.",
	          "trail.", "item.", "ship.", "zone.", "upgrade.", "game.", "goal.", "ret.", "daily." 로 시작하는 문자열
	  - 이어 붙여 만드는 키("err." .. reason)는 접두사만 보이므로 빼고, 대신 스펙(Text.spec 등)이 검사한다
	사용: lune run tests/check_strings.luau
]]

local fs = require("@lune/fs")
local luau = require("@lune/luau")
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
	"item",
	"ship",
	"zone",
	"upgrade",
	"game",
	"goal",
	"ret",
	"daily",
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

local function scan(path: string)
	local source = fs.readFile(path)
	files += 1
	for literal in source:gmatch('"([%w_]+%.[%w_%.]+)"') do
		local prefix = literal:match("^([%w_]+)%.")
		-- 끝이 "." 인 접두사 조각("err.")과 파일 이름 같은 것은 건너뛴다
		if prefix and prefixSet[prefix] and literal:sub(-1) ~= "." and not literal:match("%.luau$") then
			used[literal] = true
			if ko[literal] == nil or en[literal] == nil then
				table.insert(
					missing,
					("%s  (%s%s) in %s"):format(
						literal,
						if ko[literal] == nil then "ko " else "",
						if en[literal] == nil then "en" else "",
						path
					)
				)
			end
		end
	end
end

local function walk(dir: string)
	for _, entry in fs.readDir(dir) do
		local path = dir .. "/" .. entry
		if fs.isDir(path) then
			walk(path)
		elseif entry:match("%.luau$") and entry ~= "Strings.luau" then
			scan(path)
		end
	end
end

walk("src")

local count = 0
for _ in used do
	count += 1
end
for _, line in missing do
	print("MISSING KEY " .. line)
end
print(("strings check: %d files, %d keys used in code, %d missing"):format(files, count, #missing))
process.exit(if #missing > 0 then 1 else 0)
