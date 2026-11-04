--!strict
-- 적 렌더링 (클라이언트 전용 파트). 서버는 "경로상 거리"만 보내고 여기서 위치를 계산·보간한다.
-- 성능: 파트 풀 재사용 + workspace:BulkMoveTo 로 한 번에 이동 (200체 이상 대응).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local EnemyDefs = require(ReplicatedStorage.Shared.Sim.EnemyDefs)
local MatchFactory = require(ReplicatedStorage.Shared.Match.MatchFactory)
local Make = require(script.Parent.Parent.UI.Make)
local Store = require(script.Parent.Parent.Store)

local EnemyRenderer = {}

local fxFolder = workspace:FindFirstChild("ClientFX")
	or Make.new("Folder", { Name = "ClientFX", Parent = workspace })
local folder = Make.new("Folder", { Name = "Enemies", Parent = fxFolder })

type Visual = {
	part: BasePart,
	fill: Frame?, -- 보스 HP 바 (매 프레임 FindFirstChild 하지 않도록 캐시)
	def: any,
	distance: number,
	target: number,
	velocity: number,
	hp: number,
	seen: number,
}

local visuals: { [number]: Visual } = {}
local pool: { BasePart } = {}
local lastSnapTime = 0
local snapCount = 0

local function acquire(def): BasePart
	local part = table.remove(pool)
	if not part then
		part = Make.new("Part", {
			Anchored = true,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Shape = Enum.PartType.Ball,
			Material = Enum.Material.Neon,
			Parent = folder,
		})
	end
	local p = part :: BasePart
	p.Size = Vector3.new(def.size, def.size, def.size)
	p.Color = def.color
	p.Transparency = 0
	p:ClearAllChildren()
	if def.boss then
		local bb = Make.new("BillboardGui", {
			Size = UDim2.fromOffset(120, 14),
			StudsOffset = Vector3.new(0, def.size, 0),
			AlwaysOnTop = true,
			Parent = p,
		})
		local back = Make.new(
			"Frame",
			{ Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), Parent = bb }
		)
		Make.new("Frame", {
			Name = "Fill",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.fromRGB(255, 80, 80),
			BorderSizePixel = 0,
			Parent = back,
		})
	end
	return p
end

local function release(v: Visual)
	v.part.Transparency = 1
	v.part.CFrame = CFrame.new(0, -500, 0)
	table.insert(pool, v.part)
end

local function onSnapshot(snap)
	if not snap then
		return
	end
	snapCount += 1
	local now = os.clock()
	local dt = math.max(now - lastSnapTime, 1 / 30)
	lastSnapTime = now
	for _, e in snap.enemies do
		local id, index, distance, hpFrac = e[1], e[2], e[3], e[4]
		local v = visuals[id]
		if not v then
			local def = EnemyDefs.byIndex[index]
			if def then
				local part = acquire(def)
				v = {
					part = part,
					fill = if def.boss then part:FindFirstChild("Fill", true) :: Frame? else nil,
					def = def,
					distance = distance,
					target = distance,
					velocity = 0,
					hp = hpFrac,
					seen = snapCount,
				}
				visuals[id] = v
			end
		end
		if v then
			v.velocity = (distance - v.target) / dt
			v.target = distance
			v.hp = hpFrac
			v.seen = snapCount
		end
	end
	for id, v in visuals do
		if v.seen ~= snapCount then
			release(v)
			visuals[id] = nil
		end
	end
end

local parts: { BasePart } = {}
local cframes: { CFrame } = {}

local function render(dt: number)
	local match = Store.get("match")
	if not match then
		if next(visuals) then
			for id, v in visuals do
				release(v)
				visuals[id] = nil
			end
		end
		return
	end
	local path = MatchFactory.area(match.mapId).path
	local origin = match.origin
	table.clear(parts)
	table.clear(cframes)
	local n = 0
	for _, v in visuals do
		-- 외삽 + 스냅샷 값으로 부드럽게 수렴
		v.distance += v.velocity * dt
		v.distance += (v.target - v.distance) * math.min(1, dt * 8)
		local pos = path:positionAt(v.distance) + origin + Vector3.new(0, v.def.size / 2 + 0.6, 0)
		n += 1
		parts[n] = v.part
		cframes[n] = CFrame.new(pos)
		local fill = v.fill
		if fill then
			fill.Size = UDim2.fromScale(math.clamp(v.hp, 0, 1), 1)
		end
	end
	if n > 0 then
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function EnemyRenderer.init()
	Store.on("snapshot", onSnapshot)
	RunService.RenderStepped:Connect(render)
end

return EnemyRenderer
