// Hält alle App-Dateien auf dem Gerät vor, damit die App ohne Internet startet.
// Bei jeder Änderung an einer Datei die VERSION erhöhen, sonst sieht das iPad die neue Fassung nicht.
const VERSION = '1.1.0';
const CACHE = `mein-tresor-${VERSION}`;
const FILES = ['./', 'app.css', 'app.js', 'ui.js', 'crypto.js', 'store.js', 'merge.js', 'password.js', 'passkey.js', 'words.js',
  'manifest.webmanifest', 'icon-180.png', 'icon-192.png', 'icon-512.png'];

self.addEventListener('install', (e) => {
  e.waitUntil(caches.open(CACHE).then((c) => c.addAll(FILES.map((f) => new Request(f, { cache: 'reload' })))));
});
self.addEventListener('activate', (e) => {
  e.waitUntil((async () => {
    for (const k of await caches.keys()) if (k.startsWith('mein-tresor-') && k !== CACHE) await caches.delete(k);
    await self.clients.claim();
  })());
});
self.addEventListener('fetch', (e) => {
  const { request } = e;
  if (request.method !== 'GET' || !request.url.startsWith(self.registration.scope)) return;
  e.respondWith((async () => {
    const cache = await caches.open(CACHE);
    const hit = await cache.match(request.mode === 'navigate' ? './' : request, { ignoreSearch: true });
    return hit ?? fetch(request);
  })());
});
