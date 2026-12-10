import { describe, expect, it } from 'vitest';
import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join } from 'node:path';

const SRC = join(import.meta.dirname, '../../src');

function filesUnder(dir: string, ext: RegExp): string[] {
  const out: string[] = [];
  for (const name of readdirSync(dir)) {
    const full = join(dir, name);
    if (statSync(full).isDirectory()) out.push(...filesUnder(full, ext));
    else if (ext.test(name)) out.push(full);
  }
  return out;
}

function imports(source: string): string[] {
  return [...source.matchAll(/(?:import|export)[^'"]*?from\s*['"]([^'"]+)['"]|import\s*['"]([^'"]+)['"]/g)].map((m) => m[1] ?? m[2] ?? '');
}

function stripStrings(source: string): string {
  return source.replace(/\/\/.*$/gm, '').replace(/'(?:\\.|[^'\\])*'|"(?:\\.|[^"\\])*"|`(?:\\.|[^`\\])*`/g, "''");
}

describe('layering: core and content stay free of rendering and the DOM', () => {
  const core = filesUnder(join(SRC, 'core'), /\.ts$/);
  const content = filesUnder(join(SRC, 'content'), /\.ts$/);

  it('finds the source files', () => {
    expect(core.length).toBeGreaterThan(8);
    expect(content.length).toBeGreaterThanOrEqual(3);
  });

  it('src/core imports only core and content modules, never pixi.js, render or ui', () => {
    for (const file of core) {
      for (const spec of imports(readFileSync(file, 'utf8'))) {
        expect(spec, `${file} imports ${spec}`).toMatch(/^\.\/|^\.\.\/content\//);
        expect(spec).not.toMatch(/pixi\.js|\/render\b|\/ui\b/);
      }
    }
  });

  it('src/core and src/content never touch document or window', () => {
    for (const file of [...core, ...content]) {
      const code = stripStrings(readFileSync(file, 'utf8'));
      expect(/\b(document|window|HTMLElement|localStorage)\b/.test(code), file).toBe(false);
    }
  });

  it('src/content holds data only: no imports beyond core types', () => {
    for (const file of content) {
      const src = readFileSync(file, 'utf8');
      for (const spec of imports(src)) expect(spec, `${file} imports ${spec}`).toMatch(/^\.\.\/core\/types\.ts$/);
      for (const line of src.split('\n').filter((l) => l.startsWith('import'))) expect(line).toMatch(/^import type /);
    }
  });
});

describe('theme tokens: render and ui code carries no colour literals of its own', () => {
  const files = [...filesUnder(join(SRC, 'render'), /\.ts$/), ...filesUnder(join(SRC, 'ui'), /\.(ts|css)$/)];

  it('no #hex, 0xhex, rgb() or hsl() in render/ui (colours come from src/content/theme.ts)', () => {
    for (const file of files) {
      const code = readFileSync(file, 'utf8');
      const hits = code.match(/#[0-9a-fA-F]{3,8}\b|0x[0-9a-fA-F]{6}\b|\brgba?\(|\bhsla?\(/g) ?? [];
      expect(hits, file).toEqual([]);
    }
  });
});
