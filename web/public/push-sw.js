// Receives "time to go heavier" from the server and opens the right exercise when tapped.
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (event) => event.waitUntil(self.clients.claim()));

self.addEventListener('push', (event) => {
  const message = event.data?.json() ?? {};
  event.waitUntil(self.registration.showNotification(message.title ?? 'Palier', {
    body: message.body,
    tag: message.tag,
    icon: 'icons/Icon-192.png',
    badge: 'icons/badge-96.png',
    data: { url: message.url ?? '/' },
  }));
});

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const path = event.notification.data?.url ?? '/';
  event.waitUntil((async () => {
    const [open] = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
    if (!open) return self.clients.openWindow(path);
    await open.focus();
    open.postMessage({ open: path });
  })());
});
