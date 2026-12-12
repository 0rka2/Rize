import 'package:flutter_test/flutter_test.dart';
import 'package:rize/domain/habit.dart';
import 'package:rize/domain/rank_progress.dart';

void main() {
  final firstDay = DateTime(2026, 1, 1);

  Habit habitWithCompletedDays(int count) {
    var habit = Habit(
      id: 'daily',
      name: 'Daily habit',
      trackingMode: TrackingMode.yesNo,
      startDate: DateTime(2026, 1, 1),
    );
    for (var offset = 0; offset < count; offset++) {
      habit = habit.setCount(shiftHabitDay(firstDay, offset), 1);
    }
    return habit;
  }

  test('rank thresholds promote on the matching perfect day', () {
    for (final (days, rank) in [
      (0, HabitRank.ember),
      (14, HabitRank.spark),
      (30, HabitRank.flame),
      (100, HabitRank.blaze),
      (200, HabitRank.inferno),
    ]) {
      final today = shiftHabitDay(firstDay, days);
      final result = calculateRankProgress(habitWithCompletedDays(days), today);
      expect(result.rank, rank);
      expect(result.days, days);
    }
  });

  test('a missed due day drops one rank and resets to its threshold', () {
    var habit = habitWithCompletedDays(30);
    final missedDay = shiftHabitDay(firstDay, 30);
    final today = shiftHabitDay(missedDay, 1);
    habit = habit.setCount(today, 1);

    final result = calculateRankProgress([habit], today);

    expect(result.rank, HabitRank.spark);
    expect(result.days, 14);
  });

  test('days without a scheduled habit pause the streak', () {
    final habit = Habit(
      id: 'weekdays',
      name: 'Weekday habit',
      trackingMode: TrackingMode.yesNo,
      startDate: firstDay,
      goalPeriod: GoalPeriod.specificDays,
      buildRepeat: (
        weekdays: 0x1f,
        gapDays: defaultBuildRepeat.gapDays,
        countWeeks: defaultBuildRepeat.countWeeks,
        countMonths: defaultBuildRepeat.countMonths,
        fillWeeks: defaultBuildRepeat.fillWeeks,
        fillMonths: defaultBuildRepeat.fillMonths,
        fillGaps: defaultBuildRepeat.fillGaps,
      ),
    );
    final monday = DateTime(2026, 1, 5);
    final completed = habit.setCount(monday, 1);
    final nextMonday = shiftHabitDay(monday, 7);
    final result = calculateRankProgress([completed], nextMonday);

    expect(result.days, 1);
    expect(result.rank, HabitRank.ember);
  });

  test('an incomplete current day does not lower the rank early', () {
    final habit = habitWithCompletedDays(14);
    final today = shiftHabitDay(firstDay, 14);

    final result = calculateRankProgress([habit], today);

    expect(result.rank, HabitRank.spark);
    expect(result.days, 14);
  });
}
