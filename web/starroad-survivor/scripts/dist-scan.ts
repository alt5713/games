/**
 * 배포 빌드(dist/)에 개발 전용 디버그·치트 코드가 남았는지 검사한다.
 * scripts/check-dist.ts(빌드 직후)와 tests/unit/dist.test.ts 가 함께 쓴다.
 */
import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join, relative } from 'node:path';

/** 배포 빌드에 있으면 안 되는 표식 (debug.ts·World 디버그 필드·E2E 훅) */
export const FORBIDDEN: { label: string; re: RegExp; appOnly?: boolean }[] = [
  { label: 'debug 모듈 표식', re: /SR_DEBUG_HOOKS/ },
  { label: 'window.__app 노출', re: /__app\b/ },
  // Phaser 자체에 'debug' 옵션 문자열이 있으므로 우리 코드 청크에서만 검사
  { label: '?debug 파라미터 처리', re: /["'`]debug["'`]|debug=1/, appOnly: true },
  { label: '디버그 패널', re: /debug-panel/ },
  { label: '무적 치트 필드', re: /\.god\b/ },
  { label: '소스맵', re: /sourceMappingURL/ },
];

export interface Finding {
  file: string;
  label: string;
}

export function scanDist(root: string): Finding[] {
  const out: Finding[] = [];
  const walk = (dir: string) => {
    for (const name of readdirSync(dir)) {
      const p = join(dir, name);
      if (statSync(p).isDirectory()) walk(p);
      else if (/\.(js|html|css|webmanifest|json)$/.test(name)) {
        const text = readFileSync(p, 'utf8');
        const vendor = /^phaser-/.test(name);
        for (const f of FORBIDDEN) if (!(f.appOnly && vendor) && f.re.test(text)) out.push({ file: relative(root, p), label: f.label });
      } else if (name.endsWith('.map')) out.push({ file: relative(root, p), label: '소스맵 파일' });
    }
  };
  walk(root);
  return out;
}
