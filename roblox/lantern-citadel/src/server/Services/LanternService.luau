--!strict
--[[
	등불(체크포인트) + 불씨 그림자 + 등불 메뉴 요청.
	  쉬기(등불마다 ProximityPrompt): 체력·기력·물약 회복, 그 등불을 마지막 등불로 저장(재접속·부활 지점),
	    잡몹 재등장(Bus.rested) → 등불 메뉴 열기
	  메뉴 요청은 모두 "등불 근처 + 살아 있음 + 보스전 아님"을 서버가 다시 확인한다.
	    LevelUp · BankEmbers · SelectSlot · Equip(꾸미기는 어디서든, 보스전만 아니면)
	  불씨 그림자: 주인이 SHADOW_PICKUP_RADIUS 안에 오면 자동 회수(서버 거리 검사)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local BossService = require(script.Parent.BossService)
local Bus = require(script.Parent.Parent.Bus)
local Clock = require(script.Parent.Parent.Clock)
local CombatService = require(script.Parent.CombatService)
local DataService = require(script.Parent.DataService)
local MonetizationService = require(script.Parent.MonetizationService)
local NetService = require(script.Parent.NetService)
local PartyService = require(script.Parent.PartyService)
local WorldService = require(script.Parent.WorldService)

local Shared = ReplicatedStorage.Shared
local Account = require(Shared.Game.Account)
local EmberWish = require(Shared.Game.EmberWish)
local Embers = require(Shared.Game.Embers)
local Hash = require(Shared.Engine.Util.Hash)
local Lantern = require(Shared.Game.Lantern)
local Layout = require(Shared.Game.Layout)
local Monetization = require(Shared.Game.Config.Monetization)
local Tuning = require(Shared.Game.Config.Tuning)

local LanternService = {}

local SHADOW_CHECK_INTERVAL = 0.25
local lastShadowCheck = 0

local function profileAndSlot(player: Player)
	local profile = DataService.get(player)
	if profile == nil then
		return nil, nil
	end
	return profile, Account.activeSlot(profile)
end

local function canUseMenu(player: Player): boolean
	if not CombatService.isAlive(player) then
		return false
	end
	if BossService.inFight(player) then
		NetService.notify(player, "err.in_fight")
		return false
	end
	if not PartyService.nearLantern(player) then
		NetService.notify(player, "err.need_lantern")
		return false
	end
	return true
end

function LanternService.rest(player: Player, lanternId: string?): boolean
	local profile, slot = profileAndSlot(player)
	local fighter = CombatService.fighter(player)
	if profile == nil or slot == nil or fighter == nil then
		return false
	end
	-- 프롬프트가 알려 준 등불이라도 서버가 거리를 다시 본다
	local near = PartyService.nearLantern(player)
	local id = lanternId or near
	if id == nil or near ~= id then
		NetService.notify(player, "err.need_lantern")
		return false
	end
	local result = Lantern.rest(slot, fighter, BossService.inFight(player), Clock.now(), id)
	if not result.ok then
		NetService.notify(player, "err.rest_" .. tostring(result.reason))
		return false
	end
	if result.firstLight then
		CombatService.cheerProgress(player) -- 새 등불 = 다음 구역(등불의 응원 끝)
	end
	CombatService.restore(player)
	WorldService.setLanternGlow(id, true)
	NetService.notify(player, if result.firstLight then "msg.lantern_first" else "msg.rested")
	NetService.fire(player, "LanternMenu", { open = true, lantern = id })
	Bus.rested:fire(player, id)
	Bus.dirty:fire(player)
	return true
end

-- 불씨 소원(품질 Phase 6): 게임 재화로만, 기본 꺼짐. 등불 곁에서만(메뉴와 같은 조건), 난수는 서버.
local wishRng = Hash.rng(os.time() % 100000 + 7)
local function onWish(player: Player)
	if not Monetization.EMBER_WISH.enabled then
		NetService.notify(player, "err.wish_off")
		return
	end
	if not canUseMenu(player) then
		return
	end
	local profile, slot = profileAndSlot(player)
	if profile == nil or slot == nil then
		return
	end
	local item, reason = EmberWish.pull(profile, slot, wishRng)
	if item == nil then
		NetService.notify(player, "err.wish_" .. tostring(reason))
		return
	end
	NetService.notify(player, "msg.wish", { cost = Monetization.EMBER_WISH.cost })
	Bus.cosmeticsChanged:fire(player)
	Bus.dirty:fire(player)
end

local function onLevelUp(player: Player)
	if not canUseMenu(player) then
		return
	end
	local _, slot = profileAndSlot(player)
	if slot == nil then
		return
	end
	local cost = Lantern.levelCost(slot.level)
	local ok, reason = Lantern.levelUp(slot)
	if ok then
		Bus.levelUp:fire(player, slot.level, cost, Embers.total(slot))
		CombatService.restore(player)
		NetService.notify(player, "msg.level_up", { level = slot.level })
	else
		NetService.notify(player, "err.level_" .. tostring(reason))
	end
	Bus.dirty:fire(player)
end

local function onBank(player: Player)
	if not canUseMenu(player) then
		return
	end
	local _, slot = profileAndSlot(player)
	if slot == nil then
		return
	end
	local amount = Embers.bank(slot)
	NetService.notify(player, "msg.banked", { amount = amount })
	Bus.dirty:fire(player)
end

local function onSelectSlot(player: Player, index: number)
	if not canUseMenu(player) then
		return
	end
	local profile = DataService.get(player)
	if profile == nil then
		return
	end
	if PartyService.isHelper(player) or #PartyService.members(player) > 1 then
		NetService.notify(player, "err.slot_party")
		return
	end
	local ok, reason = Account.selectSlot(profile, index, MonetizationService.passesFor(player), Clock.wall())
	if not ok then
		NetService.notify(player, "err.slot_" .. tostring(reason))
		return
	end
	CombatService.restore(player)
	-- 슬롯마다 마지막 등불이 다르다. 그 등불에서 깨어난다.
	CombatService.toLastLantern(player)
	NetService.notify(player, "msg.slot_selected", { slot = index })
	Bus.dirty:fire(player)
end

local function onEquip(player: Player, category: string, key: string)
	if BossService.inFight(player) then
		NetService.notify(player, "err.in_fight")
		return
	end
	local profile = DataService.get(player)
	if profile == nil then
		return
	end
	local ok, reason = Account.equip(profile, MonetizationService.passesFor(player), category, key)
	if not ok then
		NetService.notify(player, "err.cosmetic_" .. tostring(reason))
		return
	end
	Bus.cosmeticsChanged:fire(player)
	Bus.dirty:fire(player)
end

-- 불씨 그림자 자동 회수
function LanternService.step(now: number, _dt: number)
	if now - lastShadowCheck < SHADOW_CHECK_INTERVAL then
		return
	end
	lastShadowCheck = now
	for _, player in Players:GetPlayers() do
		local _, slot = profileAndSlot(player)
		local shadow = slot and slot.shadow
		if slot and shadow and CombatService.isAlive(player) then
			local pos = CombatService.position(player)
			if pos then
				local dx, dy, dz = pos.X - shadow.x, pos.Y - shadow.y, pos.Z - shadow.z
				if dx * dx + dz * dz <= Tuning.SHADOW_PICKUP_RADIUS ^ 2 and math.abs(dy) < 8 then
					local amount = Embers.recover(slot)
					CombatService.fx(player, "recovered", { amount = amount })
					NetService.notify(player, "msg.shadow_recovered", { amount = amount })
					Bus.dirty:fire(player)
				end
			end
		end
	end
end

function LanternService.start()
	for _, spot in Layout.lanterns do
		local id = spot.id
		WorldService.prompt("lantern:" .. id).Triggered:Connect(function(player: Player)
			LanternService.rest(player, id)
		end)
	end
	NetService.on("LevelUp", onLevelUp)
	NetService.on("EmberWish", onWish)
	NetService.on("BankEmbers", onBank)
	NetService.on("SelectSlot", onSelectSlot)
	NetService.on("Equip", onEquip)
end

return LanternService
