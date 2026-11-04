--!strict
--[[
	분석 퍼널 계산(순수 함수). 실제 기록은 서버 Engine/MetricsLogger 가 AnalyticsService 로 보낸다.
	  - markOnce: 플래그 표에 처음 기록될 때만 true(프로필에 저장 → 재접속해도 한 번만)
	  - crossed: 세션 시간이 before → after 로 늘 때 새로 넘은 이정표(예: 1·3·5·10·15·30분)
	  - onboardingPending: 튜토리얼 진행에 맞춰 아직 안 보낸 온보딩 단계(순서대로)
	Roblox Creator Rewards 의 "일일 참여"는 활성 지출자가 그날 처음 연 게임에서 노는 시간 기준이라
	세션 길이·재방문 지표를 따로 남겨 둔다.
]]

local Funnel = {}

Funnel.SESSION_MARKS = table.freeze({ 60, 180, 300, 600, 900, 1800 })

function Funnel.markOnce(flags: { [string]: boolean }, key: string): boolean
	if flags[key] then
		return false
	end
	flags[key] = true
	return true
end

-- 반환: 새로 넘은 이정표의 { index, seconds } 목록
function Funnel.crossed(
	before: number,
	after: number,
	marks: { number }?
): { { index: number, seconds: number } }
	local result = {}
	local list: { number } = marks or Funnel.SESSION_MARKS
	for index, mark in list do
		if before < mark and after >= mark then
			table.insert(result, { index = index, seconds = mark })
		end
	end
	return result
end

function Funnel.markName(seconds: number): string
	if seconds % 60 == 0 then
		return ("%dm"):format(seconds // 60)
	end
	return ("%ds"):format(seconds)
end

--[[
	온보딩 퍼널 단계: 1 = 입장(프로필 로드), 2.. = 튜토리얼 단계 i 완료(steps[i].id).
	reachedStep: 지금 튜토리얼 step 번호(완료한 단계 수 + 1). done 이면 #steps + 1 로 본다.
	logged: 이미 보낸 단계 이름 표. 반환: 보낼 { step, name } 목록(순서대로), 보낸 것으로 표시한다.
]]
function Funnel.onboardingPending(
	stepIds: { string },
	reachedStep: number,
	skipped: boolean,
	logged: { [string]: boolean }
): { { step: number, name: string } }
	local result = {}
	if Funnel.markOnce(logged, "joined") then
		table.insert(result, { step = 1, name = "joined" })
	end
	-- 건너뛴 아이는 실제로 마친 단계까지만 보낸다(퍼널이 부풀지 않게)
	local completed = math.clamp(reachedStep - 1, 0, #stepIds)
	for i = 1, completed do
		local name = stepIds[i]
		if Funnel.markOnce(logged, name) then
			table.insert(result, { step = i + 1, name = name })
		end
	end
	if skipped then
		logged.skipped = true
	end
	return result
end

return Funnel
