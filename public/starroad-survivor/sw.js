// 서비스 워커: 같은 출처 GET 요청을 네트워크 우선, 실패 시 캐시로 응답 (오프라인 재실행 지원).
// 아래 두 자리표시자는 빌드 때 scripts/sw-version.ts 가 채운다: 빌드마다 내용 해시로 캐시 이름이 바뀌고,
// 새 서비스 워커가 활성화되면 예전 버전 캐시를 지운다.
const BUILD_ID = '86c9cbb418da';
const PRECACHE = ['./', './index.html', './manifest.webmanifest' , "./assets/index-CgGF03Jn.js", "./assets/index-DP4lcedm.css", "./assets/phaser-DXXWZowi.js", "./icons/icon-192.png", "./icons/icon-512.png", "./icons/icon-maskable-512.png"];
const CACHE = `starroad-survivor-${BUILD_ID}`;
self.addEventListener('install', (e) => {
  e.waitUntil(caches.open(CACHE).then((c) => c.addAll(PRECACHE)).then(() => self.skipWaiting()));
});
self.addEventListener('activate', (e) => {
  e.waitUntil(
    caches
      .keys()
      .then((keys) => Promise.all(keys.filter((k) => k.startsWith('starroad-survivor-') && k !== CACHE).map((k) => caches.delete(k))))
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
