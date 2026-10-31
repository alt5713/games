--!strict
-- 클라이언트 부트스트랩: 원격 이벤트 → Store, 컨트롤러 초기화.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SnapshotCodec = require(ReplicatedStorage.Shared.Net.SnapshotCodec)
local Theme = require(ReplicatedStorage.Shared.UI.Theme)
local UnitDefs = require(ReplicatedStorage.Shared.Units.UnitDefs)
local Controllers = script.Parent.Controllers
local Make = require(script.Parent.UI.Make)
local Net = require(script.Parent.Net)
local Root = require(script.Parent.UI.Root)
local Store = require(script.Parent.Store)

local BeatController = require(Controllers.BeatController)
local EnemyRenderer = require(Controllers.EnemyRenderer)
local Fx = require(Controllers.Fx)
local Guide = require(Controllers.Guide)
local Today = require(Controllers.Today)
local Hotbar = require(Controllers.Hotbar)
local Hud = require(Controllers.Hud)
local MatchFx = require(Controllers.MatchFx)
local Menu = require(Controllers.Menu)
local Placement = require(Controllers.Placement)
local Toast = require(Controllers.Toast)
local UnitPanel = require(Controllers.UnitPanel)
local UnitRenderer = require(Controllers.UnitRenderer)
local Welcome = require(Controllers.Welcome)

-- 비제휴 고지 (항상 표시)
local disclaimer = Make.label({
	Name = "Disclaimer",
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, 8, 1, -4),
	Size = UDim2.fromOffset(520, 18),
	TextXAlignment = Enum.TextXAlignment.Left,
	TextColor3 = Theme.textDim,
	Parent = Root.gui,
})
local function refreshDisclaimer()
	disclaimer.Text = Store.t("game.disclaimer")
end
refreshDisclaimer()
Store.on("lang", refreshDisclaimer)

local function applyProfile(profile)
	if not profile then
		return
	end
	local settings: any = profile.settings or {}
	if settings.lang and settings.lang ~= Store.get("lang") then
		Store.set("lang", settings.lang)
	end
	if settings.reducedMotion ~= Store.get("reducedMotion") then
		Store.set("reducedMotion", settings.reducedMotion == true)
	end
	if (settings.sfx ~= false) ~= Store.get("sfx") then
		Store.set("sfx", settings.sfx ~= false)
	end
	if settings.textScale and settings.textScale ~= Store.get("textScale") then
		Store.set("textScale", settings.textScale)
	end
	Store.set("profile", profile)
end

Fx.init()
Placement.init()
UnitRenderer.init()
EnemyRenderer.init()
Hud.init()
Hotbar.init()
UnitPanel.init()
Menu.init()
BeatController.init()
Welcome.init()
Guide.init()
Today.init()

Net.on("ProfileUpdate", applyProfile)
Net.on("Snapshot", function(buf, volts)
	local snap: any = SnapshotCodec.decode(buf)
	if not snap then
		return
	end
	snap.volts = if type(volts) == "number" then volts else 0
	snap.enemyCount = #snap.enemies
	Store.set("snapshot", snap)
end)
Net.on("Notify", function(key: string, args)
	Toast.show(key, args)
end)
Net.on("MatchEvent", function(e)
	if e.type == "start" then
		Store.set("units", {})
		Store.set("match", {
			mapId = e.mapId,
			modeId = e.modeId,
			origin = Vector3.new(e.origin[1], 0, e.origin[2]),
			totalWaves = e.totalWaves,
			loadout = e.loadout,
			bpm = e.bpm,
		})
		if e.rejoined then
			Toast.show("match.rejoined")
		end
	elseif e.type == "fx" then
		MatchFx.onFx(e)
	elseif e.type == "waveCleared" then
		MatchFx.onWaveCleared(e)
	elseif e.type == "waveHalf" then
		MatchFx.onWaveHalf(e)
	elseif e.type == "reward" then
		MatchFx.onReward(e)
	elseif e.type == "tap" then
		BeatController.onTapResult(e)
	elseif e.type == "confetti" then
		Hud.confetti(e)
	elseif e.type == "hype" then
		Toast.show("beat.hype")
	elseif e.type == "units" then
		Store.set("units", e.units)
	elseif e.type == "result" then
		task.delay(3, function()
			Store.set("match", nil)
			Store.set("snapshot", nil)
			Store.set("units", {})
		end)
	elseif e.type == "waveStarted" then
		Toast.show("hud.wave", { n = e.wave })
	elseif e.type == "summonResult" then
		for _, r in e.results do
			local def = UnitDefs.byId[r.defId]
			if def then
				Toast.show("summon.result", { name = def.name[Store.get("lang")] or def.name.en })
			end
		end
	elseif e.type == "evolved" then
		local def = UnitDefs.byId[e.defId]
		if def then
			Toast.show("evolve.done", { name = def.evoName[Store.get("lang")] or def.evoName.en })
		end
	end
end)

applyProfile(Net.invoke("GetProfile"))
