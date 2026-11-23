--[[
	조작감(클라이언트)
	  - 점프 패드: 밟으면 위로 튕김 + 반짝임 + 소리 + 화면 살짝 흔들림
	  - 속도 패드: 잠깐 빨라짐 + 바람 줄기 + 소리 + 시야(FOV) 살짝 넓어짐
	  - 되돌리기 페이드: 서버 신호("out" → 어둡게, "in" → 밝게). 신호가 끊겨도 1.5초 뒤 저절로 밝아진다.
	  - 처음 카메라 거리: 실제 거리가 목표에 닿을 때까지만 최소 거리를 잠깐 올렸다가 되돌린다(고정 시간 X).
	  - 착지 반짝임(발 위치는 HipHeight·RootPart 크기로 계산, R15·R6 모두)
	패드는 캐릭터 물리를 가진 클라이언트에서 처리해야 바로 반응한다(서버에서 속도를 주면 늦게 먹힌다).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Course = require(Shared:WaitForChild("Course"))
local Physics = require(Shared:WaitForChild("Physics"))
local Body = require(Shared:WaitForChild("Body"))

local Feel = {}

Feel.CAMERA_START_DISTANCE = 18
Feel.FADE_SECONDS = 0.3
Feel.PAD_COOLDOWN = 0.6

local player = Players.LocalPlayer

-- 패드 목록(코스 데이터에서): 위치·크기·윗면
local pads = {}
do
	local data = Course.build()
	for _, p in data.pieces do
		if p.kind == "pad" then
			table.insert(pads, p)
		end
	end
end

local function onPad(p, pos: Vector3, feetY: number): boolean
	if feetY < p.top - 0.8 or feetY > p.top + 1.2 then
		return false
	end
	local dx, dz = pos.X - p.x, pos.Z - p.z
	if p.shape == "cyl" then
		return dx * dx + dz * dz <= (p.len / 2 + 0.5) ^ 2
	end
	local c, s = math.cos(p.yaw), math.sin(p.yaw)
	local lu, lv = dx * c + dz * s, -dx * s + dz * c
	return math.abs(lu) <= p.len / 2 + 0.5 and math.abs(lv) <= p.wid / 2 + 0.5
end

local function burst(parent: Instance, count: number, color: Color3, speed: number)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Rate = 0
	emitter.Lifetime = NumberRange.new(0.4, 0.8)
	emitter.Speed = NumberRange.new(speed * 0.6, speed)
	emitter.SpreadAngle = Vector2.new(50, 50)
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
	emitter.LightEmission = 1
	emitter.Color = ColorSequence.new(color)
	emitter.Parent = parent
	emitter:Emit(count)
	task.delay(1.5, function()
		emitter:Destroy()
	end)
end

-- 화면 페이드 덮개(안전 영역 무시: 화면 전체)
local function makeFade(playerGui: Instance): Frame
	local gui = Instance.new("ScreenGui")
	gui.Name = "StarRunFade"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 50
	pcall(function()
		gui.ScreenInsets = Enum.ScreenInsets.None
	end)
	local cover = Instance.new("Frame")
	cover.Size = UDim2.fromScale(1, 1)
	cover.BackgroundColor3 = Color3.fromRGB(28, 22, 60)
	cover.BackgroundTransparency = 1
	cover.BorderSizePixel = 0
	cover.Parent = gui
	gui.Parent = playerGui
	return cover
end

function Feel.start(deps)
	local sfx = deps.sfx
	local toast = deps.toast
	local cover = makeFade(player:WaitForChild("PlayerGui"))

	-- 되돌리기 페이드
	local fadeToken = 0
	local function fade(to: number)
		TweenService:Create(cover, TweenInfo.new(Feel.FADE_SECONDS, Enum.EasingStyle.Quad), { BackgroundTransparency = to }):Play()
	end
	local remotes = ReplicatedStorage:WaitForChild("StarRunRemotes")
	remotes:WaitForChild("Fade").OnClientEvent:Connect(function(kind: string, reason: string?)
		fadeToken += 1
		local token = fadeToken
		if kind == "out" then
			fade(0)
			sfx.play(if reason == "lava" then "lava" else "fall")
			if toast and reason == "lava" then
				toast("앗 뜨거! 체크포인트로 돌아가요", 1.4)
			end
			task.delay(1.5, function()
				if token == fadeToken then
					fade(1) -- 서버 신호가 안 와도 화면이 계속 어둡지 않게
				end
			end)
		else
			fade(1)
		end
	end)

	-- 카메라 시작 거리: 실제 거리가 목표에 닿을 때까지(최대 1.5초) 최소 거리를 올려 둔다
	local cameraSet = false
	local function pushCamera()
		if cameraSet then
			return
		end
		cameraSet = true
		task.spawn(function()
			local before = player.CameraMinZoomDistance
			local ok = pcall(function()
				player.CameraMinZoomDistance = math.max(before, Feel.CAMERA_START_DISTANCE)
			end)
			if not ok then
				return
			end
			local started = os.clock()
			while os.clock() - started < 1.5 do
				RunService.RenderStepped:Wait()
				local camera = workspace.CurrentCamera
				if camera and (camera.Focus.Position - camera.CFrame.Position).Magnitude >= Feel.CAMERA_START_DISTANCE - 0.5 then
					break
				end
			end
			pcall(function()
				player.CameraMinZoomDistance = before
			end)
		end)
	end

	local function onCharacter(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
		local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
		if humanoid == nil or root == nil then
			return
		end
		pushCamera()
		local feet = Instance.new("Attachment")
		feet.Name = "StarRunFeet"
		feet.Position = Vector3.new(0, -(Body.fromHumanoid(humanoid, root) - 0.2), 0)
		feet.Parent = root
		local dust = Instance.new("ParticleEmitter")
		dust.Rate = 0
		dust.Lifetime = NumberRange.new(0.25, 0.45)
		dust.Speed = NumberRange.new(3, 5)
		dust.SpreadAngle = Vector2.new(85, 85)
		dust.EmissionDirection = Enum.NormalId.Top
		dust.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 0) })
		dust.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
		dust.LightEmission = 0.8
		dust.Color = ColorSequence.new(Color3.fromRGB(255, 244, 200))
		dust.Parent = feet
		local wind = Instance.new("Trail")
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(0, 0.8, 0)
		a0.Parent = root
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(0, -0.8, 0)
		a1.Parent = root
		wind.Attachment0 = a0
		wind.Attachment1 = a1
		wind.Lifetime = 0.25
		wind.Color = ColorSequence.new(Color3.fromRGB(255, 220, 140))
		wind.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
		wind.LightEmission = 1
		wind.Enabled = false
		wind.Parent = root

		local airborneSince = 0
		humanoid.StateChanged:Connect(function(old, new)
			if new == Enum.HumanoidStateType.Freefall then
				airborneSince = os.clock()
			elseif new == Enum.HumanoidStateType.Landed and old == Enum.HumanoidStateType.Freefall then
				if os.clock() - airborneSince > 0.15 then
					dust:Emit(7)
				end
			end
		end)

		-- 패드 검사(매 프레임, 가까운 것만)
		local lastPad = 0
		local speedToken = 0
		local conn
		conn = RunService.Heartbeat:Connect(function()
			if character.Parent == nil or humanoid.Health <= 0 then
				conn:Disconnect()
				return
			end
			if os.clock() - lastPad < Feel.PAD_COOLDOWN then
				return
			end
			local pos = root.Position
			local feetY = pos.Y - Body.fromHumanoid(humanoid, root)
			for _, p in pads do
				if math.abs(pos.X - p.x) < 10 and math.abs(pos.Z - p.z) < 10 and onPad(p, pos, feetY) then
					lastPad = os.clock()
					if p.behavior == "jumppad" then
						humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
						local v = root.AssemblyLinearVelocity
						root.AssemblyLinearVelocity = Vector3.new(v.X, Physics.JUMP_PAD_POWER, v.Z)
						burst(feet, 24, Color3.fromRGB(140, 255, 190), 18)
						sfx.play("jumpPad")
						local camera = workspace.CurrentCamera
						if camera then
							local fov = camera.FieldOfView
							camera.FieldOfView = fov + 4
							TweenService:Create(camera, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { FieldOfView = fov }):Play()
						end
					else
						speedToken += 1
						local token = speedToken
						humanoid.WalkSpeed = Physics.SPEED_PAD_SPEED
						wind.Enabled = true
						burst(feet, 16, Color3.fromRGB(255, 200, 90), 10)
						sfx.play("speedPad")
						local camera = workspace.CurrentCamera
						local baseFov = 70
						if camera then
							TweenService:Create(camera, TweenInfo.new(0.2), { FieldOfView = baseFov + 8 }):Play()
						end
						task.delay(Physics.SPEED_PAD_SECONDS, function()
							if token ~= speedToken then
								return
							end
							if humanoid.Parent and humanoid.WalkSpeed == Physics.SPEED_PAD_SPEED then
								humanoid.WalkSpeed = Physics.WALK_SPEED
							end
							wind.Enabled = false
							local cam = workspace.CurrentCamera
							if cam then
								TweenService:Create(cam, TweenInfo.new(0.5), { FieldOfView = baseFov }):Play()
							end
						end)
					end
					break
				end
			end
		end)
	end

	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
end

return Feel
