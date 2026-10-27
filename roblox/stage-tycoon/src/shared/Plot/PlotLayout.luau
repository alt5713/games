--!strict
-- 플롯 배치 상수. 서버 정원(Game Settings > Places > Max Players)을 SLOT_COUNT 와 맞춘다.

local PlotLayout = {}

PlotLayout.SLOT_COUNT = 8
PlotLayout.PLOT_SIZE = 120
PlotLayout.GAP = 20
PlotLayout.COLUMNS = 4

function PlotLayout.slotPosition(slot: number): Vector3
	local index = slot - 1
	local col = index % PlotLayout.COLUMNS
	local row = index // PlotLayout.COLUMNS
	local step = PlotLayout.PLOT_SIZE + PlotLayout.GAP
	local offsetX = (PlotLayout.COLUMNS - 1) * step / 2
	return Vector3.new(col * step - offsetX, 0, row * step)
end

-- 리더보드 보드 위치: 첫째 줄과 둘째 줄 플롯 사이 통로 가운데
function PlotLayout.boardPosition(): Vector3
	return Vector3.new(0, 9, PlotLayout.PLOT_SIZE / 2 + PlotLayout.GAP / 2)
end

return PlotLayout
