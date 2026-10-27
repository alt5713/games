--!strict
--[[
	첫 세션 리텐션 UI
	  - 튜토리얼 배너: 상단 HUD 아래에 현재 단계(1/3)와 할 일을 보여 준다.
	  - 친구·꾸미기 창: 친구 초대(SocialService 초대 창) + 꾸미기 장착. 초대 보너스는 외형 전용.
	  - 출석 보상을 받을 수 있으면 세션마다 한 번 출석 창을 자동으로 연다(튜토리얼 중에는 미룸).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")

local CosmeticCatalog = require(ReplicatedStorage.Shared.Cosmetics.Catalog)
local Remotes = require(ReplicatedStorage.Shared.Net.Remotes)

local Components = require(script.Parent.Parent.UI.Components)
local Theme = require(script.Parent.Parent.UI.Theme)
local HudController = require(script.Parent.HudController)
local StateController = require(script.Parent.StateController)

local EngagementController = {}

local t = StateController.t
local player = Players.LocalPlayer

local function promptInvite()
	local ok, canSend = pcall(function()
		return SocialService:CanSendGameInviteAsync(player)
	end)
	if ok and canSend then
		pcall(function()
			SocialService:PromptGameInvite(player)
		end)
	else
		HudController.toast(t("err.invite_unavailable"), Theme.Warn:Lerp(Theme.Panel, 0.4))
	end
end

function EngagementController.build(screen: ScreenGui)
	-- ── 튜토리얼 배너 ──
	local banner = Components.create("Frame", {
		Name = "Tutorial",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 148),
		Size = UDim2.fromOffset(420, 64),
		BackgroundColor3 = Theme.Accent,
		BackgroundTransparency = 0.1,
		Visible = false,
		Parent = screen,
	}, { Components.corner(), Components.padding(6) })
	local bannerStep = Components.label({
		Size = UDim2.new(0, 64, 1, 0),
		MaxTextSize = 22,
		Parent = banner,
	})
	local bannerText = Components.label({
		Position = UDim2.fromOffset(70, 0),
		Size = UDim2.new(1, -70, 1, 0),
		Font = Theme.FontBody,
		MaxTextSize = 20,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = banner,
	})

	-- ── 친구·꾸미기 창 ──
	local panel = Components.panel(screen, t("ui.friends"), t("ui.close"))
	HudController.registerPanel("friends", panel)
	Components.label({
		Text = t("ui.invite_desc"),
		Size = UDim2.new(1, -8, 0, 60),
		Font = Theme.FontBody,
		LayoutOrder = 1,
		ZIndex = 11,
		Parent = panel.content,
	})
	local inviteButton = Components.button(t("ui.invite"), promptInvite, {
		Size = UDim2.new(1, -8, 0, Theme.TouchSize),
		LayoutOrder = 2,
		BackgroundColor3 = Theme.Good,
		ZIndex = 11,
	})
	inviteButton.Parent = panel.content
	Components.label({
		Text = t("ui.cosmetics"),
		Size = UDim2.new(1, -8, 0, 36),
		LayoutOrder = 3,
		ZIndex = 11,
		Parent = panel.content,
	})
	local rows: { [string]: { button: TextButton } } = {}
	for index, item in CosmeticCatalog.list do
		local row = Components.row(panel.content, Theme.TouchSize + 8, 10 + index)
		Components.create("Frame", {
			Size = UDim2.fromOffset(36, 36),
			Position = UDim2.new(0, 10, 0.5, -18),
			BackgroundColor3 = item.color,
			ZIndex = 12,
			Parent = row,
		}, { Components.corner(UDim.new(1, 0)) })
		Components.label({
			Text = t(item.nameKey),
			Position = UDim2.fromOffset(56, 0),
			Size = UDim2.new(1, -56 - 150, 1, 0),
			TextXAlignment = Enum.TextXAlignment.Left,
			Font = Theme.FontBody,
			ZIndex = 12,
			Parent = row,
		})
		local button = Components.button(t("ui.equip"), function()
			StateController.send(Remotes.ToServer.EquipCosmetic, item.id)
		end, {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -8, 0.5, 0),
			Size = UDim2.fromOffset(140, Theme.TouchSize),
			ZIndex = 12,
		})
		button.Parent = row
		rows[item.id] = { button = button }
	end

	local dailyShown = false
	local function render(snapshot)
		local tutorial = snapshot.tutorial
		if tutorial and tutorial.active and tutorial.textKey then
			banner.Visible = true
			bannerStep.Text = ("%d/%d"):format(tutorial.index, tutorial.total)
			bannerText.Text = t(tutorial.textKey)
		else
			banner.Visible = false
		end

		local cosmetics = snapshot.cosmetics
		if cosmetics then
			local owned = {}
			for _, id in cosmetics.owned do
				owned[id] = true
			end
			for _, item in CosmeticCatalog.list do
				local entry = rows[item.id]
				local has = item.source == "free" or owned[item.id] == true
				local equipped = cosmetics.equipped == item.id
				entry.button.Text = if equipped
					then t("ui.equipped")
					elseif has then t("ui.equip")
					else t("ui.locked")
				Components.setEnabled(entry.button, has and not equipped)
			end
		end

		-- 튜토리얼이 끝난 뒤(또는 없을 때) 세션당 한 번 출석 창 자동 열기
		local daily = snapshot.daily
		local tutorialActive = tutorial ~= nil and tutorial.active
		if not dailyShown and daily and daily.canClaim and not tutorialActive then
			dailyShown = true
			HudController.open("daily")
		end
	end
	StateController.changed:Connect(render)
	render(StateController.snapshot)
end

return EngagementController
