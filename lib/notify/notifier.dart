/// The phone's side of reminders. Tests stand in their own.
library;

import 'dart:ui';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../data/reminders.dart';

abstract class Notifier {
  Future<void> start(void Function(String payload) onOpen);
  Future<bool> allowed();
  Future<bool> ask();
  Future<void> openSettings();

  /// Makes the scheduled notifications exactly [reminders].
  Future<void> replaceAll(List<Reminder> reminders, Color colour);

  Future<void> test(DateTime at, Color colour);
}

class PhoneNotifier implements Notifier {
  final _plugin = FlutterLocalNotificationsPlugin();

  /// No real reminder has id 0.
  static const _testId = 0;

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  @override
  Future<void> start(void Function(String payload) onOpen) async {
    void open(NotificationResponse? response) {
      final payload = response?.payload;
      if (payload != null && payload.isNotEmpty) onOpen(payload);
    }

    await _plugin.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('ic_stat_reminder')),
      onDidReceiveNotificationResponse: open,
    );
    // the tap that opened the app
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) open(launch!.notificationResponse);
  }

  @override
  Future<bool> allowed() async => await _android?.areNotificationsEnabled() ?? false;

  @override
  Future<bool> ask() async => await _android?.requestNotificationsPermission() ?? false;

  @override
  Future<void> openSettings() async => await _android?.openAppNotificationSettings();

  @override
  Future<void> replaceAll(List<Reminder> reminders, Color colour) async {
    final keep = {_testId, for (final r in reminders) r.id};
    for (final old in await _plugin.pendingNotificationRequests()) {
      if (!keep.contains(old.id)) await _plugin.cancel(id: old.id);
    }
    for (final r in reminders) {
      await _schedule(r.id, r.at, r.title, r.body, r.payload, colour);
    }
  }

  @override
  Future<void> test(DateTime at, Color colour) =>
      _schedule(_testId, at, 'Reminders work', 'This is how Warranty Keeper will remind you.', null, colour);

  Future<void> _schedule(int id, DateTime at, String title, String body, String? payload, Color colour) =>
      _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        payload: payload,
        // an instant, so the phone's own clock rules have already been applied
        scheduledDate: tz.TZDateTime.from(at, tz.UTC),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            'reminders',
            'Reminders',
            channelDescription: 'Before a warranty or policy ends',
            importance: Importance.high,
            priority: Priority.high,
            category: AndroidNotificationCategory.reminder,
            color: colour,
          ),
        ),
        // close to the time is enough, and needs no alarm permission
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
}
