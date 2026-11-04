--!strict
-- 배치된 유닛 시각화 (기본 파트 조합). 서버가 보낸 유닛 목록이 바뀔 때만 다시 만든다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Juice = require(ReplicatedStorage.Shared.UI.Juice)
local Theme = require(ReplicatedStorage.Shared.UI.Theme)
local UnitDefs = require(ReplicatedStorage.Shared.Units.UnitDefs)
local Make = require(script.Parent.Parent.UI.Make)
local Store = require(script.Parent.Parent.Store)
local Fx = require(script.Parent.Fx)

local UnitRenderer = {}

local fxFolder = workspace:FindFirstChild("ClientFX")
	or Make.new("Folder", { Name = "ClientFX", Parent = workspace })
local folder = Make.new("Folder", { Name = "Units", Parent = fxFolder })
local models: { [number]: Model } = {}
local signatures: { [number]: string } = {}

local function build(u: any): Model
	local def = UnitDefs.byId[u.defId]
	local model = Make.new("Model", { Name = "Unit" .. u.id })
	model:SetAttribute("UnitId", u.id)
	local base = Make.new("Part", {
		Name = "Base",
		Anchored = true,
		CanCollide = false,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.6, def.radius * 2, def.radius * 2),
		CFrame = CFrame.new(u.x, 0.3, u.z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Theme.rarity[def.rarity],
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	-- 외형: 소유자가 장착한 유닛 글로우 (얇은 네온 고리, 전투에는 영향 없음)
	if typeof(u.glow) == "Color3" then
		Make.new("Part", {
			Name = "Glow",
			Anchored = true,
			CanCollide = false,
			CastShadow = false,
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.2, def.radius * 2 + 0.6, def.radius * 2 + 0.6),
			CFrame = CFrame.new(u.x, 0.05, u.z) * CFrame.Angles(0, 0, math.rad(90)),
			Color = u.glow,
			Material = Enum.Material.Neon,
			Transparency = 0.2,
			Parent = model,
		})
	end
	local bodySize = 1.6 + u.level * 0.2
	Make.new("Part", {
		Name = "Body",
		Anchored = true,
		CanCollide = false,
		Shape = if u.evolved then Enum.PartType.Ball else Enum.PartType.Block,
		Size = Vector3.new(bodySize, bodySize, bodySize),
		CFrame = CFrame.new(u.x, 0.6 + bodySize / 2, u.z),
		Color = def.color,
		Material = Enum.Material.Neon,
		Parent = model,
	})
	local bb = Make.new(
		"BillboardGui",
		{ Size = UDim2.fromOffset(70, 22), StudsOffset = Vector3.new(0, 3.2, 0), Parent = base }
	)
	Make.label({
		Name = "Level",
		Text = Store.t("unit.level", { n = u.level })
			.. (if u.ownerId == Players.LocalPlayer.UserId then " ★" else ""),
		Size = UDim2.fromScale(1, 1),
		TextStrokeTransparency = 0.3,
		Parent = bb,
	})
	model.PrimaryPart = base
	model.Parent = folder
	return model
end

local levels: { [number]: number } = {}

-- 레벨·진화·외형이 바뀌면 모델을 다시 만들지 않고 제자리에서 고친다 (인스턴스 생성 최소화)
local function update(model: Model, u: any)
	local def = UnitDefs.byId[u.defId]
	local b = model:FindFirstChild("Body") :: Part?
	if b then
		local bodySize = 1.6 + u.level * 0.2
		b.Shape = if u.evolved then Enum.PartType.Ball else Enum.PartType.Block
		b.Size = Vector3.new(bodySize, bodySize, bodySize)
		b.CFrame = CFrame.new(u.x, 0.6 + bodySize / 2, u.z)
	end
	local glow = model:FindFirstChild("Glow") :: Part?
	if typeof(u.glow) == "Color3" then
		if glow then
			glow.Color = u.glow
		else
			Make.new("Part", {
				Name = "Glow",
				Anchored = true,
				CanCollide = false,
				CastShadow = false,
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(0.2, def.radius * 2 + 0.6, def.radius * 2 + 0.6),
				CFrame = CFrame.new(u.x, 0.05, u.z) * CFrame.Angles(0, 0, math.rad(90)),
				Color = u.glow,
				Material = Enum.Material.Neon,
				Transparency = 0.2,
				Parent = model,
			})
		end
	elseif glow then
		glow:Destroy()
	end
	local label = model:FindFirstChild("Level", true) :: TextLabel?
	if label then
		label.Text = Store.t("unit.level", { n = u.level })
			.. (if u.ownerId == Players.LocalPlayer.UserId then " ★" else "")
	end
end
local primed = false -- 매치 시작(또는 재접속) 후 첫 목록은 연출 없이 그린다

local function body(id: number): BasePart?
	local model = models[id]
	return if model then model:FindFirstChild("Body") :: BasePart? else nil
end

local function sync(units: { any }?)
	local alive = {}
	local localId = Players.LocalPlayer.UserId
	for _, u: any in (units or {}) :: { any } do
		alive[u.id] = true
		local sig = table.concat({ u.level, tostring(u.evolved), u.targeting, tostring(u.glow) }, ":")
		local existing: Model? = models[u.id]
		local before = levels[u.id]
		if existing == nil then
			models[u.id] = build(u)
			signatures[u.id] = sig
		elseif signatures[u.id] ~= sig then
			update(existing :: Model, u)
			signatures[u.id] = sig
		end
		levels[u.id] = u.level
		if primed then
			local def = UnitDefs.byId[u.defId]
			local pos = Vector3.new(u.x, 2, u.z)
			local b = body(u.id)
			if before == nil then
				-- 배치: 고리 파티클 + 쉭 소리 + 몸통 펀치
				Fx.burst("place", pos, Theme.rarity[def.rarity])
				Fx.sound("place", if u.ownerId == localId then 0 else -5)
				if b then
					Fx.punchPart(b, "unit")
				end
			elseif u.level > before then
				-- 업그레이드: 반짝 + 3화음 + "Lv.N" 팝업
				Fx.burst("upgrade", pos, Theme.gold)
				Fx.sound("upgrade", if u.ownerId == localId then 0 else -5)
				Fx.popup("level", u.level, pos + Vector3.new(0, 3, 0))
				if b then
					Fx.punchPart(b, "unit")
				end
			end
		end
	end
	primed = true
	for id, model in models do
		if not alive[id] then
			model:Destroy()
			models[id] = nil
			signatures[id] = nil
			levels[id] = nil
		end
	end
end

-- 발사 섬광: 몸통 색을 잠깐 밝혔다 되돌린다 (프레임당 상한)
local flashFrame = 0
local flashCount = 0
local flashing: { [number]: boolean } = {}
function UnitRenderer.flash(id: number)
	local b = body(id)
	if not b or flashing[id] or Store.get("reducedMotion") then
		return
	end
	local frame = math.floor(os.clock() * 60)
	if frame ~= flashFrame then
		flashFrame, flashCount = frame, 0
	end
	if flashCount >= Juice.FIRE_FLASH.maxPerFrame then
		return
	end
	flashCount += 1
	flashing[id] = true
	local part = b :: BasePart
	local base = part.Color
	part.Color = base:Lerp(Color3.new(1, 1, 1), Juice.FIRE_FLASH.brighten)
	task.delay(Juice.FIRE_FLASH.duration, function()
		flashing[id] = nil
		if part.Parent then
			part.Color = base
		end
	end)
end

function UnitRenderer.position(id: number): Vector3?
	local b = body(id)
	return if b then b.Position else nil
end

function UnitRenderer.init()
	Store.on("units", sync)
	Store.on("match", function(m)
		if m == nil then
			sync({})
		end
		primed = false
	end)
end

function UnitRenderer.folder(): Folder
	return folder
end

return UnitRenderer
