--!strict
--[[
	상태 요약 문자열(순수, Quality Phase 8). 메뉴 창은 서버 상태가 올 때마다 줄을 전부 새로 만들었다
	(채굴 중 조각 수거·플레이 시간·시세 정보 남은 초처럼 창 내용과 상관없는 값이 바뀌어도).
	그릴 내용에 영향이 없는 값만 바뀌었으면 다시 그리지 않도록 "그릴 내용 요약"을 만들어 비교한다.
	키를 정렬해 이어 붙이므로 같은 내용이면 항상 같은 문자열이다(Hardening.spec).
]]

local StateDigest = {}

-- 메뉴 창 그림에 쓰지 않거나 너무 자주 바뀌는 값(HUD 전용 등). 맨 위 키만 본다
StateDigest.VOLATILE = table.freeze({
	laser = true, -- 레이저 게이지(HUD)
	laserRate = true,
	laserOverheat = true,
	intelSeconds = true, -- 남은 초(HUD)
	raidProtection = true, -- HUD 목표 줄
	tradeVolume = true, -- HUD
	dailyPanel = true, -- HUD 오늘 패널
	nextGoal = true, -- HUD 목표 줄
	welcome = true, -- 복귀 안내 창(따로 그림)
	lastPricesAt = true,
	newPlayer = true,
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
			if not (depth == 0 and StateDigest.VOLATILE[k]) then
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
		-- 소수점 아래 흔들림은 정수로(창에는 정수만 보임)
		table.insert(out, tostring(math.floor(value)))
	else
		table.insert(out, tostring(value))
	end
end

--[[
	state: 서버 Snapshot. extra: 함께 바뀌면 다시 그려야 하는 값(창 이름·언어·순위표 등).
	플레이 시간은 분 단위로만 본다(창에는 "3 / 10분"으로 보임), 다음 날까지 남은 초는 뺀다.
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
