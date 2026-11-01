--!strict
--[[
	등불의 응원(품질 Phase 4) — 같은 구역에서 여러 번 잠든 아이를 조용히 돕는다. 무료이고 팔지 않는다.
	  - 같은 구역에서 CHEER.start 번 잠들면 1단계, 그 뒤로 한 번 더 잠들 때마다 한 단계(최대 maxLevel)
	  - 단계마다 물약 +flasksPerLevel, 최대 체력 +hpPerLevel(비율). 공격력·보상은 그대로(진행 이점 아님)
	  - 그 구역을 넘어서면(새 등불을 켬·중간 보스/보스 처치) 응원은 끝나고 0단계로
	  - 결투(PvP)에는 쓰지 않는다(결투 전용 능력치) — 동의형 결투의 공정성 유지
	서버만 상태를 바꾼다(쓰러짐·진행 신호를 서버가 보고 판단). 접속마다 새로 시작한다(저장 안 함).
]]

local Curves = require(script.Parent.Config.Curves)
local Fighter = require(script.Parent.Parent.Combat.Fighter)

export type State = { zone: string?, sleeps: number }

local Cheer = {}

function Cheer.new(): State
	return { zone = nil, sleeps = 0 }
end

-- 지금 응원 단계(0 = 없음)
function Cheer.level(c: State): number
	local t = Curves.CHEER
	if c.sleeps < t.start then
		return 0
	end
	return math.min(t.maxLevel, c.sleeps - t.start + 1)
end

-- 잠듦을 알린다. 반환: 단계가 올랐는지
function Cheer.onSleep(c: State, zone: string): boolean
	local before = Cheer.level(c)
	if c.zone == zone then
		c.sleeps += 1
	else
		c.zone = zone
		c.sleeps = 1
	end
	return Cheer.level(c) > before
end

-- 앞으로 나아갔다(새 등불·중간 보스·보스) → 응원 끝
function Cheer.onProgress(c: State)
	c.zone = nil
	c.sleeps = 0
end

-- 기본 능력치에 응원을 더한 능력치(공격 관련 값은 없음)
function Cheer.stats(level: number, base: Fighter.Stats): Fighter.Stats
	local t = Curves.CHEER
	local l = math.clamp(math.floor(level), 0, t.maxLevel)
	return {
		maxHp = math.floor(base.maxHp * (1 + t.hpPerLevel * l) + 0.5),
		maxStamina = base.maxStamina,
		maxFlasks = base.maxFlasks + t.flasksPerLevel * l,
	}
end

return Cheer
