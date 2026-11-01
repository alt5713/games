--!strict
--[[
	결투(동의 구역 PvP) 화면.
	  - 결투장 안에 서 있으면 오른쪽에 작은 패널: 결투 받기 켜기/끄기, 같은 결투장 안의 다른 사람에게 "신청"
	  - 신청을 받으면 화면 위에 카드: 수락 / 거절(10초 뒤 자동 거절)
	  - 카운트다운·결투 시작·끝 알림
	신청·수락은 서버가 모든 조건(동의·결투장 안·신규 유저 보호·레벨 차)을 다시 확인한다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Make = require(script.Parent.Parent.UI.Make)
local Net = require(script.Parent.Parent.Net)
local Store = require(script.Parent.Parent.Store)
local Theme = require(script.Parent.Parent.UI.Theme)

local Shared = ReplicatedStorage.Shared
local Layout = require(Shared.Game.Layout)
local Strings = require(Shared.Game.Locale.Strings)
local Throttle = require(Shared.Engine.Util.Throttle)

local DuelPanel = {}

local player = Players.LocalPlayer
local panel: Frame
local list: Frame
local toggle: TextButton
local card: Frame
local cardLabel: TextLabel
local pendingFrom: number? = nil
local cardToken = 0
local lastKey = ""

local function positionOf(p: Player): Vector3?
	local char = p.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	return if root then root.Position else nil
end

local function inRing(p: Player): boolean
	local pos = positionOf(p)
	return pos ~= nil and Layout.inDuelRing(pos.X, pos.Z)
end

function DuelPanel.mount(screen: ScreenGui)
	panel = Make.new("Frame", {
		Name = "DuelPanel",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -16, 0.45, 0),
		Size = UDim2.fromScale(0.24, 0.42),
		BackgroundColor3 = Theme.PANEL,
		BackgroundTransparency = 0.1,
		Visible = false,
		Parent = screen,
	}, { Make.corner(14), Make.padding(8) })
	Make.constrain(panel, 220, 220, 300, 320)
	Make.label(Strings.get("ui.duel"), { Size = UDim2.new(1, 0, 0, 26), Parent = panel })
	toggle = Make.button(Strings.get("ui.pvp_on"), Theme.BLUE, function()
		local state = Store.state
		local enabled = state ~= nil and state.pvp ~= nil and state.pvp.enabled == true
		Net.send("SetPvp", not enabled)
	end, { Position = UDim2.fromOffset(0, 30), Size = UDim2.new(1, 0, 0, 48), Parent = panel })
	list = Make.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 84),
		Size = UDim2.new(1, 0, 1, -84),
		Parent = panel,
	}, { Make.list(4) })

	card = Make.new("Frame", {
		Name = "DuelCard",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 70),
		Size = UDim2.fromScale(0.4, 0.22),
		BackgroundColor3 = Theme.PANEL,
		Visible = false,
		ZIndex = 5,
		Parent = screen,
	}, { Make.corner(14), Make.padding(8) })
	Make.constrain(card, 300, 120, 440, 150)
	cardLabel = Make.label("", { Size = UDim2.new(1, 0, 0, 40), ZIndex = 6, Parent = card })
	Make.button(Strings.get("ui.accept"), Theme.GOOD, function()
		if pendingFrom then
			Net.send("DuelRespond", pendingFrom, true)
		end
		card.Visible = false
		pendingFrom = nil
	end, {
		Position = UDim2.new(0, 0, 1, -52),
		Size = UDim2.new(0.48, 0, 0, 52),
		ZIndex = 6,
		Parent = card,
	})
	Make.button(Strings.get("ui.decline"), Theme.DISABLED, function()
		if pendingFrom then
			Net.send("DuelRespond", pendingFrom, false)
		end
		card.Visible = false
		pendingFrom = nil
	end, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 1, -52),
		Size = UDim2.new(0.48, 0, 0, 52),
		ZIndex = 6,
		Parent = card,
	})
end

local function refresh()
	local mine = inRing(player)
	panel.Visible = mine
	if not mine then
		lastKey = ""
		return
	end
	local state = Store.state
	local pvp = if state then state.pvp else nil
	local enabled = pvp ~= nil and pvp.enabled == true
	toggle.Text = Strings.get(if enabled then "ui.pvp_off" else "ui.pvp_on")
	local others = {}
	for _, other in Players:GetPlayers() do
		if other ~= player and inRing(other) then
			table.insert(others, other)
		end
	end
	local key = tostring(enabled)
	for _, other in others do
		key ..= ":" .. other.UserId
	end
	if key == lastKey then
		return
	end
	lastKey = key
	Make.clear(list)
	if pvp and not pvp.canEnable then
		Make.label(Strings.get("err.pvp_" .. tostring(pvp.reason)), {
			Size = UDim2.new(1, 0, 0, 40),
			TextColor3 = Theme.SUB,
			Parent = list,
		})
	end
	for i, other in others do
		Make.button(Strings.format("ui.duel_request", { name = other.DisplayName }), Theme.ACCENT, function()
			Net.send("DuelRequest", other.UserId)
		end, { Size = UDim2.new(1, 0, 0, 48), LayoutOrder = i, Parent = list })
	end
end

function DuelPanel.onDuel(data: { [string]: any })
	local kind = data.kind
	if kind == "request" then
		pendingFrom = data.from
		cardToken += 1
		local token = cardToken
		cardLabel.Text = Strings.format("ui.duel_incoming", { name = data.name or "?" })
		card.Visible = true
		task.delay(10, function()
			if token == cardToken then
				card.Visible = false
				pendingFrom = nil
			end
		end)
	elseif kind == "expired" then
		card.Visible = false
		pendingFrom = nil
	end
end

function DuelPanel.start()
	local throttle = Throttle.new(1 / 0.3)
	RunService.Heartbeat:Connect(function(dt: number)
		if Throttle.tick(throttle, dt) then
			refresh()
		end
	end)
	Store.subscribe("state", function()
		lastKey = ""
	end)
end

return DuelPanel
