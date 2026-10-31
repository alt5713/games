--!strict
--[[
	퀘스트 창 (품질 Phase 5)
	  - 오늘의 퀘스트 3개: 진행 막대 + 보상 + 받기 버튼(서버 ClaimQuest 가 다시 확인)
	  - 오래 놀면 받는 보너스(세션 목표): 남은 시간·보상·완료 표시 (자동 지급)
	  - 복귀 안내 창: 쉬었던 시간, 받은 팬, 오프라인 규칙(생산량 25% · 최대 8시간)과 상한 도달 여부
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Format = require(ReplicatedStorage.Shared.Economy.Format)
local Remotes = require(ReplicatedStorage.Shared.Net.Remotes)

local Components = require(script.Parent.Parent.UI.Components)
local Theme = require(script.Parent.Parent.UI.Theme)
local HudController = require(script.Parent.HudController)
local StateController = require(script.Parent.StateController)

local QuestController = {}

local t = StateController.t

local function progressBar(parent: Instance, fill: number, color: Color3, text: string)
	local back = Components.create("Frame", {
		Position = UDim2.new(0, 0, 1, -26),
		Size = UDim2.new(1, -150, 0, 22),
		BackgroundColor3 = Theme.Background,
		ZIndex = 12,
		Parent = parent,
	}, { Components.corner(UDim.new(0, 6)) })
	Components.create("Frame", {
		Size = UDim2.fromScale(math.clamp(fill, 0, 1), 1),
		BackgroundColor3 = color,
		ZIndex = 13,
		Parent = back,
	}, { Components.corner(UDim.new(0, 6)) })
	Components.label({
		Text = text,
		Size = UDim2.fromScale(1, 1),
		Font = Theme.FontBody,
		MaxTextSize = 16,
		ZIndex = 14,
		Parent = back,
	})
end

local function sectionTitle(parent: Instance, text: string, order: number)
	Components.label({
		Text = text,
		Size = UDim2.new(1, 0, 0, 32),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.Accent,
		LayoutOrder = order,
		ZIndex = 11,
		Parent = parent,
	})
end

local function buildOfflineModal(screen: ScreenGui)
	local panel = Components.panel(screen, t("ui.offline_title"), t("ui.close"))
	-- 다른 창(자동으로 열린 출석 창 등)을 닫지 않고 그 위에 겹쳐 뜬다. 닫으면 아래 창이 그대로 보인다.
	panel.frame.ZIndex = 20
	panel.open = function()
		panel.frame.Visible = true
	end
	panel.close = function()
		panel.frame.Visible = false
	end
	HudController.registerPanel("offline", panel)
	local body = Components.label({
		Size = UDim2.new(1, -8, 0, 150),
		Font = Theme.FontBody,
		LayoutOrder = 1,
		ZIndex = 11,
		Parent = panel.content,
	})
	local amount = Components.label({
		Size = UDim2.new(1, -8, 0, 44),
		TextColor3 = Theme.Warn,
		MaxTextSize = 34,
		LayoutOrder = 2,
		ZIndex = 11,
		Parent = panel.content,
	})
	local ok = Components.button(t("ui.ok"), function()
		panel.close()
	end, {
		Size = UDim2.new(1, -8, 0, Theme.TouchSize),
		LayoutOrder = 3,
		BackgroundColor3 = Theme.Good,
		ZIndex = 11,
	})
	ok.Parent = panel.content

	StateController.remote(Remotes.ToClient.OfflineReport).OnClientEvent:Connect(function(summary)
		if type(summary) ~= "table" or type(summary.amount) ~= "number" then
			return
		end
		local hours = summary.maxHours or 8
		local lines = {
			t("ui.offline_away", { time = Format.duration(summary.away or 0) }),
			t("ui.offline_rule", { rate = summary.ratePercent or 25, hours = hours }),
		}
		if summary.capped then
			table.insert(lines, t("ui.offline_capped", { hours = hours }))
		end
		body.Text = table.concat(lines, "\n")
		amount.Text = t("ui.offline", { amount = Format.short(summary.amount) })
		HudController.open("offline")
	end)
end

function QuestController.build(screen: ScreenGui)
	buildOfflineModal(screen)

	local panel = Components.panel(screen, t("ui.quests"), t("ui.close"))
	HudController.registerPanel("quests", panel)

	local function render()
		local snapshot = StateController.snapshot
		Components.clear(panel.content)
		local order = 0
		local function nextOrder(): number
			order += 1
			return order
		end

		sectionTitle(panel.content, t("ui.quests_daily"), nextOrder())
		for _, quest in snapshot.quests or {} do
			local row = Components.row(panel.content, 84, nextOrder())
			Components.padding(8).Parent = row
			Components.label({
				Text = t(quest.textKey, { target = quest.target }),
				Size = UDim2.new(1, -150, 0, 30),
				TextXAlignment = Enum.TextXAlignment.Left,
				ZIndex = 12,
				Parent = row,
			})
			progressBar(
				row,
				quest.progress / math.max(1, quest.target),
				if quest.complete then Theme.Good else Theme.Warn,
				t("ui.quest_progress", { progress = quest.progress, target = quest.target })
			)
			local label = if quest.claimed
				then t("ui.claimed")
				elseif quest.complete then t("ui.claim")
				else t("ui.quest_reward", { amount = Format.short(quest.reward) })
			local button = Components.button(label, function()
				StateController.send(Remotes.ToServer.ClaimQuest, quest.index)
			end, {
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, 0, 0.5, 0),
				Size = UDim2.fromOffset(140, Theme.TouchSize),
				ZIndex = 12,
			})
			Components.setEnabled(button, quest.complete and not quest.claimed, Theme.Good)
			button.Parent = row
		end

		sectionTitle(panel.content, t("ui.quests_session"), nextOrder())
		for _, goal in snapshot.sessionGoals or {} do
			local row = Components.row(panel.content, Theme.TouchSize, nextOrder())
			Components.padding(8).Parent = row
			Components.label({
				Text = t(
					"ui.session_goal_row",
					{ minutes = goal.minutes, amount = Format.short(goal.reward) }
				),
				Size = UDim2.new(1, -150, 1, 0),
				Font = Theme.FontBody,
				TextXAlignment = Enum.TextXAlignment.Left,
				ZIndex = 12,
				Parent = row,
			})
			Components.label({
				Text = if goal.done
					then t("ui.done")
					else t("ui.session_goal_left", { time = Format.duration(goal.remaining) }),
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.fromScale(1, 0),
				Size = UDim2.new(0, 140, 1, 0),
				TextColor3 = if goal.done then Theme.Good else Theme.TextDim,
				ZIndex = 12,
				Parent = row,
			})
		end
	end

	-- 열려 있을 때만 다시 그린다(세션 목표 남은 시간이 매초 바뀜).
	StateController.changed:Connect(function()
		if panel.isOpen() then
			render()
		end
	end)
	local baseOpen = panel.open
	panel.open = function()
		render()
		baseOpen()
	end
end

return QuestController
