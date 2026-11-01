--!strict
--[[
	진행·보상 규칙(순수 함수). 프로필을 바꾸는 모든 규칙이 여기 있고 Lune 으로 테스트한다.
	시간은 서버 시계(os.time)만 받는다. 날짜·주는 UTC 기준.
]]

local Engine = script.Parent.Parent.Engine
local Day = require(Engine.Util.Day)
local Hash = require(Engine.Util.Hash)

local Levels = require(script.Parent.Parent.Levels)
local Pieces = require(script.Parent.Parent.Puzzle.Pieces)
local Stars = require(script.Parent.Parent.Puzzle.Stars)

local Config = script.Parent.Config
local Monetization = require(Config.Monetization)
local Skins = require(Config.Skins)
local Tuning = require(Config.Tuning)

local ProfileTemplate = require(script.Parent.Data.ProfileTemplate)

type Profile = ProfileTemplate.Profile
type Level = Levels.Level

local Progress = {}

-- ── 캠페인 ───────────────────────────────────────────────

function Progress.record(profile: Profile, levelId: string): ProfileTemplate.LevelRecord?
	return profile.levels[levelId]
end

function Progress.isPassed(profile: Profile, level: Level): boolean
	local record = profile.levels[level.id]
	return record ~= nil and (record.stars > 0 or record.skipped)
end

function Progress.isUnlocked(profile: Profile, number: number): boolean
	if number <= 1 then
		return true
	end
	local previous = Levels.byNumber(number - 1)
	if previous == nil or Levels.byNumber(number) == nil then
		return false
	end
	return Progress.isPassed(profile, previous)
end

function Progress.totalStars(profile: Profile): number
	local total = 0
	for _, record in profile.levels do
		total += record.stars
	end
	return total
end

export type ClearOutcome = { firstClear: boolean, improved: boolean, gained: number, stars: number }

-- 캠페인 레벨 완성 기록. score 는 Stars.compute 결과.
function Progress.recordClear(
	profile: Profile,
	level: Level,
	score: Stars.Score,
	run: Stars.Run
): ClearOutcome
	local record = profile.levels[level.id]
	local firstClear = record == nil or record.stars == 0
	if record == nil then
		record = { stars = 0, bestTime = 0, bestMoves = 0, bestPieces = 0, clears = 0, skipped = false }
		profile.levels[level.id] = record
	end
	local r = record :: ProfileTemplate.LevelRecord
	local before = r.stars
	r.clears += 1
	r.skipped = false
	if score.stars > r.stars then
		r.stars = score.stars
	end
	if r.bestTime == 0 or run.time < r.bestTime then
		r.bestTime = math.max(1, math.floor(run.time))
	end
	if r.bestMoves == 0 or run.moves < r.bestMoves then
		r.bestMoves = run.moves
	end
	if r.bestPieces == 0 or run.pieces < r.bestPieces then
		r.bestPieces = run.pieces
	end
	return { firstClear = firstClear, improved = r.stars > before, gained = r.stars - before, stars = r.stars }
end

-- 오늘 남은 무료 건너뛰기(UTC 자정 충전)
function Progress.freeSkipsLeft(profile: Profile, now: number): number
	local today = Day.index(now)
	if profile.skips.day ~= today then
		profile.skips.day = today
		profile.skips.freeUsed = 0
	end
	return math.max(0, Tuning.FREE_SKIPS_PER_DAY - profile.skips.freeUsed)
end

-- 건너뛰기에 무엇을 쓸지. 무료 스킵은 그 판을 FREE_SKIP_MIN_SECONDS 이상 해 봤을 때만(바로 넘기기 방지).
-- 반환: 가능 여부, 출처("free" | "token") 또는 실패 이유("wait" | "no_token"), 무료 스킵까지 남은 초
function Progress.skipSource(profile: Profile, now: number, elapsed: number): (boolean, string, number)
	local free = Progress.freeSkipsLeft(profile, now)
	local waitLeft = math.max(0, Tuning.FREE_SKIP_MIN_SECONDS - elapsed)
	if free > 0 and waitLeft <= 0 then
		return true, "free", 0
	end
	if profile.skipTokens > 0 then
		return true, "token", 0
	end
	if free > 0 then
		return false, "wait", waitLeft
	end
	return false, "no_token", 0
