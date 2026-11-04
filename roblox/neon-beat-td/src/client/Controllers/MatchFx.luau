--!strict
-- 서버 연출 묶음(FxBatch) → 화면 연출. 발사 섬광, 처치 파티클·콤보 음, 내 처치 볼트 팝업(수집),
-- 웨이브 클리어 보너스, 출석·퀘스트 보상. 상태(볼트·라이프)는 스냅샷이 권위이고 여기서는 보여 주기만 한다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EnemyDefs = require(ReplicatedStorage.Shared.Sim.EnemyDefs)
local FxBatch = require(ReplicatedStorage.Shared.Net.FxBatch)
local Juice = require(ReplicatedStorage.Shared.UI.Juice)
local MatchFactory = require(ReplicatedStorage.Shared.Match.MatchFactory)
local Popups = require(ReplicatedStorage.Shared.UI.Popups)
local Store = require(script.Parent.Parent.Store)
local Fx = require(script.Parent.Fx)
local UnitRenderer = require(script.Parent.UnitRenderer)

local MatchFx = {}

local combo = 0
local lastKillAt: number? = nil

local function worldAt(distance: number): Vector3?
	local match = Store.get("match")
	if not match then
		return nil
	end
	local path = MatchFactory.area(match.mapId).path
	return path:positionAt(distance) + match.origin + Vector3.new(0, 2.5, 0)
end

function MatchFx.onFx(e: any)
	if not FxBatch.isValid(e) then
		return
	end
	local me = Players.LocalPlayer.UserId
	if e.f and #e.f > 0 then
		for _, id in e.f do
			UnitRenderer.flash(id)
		end
		Fx.sound("fire")
	end
	if e.k and #e.k > 0 then
		local t = os.clock()
		local mine = 0
		for _, k in e.k do
			local pos = worldAt(k[3])
			local def = EnemyDefs.byIndex[k[4]]
			if pos then
				Fx.burst(if def and def.boss then "boss" else "kill", pos, if def then def.color else nil)
				if k[1] == me then
					Fx.popup("volts", k[2], pos)
					mine += k[2]
				end
			end
		end
		combo = Juice.nextCombo(combo, lastKillAt, t)
		lastKillAt = t
		Fx.sound("kill", Juice.comboNote(combo))
		if mine > 0 then
			Fx.sound("collect")
		end
	end
	if e.l and e.l > 0 then
		Fx.sound("deny")
	end
end

function MatchFx.onWaveCleared(e: any)
	if type(e.bonus) ~= "number" or e.bonus <= 0 then
		return
	end
	Fx.sound("wave")
	Fx.reward(Popups.text("bonus", e.bonus) .. "  " .. Store.t("fx.waveClear", { n = e.wave or 0 }))
end

-- 웨이브 절반 돌파: 중간 보너스 (클리어 보너스의 일부를 먼저)
function MatchFx.onWaveHalf(e: any)
	if type(e.bonus) ~= "number" or e.bonus <= 0 then
		return
	end
	Fx.sound("collect")
	Fx.reward(Popups.text("bonus", e.bonus) .. "  " .. Store.t("fx.waveHalf"))
end

function MatchFx.onReward(e: any)
	if type(e.gems) ~= "number" or e.gems <= 0 then
		return
	end
	Fx.reward(Popups.text("gems", e.gems))
end

-- 테스트용
function MatchFx.combo(): number
	return combo
end

return MatchFx
