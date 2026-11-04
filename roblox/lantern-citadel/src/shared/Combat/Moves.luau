--!strict
--[[
	플레이어 공격 데이터(예시 데이터). 시간은 공격 시작 기준 초.
	  windup  : 이 시간 뒤부터 판정(active) 시작
	  active  : 판정이 살아 있는 시간
	  total   : 이 시간 뒤 다음 행동 가능(콤보 입력은 comboFrom 부터 받음)
	  range / arc : 앞쪽 부채꼴 판정(서버에서 거리·각도 검사)
]]

export type Move = {
	key: string,
	damage: number,
	poise: number,
	stamina: number,
	windup: number,
	active: number,
	total: number,
	comboFrom: number,
	range: number,
	arc: number, -- 전체 각도(도)
	next: string?, -- 콤보 다음 동작
}

local list: { Move } = {
	{
		key = "light1",
		damage = 12,
		poise = 6,
		stamina = 14,
		windup = 0.18,
		active = 0.14,
		total = 0.55,
		comboFrom = 0.32,
		range = 7.5,
		arc = 110,
		next = "light2",
	},
	{
		key = "light2",
		damage = 12,
		poise = 6,
		stamina = 14,
		windup = 0.16,
		active = 0.14,
		total = 0.55,
		comboFrom = 0.3,
		range = 7.5,
		arc = 110,
		next = "light3",
	},
	{
		key = "light3",
		damage = 17,
		poise = 10,
		stamina = 16,
		windup = 0.24,
		active = 0.16,
		total = 0.8,
		comboFrom = 0.8,
		range = 8,
		arc = 90,
		next = nil,
	},
	{
		key = "heavy",
		damage = 30,
		poise = 24,
		stamina = 28,
		windup = 0.55,
		active = 0.18,
		total = 1.15,
		comboFrom = 1.15,
		range = 8.5,
		arc = 80,
		next = nil,
	},
}

local byKey: { [string]: Move } = {}
for _, move in list do
	byKey[move.key] = table.freeze(move)
end

-- 최대 초당 피해(타임어택 기록 검증용): 치명타를 뺀, 콤보를 끝까지 이은 경우까지 포함한 최댓값
local function maxDps(): number
	local best = 0
	for _, start in list do
		local damage, time = 0, 0
		local move: Move? = start
		local guard = 0
		while move and guard < 8 do
			guard += 1
			damage += move.damage
			local nextMove = if move.next then byKey[move.next] else nil
			time += if nextMove then move.comboFrom else move.total
			move = nextMove
		end
		best = math.max(best, damage / time)
	end
	return best
end

return table.freeze({
	list = list,
	byKey = byKey,
	maxDps = maxDps,
})
