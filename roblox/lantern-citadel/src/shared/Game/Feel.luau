--!strict
--[[
	손맛 연출 규칙(품질 Phase 2). Roblox API 가 없는 순수 함수라 헤드리스로 테스트한다(tests/feel.spec).
	클라이언트(Controllers/Juice·TouchControls·ActionBar)는 여기서 "무엇을 보여 주고 들려줄지"를 받아 그리기만 한다.
	판정에는 쓰지 않는다 — 버튼 상태는 서버 상태(LC_* 속성)를 보고 하는 "예측 표시"이고, 최종 판단은 서버다.

	  actionState(action, ctx) : 버튼 상태 ready | low | empty | cooldown | blocked (+ 남은 시간)
	  describe(result)         : 상태를 버튼 글자(Strings 키·인자)로
	  combatFx(kind, data)     : 서버 CombatFx 신호 → 숫자 팝업·사운드·펀치·파티클
	  bossCue(kind, cue)       : 보스·중간 보스 신호 → 예고음·흔들림·번쩍임
	  notifyCue(key)           : 알림 문구 키 → 효과음(등불 점화·휴식·강해지기 등)
	  soundPlan(sound, r)      : 소리 하나를 음 배열로(코드 합성)
	  popupOffset(i)           : 숫자 팝업이 겹치지 않게 쌓는 자리
	  budget                   : 파티클·소리 스팸 방지 토큰
]]

local Feel = require(script.Parent.Config.Feel)
local Moves = require(script.Parent.Parent.Combat.Moves)
local Tuning = require(script.Parent.Config.Tuning)

export type Status = "ready" | "low" | "empty" | "cooldown" | "blocked"

export type ActionContext = {
	state: string, -- 서버 상태(LC_State): idle·attack·roll·stagger·dead …
	stamina: number,
	flasks: number,
	now: number,
	busyUntil: number, -- 클라이언트 예측: 이 시각까지 다음 행동이 안 됨(구르기·쳐내기·물약 후딜)
}

export type ActionResult = { status: Status, remaining: number, cost: number }

export type FxPlan = {
	popup: string?, -- Config.Feel.popups 키
	textKey: string?, -- Strings 키(없으면 number 만)
	args: { [string]: any }?,
	number: string?, -- 팝업에 붙일 숫자 글자("12", "-8", "+54")
	sound: string?, -- Config.Feel.sounds 키
	punch: string?, -- Config.Feel.punches 키
	particles: string?, -- Config.Feel.PARTICLES 키
	target: string?, -- 펀치를 줄 HUD 부분: "hp" | "stamina" | "embers" | "flask"
}

export type CuePlan = {
	sound: string?,
	punch: string?,
	flash: boolean?, -- 화면 번쩍임(2페이즈 전환)
	popup: string?,
	textKey: string?,
}

export type Note = { at: number, speed: number, volume: number }

local FeelLogic = {}

FeelLogic.ACTIONS = { "light", "heavy", "roll", "parry", "flask", "guard", "lock" }

-- 버튼 상태가 "쿨다운"으로 보일 최소 남은 시간(이보다 짧으면 깜빡임만 생겨서 ready 로 둔다)
FeelLogic.COOLDOWN_MIN = 0.15

local STAMINA_ACTIONS: { [string]: boolean } = { light = true, heavy = true, roll = true, parry = true }

function FeelLogic.actionCost(action: string): number
	if action == "light" then
		return Moves.byKey.light1.stamina
	elseif action == "heavy" then
		return Moves.byKey.heavy.stamina
	elseif action == "roll" then
		return Tuning.ROLL_COST
	elseif action == "parry" then
		return Tuning.PARRY_COST
	end
	return 0
end

--[[
	버튼 하나의 상태. 우선순위: blocked(쓰러짐·휘청) > empty(기력 0·물약 0) > cooldown > low(기력 모자람) > ready
	서버 규칙과 맞춘다: 기력이 0 이 아니면 행동은 된다(0 아래로 안 감) → 모자라면 "low"(눌러도 됨, 노랑).
]]
function FeelLogic.actionState(action: string, ctx: ActionContext): ActionResult
	local cost = FeelLogic.actionCost(action)
	local result: ActionResult = { status = "ready", remaining = 0, cost = cost }
	if action == "lock" then
		return result
	end
	if ctx.state == "dead" or ctx.state == "stagger" then
		result.status = "blocked"
		return result
	end
	if action == "flask" and ctx.flasks <= 0 then
		result.status = "empty"
		return result
	end
	if (STAMINA_ACTIONS[action] or action == "guard") and ctx.stamina <= 0 then
		result.status = "empty"
		return result
	end
	local remaining = ctx.busyUntil - ctx.now
	if action ~= "guard" and remaining >= FeelLogic.COOLDOWN_MIN then
		result.status = "cooldown"
		result.remaining = remaining
		return result
	end
	if STAMINA_ACTIONS[action] and ctx.stamina < cost then
		result.status = "low"
	end
	return result
