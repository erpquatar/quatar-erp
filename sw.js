// Service worker ERP Quatar: lưu sẵn giao diện để mở nhanh; dữ liệu luôn lấy mới từ máy chủ.
const CACHE = 'quatar-v0.10';
const SHELL = ['./', 'index.html', 'app.js', 'style.css', 'logo.png', 'icon-192.png', 'manifest.json'];
self.addEventListener('install', e => { e.waitUntil(caches.open(CACHE).then(c => c.addAll(SHELL)).then(() => self.skipWaiting())); });
self.addEventListener('activate', e => { e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k !== CACHE).map(k => caches.delete(k)))).then(() => self.clients.claim())); });
self.addEventListener('fetch', e => {
  const u = new URL(e.request.url);
  if (e.request.method !== 'GET' || u.origin !== location.origin) return; // Supabase & CDN: đi thẳng mạng
  // Mạng trước (luôn có bản mới nhất), mất mạng thì dùng bản đã lưu
  e.respondWith(fetch(e.request).then(r => { const c = r.clone(); caches.open(CACHE).then(x => x.put(e.request, c)); return r; }).catch(() => caches.match(e.request)));
});
// Bấm vào thông báo → mở app đúng màn hình
self.addEventListener('notificationclick', e => {
  e.notification.close();
  const url = e.notification.data?.url || './';
  e.waitUntil(clients.matchAll({ type: 'window', includeUncontrolled: true }).then(ws => { const w = ws.find(x => 'focus' in x); if (w) { w.navigate(url); return w.focus(); } return clients.openWindow(url); }));
});
// Thông báo đẩy từ máy chủ (khi app đóng)
self.addEventListener('push', e => {
  let d = {}; try { d = e.data.json(); } catch { d = { title: 'ERP Quatar', body: e.data?.text() }; }
  e.waitUntil(self.registration.showNotification(d.title || 'ERP Quatar', { body: d.body || '', icon: 'icon-192.png', badge: 'icon-192.png', tag: d.tag || 'quatar-push', renotify: true, data: { url: d.url || './' } }));
});
