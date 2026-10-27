--!strict
--[[
	저장 데이터 버전 마이그레이션과 기본값 보정.
	새 필드는 reconcile 이 템플릿에서 채우므로, 의미가 바뀌는 변경만 steps 에 추가한다.
]]

local ProfileTemplate = require(script.Parent.ProfileTemplate)

local Migrations = {}

-- steps[n] 은 버전 n 데이터를 n+1 로 바꾼다.
Migrations.steps = {} :: { [number]: (any) -> any }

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
	for _, field in { "fans", "pending", "lifetimeFans", "rebirths" } do
		local n = tonumber(data[field]) or 0
		if n ~= n or n < 0 or n == math.huge then
			n = 0
		end
		data[field] = n
	end
	return data
end

return Migrations