end

-- 버튼에 보일 글자: (Strings 키, 인자). nil 이면 원래 버튼 이름 그대로.
function FeelLogic.describe(action: string, result: ActionResult): (string?, { [string]: any }?)
	if result.status == "ready" then
		return nil, nil
	elseif result.status == "cooldown" then
		return "btn.cooldown", { seconds = math.ceil(result.remaining * 10) / 10 }
	elseif result.status == "empty" then
		return if action == "flask" then "btn.no_flask" else "btn.empty", nil
	end
	local style = Feel.BUTTON[result.status]
	return style and style.labelKey, nil
end

local function num(value: any): number
	return if type(value) == "number" and value == value then value else 0
end

--[[
	서버 CombatFx(kind, data) → 연출 계획. 모르는 kind 는 fx.<kind> 문구만(있으면).
]]
function FeelLogic.combatFx(kind: string, data: { [string]: any }?): FxPlan
	local d = data or {}
	if kind == "dealt" then
		local broke = d.broke == true
		return {
			popup = if broke then "broke" else "dealt",
			number = tostring(math.floor(num(d.amount))),
			sound = "hit_dealt",
			punch = "dealt",
		}
	elseif kind == "crit" then
		return {
			popup = "crit",
			textKey = "fx.crit",
			number = tostring(math.floor(num(d.amount))),
			sound = "hit_crit",
			punch = "crit",
		}
	elseif kind == "embers" then
		return {
			popup = "embers",
			textKey = "fx.embers",
			args = { amount = math.floor(num(d.amount)) },
			sound = "embers",
			punch = "embers",
			particles = "embers",
			target = "embers",
		}
	elseif kind == "recovered" then
		return {
			popup = "embers",
			textKey = "fx.embers",
			args = { amount = math.floor(num(d.amount)) },
			sound = "recovered",
			punch = "embers",
			particles = "recovered",
			target = "embers",
		}
	elseif kind == "healed" then
		return {
			popup = "healed",
			number = "+" .. tostring(math.floor(num(d.amount))),
			sound = "healed",
			punch = "healed",
			target = "hp",
		}
	elseif kind == "hit" or kind == "dead" then
		return {
			popup = "taken",
			number = "-" .. tostring(math.floor(num(d.damage))),
			sound = "hit_taken",
			punch = "taken",
			target = "hp",
		}
	elseif kind == "guard" then
		return {
			popup = "guard",
			textKey = "fx.guard",
			number = "-" .. tostring(math.floor(num(d.damage))),
			sound = "guard",
			punch = "guard",
			target = "stamina",
		}
	elseif kind == "guardBreak" then
		return { popup = "warn", textKey = "fx.guardBreak", sound = "guard_break", punch = "guardBreak" }
	elseif kind == "parry" then
		return {
			popup = "status",
			textKey = "fx.parry",
			sound = "parry",
			punch = "parry",
			particles = "parry",
		}
	elseif kind == "dodge" then
		return { popup = "status", textKey = "fx.dodge", sound = "roll" }
	elseif kind == "no_stamina" then
		return {
			popup = "warn",
			textKey = "fx.no_stamina",
			sound = "no_stamina",
			punch = "no_stamina",
			target = "stamina",
		}
	elseif kind == "no_flask" then
		return { popup = "warn", textKey = "fx.no_flask", sound = "ui_denied", target = "flask" }
	elseif kind == "immune" then
		return { popup = "status", textKey = "fx.immune", sound = "guard" }
	elseif kind == "died" then
		return { sound = "asleep" }
	end
	return { popup = "status", textKey = "fx." .. kind }
end

