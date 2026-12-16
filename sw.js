// Service worker minimal: data selalu dari jaringan (Supabase tidak pernah di-cache),
// hanya halaman offline cadangan yang disimpan.
const V = 'ninaresto-v1', OFFLINE = '/offline.html';
self.addEventListener('install', e => {
  e.waitUntil(caches.open(V).then(c => c.add(OFFLINE)));
  self.skipWaiting();
});
self.addEventListener('activate', e => {
  e.waitUntil(caches.keys().then(k => Promise.all(k.filter(x => x !== V).map(x => caches.delete(x)))).then(() => self.clients.claim()));
});
self.addEventListener('fetch', e => {
  if (e.request.mode === 'navigate')
    e.respondWith(fetch(e.request).catch(() => caches.match(OFFLINE)));
});
