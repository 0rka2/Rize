import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../domain/habit.dart';
import '../l10n/localized.dart';
import 'habit_repository.dart';

@pragma('vm:entry-point')
void reminderCheckInMain() {
  WidgetsFlutterBinding.ensureInitialized();
  final repository = HabitRepository();
  const channel = MethodChannel('rize/reminder_check_in');
  channel.setMethodCallHandler((call) async {
    final id = call.arguments['habitId'] as String;
    final action = call.arguments['action'] as String;
    final text = call.arguments['amount'] as String?;
    final now = DateTime.now();
    final day = shiftHabitDay(now, 0);
    final key = dayKey(day);
    if (call.arguments['day'] != key) return {'status': 'review'};

    var status = 'review';
    final result = await repository.updateReminderCheckIn(id, day, (habit) {
      final updated = applyReminderCheckIn(habit, day, now, action, text);
      if (updated == null) {
        if (action == 'amount') status = 'invalidAmount';
        return null;
      }
      status = 'saved';
      return updated;
    });
    if (result == null) return {'status': status};
    return {
      'status': status,
      'skipDate': suppressReminderOn(result, day) ? key : '',
      'count': result.countOn(day),
      'amountDate':
          result.tapAction == TapAction.addOne &&
                  result.trackingMode != TrackingMode.yesNo &&
                  !result.canQuickAddOn(day)
              ? key
              : '',
    };
  });
  channel.invokeMethod<void>('ready');
}

Habit? applyReminderCheckIn(
  Habit habit,
  DateTime day,
  DateTime now,
  String action,
  String? text,
) {
  final updated = switch (action) {
    'complete' => completeReminderHabit(habit, day, now),
    'log' when habit.trackingMode == TrackingMode.yesNo =>
      completeReminderHabit(habit, day, now),
    'log' when habit.canQuickAddOn(day) => habit.addCount(day),
    'increment' when habit.trackingMode != TrackingMode.yesNo => _stepAmount(
      habit,
      day,
      1,
    ),
    'decrement' when habit.trackingMode != TrackingMode.yesNo => _stepAmount(
      habit,
      day,
      -1,
    ),
    'amount' when habit.trackingMode != TrackingMode.yesNo => _setAmount(
      habit,
      day,
      text,
    ),
    _ => null,
  };
  return updated == null || identical(habit, updated)
      ? updated
      : habit.recordTrackingCompletion(updated, day, now);
}

bool suppressReminderOn(Habit habit, DateTime day) =>
    habit.isCompleteOn(day) &&
    (habit.type == HabitType.build || habit.completionTimeOn(day) != null);

Habit? completeReminderHabit(Habit habit, DateTime day, DateTime now) {
  if (habit.type == HabitType.quit) {
    if (!habit.isCompleteOn(day, today: day)) return null;
    if (habit.completionTimeOn(day) != null) return habit;
    final checkedIn = habit.setCount(day, habit.countOn(day));
    return checkedIn.copyWith(
      completionTimes: {...checkedIn.completionTimes, dayKey(day): now.toUtc()},
    );
  }
  if (habit.isCompleteOn(day)) return habit;
  return habit.setCount(
    day,
    habit.trackingMode == TrackingMode.yesNo ? 1 : habit.target,
  );
}

const _maximumAmount = 999999;

Habit _stepAmount(Habit habit, DateTime day, int step) {
  final current = habit.countOn(day);
  if (step > 0 && current >= _maximumAmount) return habit;
  final next = (current + step).clamp(0.0, _maximumAmount.toDouble());
  if (next == current) return habit;
  return habit.setCount(day, next);
}

Habit? _setAmount(Habit habit, DateTime day, String? text) {
  if (text == null || !RegExp(r'^\d+(?:[.,]\d+)?$').hasMatch(text.trim()))
    return null;
  final amount = parseDecimal(text);
  if (amount == null ||
      !amount.isFinite ||
      amount > _maximumAmount ||
      (habit.trackingMode == TrackingMode.count && amount != amount.truncate()))
    return null;
  if (amount == habit.countOn(day) && habit.hasNoteSlipOn(day)) return habit;
  return habit.setCount(day, amount);
}
