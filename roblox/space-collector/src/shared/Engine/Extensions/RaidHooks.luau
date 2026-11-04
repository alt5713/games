--!strict
--[[
	[C 확장 포인트 — 인터페이스만, 기능 없음] 동의 구역 약탈 훅.

	현재 엔진은 PvE 전용이다. 이 모듈은 나중에 C 의 "붉은 항로"(PvP 동의 구역)를 붙일 자리만
	정의하며, 기본 정책(DISABLED)은 모든 약탈 요청을 거부한다. 약탈 기능 자체는 구현하지 않았다.

	C 에서 붙일 때 지킬 규칙(컨셉 문서 5-2절, 수치는 예시 데이터):
	  - 동의 버튼을 누르고 들어온 구역에서만, 두 플레이어 모두 동의 상태일 때만
	  - 잃을 수 있는 것은 그 항해 화물의 최대 30% 까지. 배·장비·크레딧은 절대 잃지 않음
	  - 같은 상대 재침입 10분 금지, 레벨 차 ±5 안에서만
	  - 결제로 보호막·입장권을 팔지 않음
	정책을 바꾸려면 setPolicy 를 서버 코드에서 명시적으로 불러야 하며, 정책 구현체는
	maxLossRatio 를 0.3 이하로 지켜야 한다(assertPolicy).
]]

export type RaidRequest = {
	attackerId: number,
	defenderId: number,
	zoneId: string,
	attackerConsented: boolean,
	defenderConsented: boolean,
	levelGap: number,
	secondsSinceLastRaidOnPair: number?,
}

export type Policy = {
	name: string,
	maxLossRatio: number,
	canRaid: (request: RaidRequest) -> (boolean, string),
}

local RaidHooks = {}

RaidHooks.MAX_LOSS_RATIO_CAP = 0.3

RaidHooks.DISABLED = table.freeze({
	name = "disabled",
	maxLossRatio = 0,
	canRaid = function(_request: RaidRequest): (boolean, string)
		return false, "pve_only"
	end,
}) :: Policy

local policy: Policy = RaidHooks.DISABLED

function RaidHooks.assertPolicy(candidate: any)
	assert(type(candidate) == "table", "policy must be a table")
	assert(type(candidate.name) == "string", "policy.name")
	assert(type(candidate.canRaid) == "function", "policy.canRaid")
	assert(
		type(candidate.maxLossRatio) == "number"
			and candidate.maxLossRatio >= 0
			and candidate.maxLossRatio <= RaidHooks.MAX_LOSS_RATIO_CAP,
		"policy.maxLossRatio must be within 0..0.3"
	)
end

function RaidHooks.setPolicy(candidate: Policy)
	RaidHooks.assertPolicy(candidate)
	policy = candidate
end

function RaidHooks.getPolicy(): Policy
	return policy
end

function RaidHooks.canRaid(request: RaidRequest): (boolean, string)
	-- 동의 없는 약탈은 어떤 정책에서도 막는다.
	if not (request.attackerConsented and request.defenderConsented) then
		return false, "no_consent"
	end
	return policy.canRaid(request)
end

-- 테스트 전용
function RaidHooks._reset()
	policy = RaidHooks.DISABLED
end

return RaidHooks
