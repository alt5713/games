--!strict
-- 원격 인자 스키마 검증. 클라이언트가 보낸 값은 전부 신뢰하지 않는다.
-- 스펙 문자열: "int", "int:min:max", "number"(유한수), "string:maxLen", "string?:maxLen"(생략 가능),
--             "bool", "scalar"(bool/유한수/짧은 문자열)

local Validate = {}

local function finite(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

function Validate.check(specStr: string, v: any): boolean
	local parts = string.split(specStr, ":")
	local kind = parts[1]
	if string.sub(kind, -1) == "?" then
		if v == nil then
			return true
		end
		kind = string.sub(kind, 1, -2)
	end
	if kind == "int" then
		if not finite(v) or v ~= math.floor(v) then
			return false
		end
		local min, max = tonumber(parts[2]), tonumber(parts[3])
		return (min == nil or v >= min) and (max == nil or v <= max) and math.abs(v) < 2 ^ 31
	elseif kind == "number" then
		return finite(v) and math.abs(v) < 1e6
	elseif kind == "string" then
		local maxLen = tonumber(parts[2]) or 64
		return type(v) == "string" and #v <= maxLen and utf8.len(v) ~= nil
	elseif kind == "bool" then
		return type(v) == "boolean"
	elseif kind == "scalar" then
		return type(v) == "boolean" or (finite(v) and math.abs(v) < 1e6) or (type(v) == "string" and #v <= 16)
	end
	return false
end

-- 인자 수까지 정확히 맞아야 통과 (여분 인자 거부)
function Validate.args(schema: { string }, ...: any): boolean
	local n = select("#", ...)
	if n > #schema then
		return false
	end
	local args = { ... }
	for i, spec in schema do
		if not Validate.check(spec, args[i]) then
			return false
		end
	end
	return true
end

-- 클라이언트 → 서버 원격별 스키마
Validate.SCHEMAS = {
	JoinQueue = { "string:40" },
	LeaveQueue = {},
	PlaceUnit = { "int:1:10", "number", "number", "int?:0:65535" }, -- 마지막: 요청 번호(결과 응답 매칭)
	BeatTap = { "int:0:10000000" },
	EquipCosmetic = { "string:24" },
	LoadoutPreset = { "string:8", "int:1:3" },
	UseConfetti = {},
	InviteFriends = {},
	UpgradeUnit = { "int:1" },
	SellUnit = { "int:1" },
	SetTargeting = { "int:1", "string:16" },
	StartWave = {},
	ToggleSpeed = {},
	UseRevive = {},
	Summon = { "string:20", "int:1:10" },
	EquipUnit = { "string:16", "int:1:10" },
	EvolveUnit = { "string:16" },
	ClaimQuest = { "string:32" },
	ClaimDaily = {},
	PromptPurchase = { "string:10", "string?:32" },
	SetSetting = { "string:16", "scalar" },
	GetProfile = {},
	GetRates = { "string:20" },
} :: { [string]: { string } }

return Validate
