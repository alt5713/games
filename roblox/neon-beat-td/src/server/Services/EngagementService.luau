--!strict
-- 참여·리텐션 (Roblox Creator Rewards: 일일 참여 + 신규 유저 유입 기반 보상 대비).
-- - 첫 세션 튜토리얼 3단계 (shared/Meta/Onboarding) + 온보딩 퍼널 분석
-- - 세션 지표: 세션 수, 다음 날 재방문, 세션 길이 → AnalyticsService 커스텀 이벤트
-- - 매치 퍼널: 시작 → 5웨이브 → 10웨이브 → 종료 → 승리
-- - 친구 초대: 외형만 지급 (shared/Meta/Referral). 초대한 유저가 다른 서버/오프라인이면 전용 DataStore 에 적립
-- - 외형 장착 원격 (EquipCosmetic)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cosmetics = require(ReplicatedStorage.Shared.Meta.Cosmetics)
local Onboarding = require(ReplicatedStorage.Shared.Meta.Onboarding)
local Quests = require(ReplicatedStorage.Shared.Meta.Quests)
local Referral = require(ReplicatedStorage.Shared.Meta.Referral)
local Retention = require(ReplicatedStorage.Shared.Meta.Retention)
local Analytics = require(script.Parent.Analytics)
local RemoteService = require(script.Parent.RemoteService)

local EngagementService = {}

EngagementService.REFERRAL_STORE = "NBT_Referrals_v1"

export type Deps = {
	data: any, -- DataService
	push: (Player) -> (),
	now: () -> number,
	analytics: Analytics.Analytics,
	referralStore: any?, -- DataStore (없으면 같은 서버 안에서만 처리)
}

local deps: Deps
local joinedAt: { [Player]: number } = {}
local returnInfo: { [Player]: Retention.ReturnInfo? } = {}

-- 이번 세션의 복귀 요약 (오래 쉬다 왔을 때만). MetaService 가 공개 프로필에 붙인다
function EngagementService.returnInfo(player: Player): Retention.ReturnInfo?
	return returnInfo[player]
end

local function notifyCosmetics(player: Player, ids: { string })
	for _, id in ids do
		local c = Cosmetics.byId[id]
		if c then
			RemoteService.fire(
				"Notify",
				player,
				"cosmetic.unlocked",
				{ name = c.name.ko, nameEn = c.name.en }
			)
		end
	end
end

-- 오프라인/다른 서버 초대자용 대기열에 적립 (중복 없이, 상한 MAX_TRACKED)
local function queuePending(referrerId: number, refereeIds: { number })
	local store = deps.referralStore
	if not store then
		return
	end
	for _ = 1, 3 do
		local ok = pcall(function()
			store:UpdateAsync("r_" .. referrerId, function(old: any): any
				local rec = if type(old) == "table" and type(old.pending) == "table"
					then old
					else { pending = {} }
				for _, refereeId in refereeIds do
					if not table.find(rec.pending, refereeId) and #rec.pending < Referral.MAX_TRACKED then
						table.insert(rec.pending, refereeId)
					end
				end
				return rec
			end)
		end)
		if ok then
			return
		end
	end
	warn("[Engagement] referral credit failed", referrerId)
end

-- 초대한 유저에게 적립 (같은 서버면 바로, 아니면 DataStore 대기열)
local function creditReferrer(referrerId: number, refereeId: number)
	local referrer = Players:GetPlayerByUserId(referrerId)
	if referrer and deps.data:get(referrerId) then
		local got = {}
		deps.data:update(referrerId, function(data)
			got = Referral.credit(data, refereeId)
			return true
		end)
		notifyCosmetics(referrer, got)
		deps.push(referrer)
		return
	end
	queuePending(referrerId, { refereeId })
end

-- 접속 시 대기 중인 초대 적립 수령
local function claimPendingReferrals(player: Player)
	local store = deps.referralStore
	if not store then
		return
	end
	local pending: { number } = {}
	local ok = pcall(function()
		store:UpdateAsync("r_" .. player.UserId, function(old: any): any
			pending = if type(old) == "table" and type(old.pending) == "table" then old.pending else {}
			if #pending == 0 then
				return nil
			end
			return { pending = {} }
		end)
	end)
	if not ok or #pending == 0 then
		return
	end
	local got = {}
	local applied = deps.data:update(player.UserId, function(data)
		for _, refereeId in pending do
			for _, id in Referral.credit(data, refereeId) do
				table.insert(got, id)
			end
		end
		return true
	end)
	if not applied then
		-- 수령 도중 퇴장 등으로 프로필이 없으면 다시 대기열에 넣는다 (적립 유실 방지)
		queuePending(player.UserId, pending)
		return
	end
	notifyCosmetics(player, got)
end

