import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import '../api.dart';
import '../models.dart';
import 'reminders.dart';

Reminders create(ApiClient api) => WebReminders(api);

/// Web Push: the server knows what Claude logged a minute ago, so the reminder is always up to date.
class WebReminders implements Reminders {
  WebReminders(this._api) {
    // Browsers hide service workers from pages served without HTTPS.
    if (!web.window.navigator.has('serviceWorker')) return;
    web.window.navigator.serviceWorker.addEventListener(
      'message',
      ((web.MessageEvent e) {
        if (e.data.dartify() case {'open': final String path}) onOpen?.call(path);
      }).toJS,
    );
  }

  final ApiClient _api;

  @override
  void Function(String path)? onOpen;

  static bool get _supported => web.window.has('PushManager') && web.window.has('Notification') && web.window.navigator.has('serviceWorker');

  static bool get _isIosBrowser {
    final ua = web.window.navigator.userAgent;
    final ios = ua.contains('iPhone') || ua.contains('iPad') || (ua.contains('Macintosh') && web.window.navigator.maxTouchPoints > 1);
    return ios && !web.window.matchMedia('(display-mode: standalone)').matches;
  }

  Future<web.ServiceWorkerRegistration> _worker() async {
    await web.window.navigator.serviceWorker.register('push-sw.js'.toJS).toDart;
    return web.window.navigator.serviceWorker.ready.toDart;
  }

  @override
  Future<ReminderState> state() async {
    if (!_supported) return _isIosBrowser ? ReminderState.needsInstall : ReminderState.unavailable;
    if (web.Notification.permission == 'denied') return ReminderState.blocked;
    try {
      final registration = await web.window.navigator.serviceWorker.getRegistration().toDart;
      final subscription = await registration?.pushManager.getSubscription().toDart;
      return subscription == null ? ReminderState.off : ReminderState.on;
    } catch (_) {
      return ReminderState.off;
    }
  }

  @override
  Future<ReminderState> enable() async {
    if (!_supported) return state();
    final key = await _api.get('/api/push/key');
    if (key['enabled'] != true) return ReminderState.unavailable;
    if ((await web.Notification.requestPermission().toDart).toDart != 'granted') return ReminderState.blocked;

    final registration = await _worker();
    final subscription = await registration.pushManager
        .subscribe(web.PushSubscriptionOptionsInit(userVisibleOnly: true, applicationServerKey: (key['publicKey'] as String).toJS))
        .toDart;
    final keys = subscription.toJSON().keys;
    await _api.post('/api/push/subscribe', {
      'endpoint': subscription.endpoint,
      'p256dh': (keys['p256dh'] as JSString).toDart,
      'auth': (keys['auth'] as JSString).toDart,
    });
    await _api.post('/api/push/test');
    return ReminderState.on;
  }

  @override
  Future<void> disable() async {
    final registration = await web.window.navigator.serviceWorker.getRegistration().toDart;
    final subscription = await registration?.pushManager.getSubscription().toDart;
    if (subscription == null) return;
    await _api.post('/api/push/unsubscribe', {'endpoint': subscription.endpoint});
    await subscription.unsubscribe().toDart;
  }

  /// Signing out: this browser must stop receiving someone else's reminders.
  @override
  Future<void> clear() async {
    try {
      final registration = await web.window.navigator.serviceWorker.getRegistration().toDart;
      final subscription = await registration?.pushManager.getSubscription().toDart;
      await subscription?.unsubscribe().toDart;
    } catch (_) {}
  }

  @override
  Future<void> sync(Board board, User user) async {}
}
