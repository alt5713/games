--!strict
--[[
	행동 버튼 상태 표시(품질 Phase 2). 터치 버튼(TouchControls)과 PC·게임패드용 작은 행동 줄이 같은 규칙을 쓴다.
	규칙은 Shared/Game/Feel.actionState(테스트됨): 가능(원래 색) / 기력 부족(노랑 테두리 + "기력 부족") /
	없음(회색 + "기력 없음"·"물약 없음") / 쿨다운(회색 + 남은 초) / 막힘(회색 + "잠깐!"). 색만이 아니라 글자도 바뀐다.
	10Hz 로만 다시 칠한다(Heartbeat 마다 하지 않음).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Input = require(script.Parent.Input)
local Make = require(script.Parent.Parent.UI.Make)
local Theme = require(script.Parent.Parent.UI.Theme)

local Shared = ReplicatedStorage.Shared
local FeelConfig = require(Shared.Game.Config.Feel)
local FeelLogic = require(Shared.Game.Feel)
local Strings = require(Shared.Game.Locale.Strings)
local Throttle = require(Shared.Engine.Util.Throttle)

local ActionBar = {}

local player = Players.LocalPlayer

export type Painted = { button: TextButton | TextLabel, name: string, base: string, stroke: Color3? }

local registered: { Painted } = {}

local KEY_HINT: { [string]: string } = {
	roll = "Space",
	parry = "Q",
	heavy = "F",
	flask = "R",
	guard = "Shift",
}
local BAR_ORDER = { "light", "roll", "guard", "parry", "heavy", "flask" }

local function color(name: string?): Color3?
	local value = name and (Theme :: any)[name]
	return if typeof(value) == "Color3" then value else nil
end

-- 지금 서버 상태(LC_*)와 클라이언트 후딜 예측
function ActionBar.context(): FeelLogic.ActionContext
	return {
		state = (player:GetAttribute("LC_State") :: string?) or "idle",
		stamina = (player:GetAttribute("LC_Stamina") :: number?) or 0,
		flasks = (player:GetAttribute("LC_Flasks") :: number?) or 0,
		now = os.clock(),
		busyUntil = Input.busyUntil(),
	}
end

-- 버튼 하나를 상태에 맞게 칠한다. base: 원래 글자
function ActionBar.paint(p: Painted, ctx: FeelLogic.ActionContext)
	local result = FeelLogic.actionState(p.name, ctx)
	local style = FeelConfig.BUTTON[result.status] or FeelConfig.BUTTON.ready
	local key, args = FeelLogic.describe(p.name, result)
	local text = if key then Strings.format(key, args) else p.base
	if p.button.Text ~= text then
		p.button.Text = text
	end
	p.button.BackgroundColor3 = color(style.color) or Theme.BG
	local stroke = p.button:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = color(style.stroke) or p.stroke or stroke.Color
	end
	p.button:SetAttribute("LC_Status", result.status)
end

function ActionBar.register(button: TextButton | TextLabel, name: string, base: string)
	local stroke = button:FindFirstChildOfClass("UIStroke")
	table.insert(registered, { button = button, name = name, base = base, stroke = stroke and stroke.Color })
end

function ActionBar.clear()
	registered = {}
end

-- PC·게임패드: 오른쪽 아래 작은 행동 줄(키 + 이름, 상태 색). 터치 기기에서는 TouchControls 가 대신한다.
function ActionBar.mount(screen: ScreenGui)
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		return
	end
	local frame = Make.new("Frame", {
		Name = "ActionBar",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -16, 1, -16),
		Size = UDim2.fromScale(0.42, 0.07),
		BackgroundTransparency = 1,
		Parent = screen,
	}, { Make.list(6, true) })
	Make.new(
		"UISizeConstraint",
		{ MinSize = Vector2.new(360, 44), MaxSize = Vector2.new(620, 60), Parent = frame }
	)
	for i, name in BAR_ORDER do
		local hint = if name == "light" then Strings.get("key.click") else KEY_HINT[name]
		local base = ("%s · %s"):format(hint or "", Strings.get("input." .. name))
		local cell = Make.label(base, {
			Name = name,
			LayoutOrder = i,
			Size = UDim2.new(1 / #BAR_ORDER, -6, 1, 0),
			BackgroundTransparency = 0.25,
			BackgroundColor3 = Theme.BG,
			TextColor3 = Theme.TEXT,
			Parent = frame,
		})
		Make.corner(10).Parent = cell
		Make.stroke(Theme.ROW, 2).Parent = cell
		ActionBar.register(cell, name, base)
	end
end

function ActionBar.repaint()
	local ctx = ActionBar.context()
	for _, p in registered do
		if p.button.Parent then
			ActionBar.paint(p, ctx)
		end
	end
end

function ActionBar.start()
	local throttle = Throttle.new(10)
	RunService.Heartbeat:Connect(function(dt: number)
		if Throttle.tick(throttle, dt) then
			ActionBar.repaint()
		end
	end)
end

return ActionBar
