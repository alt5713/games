// 최소 서비스 워커: 같은 출처 GET 요청을 네트워크 우선, 실패 시 캐시로 응답 (오프라인 재실행 지원).
// 0.2.0-aca95840 와 프리캐시 목록은 빌드 때 scripts/sw-build.ts 가 결과물 해시로 채운다
// → 배포마다 캐시 이름이 바뀌고, activate 에서 예전 캐시를 지운다.
const CACHE = 'beat-conveyor-0.2.0-aca95840';
const PRECACHE = ["./","./assets/index-B70sJj9w.js","./assets/index-W7QXk5Kb.css","./assets/phaser-DXXWZowi.js","./icons/icon-192.png","./icons/icon-512.png","./icons/icon-maskable-512.png","./index.html","./manifest.webmanifest"];
self.addEventListener('install', (e) => {
  e.waitUntil(caches.open(CACHE).then((c) => c.addAll(PRECACHE)).then(() => self.skipWaiting()));
});
self.addEventListener('activate', (e) => {
  e.waitUntil(
    caches
      .keys()
      .then((keys) => Promise.all(keys.filter((k) => k.startsWith('beat-conveyor-') && k !== CACHE).map((k) => caches.delete(k))))
      .then(() => self.clients.claim()),
  );
});
self.addEventListener('fetch', (e) => {
  const req = e.request;
  if (req.method !== 'GET' || new URL(req.url).origin !== self.location.origin) return;
  e.respondWith(
    fetch(req)
      .then((res) => {
        if (res.ok) {
          const copy = res.clone();
          caches.open(CACHE).then((c) => c.put(req, copy));
        }
        return res;
      })
      .catch(() => caches.match(req).then((r) => r || caches.match('./index.html'))),
  );
});
