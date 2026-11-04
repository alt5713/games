--!strict
--[[
	애니메이션 에셋 없이 쓰는 로컬 연출. 서버가 캐릭터에 LC_Action / LC_ActionId 를 쓰면
	모든 클라이언트가 그 캐릭터의 검(Weld C0)을 휘두르고, 구르기·쳐내기·물약 빛을 보여 준다.
	보는 사람 화면에서만 바뀌므로 판정에는 영향이 없다.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Juice = require(script.Parent.Juice)

local Animator = {}

local REST = CFrame.new(0, -0.6, -2.2)

local SWINGS: { [string]: { from: CFrame, to: CFrame, time: number } } = {
	light1 = { from = CFrame.Angles(0, math.rad(70), 0), to = CFrame.Angles(0, math.rad(-70), 0), time = 0.2 },
	light2 = { from = CFrame.Angles(0, math.rad(-70), 0), to = CFrame.Angles(0, math.rad(70), 0), time = 0.2 },
	light3 = {
		from = CFrame.Angles(math.rad(80), 0, 0),
		to = CFrame.Angles(math.rad(-60), 0, 0),
		time = 0.26,
	},
	heavy = {
		from = CFrame.Angles(math.rad(110), 0, 0),
		to = CFrame.Angles(math.rad(-70), 0, 0),
		time = 0.55,
	},
}

local function flash(character: Model, color: Color3, size: number)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root == nil then
		return
	end
	local ball = Instance.new("Part")
	ball.Shape = Enum.PartType.Ball
	ball.Anchored = true
	ball.CanCollide = false
	ball.CanQuery = false
	ball.CanTouch = false
	ball.Material = Enum.Material.Neon
	ball.Color = color
	ball.Transparency = 0.4
	ball.Size = Vector3.new(size, size, size)
	ball.CFrame = root.CFrame * CFrame.new(0, 0, -1.5)
	ball.Parent = workspace.CurrentCamera
	local tween = TweenService:Create(
		ball,
		TweenInfo.new(0.3),
		{ Transparency = 1, Size = Vector3.new(size * 2, size * 2, size * 2) }
	)
	tween:Play()
	tween.Completed:Connect(function()
		ball:Destroy()
	end)
end

local function play(character: Model)
	local action = character:GetAttribute("LC_Action")
	if type(action) ~= "string" then
		return
	end
	local swing = SWINGS[action]
	-- 휘두르는 소리·구르기 바람 소리(그 캐릭터 자리에서 3D 로, 품질 Phase 2)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local at = if root then root.Position else nil
	if swing then
		Juice.sound(if action == "heavy" then "swing_heavy" else "swing_light", at)
	elseif action == "roll" then
		Juice.sound("roll", at)
	elseif action == "flask" then
		Juice.sound("flask", at)
	end
	if swing then
		local gear = character:FindFirstChild("LC_Gear")
		local blade = gear and gear:FindFirstChild("Blade")
		local weld = blade and blade:FindFirstChild("LC_WeaponWeld") :: Weld?
		if weld then
			weld.C0 = swing.from * REST
			local tween = TweenService:Create(
				weld,
				TweenInfo.new(swing.time, Enum.EasingStyle.Quad),
				{ C0 = swing.to * REST }
			)
			tween:Play()
			task.delay(swing.time + 0.25, function()
				if weld.Parent then
					weld.C0 = REST
				end
			end)
		end
	elseif action == "parry" then
		flash(character, Color3.fromRGB(140, 200, 255), 1.6)
	elseif action == "flask" then
		flash(character, Color3.fromRGB(140, 255, 160), 2.4)
	elseif action == "roll" then
		flash(character, Color3.fromRGB(230, 230, 255), 1)
	end
end

local function watch(character: Model)
	character:GetAttributeChangedSignal("LC_ActionId"):Connect(function()
		play(character)
	end)
end

local function track(player: Player)
	if player.Character then
		watch(player.Character)
	end
	player.CharacterAdded:Connect(watch)
end

function Animator.start()
	for _, player in Players:GetPlayers() do
		track(player)
	end
	Players.PlayerAdded:Connect(track)
end

return Animator
