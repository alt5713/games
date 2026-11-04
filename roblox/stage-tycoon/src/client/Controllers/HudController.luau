--!strict
--[[
	HUD(팬·초당 팬·배수·수집기·건설) + 하단 버튼 바 + 리버스 확인 + 알림 토스트.
	버튼은 터치 크기 기준(Theme.TouchSize)으로 만들어 모바일에서도 누르기 쉽다.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Effects = require(ReplicatedStorage.Shared.Config.Effects)
local HudModel = require(ReplicatedStorage.Shared.UI.HudModel)
local Layout = require(ReplicatedStorage.Shared.UI.Layout)
local Remotes = require(ReplicatedStorage.Shared.Net.Remotes)

local Components = require(script.Parent.Parent.UI.Components)
local Theme = require(script.Parent.Parent.UI.Theme)
local StateController = require(script.Parent.StateController)

local HudController = {}

local t = StateController.t

export type Opener = { open: () -> (), close: () -> (), isOpen: () -> boolean }

local openers: { [string]: Opener } = {}

-- 튜토리얼 화살표가 가리킬 HUD 버튼 (collect · trainees · show …)
HudController.buttons = {} :: { [string]: GuiObject }
-- 하단 버튼 수 (상점·연습생·공연·출석·퀘스트·리버스·친구·정보)
HudController.BAR_BUTTONS = 8

function HudController.registerPanel(name: string, opener: Opener)
	openers[name] = opener
end

function HudController.open(name: string)
	local opener = openers[name]
	if opener and not opener.isOpen() then
		opener.open()
	end
end

local function toggle(name: string)
	local opener = openers[name]
	if opener == nil then
		return
	end
	if opener.isOpen() then
		opener.close()
	else
		opener.open()
	end
end

local toastContainer: Frame? = nil
local popupAnchor: Frame? = nil

-- "+N 팬" 같은 짧은 숫자 팝업: 팬 숫자 옆에서 위로 떠오르며 사라진다(품질 Phase 2).
function HudController.popup(text: string, color: Color3?)
	local anchor = popupAnchor
	if anchor == nil then
		return
	end
	local label = Components.label({
		Text = text,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		TextColor3 = color or Theme.Warn,
		MaxTextSize = 30,
		ZIndex = 25,
		Parent = anchor,
	})
	Components.create("UIStroke", { Thickness = 2, Color = Theme.Background, Parent = label })
	local info = TweenInfo.new(Effects.POPUP.time, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(label, info, {
		Position = UDim2.new(0.5, 0, 0.5, -Effects.POPUP.hudRise),
		TextTransparency = 1,
	}):Play()
	task.delay(Effects.POPUP.time, function()
		label:Destroy()
	end)
end

function HudController.toast(text: string, color: Color3?)
	local toast = Components.label({
		Text = text,
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundTransparency = 0.15,
		BackgroundColor3 = color or Theme.Panel,
		ZIndex = 30,
		Parent = toastContainer,
	})
	Components.corner(UDim.new(0, 10)).Parent = toast
	Components.padding(6).Parent = toast
	task.delay(3, function()
		local tween = TweenService:Create(
			toast,
			TweenInfo.new(0.4),
			{ TextTransparency = 1, BackgroundTransparency = 1 }
		)
		tween:Play()
		tween.Completed:Wait()
		toast:Destroy()
	end)
end

-- 화면 크기가 바뀌면(회전 등) 알림 위치를 다시 잡는다. 좁은 화면에서는 HUD 아래로 내려 겹치지 않게.
function HudController.relayout(viewport: Vector2, scale: number)
	local container = toastContainer
	if container == nil then
		return
	end
	local box = Layout.toasts(viewport.X, scale)
	container.AnchorPoint = box.anchor
	container.Position = box.position
	container.Size = box.size
end

function HudController.build(screen: ScreenGui)
	-- ── 상단 정보 ──
	local hudBox = Layout.hudTop()
	local top = Components.create("Frame", {
		Name = "Top",
		AnchorPoint = hudBox.anchor,
		Position = hudBox.position,
		Size = hudBox.size,
		BackgroundColor3 = Theme.Background,
		BackgroundTransparency = 0.15,
		Parent = screen,
	}, {
		Components.corner(),
		Components.padding(8),
		Components.create("UISizeConstraint", { MaxSize = hudBox.maxSize }),
	})

	local fans = Components.label({
		Name = "Fans",
		Size = UDim2.new(1, 0, 0, 40),
		MaxTextSize = 36,
		TextColor3 = Theme.Accent,
		Parent = top,
	})
	local rate = Components.label({
		Name = "Rate",
		Position = UDim2.fromOffset(0, 42),
		Size = UDim2.new(1, 0, 0, 22),
		Font = Theme.FontBody,
		TextColor3 = Theme.TextDim,
		Parent = top,
	})
	local barBack = Components.create("Frame", {
		Name = "Collector",
		Position = UDim2.fromOffset(0, 68),
		Size = UDim2.new(1, -(Theme.TouchSize * 2 + 8), 0, 30),
		BackgroundColor3 = Theme.PanelLight,
		Parent = top,
	}, { Components.corner(UDim.new(0, 8)) })
	local barFill = Components.create("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Theme.Warn,
		Parent = barBack,
	}, { Components.corner(UDim.new(0, 8)) })
	local barText = Components.label({
		Size = UDim2.fromScale(1, 1),
		Font = Theme.FontBody,
		MaxTextSize = 18,
		Parent = barBack,
	})
	local collect = Components.button(t("ui.collect"), function()
		StateController.send(Remotes.ToServer.Collect)
	end, {
		Position = UDim2.new(1, -Theme.TouchSize * 2, 0, 58),
		Size = UDim2.fromOffset(Theme.TouchSize * 2, Theme.TouchSize),
		BackgroundColor3 = Theme.Good,
	})
	collect.Parent = top
	HudController.buttons.collect = collect
	local status = Components.label({
		Name = "Status",
		Position = UDim2.fromOffset(0, 102),
		Size = UDim2.new(1, -(Theme.TouchSize * 2 + 8), 0, 22),
		Font = Theme.FontBody,
		MaxTextSize = 18,
		TextColor3 = Theme.Warn,
		Parent = top,
	})
	popupAnchor = Components.create("Frame", {
		Name = "PopupAnchor",
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundTransparency = 1,
		Parent = top,
	})

	-- 다음 목표 칩: 다음에 지을 건물 + 진행 막대 + 상태 글자(살 수 있어요 / 팬 N 더 필요 / 무대 짓는 중)
	local nextChip = Components.create("Frame", {
		Name = "NextBuild",
		Position = UDim2.fromOffset(0, 128),
		Size = UDim2.new(1, 0, 0, 26),
		BackgroundColor3 = Theme.PanelLight,
		Parent = top,
	}, { Components.corner(UDim.new(0, 8)) })
	local nextFill = Components.create("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Theme.Good,
		BackgroundTransparency = 0.35,
		Parent = nextChip,
	}, { Components.corner(UDim.new(0, 8)) })
	local nextText = Components.label({
		Size = UDim2.fromScale(1, 1),
		Font = Theme.FontBody,
		MaxTextSize = 18,
		ZIndex = 2,
		Parent = nextChip,
	})

	-- ── 하단 버튼 바 ──
	local bar = Components.create("Frame", {
		Name = "ButtonBar",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -8),
		-- 좁은 화면(세로 모드 등)에서는 두 줄로 접힌다(Wraps). 위로 자라도록 아래 기준 + 자동 높이.
		Size = UDim2.new(1, -16, 0, Theme.TouchSize),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = screen,
	}, {
		Components.create(
			"UISizeConstraint",
			{ MaxSize = Vector2.new(HudController.BAR_BUTTONS * (Theme.TouchSize + 36), math.huge) }
		),
		Components.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, 6),
			Wraps = true,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	local function barButton(order: number, key: string, onClick: () -> (), color: Color3?): TextButton
		local button = Components.button(t(key), onClick, {
			LayoutOrder = order,
			Size = UDim2.fromOffset(Theme.TouchSize + 30, Theme.TouchSize),
			BackgroundColor3 = color or Theme.Accent,
		})
		button.Parent = bar
		return button
	end
	barButton(1, "ui.shop", function()
		toggle("shop")
	end)
	HudController.buttons.trainees = barButton(2, "ui.trainees", function()
		toggle("trainees")
	end)
	local showButton = barButton(3, "ui.show", function()
		StateController.send(Remotes.ToServer.PerformShow)
	end, Theme.Good)
	HudController.buttons.show = showButton
	local dailyButton = barButton(4, "ui.daily", function()
		toggle("daily")
	end)
	local questButton = barButton(5, "ui.quests", function()
		toggle("quests")
	end)
	HudController.buttons.quests = questButton
	local rebirthButton = barButton(6, "ui.rebirth", function()
		toggle("rebirth")
	end, Theme.PanelLight)
	barButton(7, "ui.friends", function()
		toggle("friends")
	end)
	barButton(8, "ui.info", function()
		toggle("info")
	end, Theme.PanelLight)

	-- ── 리버스 확인 패널 ──
	local rebirthPanel = Components.panel(screen, t("ui.rebirth"), t("ui.close"))
	local rebirthText = Components.label({
		Size = UDim2.new(1, 0, 0, 120),
		Font = Theme.FontBody,
		LayoutOrder = 1,
		ZIndex = 11,
		Parent = rebirthPanel.content,
	})
	local rebirthConfirm = Components.button(t("ui.rebirth"), function()
		StateController.send(Remotes.ToServer.Rebirth)
		rebirthPanel.close()
	end, { LayoutOrder = 2, Size = UDim2.new(1, 0, 0, Theme.TouchSize), ZIndex = 11 })
	rebirthConfirm.Parent = rebirthPanel.content
	HudController.registerPanel("rebirth", rebirthPanel)

	-- ── 알림 ──
	local toastBox = Layout.toasts(1280, 1)
	toastContainer = Components.create("Frame", {
		Name = "Toasts",
		AnchorPoint = toastBox.anchor,
		Position = toastBox.position,
		Size = toastBox.size,
		BackgroundTransparency = 1,
		Parent = screen,
	}, {
		Components.create("UISizeConstraint", { MaxSize = toastBox.maxSize }),
		Components.create("UIListLayout", {
			Padding = UDim.new(0, 6),
			VerticalAlignment = Enum.VerticalAlignment.Top,
		}),
	})
	StateController.remote(Remotes.ToClient.Notify).OnClientEvent:Connect(function(key, args)
		if type(key) ~= "string" then
			return
		end
		args = if type(args) == "table" then table.clone(args) else {}
		if type(args.nameKey) == "string" then
			args.name = t(args.nameKey)
		end
		local color = if key:sub(1, 4) == "err." then Theme.Warn:Lerp(Theme.Panel, 0.4) else Theme.Panel
		HudController.toast(t(key, args), color)
	end)

	-- ── 갱신 ──
	local function render(snapshot)
		local model = HudModel.build(snapshot, StateController.language)
		fans.Text = ("%s %s"):format(model.fans, t("ui.fans"))
		rate.Text = ("%s · %s · %s"):format(model.perSecond, model.multiplier, model.rebirths)
		barFill.Size = UDim2.fromScale(model.collectorFill, 1)
		if model.autoCollect then
			barText.Text = t("ui.auto_collect_on")
			collect.Visible = false
		else
			barText.Text = model.collectorText
			collect.Visible = true
		end
		local joint = snapshot.jointBonusPercent or 0
		status.Text = model.construction
			or (if joint > 0 then t("ui.joint_bonus", { percent = joint }) else "")
		rebirthText.Text = model.rebirthText
		Components.setEnabled(rebirthConfirm, model.rebirthReady)
		rebirthButton.BackgroundColor3 = if model.rebirthReady then Theme.Warn else Theme.PanelLight

		-- 버튼 상태는 색 + 글자로 (UI/HudModel.actionState)
		local language = StateController.language
		local show = HudModel.actionState(snapshot, "show", language)
		showButton.Text = if show.enabled then t("ui.show") else ("%s\n%s"):format(t("ui.show"), show.text)
		Components.setEnabled(showButton, show.enabled, show.color)
		if not show.enabled then
			showButton.BackgroundColor3 = show.color
		end
		local collectState = HudModel.actionState(snapshot, "collect", language)
		collect.BackgroundColor3 = collectState.color
		local daily = HudModel.actionState(snapshot, "daily", language)
		dailyButton.Text = if daily.enabled then ("%s!"):format(t("ui.daily")) else t("ui.daily")
		dailyButton.BackgroundColor3 = if daily.enabled then Theme.Warn else Theme.Accent

		local claimable = snapshot.questClaimable == true
		questButton.Text = if claimable then ("%s!"):format(t("ui.quests")) else t("ui.quests")
		questButton.BackgroundColor3 = if claimable then Theme.Warn else Theme.Accent

		local goal = HudModel.nextBuild(snapshot, language)
		nextChip.Visible = goal ~= nil
		if goal then
			nextText.Text = goal.text
			nextFill.Size = UDim2.fromScale(goal.progress, 1)
			nextFill.BackgroundColor3 = Effects.color(goal.state)
		end
	end
	StateController.changed:Connect(render)
	render(StateController.snapshot)
end

return HudController
