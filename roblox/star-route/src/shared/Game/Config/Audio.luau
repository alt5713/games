--!strict
--[[
	사운드·이펙트 자리표시. 빈 문자열이면 재생하지 않는다.
	출시 전 StarRoad 가 직접 만들거나 라이선스를 확인한 에셋을 업로드해 id 를 채운다.
	(다른 게임의 효과음·음악을 가져오지 않는다.)
]]

return table.freeze({
	sounds = table.freeze({
		laser_loop = "",
		crack = "",
		fizzle = "",
		overheat = "",
		pop = "",
		discovery = "",
		sell = "",
		buy = "",
		upgrade = "",
		warp_charge = "",
		warp = "",
		contract = "",
		raid_appear = "",
		raid_win = "",
		daily = "",
		cargo_full = "",
	}),
	-- 이펙트 이름 → 파티클 색(자리표시 효과: 기본 파티클 + 색)
	effects = table.freeze({
		crack = { 255, 230, 150 },
		pop = { 255, 240, 160 },
		discovery = { 140, 255, 220 },
		sell = { 255, 220, 90 },
		buy = { 160, 230, 140 },
		upgrade = { 140, 200, 255 },
		warp = { 200, 160, 255 },
		contract = { 255, 200, 120 },
		raid_win = { 255, 120, 140 },
		overheat = { 255, 90, 60 },
		plundered = { 230, 70, 90 },
	}),
})