--[[
	보스·중간 보스 BossCue → 예고음·흔들림. 예고음은 색마다 다르다(노랑 = 칼 뽑는 소리, 빨강 = 낮은 북 두 번).
]]
function FeelLogic.bossCue(kind: string, cue: { [string]: any }?): CuePlan
	local c = cue or {}
	if kind == "telegraph" then
		return { sound = if c.color == "red" then "telegraph_red" else "telegraph_yellow" }
	elseif kind == "imminent" then
		return {
			sound = "imminent",
			popup = if c.color == "red" then "now_red" else "now_yellow",
			textKey = if c.color == "red" then "cue.now_roll" else "cue.now_block",
		}
	elseif kind == "intro" then
		return { sound = "boss_intro" }
	elseif kind == "transition" then
		return { sound = "phase2", punch = "phase2", flash = true }
	elseif kind == "phase2" then
		return { punch = "phase2" }
	elseif kind == "stagger" or kind == "parried" then
		return { sound = "stagger" }
	elseif kind == "victory" then
		return { sound = "victory", punch = "victory", flash = true }
	end
	return {}
end

-- 알림 문구 키 → 효과음
local NOTIFY_SOUNDS: { [string]: string } = {
	["msg.lantern_first"] = "lantern_light",
	["msg.rested"] = "lantern_rest",
	["msg.level_up"] = "level_up",
	["msg.shadow_recovered"] = "recovered",
	["msg.tutorial_done"] = "victory",
	["msg.tutorial_step"] = "level_up",
	["msg.daily_claimed"] = "recovered",
	["msg.daily_claimed_cosmetic"] = "victory",
	["msg.quest_done"] = "level_up",
	["msg.cheer"] = "recovered",
}

-- 알림 문구 키 → 내 캐릭터 둘레 파티클
local NOTIFY_PARTICLES: { [string]: string } = {
	["msg.lantern_first"] = "lantern_light",
	["msg.rested"] = "lantern_rest",
	["msg.level_up"] = "level_up",
	["msg.cheer"] = "lantern_rest",
}

function FeelLogic.notifyCue(key: string): (string, string?)
	local sound = NOTIFY_SOUNDS[key]
	if sound == nil then
		sound = if key:sub(1, 4) == "err." then "ui_denied" else "toast"
	end
	return sound, NOTIFY_PARTICLES[key]
end

--[[
	소리 하나를 음 목록으로 편다(코드 합성). r: -1..1 난수(높낮이 흔들기). 같은 r 이면 같은 결과.
]]
function FeelLogic.soundPlan(sound: Feel.Sound, r: number): { Note }
	local base = sound.speed * (1 + sound.jitter * math.clamp(r, -1, 1))
	local notes = sound.notes or { 1 }
	local gap = sound.gap or 0
	local out: { Note } = {}
	for i, ratio in notes do
		-- 뒤 음일수록 조금 작게(울림이 줄어드는 느낌)
		table.insert(
			out,
			{ at = (i - 1) * gap, speed = base * ratio, volume = sound.volume * (1 - 0.08 * (i - 1)) }
		)
	end
	return out
end

-- 같은 소리를 cooldown 안에 또 내지 않는다
function FeelLogic.canPlay(sound: Feel.Sound, lastAt: number?, now: number): boolean
	local cooldown = sound.cooldown or 0
	return lastAt == nil or now - lastAt >= cooldown
end

-- i 번째(1부터) 팝업 자리(픽셀 오프셋). 위로 쌓고 좌우로 조금씩 흩는다. 결정적이라 테스트 가능.
function FeelLogic.popupOffset(i: number): (number, number)
	local spread = Feel.POPUP_SPREAD
	local slot = (i - 1) % Feel.POPUP_MAX
	local x = ((slot * 37) % spread) - spread / 2
	local y = -slot * Feel.POPUP_STACK
	return x, y
end

-- 파티클 예산(초당 상한). tokens 를 가진 작은 버킷.
export type Budget = { tokens: number, at: number, rate: number }

function FeelLogic.newBudget(rate: number?, now: number?): Budget
	local r = rate or Feel.PARTICLE_MAX_PER_SECOND
	return { tokens = r, at = now or 0, rate = r }
end

-- want 개를 내고 싶을 때 실제로 낼 수 있는 개수
function FeelLogic.take(budget: Budget, want: number, now: number): number
	local elapsed = math.max(0, now - budget.at)
	budget.tokens = math.min(budget.rate, budget.tokens + elapsed * budget.rate)
	budget.at = now
	local given = math.clamp(math.floor(want), 0, math.floor(budget.tokens))
	budget.tokens -= given
	return given
end

return FeelLogic