end

-- 열려 있고 아직 못 깬 레벨을 별 0개로 통과 처리한다.
-- now·elapsed 를 주면 무료 스킵(하루 1개)을 먼저 쓰고, 없으면 스킵 토큰만 쓴다.
function Progress.useSkip(profile: Profile, level: Level, now: number?, elapsed: number?): (boolean, string?)
	if not Progress.isUnlocked(profile, level.number) then
		return false, "locked"
	end
	if Progress.isPassed(profile, level) then
		return false, "already_passed"
	end
	if now ~= nil then
		local ok, source = Progress.skipSource(profile, now, elapsed or 0)
		if not ok then
			return false, source
		end
		if source == "free" then
			profile.skips.freeUsed += 1
		else
			profile.skipTokens -= 1
		end
	else
		if profile.skipTokens <= 0 then
			return false, "no_token"
		end
		profile.skipTokens -= 1
	end
	profile.levels[level.id] =
		{ stars = 0, bestTime = 0, bestMoves = 0, bestPieces = 0, clears = 0, skipped = true }
	return true, nil
end

-- 퍼즐에서 한 번이라도 통과한 레벨에 나온 조각 + 시작 조각 = 자유 모드 재료
function Progress.unlockedPieces(profile: Profile): { [string]: boolean }
	local set: { [string]: boolean } = {}
	for _, def in Pieces.list do
		if def.starter then
			set[def.key] = true
		end
	end
	for _, level in Levels.list do
		if Progress.isPassed(profile, level) then
			for key in level.pieces do
				set[key] = true
			end
		end
	end
	return set
end

-- ── 진행 중인 판 저장(재접속 시 복원) ─────────────────────
-- 캠페인·오늘의 퍼즐만 저장한다. 주간·대결은 기록 경쟁이라 끊기면 처음부터(시간 조작 방지).

Progress.RESUME_MODES = table.freeze({ campaign = true, daily = true })
Progress.RESUME_MAX_AGE = 7 * 86400 -- 이보다 오래된 판은 버린다(예시 데이터)
Progress.RESUME_MAX_ELAPSED = 24 * 3600

export type ResumeInput = {
	levelId: string,
	mode: string,
	items: { ProfileTemplate.BuildItem },
	moves: number,
	elapsed: number,
	hintsUsed: number,
}

function Progress.saveResume(profile: Profile, now: number, input: ResumeInput)
	if not Progress.RESUME_MODES[input.mode] or Levels.byId[input.levelId] == nil then
		Progress.clearResume(profile)
		return
	end
	local items = {}
	for _, item in input.items do
		table.insert(items, { piece = item.piece, rot = item.rot, x = item.x, y = item.y, z = item.z })
	end
	profile.resume = {
		levelId = input.levelId,
		mode = input.mode,
		day = Day.index(now),
		items = items,
		moves = math.max(0, math.floor(input.moves)),
		elapsed = math.clamp(input.elapsed, 0, Progress.RESUME_MAX_ELAPSED),
		hintsUsed = math.max(0, math.floor(input.hintsUsed)),
		savedAt = now,
	}
end

function Progress.clearResume(profile: Profile)
	profile.resume = ProfileTemplate.emptyResume()
end

