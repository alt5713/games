--!strict
--[[
	항해 배지(작은 목표) 규칙(순수). 목표 표는 Config/Progression.MILESTONES.
	  - 진행은 이미 있는 기록으로 저절로 찬다(따로 저장하는 진행 값 없음 → 손상·중복 지급 위험이 작다).
	  - 받은 배지는 profile.milestones.done[id] = true 로만 기록한다.
	  - 한 번에 너무 많이 몰리지 않게 종류마다 가장 낮은 것 하나씩만 준다(다음 호출에서 이어서).
	Actions.claimMilestones(공유 Progress.after 가 부름)와 ProfileMigrations(v3 → v4, 기존 유저 조용히 표시)가 같이 쓴다.
]]

local Progression = require(script.Parent.Config.Progression)

local Milestones = {}

export type Progress = {
	stats: { [string]: number },
	totalEarned: number,
	discovery: { [string]: number },
	upgrades: { [string]: number },
}

local function count(map: { [string]: any }): number
	local n = 0
	for _ in map do
		n += 1
	end
	return n
end

function Milestones.progress(profile: Progress, kind: string): number
	if kind == "mine" then
		return profile.stats.mined or 0
	elseif kind == "collect" then
		return profile.stats.collected or 0
	elseif kind == "sell" then
		return profile.stats.sold or 0
	elseif kind == "earn" then
		return profile.totalEarned
	elseif kind == "discover" then
		return count(profile.discovery)
	elseif kind == "upgrades" then
		local total = 0
		for _, level in profile.upgrades do
			total += level
		end
		return total
	elseif kind == "contracts" then
		return profile.stats.contractsDone or 0
	elseif kind == "warps" then
		return profile.stats.warps or 0
	end
	return 0
end

-- 달성했고 아직 안 받은 배지(종류마다 가장 낮은 것 하나)
function Milestones.ready(profile: Progress, done: { [string]: boolean }): { Progression.Milestone }
	local result: { Progression.Milestone } = {}
	local seenKind: { [string]: boolean } = {}
	for _, m in Progression.MILESTONES do
		if not done[m.id] and not seenKind[m.kind] then
			seenKind[m.kind] = true
			if Milestones.progress(profile, m.kind) >= m.target then
				table.insert(result, m)
			end
		end
	end
	return result
end

-- 종류마다 다음 배지(아직 못 받은 것 중 가장 낮은 목표). 화면 "다음 목표"에 쓴다
export type NextBadge = { id: string, kind: string, target: number, progress: number, reward: number }

function Milestones.nextBadges(profile: Progress, done: { [string]: boolean }): { NextBadge }
	local result: { NextBadge } = {}
	local seenKind: { [string]: boolean } = {}
	for _, m in Progression.MILESTONES do
		if not done[m.id] and not seenKind[m.kind] then
			seenKind[m.kind] = true
			table.insert(result, {
				id = m.id,
				kind = m.kind :: string,
				target = m.target,
				progress = Milestones.progress(profile, m.kind),
				reward = m.reward,
			})
		end
	end
	return result
end

-- 이미 달성한 배지를 모두 "받음"으로(보상 없이). 버전 이전 때 기존 유저에게 한꺼번에 몰리지 않게
function Milestones.markAchieved(profile: Progress, done: { [string]: boolean }): number
	local marked = 0
	for _, m in Progression.MILESTONES do
		if not done[m.id] and Milestones.progress(profile, m.kind) >= m.target then
			done[m.id] = true
			marked += 1
		end
	end
	return marked
end

return table.freeze(Milestones)
