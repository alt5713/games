--!strict
--[[
	바닥 예고 표시(텔레그래프). 서버가 그려서 모두에게 보인다.
	  yellow = 막기·쳐내기 가능 / red = 굴러서 피하기
	도형은 Combat/Geometry 와 같은 정의를 쓴다(판정과 표시가 어긋나지 않게).
	draw 는 Model 을 돌려준다. 보스처럼 방향을 따라 도는 공격은 moveTo 로 위치를 갱신한다.
]]

local Build = require(script.Parent.Build)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Geometry = require(ReplicatedStorage.Shared.Combat.Geometry)

local Telegraph = {}

Telegraph.COLORS = {
	yellow = Color3.fromRGB(255, 214, 70),
	red = Color3.fromRGB(255, 70, 60),
}

local HEIGHT = 0.12

local function piece(model: Model, size: Vector3, offset: CFrame, color: Color3)
	Build.part({
		Name = "Mark",
		Size = size,
		CFrame = offset,
		Color = color,
		Material = Enum.Material.Neon,
		Transparency = 0.45,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Parent = model,
	})
end

local function disk(model: Model, radius: number, at: CFrame, color: Color3)
	Build.part({
		Name = "Mark",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(HEIGHT, radius * 2, radius * 2),
		CFrame = at * CFrame.Angles(0, 0, math.pi / 2),
		Color = color,
		Material = Enum.Material.Neon,
		Transparency = 0.55,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Parent = model,
	})
end

--[[
	shape 을 base(바닥 위 원점, yaw 방향 포함) 기준으로 그린다. 모델 기준점(PrimaryPart)은 원점.
]]
function Telegraph.build(shape: Geometry.Shape, base: CFrame, color: Color3, parent: Instance): Model
	local model = Build.model("Telegraph", nil)
	local anchor = Build.part({
		Name = "Anchor",
		Size = Vector3.new(0.2, 0.2, 0.2),
		CFrame = base,
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = model,
	})
	model.PrimaryPart = anchor
	if shape.kind == "circle" then
		disk(model, shape.radius or 1, base, color)
	elseif shape.kind == "ring" then
		local outer, inner = shape.radius or 1, shape.inner or 0
		local mid = (outer + inner) / 2
		local count = 16 -- 품질 Phase 8: 24 → 16 조각(인스턴스 줄임, 조각이 길어져 고리는 그대로 이어짐)
		for i = 0, count - 1 do
			local angle = i / count * math.pi * 2
			local seg = 2 * math.pi * mid / count + 0.3
			piece(
				model,
				Vector3.new(seg, HEIGHT, outer - inner),
				base * CFrame.Angles(0, angle, 0) * CFrame.new(0, 0, -mid),
				color
			)
		end
	elseif shape.kind == "line" then
		local length, width = shape.length or 1, shape.width or 1
		piece(model, Vector3.new(width, HEIGHT, length), base * CFrame.new(0, 0, -length / 2), color)
	elseif shape.kind == "arc" then
		local range, arc = shape.range or 1, math.rad(shape.arc or 90)
		local spokes = math.max(3, math.floor((shape.arc or 90) / 15))
		for i = 0, spokes do
			local angle = -arc / 2 + arc * i / spokes
			piece(
				model,
				Vector3.new(0.6, HEIGHT, range),
				base * CFrame.Angles(0, -angle, 0) * CFrame.new(0, 0, -range / 2),
				color
			)
		end
		-- 바깥 테두리 점들
		for i = 0, spokes * 2 do
			local angle = -arc / 2 + arc * i / (spokes * 2)
			piece(
				model,
				Vector3.new(1.2, HEIGHT, 0.6),
				base * CFrame.Angles(0, -angle, 0) * CFrame.new(0, 0, -range),
				color
			)
		end
	end
	model.Parent = parent
	return model
end

-- 바닥 높이 y, 위치 x/z, 방향 yaw 의 CFrame
function Telegraph.base(x: number, y: number, z: number, yaw: number): CFrame
	return CFrame.new(x, y + HEIGHT / 2 + 0.05, z) * CFrame.Angles(0, yaw, 0)
end

-- duration 뒤에 지운다(판정 순간까지 보이게)
function Telegraph.draw(
	shape: Geometry.Shape,
	base: CFrame,
	colorName: string,
	duration: number,
	parent: Instance
): Model
	local model = Telegraph.build(shape, base, Telegraph.COLORS[colorName] or Telegraph.COLORS.yellow, parent)
	-- 클라이언트가 자기 화면에서만 깜빡이게(Juice.watchTelegraphs): 판정까지 남은 시간과 색
	model:SetAttribute("LC_Duration", duration)
	model:SetAttribute("LC_Color", colorName)
	task.delay(duration + 0.15, function()
		if model.Parent then
			model:Destroy()
		end
	end)
	return model
end

function Telegraph.moveTo(model: Model, base: CFrame)
	if model.Parent and model.PrimaryPart then
		model:PivotTo(base)
	end
end

return Telegraph
