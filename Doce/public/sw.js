// Service Worker — Doce Gula
// Versao: bump pra forcar atualizacao
const VERSAO = 'docegula-v1';
const ASSETS_PRECACHE = [
  '/',
  '/css/style.css',
  '/css/logo.css',
  '/js/api.js',
  '/js/carrinho.js',
  '/js/app.js',
  '/icons/icon.svg',
  '/manifest.json'
];

self.addEventListener('install', (e) => {
  e.waitUntil(caches.open(VERSAO).then(cache => cache.addAll(ASSETS_PRECACHE).catch(() => {})));
  self.skipWaiting();
});

self.addEventListener('activate', (e) => {
  e.waitUntil(
    caches.keys().then(keys => Promise.all(keys.filter(k => k !== VERSAO).map(k => caches.delete(k))))
  );
  self.clients.claim();
});

self.addEventListener('fetch', (e) => {
  const { request } = e;
  const url0 = new URL(request.url);
  if (url0.origin !== location.origin) return;
  if (request.method !== 'GET') return;
  const url = new URL(request.url);
  // Nao cachear API nem imagens de upload (mutaveis)
  if (url.pathname.startsWith('/api/') || url.pathname.startsWith('/img/uploads/')) {
    return;
  }
  // Network-first pra HTML/JS/CSS (sempre pega o mais novo); cache fallback
  e.respondWith(
    fetch(request).then(response => {
      if (response.ok) {
        const clone = response.clone();
        caches.open(VERSAO).then(cache => cache.put(request, clone));
      }
      return response;
    }).catch(() => caches.match(request).then(cached => cached || caches.match('/')))
  );
});