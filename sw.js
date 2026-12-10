// Service worker do Agenda Evolução — SÓ o aviso de treino novo (Web Push).
// Sem cache e sem 'fetch' de propósito: o app continua sempre buscando o index.html da rede,
// então nenhuma versão velha fica presa no aparelho. Só pode haver UM service worker por escopo (/).

self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (event) => event.waitUntil(self.clients.claim()));

self.addEventListener('push', (event) => {
  let dados = {};
  try {
    dados = event.data ? event.data.json() : {};
  } catch (e) {
    dados = { body: event.data ? event.data.text() : '' };
  }
  const titulo = dados.title || 'Agenda Evolução';
  const opcoes = {
    body: dados.body || '',
    icon: '/icone-192.png',
    badge: '/icone-192.png',
    tag: dados.tag, // mesmo tag substitui em vez de empilhar
    data: { url: dados.url || '/' },
  };
  // iOS/Safari: todo push PRECISA mostrar notificação, senão o Safari cancela a inscrição.
  event.waitUntil(self.registration.showNotification(titulo, opcoes));
});

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  // O app é um arquivo só (sem rotas): qualquer destino de treino abre a aba Treinos.
  const pedido = (event.notification.data && event.notification.data.url) || '/';
  const destino = new URL(/treino/.test(pedido) ? '/?abrir=treinos' : '/', self.location.origin).href;
  event.waitUntil(
    (async () => {
      const abertas = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
      for (const c of abertas) {
        if (new URL(c.url).origin === self.location.origin) {
          await c.focus();
          if ('navigate' in c) await c.navigate(destino);
          return;
        }
      }
      await self.clients.openWindow(destino);
    })(),
  );
});
