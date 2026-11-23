-- 코스 이음(간격·높이·빠듯함)과 스테이지 난이도를 표로 출력한다: lune run tests/tools/course-report.luau
local Course = require("../../src/shared/Course")
local d = Course.build()
for _, l in d.links do
  print(string.format("s%02d %-5s %-10s->%-10s gap %5.2f rise %5.2f tight %.2f", l.stage, l.kind, l.from.kind..":"..l.from.shape, l.to.kind..":"..l.to.shape, l.gap, l.rise, l.tightness))
end
for i, s in d.stages do print(i, s.name, s.difficulty, table.concat(s.obstacles, ",")) end
for i=0,24 do local c=d.checkpoints[i]; print("cp",i, math.floor(c.x), math.floor(c.top), math.floor(c.z)) end
print(#d.pieces, Course.fingerprint(d))
