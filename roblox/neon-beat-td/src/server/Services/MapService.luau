--!strict
-- MapBuilder 사양 → 실제 파트 생성. 매치마다 원점 오프셋을 달리해 한 서버에 여러 맵을 둔다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MapBuilder = require(ReplicatedStorage.Shared.Maps.MapBuilder)
local MapDefs = require(ReplicatedStorage.Shared.Maps.MapDefs)

local MapService = {}

local root: Folder? = nil

local function container(): Folder
	if root and root.Parent then
		return root
	end
	local f = Instance.new("Folder")
	f.Name = "Matches"
	f.Parent = workspace
	root = f
	return f
end

-- 파트 사양 → 실제 파트 (Part / WedgePart). 표면은 모두 매끈하게 (돌기 없는 면)
function MapService.spawn(specs: { MapBuilder.PartSpec }, parent: Instance, offset: CFrame?): number
	local base = offset or CFrame.new()
	local n = 0
	for _, s in specs do
		local part: BasePart = Instance.new(s.className or "Part") :: any
		part.Name = s.name
		part.Anchored = true
		if part:IsA("Part") then
			local shaped = part :: Part
			shaped.Shape = (Enum.PartType :: any)[s.shape]
		end
		part.Size = s.size
		part.CFrame = base * s.cframe
		part.Color = s.color
		part.Material = (Enum.Material :: any)[s.material]
		part.Transparency = s.transparency
		part.CanCollide = s.canCollide
		part.CastShadow = false
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Parent = parent
		n += 1
	end
	return n
end

function MapService.build(mapId: string, origin: Vector3): Instance
	local def = assert(MapDefs[mapId], "unknown map")
	local model = Instance.new("Model")
	model.Name = mapId .. "_" .. math.floor(origin.X)
	MapService.spawn(MapBuilder.build(def), model, CFrame.new(origin))
	local ground = model:FindFirstChild("Ground") :: BasePart?
	if ground then
		model.PrimaryPart = ground
	end
	model.Parent = container()
	return model
end

return MapService
