--!strict
--[[
	모바일 터치 크기·화면 비율 맞춤. 기준 값과 판정은 Game/Ui/UiRules(순수, UiRules.spec)에 있다.
	  - 손가락으로 누르는 버튼은 화면에서 최소 48px(UiRules.TOUCH_MIN) 이상이어야 한다.
	    작은 화면에서는 UIScale 로 최대 MIN_SCALE(0.86)까지 줄이므로 기준 크기는 BUTTON(56) 으로 잡는다(56 × 0.86 ≈ 48).
	  - 글자는 UiRules.TEXT_MIN(14px) 아래로 줄지 않는다(UI/Make 의 UITextSizeConstraint).
	  - 세로가 짧은 화면(폰 가로 모드)은 compact: 왼쪽 메뉴를 2줄 격자로 바꾼다.
	  - 화면 맨 위 묶음은 Scale 위치(UDim2.fromScale)로 놓는다(스모크가 검사).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiRules = require(ReplicatedStorage.Shared.Game.Ui.UiRules)

local Layout = {}

Layout.TOUCH_MIN = UiRules.TOUCH_MIN -- 화면에서 보이는 최소 터치 크기(px)
Layout.TEXT_MIN = UiRules.TEXT_MIN
Layout.BUTTON = UiRules.BUTTON -- 기준 버튼 높이(px, UIScale 1 기준)
Layout.MIN_SCALE = UiRules.MIN_SCALE
Layout.MAX_SCALE = UiRules.MAX_SCALE
Layout.REFERENCE_HEIGHT = UiRules.REFERENCE_HEIGHT
Layout.COMPACT_HEIGHT = UiRules.COMPACT_HEIGHT

function Layout.scaleFor(viewport: Vector2): number
	return UiRules.scaleFor(viewport.Y)
end

function Layout.compact(viewport: Vector2): boolean
	return UiRules.compact(viewport.Y)
end

-- 가장 작게 줄였을 때도 TOUCH_MIN 이상인지(오프셋 크기 기준, 비율 크기는 부모를 따르므로 제외)
function Layout.touchOk(size: UDim2): boolean
	return UiRules.offsetTouchOk(size.X.Offset, size.Y.Offset, size.X.Scale, size.Y.Scale)
end

local scales: { UIScale } = {}
local listeners: { (Vector2) -> () } = {}
local lastViewport = Vector2.new(1280, 720)

-- 화면 맨 위 요소에 UIScale 을 붙인다(ScreenGui 자체가 아니라 각 묶음에). 반환: 같은 요소
function Layout.scaled<T>(guiObject: T): T
	local scale = Instance.new("UIScale")
	scale.Scale = Layout.scaleFor(lastViewport)
	scale.Parent = guiObject :: any
	table.insert(scales, scale)
	return guiObject
end

-- 화면 크기가 바뀔 때 부른다(Main.client 가 카메라 ViewportSize 를 연결)
function Layout.update(viewport: Vector2)
	lastViewport = viewport
	local value = Layout.scaleFor(viewport)
	for _, scale in scales do
		scale.Scale = value
	end
	for _, fn in listeners do
		task.spawn(fn, viewport)
	end
end

function Layout.current(): Vector2
	return lastViewport
end

function Layout.onChanged(fn: (Vector2) -> ())
	table.insert(listeners, fn)
	task.spawn(fn, lastViewport)
end

return Layout
