/**
 * 빌드 후 서비스 워커 캐시 버전 갱신.
 * public/sw.js 의 자리표시자(__BUILD_ID__, 프리캐시 목록)를 빌드 결과물 내용 해시로 바꾼다.
 * → 배포할 때마다 캐시 이름이 바뀌어 예전 캐시가 activate 단계에서 지워진다.
 */
import { createHash } from 'node:crypto';
import { readdirSync, readFileSync, statSync, writeFileSync } from 'node:fs';
import { join, relative, sep } from 'node:path';

export const SW_FILE = 'sw.js';
export const BUILD_ID_PLACEHOLDER = '__BUILD_ID__';
export const PRECACHE_PLACEHOLDER = "/*__PRECACHE__*/['./']";

export interface DistFile {
  path: string;
  content: Buffer | string;
}

/** 패키지 버전 + 결과물(경로·내용) 해시 8자리. 파일 하나만 바뀌어도 달라진다. */
export function computeBuildId(version: string, files: DistFile[]): string {
  const h = createHash('sha256');
  for (const f of [...files].sort((a, b) => a.path.localeCompare(b.path))) {
    h.update(f.path);
    h.update('\0');
    h.update(f.content);
    h.update('\0');
  }
  return `${version}-${h.digest('hex').slice(0, 8)}`;
}

export function renderServiceWorker(template: string, buildId: string, precache: string[]): string {
  if (!template.includes(BUILD_ID_PLACEHOLDER) || !template.includes(PRECACHE_PLACEHOLDER)) throw new Error('sw.js placeholders missing');
  return template.split(BUILD_ID_PLACEHOLDER).join(buildId).replace(PRECACHE_PLACEHOLDER, JSON.stringify(['./', ...precache]));
}

function walk(dir: string): string[] {
  return readdirSync(dir).flatMap((name) => {
    const p = join(dir, name);
    return statSync(p).isDirectory() ? walk(p) : [p];
  });
}

/** outDir 의 sw.js 를 실제 빌드 ID/프리캐시 목록으로 다시 쓴다. 반환: buildId */
export function stampServiceWorker(outDir: string, version: string): string {
  const swPath = join(outDir, SW_FILE);
  const files = walk(outDir)
    .filter((p) => p !== swPath)
    .map((p) => ({ path: relative(outDir, p).split(sep).join('/'), content: readFileSync(p) }));
  const id = computeBuildId(version, files);
  const precache = files.map((f) => `./${f.path}`).sort();
  writeFileSync(swPath, renderServiceWorker(readFileSync(swPath, 'utf8'), id, precache));
  return id;
}
