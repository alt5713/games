--!strict
--[[
	캐릭터 외형: 검(무기 빛), 허리 등불(불꽃 색), 망토. 꾸미기는 외형만 바꾼다(판정·수치와 무관).
	R15(RightHand·UpperTorso)과 R6(Right Arm·Torso) 둘 다 지원한다.
	검은 Weld "LC_WeaponWeld" 로 붙여서 클라이언트가 C0 을 바꿔 휘두르는 모습을 그린다(로컬 연출).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Build = require(script.Parent.Parent.Render.Build)
local Bus = require(script.Parent.Parent.Bus)
local DataService = require(script.Parent.DataService)

local Cosmetics = require(ReplicatedStorage.Shared.Game.Config.Cosmetics)

local AvatarService = {}

local function find(character: Model, names: { string }): BasePart?
	for _, name in names do
		local part = character:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			return part
		end
	end
	return nil
end

local function weld(part: BasePart, to: BasePart, c0: CFrame, name: string)
	local w = Instance.new("Weld")
	w.Name = name
	w.Part0 = to
	w.Part1 = part
	w.C0 = c0
	w.Parent = part
end

local function colorOf(category: string, key: string): Color3
	local item = Cosmetics.get(category, key) or Cosmetics.get(category, "default")
	return Build.rgb((item :: Cosmetics.Cosmetic).color)
end

function AvatarService.apply(player: Player, character: Model?)
	local char = character or player.Character
	local profile = DataService.get(player)
	if char == nil or profile == nil then
		return
	end
	local c = char :: Model
	local old = c:FindFirstChild("LC_Gear")
	if old then
		old:Destroy()
	end
	local gear = Instance.new("Folder")
	gear.Name = "LC_Gear"
	gear.Parent = c

	local hand = find(c, { "RightHand", "Right Arm" })
	local torso = find(c, { "UpperTorso", "Torso" })
	local lower = find(c, { "LowerTorso", "Torso" })
	if hand then
		local blade = Build.part({
			ClassName = "Part",
			Name = "Blade",
			Anchored = false,
			Massless = true,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			Size = Vector3.new(0.35, 0.35, 4.4),
			Color = colorOf("weapon", profile.cosmetics.weapon),
			Material = Enum.Material.SmoothPlastic,
			Parent = gear,
		})
		blade.CFrame = hand.CFrame
		weld(blade, hand, CFrame.new(0, -0.6, -2.2), "LC_WeaponWeld")
		local glow = Instance.new("PointLight")
		glow.Color = blade.Color
		glow.Range = 5
		glow.Brightness = 0.6
		glow.Parent = blade
	end
	if lower then
		local lamp = Build.part({
			ClassName = "Part",
			Name = "BeltLantern",
			Shape = Enum.PartType.Ball,
			Anchored = false,
			Massless = true,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			Size = Vector3.new(0.7, 0.7, 0.7),
			Color = colorOf("lantern", profile.cosmetics.lantern),
			Material = Enum.Material.Neon,
			Parent = gear,
		})
		lamp.CFrame = lower.CFrame
		weld(lamp, lower, CFrame.new(-1.1, -0.2, -0.3), "LC_LanternWeld")
		Build.light(lamp, lamp.Color, 12, 1.2)
	end
	if torso then
		local cloak = Build.part({
			ClassName = "Part",
			Name = "Cloak",
			Anchored = false,
			Massless = true,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			Size = Vector3.new(2, 3.2, 0.15),
			Color = colorOf("cloak", profile.cosmetics.cloak),
			Material = Enum.Material.SmoothPlastic,
			Parent = gear,
		})
		cloak.CFrame = torso.CFrame
		weld(cloak, torso, CFrame.new(0, -0.9, 0.62), "LC_CloakWeld")
	end
end

function AvatarService.start()
	Bus.characterReady:connect(function(player: Player, character: Model)
		AvatarService.apply(player, character)
	end)
	Bus.cosmeticsChanged:connect(function(player: Player)
		AvatarService.apply(player, nil)
	end)
end

return AvatarService
