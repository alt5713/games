--!strict
--[[
	잡몹·보스 모델(기본 파트만, 오리지널 디자인). 모든 파트는 Anchored + 서버가 PivotTo 로 옮긴다.
	  허수아비 병사 : 짚 색 몸통 + 나무 막대 팔 + 단추 눈
	  녹슨 창병     : 녹슨 철 몸통 + 긴 창
	  불씨 나방     : 작은 몸 + 주황 날개 두 장(날개를 흔든다)
	  풍향계 기사   : 청회색 철 갑옷, 머리 위 화살표 풍향계, 긴 창 팔, 등 뒤 천 깃발(중간 보스)
	  태엽 파수꾼   : 놋쇠 몸통, 등 뒤 큰 태엽, 진자 팔 두 개, 머리의 등불 눈, 2페이즈에 드러나는 별빛 핵
	잔혹 표현 없음: 쓰러지면 불씨 조각으로 흩어지는 연출만 쓴다(Fx.burst).
]]

local Build = require(script.Parent.Build)

local Models = {}

-- 부위별 기준 오프셋(모델 원점 기준). 약한 참조라 모델이 지워지면 같이 사라진다.
local offsets: { [BasePart]: CFrame } = setmetatable({}, { __mode = "k" }) :: any

local function attach(
	model: Model,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?
): BasePart
	local part = Build.part({
		Name = name,
		Size = size,
		CFrame = offset,
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
		Shape = shape or Enum.PartType.Block,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = model,
	})
	offsets[part] = offset
	return part
end

local function root(model: Model, height: number): BasePart
	local part = Build.part({
		Name = "Root",
		Size = Vector3.new(2, height, 2),
		CFrame = CFrame.new(),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = model,
	})
	model.PrimaryPart = part
	return part
end

function Models.mob(kind: string, name: string): Model
	local model = Build.model(name, nil)
	model:SetAttribute("LC_Kind", kind)
	if kind == "straw_soldier" then
		root(model, 5)
		attach(
			model,
			"Body",
			Vector3.new(2.4, 3.4, 1.4),
			CFrame.new(0, 0.2, 0),
			Color3.fromRGB(214, 180, 100),
			Enum.Material.SmoothPlastic
		)
		attach(
			model,
			"Head",
			Vector3.new(1.8, 1.8, 1.8),
			CFrame.new(0, 2.6, 0),
			Color3.fromRGB(230, 200, 130),
			Enum.Material.SmoothPlastic,
			Enum.PartType.Ball
		)
		attach(
			model,
			"Eye",
			Vector3.new(0.5, 0.5, 0.2),
			CFrame.new(0, 2.7, -0.9),
			Color3.fromRGB(60, 40, 30),
			Enum.Material.Neon
		)
		attach(
			model,
			"Arm",
			Vector3.new(0.4, 0.4, 4.4),
			CFrame.new(1.5, 0.8, -1.4),
			Color3.fromRGB(120, 90, 60),
			Enum.Material.SmoothPlastic
		)
	elseif kind == "rust_pikeman" then
		root(model, 6)
		attach(
			model,
			"Body",
			Vector3.new(2.6, 4, 1.6),
			CFrame.new(0, 0.5, 0),
			Color3.fromRGB(150, 100, 80),
			Enum.Material.SmoothPlastic
		)
		attach(
			model,
			"Head",
			Vector3.new(1.8, 1.6, 1.8),
			CFrame.new(0, 3.3, 0),
			Color3.fromRGB(130, 90, 70),
			Enum.Material.SmoothPlastic
		)
		attach(
			model,
			"Eye",
			Vector3.new(1.2, 0.3, 0.2),
			CFrame.new(0, 3.4, -0.95),
			Color3.fromRGB(255, 200, 120),
			Enum.Material.Neon
		)
		attach(
			model,
			"Arm",
			Vector3.new(0.35, 0.35, 10),
			CFrame.new(1.6, 1, -3.5),
			Color3.fromRGB(110, 80, 60),
			Enum.Material.SmoothPlastic
		)
		attach(
			model,
			"Tip",
			Vector3.new(0.6, 0.6, 1.4),
			CFrame.new(1.6, 1, -8.8),
			Color3.fromRGB(170, 170, 180),
			Enum.Material.SmoothPlastic
		)
	elseif kind == "weathervane_knight" then
		root(model, 8)
		local steel = Color3.fromRGB(110, 130, 160)
		attach(
			model,
			"Body",
			Vector3.new(3.4, 5, 2.2),
			CFrame.new(0, 0.6, 0),
			steel,
			Enum.Material.SmoothPlastic
		)
		attach(
			model,
			"Head",
			Vector3.new(2.2, 2.2, 2.2),
			CFrame.new(0, 4.3, 0),
			steel,
			Enum.Material.SmoothPlastic,
			Enum.PartType.Ball
		)
		attach(
			model,
			"Eye",
			Vector3.new(1.4, 0.35, 0.2),
			CFrame.new(0, 4.4, -1.1),
			Color3.fromRGB(200, 235, 255),
			Enum.Material.Neon
		)
		-- 머리 위 풍향계(화살표 + 꼬리 깃)
		attach(
			model,
			"VanePole",
			Vector3.new(0.25, 2, 0.25),
			CFrame.new(0, 6.3, 0),
			Color3.fromRGB(200, 170, 90),
			Enum.Material.SmoothPlastic
		)
		attach(
			model,
			"VaneArrow",
			Vector3.new(0.3, 0.3, 3.2),
			CFrame.new(0, 7.2, 0),
			Color3.fromRGB(220, 190, 100),
			Enum.Material.SmoothPlastic
		)
		attach(
			model,
			"VaneTail",
			Vector3.new(0.15, 1, 1),
			CFrame.new(0, 7.2, 1.6),
			Color3.fromRGB(220, 190, 100),
			Enum.Material.SmoothPlastic
		)
		attach(
			model,
			"Arm",
			Vector3.new(0.45, 0.45, 9),
			CFrame.new(2.1, 1.2, -3),
			Color3.fromRGB(150, 120, 80),
			Enum.Material.SmoothPlastic
		)
		attach(
			model,
			"Banner",
			Vector3.new(2.6, 3.4, 0.15),
			CFrame.new(0, 1.2, 1.3),
			Color3.fromRGB(150, 110, 200),
			Enum.Material.SmoothPlastic
		)
	else
		root(model, 2)
		attach(
			model,
			"Body",
			Vector3.new(1, 1, 2.2),
			CFrame.new(0, 0, 0),
			Color3.fromRGB(90, 60, 50),
			Enum.Material.SmoothPlastic
		)
		attach(
			model,
			"Eye",
			Vector3.new(0.6, 0.4, 0.3),
			CFrame.new(0, 0.2, -1.1),
			Color3.fromRGB(255, 220, 120),
			Enum.Material.Neon
		)
		attach(
			model,
			"WingL",
			Vector3.new(3, 0.15, 1.8),
			CFrame.new(-1.8, 0.2, 0),
			Color3.fromRGB(255, 150, 60),
			Enum.Material.Neon
		)
		attach(
			model,
			"WingR",
			Vector3.new(3, 0.15, 1.8),
			CFrame.new(1.8, 0.2, 0),
			Color3.fromRGB(255, 150, 60),
			Enum.Material.Neon
		)
	end
	return model
