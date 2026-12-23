// Kórdus · service worker: abre o app mesmo sem internet.
// A cada atualização do app, troque o número da versão abaixo (v1 → v2…).
const CACHE = 'agnus-coffee-v12';
const SHELL = ['./', './index.html', './config.js', './manifest.webmanifest', './icons/icon-192.png', './icons/icon-512.png', './brand/kordus-o-laranja.svg', './brand/kordus-palavra-papel.svg', './brand/kordus-palavra-preto.svg', './fonts/sans-400.woff2', './fonts/sans-500.woff2', './fonts/sans-600.woff2', './fonts/sans-700.woff2', './fonts/serif.woff2', './fonts/serif-italic.woff2'];
self.addEventListener('install', e => { e.waitUntil(caches.open(CACHE).then(c => c.addAll(SHELL)).then(() => self.skipWaiting())); });
self.addEventListener('activate', e => { e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k !== CACHE).map(k => caches.delete(k)))).then(() => self.clients.claim())); });
self.addEventListener('fetch', e => {
  const u = new URL(e.request.url);
  if (e.request.method !== 'GET' || u.origin !== location.origin) return; // Supabase, IA e fontes vão direto à rede
  e.respondWith(fetch(e.request).then(r => { const copy = r.clone(); caches.open(CACHE).then(c => c.put(e.request, copy)); return r; }).catch(() => caches.match(e.request).then(r => r || caches.match('./index.html'))));
});
