// Kill-switch service worker.
//
// The app is now built with --pwa-strategy=none, so it no longer registers a
// service worker. This file exists only to retire any previously-registered
// Flutter service worker ("zombie") that is still serving a stale build on
// devices that visited an older deploy — clearing the browser cache does NOT
// remove a registered SW, so those devices kept loading the old main.dart.js.
//
// When the old SW checks for an update it re-fetches this exact URL
// (/flutter_service_worker.js). The browser installs this version, which on
// activation clears all caches, unregisters itself, and reloads any open pages
// so they load the fresh version straight from the network.

self.addEventListener('install', () => {
  self.skipWaiting();
});

self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    try {
      const keys = await caches.keys();
      await Promise.all(keys.map((k) => caches.delete(k)));
    } catch (_) {
      // ignore
    }
    try {
      await self.registration.unregister();
    } catch (_) {
      // ignore
    }
    try {
      const clients = await self.clients.matchAll({ type: 'window' });
      for (const client of clients) {
        client.navigate(client.url);
      }
    } catch (_) {
      // ignore
    }
  })());
});

// Never serve anything from cache; always hit the network.
self.addEventListener('fetch', () => {});
