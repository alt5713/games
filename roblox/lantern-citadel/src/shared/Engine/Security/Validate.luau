--!strict
--[[
	원격 인자 검증기. 각 검증기는 (값) → (통과 여부, 정리된 값) 을 돌려준다.
	클라이언트가 보낸 값은 타입·길이·허용 목록을 모두 확인한 뒤에만 서버 로직에 넘긴다.
]]

export type Validator = (any) -> (boolean, any)

local Validate = {}

Validate.MAX_STRING = 64

function Validate.string(maxLength: number?): Validator
	local limit = maxLength or Validate.MAX_STRING
	return function(value)
		if type(value) ~= "string" or #value == 0 or #value > limit then
			return false, nil
		end
		return true, value
	end
end

-- set: { [string] = any } 의 키 중 하나여야 한다.
function Validate.oneOf(set: { [string]: any }): Validator
	return function(value)
		if type(value) ~= "string" or #value > Validate.MAX_STRING or set[value] == nil then
			return false, nil
		end
		return true, value
	end
end

function Validate.boolean(): Validator
	return function(value)
		if type(value) ~= "boolean" then
			return false, nil
		end
		return true, value
	end
end

function Validate.number(min: number, max: number, integer: boolean?): Validator
	return function(value)
		if type(value) ~= "number" or value ~= value or value < min or value > max then
			return false, nil
		end
		if integer and value % 1 ~= 0 then
			return false, nil
		end
		return true, value
	end
end

-- 1..n 연속 배열만 허용 (구멍·문자열 키·초과 길이 거부)
function Validate.array(item: Validator, maxLength: number): Validator
	return function(value)
		if type(value) ~= "table" then
			return false, nil
		end
		local count = 0
		for key in value do
			if type(key) ~= "number" then
				return false, nil
			end
			count += 1
			if count > maxLength then
				return false, nil
			end
		end
		if count ~= #value then
			return false, nil
		end
		local clean = {}
		for index = 1, count do
			local ok, cleaned = item(value[index])
			if not ok then
				return false, nil
			end
			clean[index] = cleaned
		end
		return true, clean
	end
end

--[[
	schema 는 위치 인자별 검증기 배열. 인자 개수가 schema 보다 많으면 거부한다.
	반환: 통과 여부, 정리된 인자 배열
]]
function Validate.args(schema: { Validator }, ...: any): (boolean, { any }?)
	local count = select("#", ...)
	if count > #schema then
		return false, nil
	end
	local clean = {}
	for index, validator in schema do
		local ok, value = validator((select(index, ...)))
		if not ok then
			return false, nil
		end
		clean[index] = value
	end
	return true, clean
end

return Validate
