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

return Migrations
