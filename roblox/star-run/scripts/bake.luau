--[[
	맵 굽기: 코스·꾸밈·조명을 Roblox 파일로 만들어 둔다 → rojo build 결과(rbxl)의 Workspace 에 코스가 들어 있어
	Studio 편집 화면에서 바로 보인다. 서버는 맵이 이미 있으면 다시 만들지 않고 움직임·판정만 연결한다.

	  lune run scripts/bake.luau                 → map/StarRunWorld.rbxm, map/lighting/*.rbxm, map/Lighting.project.json
	  lune run scripts/bake.luau <place.rbxl>    → 이미 빌드한 rbxl 을 열어 Workspace·Lighting 에 직접 넣고 저장

	보통 순서: lune run scripts/bake.luau → rojo build default.project.json -o dist/star-run.rbxl
]]
local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local Course = require("../src/shared/Course")
local WorldBuilder = require("../src/shared/WorldBuilder")
local BakeHash = require("./BakeHash")

local builder = WorldBuilder.new(roblox)
local data = Course.build()
local hash = BakeHash.compute()

local function bakeInto(workspace, lighting)
	local world = builder.build(workspace, data)
	world:SetAttribute("SourceHash", hash)
	builder.applyLighting(lighting, 1)
	return world
end

local placePath = process.args[1]
if placePath then
	local game = roblox.deserializePlace(fs.readFile(placePath))
	local world = bakeInto(game:GetService("Workspace"), game:GetService("Lighting"))
	fs.writeFile(placePath, roblox.serializePlace(game))
	print(string.format("굽기: %s 에 StarRunWorld(파트 %d개) 넣음", placePath, #world:GetDescendants()))
	return
end

-- 모델 파일로 굽기(Rojo 가 읽음)
local holder = roblox.Instance.new("Folder")
local lighting = roblox.Instance.new("Lighting")
local world = bakeInto(holder, lighting)
world.Parent = nil
fs.writeDir("map/lighting")
for _, name in fs.readDir("map/lighting") do
	fs.removeFile("map/lighting/" .. name)
end
fs.writeFile("map/StarRunWorld.rbxm", roblox.serializeModel({ world }))
local tree = { ["$className"] = "Lighting", ["$properties"] = {} }
for _, child in lighting:GetChildren() do
	fs.writeFile("map/lighting/" .. child.Name .. ".rbxm", roblox.serializeModel({ child }))
	tree[child.Name] = { ["$path"] = "lighting/" .. child.Name .. ".rbxm" }
end
local function color(c)
	return { c.R, c.G, c.B }
end
local props = tree["$properties"]
props.ClockTime = lighting.ClockTime
props.Brightness = lighting.Brightness
props.Ambient = { Color3 = color(lighting.Ambient) }
props.OutdoorAmbient = { Color3 = color(lighting.OutdoorAmbient) }
props.ExposureCompensation = lighting.ExposureCompensation
props.EnvironmentDiffuseScale = lighting.EnvironmentDiffuseScale
props.EnvironmentSpecularScale = lighting.EnvironmentSpecularScale
props.GlobalShadows = lighting.GlobalShadows
fs.writeFile(
	"map/Lighting.project.json",
	serde.encode("json", { name = "StarRunLighting", tree = tree }, true) .. "\n"
)
local parts = 0
for _, d in world:GetDescendants() do
	if d:IsA("BasePart") then
		parts += 1
	end
end
print(string.format("굽기 완료: map/StarRunWorld.rbxm (파트 %d개, 지문 %s, 소스 %s)", parts, world:GetAttribute("Fingerprint"), hash))
