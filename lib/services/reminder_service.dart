import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../engine/planner.dart';
import '../engine/reminders.dart';
import '../l10n/app_localizations.dart';

abstract class ReminderService {
  Future<bool> askPermission();

  /// Telefon ayarlarından sonradan kapatılmış olabilir.
  Future<bool> isAllowed();
  Future<void> schedule(Plan plan, AppLocalizations l10n);
  Future<void> cancelAll();
}

/// Hatırlatmalar telefonda kurulur. Kilit ekranında görüneceği için metinde
/// tutar ve fatura adı bilerek yoktur.
class LocalReminders implements ReminderService {
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _ready;

  static const _hour = 9;

  Future<void> _init() => _ready ??= () async {
        tzdata.initializeTimeZones();
        try {
          final info = await FlutterTimezone.getLocalTimezone();
          tz.setLocalLocation(tz.getLocation(info.identifier));
        } catch (e) {
          debugPrint('Reminders timezone: $e');
        }
        await _plugin.initialize(
          settings: const InitializationSettings(
            android: AndroidInitializationSettings('ic_notification'),
            iOS: DarwinInitializationSettings(
              requestAlertPermission: false,
              requestBadgePermission: false,
              requestSoundPermission: false,
            ),
          ),
        );
      }();

  @override
  Future<bool> askPermission() async {
    try {
      await _init();
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      if (ios != null) {
        return await ios.requestPermissions(alert: true, sound: true) ?? false;
      }
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      return await android?.requestNotificationsPermission() ?? false;
    } catch (e) {
      debugPrint('Reminders.askPermission: $e');
      return false;
    }
  }

  @override
  Future<bool> isAllowed() async {
    try {
      await _init();
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      if (ios != null) {
        return (await ios.checkPermissions())?.isEnabled ?? false;
      }
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      return await android?.areNotificationsEnabled() ?? false;
    } catch (e) {
      debugPrint('Reminders.isAllowed: $e');
      return true;
    }
  }

  @override
  Future<void> schedule(Plan plan, AppLocalizations l10n) async {
    try {
      await _init();
      await _plugin.cancelAll();
      final details = NotificationDetails(
        android: AndroidNotificationDetails('payday', l10n.notifChannel),
        iOS: const DarwinNotificationDetails(),
      );
      var id = 0;
      for (final r in remindersFor(plan)) {
        final (title, body) = switch (r.kind) {
          ReminderKind.payday => (l10n.notifPaydayTitle, l10n.notifPaydayBody),
          ReminderKind.paydayHold => (l10n.notifHoldTitle, l10n.notifHoldBody),
          ReminderKind.shortSoon => (l10n.notifShortTitle, l10n.notifShortBody),
          ReminderKind.checkIn => (l10n.notifCheckTitle, l10n.notifCheckBody),
        };
        await _plugin.zonedSchedule(
          id: id++,
          title: title,
          body: body,
          scheduledDate: tz.TZDateTime(
              tz.local, r.date.year, r.date.month, r.date.day, _hour),
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
    } catch (e) {
      debugPrint('Reminders.schedule: $e');
    }
  }

  @override
  Future<void> cancelAll() async {
    try {
      await _init();
      await _plugin.cancelAll();
    } catch (e) {
      debugPrint('Reminders.cancelAll: $e');
    }
  }
}
