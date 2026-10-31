--!strict
--[[
	정보 창: 비제휴 고지와 간단한 안내. 첫 접속 때 고지를 하단에 잠깐 보여 준다.
]]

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