end

function Models.boss(name: string): Model
	local model = Build.model(name, nil)
	root(model, 12)
	local brass = Color3.fromRGB(196, 150, 72)
	local darkBrass = Color3.fromRGB(130, 96, 50)
	attach(
		model,
		"Base",
		Vector3.new(2, 7, 7),
		CFrame.new(0, -5, 0) * CFrame.Angles(0, 0, math.pi / 2),
		darkBrass,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	local body =
		attach(model, "Body", Vector3.new(6, 7, 4), CFrame.new(0, 0, 0), brass, Enum.Material.SmoothPlastic)
	body.CanCollide = true
	attach(
		model,
		"Head",
		Vector3.new(3.6, 3.6, 3.6),
		CFrame.new(0, 5.4, 0),
		brass,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Ball
	)
	attach(
		model,
		"Eye",
		Vector3.new(1.6, 1.6, 1.6),
		CFrame.new(0, 5.6, -1.6),
		Color3.fromRGB(255, 220, 140),
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	attach(
		model,
		"BackGear",
		Vector3.new(0.6, 8, 8),
		CFrame.new(0, 1.5, 2.6) * CFrame.Angles(0, math.pi / 2, 0),
		darkBrass,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	attach(
		model,
		"Key",
		Vector3.new(0.6, 0.6, 3.2),
		CFrame.new(0, 1.5, 4.4),
		brass,
		Enum.Material.SmoothPlastic
	)
	attach(
		model,
		"ArmL",
		Vector3.new(0.8, 6, 0.8),
		CFrame.new(-4, -1, 0),
		darkBrass,
		Enum.Material.SmoothPlastic
	)
	attach(
		model,
		"WeightL",
		Vector3.new(2.4, 2.4, 2.4),
		CFrame.new(-4, -4.4, 0),
		brass,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Ball
	)
	attach(
		model,
		"ArmR",
		Vector3.new(0.8, 6, 0.8),
		CFrame.new(4, -1, 0),
		darkBrass,
		Enum.Material.SmoothPlastic
	)
	attach(
		model,
		"WeightR",
		Vector3.new(2.4, 2.4, 2.4),
		CFrame.new(4, -4.4, 0),
		brass,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Ball
	)
	local core = attach(
		model,
		"Core",
		Vector3.new(2.2, 2.2, 2.2),
		CFrame.new(0, 0.4, -2.1),
		Color3.fromRGB(140, 200, 255),
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	core.Transparency = 1
	local eye = model:FindFirstChild("Eye") :: BasePart
	Build.light(eye, Color3.fromRGB(255, 220, 140), 18, 2)
	return model
end

-- 기준 CFrame 과 부위별 추가 회전으로 모든 파트를 놓는다(Anchored 모델 포즈).
function Models.pose(model: Model, base: CFrame, extra: { [string]: CFrame }?)
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") then
			if child.Name == "Root" then
				child.CFrame = base
			else
				local offset = offsets[child]
				if offset then
					local add = extra and extra[child.Name]
					child.CFrame = if add then base * add * offset else base * offset
				end
			end
		end
	end
end

function Models.setGlow(model: Model, color: Color3)
	local eye = model:FindFirstChild("Eye")
	if eye and eye:IsA("BasePart") then
		eye.Color = color
		local light = eye:FindFirstChildOfClass("PointLight")
		if light then
			light.Color = color
		end
	end
end

function Models.setVisible(model: Model, visible: boolean)
	for _, child in model:GetDescendants() do
		if child:IsA("BasePart") and child.Name ~= "Root" then
			if child.Name == "Core" then
				continue
			end
			child.Transparency = if visible then 0 else 1
		end
	end
end

return Models
