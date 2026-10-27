--!strict
-- AnalyticsService 래퍼. Creator Hub > Analytics 의 Onboarding/Funnel/Custom 이벤트로 남긴다.
-- - 모든 호출은 pcall (분석 실패가 게임을 멈추지 않게)
-- - 온보딩 단계는 플레이어별 1회만, 순서대로만 기록 (Roblox 온보딩 퍼널은 1부터 연속 단계)
-- - 개인정보: 이벤트에는 Player 객체와 숫자/짧은 식별자만 넣는다 (채팅·이름 등 자유 텍스트 없음)

local Analytics = {}
Analytics.__index = Analytics

-- 온보딩 퍼널 (신규 유저 첫 세션)
Analytics.ONBOARDING = {
	"Joined", -- 1
	"FirstUnitPlaced", -- 2
	"FirstUpgrade", -- 3
	"Cleared3Waves", -- 4 (튜토리얼 완료)
	"FirstMatchFinished", -- 5
}

-- 매치 퍼널 (매치마다 funnelSessionId = 매치 ID)
Analytics.MATCH_FUNNEL = "MatchProgress"
Analytics.MATCH_STEPS = { "MatchStarted", "Wave5", "Wave10", "MatchFinished", "Victory" }

type Fields = {
	service: any,
	onboarded: { [number]: number }, -- userId → 기록한 마지막 온보딩 단계
	funnelSteps: { [string]: number }, -- userId:sessionId → 마지막 퍼널 단계
}
export type Analytics = typeof(setmetatable({} :: Fields, Analytics))

function Analytics.new(service: any): Analytics
	local fields: Fields = {
		service = service,
		onboarded = {},
		funnelSteps = {},
	}
	return setmetatable(fields, Analytics)
end

function Analytics._call(self: Analytics, method: string, ...: any)
	local svc = self.service
	if not svc then
		return
	end
	local args = table.pack(...)
	local ok, err = pcall(function()
		svc[method](svc, table.unpack(args, 1, args.n))
	end)
	if not ok then
		warn("[Analytics]", method, err)
	end
end

-- 온보딩 단계 (1..#ONBOARDING). 이미 기록했거나 앞 단계를 건너뛰면 무시. 반환: 기록했는지
function Analytics.onboarding(self: Analytics, player: Player, step: number): boolean
	local uid = player.UserId
	local last = self.onboarded[uid] or 0
	if step ~= last + 1 or step > #Analytics.ONBOARDING then
		return false
	end
	self.onboarded[uid] = step
	self:_call("LogOnboardingStepEvent", player, step, Analytics.ONBOARDING[step])
	return true
end

-- 이미 일부 진행한 유저(재접속)의 기록 위치를 맞춘다 (중복 기록 방지)
function Analytics.setOnboardingProgress(self: Analytics, player: Player, step: number)
	self.onboarded[player.UserId] = math.max(self.onboarded[player.UserId] or 0, step)
end

function Analytics.matchStep(self: Analytics, player: Player, sessionId: string, step: number): boolean
	local key = player.UserId .. ":" .. sessionId
	local last = self.funnelSteps[key] or 0
	if step <= last or step > #Analytics.MATCH_STEPS then
		return false
	end
	self.funnelSteps[key] = step
	self:_call(
		"LogFunnelStepEvent",
		player,
		Analytics.MATCH_FUNNEL,
		sessionId,
		step,
		Analytics.MATCH_STEPS[step]
	)
	return true
end

function Analytics.custom(self: Analytics, player: Player, name: string, value: number?)
	self:_call("LogCustomEvent", player, name, value or 1)
end

-- 퇴장 시 메모리 정리. 매치 퍼널 기록은 진행 중 매치에 재접속할 수 있으므로
-- 그 매치가 끝날 때(matchEnded) 지우고, 여기서는 온보딩 위치만 지운다 (재접속 시 프로필로 복원).
function Analytics.forget(self: Analytics, player: Player)
	self.onboarded[player.UserId] = nil
end

function Analytics.matchEnded(self: Analytics, player: Player, sessionId: string)
	self.funnelSteps[player.UserId .. ":" .. sessionId] = nil
end

return Analytics
