import { describe, expect, it } from 'vitest';
import { mkdtempSync, readFileSync, rmSync, writeFileSync, mkdirSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { build } from 'vite';
import { scanDist } from '../../scripts/dist-scan';
import { BUILD_ID_PLACEHOLDER, PRECACHE_PLACEHOLDER, computeBuildId, injectSw } from '../../scripts/sw-version';

const ROOT = fileURLToPath(new URL('../../', import.meta.url));

/** 배포 모드로 임시 폴더에 실제 빌드한다 (NODE_ENV=production → import.meta.env.DEV=false) */
async function prodBuild(outDir: string): Promise<void> {
  const prev = process.env.NODE_ENV;
  process.env.NODE_ENV = 'production';
  try {
    await build({ root: ROOT, configFile: join(ROOT, 'vite.config.ts'), logLevel: 'silent', mode: 'production', build: { outDir, emptyOutDir: true } });
  } finally {
    process.env.NODE_ENV = prev;
  }
}

describe('배포 빌드 보안 검사', () => {
  it('검사기는 표식을 실제로 찾아낸다 (가짜 dist)', () => {
    const d = mkdtempSync(join(tmpdir(), 'sr-scan-'));
    mkdirSync(join(d, 'assets'));
    writeFileSync(join(d, 'assets', 'index-x.js'), 'window.__app=a;console.info("SR_DEBUG_HOOKS");new URLSearchParams(s).has("debug");w.god=!0');
    writeFileSync(join(d, 'assets', 'phaser-x.js'), 'var o={debug:"debug"}');
    writeFileSync(join(d, 'assets', 'index-x.js.map'), '{}');
    const labels = scanDist(d).map((f) => f.label);
    expect(labels).toEqual(expect.arrayContaining(['debug 모듈 표식', 'window.__app 노출', '?debug 파라미터 처리', '무적 치트 필드', '소스맵 파일']));
    // Phaser 청크의 'debug' 옵션 문자열은 허용
    expect(scanDist(d).filter((f) => f.file.includes('phaser'))).toEqual([]);
    rmSync(d, { recursive: true, force: true });
  });

  it(
    '실제 배포 빌드에 디버그·치트 코드가 없고, sw.js 캐시 버전이 내용 해시로 채워진다',
    async () => {
      const out = mkdtempSync(join(tmpdir(), 'sr-dist-'));
      try {
        await prodBuild(out);
        expect(scanDist(out)).toEqual([]);
        const sw = readFileSync(join(out, 'sw.js'), 'utf8');
        expect(sw).not.toContain(BUILD_ID_PLACEHOLDER);
        expect(sw).not.toContain(PRECACHE_PLACEHOLDER);
        expect(sw).toMatch(/const BUILD_ID = '[0-9a-f]{12}'/);
        expect(sw).toMatch(/"\.\/assets\/index-[\w-]+\.js"/);
        const html = readFileSync(join(out, 'index.html'), 'utf8');
        expect(html).not.toMatch(/__app|debug/);
      } finally {
        rmSync(out, { recursive: true, force: true });
      }
    },
    180_000,
  );
});

describe('서비스 워커 캐시 버전', () => {
  const files = [
    { path: 'index.html', content: '<html>' },
    { path: 'assets/index-a.js', content: 'console.log(1)' },
  ];
  it('내용이 같으면 같은 ID(순서 무관), 한 바이트라도 바뀌면 다른 ID', () => {
    const a = computeBuildId(files);
    expect(a).toMatch(/^[0-9a-f]{12}$/);
    expect(computeBuildId([...files].reverse())).toBe(a);
    expect(computeBuildId([files[0], { ...files[1], content: 'console.log(2)' }])).not.toBe(a);
    expect(computeBuildId([files[0], { ...files[1], path: 'assets/index-b.js' }])).not.toBe(a);
  });
  it('sw.js 자리표시자를 채운다 (원본 public/sw.js)', () => {
    const src = readFileSync(join(ROOT, 'public', 'sw.js'), 'utf8');
    const out = injectSw(src, 'abc123def456', ['assets/x.js']);
    expect(out).toContain("const BUILD_ID = 'abc123def456'");
    expect(out).toContain('"./assets/x.js"');
    expect(out).not.toContain('__SW_');
    // 예전 버전 캐시를 지우는 activate 처리가 있다
    expect(out).toMatch(/startsWith\('starroad-survivor-'\) && k !== CACHE/);
    expect(() => injectSw('no placeholders', 'x', [])).toThrow();
  });
});
