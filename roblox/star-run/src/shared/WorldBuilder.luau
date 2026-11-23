--[[
	코스·꾸밈 데이터(Course, Decor, Theme)로 실제 Roblox 파트를 만든다.
	Roblox 서버와 Lune 굽기 스크립트(scripts/bake.luau)가 같이 쓴다.
	Roblox 전역(Instance, Vector3 …)을 바로 쓰지 않고 api 표로 받는다 → Lune 에서는 @lune/roblox 를 넘긴다.

	만드는 구조
	  StarRunWorld (Folder, 속성 Fingerprint)
	    Course      밟는 발판(L_<id>), 사다리, 회전 막대 기둥
	    Checkpoints CP_0(SpawnLocation, 광장) … CP_24
	    Hazards     용암(Lava_<id>), 회전 막대(Spin_<id>)
	    Pads        점프 패드·속도 패드(밟는 높이 안 바뀜)
	    Decor       꾸밈(충돌·조회·터치 끔)
	모든 파트는 Anchored. 움직임·판정 연결은 서버(Mechanics)가 한다.
]]

local function sibling(name: string)
	return script and script.Parent and script.Parent:FindFirstChild(name) or ("./" .. name)
end
local Course = require(sibling("Course"))
local Decor = require(sibling("Decor"))
local Theme = require(sibling("Theme"))

local WorldBuilder = {}

WorldBuilder.WORLD_NAME = "StarRunWorld"

local function defaultApi()
	return {
		Instance = Instance,
		Vector3 = Vector3,
		CFrame = CFrame,
		Color3 = Color3,
		Enum = Enum,
		PhysicalProperties = PhysicalProperties,
		NumberSequence = NumberSequence,
		NumberSequenceKeypoint = NumberSequenceKeypoint,
		ColorSequence = ColorSequence,
		NumberRange = NumberRange,
		Vector2 = Vector2,
		UDim2 = UDim2,
		Font = Font,
	}
end

