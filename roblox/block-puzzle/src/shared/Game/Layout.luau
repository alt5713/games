--!strict
--[[
	모바일(터치) 작업대 화면 배치 계산 — 픽셀 숫자만 다루는 순수 함수라 Lune 으로 테스트한다(tests/layout.spec.luau).
	클라이언트 Builder 가 결과를 UDim2.fromOffset 으로 그대로 쓴다.

	규칙(예시 수치, 기기 테스트 후 조정)
	  - 자주 누르는 4개(놓기·빼기·돌리기·눕히기)는 엄지가 닿는 오른쪽 아래 2×2, 한 변 PRIMARY_MIN(64px) 이상
	  - 나머지 버튼은 SECONDARY_MIN(48px, 터치 권장 최소) 이상
	  - 위층/아래층은 2×2 왼쪽 세로 줄, 되돌리기·힌트는 2×2 위 가로 줄
	  - 시점·위에서·처음부터·건너뛰기·나가기는 "더보기(⋯)" 패널(위 가운데 3×2)에 모은다(작은 화면에서도 겹치지 않게)
	  - 가로 화면: 조각 트레이는 왼쪽 아래. 세로 화면: 트레이는 맨 아래 전체 폭, 버튼 묶음은 그 위
	  - 넓이·높이는 ScreenGui 좌표(상단 바를 뺀 영역, Builder.relayout 이 root.AbsoluteSize 로 잰다)
	  - 맨 위 TOP_INSET(정보 줄·노치 여유)과 가장자리 MARGIN 은 비운다
]]

local Layout = {}

Layout.PRIMARY_MIN = 64
Layout.PRIMARY_MAX = 96
Layout.SECONDARY_MIN = 48
Layout.SECONDARY_MAX = 64
Layout.TRAY_CELL_MIN_W = 86
Layout.TRAY_CELL_MIN_H = 96
Layout.GAP = 8
Layout.MARGIN = 12
Layout.TOP_INSET = 44

export type Rect = { x: number, y: number, w: number, h: number }

export type TouchLayout = {
	portrait: boolean,
	primary: number,
	secondary: number,
	trayCell: { w: number, h: number },
	buttons: { [string]: Rect }, -- 늘 보이는 버튼
	more: { [string]: Rect }, -- 더보기 패널 안 버튼(패널이 열렸을 때)
	morePanel: Rect,
	tray: Rect,
	info: Rect,
}

Layout.PRIMARY_KEYS = table.freeze({ "place", "remove", "rotate", "tilt" })
Layout.MORE_KEYS = table.freeze({ "cam_left", "cam_right", "top_view", "reset", "skip", "leave" })

local function rect(x: number, y: number, w: number, h: number): Rect
	return { x = math.floor(x), y = math.floor(y), w = math.floor(w), h = math.floor(h) }
end

function Layout.touch(width: number, height: number): TouchLayout
	local gap, margin = Layout.GAP, Layout.MARGIN
	local short = math.min(width, height)
	local primary = math.clamp(math.floor(short * 0.19), Layout.PRIMARY_MIN, Layout.PRIMARY_MAX)
	local secondary = math.clamp(math.floor(short * 0.13), Layout.SECONDARY_MIN, Layout.SECONDARY_MAX)
	local portrait = height > width
	local trayCell = {
		w = math.max(Layout.TRAY_CELL_MIN_W, math.floor(secondary * 1.8)),
		h = math.max(Layout.TRAY_CELL_MIN_H, math.floor(secondary * 2)),
	}
	local trayHeight = trayCell.h + 12

	local clusterW = 2 * primary + gap
	local clusterH = 2 * primary + gap
	local bottom = height - margin
	if portrait then
		-- 세로: 트레이가 맨 아래 전체 폭, 버튼 묶음은 그 위
		bottom = height - margin - trayHeight - gap
	end
	local x0 = width - margin - clusterW
	local y0 = bottom - clusterH

	local buttons: { [string]: Rect } = {}
	buttons.tilt = rect(x0, y0, primary, primary)
	buttons.rotate = rect(x0 + primary + gap, y0, primary, primary)
	buttons.remove = rect(x0, y0 + primary + gap, primary, primary)
	buttons.place = rect(x0 + primary + gap, y0 + primary + gap, primary, primary)

	local columnX = x0 - gap - secondary
	local middle = y0 + clusterH / 2
	buttons.up = rect(columnX, middle - gap / 2 - secondary, secondary, secondary)
	buttons.down = rect(columnX, middle + gap / 2, secondary, secondary)

	local rowY = y0 - gap - secondary
	local half = (clusterW - gap) / 2
	buttons.undo = rect(x0, rowY, half, secondary)
	buttons.hint = rect(x0 + half + gap, rowY, half, secondary)

	local moreW = math.floor(secondary * 1.6)
	buttons.more = rect(width - margin - moreW, Layout.TOP_INSET, moreW, secondary)

	-- 더보기 패널: 3열 × 2줄, 화면 위 가운데(상단 정보 줄 위에 잠깐 겹쳐 뜸, 버튼 묶음은 가리지 않음)
	local cellW = math.floor(secondary * 2)
	local panelW = 3 * cellW + 4 * gap
	local panelH = 2 * secondary + 3 * gap
	local panelX = math.max(margin, math.floor((width - panelW) / 2))
	local panelY = Layout.TOP_INSET + secondary + gap
	local morePanel = rect(panelX, panelY, panelW, panelH)
	local more: { [string]: Rect } = {}
	for index, key in Layout.MORE_KEYS do
		local col = (index - 1) % 3
		local row = (index - 1) // 3
		more[key] =
			rect(panelX + gap + col * (cellW + gap), panelY + gap + row * (secondary + gap), cellW, secondary)
	end

	local tray
	if portrait then
		tray = rect(margin, height - margin - trayHeight, width - 2 * margin, trayHeight)
	else
		tray = rect(margin, height - margin - trayHeight, columnX - gap - margin, trayHeight)
	end
	local info = rect(margin, Layout.TOP_INSET, buttons.more.x - gap - margin, 40)

	return {
		portrait = portrait,
		primary = primary,
		secondary = secondary,
		trayCell = trayCell,
		buttons = buttons,
		more = more,
		morePanel = morePanel,
		tray = tray,
		info = info,
	}
end

function Layout.overlaps(a: Rect, b: Rect): boolean
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

function Layout.inside(r: Rect, width: number, height: number): boolean
	return r.x >= 0 and r.y >= 0 and r.x + r.w <= width and r.y + r.h <= height
end

return Layout
