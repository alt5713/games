--!strict
-- 배치된 유닛 시각화 (기본 파트 조합). 서버가 보낸 유닛 목록이 바뀔 때만 다시 만든다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.UI.Theme)
local UnitDefs = require(ReplicatedStorage.Shared.Units.UnitDefs)
local Make = require(script.Parent.Parent.UI.Make)
local Store = require(script.Parent.Parent.Store)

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

local function sync(units: { any }?)
	local alive = {}
	for _, u: any in (units or {}) :: { any } do
		alive[u.id] = true
		local sig = table.concat({ u.level, tostring(u.evolved), u.targeting, tostring(u.glow) }, ":")
		local existing: Model? = models[u.id]
		if existing == nil or signatures[u.id] ~= sig then
			if existing then
				existing:Destroy()
			end
			models[u.id] = build(u)
			signatures[u.id] = sig
		end
	end
	for id, model in models do
		if not alive[id] then
			model:Destroy()
			models[id] = nil
			signatures[id] = nil
		end
	end
end

function UnitRenderer.init()
	Store.on("units", sync)
	Store.on("match", function(m)
		if m == nil then
			sync({})
		end
	end)
end

function UnitRenderer.folder(): Folder
	return folder
end

return UnitRenderer
