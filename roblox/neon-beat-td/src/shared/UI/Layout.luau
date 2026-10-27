--!strict
-- 화면 크기·입력 방식에 따른 UI 배치 계산 (순수 함수, 테스트 대상).
-- 모바일: 터치 버튼 최소 48px, 작은 화면에서는 UI 를 축소하되 글자는 읽을 수 있게 하한을 둔다.

local Layout = {}

Layout.MIN_TOUCH = 48
Layout.TAP_BUTTON = 96 -- 비트 탭 버튼 (자주 누르는 버튼이라 크게)
Layout.REFERENCE = Vector2.new(1280, 720)
Layout.MIN_SCALE = 0.7
Layout.MAX_SCALE = 1.4

export type Hotbar = { buttonSize: number, spacing: number, totalWidth: number, rows: number, perRow: number }

-- 기준 해상도 대비 UI 배율 (사용자 글자 크기 설정 반영)
function Layout.scale(viewport: Vector2, textScale: number?): number
	local s = math.min(viewport.X / Layout.REFERENCE.X, viewport.Y / Layout.REFERENCE.Y)
	s *= textScale or 1
	return math.clamp(s, Layout.MIN_SCALE, Layout.MAX_SCALE)
end

-- 유닛 핫바: 화면 폭 안에 들어가도록 버튼 크기를 줄이되 터치 최소 크기 이하로는 줄이지 않고 2줄로 넘긴다
function Layout.hotbar(slotCount: number, viewportWidth: number, isTouch: boolean, uiScale: number): Hotbar
	local preferred = (if isTouch then 84 else 72)
	local spacing = 8
	local minSize = if isTouch then Layout.MIN_TOUCH / uiScale else 40
	local available = viewportWidth / uiScale - 32
	local size = math.min(preferred, (available - spacing * (slotCount - 1)) / slotCount)
	local perRow = slotCount
	if size < minSize then
		size = minSize
		perRow = math.max(1, math.floor((available + spacing) / (size + spacing)))
	end
	local rows = math.ceil(slotCount / perRow)
	local cols = math.min(perRow, slotCount)
	return {
		buttonSize = math.floor(size),
		spacing = spacing,
		totalWidth = math.floor(cols * size + (cols - 1) * spacing),
		rows = rows,
		perRow = perRow,
	}
end

-- 화면 비율로 레이아웃 모드 결정
function Layout.mode(viewport: Vector2, isTouch: boolean): "phone" | "tablet" | "desktop"
	if isTouch then
		return if math.min(viewport.X, viewport.Y) < 500 then "phone" else "tablet"
	end
	return "desktop"
end

return Layout
