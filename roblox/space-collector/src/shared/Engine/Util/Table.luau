--!strict
--[[
	테이블 유틸. 프로필 사본 만들기, 기본값 채우기.
]]

local Table = {}

function Table.deepCopy<T>(value: T): T
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for k, v in value :: any do
		copy[Table.deepCopy(k)] = Table.deepCopy(v)
	end
	return (copy :: any) :: T
end

-- target 에 없는 키를 template 에서 복사한다(중첩 테이블도). 이미 있는 값은 건드리지 않는다.
function Table.fillDefaults(target: { [any]: any }, template: { [any]: any })
	for key, value in template do
		local current = target[key]
		if current == nil then
			target[key] = Table.deepCopy(value)
		elseif type(current) == "table" and type(value) == "table" then
			Table.fillDefaults(current, value)
		end
	end
end

function Table.count(t: { [any]: any }): number
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

-- 프로필 테이블의 정체성(다른 서비스가 참조 중)을 유지한 채 내용을 교체한다.
function Table.replaceContents(target: { [any]: any }, source: { [any]: any })
	for key in target do
		if source[key] == nil then
			target[key] = nil
		end
	end
	for key, value in source do
		target[key] = value
	end
end

return Table
