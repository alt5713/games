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
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local CosmeticCatalog = require(ReplicatedStorage.Shared.Cosmetics.Catalog)
local HudModel = require(ReplicatedStorage.Shared.UI.HudModel)
local Layout = require(ReplicatedStorage.Shared.UI.Layout)
local Remotes = require(ReplicatedStorage.Shared.Net.Remotes)
local Tutorial = require(ReplicatedStorage.Shared.Onboarding.Tutorial)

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

-- ── 튜토리얼 안내 화살표 (품질 Phase 3) ─────────────────────────────────
-- 월드: 목표 위에서 통통 튀는 네온 쐐기(Wedge) 화살표 + 하이라이트 + 짧은 말풍선 (모두 로컬 전용)
-- 화면: 하단 버튼 위에서 튀는 마름모 화살표 + 짧은 말풍선
local sessionStart = os.clock()

type Guide = { target: string, cleanup: () -> () }
local currentGuide: Guide? = nil

local function myPlot(): Instance?
	local plots = Workspace:FindFirstChild("Plots")
	local slot = player:GetAttribute("PlotSlot")
	return plots and slot and plots:FindFirstChild(("Plot_%s"):format(tostring(slot)))
end

local function worldTarget(target: string): BasePart?
	local plot = myPlot()
	if plot == nil then
		return nil
	end
	if target == "pad" then
		local folder = plot:FindFirstChild("Buttons")
		local best: BasePart? = nil
		local children: { Instance } = if folder then folder:GetChildren() else {}
		for _, child in children do
			if
				child:IsA("BasePart") and (best == nil or child.Position.X < (best :: BasePart).Position.X)
			then
				best = child
			end
		end
		return best
	elseif target == "collector" then
		local pad = plot:FindFirstChild("Collector")
		return if pad and pad:IsA("BasePart") then pad else nil
	end
	return nil
end

local function bob(instance: Instance, property: string, from: any, to: any)
	(instance :: any)[property] = from
	local tween = TweenService:Create(
		instance,
		TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ [property] = to }
	)
	tween:Play()
	return tween
end

local function worldArrow(part: BasePart, text: string): () -> ()
	local arrow = Instance.new("WedgePart")
	arrow.Name = "TutorialArrow"
	arrow.Anchored = true
	arrow.CanCollide = false
	arrow.CanQuery = false
	arrow.CastShadow = false
	arrow.Material = Enum.Material.Neon
	arrow.Color = Theme.Accent
	arrow.Size = Vector3.new(1, 3, 3)
	local top = part.Position + Vector3.new(0, part.Size.Y / 2 + 5, 0)
	-- 쐐기를 뒤집어 아래(목표)를 가리키게 한다.
	local base = CFrame.new(top) * CFrame.Angles(math.rad(180), 0, 0)
	arrow.CFrame = base
	arrow.Parent = Workspace
	local tween = bob(arrow, "CFrame", base, base * CFrame.new(0, -1.5, 0))
	local highlight = Instance.new("Highlight")
	highlight.Adornee = part
	highlight.FillColor = Theme.Accent
	highlight.FillTransparency = 0.6
	highlight.OutlineColor = Color3.new(1, 1, 1)
	highlight.Parent = arrow
	local bubble = Instance.new("BillboardGui")
	bubble.Size = UDim2.fromOffset(200, 44)
	bubble.StudsOffset = Vector3.new(0, 3, 0)
	bubble.AlwaysOnTop = true
	bubble.Parent = arrow
	local label = Components.label({
		Text = text,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 0.1,
		BackgroundColor3 = Theme.Background,
		MaxTextSize = 24,
		Parent = bubble,
	})
	Components.corner(UDim.new(0, 10)).Parent = label
	return function()
		tween:Cancel()
		arrow:Destroy()
	end
end

local function screenArrow(button: GuiObject, text: string): () -> ()
	local holder = Components.create("Frame", {
		Name = "TutorialArrow",
		AnchorPoint = Vector2.new(0.5, 1),
		Size = UDim2.fromOffset(180, 70),
		BackgroundTransparency = 1,
		ZIndex = 40,
		Parent = button,
	})
	local tween = bob(holder, "Position", UDim2.new(0.5, 0, 0, -6), UDim2.new(0.5, 0, 0, -18))
	local label = Components.label({
		Text = text,
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundTransparency = 0.05,
		BackgroundColor3 = Theme.Background,
		MaxTextSize = 22,
		ZIndex = 41,
		Parent = holder,
	})
	Components.corner(UDim.new(0, 10)).Parent = label
	Components.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 50),
		Size = UDim2.fromOffset(20, 20),
		Rotation = 45,
		BackgroundColor3 = Theme.Accent,
		ZIndex = 41,
		Parent = holder,
	})
	return function()
		tween:Cancel()
		holder:Destroy()
	end
end

local function updateGuide(snapshot: { [string]: any })
	local hasTrainee = next(snapshot.trainees or {}) ~= nil
	local goal = HudModel.nextBuild(snapshot, StateController.language)
	local hint = Tutorial.hint(snapshot.tutorial, {
		hasTrainee = hasTrainee,
		canAffordNext = goal ~= nil and goal.state == "affordable",
		sessionSeconds = os.clock() - sessionStart,
	})
	local key = if hint then hint.target .. "|" .. hint.textKey else ""
	if currentGuide and currentGuide.target == key then
		return
	end
	if currentGuide then
		currentGuide.cleanup()
		currentGuide = nil
	end
	if hint == nil then
		return
	end
	local text = t(hint.textKey)
	local cleanup: (() -> ())? = nil
	local button = if hint.target == "trainees_button"
		then HudController.buttons.trainees
		elseif hint.target == "show_button" then HudController.buttons.show
		else nil
	if button then
		cleanup = screenArrow(button, text)
	else
		local part = worldTarget(hint.target)
		if part == nil and hint.target == "collector" then
			-- 자동 수집 등으로 수집기 패드를 못 찾으면 HUD 수집 버튼을 가리킨다.
			local collect = HudController.buttons.collect
			if collect then
				cleanup = screenArrow(collect, text)
			end
		elseif part then
			cleanup = worldArrow(part, text)
		end
	end
	if cleanup then
		currentGuide = { target = key, cleanup = cleanup }
	end
end

function EngagementController.build(screen: ScreenGui)
	-- ── 튜토리얼 배너 ──
	local bannerBox = Layout.tutorialBanner()
	local banner = Components.create("Frame", {
		Name = "Tutorial",
		AnchorPoint = bannerBox.anchor,
		Position = bannerBox.position,
		Size = bannerBox.size,
		BackgroundColor3 = Theme.Accent,
		BackgroundTransparency = 0.1,
		Visible = false,
		Parent = screen,
	}, {
		Components.corner(),
		Components.padding(6),
		Components.create("UISizeConstraint", { MaxSize = bannerBox.maxSize }),
	})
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
				local has = owned[item.id] == true
				local equipped = cosmetics.equipped == item.id
				entry.button.Text = if equipped
					then t("ui.equipped")
					elseif has then t("ui.equip")
					else t("ui.locked")
				Components.setEnabled(entry.button, has and not equipped)
			end
		end

		updateGuide(snapshot)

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
