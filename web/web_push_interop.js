// Helper JS para Web Push e detecção de modo standalone no Safari/iOS PWA.
(function () {
  function urlBase64ToUint8Array(base64String) {
    const padding = '='.repeat((4 - (base64String.length % 4)) % 4);
    const base64 = (base64String + padding).replace(/-/g, '+').replace(/_/g, '/');
    const rawData = window.atob(base64);
    const outputArray = new Uint8Array(rawData.length);
    for (let i = 0; i < rawData.length; ++i) {
      outputArray[i] = rawData.charCodeAt(i);
    }
    return outputArray;
  }

  async function ensureServiceWorker() {
    if (!('serviceWorker' in navigator)) {
      throw new Error('Service Worker não suportado neste navegador.');
    }
    const reg = await navigator.serviceWorker.register('push-sw.js');
    await navigator.serviceWorker.ready;
    return reg;
  }

  window.nanayWebPush = {
    isSupported: function () {
      return (
        typeof window !== 'undefined' &&
        'Notification' in window &&
        'serviceWorker' in navigator &&
        'PushManager' in window
      );
    },

    isStandalone: function () {
      if (typeof window === 'undefined') return false;
      return (
        window.matchMedia('(display-mode: standalone)').matches ||
        window.navigator.standalone === true
      );
    },

    isIosBrowser: function () {
      if (typeof navigator === 'undefined') return false;
      return /iPad|iPhone|iPod/.test(navigator.userAgent);
    },

    getPermissionState: function () {
      if (!('Notification' in window)) return 'unsupported';
      return Notification.permission;
    },

    requestPermissionAndSubscribe: async function (vapidPublicKey) {
      if (!this.isSupported()) {
        throw new Error('Web Push não é suportado neste navegador.');
      }

      const permission = await Notification.requestPermission();
      if (permission !== 'granted') {
        throw new Error('Permissão de notificação não concedida.');
      }

      const reg = await ensureServiceWorker();
      let sub = await reg.pushManager.getSubscription();
      if (!sub) {
        if (!vapidPublicKey) {
          throw new Error('Chave pública VAPID não configurada.');
        }
        sub = await reg.pushManager.subscribe({
          userVisibleOnly: true,
          applicationServerKey: urlBase64ToUint8Array(vapidPublicKey),
        });
      }

      return JSON.stringify(sub.toJSON());
    },

    getExistingSubscription: async function () {
      if (!this.isSupported()) return '';
      const reg = await navigator.serviceWorker.getRegistration('push-sw.js');
      if (!reg) return '';
      const sub = await reg.pushManager.getSubscription();
      return sub ? JSON.stringify(sub.toJSON()) : '';
    },

    unsubscribe: async function () {
      if (!this.isSupported()) return false;
      const reg = await navigator.serviceWorker.getRegistration('push-sw.js');
      if (!reg) return false;
      const sub = await reg.pushManager.getSubscription();
      if (!sub) return false;
      return await sub.unsubscribe();
    },

    showTestNotification: async function (title, body) {
      if (!('Notification' in window)) {
        throw new Error('Notificações não suportadas neste navegador.');
      }
      if (Notification.permission !== 'granted') {
        const permission = await Notification.requestPermission();
        if (permission !== 'granted') {
          throw new Error('Permissão de notificação negada.');
        }
      }
      if ('serviceWorker' in navigator) {
        const reg = await ensureServiceWorker();
        await reg.showNotification(title, {
          body: body,
          icon: 'icons/Icon-192.png',
          badge: 'icons/Icon-192.png',
        });
      } else {
        new Notification(title, { body: body, icon: 'icons/Icon-192.png' });
      }
    }
  };
})();
