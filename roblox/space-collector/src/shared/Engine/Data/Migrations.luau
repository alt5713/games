--!strict
--[[
	프로필 버전 이전. steps[v] 는 v → v+1 로 바꾸는 함수다.
	이전 후에는 템플릿의 빠진 키를 채운다. 저장된 버전이 코드보다 새로우면(롤백된 서버)
	데이터를 건드리지 않고 오류를 내서 덮어쓰기를 막는다.
]]

local Table = require(script.Parent.Parent.Util.Table)

export type Step = (data: { [string]: any }) -> ()

local Migrations = {}

function Migrations.run(
	data: { [string]: any },
	steps: { [number]: Step },
	latest: number,
	template: { [string]: any }
)
	local version = tonumber(data.version) or 0
	if version > latest then
		error(("profile version %d is newer than server %d"):format(version, latest))
	end
	while version < latest do
		local step = steps[version]
		if step then
			step(data)
		end
		version += 1
		data.version = version
	end
	Table.fillDefaults(data, template)
	return data
end

--[[
	템플릿과 타입이 다른 값(손상·옛 버그로 테이블 자리에 문자열 등)과 NaN·무한대 숫자를 템플릿 값으로 되돌린다.
	이게 없으면 손상된 필드 하나 때문에 로드가 매번 실패해 계정을 영영 못 쓰게 된다.
	템플릿에 없는 키(맵의 항목 등)는 건드리지 않는다. 반환: 고친 경로 목록(로그용)
]]
function Migrations.repair(data: { [string]: any }, template: { [string]: any }, prefix: string?): { string }
	local fixed = {}
	local base = if prefix then prefix .. "." else ""
	for key, value in template do
		local current = data[key]
		if current ~= nil then
			local badNumber = type(current) == "number"
				and (current ~= current or current == math.huge or current == -math.huge)
			if type(current) ~= type(value) or badNumber then
				data[key] = Table.deepCopy(value)
				table.insert(fixed, base .. tostring(key))
			elseif type(current) == "table" then
				for _, path in Migrations.repair(current, value, base .. tostring(key)) do
					table.insert(fixed, path)
				end
			end
		end
	end
	return fixed
end

return Migrations
