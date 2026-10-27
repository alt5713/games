--!strict
-- 첫 세션 리텐션 UI: 튜토리얼 안내 띠, 접속 시 출석 보상 팝업, 친구 초대 버튼.
-- 진행 판정은 모두 서버(EngagementService)가 하고, 여기서는 프로필의 tutorial/daily 값을 보여 주기만 한다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")

local Layout = require(ReplicatedStorage.Shared.UI.Layout)
local Onboarding = require(ReplicatedStorage.Shared.Meta.Onboarding)
local Theme = require(ReplicatedStorage.Shared.UI.Theme)
local Make = require(script.Parent.Parent.UI.Make)
local Net = require(script.Parent.Parent.Net)
local Root = require(script.Parent.Parent.UI.Root)
local Store = require(script.Parent.Parent.Store)

local Welcome = {}

local hint = Make.panel({
	Name = "TutorialHint",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 72),
	Size = UDim2.fromOffset(560, 48),
	BackgroundColor3 = Theme.accent,
	BackgroundTransparency = 0.15,
	Visible = false,
	Parent = Root.gui,
})
local hintLabel = Make.label({ Size = UDim2.fromScale(1, 1), Parent = hint })

local daily = Make.panel({
	Name = "DailyPopup",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.45),
	Size = UDim2.fromOffset(420, 290),
	Visible = false,
	ZIndex = 8,
	Parent = Root.gui,
}, {
	Make.new("UIListLayout", {
		Padding = UDim.new(0, 8),
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}),
})
local dailyTitle =
	Make.label({ LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 36), TextColor3 = Theme.gold, Parent = daily })
local dailyDesc = Make.label({
	LayoutOrder = 2,
	Size = UDim2.new(1, 0, 0, 44),
	TextColor3 = Theme.textDim,
	TextWrapped = true,
	Parent = daily,
})
local buttons = Make.new("Frame", {
	LayoutOrder = 3,
	BackgroundTransparency = 1,
	Size = UDim2.new(1, 0, 0, Layout.BUTTON_H),
	Parent = daily,
}, {
	Make.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 12),
	}),
})
local claimBtn = Make.button({
	Size = UDim2.fromOffset(170, Layout.BUTTON_H),
	BackgroundColor3 = Theme.good,
	Parent = buttons,
})
local laterBtn = Make.button({ Size = UDim2.fromOffset(140, Layout.BUTTON_H), Parent = buttons })
local inviteBtn =
	Make.button({ LayoutOrder = 4, Size = UDim2.fromOffset(240, Layout.BUTTON_H), Parent = daily })
local inviteNote = Make.label({
	LayoutOrder = 5,
	Size = UDim2.new(1, 0, 0, 30),
	TextColor3 = Theme.textDim,
	TextWrapped = true,
	Parent = daily,
})

local shownDailyThisSession = false

-- 친구 초대 창 (Roblox 기본 초대 UI). 보상은 외형뿐이라는 안내를 함께 보여 준다.
function Welcome.invite()
	local player = Players.LocalPlayer
	local okCan, can = pcall(function()
		return SocialService:CanSendGameInviteAsync(player)
	end)
	if okCan and can then
		pcall(function()
			SocialService:PromptGameInvite(player)
		end)
		Net.fire("InviteFriends")
	end
end

local function refresh()
	local t = Store.t
	local profile = Store.get("profile")
	claimBtn.Text = t("daily.claim")
	laterBtn.Text = t("daily.later")
	inviteBtn.Text = "💌 " .. t("invite.button")
	inviteNote.Text = t("invite.note")
	dailyTitle.Text = "🎁 " .. t("daily.title")
	if not profile or not profile.tutorial then
		hint.Visible = false
		return
	end
	-- 튜토리얼 안내: 로비에서는 "패드로", 매치 중에는 현재 단계
	local key: string? = nil
	if not profile.tutorial.done then
		if Store.get("match") == nil then
			key = if profile.tutorial.step == 0 then "tutorial.lobby" else nil
		else
			key = Onboarding.currentKey(profile)
		end
	end
	hint.Visible = key ~= nil
	if key then
		hintLabel.Text = t(key)
	end
	-- 출석 팝업: 세션당 한 번, 받을 수 있을 때 + 매치 밖에서만
	local d = profile.daily
	if d and d.canClaim and not shownDailyThisSession and Store.get("match") == nil then
		shownDailyThisSession = true
		dailyDesc.Text = t("daily.desc", { n = d.nextStreak or 1 })
		daily.Visible = true
	elseif d and not d.canClaim then
		daily.Visible = false
	end
end

function Welcome.init()
	claimBtn.Activated:Connect(function()
		Net.fire("ClaimDaily")
		daily.Visible = false
	end)
	laterBtn.Activated:Connect(function()
		daily.Visible = false
	end)
	inviteBtn.Activated:Connect(Welcome.invite)
	Store.on("profile", refresh)
	Store.on("match", refresh)
	Store.on("lang", refresh)
	refresh()
end

return Welcome
