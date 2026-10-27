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

function MapService.build(mapId: string, origin: Vector3): Instance
	local def = assert(MapDefs[mapId], "unknown map")
	local model = Instance.new("Model")
	model.Name = mapId .. "_" .. math.floor(origin.X)
	local offset = CFrame.new(origin)
	for _, s in MapBuilder.build(def) do
		local part = Instance.new("Part")
		part.Name = s.name
		part.Anchored = true
		part.Shape = (Enum.PartType :: any)[s.shape]
		part.Size = s.size
		part.CFrame = offset * s.cframe
		part.Color = s.color
		part.Material = (Enum.Material :: any)[s.material]
		part.Transparency = s.transparency
		part.CanCollide = s.canCollide
		part.CastShadow = false
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Parent = model
	end
	local ground = model:FindFirstChild("Ground") :: BasePart?
	if ground then
		model.PrimaryPart = ground
	end
	model.Parent = container()
	return model
end

return MapService