-- 프로필 로드 직후 (MetaService.onLoaded 에서 호출)
function EngagementService.onLoaded(player: Player, data: any)
	local now = deps.now()
	joinedAt[player] = now
	local today = Quests.dayNumber(now)
	local s = data.sessions
	local firstSession = s.count == 0
	-- 복귀 안내: 지난번에 나간 시각과 비교 (출석·퀘스트 상태는 아직 갱신 전)
	local info = Retention.returnSummary(data, s.lastSeenAt, now)
	returnInfo[player] = info
	if info then
		deps.analytics:custom(player, "ReturnAfterHours", info.hours)
	end
	s.lastSeenAt = now
	if s.lastDay == today - 1 then
		deps.analytics:custom(player, "ReturnNextDay", s.count)
	end
	s.count += 1
	s.lastDay = today
	deps.data:markDirty(player.UserId)
	deps.analytics:custom(player, "SessionStart", s.count)

	-- 온보딩 퍼널: 첫 세션이면 1단계부터, 진행 중이던 유저는 위치만 맞춘다
	if firstSession then
		deps.analytics:onboarding(player, 1)
	else
		local reached = 1 + data.tutorial.step + (if data.stats.matches > 0 then 1 else 0)
		deps.analytics:setOnboardingProgress(player, math.min(reached, #Analytics.ONBOARDING))
	end

	-- 친구 초대로 들어온 신규 유저
	local okJoin, joinData = pcall(function(): any
		return player:GetJoinData()
	end)
	local referrerId = if okJoin and type(joinData) == "table" then joinData.ReferredByPlayerId else nil
	if Referral.canBeReferred(data, player.UserId, referrerId, now) then
		local got = Referral.markReferred(data, referrerId)
		notifyCosmetics(player, got)
		deps.analytics:custom(player, "JoinedFromInvite", 1)
		task.spawn(creditReferrer, referrerId, player.UserId)
	end
	task.spawn(claimPendingReferrals, player)
end

-- 퇴장 직전 (프로필 해제 전): 세션 길이 기록
function EngagementService.beforeRelease(player: Player)
	local started = joinedAt[player]
	joinedAt[player] = nil
	returnInfo[player] = nil
	deps.analytics:forget(player)
	if not started then
		return
	end
	local seconds = math.max(0, deps.now() - started)
	deps.data:update(player.UserId, function(data: any)
		data.sessions.totalSeconds += seconds
		data.sessions.lastSeenAt = deps.now()
		return true
	end)
	deps.analytics:custom(player, "SessionLengthSec", seconds)
end

local function tutorialEvent(player: Player, event: string, value: number?)
	local finished = false
	local step: number? = nil
	deps.data:update(player.UserId, function(data)
		step, finished = Onboarding.advance(data, event, value)
		return step ~= nil
	end)
	if step then
		-- 온보딩 퍼널: 튜토리얼 n단계 완료 = n+1 단계
		deps.analytics:onboarding(player, step + 1)
		RemoteService.fire("MatchEvent", player, { type = "tutorial", step = step, done = finished })
		if finished then
			RemoteService.fire("Notify", player, "tutorial.done", { n = Onboarding.FINISH_GEMS })
		end
		deps.push(player)
	end
end

-- 매치 이벤트 (Main 이 MatchService.onStat 에서 전달). match 는 MatchService 의 매치 테이블
function EngagementService.record(player: Player, stat: string, amount: number, match: any?)
	if stat == "place" then
		tutorialEvent(player, "place")
	elseif stat == "upgrade" then
		tutorialEvent(player, "upgrade")
	elseif stat == "waves" and match then
		tutorialEvent(player, "waveCleared", match.state.wavesCleared)
	elseif stat == "matchStart" and match then
		deps.analytics:matchStep(player, match.id, 1)
	elseif stat == "waveReached" and match then
		if amount >= 5 then
			deps.analytics:matchStep(player, match.id, 2)
		end
		if amount >= 10 then
			deps.analytics:matchStep(player, match.id, 3)
		end
	end
end

function EngagementService.matchFinished(player: Player, match: any, victory: boolean)
	deps.analytics:matchStep(player, match.id, 4)
	if victory then
		deps.analytics:matchStep(player, match.id, 5)
	end
	deps.analytics:onboarding(player, 5)
	deps.analytics:custom(player, "MatchLengthSec", math.floor(match.state.elapsed))
	deps.analytics:matchEnded(player, match.id)
end

function EngagementService.dailyClaimed(player: Player, result: any)
	deps.analytics:custom(player, "DailyRewardClaimed", result.streak)
	if result.cosmetic then
		notifyCosmetics(player, { result.cosmetic })
	end
end

function EngagementService.init(d: Deps)
	deps = d
	RemoteService.on("EquipCosmetic", function(player: Player, id: any)
		local ok = false
		deps.data:update(player.UserId, function(data)
			ok = Cosmetics.equip(data, id)
			return ok
		end)
		if ok then
			deps.push(player)
		end
	end)
	RemoteService.on("InviteFriends", function(player: Player)
		-- 초대 창은 클라이언트가 SocialService 로 연다. 서버는 퍼널 분석만 남긴다.
		deps.analytics:custom(player, "InvitePromptOpened", 1)
	end)
end

return EngagementService
