/**
 * 서비스 워커 캐시 버전: 빌드 결과물 내용으로 해시를 만들어 sw.js 의 자리표시자를 채운다.
 * 내용이 바뀌면 캐시 이름이 바뀌어, 새 서비스 워커가 활성화될 때 예전 캐시가 지워진다.
 */
import { createHash } from 'node:crypto';
import { readFileSync, readdirSync, statSync, writeFileSync } from 'node:fs';
import { join, relative, sep } from 'node:path';

export const SW_FILE = 'sw.js';
export const BUILD_ID_PLACEHOLDER = '__SW_BUILD_ID__';
export const PRECACHE_PLACEHOLDER = '/* __SW_PRECACHE__ */';

export interface BuiltFile {
  /** dist 기준 상대 경로 (슬래시 구분) */
  path: string;
  content: Uint8Array | string;
}

/** 파일 경로·내용으로 만든 12자리 빌드 ID (순서 무관) */
export function computeBuildId(files: BuiltFile[]): string {
  const h = createHash('sha256');
  for (const f of [...files].sort((a, b) => (a.path < b.path ? -1 : 1))) {
    h.update(f.path);
    h.update('\0');
    h.update(f.content);
    h.update('\0');
  }
  return h.digest('hex').slice(0, 12);
}

/** sw.js 원본에 빌드 ID 와 미리 캐시할 파일 목록을 넣는다 */
export function injectSw(source: string, buildId: string, precache: string[]): string {
  if (!source.includes(BUILD_ID_PLACEHOLDER) || !source.includes(PRECACHE_PLACEHOLDER)) throw new Error('sw.js placeholders missing');
  const list = precache.map((p) => `, ${JSON.stringify(`./${p}`)}`).join('');
  return source.split(BUILD_ID_PLACEHOLDER).join(buildId).replace(PRECACHE_PLACEHOLDER, list);
}

function walk(root: string, dir = root): BuiltFile[] {
  return readdirSync(dir).flatMap((name) => {
    const p = join(dir, name);
    if (statSync(p).isDirectory()) return walk(root, p);
    return [{ path: relative(root, p).split(sep).join('/'), content: readFileSync(p) }];
  });
}

/** 빌드가 끝난 outDir 의 sw.js 를 갱신하고 빌드 ID 를 반환 */
export function stampServiceWorker(outDir: string): string {
  const files = walk(outDir).filter((f) => f.path !== SW_FILE);
  const id = computeBuildId(files);
  const precache = files.map((f) => f.path).filter((p) => p.startsWith('assets/') || p.startsWith('icons/'));
  const swPath = join(outDir, SW_FILE);
  writeFileSync(swPath, injectSw(readFileSync(swPath, 'utf8'), id, precache));
  return id;
}
