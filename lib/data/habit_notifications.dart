import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../domain/habit.dart';
import 'reminder_check_in.dart';

typedef HabitNotificationPermissions = ({bool notifications, bool exactAlarms});
typedef HabitNotificationAction =
    ({String action, String habitId, String day, String trigger});

class HabitNotifications {
  static const _channel = MethodChannel('rize/habit_notifications');

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<void> sync(
    List<Habit> habits, {
    required String channelName,
    required String notificationBody,
    required String logAction,
    required String completeAction,
    required String amountHint,
    required String doneAction,
    required String increaseAmount,
    required String decreaseAmount,
    required String locale,
    required String Function(Habit) unitLabel,
    required String invalidAmount,
    required String reviewCheckIn,
    required String checkInError,
    required List<String> incompleteReminderDays,
  }) async {
    if (!_isAndroid) return;
    final today = DateTime.now();
    final date = dayKey(today);
    final schedules = [
      for (final habit in habits)
        if (habit.archivedOn == null && habit.reminders.isNotEmpty)
          {
            'id': habit.id,
            'name': habit.name,
            'skipDate': suppressReminderOn(habit, today) ? date : '',
            if (habit.trackingMode != TrackingMode.yesNo)
              'counter': {
                'date': date,
                'count': habit.countOn(today),
                'goal': habit.dailyTrackingThreshold,
                'unit': unitLabel(habit).trim(),
                'wholeNumbers': habit.trackingMode == TrackingMode.count,
              },
            'reminders': [
              for (final reminder in habit.reminders)
                {'minute': reminder.minuteOfDay, 'days': reminder.weekdays},
            ],
          },
    ];
    try {
      await _channel.invokeMethod<void>(
        'sync',
        jsonEncode({
          'channelName': channelName,
          'body': notificationBody,
          'logAction': logAction,
          'completeAction': completeAction,
          'amountHint': amountHint,
          'doneAction': doneAction,
          'increaseAmount': increaseAmount,
          'decreaseAmount': decreaseAmount,
          'locale': locale,
          'invalidAmount': invalidAmount,
          'reviewCheckIn': reviewCheckIn,
          'checkInError': checkInError,
          'incompleteReminderDays': incompleteReminderDays,
          'habits': schedules,
        }),
      );
    } on MissingPluginException {
      // Flutter widget tests have no Android host.
    } on PlatformException catch (error) {
      debugPrint('Could not schedule habit reminders: $error');
    }
  }

  static Future<void> setDailyReminder({
    required bool enabled,
    required int minuteOfDay,
    required int weekdays,
    required String title,
    required String body,
  }) async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>('setDailyReminder', {
        'enabled': enabled,
        'minute': minuteOfDay,
        'weekdays': weekdays,
        'title': title,
        'body': body,
      });
    } on MissingPluginException {
      rethrow;
    } on PlatformException catch (error) {
      debugPrint('Could not schedule daily habit reminder: $error');
      rethrow;
    }
  }

  static void setReminderActionListener(
    VoidCallback? listener, {
    VoidCallback? onSaved,
  }) {
    if (!_isAndroid) return;
    _channel.setMethodCallHandler(
      listener == null
          ? null
          : (call) async {
            if (call.method == 'reminderActionAvailable') listener();
            if (call.method == 'reminderCheckInSaved') onSaved?.call();
          },
    );
  }

  static Future<HabitNotificationAction?> takeReminderAction() async {
    if (!_isAndroid) return null;
    try {
      final action = await _channel.invokeMapMethod<String, String>(
        'takeReminderAction',
      );
      return switch (action) {
        {
          'action': final String type,
          'habitId': final String id,
          'day': final String day,
          'trigger': final String trigger,
        } =>
          (action: type, habitId: id, day: day, trigger: trigger),
        _ => null,
      };
    } on MissingPluginException {
      return null;
    }
  }

  static Future<void> dismissReminder(HabitNotificationAction action) =>
      _channel.invokeMethod<void>('dismissReminder', {
        'habitId': action.habitId,
        'trigger': action.trigger,
      });

  static Future<HabitNotificationPermissions> permissions() async {
    const allowed = (notifications: true, exactAlarms: true);
    if (!_isAndroid) return allowed;
    try {
      final values = await _channel.invokeMapMethod<String, bool>(
        'permissions',
      );
      return (
        notifications: values?['notifications'] == true,
        exactAlarms: values?['exactAlarms'] == true,
      );
    } on MissingPluginException {
      return allowed;
    } on PlatformException {
      return (notifications: false, exactAlarms: false);
    }
  }

  static Future<bool> requestNotificationPermission() async {
    if (!_isAndroid) return true;
    try {
      return await _channel.invokeMethod<bool>(
            'requestNotificationPermission',
          ) ??
          false;
    } on MissingPluginException {
      return true;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> openNotificationSettings() =>
      _openSettings('openNotificationSettings');

  static Future<bool> openExactAlarmSettings() =>
      _openSettings('openExactAlarmSettings');

  static Future<bool> _openSettings(String method) async {
    if (!_isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>(method) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