-- 지금 이어서 할 수 있는 판(없으면 nil). 레벨이 잠겼거나, 오래됐거나, 오늘의 퍼즐 날짜가 지났으면 버린다.
function Progress.resumeFor(profile: Profile, now: number): (ProfileTemplate.Resume?, Level?)
	local resume = profile.resume
	local level = Levels.byId[resume.levelId]
	if level == nil or not Progress.RESUME_MODES[resume.mode] then
		return nil, nil
	end
	if now - resume.savedAt > Progress.RESUME_MAX_AGE or resume.savedAt > now + 60 then
		return nil, nil
	end
	if resume.mode == "campaign" and not Progress.isUnlocked(profile, level.number) then
		return nil, nil
	end
	if
		resume.mode == "daily"
		and (resume.day ~= Day.index(now) or Progress.dailyLevel(Day.index(now)).id ~= level.id)
	then
		return nil, nil
	end
	return resume, level
end

-- ── 힌트 ────────────────────────────────────────────────

function Progress.refreshHints(profile: Profile, now: number)
	local today = Day.index(now)
	if profile.hints.day ~= today then
		profile.hints.day = today
		profile.hints.freeUsed = 0
	end
end

function Progress.freeHintsLeft(profile: Profile, now: number): number
	Progress.refreshHints(profile, now)
	return math.max(0, Tuning.FREE_HINTS_PER_DAY - profile.hints.freeUsed)
end

-- 반환: 사용 가능 여부, 출처("pass" | "free" | "token")
function Progress.hintSource(profile: Profile, now: number, unlimited: boolean): (boolean, string?)
	if unlimited then
		return true, "pass"
	end
	if Progress.freeHintsLeft(profile, now) > 0 then
		return true, "free"
	end
	if profile.hints.tokens > 0 then
		return true, "token"
	end
	return false, nil
end

function Progress.consumeHint(profile: Profile, now: number, unlimited: boolean): (boolean, string?)
	local ok, source = Progress.hintSource(profile, now, unlimited)
	if not ok then
		return false, nil
	end
	if source == "free" then
		profile.hints.freeUsed += 1
	elseif source == "token" then
		profile.hints.tokens -= 1
	end
	profile.hints.used += 1
	return true, source
end

-- ── 개발자 상품 지급(ReceiptProcessor 핸들러가 프로필 사본에 부른다) ──

function Progress.grantProduct(profile: Profile, key: string): boolean
	local product = Monetization.productByKey[key]
	if product == nil then
		return false
	end
	if product.hintTokens then
		profile.hints.tokens += product.hintTokens
	end
	if product.skipTokens then
		profile.skipTokens += product.skipTokens
	end
	return true
end

-- ── 오늘의 퍼즐 / 주간 대결 (Creator Rewards: 매일 일찍 켤 이유) ──

-- 오늘의 퍼즐은 진행도와 상관없이 누구나 연다. 그래서 마스터 단계(34~)는 넣지 않는다(신규 유저가 막히지 않게).
Progress.DAILY_POOL_FIRST = 4
Progress.DAILY_POOL_LAST = Levels.STAGES.trap.last

function Progress.dailyLevel(day: number): Level
	local pool = Progress.DAILY_POOL_LAST - Progress.DAILY_POOL_FIRST + 1
	local rng = Hash.rng(Hash.string("daily:" .. tostring(day)))
	return Levels.list[Progress.DAILY_POOL_FIRST - 1 + Hash.int(rng, pool)]
end

export type DailyOutcome = { first: boolean, streak: number, rewardHints: number }

function Progress.recordDaily(profile: Profile, now: number): DailyOutcome
	local today = Day.index(now)
	local daily = profile.daily
	if daily.lastDay == today then
		return { first = false, streak = daily.streak, rewardHints = 0 }
	end
	daily.streak = if daily.lastDay == today - 1 then daily.streak + 1 else 1
	daily.lastDay = today
	daily.best = math.max(daily.best, daily.streak)
	daily.clears += 1
	profile.hints.tokens += Tuning.DAILY_REWARD_HINTS
	return { first = true, streak = daily.streak, rewardHints = Tuning.DAILY_REWARD_HINTS }
