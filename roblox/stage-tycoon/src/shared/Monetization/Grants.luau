--!strict
--[[
	개발자 상품 지급 로직 (순수 함수 — ReceiptProcessor 의 지급 함수가 프로필 사본에 적용한다).
	재화(팬)는 주지 않는다.
	  build_boost     : 건설 중인 무대를 즉시 완공. 건설 중이 아니면 "즉시 건설권"으로 보관했다가
	                    다음 무대 건설을 시작할 때 자동으로 쓴다(구매가 헛되지 않도록).
	  cheer_fireworks : 내 무대 위 불꽃놀이 연출 1회(외형 전용). 지급 기록만 남기고 연출은 커밋 후 실행.
]]

local BuildRules = require(script.Parent.Parent.Tycoon.BuildRules)

local Grants = {}

export type BoostResult = "finished" | "stored"

function Grants.buildBoost(profile: any, now: number): (BoostResult, string?)
	-- 이미 완공 시각이 지난 건설에는 쓰지 않는다(틱이 아직 반영하지 않았을 수 있음) → 건설권으로 보관
	BuildRules.updateConstruction(profile, now)
	local finished = BuildRules.finishNow(profile)
	if finished then
		return "finished", finished
	end
	profile.boostTokens = (profile.boostTokens or 0) + 1
	return "stored", nil
end

-- 무대 건설을 막 시작했을 때 보관된 즉시 건설권을 쓴다. 반환: 완공된 건물 id
function Grants.applyStoredBoost(profile: any): string?
	if (profile.boostTokens or 0) <= 0 or profile.construction == nil then
		return nil
	end
	profile.boostTokens -= 1
	return BuildRules.finishNow(profile)
end

function Grants.fireworks(profile: any): boolean
	profile.stats.fireworks = (profile.stats.fireworks or 0) + 1
	return true
end

return Grants
