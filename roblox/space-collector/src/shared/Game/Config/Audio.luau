--!strict
--[[
	사운드·이펙트 자리표시. 빈 문자열이면 재생하지 않는다.
	출시 전 StarRoad 가 직접 만들거나 라이선스를 확인한 에셋을 업로드해 id 를 채운다.
	(다른 게임의 효과음·음악을 가져오지 않는다.)
]]

return table.freeze({
	sounds = table.freeze({
		suck_loop = "",
		pop = "",
		discovery = "",
		tank_full = "",
		sell = "",
		upgrade = "",
		warp = "",
		boss_appear = "",
		boss_break = "",
		daily = "",
		ui_click = "",
	}),
	-- 이펙트 이름 → 파티클 색(자리표시 효과: 기본 파티클 + 색)
	effects = table.freeze({
		pop = { 255, 240, 160 },
		discovery = { 140, 255, 220 },
		sell = { 255, 220, 90 },
		upgrade = { 140, 200, 255 },
		warp = { 200, 160, 255 },
		boss_break = { 220, 140, 255 },
	}),
})
