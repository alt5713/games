--!strict
--[[
	화면 규칙(순수): 모바일 가독성·터치 크기·Scale 배치 판정. 클라이언트 UI/Layout 이 이 값을 그대로 쓰고,
	스모크·UiRules.spec 이 실제 UI 트리를 이 규칙으로 검사한다.
	  - 터치: 손가락으로 누르는 것은 화면에서 TOUCH_MIN(48px) 이상(가장 작게 줄였을 때도)
	  - 글자: TextScaled 글자도 TEXT_MIN(14px) 아래로 줄지 않는다(UITextSizeConstraint.MinTextSize)
	  - 배치: 화면 맨 위 묶음은 Scale 위치(UDim2.fromScale)로 놓아 화면 비율이 달라도 자리가 같다.
	          누르는 버튼 크기만 픽셀 최소값을 둔다(손가락 크기는 화면 비율과 무관하므로).
	resolve 는 부모 사슬의 UDim2·UISizeConstraint·UIScale 로 실제 픽셀 크기를 계산한다(Lune 에는 화면 배치가 없어서).
]]

local UiRules = {}

UiRules.TOUCH_MIN = 48 -- 화면에서 보이는 최소 터치 크기(px)
UiRules.TEXT_MIN = 14 -- 최소 글자 크기(px)
UiRules.TEXT_MAX = 28
UiRules.BUTTON = 56 -- 기준 버튼 높이(UIScale 1 기준)
UiRules.MIN_SCALE = 0.86 -- 56 × 0.86 = 48.2 ≥ 48
UiRules.MAX_SCALE = 1.2
UiRules.REFERENCE_HEIGHT = 640
UiRules.COMPACT_HEIGHT = 520
-- 검사용 대표 화면(가장 작은 폰 가로, 일반 폰 가로, 태블릿, PC)
UiRules.TEST_VIEWPORTS = table.freeze({
	{ name = "phone_small", x = 640, y = 360 },
	{ name = "phone", x = 844, y = 390 },
	{ name = "tablet", x = 1024, y = 768 },
	{ name = "desktop", x = 1920, y = 1080 },
})

export type Vec = { x: number, y: number }

function UiRules.scaleFor(viewportY: number): number
	return math.clamp(viewportY / UiRules.REFERENCE_HEIGHT, UiRules.MIN_SCALE, UiRules.MAX_SCALE)
end

function UiRules.compact(viewportY: number): boolean
	return viewportY < UiRules.COMPACT_HEIGHT
end

-- 오프셋 크기 버튼이 가장 작게 줄였을 때도 TOUCH_MIN 이상인지(Scale 축은 resolve 로 따로 검사)
function UiRules.offsetTouchOk(offsetX: number, offsetY: number, scaleX: number, scaleY: number): boolean
	local okX = scaleX > 0 or offsetX * UiRules.MIN_SCALE >= UiRules.TOUCH_MIN - 1e-6
	local okY = scaleY > 0 or offsetY * UiRules.MIN_SCALE >= UiRules.TOUCH_MIN - 1e-6
	return okX and okY
end

-- 실제 픽셀 크기 기준
function UiRules.touchOk(pixels: Vec): boolean
	return pixels.x >= UiRules.TOUCH_MIN - 1e-6 and pixels.y >= UiRules.TOUCH_MIN - 1e-6
end

function UiRules.textOk(minTextSize: number?, textScaled: boolean, textSize: number?): boolean
	if textScaled then
		return (minTextSize or 1) >= UiRules.TEXT_MIN
	end
	return (textSize or 0) >= UiRules.TEXT_MIN
end

-- 화면 맨 위 묶음의 위치가 Scale 로만 정해졌는지(오프셋 0)
function UiRules.isScalePosition(offsetX: number, offsetY: number): boolean
	return offsetX == 0 and offsetY == 0
end

export type Node = {
	size: { sx: number, ox: number, sy: number, oy: number },
	minSize: Vec?, -- UISizeConstraint
	maxSize: Vec?,
	scale: number?, -- UIScale(이 요소와 자식 모두에 곱해짐)
	cell: { sx: number, ox: number, sy: number, oy: number }?, -- 부모가 UIGridLayout 이면 그 CellSize
	padding: Vec?, -- 이 요소의 UIPadding 합(좌+우, 위+아래): 자식이 쓸 수 있는 공간이 그만큼 준다
}

--[[
	chain: 화면 바로 아래 요소부터 대상까지(순서대로). viewport: 화면 크기.
	반환: 대상의 실제 픽셀 크기(UIScale 반영).
	Roblox 규칙: 크기 = 부모 크기 × Scale + Offset → UISizeConstraint 로 자르기 → UIScale 로 그리기 배율.
	UIScale 은 자식의 배치 크기를 바꾸지 않고 그림만 키운다 → 화면 픽셀 = 배치 크기 × 누적 배율.
]]
function UiRules.resolve(chain: { Node }, viewport: Vec): Vec
	local parent = { x = viewport.x, y = viewport.y }
	local accumulated = 1
	for index, node in chain do
		local s = node.cell or node.size
		local x = parent.x * s.sx + s.ox
		local y = parent.y * s.sy + s.oy
		if node.minSize then
			x = math.max(x, node.minSize.x)
			y = math.max(y, node.minSize.y)
		end
		if node.maxSize then
			x = math.min(x, node.maxSize.x)
			y = math.min(y, node.maxSize.y)
		end
		accumulated *= node.scale or 1
		local own = { x = x, y = y }
		parent = own
		if node.padding then
			parent = { x = math.max(0, x - node.padding.x), y = math.max(0, y - node.padding.y) }
		end
		if index == #chain then
			return { x = own.x * accumulated, y = own.y * accumulated }
		end
	end
	return { x = parent.x * accumulated, y = parent.y * accumulated }
end

return table.freeze(UiRules)
