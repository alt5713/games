--!strict
--[[
	11~20 빙글빙글 공방(회전 필수). 회전 없이는 풀 수 없다(tests/levels.spec.luau 에서 검사).
	R: 위에서 보며 90도 돌리기, T: 앞으로 90도 눕히기/세우기.
]]

local LevelData = require(script.Parent.LevelData)

local part: LevelData.Part = {
	stage = "rotation",
	levels = {
		{
			id = "r11_little_rocket",
			name = "작은 로켓",
			tip = "T 키로 막대를 세워 보세요.",
			layers = {
				{ "<#>" },
				{ ".#." },
				{ ".#." },
				{ ".#." },
			},
			pieces = { bar3 = 1, wedge1 = 2, cube = 1 },
			stars = { pieces = 4, moves = 6, time = 60 },
		},
		{
			id = "r12_stairs",
			name = "계단",
			tip = "R 키로 막대 방향을 바꿀 수 있어요.",
			layers = {
				{ "#", "#", "#" },
				{ "#", "#", "." },
				{ "#", ".", "." },
			},
			pieces = { bar3 = 1, bar2 = 1, cube = 1 },
			stars = { pieces = 3, moves = 5, time = 50 },
		},
		{
			id = "r13_cat",
			name = "앉은 고양이",
			layers = {
				{ "###", "###" },
				{ "#.#", "..#" },
				{ "#.v", "..^" },
			},
			pieces = { bar3 = 2, bar2 = 2, wedge1 = 2 },
			stars = { pieces = 6, moves = 9, time = 90 },
		},
		{
			id = "r14_fish",
			name = "뻐끔 물고기",
			layers = {
				{ "#.##." },
				{ "####>" },
				{ "#.##." },
			},
			pieces = { bar3 = 3, cube = 1, wedge1 = 1 },
			stars = { pieces = 5, moves = 7, time = 80 },
		},
		{
			id = "r15_peak_house",
			name = "뾰족 지붕 집",
			layers = {
				{ "##", "##", "##" },
				{ "##", "##", "##" },
				{ "<>", "<>", "<>" },
			},
			pieces = { bar3 = 4, roof2 = 3 },
			stars = { pieces = 7, moves = 10, time = 100 },
		},
		{
			id = "r16_big_tree",
			name = "큰 나무",
			layers = {
				{ "...", ".#.", "..." },
				{ "...", ".#.", "..." },
				{ "...", ".#.", "..." },
				{ "###", "###", "###" },
				{ ".#.", "###", ".#." },
			},
			pieces = { bar3 = 4, tee4 = 1, cube = 2 },
			stars = { pieces = 6, moves = 9, time = 100 },
		},
		{
			id = "r17_starship",
			name = "별빛 우주선",
			layers = {
				{ "..^..", ".###.", "#####", "#.#.#" },
				{ ".....", "..#..", "..#..", "....." },
			},
			pieces = { tee4 = 2, bar3 = 1, bar2 = 1, cube = 3, wedge1 = 1 },
			stars = { pieces = 7, moves = 10, time = 110 },
		},
		{
			id = "r18_bunny",
			name = "깡총 토끼",
			layers = {
				{ "##", "##" },
				{ "##", "##" },
				{ ".#", ".#" },
				{ ".#", ".#" },
			},
			pieces = { square4 = 2, bar2 = 2 },
			stars = { pieces = 4, moves = 6, time = 70 },
		},
		{
			id = "r19_tower",
			name = "망루",
			layers = {
				{ "###", "#.#", "###" },
				{ "###", "#.#", "###" },
				{ "#.#", "...", "#.#" },
			},
			pieces = { bar3 = 4, bar2 = 4 },
			stars = { pieces = 8, moves = 11, time = 120 },
		},
		{
			id = "r20_car",
			name = "통통 자동차",
			layers = {
				{ "####", "####" },
				{ "<##>", "<##>" },
			},
			pieces = { square4 = 2, ramp2 = 4 },
			stars = { pieces = 6, moves = 9, time = 100 },
		},
	},
}

return part
