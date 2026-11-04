--!strict
-- 로비 "오늘의 할 일" 패널: 출석 보상 1줄 + 일일 퀘스트 3줄 (진행 막대 + 받기 버튼).
-- 무엇을 보여 줄지는 shared/Meta/Retention.todayRows (스펙으로 테스트). 지급은 서버(ClaimDaily / ClaimQuest).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ButtonState = require(ReplicatedStorage.Shared.UI.ButtonState)
local Layout = require(ReplicatedStorage.Shared.UI.Layout)
local Retention = require(ReplicatedStorage.Shared.Meta.Retention)
local Theme = require(ReplicatedStorage.Shared.UI.Theme)
local Make = require(script.Parent.Parent.UI.Make)
local Net = require(script.Parent.Parent.Net)
local Root = require(script.Parent.Parent.UI.Root)
local Store = require(script.Parent.Parent.Store)

local Today = {}

local ROWS = 4
local ROW_H = Layout.BUTTON_H + 4
local PANEL_W = 300

local panel = Make.panel({
	Name = "TodayPanel",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -Layout.EDGE, 0, Layout.EDGE),
	Size = UDim2.fromOffset(PANEL_W, 20 + 30 + ROWS * (ROW_H + 4)),
	Visible = false,
	Parent = Root.gui,
}, {
	Make.new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
})
local title = Make.label({
	Name = "TodayTitle",
	LayoutOrder = 0,
	Size = UDim2.new(1, 0, 0, 30),
	TextColor3 = Theme.gold,
	Parent = panel,
})

type RowUi = { frame: Frame, label: TextLabel, fill: Frame, button: TextButton }
local rows: { RowUi } = {}
local current: { Retention.Row } = {}

for i = 1, ROWS do
	local frame = Make.new("Frame", {
		Name = "TodayRow" .. i,
		LayoutOrder = i,
		BackgroundColor3 = Theme.panelLight,
		BackgroundTransparency = 0.3,
		Size = UDim2.new(1, 0, 0, ROW_H),
		Parent = panel,
	}, { Make.corner(8) :: any })
	local label = Make.label({
		Size = UDim2.new(0.62, -6, 0, ROW_H - 14),
		Position = UDim2.fromOffset(6, 2),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		Parent = frame,
	})
	-- 진행 막대 (색 + 숫자 둘 다 보여 준다)
	local bar = Make.new("Frame", {
		Position = UDim2.new(0, 6, 1, -10),
		Size = UDim2.new(0.62, -6, 0, 6),
		BackgroundColor3 = Theme.background,
		BorderSizePixel = 0,
		Parent = frame,
	}, { Make.corner(3) :: any })
	local fill = Make.new("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Theme.good,
		BorderSizePixel = 0,
		Parent = bar,
	}, { Make.corner(3) :: any })
	local button = Make.button({
		Name = "TodayClaim" .. i,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -2, 0.5, 0),
		Size = UDim2.new(0.36, 0, 0, Layout.BUTTON_H),
		Parent = frame,
	})
	local index = i
	button.Activated:Connect(function()
		local r = current[index]
		if not r or not r.ready then
			return
		end
		if r.kind == "daily" then
			Net.fire("ClaimDaily")
		elseif r.id then
			Net.fire("ClaimQuest", r.id)
		end
	end)
	rows[i] = { frame = frame, label = label, fill = fill, button = button }
end

local function render()
	local profile = Store.get("profile")
	local inLobby = Store.get("match") == nil
	panel.Visible = profile ~= nil and inLobby
	if not profile or not inLobby then
		return
	end
	local list, done, total = Retention.todayRows(profile)
	current = list
	title.Text = "📅 " .. Store.t("today.title", { done = done, total = total })
	for i, ui in rows do
		local r = list[i]
		ui.frame.Visible = r ~= nil
		if r then
			local text = Store.t(r.labelKey, r.labelArgs)
			if r.kind == "quest" then
				local q = profile.quests.list[i - 1]
				text ..= string.format(" (%d/%d)", math.min(q.progress, q.target), q.target)
			end
			ui.label.Text = text .. "  💎" .. r.reward
			ui.fill.Size = UDim2.fromScale(r.progress, 1)
			ui.fill.BackgroundColor3 = if r.done
				then Theme.textDim
				elseif r.ready then Theme.gold
				else Theme.good
			local st = ButtonState.evaluate({ done = r.done, locked = not r.ready and not r.done })
			ui.button.Text = st.glyph
				.. " "
				.. (if r.done then Store.t("quest.claimed") else Store.t("quest.claim"))
			Make.applyState(ui.button, st)
		end
	end
end

function Today.init()
	Store.on("profile", render)
	Store.on("match", render)
	Store.on("lang", render)
	render()
end

return Today
