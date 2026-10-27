--!strict
--[[
	간단한 효과(로블록스 연령 등급 "약함" 기준): 피 대신 불씨 조각이 흩어지고 사라진다.
]]

local Build = require(script.Parent.Build)

local Fx = {}

-- 불씨 조각이 위로 흩어지며 사라진다(적이 쓰러질 때, 보스 처치 때)
function Fx.burst(parent: Instance, at: Vector3, color: Color3, count: number?)
	local n = count or 10
	for i = 1, n do
		local angle = i / n * math.pi * 2
		local spark = Build.part({
			Name = "Ember",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(0.6, 0.6, 0.6),
			CFrame = CFrame.new(at),
			Color = color,
			Material = Enum.Material.Neon,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			Parent = parent,
		})
		local target = at + Vector3.new(math.cos(angle) * 3, 4 + (i % 3), math.sin(angle) * 3)
		task.spawn(function()
			for step = 1, 10 do
				local alpha = step / 10
				spark.CFrame = CFrame.new(at:Lerp(target, alpha))
				spark.Transparency = alpha
				task.wait(0.05)
			end
			spark:Destroy()
		end)
	end
end

-- 충격파 고리(2페이즈 전환 등)
function Fx.ring(parent: Instance, at: Vector3, color: Color3, radius: number)
	local ring = Build.part({
		Name = "Shockwave",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.3, 2, 2),
		CFrame = CFrame.new(at) * CFrame.Angles(0, 0, math.pi / 2),
		Color = color,
		Material = Enum.Material.Neon,
		Transparency = 0.3,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = parent,
	})
	task.spawn(function()
		for step = 1, 12 do
			local alpha = step / 12
			local d = 2 + (radius * 2 - 2) * alpha
			ring.Size = Vector3.new(0.3, d, d)
			ring.Transparency = 0.3 + 0.7 * alpha
			task.wait(0.04)
		end
		ring:Destroy()
	end)
end

return Fx
