--!strict
--[[
	자유 모드(샌드박스) 규칙: 작업대 크기, 저장 칸, 작품 이름, 쇼케이스 전시.
	아동 안전: 작품 이름은 자유 입력 없이 정해진 목록에서만 고른다(필터링이 필요한 글자를 남에게 보이지 않음).
]]

local Board = require(script.Parent.Parent.Puzzle.Board)
local ProfileTemplate = require(script.Parent.Data.ProfileTemplate)
local Tuning = require(script.Parent.Config.Tuning)

type Profile = ProfileTemplate.Profile

local Sandbox = {}

Sandbox.SLOTS = table.freeze({ "slot1", "slot2", "slot3", "slot4", "slot5", "slot6", "slot7" })
Sandbox.COMFORT_EXTRA_SLOTS = 3 -- 편의 패스(comfort_pack)

-- 이 플레이어가 쓸 수 있는 저장 칸 수(편의 패스 +3, Premium +1). 이미 저장한 작품은 패스가 없어도 불러올 수 있다.
function Sandbox.slotsFor(passes: { [string]: boolean }): number
	local n = Tuning.SANDBOX_SLOTS
	if passes.comfort_pack then
		n += Sandbox.COMFORT_EXTRA_SLOTS
	end
	if passes.premium then
		n += 1
	end
	return math.min(n, #Sandbox.SLOTS)
end
Sandbox.TITLES = table.freeze({
	free = "자유 작품",
	house = "멋진 집",
	animal = "동물 친구",
	vehicle = "탈것",
	space = "우주 탐험",
	nature = "숲과 나무",
	robot = "로봇",
	castle = "성",
})

export type Config = { size: { x: number, y: number, z: number }, maxPieces: number }

function Sandbox.config(passes: { [string]: boolean }): Config
	if passes.big_plot then
		return { size = Tuning.SANDBOX_BIG_SIZE, maxPieces = Tuning.SANDBOX_BIG_MAX_PIECES }
	end
	return { size = Tuning.SANDBOX_SIZE, maxPieces = Tuning.SANDBOX_MAX_PIECES }
end

function Sandbox.newBoard(passes: { [string]: boolean }, allowed: { [string]: boolean }): Board.Board
	local config = Sandbox.config(passes)
	return Board.newSandbox(config.size, allowed, config.maxPieces)
end

function Sandbox.isSlot(slot: string): boolean
	return table.find(Sandbox.SLOTS, slot) ~= nil
end

function Sandbox.save(
	profile: Profile,
	slot: string,
	title: string,
	board: Board.Board,
	now: number,
	passes: { [string]: boolean }?
): (boolean, string?)
	if not Sandbox.isSlot(slot) then
		return false, "bad_slot"
	end
	if (table.find(Sandbox.SLOTS, slot) :: number) > Sandbox.slotsFor(passes or {}) then
		return false, "locked_slot"
	end
	if Sandbox.TITLES[title] == nil then
		return false, "bad_title"
	end
	if board.placedCount == 0 then
		return false, "empty"
	end
	profile.sandbox.builds[slot] = { name = title, items = Board.serialize(board), updatedAt = now }
	return true, nil
end

-- 저장된 작품을 판에 다시 놓는다(지금 쓸 수 없는 조각·범위 밖 칸은 빠짐). 반환: 놓은 개수
function Sandbox.load(profile: Profile, slot: string, board: Board.Board): number
	local build = profile.sandbox.builds[slot]
	if build == nil then
		return 0
	end
	Board.clear(board)
	local placed = Board.load(board, build.items)
	return placed
end

function Sandbox.publish(profile: Profile, slot: string): (boolean, string?)
	if slot == "" then
		profile.sandbox.published = ""
		return true, nil
	end
	if profile.sandbox.builds[slot] == nil then
		return false, "empty"
	end
	profile.sandbox.published = slot
	return true, nil
end

function Sandbox.published(profile: Profile): ProfileTemplate.Build?
	local slot = profile.sandbox.published
	if slot == "" then
		return nil
	end
	return profile.sandbox.builds[slot]
end

return Sandbox
