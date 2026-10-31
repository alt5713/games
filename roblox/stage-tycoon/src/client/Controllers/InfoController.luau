--!strict
--[[
	정보 창: 비제휴 고지와 간단한 안내. 첫 접속 때 고지를 하단에 잠깐 보여 준다.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage.Shared.Net.Remotes)

local Components = require(script.Parent.Parent.UI.Components)
local Theme = require(script.Parent.Parent.UI.Theme)
local HudController = require(script.Parent.HudController)
local StateController = require(script.Parent.StateController)

local InfoController = {}

local t = StateController.t

function InfoController.build(screen: ScreenGui)
	local panel = Components.panel(screen, t("ui.info"), t("ui.close"))
	HudController.registerPanel("info", panel)
	Components.label({
		Text = t("ui.notice"),
		Size = UDim2.new(1, 0, 0, 90),
		Font = Theme.FontBody,
		LayoutOrder = 1,
		ZIndex = 11,
		Parent = panel.content,
	})
	Components.label({
		Text = t("ui.info_body"),
		Size = UDim2.new(1, 0, 0, 160),
		Font = Theme.FontBody,
		TextColor3 = Theme.TextDim,
		LayoutOrder = 2,
		ZIndex = 11,
		Parent = panel.content,
	})

	-- 설정 (품질 Phase 8): 효과음 · 움직임 줄이기. 서버가 프로필에 저장한다(SetSetting).
	Components.label({
		Text = t("ui.settings"),
		Size = UDim2.new(1, 0, 0, 32),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.Accent,
		LayoutOrder = 3,
		ZIndex = 11,
		Parent = panel.content,
	})
	local toggles: { [string]: TextButton } = {}
	for index, key in { "sfx", "reducedMotion" } do
		local row = Components.row(panel.content, Theme.TouchSize + 8, 3 + index)
		Components.label({
			Text = t("ui.setting." .. key),
			Position = UDim2.fromOffset(12, 0),
			Size = UDim2.new(1, -170, 1, 0),
			TextXAlignment = Enum.TextXAlignment.Left,
			Font = Theme.FontBody,
			ZIndex = 12,
			Parent = row,
		})
		local button = Components.button(t("ui.on"), function()
			local settings: any = StateController.snapshot.settings or {}
			local currentValue = if key == "sfx"
				then settings.sfx ~= false
				else settings.reducedMotion == true
			StateController.send(Remotes.ToServer.SetSetting, key, not currentValue)
		end, {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -8, 0.5, 0),
			Size = UDim2.fromOffset(140, Theme.TouchSize),
			ZIndex = 12,
		})
		button.Parent = row
		toggles[key] = button
	end
	local function render(snapshot)
		local settings: any = snapshot.settings or {}
		for key, button in toggles do
			local on = if key == "sfx" then settings.sfx ~= false else settings.reducedMotion == true
			button.Text = if on then t("ui.on") else t("ui.off")
			button.BackgroundColor3 = if on then Theme.Good else Theme.PanelLight
		end
	end
	StateController.changed:Connect(render)
	render(StateController.snapshot)

	-- 입장 시 고지 배너 (8초)
	local banner = Components.label({
		Text = t("ui.notice"),
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -(Theme.TouchSize + 20)),
		Size = UDim2.new(0.92, 0, 0, 48),
		BackgroundTransparency = 0.2,
		BackgroundColor3 = Theme.Background,
		Font = Theme.FontBody,
		MaxTextSize = 18,
		Parent = screen,
	})
	Components.corner(UDim.new(0, 8)).Parent = banner
	Components.create("UISizeConstraint", { MaxSize = Vector2.new(600, 48), Parent = banner })
	task.delay(8, function()
		banner:Destroy()
	end)
end

return InfoController
