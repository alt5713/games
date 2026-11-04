--[[
	문자열 키 검사:  lune run scripts/check_strings.luau
	src 안에서 쓰는 문자열 키(t("…"), Strings.get/format("…"), notify(…, "…"), nameKey/descKey/textKey = "…")가
	ko·en 두 언어 모두에 있는지 확인한다. 동적 키("err." .. reason 등)는 Strings.spec 이 따로 확인한다.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")

local function readStrings(): { [string]: { [string]: boolean } }
	local source = fs.readFile("src/shared/Locale/Strings.luau")
	local tables = { ko = {}, en = {} }
	local current = nil
	for line in source:gmatch("[^\n]+") do
		local lang = line:match("^\t(%a%a) = {")
		if lang then
			current = tables[lang]
		end
		local key = line:match('^\t\t%["([^"]+)"%]')
		if key and current then
			current[key] = true
		end
	end
	return tables
end

local patterns = {
	'[^%w_]t%("([%w%._]+)"',
	'Strings%.get%("([%w%._]+)"',
	'Strings%.format%("([%w%._]+)"',
	'notify%([^,]+,%s*"([%w%._]+)"',
	'nameKey = "([%w%._]+)"',
	'descKey = "([%w%._]+)"',
	'textKey = "([%w%._]+)"',
	'addLabel%([^,]+,%s*"([%w%._]+)"',
	'if [^\n]- then "([%a]+%.[%w%._]+)" else "([%a]+%.[%w%._]+)"',
}

local function walk(dir: string, out: { string })
	for _, name in fs.readDir(dir) do
		local path = dir .. "/" .. name
		if fs.isDir(path) then
			walk(path, out)
		elseif name:match("%.luau$") then
			table.insert(out, path)
		end
	end
end

local tables = readStrings()
local files = {}
walk("src", files)
local missing = {}
local checked = 0
for _, path in files do
	local source = fs.readFile(path)
	for _, pattern in patterns do
		for a, b in source:gmatch(pattern) do
			for _, key in { a, b } do
				-- "err." .. reason 같은 동적 접두어는 건너뛴다(Strings.spec 이 확인)
				if key and key:find("%.") and not key:find("%.$") then
					checked += 1
					for lang, keys in tables do
						if not keys[key] then
							table.insert(missing, ("%s: '%s' missing in %s"):format(path, key, lang))
						end
					end
				end
			end
		end
	end
end

if #missing > 0 then
	print(table.concat(missing, "\n"))
	process.exit(1)
end
local count = 0
for _ in tables.ko do
	count += 1
end
print(("strings OK: %d key uses checked, %d keys per language"):format(checked, count))