function WorldBuilder.new(api)
	local R = api or defaultApi()
	local Instance, Vector3, CFrame, Color3, Enum = R.Instance, R.Vector3, R.CFrame, R.Color3, R.Enum
	local UP = Vector3.new(0, 1, 0)

	local self = {}

	-- 글꼴은 FontFace 로 넣는다(Lune 파일 저장에서도 맞는 형식)
	local function font(label: TextLabel, name: string)
		label.FontFace = R.Font.fromEnum((Enum.Font :: any)[name])
	end

	local function rgb(c): Color3
		return Color3.fromRGB(c[1], c[2], c[3])
	end
	self.rgb = rgb

	local function yawFrame(x: number, y: number, z: number, yaw: number): CFrame
		local f = Vector3.new(math.cos(yaw), 0, math.sin(yaw))
		return CFrame.fromMatrix(Vector3.new(x, y, z), f, UP)
	end
	self.yawFrame = yawFrame

	local GRIP = R.PhysicalProperties and R.PhysicalProperties.new(0.7, 0.5, 0, 1, 1) or nil

	local function styled(p: BasePart, color, material: string?)
		p.Anchored = true
		p.Color = rgb(color)
		p.Material = (Enum.Material :: any)[material or "SmoothPlastic"]
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
	end

	local function ghost(p: BasePart)
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
	end

	local function surfaceText(part: BasePart, face, text: string, sub: string?, color)
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.LightInfluence = 0
		gui.MaxDistance = 250
		local main = Instance.new("TextLabel")
		main.BackgroundTransparency = 1
		main.Size = if sub then R.UDim2.fromScale(1, 0.62) else R.UDim2.fromScale(1, 1)
		main.Text = text
		main.TextScaled = true
		font(main, "GothamBlack")
		main.TextColor3 = rgb(color or { 255, 236, 150 })
		main.TextStrokeTransparency = 0.3
		main.TextStrokeColor3 = Color3.fromRGB(40, 30, 80)
		main.Parent = gui
		if sub then
			local s = Instance.new("TextLabel")
			s.BackgroundTransparency = 1
			s.Position = R.UDim2.fromScale(0.05, 0.64)
			s.Size = R.UDim2.fromScale(0.9, 0.3)
			s.Text = sub
			s.TextScaled = true
			font(s, "GothamBold")
			s.TextColor3 = Color3.new(1, 1, 1)
			s.Parent = gui
		end
		gui.Parent = part
		return gui
	end
	self.surfaceText = surfaceText

	local function billboard(adornee: Instance, text: string, height: number, width: number, textHeight: number, color)
		local gui = Instance.new("BillboardGui")
		gui.Size = R.UDim2.fromOffset(width, textHeight)
		gui.StudsOffset = Vector3.new(0, height, 0)
		gui.AlwaysOnTop = false
		gui.MaxDistance = 220
		gui.LightInfluence = 0
		local label = Instance.new("TextLabel")
		label.Size = R.UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Text = text
		label.TextScaled = true
		font(label, "GothamBlack")
		label.TextColor3 = rgb(color or { 255, 255, 255 })
		label.TextStrokeTransparency = 0.1
		label.TextStrokeColor3 = Color3.fromRGB(60, 50, 110)
		label.Parent = gui
		gui.Parent = adornee
		return gui
	end
	self.billboard = billboard

	local function sparkle(parent: BasePart, rate: number, color)
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = "Sparkle"
		emitter.Rate = rate
		emitter.Lifetime = R.NumberRange.new(1.2, 2.2)
		emitter.Speed = R.NumberRange.new(1, 2.5)
		emitter.SpreadAngle = R.Vector2.new(60, 60)
		emitter.EmissionDirection = Enum.NormalId.Top
		emitter.Size = R.NumberSequence.new({ R.NumberSequenceKeypoint.new(0, 0.35), R.NumberSequenceKeypoint.new(1, 0) })
		emitter.Transparency =
			R.NumberSequence.new({ R.NumberSequenceKeypoint.new(0, 0.1), R.NumberSequenceKeypoint.new(1, 1) })
		emitter.LightEmission = 1
		emitter.Color = R.ColorSequence.new(rgb(color))
		emitter.Parent = parent
		return emitter
	end
	self.sparkle = sparkle

	-- 조각 하나 → 파트(들). 첫 번째가 판정·움직임의 주인 파트.
	local function piecePart(p, folder: Instance): BasePart
		local color, material = Theme.look(p)
		local part: BasePart
		local center = p.top - p.thick / 2
		if p.kind == "truss" then
			part = Instance.new("TrussPart")
			part.Size = Vector3.new(2, p.thick, 2)
			part.CFrame = yawFrame(p.x, center, p.z, p.yaw)
		elseif p.shape == "wedge" then
			part = Instance.new("WedgePart")
			-- 쐐기는 +Z(뒤쪽)가 높다 → 로컬 Z 를 진행 방향으로
			local f = Vector3.new(math.cos(p.yaw), 0, math.sin(p.yaw))
			local r = Vector3.new(-f.Z, 0, f.X)
			part.Size = Vector3.new(p.wid, p.top - p.low, p.len)
			part.CFrame = CFrame.fromMatrix(Vector3.new(p.x, (p.low + p.top) / 2, p.z), -r, UP)
		elseif p.shape == "cyl" then
			part = Instance.new("Part")
			part.Shape = Enum.PartType.Cylinder
			part.Size = Vector3.new(p.thick, p.len, p.len)
			part.CFrame = CFrame.new(p.x, center, p.z) * CFrame.Angles(0, 0, math.rad(90))
		else
			part = Instance.new("Part")
			part.Size = Vector3.new(p.len, p.thick, p.wid)
			part.CFrame = yawFrame(p.x, center, p.z, p.yaw or 0)
		end
		styled(part, color, material)
		part:SetAttribute("PieceId", p.id)
		part:SetAttribute("Kind", p.behavior or p.kind)
		if p.kind == "land" or p.kind == "checkpoint" or p.kind == "plaza" then
			part.CustomPhysicalProperties = GRIP -- 재질과 상관없이 미끄럽지 않게
		end
		if p.kind == "pad" then
			part.CanCollide = false
			part.CastShadow = false
		elseif p.behavior == "lava" then
			part.CanCollide = false -- 빠지면서 닿는다 → 체크포인트로
			part.CastShadow = false
		end
		part.Parent = folder
		return part
	end

	-- Lighting 아래 효과 하나(없으면 만들기)
	local function ensure(lighting: Instance, className: string, name: string): Instance
		local existing = lighting:FindFirstChild(name)
		if existing and existing.ClassName == className then
			return existing
		end
		local created = Instance.new(className)
		created.Name = name
		created.Parent = lighting
		return created
	end

	-- 구역 조명 프리셋을 바로 적용한다(서버는 부드럽게 바꾸기 전에 첫 값으로, 굽기는 1구역 값으로)
	function self.applyLighting(lighting: Instance, zone: number)
		local preset = Theme.zone(zone).lighting
		local L = lighting :: any
		L.ClockTime = preset.ClockTime
		L.Brightness = preset.Brightness
		L.Ambient = rgb(preset.Ambient)
		L.OutdoorAmbient = rgb(preset.OutdoorAmbient)
		L.ExposureCompensation = preset.ExposureCompensation
		L.EnvironmentDiffuseScale = 0.5
		L.EnvironmentSpecularScale = 0.4
		L.GlobalShadows = true
		local atmosphere = ensure(lighting, "Atmosphere", "StarRunAtmosphere") :: any
		atmosphere.Density = preset.atmosphere.Density
		atmosphere.Offset = 0.15
		atmosphere.Haze = preset.atmosphere.Haze
		atmosphere.Glare = preset.atmosphere.Glare
		atmosphere.Color = rgb(preset.atmosphere.Color)
		atmosphere.Decay = rgb(preset.atmosphere.Decay)
		local sky = ensure(lighting, "Sky", "StarRunSky") :: any
		sky.StarCount = 3000
		sky.CelestialBodiesShown = true
		sky.SunAngularSize = 14
		sky.MoonAngularSize = 11
		local bloom = ensure(lighting, "BloomEffect", "StarRunBloom") :: any
		bloom.Intensity = preset.bloom.Intensity
		bloom.Size = preset.bloom.Size
		bloom.Threshold = preset.bloom.Threshold
		local grade = ensure(lighting, "ColorCorrectionEffect", "StarRunColor") :: any
		grade.Brightness = preset.color.Brightness
		grade.Contrast = preset.color.Contrast
		grade.Saturation = preset.color.Saturation
		grade.TintColor = rgb(preset.color.TintColor)
	end

	--[[
		data(Course.build()) 로 월드를 만든다. parent(보통 workspace) 아래 기존 월드는 지운다.
		반환: world 폴더, { [pieceId] = 주인 파트 }
	]]
	function self.build(parent: Instance, data, decor)
		data = data or Course.build()
		decor = decor or Decor.build(data)
		local old = parent:FindFirstChild(WorldBuilder.WORLD_NAME)
		if old then
			old:Destroy()
		end
		local world = Instance.new("Folder")
		world.Name = WorldBuilder.WORLD_NAME
		world:SetAttribute("Fingerprint", Course.fingerprint(data))
		local folders = {}
		for _, name in { "Course", "Checkpoints", "Hazards", "Pads", "Decor" } do
			local f = Instance.new("Folder")
			f.Name = name
			f.Parent = world
			folders[name] = f
		end

		local byId = {}
		for _, p in data.pieces do
			if p.kind == "plaza" then
				local plaza = piecePart(p, folders.Course)
				plaza.Name = "Plaza"
				local spawn = Instance.new("SpawnLocation")
				spawn.Name = "CP_0"
				spawn.Size = Vector3.new(12, 0.4, 12)
				spawn.CFrame = CFrame.lookAt(Vector3.new(p.x, p.top + 0.2, p.z), Vector3.new(p.x + 1, p.top + 0.2, p.z))
				spawn.Neutral = true
				spawn.Duration = 0
				styled(spawn, Theme.SPAWN, "Marble")
				spawn:SetAttribute("Index", 0)
				for _, child in spawn:GetChildren() do
					if child:IsA("Decal") then
						child:Destroy()
					end
				end
				surfaceText(spawn, Enum.NormalId.Top, "★", nil, { 255, 170, 60 })
				spawn.Parent = folders.Checkpoints
				byId[p.id] = plaza
			elseif p.kind == "checkpoint" then
				local cp = piecePart(p, folders.Checkpoints)
				cp.Name = "CP_" .. p.index
				cp:SetAttribute("Index", p.index)
				local isFinish = p.index == Course.STAGE_COUNT
				sparkle(cp, if p.gate then 10 else 4, Theme.zone(p.zone).accent)
				local stage = data.stages[p.index]
				billboard(
					cp,
					if isFinish then "★ 도착! ★" else string.format("★ %d", p.index),
					4,
					if p.gate then 240 else 120,
					if p.gate then 56 else 40,
					Theme.zone(p.zone).accent
				)
				if p.gate and not isFinish then
					local zone = Course.ZONES[p.zone + 1]
					billboard(cp, string.format("%d구역 %s 시작!", zone.id, zone.name), 7.5, 300, 40, { 255, 255, 255 })
				end
				cp:SetAttribute("StageName", stage.name)
				byId[p.id] = cp
			else
				local folder = if p.kind == "pad"
					then folders.Pads
					elseif p.kind == "hazard" then folders.Hazards
					else folders.Course
				local part = piecePart(p, folder)
				if p.behavior == "lava" then
					part.Name = "Lava_" .. p.id
				elseif p.behavior == "spin" then
					part.Name = "Spin_" .. p.id
				elseif p.kind == "pad" then
					part.Name = (if p.behavior == "jumppad" then "JumpPad_" else "SpeedPad_") .. p.id
				else
					part.Name = "L_" .. p.id
				end
				if p.shape == "wedge" then
					local base = Instance.new("Part")
					base.Name = "L_" .. p.id .. "_Base"
					base.Size = Vector3.new(p.len, 1, p.wid)
					base.CFrame = yawFrame(p.x, p.low - 0.5, p.z, p.yaw)
					styled(base, Theme.shade((Theme.look(p)), 0.85), "Marble")
					base.CustomPhysicalProperties = GRIP
					base.Parent = folder
				end
				if p.belt then
					surfaceText(part, Enum.NormalId.Top, string.rep(WorldBuilder.beltArrow(p), 3), nil, { 255, 255, 255 })
				end
				if p.behavior == "jumppad" then
					billboard(part, "통통!", 2.5, 90, 30, Theme.JUMP_PAD)
				elseif p.behavior == "speedpad" then
					surfaceText(part, Enum.NormalId.Top, "▶▶", nil, { 255, 255, 255 })
				end
				byId[p.id] = part
			end
		end

		for _, d in decor.parts do
			local part = Instance.new("Part")
			part.Name = d.name
			local rotate = CFrame.new()
			if d.shape == "Ball" then
				part.Shape = Enum.PartType.Ball
				part.Size = Vector3.new(d.sx, d.sy, d.sz)
			elseif d.shape == "Cylinder" then
				-- 세운 원기둥: 높이 sy, 지름 sx
				part.Shape = Enum.PartType.Cylinder
				part.Size = Vector3.new(d.sy, d.sx, d.sx)
				rotate = CFrame.Angles(0, 0, math.rad(90))
			else
				part.Size = Vector3.new(d.sx, d.sy, d.sz)
			end
			local frame = if d.yaw then yawFrame(d.cx, d.cy, d.cz, d.yaw) else CFrame.new(d.cx, d.cy, d.cz)
			if d.tilt then
				frame = frame * CFrame.Angles(0, 0, d.tilt)
			end
			part.CFrame = frame * rotate
			if d.light then
				local light = Instance.new("PointLight")
				light.Range = d.light.range
				light.Brightness = d.light.brightness
				light.Color = rgb(d.light.color)
				light.Shadows = false
				light.Parent = part
			end
			styled(part, d.color, d.material)
			ghost(part)
			part.Transparency = d.transparency or 0
			if d.surfaceText then
				surfaceText(part, (Enum.NormalId :: any)[d.surfaceFace or "Front"], d.surfaceText, d.surfaceSub)
				if d.surfaceFace2 then
					surfaceText(part, (Enum.NormalId :: any)[d.surfaceFace2], d.surfaceText, d.surfaceSub)
				elseif d.surfaceFace == nil then
					surfaceText(part, Enum.NormalId.Back, d.surfaceText, d.surfaceSub)
				end
			end
			if d.billboard then
				billboard(part, d.billboard, 2.6, 90, 44, { 255, 236, 140 })
			end
			part.Parent = folders.Decor
		end

		-- 도착 지점 → 광장 귀환 발판(밟아도 높이 변화 없음, 판정은 서버)
		do
			local finish = data.checkpoints[Course.STAGE_COUNT]
			local heading = data.stages[Course.STAGE_COUNT].heading
			local pad = Instance.new("Part")
			pad.Name = "ReturnPad"
			pad.Shape = Enum.PartType.Cylinder
			pad.Size = Vector3.new(0.3, 5, 5)
			pad.CFrame = CFrame.new(finish.x + math.cos(heading) * 5, finish.top + 0.15, finish.z + math.sin(heading) * 5)
				* CFrame.Angles(0, 0, math.rad(90))
			styled(pad, { 120, 200, 255 }, "Neon")
			pad.CanCollide = false
			pad.CanQuery = false
			pad.CastShadow = false
			billboard(pad, "광장으로 돌아가기 ▼", 3.5, 220, 40, { 190, 230, 255 })
			pad.Parent = world
		end

		world.Parent = parent
		return world, byId
	end

	return self
end

-- 컨베이어 윗면 화살표(진행 방향 기준). 윗면 글자는 파트 로컬 방향으로 보인다.
function WorldBuilder.beltArrow(p): string
	local d = p.belt and p.belt.dir
	if d == "back" then
		return "◀"
	elseif d == "left" then
		return "▲"
	elseif d == "right" then
		return "▼"
	end
	return "▶"
end

-- 월드 안 조각 id → 파트 표(서버가 이미 있는 월드에 연결할 때)
function WorldBuilder.index(world: Instance): { [number]: BasePart }
	local byId = {}
	for _, d in world:GetDescendants() do
		if d:IsA("BasePart") then
			local id = d:GetAttribute("PieceId")
			if typeof(id) == "number" and byId[id] == nil and not string.find(d.Name, "_Base", 1, true) then
				byId[id] = d
			end
		end
	end
	return byId
end

return WorldBuilder
