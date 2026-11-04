--!strict
--[[
	보스 보상 장부(협동 보상 중복 방지). 서버만 쓴다.
	  - 보상은 보스전 하나(fightId)에 사람(userId)마다 딱 한 번. 같은 사람이 목록에 두 번 들어 있거나
	    "dead" 처리가 두 번 불려도 두 번 받지 않는다.
	  - 주인(host)은 이기면 늘 받는다. 도우미는 실제로 싸웠어야 받는다:
	      보스 최대 체력의 HELPER_MIN_DAMAGE_RATIO 이상을 깎았어야 함(서 있기만 한 도우미 파밍 방지)
	  - 도우미 보상은 HELPER_REWARD_SCALE 배.
	  - 장부는 최근 MAX_FIGHTS 개 보스전만 기억한다(서버 메모리 상한).
]]

local Tuning = require(script.Parent.Config.Tuning)

export type Member = {
	userId: number,
	isHost: boolean,
	damage: number, -- 이번 보스전에서 보스에게 준 피해
}

export type Payout = {
	userId: number,
	amount: number,
	isHost: boolean,
}

export type Ledger = {
	claimed: { [string]: { [number]: boolean } },
	order: { string },
}

local Rewards = {}

Rewards.MAX_FIGHTS = 64

function Rewards.newLedger(): Ledger
	return { claimed = {}, order = {} }
end

function Rewards.hasClaimed(ledger: Ledger, fightId: string, userId: number): boolean
	local fight = ledger.claimed[fightId]
	return fight ~= nil and fight[userId] == true
end

-- 도우미가 보상을 받을 만큼 싸웠는지
function Rewards.participated(member: Member, bossMaxHp: number): boolean
	if member.isHost then
		return true
	end
	return member.damage >= bossMaxHp * Tuning.HELPER_MIN_DAMAGE_RATIO
end

--[[
	보스 처치 보상을 나눈다. 한 번 나눈 사람은 장부에 남아 다시 나오지 않는다.
	반환: 지급할 목록, 빠진 사람 목록({ userId, reason = "duplicate" | "idle" })
]]
function Rewards.bossPayouts(
	ledger: Ledger,
	fightId: string,
	members: { Member },
	baseAmount: number,
	bossMaxHp: number
): ({ Payout }, { { userId: number, reason: string } })
	local fight = ledger.claimed[fightId]
	if fight == nil then
		fight = {}
		ledger.claimed[fightId] = fight
		table.insert(ledger.order, fightId)
		while #ledger.order > Rewards.MAX_FIGHTS do
			local oldest = table.remove(ledger.order, 1) :: string
			ledger.claimed[oldest] = nil
		end
	end
	local claimed = fight :: { [number]: boolean }
	local coop = #members > 1
	local payouts: { Payout } = {}
	local skipped: { { userId: number, reason: string } } = {}
	for _, member in members do
		if claimed[member.userId] then
			table.insert(skipped, { userId = member.userId, reason = "duplicate" })
		elseif not Rewards.participated(member, bossMaxHp) then
			table.insert(skipped, { userId = member.userId, reason = "idle" })
		else
			claimed[member.userId] = true
			local scale = if coop and not member.isHost then Tuning.HELPER_REWARD_SCALE else 1
			table.insert(payouts, {
				userId = member.userId,
				amount = math.floor(baseAmount * scale),
				isHost = member.isHost,
			})
		end
	end
	return payouts, skipped
end

return Rewards
