/// <reference types="vitest/config" />
import { defineConfig, type Plugin } from 'vite';
import { createHash } from 'node:crypto';

/** 빌드 결과물 목록으로 오프라인용 서비스 워커(sw.js)를 만든다. 외부 요청 없음. */
function offlineServiceWorker(): Plugin {
  return {
    name: 'gbv-offline-sw',
    apply: 'build',
    generateBundle(_opts, bundle) {
      const files = ['./', './index.html', './manifest.webmanifest', './icon.svg', './icon-192.png', './icon-512.png', './apple-touch-icon.png',
        ...Object.keys(bundle).filter((f) => f !== 'index.html').map((f) => './' + f)];
      const version = createHash('sha1').update(files.join('|') + Object.values(bundle).map((b) => ('code' in b ? b.code.length : 0)).join(',')).digest('hex').slice(0, 10);
      const code = `// 유리병 마을 오프라인 서비스 워커 (자동 생성)
const CACHE = 'gbv-${version}';
const PRECACHE = ${JSON.stringify(files)};
self.addEventListener('install', (e) => {
  // 새 버전은 열린 병(탭)이 모두 닫힌 뒤 바뀐다(실행 중인 옛 화면이 지연 로드 파일을 못 찾는 일 방지)
  e.waitUntil(caches.open(CACHE).then((c) => c.addAll(PRECACHE)));
});
self.addEventListener('activate', (e) => {
  e.waitUntil(caches.keys().then((keys) => Promise.all(keys.filter((k) => k.startsWith('gbv-') && k !== CACHE).map((k) => caches.delete(k)))).then(() => self.clients.claim()));
});
self.addEventListener('fetch', (e) => {
  const req = e.request;
  if (req.method !== 'GET' || new URL(req.url).origin !== self.location.origin) return;
  if (req.mode === 'navigate') {
    // 정상 응답만 오프라인용으로 저장(오류 페이지가 저장되면 오프라인에서 오류 화면이 뜸)
    e.respondWith(fetch(req).then((res) => { if (res.ok) { const copy = res.clone(); caches.open(CACHE).then((c) => c.put('./index.html', copy)); } return res; })
      .catch(() => caches.match('./index.html', { ignoreSearch: true, ignoreVary: true })));
    return;
  }
  // ignoreVary: 서버가 'Vary: Origin'을 보내면 모듈 스크립트(cors 요청)가 미리 받은 캐시와 안 맞아 오프라인에서 실패했음
  e.respondWith(caches.match(req, { ignoreSearch: true, ignoreVary: true }).then((hit) => hit || fetch(req).then((res) => {
    if (res.ok) { const copy = res.clone(); caches.open(CACHE).then((c) => c.put(req, copy)); }
    return res;
  })));
});
`;
      this.emitFile({ type: 'asset', fileName: 'sw.js', source: code });
    },
  };
}

export default defineConfig({
  base: './',
  plugins: [offlineServiceWorker()],
  build: {
    outDir: 'dist',
    target: 'es2020',
    // 지원 브라우저(ES2020)는 modulepreload를 지원하므로 폴리필을 빼서 첫 로드를 줄인다
    modulePreload: { polyfill: false },
    assetsInlineLimit: 0,
    sourcemap: false,
  },
  test: {
    include: ['tests/**/*.test.ts'],
    environment: 'node',
  },
});
