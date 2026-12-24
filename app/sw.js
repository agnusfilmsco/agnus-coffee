// O app mudou para /kordus-coffee/. Esta versão apaga o cache antigo e se desliga.
self.addEventListener('install',()=>self.skipWaiting());
self.addEventListener('activate',e=>e.waitUntil(caches.keys().then(k=>Promise.all(k.filter(n=>n.startsWith('agnus-coffee-v')).map(n=>caches.delete(n)))).then(()=>self.registration.unregister())));
