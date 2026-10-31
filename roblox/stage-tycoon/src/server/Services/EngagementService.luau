--!strict
--[[
	첫 세션 리텐션·참여 지표 (Roblox Creator Rewards 의 일일 참여·신규 유저 유입 기준을 염두에 둔 설계).
	  - 튜토리얼 3단계(Onboarding/Tutorial): 건설 → 수집 → 공연. 단계마다 소소한 팬 보상.
	  - 친구 초대 보너스: 외형 전용 꾸미기(Social/InviteBonus, Cosmetics/Catalog). 재화 없음.
	  - 꾸미기 장착(EquipCosmetic 요청, 서버 검증).
	  - 세션 지표(Analytics/SessionMetrics): 세션 수·누적 시간·활동 일수를 프로필에 집계하고,
	    AnalyticsService 온보딩 퍼널·커스텀 이벤트(세션 시작/길이/마일스톤, 출석, 초대 입장)를 남긴다.
]]

local AnalyticsService = game:GetService("AnalyticsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CosmeticCatalog = require(ReplicatedStorage.Shared.Cosmetics.Catalog)
local Format = require(ReplicatedStorage.Shared.Economy.Format)
local InviteBonus = require(ReplicatedStorage.Shared.Social.InviteBonus)
local Remotes = require(ReplicatedStorage.Shared.Net.Remotes)
local SessionMetrics = require(ReplicatedStorage.Shared.Analytics.SessionMetrics)
local Strings = require(ReplicatedStorage.Shared.Locale.Strings)
local Titles = require(ReplicatedStorage.Shared.Cosmetics.Titles)
local WorldText = require(ReplicatedStorage.Shared.Locale.WorldText)
local Tutorial = require(ReplicatedStorage.Shared.Onboarding.Tutorial)
local Analytics = require(script.Parent.Parent.Lib.Analytics)

local MonetizationService = require(script.Parent.MonetizationService)
local NetService = require(script.Parent.NetService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local RewardService = require(script.Parent.RewardService)
local ShowService = require(script.Parent.ShowService)
local TycoonService = require(script.Parent.TycoonService)

local EngagementService = {}

type Tracking = {
	startedAt: number, -- os.time
	startedClock: number, -- os.clock
	lastAccounted: number,
	milestones: { [number]: boolean },
	isNewUser: boolean,
}

local tracking: { [Player]: Tracking } = {}

local analytics = Analytics.new({
	service = AnalyticsService :: any,
	now = os.clock,
	log = function(message)
		warn("[Analytics]", message)
	end,
})

local function onboarding(player: Player, step: number)
	local track = tracking[player]
	if track and track.isNewUser then
		Analytics.onboardingStep(analytics, player, step)
	end
end

local function advanceTutorial(player: Player, event: string)
	local profile = PlayerDataService.get(player)
	if profile == nil then
		return
	end
	local advanced, reward, stepIndex = Tutorial.advance(profile.tutorial, event)
	if not advanced then
		return
	end
	onboarding(player, stepIndex + 1)
	if reward > 0 then
		TycoonService.bank(profile, reward)
	end
	if profile.tutorial.done then
		NetService.notify(player, "tut.done", { amount = Format.short(reward) })
		Analytics.custom(analytics, player, Analytics.Events.TutorialComplete, 1)
	else
		NetService.notify(player, "tut.step_done", { amount = Format.short(reward) })
	end
	TycoonService.sync(player)
end

-- 초대로 들어온 플레이어: 본인과(같은 서버에 있으면) 초대한 사람에게 꾸미기 지급
local function handleInvite(player: Player, profile: any)
	local ok, joinData = pcall(function()
		return player:GetJoinData()
	end)
	local referrer = InviteBonus.referrer(if ok then joinData else nil, player.UserId)
	if referrer == nil then
		return
	end
	if profile.referredBy == 0 then
		profile.referredBy = referrer
	end
	if CosmeticCatalog.grant(profile.cosmetics, InviteBonus.COSMETIC_ID) then
		NetService.notify(player, "msg.invite_cosmetic")
		Analytics.custom(analytics, player, Analytics.Events.InviteJoin, 1, { "invitee" })
	end
	local inviter = Players:GetPlayerByUserId(referrer)
	local inviterProfile = inviter and PlayerDataService.get(inviter)
	if
		inviter
		and inviterProfile
		and CosmeticCatalog.grant(inviterProfile.cosmetics, InviteBonus.COSMETIC_ID)
	then
		NetService.notify(inviter, "msg.invite_cosmetic")
		Analytics.custom(analytics, inviter, Analytics.Events.InviteJoin, 1, { "inviter" })
		TycoonService.sync(inviter)
		EngagementService.refreshTitle(inviter)
	end
end

local function onLoaded(player: Player, profile: any)
	if tracking[player] then
		return
	end
	local now = os.time()
	local info = SessionMetrics.begin(profile, now)
	tracking[player] = {
		startedAt = now,
		startedClock = os.clock(),
		lastAccounted = now,
		milestones = {},
		isNewUser = info.isNewUser,
	}
	onboarding(player, 1)
	Analytics.custom(analytics, player, Analytics.Events.SessionStart, info.dayNumber, {
		if info.isNewUser then "new" else "returning",
		if info.isNewDay then "first_today" else "repeat_today",
	})
	handleInvite(player, profile)
	TycoonService.sync(player)
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("Head", 5)
		EngagementService.refreshTitle(player)
	end)
	EngagementService.refreshTitle(player)
end

-- 머리 위 이름표(외형 전용, Cosmetics/Titles): VIP 패스 · Premium · 친구 초대. 캐릭터마다 하나.
function EngagementService.refreshTitle(player: Player)
	local profile = PlayerDataService.get(player)
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	if profile == nil or head == nil or not head:IsA("BasePart") then
		return
	end
	local title = Titles.forPlayer(profile.cosmetics, MonetizationService.entitlements(player))
	local existing = head:FindFirstChild("StageTitle")
	if title == nil then
		if existing then
			existing:Destroy()
		end
		return
	end
	local gui = existing
	if gui == nil then
		local created = Instance.new("BillboardGui")
		created.Name = "StageTitle"
		created.Size = UDim2.fromOffset(120, 28)
		created.StudsOffset = Vector3.new(0, 2.6, 0)
		created.MaxDistance = 60
		local label = Instance.new("TextLabel")
		label.Name = "Text"
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.TextScaled = true
		label.Font = Enum.Font.GothamBold
		label.TextStrokeTransparency = 0.3
		label.Parent = created
		created.Parent = head
		gui = created
	end
	local label = (gui :: Instance):FindFirstChild("Text")
	if label and label:IsA("TextLabel") then
		label.TextColor3 = Color3.fromRGB(title.color[1], title.color[2], title.color[3])
		WorldText.apply(label, Strings.DEFAULT_LANGUAGE, title.textKey)
	end
end

function EngagementService.equip(player: Player, id: string): boolean
	local profile = PlayerDataService.get(player)
	if
		profile == nil
		or not CosmeticCatalog.equip(profile.cosmetics, id, MonetizationService.entitlements(player))
	then
		NetService.notify(player, "err.unknown")
		return false
	end
	TycoonService.render(player)
	TycoonService.sync(player)
	return true
end

function EngagementService.start()
	PlayerDataService.onLoaded(onLoaded)
	PlayerDataService.onBeforeSave(function(player, profile)
		local track = tracking[player]
		if track then
			local now = os.time()
			SessionMetrics.accrue(profile.playtime, track.lastAccounted, now)
			track.lastAccounted = now
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		local track = tracking[player]
		if track then
			local seconds = os.clock() - track.startedClock
			Analytics.custom(
				analytics,
				player,
				Analytics.Events.SessionLength,
				math.floor(seconds),
				{ SessionMetrics.bucket(seconds), if track.isNewUser then "new" else "returning" }
			)
		end
		Analytics.forget(analytics, player)
		-- 저장(PlayerDataService)이 끝난 뒤 정리되도록 한 프레임 미룬다.
		task.defer(function()
			tracking[player] = nil
		end)
	end)

	TycoonService.onAction(function(player, action)
		if action == "purchase" then
			advanceTutorial(player, "build")
		elseif action == "collect" then
			advanceTutorial(player, "collect")
		end
	end)
	ShowService.onPerformed(function(player)
		advanceTutorial(player, "show")
	end)
	RewardService.onDailyClaimed(function(player, day)
		Analytics.custom(analytics, player, Analytics.Events.DailyClaim, day)
	end)

	MonetizationService.onEntitlementsChanged(EngagementService.refreshTitle)

	-- 설정(품질 Phase 8): 키·값은 Remotes.Rules.SetSetting 이 이미 검증했다(허용 키 + 불리언).
	NetService.on(Remotes.ToServer.SetSetting, function(player, key, value)
		local profile = PlayerDataService.get(player)
		if profile and Remotes.SETTINGS[key] then
			(profile.settings :: any)[key] = value
			TycoonService.sync(player)
		end
	end)

	NetService.on(Remotes.ToServer.EquipCosmetic, function(player, id)
		EngagementService.equip(player, id)
	end)

	TycoonService.setAccentProvider(function(player, profile)
		return CosmeticCatalog.activeColor(profile.cosmetics, MonetizationService.entitlements(player))
	end)
	TycoonService.addSnapshotContributor(function(player, profile, snapshot)
		snapshot.tutorial = Tutorial.view(profile.tutorial)
		snapshot.settings = { sfx = profile.settings.sfx, reducedMotion = profile.settings.reducedMotion }
		snapshot.cosmetics = {
			owned = CosmeticCatalog.ownedIds(profile.cosmetics, MonetizationService.entitlements(player)),
			equipped = profile.cosmetics.equipped,
		}
	end)

	-- 세션 마일스톤(5/15/30/60분) 커스텀 이벤트
	task.spawn(function()
		while true do
			task.wait(20)
			for player, track in tracking do
				for _, minutes in
					SessionMetrics.milestonesDue(os.clock() - track.startedClock, track.milestones)
				do
					Analytics.custom(analytics, player, Analytics.Events.SessionMilestone, minutes)
				end
			end
		end
	end)
end

return EngagementService
