--!strict
--[[
	모바일 터치 버튼(폴리싱 Phase 7). 배치는 Shared/UI/TouchLayout(헤드리스 테스트)이 정하고, 여기서는 그리기만 한다.
	  - 큰 "공격" 버튼(오른쪽 아래) + 둘레에 구르기(회피)·가드(누르고 있기)·쳐내기·강공격·물약·고정
	  - 화면 크기가 바뀌면(회전·창 크기) 다시 배치한다.
	  - 터치 기기에서만 보인다. 보스 예고 색과 같은 테두리(구르기 = 빨강 계열, 가드·쳐내기 = 노랑 계열)로 연결.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local ActionBar = require(script.Parent.ActionBar)
local Input = require(script.Parent.Input)
local Make = require(script.Parent.Parent.UI.Make)
local Theme = require(script.Parent.Parent.UI.Theme)

local Shared = ReplicatedStorage.Shared
local Strings = require(Shared.Game.Locale.Strings)
local Readability = require(Shared.UI.Readability)
local TouchLayout = require(Shared.UI.TouchLayout)

local TouchControls = {}

local container: Frame? = nil
local buttons: { [string]: TextButton } = {}

local STROKE: { [string]: Color3 } = {
	light = Theme.ACCENT,
	roll = Theme.RED,
	guard = Theme.YELLOW,
	parry = Theme.YELLOW,
	heavy = Theme.ACCENT,
	flask = Theme.STAMINA,
	lock = Theme.BLUE,
}

function TouchControls.enabled(): boolean
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

local function viewportSize(): Vector2
	local ok, size = pcall(function()
		local camera = workspace.CurrentCamera
		return if camera then camera.ViewportSize else nil
	end)
	return if ok and size and size.X > 0 then size else Vector2.new(812, 375)
end

local function place(width: number, height: number)
	local layout = TouchLayout.compute(width, height)
	for _, b in layout.buttons do
		local button = buttons[b.name]
		if button then
			button.Size = UDim2.fromOffset(b.size, b.size)
			button.Position = UDim2.fromOffset(b.x - b.size / 2, b.y - b.size / 2)
		end
	end
end

function TouchControls.mount(screen: ScreenGui, force: boolean?)
	buttons = {}
	if not force and not TouchControls.enabled() then
		container = nil
		return
	end
	local frame = Make.new("Frame", {
		Name = "TouchControls",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = screen,
	})
	container = frame
	for _, name in TouchLayout.NAMES do
		local button = Make.new("TextButton", {
			Name = name,
			Text = Strings.get("input." .. name),
			Font = Theme.FONT,
			TextScaled = true,
			TextColor3 = Theme.TEXT,
			BackgroundColor3 = Theme.BG,
			BackgroundTransparency = 0.35,
			AutoButtonColor = true,
			Parent = frame,
		}, { Make.corner(999), Make.stroke(STROKE[name], 3), Make.padding(8) })
		Make.new("UITextSizeConstraint", {
			MaxTextSize = if name == "light" then 30 else 20,
			MinTextSize = Readability.MIN_TEXT,
			Parent = button,
		})
		button.InputBegan:Connect(function(input: InputObject)
			if input.UserInputType == Enum.UserInputType.Touch then
				Input.handle(name, Enum.UserInputState.Begin)
			end
		end)
		button.InputEnded:Connect(function(input: InputObject)
			if input.UserInputType == Enum.UserInputType.Touch then
				Input.handle(name, Enum.UserInputState.End)
			end
		end)
		buttons[name] = button
		-- 가능/부족/쿨다운 상태를 색 + 글자로(ActionBar 가 10Hz 로 다시 칠함)
		ActionBar.register(button, name, Strings.get("input." .. name))
	end
	local size = viewportSize()
	place(size.X, size.Y)
end

function TouchControls.start()
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end
	pcall(function()
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			if container then
				local size = viewportSize()
				place(size.X, size.Y)
			end
		end)
	end)
end

return TouchControls
