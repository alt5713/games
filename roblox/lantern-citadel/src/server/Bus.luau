--!strict
--[[
	서버 서비스 사이의 작은 이벤트 버스(순환 require 를 피하려고 씀).
	  dirty(player)                    : 상태가 바뀌었으니 StateSync 를 다시 보내라
	  profileLoaded(player)            : 프로필 로드 완료
	  playerLeaving(player)            : 저장 직전 정리
	  passesChanged(player)            : 게임 패스 보유가 바뀜
	  characterReady(player, char)     : 캐릭터가 준비됨(외형 적용)
	  cosmeticsChanged(player)         : 장착 외형이 바뀜
	  playerDied(player)               : 등불지기가 쓰러짐
	  playerRespawned(player)          : 등불에서 깨어남
	  rested(player)                   : 등불에서 쉼(잡몹 재등장)
	  bossRun(player, tenths, day)     : 순위에 올릴 수 있는 혼자 깬 기록
	  partyChanged()                   : 협동 표식·파티가 바뀜
	  midbossCleared(player, first)    : 중간 보스를 쓰러뜨림(분석 이벤트)
	  actionDone(player, action)       : 서버가 받아 준 전투 행동(튜토리얼)
	  mobKilled(player, kind)          : 적을 쓰러뜨리는 데 함께함(튜토리얼·분석)
	  bossFight(player, status)        : 보스전 "start" | "complete" | "fail"(분석)
	  levelUp(player, level, cost, balance) : 강해지기(분석: 불씨 사용)
	  embersGained(player, amount, source, balance) : 큰 불씨 보상(분석: 불씨 얻음)
	  tutorialStep(player, step, done) : 튜토리얼 단계를 끝냄(분석)
]]

export type Signal = {
	connect: (self: Signal, fn: (...any) -> ()) -> () -> (),
	fire: (self: Signal, ...any) -> (),
}

local function newSignal(): Signal
	local listeners: { (...any) -> () } = {}
	local signal = {}
	function signal.connect(_self: Signal, fn: (...any) -> ()): () -> ()
		table.insert(listeners, fn)
		return function()
			local index = table.find(listeners, fn)
			if index then
				table.remove(listeners, index)
			end
		end
	end
	function signal.fire(_self: Signal, ...: any)
		for _, fn in table.clone(listeners) do
			task.spawn(fn, ...)
		end
	end
	return signal :: Signal
end

return {
	dirty = newSignal(),
	profileLoaded = newSignal(),
	playerLeaving = newSignal(),
	passesChanged = newSignal(),
	characterReady = newSignal(),
	cosmeticsChanged = newSignal(),
	playerDied = newSignal(),
	playerRespawned = newSignal(),
	rested = newSignal(),
	bossRun = newSignal(),
	partyChanged = newSignal(),
	midbossCleared = newSignal(),
	actionDone = newSignal(),
	mobKilled = newSignal(),
	bossFight = newSignal(),
	levelUp = newSignal(),
	embersGained = newSignal(),
	tutorialStep = newSignal(),
	newSignal = newSignal,
}
