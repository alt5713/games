--!strict
--[[
	상태 요약 문자열(순수). 메뉴 창은 서버 상태가 올 때마다(흡입 중이면 초당 4번) 줄을 전부 새로 만들었다.
	그릴 내용에 영향이 없는 값(탱크 채움·판매 견적·부스트 초 등)만 바뀌었으면 다시 그리지 않도록
	"그릴 내용 요약"을 만들어 비교한다. 키를 정렬해 이어 붙이므로 같은 내용이면 항상 같은 문자열이다.
]]

local StateDigest = {}

-- 메뉴 창 그림에 쓰지 않거나 너무 자주 바뀌는 값(메뉴는 이것 때문에 다시 그리지 않는다)
StateDigest.VOLATILE = table.freeze({
	cargo = true,
	sellQuote = true,
	atSellPad = true,
	boostSeconds = true,
	secondsUntilReset = true,
	dailyPanel = true, -- HUD 전용
	nextGoal = true, -- HUD 전용
})

local function encode(value: any, depth: number, out: { string })
	if depth > 8 then
		table.insert(out, "…")
		return
	end
	local t = type(value)
	if t == "table" then
		local keys = {}
		for k in value do
			if
				not (depth == 0 and StateDigest.VOLATILE[k]) and not (depth == 1 and StateDigest.VOLATILE[k])
			then
				table.insert(keys, k)
			end
		end
		table.sort(keys, function(a, b)
			return tostring(a) < tostring(b)
		end)
		table.insert(out, "{")
		for _, k in keys do
			table.insert(out, tostring(k))
			table.insert(out, "=")
			encode(value[k], depth + 1, out)
			table.insert(out, ";")
		end
		table.insert(out, "}")
	elseif t == "number" then
		-- 소수점 아래 흔들림(플레이 시간 초 등)은 정수로
		table.insert(out, tostring(math.floor(value)))
	else
		table.insert(out, tostring(value))
	end
end

--[[
	state: 서버 Snapshot. extra: 함께 바뀌면 다시 그려야 하는 값(언어·순위표 등).
	플레이 시간은 분 단위로만 본다(창에는 "3 / 10분"으로 보임).
]]
function StateDigest.of(state: { [string]: any }, extra: any?): string
	local copy = table.clone(state)
	if type(copy.playtime) == "table" then
		local playtime = table.clone(copy.playtime)
		playtime.seconds = math.floor((playtime.seconds or 0) / 60)
		copy.playtime = playtime
	end
	if type(copy.daily) == "table" then
		local daily = table.clone(copy.daily)
		daily.secondsUntilReset = nil
		copy.daily = daily
	end
	local out = {}
	encode(copy, 0, out)
	if extra ~= nil then
		table.insert(out, "|")
		encode(extra, 1, out)
	end
	return table.concat(out)
end

return table.freeze(StateDigest)
