--!strict
--[[
	저장 데이터 버전 마이그레이션과 기본값 보정.
	새 필드는 reconcile 이 템플릿에서 채우므로, 의미가 바뀌는 변경만 steps 에 추가한다.
]]

local ProfileTemplate = require(script.Parent.ProfileTemplate)

local Migrations = {}

local Buildings = require(script.Parent.Parent.Config.Buildings)

-- 이 서버보다 새 버전으로 저장된 데이터(롤백 배포 등)를 만났을 때 내는 오류 접두어
Migrations.FUTURE_VERSION_ERROR = "future_version"

local function hasProgress(data: any): boolean
	if (tonumber(data.lifetimeFans) or 0) > 0 or (tonumber(data.rebirths) or 0) > 0 then
		return true
	end
	if type(data.owned) == "table" then
		for id in data.owned do
			if not table.find(Buildings.STARTER, id) then
				return true
			end
		end
	end
	return false
end

-- steps[n] 은 버전 n 데이터를 n+1 로 바꾼다.
Migrations.steps = {
	-- v1 → v2: 이미 진행한 유저에게 튜토리얼을 다시 보여 주지 않는다.
	[1] = function(data: any): any
		-- v1 프로필은 이미 한 번 이상 접속한 유저다. 분석에서 신규 유저로 세지 않도록 첫 접속 시각을 채운다.
		local lastSeen = tonumber(data.lastSeen) or 0
		data.firstJoinAt = if lastSeen > 0 then lastSeen else 1
		if hasProgress(data) then
			data.tutorial = { step = 3, done = true }
		end
		return data
	end,
} :: { [number]: (any) -> any }

local function reconcile(target: any, template: any)
	for key, value in template do
		if target[key] == nil then
			if type(value) == "table" then
				local copy = {}
				reconcile(copy, value)
				target[key] = copy
			else
				target[key] = value
			end
		elseif type(value) == "table" and type(target[key]) == "table" then
			reconcile(target[key], value)
		end
	end
end

Migrations.reconcile = reconcile

function Migrations.run(data: any): any
	if type(data) ~= "table" then
		return ProfileTemplate.new()
	end
	local version = tonumber(data.version) or 1
	if version > ProfileTemplate.VERSION then
		-- 낮은 버전 서버가 새 스키마를 덮어쓰지 않도록 로드를 거부한다(SessionStore 가 락을 풀고 실패 처리).
		error(
			("%s: data v%d > server v%d"):format(
				Migrations.FUTURE_VERSION_ERROR,
				version,
				ProfileTemplate.VERSION
			)
		)
	end
	while version < ProfileTemplate.VERSION do
		local step = Migrations.steps[version]
		if step then
			data = step(data)
		end
		version += 1
	end
	data.version = ProfileTemplate.VERSION
	reconcile(data, ProfileTemplate.new())
	-- 숫자 필드 방어 (NaN·음수 방지)
	for _, field in { "fans", "pending", "lifetimeFans", "rebirths", "boostTokens" } do
		local n = tonumber(data[field]) or 0
		if n ~= n or n < 0 or n == math.huge then
			n = 0
		end
		data[field] = n
	end
	return data
end

return Migrations
