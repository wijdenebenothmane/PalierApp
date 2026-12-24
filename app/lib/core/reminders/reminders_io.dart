import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_10y.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../api.dart';
import '../i18n.dart';
import '../models.dart';
import 'reminders.dart';

Reminders create(ApiClient api) => LocalReminders();

/// A notification to schedule: one per day, whatever the number of exercises.
typedef PlannedReminder = ({DateTime day, String title, String body, String path});

/// Pure, so it can be tested: which reminders the board calls for.
List<PlannedReminder> planReminders(Board board, {required DateTime firstDay}) {
  final byDay = <DateTime, List<Progression>>{};
  for (final p in board.exercises) {
    if (p.muted || p.status == Status.comeback) continue;
    var day = p.needsAttention ? firstDay : p.dueOn;
    if (p.snoozedUntil case final until? when until.isAfter(day)) day = until;
    if (day.isBefore(firstDay)) day = firstDay;
    (byDay[day] ??= []).add(p);
  }
  final days = byDay.keys.toList()..sort();
  // iOS keeps at most 64 pending notifications.
  return [
    for (final day in days.take(30))
      if (byDay[day]! case final list)
        list.length == 1
            ? (day: day, title: '${list[0].name}${t(':', ' :')} ${list[0].headlineWhenDue}', body: _why(list[0]), path: '/exercise/${list[0].exerciseId}')
            : (
                day: day,
                title: t('${list.length} exercises to move up today', '${list.length} exercices à faire monter'),
                body: [for (final p in list.take(4)) _line(p)].join('\n'),
                path: '/',
              ),
  ];
}

String _why(Progression p) => p.status == Status.ready
    ? t('Every set reached the top of your range.', 'Toutes les séries ont atteint le haut de votre fourchette.')
    : t('${p.reviewDays} days at the same load.', '${p.reviewDays} jours à la même charge.');

String _line(Progression p) => p.weightWhenDueKg > p.currentWeightKg
    ? '${p.name} ${kg(p.currentWeightKg)} → ${kg(p.weightWhenDueKg)} kg'
    : '${p.name} · ${p.headlineWhenDue}';

class LocalReminders implements Reminders {
  static const _enabledKey = 'palier.reminders';
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<bool>? _ready;

  @override
  void Function(String path)? onOpen;

  Future<bool> _init() => _ready ??= () async {
        if (defaultTargetPlatform != TargetPlatform.android && defaultTargetPlatform != TargetPlatform.iOS) return false;
        tzdata.initializeTimeZones();
        try {
          tz.setLocalLocation(tz.getLocation((await FlutterTimezone.getLocalTimezone()).identifier));
        } catch (_) {
          // Unknown zone: UTC is off by a few hours at worst.
        }
        await _plugin.initialize(
          settings: const InitializationSettings(
            android: AndroidInitializationSettings('ic_notification'),
            iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
          ),
          onDidReceiveNotificationResponse: (r) => onOpen?.call(r.payload ?? '/'),
        );
        final launch = await _plugin.getNotificationAppLaunchDetails();
        if (launch?.didNotificationLaunchApp ?? false) onOpen?.call(launch!.notificationResponse?.payload ?? '/');
        return true;
      }();

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin.resolvePlatformSpecificImplementation();
  IOSFlutterLocalNotificationsPlugin? get _ios => _plugin.resolvePlatformSpecificImplementation();

  Future<bool> _allowed() async =>
      await _android?.areNotificationsEnabled() ?? (await _ios?.checkPermissions())?.isEnabled ?? false;

  @override
  Future<ReminderState> state() async {
    if (!await _init()) return ReminderState.unavailable;
    final wanted = (await SharedPreferences.getInstance()).getBool(_enabledKey);
    if (wanted != true) return ReminderState.off;
    return await _allowed() ? ReminderState.on : ReminderState.blocked;
  }

  @override
  Future<ReminderState> enable() async {
    if (!await _init()) return ReminderState.unavailable;
    final granted = await _android?.requestNotificationsPermission() ?? await _ios?.requestPermissions(alert: true, sound: true) ?? false;
    await (await SharedPreferences.getInstance()).setBool(_enabledKey, true);
    return granted ? ReminderState.on : ReminderState.blocked;
  }

  @override
  Future<void> disable() async {
    await (await SharedPreferences.getInstance()).setBool(_enabledKey, false);
    await clear();
  }

  @override
  Future<void> clear() async {
    if (await _init()) await _plugin.cancelAllPendingNotifications();
  }

  @override
  Future<void> sync(Board board, User user) async {
    if (!await _init()) return;
    await _plugin.cancelAllPendingNotifications();
    if (!user.notificationsEnabled || await state() != ReminderState.on) return;

    final now = tz.TZDateTime.now(tz.local);
    final base = today();
    final firstDay = now.hour >= user.notifyHour ? DateTime(base.year, base.month, base.day + 1) : base;
    final plan = planReminders(board, firstDay: firstDay);
    for (final (index, r) in plan.indexed) {
      await _plugin.zonedSchedule(
        id: index,
        title: r.title,
        body: r.body,
        payload: r.path,
        scheduledDate: tz.TZDateTime(tz.local, r.day.year, r.day.month, r.day.day, user.notifyHour),
        // Inexact is enough for a daily reminder and needs no special permission.
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            'overload', t('Time to go heavier', 'Temps de monter en charge'),
            channelDescription: t('When an exercise has earned more weight', 'Quand un exercice mérite plus de poids'),
            importance: Importance.high,
            priority: Priority.high,
            styleInformation: BigTextStyleInformation(r.body),
          ),
          iOS: const DarwinNotificationDetails(threadIdentifier: 'overload'),
        ),
      );
    }
  }
}
