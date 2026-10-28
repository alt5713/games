import { describe, expect, it } from 'vitest';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { computeBuildId, renderServiceWorker } from '../../scripts/sw-build';

describe('service worker cache version', () => {
  const files = [{ path: 'index.html', content: '<html>' }, { path: 'assets/a.js', content: 'x' }];

  it('changes whenever a file or the version changes, and ignores file order', () => {
    const id = computeBuildId('1.0.0', files);
    expect(id).toMatch(/^1\.0\.0-[0-9a-f]{8}$/);
    expect(computeBuildId('1.0.0', [...files].reverse())).toBe(id);
    expect(computeBuildId('1.0.1', files)).not.toBe(id);
    expect(computeBuildId('1.0.0', [{ ...files[0], content: '<html >' }, files[1]])).not.toBe(id);
  });

  it('renders the real public/sw.js template', () => {
    const tpl = readFileSync(join(__dirname, '../../public/sw.js'), 'utf8');
    const out = renderServiceWorker(tpl, '9.9.9-deadbeef', ['./index.html']);
    expect(out).toContain("const CACHE = 'beat-conveyor-9.9.9-deadbeef'");
    expect(out).toContain('const PRECACHE = ["./","./index.html"]');
    expect(() => renderServiceWorker('nothing', 'x', [])).toThrow();
  });
});
