--!strict
--[[
	출석 창: 7일 보상 미리보기와 받기 버튼.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Format = require(ReplicatedStorage.Shared.Economy.Format)
local Remotes = require(ReplicatedStorage.Shared.Net.Remotes)

local Components = require(script.Parent.Parent.UI.Components)
local Theme = require(script.Parent.Parent.UI.Theme)
local HudController = require(script.Parent.HudController)
local StateController = require(script.Parent.StateController)

local DailyController = {}

local t = StateController.t

function DailyController.build(screen: ScreenGui)
	local panel = Components.panel(screen, t("ui.daily"), t("ui.close"))
	HudController.registerPanel("daily", panel)

	local grid = Components.create("Frame", {
		Size = UDim2.new(1, 0, 0, 200),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		ZIndex = 11,
		Parent = panel.content,
	}, {
		Components.create("UIGridLayout", {
			CellSize = UDim2.new(0.25, -8, 0, 92),
			CellPadding = UDim2.fromOffset(8, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	local cells = {}
	for day = 1, 7 do
		local cell = Components.create("Frame", {
			BackgroundColor3 = Theme.PanelLight,
			LayoutOrder = day,
			ZIndex = 11,
			Parent = grid,
		}, { Components.corner(UDim.new(0, 8)), Components.padding(6) })
		local title = Components.label({
			Text = t("ui.day", { day = day }),
			Size = UDim2.new(1, 0, 0, 30),
			ZIndex = 12,
			Parent = cell,
		})
		local amount = Components.label({
			Position = UDim2.fromOffset(0, 36),
			Size = UDim2.new(1, 0, 0, 36),
			Font = Theme.FontBody,
			TextColor3 = Theme.Warn,
			ZIndex = 12,
			Parent = cell,
		})
		cells[day] = { frame = cell, title = title, amount = amount }
	end

	local claim = Components.button(t("ui.claim"), function()
		StateController.send(Remotes.ToServer.ClaimDaily)
	end, {
		Size = UDim2.new(1, -8, 0, Theme.TouchSize),
		LayoutOrder = 2,
		BackgroundColor3 = Theme.Good,
		ZIndex = 11,
	})
	claim.Parent = panel.content

	local function render(snapshot)
		local daily = snapshot.daily
		if daily == nil then
			return
		end
		for day, cell in cells do
			cell.amount.Text = ("%s %s"):format(Format.short(daily.rewards[day] or 0), t("ui.fans"))
			local isToday = day == daily.cycleDay
			cell.frame.BackgroundColor3 = if isToday then Theme.Accent else Theme.PanelLight
		end
		claim.Text = if daily.canClaim then t("ui.claim") else t("ui.claimed")
		Components.setEnabled(claim, daily.canClaim, Theme.Good)
	end
	StateController.changed:Connect(render)
	render(StateController.snapshot)
end

return DailyController