end

function Progress.dailyDone(profile: Profile, now: number): boolean
	return profile.daily.lastDay == Day.index(now)
end

-- 월요일 시작 주 번호(1970-01-01 은 목요일)
function Progress.weekIndex(now: number): number
	return (Day.index(now) + 3) // 7
end

function Progress.weeklyLevel(week: number): Level
	local stage = Levels.STAGES.trap
	local rng = Hash.rng(Hash.string("weekly:" .. tostring(week)))
	return Levels.list[stage.first - 1 + Hash.int(rng, stage.last - stage.first + 1)]
end

-- 사람이 실제로 놓을 수 있는 속도인지(조각당 최소 시간)
function Progress.plausibleTime(level: Level, time: number): boolean
	return time >= level.stars.pieces * Tuning.MIN_SECONDS_PER_PIECE
end

-- 반환: 이번 주 기록이 좋아졌는지
function Progress.recordWeekly(profile: Profile, now: number, time: number): boolean
	local week = Progress.weekIndex(now)
	local t = math.max(1, math.floor(time * 10)) -- 0.1초 단위
	if profile.weekly.week ~= week then
		profile.weekly.week = week
		profile.weekly.bestTime = t
		return true
	end
	if profile.weekly.bestTime == 0 or t < profile.weekly.bestTime then
		profile.weekly.bestTime = t
		return true
	end
	return false
end

-- ── 쇼케이스 좋아요 ──────────────────────────────────────

function Progress.canLike(profile: Profile, now: number, targetUserId: number): (boolean, string?)
	local today = Day.index(now)
	if profile.likes.day ~= today then
		profile.likes.day = today
		profile.likes.given = {}
	end
	if table.find(profile.likes.given, targetUserId) then
		return false, "already"
	end
	if #profile.likes.given >= Tuning.LIKES_PER_DAY then
		return false, "limit"
	end
	return true, nil
end

function Progress.recordLike(
	giver: Profile,
	receiver: Profile,
	now: number,
	receiverUserId: number
): (boolean, string?)
	local ok, reason = Progress.canLike(giver, now, receiverUserId)
	if not ok then
		return false, reason
	end
	table.insert(giver.likes.given, receiverUserId)
	receiver.likes.received += 1
	return true, nil
end

-- ── 스킨 ────────────────────────────────────────────────

-- 반환: 쓸 수 있는지, 못 쓰면 이유("need_pass" | "need_invite")
function Progress.skinAvailable(
	profile: Profile,
	skin: Skins.Skin,
	passes: { [string]: boolean }
): (boolean, string?)
	if skin.pass and not passes[skin.pass] then
		return false, "need_pass"
	end
	if skin.unlock == "invite" and not profile.invite.rewarded then
		return false, "need_invite"
	end
	if skin.unlock == "login" and not profile.unlocks[skin.key] then
		return false, "need_login"
	end
	if skin.unlock == "premium" and not passes.premium then
		return false, "need_premium"
	end
	return true, nil
end

function Progress.setSkin(profile: Profile, key: string, passes: { [string]: boolean }): (boolean, string?)
	local skin = Skins.byKey[key]
	if skin == nil then
		return false, "unknown"
	end
	local ok, reason = Progress.skinAvailable(profile, skin, passes)
	if not ok then
		return false, reason
	end
	profile.skin = key
	return true, nil
end

function Progress.skinFor(profile: Profile, passes: { [string]: boolean }): string
	local skin = Skins.byKey[profile.skin]
	if skin == nil or not Progress.skinAvailable(profile, skin, passes) then
		return Skins.DEFAULT
	end
	return skin.key
end

-- ── 친구 대결 ────────────────────────────────────────────

function Progress.recordVersus(profile: Profile, won: boolean)
	profile.versus.played += 1
	if won then
		profile.versus.wins += 1
	end
end

return Progress
