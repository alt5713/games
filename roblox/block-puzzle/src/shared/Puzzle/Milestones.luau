--!strict
--[[
	판 진행 마일스톤(순수 함수) — "층 완성"(이 퍼즐의 줄 완성) 연출을 언제 보여 줄지 계산한다.
	목표 실루엣의 한 층(y)이 모두 맞는 조각으로 채워지면 그 층이 완성된 것이다.
	서버 판정과 무관한 연출용 계산이다(완성·별점은 언제나 서버가 정한다).
]]

local Shape = require(script.Parent.Shape)
local Solver = require(script.Parent.Solver)

export type PlacementLike = { piece: string, rot: number, x: number, y: number, z: number, wrong: boolean? }

local Milestones = {}

function Milestones.layerTotals(target: Shape.Target): { [number]: number }
	local totals: { [number]: number } = {}
	for _, cell in target.cells do
		totals[cell.y] = (totals[cell.y] or 0) + 1
	end
	return totals
end

-- 층마다 맞게 채운 칸 수. wrong 으로 표시된(실루엣에 안 맞는) 조각은 세지 않는다.
function Milestones.filledByLayer(target: Shape.Target, placements: { PlacementLike }): { [number]: number }
	local filled: { [number]: number } = {}
	for _, p in placements do
		if p.wrong ~= true then
			for _, c in Solver.placementCells(p) do
				if target.byKey[Shape.key(c.x, c.y, c.z)] ~= nil then
					filled[c.y] = (filled[c.y] or 0) + 1
				end
			end
		end
	end
	return filled
end

function Milestones.completedLayers(
	target: Shape.Target,
	placements: { PlacementLike }
): { [number]: boolean }
	local totals = Milestones.layerTotals(target)
	local filled = Milestones.filledByLayer(target, placements)
	local done: { [number]: boolean } = {}
	for y, total in totals do
		if (filled[y] or 0) >= total then
			done[y] = true
		end
	end
	return done
end

-- 이번 변경으로 새로 완성된 층(아래층부터)
function Milestones.newlyCompleted(before: { [number]: boolean }, after: { [number]: boolean }): { number }
	local list = {}
	for y in after do
		if not before[y] then
			table.insert(list, y)
		end
	end
	table.sort(list)
	return list
end

return table.freeze(Milestones)
