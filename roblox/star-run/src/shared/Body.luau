--[[
	캐릭터 몸 계산(순수 계산). 발 높이 = 뿌리 파트(HumanoidRootPart) 중심 - rootHeight.
	  R15: HipHeight 가 다리 길이를 뜻한다 → HipHeight + RootPart 높이/2
	  R6 : HipHeight 는 보통 0, 다리 2 → HipHeight + RootPart 높이/2 + 2
]]

local Body = {}

Body.R6_LEG = 2

function Body.rootHeight(rigType: string, hipHeight: number, rootSizeY: number): number
	if rigType == "R6" then
		return hipHeight + rootSizeY / 2 + Body.R6_LEG
	end
	return hipHeight + rootSizeY / 2
end

function Body.feetY(rootY: number, rigType: string, hipHeight: number, rootSizeY: number): number
	return rootY - Body.rootHeight(rigType, hipHeight, rootSizeY)
end

-- Roblox Humanoid 에서 바로 읽기(Roblox 에서만 쓰임)
function Body.fromHumanoid(humanoid: any, root: any): number
	local rig = if humanoid.RigType == Enum.HumanoidRigType.R6 then "R6" else "R15"
	return Body.rootHeight(rig, humanoid.HipHeight, root.Size.Y)
end

return Body
