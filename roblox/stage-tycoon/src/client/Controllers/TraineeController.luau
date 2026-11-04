--!strict
--[[
	연습생 창: 보유 연습생 목록(라인업 선택), 팬 뽑기 버튼, 팬 뽑기 확률표(공개).
	라인업 변경은 SetLineup 요청으로 보내고 서버가 검증한다.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalog = require(ReplicatedStorage.Shared.Trainees.Catalog)
local Format = require(ReplicatedStorage.Shared.Economy.Format)
local HudModel = require(ReplicatedStorage.Shared.UI.HudModel)
local OddsView = require(ReplicatedStorage.Shared.Trainees.OddsView)
local Remotes = require(ReplicatedStorage.Shared.Net.Remotes)
local Show = require(ReplicatedStorage.Shared.Performance.Show)

local Components = require(script.Parent.Parent.UI.Components)
local Theme = require(script.Parent.Parent.UI.Theme)
local HudController = require(script.Parent.HudController)
local StateController = require(script.Parent.StateController)

local TraineeController = {}

local t = StateController.t

function TraineeController.build(screen: ScreenGui)
	local panel = Components.panel(screen, t("ui.trainees"), t("ui.close"))
	HudController.registerPanel("trainees", panel)

	local drawButton: TextButton? = nil

	-- 뽑기 버튼 글자·상태만 갱신 (팬이 매초 바뀌어도 창 전체를 다시 만들지 않는다)
	local function updateDrawButton(snapshot: { [string]: any })
		local button = drawButton
		if button == nil or button.Parent == nil then
			return
		end
		local drawState = HudModel.actionState(snapshot, "draw", StateController.language)
		local drawLabel = t("ui.draw", { cost = Format.short(snapshot.drawCost or 0) })
		button.Text = if drawState.enabled then drawLabel else ("%s · %s"):format(drawLabel, drawState.text)
		Components.setEnabled(button, drawState.enabled)
	end

	local function render()
		local snapshot = StateController.snapshot
		local trainees = snapshot.trainees or {}
		local lineup = snapshot.lineup or {}
		local inLineup = {}
		for _, id in lineup do
			inLineup[id] = true
		end

		Components.clear(panel.content)
		local order = 0
		local function nextOrder(): number
			order += 1
			return order
		end

		local created = Components.button(
			t("ui.draw", { cost = Format.short(snapshot.drawCost or 0) }),
			function()
				StateController.send(Remotes.ToServer.DrawTrainee)
			end,
			{
				Size = UDim2.new(1, -8, 0, Theme.TouchSize),
				LayoutOrder = nextOrder(),
				ZIndex = 11,
			}
		)
		created.Parent = panel.content
		drawButton = created
		updateDrawButton(snapshot)

		Components.label({
			Text = ("%s · %s"):format(
				t("ui.lineup", { count = #lineup, max = Show.LINEUP_MAX }),
				t("ui.power", { value = Format.rate(snapshot.lineupPower or 0) })
			),
			Size = UDim2.new(1, 0, 0, 30),
			LayoutOrder = nextOrder(),
			ZIndex = 11,
			Parent = panel.content,
		})

		for _, trainee in Catalog.list do
			local entry = trainees[trainee.id]
			if entry then
				local row = Components.row(panel.content, Theme.TouchSize + 8, nextOrder())
				Components.padding(6).Parent = row
				Components.label({
					Text = ("%s · %s · %s"):format(
						t(trainee.nameKey),
						t("r." .. trainee.rarity),
						t("ui.level", { level = entry.level })
					),
					Size = UDim2.new(1, -130, 1, 0),
					TextXAlignment = Enum.TextXAlignment.Left,
					TextColor3 = Theme.RarityColor[trainee.rarity],
					ZIndex = 12,
					Parent = row,
				})
				local selected = inLineup[trainee.id] == true
				local toggleButton = Components.button(if selected then "✓" else "+", function()
					local nextLineup = table.clone(lineup)
					local index = table.find(nextLineup, trainee.id)
					if index then
						table.remove(nextLineup, index)
					elseif #nextLineup < Show.LINEUP_MAX then
						table.insert(nextLineup, trainee.id)
					else
						return
					end
					StateController.send(Remotes.ToServer.SetLineup, nextLineup)
				end, {
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, 0, 0.5, 0),
					Size = UDim2.fromOffset(120, Theme.TouchSize),
					BackgroundColor3 = if selected then Theme.Good else Theme.PanelLight,
					ZIndex = 12,
				})
				toggleButton.Parent = row
			end
		end

		Components.label({
			Text = ("%s · %s"):format(t("ui.odds_title"), t("ui.pool.standard")),
			Size = UDim2.new(1, 0, 0, 32),
			TextColor3 = Theme.Accent,
			TextXAlignment = Enum.TextXAlignment.Left,
			LayoutOrder = nextOrder(),
			ZIndex = 11,
			Parent = panel.content,
		})
		for _, row in OddsView.rows("standard", StateController.language) do
			local line = Components.row(panel.content, if row.isHeader then 34 else 28, nextOrder())
			line.BackgroundTransparency = if row.isHeader then 0 else 0.5
			Components.label({
				Text = ("%s%s"):format(if row.isHeader then "" else "   ", row.label),
				Size = UDim2.new(0.7, 0, 1, 0),
				TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = Theme.RarityColor[row.rarity] or Theme.Text,
				ZIndex = 12,
				Parent = line,
			})
			Components.label({
				Text = row.percent,
				Position = UDim2.fromScale(0.7, 0),
				Size = UDim2.new(0.3, -8, 1, 0),
				TextXAlignment = Enum.TextXAlignment.Right,
				ZIndex = 12,
				Parent = line,
			})
		end
	end

	-- 열려 있을 때만, 내용이 바뀌었을 때만 다시 그린다.
	local lastKey = ""
	StateController.changed:Connect(function(snapshot)
		if not panel.isOpen() then
			return
		end
		local parts = {
			table.concat(snapshot.lineup or {}, ","),
			tostring(snapshot.drawCost),
			tostring(snapshot.fans and snapshot.fans >= (snapshot.drawCost or 0)),
		}
		for id, entry in snapshot.trainees or {} do
			table.insert(parts, id .. entry.level)
		end
		table.sort(parts)
		local key = table.concat(parts, "|")
		if key ~= lastKey then
			lastKey = key
			render()
		else
			updateDrawButton(snapshot)
		end
	end)
	local baseOpen = panel.open
	panel.open = function()
		lastKey = ""
		render()
		baseOpen()
	end
end

return TraineeController
