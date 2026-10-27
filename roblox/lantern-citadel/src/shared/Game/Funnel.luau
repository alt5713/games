--!strict
--[[
	AnalyticsService 온보딩 퍼널 단계(폴리싱 Phase 5). 서버만 쓴다.
	Roblox 온보딩 퍼널은 사람마다 단계를 한 번씩, 순서대로 기록해야 의미가 있다. 그래서:
	  - 도달한 단계를 프로필에 남기고(funnel[stepNumber] = true) 다시 기록하지 않는다(재접속해도 한 번).
	  - 앞 단계를 아직 안 했는데 뒤 단계에 먼저 도달하면(예: 튜토리얼 전에 적을 쓰러뜨림) 기억만 해 두고,
	    앞 단계가 채워질 때 순서대로 한꺼번에 내보낸다.
	이 모듈은 "무엇을 어떤 순서로 기록할지"만 정한다. 실제 호출은 서버 Engine/Analytics(pcall·주입식).
]]

export type Step = { index: number, key: string, name: string }

export type State = {
	reached: { [string]: boolean }, -- 단계 번호(문자열) → 도달
	logged: { [string]: boolean }, -- 단계 번호(문자열) → 기록함
}

local Funnel = {}

Funnel.ONBOARDING = {
	{ index = 1, key = "joined", name = "Joined" },
	{ index = 2, key = "first_lantern", name = "FirstLanternLit" },
	{ index = 3, key = "tutorial_moves", name = "TutorialAttackAndRoll" },
	{ index = 4, key = "tutorial_done", name = "TutorialDone" },
	{ index = 5, key = "cloister_lantern", name = "CloisterLanternLit" },
	{ index = 6, key = "midboss_clear", name = "MidbossCleared" },
	{ index = 7, key = "ante_lantern", name = "AnteLanternLit" },
	{ index = 8, key = "boss_attempt", name = "FirstBossAttempt" },
	{ index = 9, key = "boss_clear", name = "FirstBossClear" },
} :: { Step }

local byKey: { [string]: Step } = {}
for _, step in Funnel.ONBOARDING do
	byKey[step.key] = step
end
Funnel.byKey = byKey

function Funnel.new(): State
	return { reached = {}, logged = {} }
end

--[[
	단계에 도달했다고 표시하고, 지금 순서대로 보낼 수 있는 단계 목록을 돌려준다(아직 "보냄" 표시는 안 함).
	보내기에 성공한 단계만 markLogged 로 표시한다 — 실패·한도 초과로 못 보낸 단계는 다음 기회에 다시 나온다.
]]
function Funnel.pending(state: State, key: string): { Step }
	local step = byKey[key]
	local out: { Step } = {}
	if step ~= nil then
		state.reached[tostring(step.index)] = true
	end
	for _, s in Funnel.ONBOARDING do
		local id = tostring(s.index)
		if state.logged[id] then
			continue
		end
		if not state.reached[id] then
			break
		end
		table.insert(out, s)
	end
	return out
end

function Funnel.markLogged(state: State, step: Step)
	state.logged[tostring(step.index)] = true
end

-- 도달 + 전부 보냈다고 표시(보내기가 늘 성공하는 곳·테스트용)
function Funnel.reach(state: State, key: string): { Step }
	local step = byKey[key]
	local out: { Step } = {}
	if step == nil then
		return out
	end
	state.reached[tostring(step.index)] = true
	for _, s in Funnel.ONBOARDING do
		local id = tostring(s.index)
		if state.logged[id] then
			continue
		end
		if not state.reached[id] then
			break
		end
		state.logged[id] = true
		table.insert(out, s)
	end
	return out
end

-- 지금까지 기록한 마지막 단계 번호(0 = 없음)
function Funnel.progress(state: State): number
	local last = 0
	for _, s in Funnel.ONBOARDING do
		if state.logged[tostring(s.index)] then
			last = s.index
		else
			break
		end
	end
	return last
end

return Funnel
