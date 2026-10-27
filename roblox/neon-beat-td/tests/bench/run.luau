--!strict
-- 부하 벤치마크 CLI: lune run tests/bench/run.luau
local Bench = require("./LoadBench")

for _, case in { { 50, 20 }, { 200, 40 }, { 300, 60 } } do
	local r = Bench.run(case[1], case[2], 200)
	print(
		string.format(
			"enemies=%3d units=%2d  avg fixed step = %.3f ms  (20Hz 예산 50ms)",
			r.enemies,
			r.placed,
			r.avgMs
		)
	)
end
