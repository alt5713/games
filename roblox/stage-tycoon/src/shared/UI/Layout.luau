--!strict
--[[
	화면 배치 규칙 (품질 Phase 3). 큰 틀은 Scale 기반 UDim2 로 잡고, 너무 커지지 않게 픽셀 상한만 둔다.
	UI 코드(HudController 등)는 여기서 받은 값을 그대로 쓰고, UiLayout.spec 이 휴대폰~데스크톱에서
	화면 밖으로 넘치지 않는지·글자·터치 크기가 충분한지 검사한다.
]]

local TouchTarget = require(script.Parent.TouchTarget)

local Layout = {}

-- 모바일 가독성: UITextSizeConstraint 최소 글자 크기(px, UIScale 적용 전). 0.75 배율에서도 약 10.5px 이상.
Layout.MIN_TEXT = 14
Layout.BODY_TEXT = 18
Layout.TITLE_TEXT = 28

export type Box = {
	position: UDim2,
	size: UDim2,
	anchor: Vector2,
	maxSize: Vector2, -- UISizeConstraint.MaxSize (px)
}

-- 상단 HUD: 화면 폭의 92%, 최대 440px. 높이는 고정 줄 수(px)라 Offset 으로 둔다.
Layout.HUD_HEIGHT = 170
function Layout.hudTop(): Box
	return {
		position = UDim2.new(0.5, 0, 0, 8),
		size = UDim2.new(0.92, 0, 0, Layout.HUD_HEIGHT),
		anchor = Vector2.new(0.5, 0),
		maxSize = Vector2.new(440, Layout.HUD_HEIGHT),
	}
end

-- 튜토리얼 배너: HUD 바로 아래, 같은 폭
Layout.BANNER_HEIGHT = 72
function Layout.tutorialBanner(): Box
	return {
		position = UDim2.new(0.5, 0, 0, Layout.HUD_HEIGHT + 16),
		size = UDim2.new(0.92, 0, 0, Layout.BANNER_HEIGHT),
		anchor = Vector2.new(0.5, 0),
		maxSize = Vector2.new(440, Layout.BANNER_HEIGHT),
	}
end

-- 알림(토스트): 오른쪽 위. 좁은 화면에서는 HUD 아래로 내려 겹치지 않게 한다.
function Layout.toasts(viewportX: number, scale: number): Box
	local narrow = viewportX / scale < 900
	return {
		position = if narrow
			then UDim2.new(0.5, 0, 0, Layout.HUD_HEIGHT + Layout.BANNER_HEIGHT + 28)
			else UDim2.new(1, -8, 0, 8),
		size = UDim2.new(if narrow then 0.92 else 0.3, 0, 0, 300),
		anchor = if narrow then Vector2.new(0.5, 0) else Vector2.new(1, 0),
		maxSize = Vector2.new(360, 300),
	}
end

-- 모달 패널: 화면의 90% × 78%, 최대 720×560
function Layout.panel(): Box
	return {
		position = UDim2.fromScale(0.5, 0.47),
		size = UDim2.fromScale(0.9, 0.78),
		anchor = Vector2.new(0.5, 0.5),
		maxSize = Vector2.new(720, 560),
	}
end

-- 실제 픽셀 크기 계산(UIScale 적용 전 좌표계). 테스트·디버그용.
function Layout.resolve(box: Box, viewport: Vector2, scale: number): Vector2
	local logical = viewport / scale
	local width = box.size.X.Scale * logical.X + box.size.X.Offset
	local height = box.size.Y.Scale * logical.Y + box.size.Y.Offset
	return Vector2.new(math.min(width, box.maxSize.X), math.min(height, box.maxSize.Y))
end

-- 상자가 화면 안에 들어가는지 (가로 기준, 가운데 정렬 가정)
function Layout.fits(box: Box, viewport: Vector2): boolean
	local scale = TouchTarget.scaleFor(viewport)
	local size = Layout.resolve(box, viewport, scale)
	return size.X <= viewport.X / scale and size.Y <= viewport.Y / scale
end

return Layout
