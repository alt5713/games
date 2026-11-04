--!strict
-- 첫 세션 리텐션 UI: 접속 시 출석 보상 팝업, 친구 초대 버튼. (튜토리얼 안내는 Guide 컨트롤러)
-- 진행 판정은 모두 서버(EngagementService)가 하고, 여기서는 프로필의 tutorial/daily 값을 보여 주기만 한다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")

local Layout = require(ReplicatedStorage.Shared.UI.Layout)
local Retention = require(ReplicatedStorage.Shared.Meta.Retention)
local Theme = require(ReplicatedStorage.Shared.UI.Theme)
local Make = require(script.Parent.Parent.UI.Make)
local Net = require(script.Parent.Parent.Net)
local Root = require(script.Parent.Parent.UI.Root)
local Store = require(script.Parent.Parent.Store)

local Welcome = {}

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
	Name = "DailyClaim",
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

-- 복귀 안내 창: 오래 쉬다 온 유저에게 "그동안 쌓인 것" (Retention.returnLines). 출석 선물 받기를 함께 둔다
local back = Make.panel({
	Name = "WelcomeBack",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.45),
	Size = UDim2.fromOffset(440, 300),
	Visible = false,
	ZIndex = 9,
	Parent = Root.gui,
}, {
	Make.new("UIListLayout", {
		Padding = UDim.new(0, 6),
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}),
})
local backTitle =
	Make.label({ LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 40), TextColor3 = Theme.gold, Parent = back })
local backLines = Make.label({
	Name = "WelcomeBackLines",
	LayoutOrder = 2,
	Size = UDim2.new(1, 0, 0, 150),
	TextWrapped = true,
	TextColor3 = Theme.text,
	Parent = back,
})
local backButtons = Make.new("Frame", {
	LayoutOrder = 3,
	BackgroundTransparency = 1,
	Size = UDim2.new(1, 0, 0, Layout.BUTTON_H),
	Parent = back,
}, {
	Make.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 12),
	}),
})
local backClaim = Make.button({
	Name = "WelcomeClaim",
	Size = UDim2.fromOffset(170, Layout.BUTTON_H),
	BackgroundColor3 = Theme.good,
	Parent = backButtons,
})
local backOk =
	Make.button({ Name = "WelcomeOk", Size = UDim2.fromOffset(140, Layout.BUTTON_H), Parent = backButtons })
local shownBack = false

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
	if not profile then
		return
	end
	backTitle.Text = t("welcomeBack.title")
	backOk.Text = t("welcomeBack.ok")
	backClaim.Text = "🎁 " .. t("welcomeBack.claim")
	local info = profile.returnInfo
	if info and not shownBack and Store.get("match") == nil then
		-- 복귀 창이 출석 팝업을 대신한다 (창 두 개가 겹치지 않게)
		shownBack = true
		shownDailyThisSession = true
		local lines = {}
		for _, line in Retention.returnLines(info) do
			table.insert(lines, "• " .. t(line.key, line.args))
		end
		backLines.Text = table.concat(lines, "\n")
		backClaim.Visible = info.dailyReady == true and profile.daily and profile.daily.canClaim == true
		back.Visible = true
	end
	-- 출석 팝업: 세션당 한 번, 받을 수 있을 때 + 매치 밖에서만
	local d = profile.daily
	if d and d.canClaim and not shownDailyThisSession and Store.get("match") == nil then
		shownDailyThisSession = true
		dailyDesc.Text = t("daily.desc", { n = d.nextStreak or 1 })
		daily.Visible = true
		Store.set("dailyPopup", true)
	elseif d and not d.canClaim and daily.Visible then
		daily.Visible = false
		Store.set("dailyPopup", false)
	end
end

-- 출석 팝업이 열려 있는지 (가이드가 "선물을 받아요" 를 먼저 보여 준다)
function Welcome.dailyOpen(): boolean
	return daily.Visible
end

function Welcome.init()
	claimBtn.Activated:Connect(function()
		Net.fire("ClaimDaily")
		daily.Visible = false
		Store.set("dailyPopup", false)
	end)
	laterBtn.Activated:Connect(function()
		daily.Visible = false
		Store.set("dailyPopup", false)
	end)
	inviteBtn.Activated:Connect(Welcome.invite)
	backClaim.Activated:Connect(function()
		Net.fire("ClaimDaily")
		back.Visible = false
	end)
	backOk.Activated:Connect(function()
		back.Visible = false
	end)
	Store.on("profile", refresh)
	Store.on("match", refresh)
	Store.on("lang", refresh)
	refresh()
end

return Welcome
