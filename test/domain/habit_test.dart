import 'package:flutter_test/flutter_test.dart';
import 'package:rize/data/reminder_check_in.dart';
import 'package:rize/domain/habit.dart';

void main() {
  test('reminder check-ins add one, accept totals, and record completion', () {
    final now = DateTime(2026, 12, 5, 8);
    final day = shiftHabitDay(now, 0);
    const count = Habit(id: 'count', name: 'Count', target: 3);
    expect(applyReminderCheckIn(count, day, now, 'log', null)?.countOn(day), 1);
    expect(applyReminderCheckIn(count, day, now, 'amount', '1.5'), isNull);
    final complete = applyReminderCheckIn(count, day, now, 'complete', null)!;
    expect(complete.countOn(day), 3);
    expect(suppressReminderOn(complete, day), isTrue);
    const measure = Habit(
      id: 'measure',
      name: 'Measure',
      trackingMode: TrackingMode.measure,
    );
    expect(
      applyReminderCheckIn(measure, day, now, 'amount', '0,5')?.countOn(day),
      .5,
    );
    expect(applyReminderCheckIn(measure, day, now, 'amount', 'NaN'), isNull);
    const yesNo = Habit(
      id: 'yesno',
      name: 'Yes/No',
      trackingMode: TrackingMode.yesNo,
    );
    final checked = applyReminderCheckIn(yesNo, day, now, 'log', null)!;
    expect(applyReminderCheckIn(checked, day, now, 'log', null), same(checked));
  });

  test('notification counter saves each step and can undo goal completion', () {
    final day = DateTime(2026, 12, 5);
    final now = day.add(const Duration(hours: 8));
    const habit = Habit(
      id: 'read',
      name: 'Read',
      target: 2,
      tapAction: TapAction.enterTotal,
    );

    expect(
      applyReminderCheckIn(habit, day, now, 'decrement', null),
      same(habit),
    );
    final partial = applyReminderCheckIn(habit, day, now, 'increment', null)!;
    expect(partial.countOn(day), 1);
    final done = applyReminderCheckIn(partial, day, now, 'increment', null)!;
    expect(done.countOn(day), 2);
    expect(suppressReminderOn(done, day), isTrue);
    expect(done.completionTimeOn(day), now.toUtc());

    final undone = applyReminderCheckIn(done, day, now, 'decrement', null)!;
    expect(undone.countOn(day), 1);
    expect(suppressReminderOn(undone, day), isFalse);
    expect(undone.completionTimeOn(day), isNull);

    final edited = applyReminderCheckIn(undone, day, now, 'amount', '5')!;
    expect(edited.countOn(day), 5);
  });

  group('Habit', () {
    test('completion time follows the same-day goal transition', () {
      final first = DateTime(2026, 11, 30, 9);
      final later = DateTime(2026, 11, 30, 11);
      final today = shiftHabitDay(first, 0);
      final yesterday = shiftHabitDay(today, -1);
      const habit = Habit(id: 'read', name: 'Read', target: 2);
      final partial = habit.recordTrackingCompletion(
        habit.setCount(today, 1),
        today,
        first,
      );
      expect(partial.completionTimeOn(today), isNull);

      final done = partial.recordTrackingCompletion(
        partial.setCount(today, 2),
        today,
        first,
      );
      final edited = done.recordTrackingCompletion(
        done.setCount(today, 3),
        today,
        later,
      );
      expect(edited.completionTimeOn(today), first.toUtc());

      final undone = edited.recordTrackingCompletion(
        edited.setCount(today, 1),
        today,
        later,
      );
      expect(undone.completionTimeOn(today), isNull);
      final redone = undone.recordTrackingCompletion(
        undone.setCount(today, 2),
        today,
        later,
      );
      expect(redone.completionTimeOn(today), later.toUtc());

      final backdated = redone.recordTrackingCompletion(
        redone.setCount(yesterday, 2),
        yesterday,
        later,
      );
      expect(backdated.isCompleteOn(yesterday), isTrue);
      expect(backdated.completionTimeOn(yesterday), isNull);
      expect(backdated.completionTimeOn(today), later.toUtc());
    });

    test('quit check-ins and manual slip recovery get completion times', () {
      final first = DateTime(2026, 11, 30, 9);
      final later = DateTime(2026, 11, 30, 11);
      final day = shiftHabitDay(first, 0);
      final habit = Habit(
        id: 'quit',
        name: 'Limit soda',
        type: HabitType.quit,
        quitLimit: 2,
        startDate: day,
      );
      expect(habit.isCompleteOn(day), isTrue);
      expect(habit.completionTimeOn(day), isNull);
      final explicit = habit.recordTrackingCompletion(
        habit.setCount(day, 1),
        day,
        first,
      );
      expect(explicit.completionTimeOn(day), first.toUtc());
      final atLimit = explicit.recordTrackingCompletion(
        explicit.setCount(day, 2),
        day,
        later,
      );
      expect(atLimit.isCompleteOn(day), isFalse);
      expect(atLimit.isCompleteOn(day, allowAtQuitLimit: true), isTrue);
      expect(atLimit.completionTimeOn(day), first.toUtc());
      final overLimit = atLimit.recordTrackingCompletion(
        atLimit.setCount(day, 3),
        day,
        later,
      );
      expect(overLimit.isCompleteOn(day, allowAtQuitLimit: true), isFalse);
      expect(overLimit.completionTimeOn(day), isNull);
      final slip = explicit.recordTrackingCompletion(
        explicit.setNoteSlip(day, true),
        day,
        first,
      );
      expect(slip.completionTimeOn(day), isNull);
      expect(
        slip
            .recordTrackingCompletion(slip.setNoteSlip(day, false), day, later)
            .completionTimeOn(day),
        later.toUtc(),
      );

      final manualSlipOnly = habit.setNoteSlip(day, true);
      final recovered = manualSlipOnly.recordTrackingCompletion(
        manualSlipOnly.setNoteSlip(day, false),
        day,
        later,
      );
      expect(recovered.dailyCounts, isEmpty);
      expect(recovered.completionTimeOn(day), later.toUtc());
      final edited = recovered.recordTrackingCompletion(
        recovered.setCount(day, 1),
        day,
        later.add(const Duration(hours: 1)),
      );
      expect(edited.completionTimeOn(day), later.toUtc());
    });

    test('manual note slips preserve partial, zero, and missing check-ins', () {
      final today = DateTime(2026, 10, 26);
      final beforeStart = DateTime(2026, 10, 24);
      final explicitZero = DateTime(2026, 10, 23);
      final habit = Habit(
        id: 'quit',
        name: 'Limit soda',
        type: HabitType.quit,
        quitLimit: 8,
        startDate: DateTime(2026, 10, 25),
        dailyCounts: {dayKey(today): 2, dayKey(explicitZero): 0},
      );

      for (final day in [today, explicitZero, beforeStart]) {
        final marked = habit.setNoteSlip(day, true);
        expect(marked.isQuitSlipOn(day), isTrue);
        expect(marked.isCompleteOn(day), isFalse);
        expect(marked.dailyCounts, habit.dailyCounts);

        final restored = marked.setNoteSlip(day, false);
        expect(restored.isQuitSlipOn(day), isFalse);
        expect(restored.dailyCounts, habit.dailyCounts);
        expect(restored.isCompleteOn(day), habit.isCompleteOn(day));
      }
    });

    test('clearing a count-based slip records zero and count edits win', () {
      final day = DateTime(2026, 10, 26);
      final habit = Habit(
        id: 'quit',
        name: 'Limit soda',
        type: HabitType.quit,
        quitLimit: 8,
        startDate: day,
      );
      final failed = habit.setCount(day, 8);
      expect(failed.isQuitSlipOn(day), isTrue);
      expect(failed.setNoteSlip(day, false).isSlipFreeOn(day), isTrue);

      final edited = habit.setNoteSlip(day, true).setCount(day, 2);
      expect(edited.hasNoteSlipOn(day), isFalse);
      expect(edited.isCompleteOn(day), isTrue);
      expect(edited.countOn(day), 2);
    });

    test('count changes stay between zero and the daily target', () {
      final habit = Habit(id: 'walk', name: 'Take a walk', target: 2);
      final today = DateTime(2026, 10, 26);

      final once = habit.addCount(today);
      final complete = once.addCount(today);
      final capped = complete.addCount(today);
      final undone = capped
          .removeCount(today)
          .removeCount(today)
          .removeCount(today);

      expect(once.countOn(today), 1);
      expect(once.isCompleteOn(today), isFalse);
      expect(complete.isCompleteOn(today), isTrue);
      expect(capped.countOn(today), 2);
      expect(undone.isCompleteOn(today), isFalse);
      expect(undone.countOn(today), 0);
    });

    test('current streak counts consecutive days that reached the target', () {
      final today = DateTime(2026, 10, 26);
      final habit = Habit(
        id: 'walk',
        name: 'Take a walk',
        target: 2,
        dailyCounts: {
          dayKey(today): 2,
          dayKey(today.subtract(const Duration(days: 1))): 2,
          dayKey(today.subtract(const Duration(days: 2))): 2,
        },
      );

      expect(habit.currentStreak(today), 3);
    });

    test('a missed day breaks the current streak', () {
      final today = DateTime(2026, 10, 26);
      final habit = Habit(
        id: 'walk',
        name: 'Take a walk',
        dailyCounts: {dayKey(today.subtract(const Duration(days: 2))): 1},
      );

      expect(habit.currentStreak(today), 0);
    });

    test('current streak includes yesterday while today is still open', () {
      final today = DateTime(2026, 10, 26);
      final habit = Habit(
        id: 'walk',
        name: 'Take a walk',
        dailyCounts: {dayKey(today.subtract(const Duration(days: 1))): 1},
      );

      expect(habit.currentStreak(today), 1);
    });

    test(
      'partial progress does not complete a day or count toward streaks',
      () {
        final today = DateTime(2026, 10, 26);
        final habit = Habit(
          id: 'water',
          name: 'Drink water',
          target: 8,
          dailyCounts: {dayKey(today): 7},
        );

        expect(habit.isCompleteOn(today), isFalse);
        expect(habit.currentStreak(today), 0);
      },
    );

    test('measure tracking preserves fractional amounts', () {
      final today = DateTime(2026, 10, 27);
      final habit = Habit(
        id: 'walk',
        name: 'Walk',
        trackingMode: TrackingMode.measure,
        target: 7.5,
      ).setCount(today, 7.5);

      expect(habit.countOn(today), 7.5);
      expect(habit.isCompleteOn(today), isTrue);
    });

    test('quit habits are successful until a slip is recorded', () {
      final today = DateTime(2026, 10, 27);
      final habit = Habit(
        id: 'soda',
        name: 'Quit soda',
        type: HabitType.quit,
        trackingMode: TrackingMode.measure,
        startDate: today,
      );

      expect(habit.isCompleteOn(today), isTrue);
      final slip = habit.setCount(today, 0.5);
      expect(slip.isCompleteOn(today), isFalse);
      expect(slip.removeCount(today).isCompleteOn(today), isTrue);
    });

    test('quit limits require staying strictly under the amount', () {
      final today = shiftHabitDay(DateTime.now(), 0);
      final yesterday = shiftHabitDay(today, -1);
      final habit = Habit(
        id: 'soda',
        name: 'Limit soda',
        type: HabitType.quit,
        trackingMode: TrackingMode.measure,
        startDate: yesterday,
        goalPeriod: GoalPeriod.daily,
        quitLimit: 2.5,
      ).setCount(yesterday, 2.25);

      expect(habit.periodGoalReached(yesterday), isTrue);
      expect(habit.isSlipFreeOn(yesterday), isFalse);
      expect(habit.setCount(yesterday, 2.5).isCompleteOn(yesterday), isFalse);
      expect(habit.setCount(yesterday, 3).isCompleteOn(yesterday), isFalse);
      expect(habit.copyWith(quitLimit: 0).isCompleteOn(yesterday), isFalse);
      expect(
        habit
            .copyWith(trackingMode: TrackingMode.yesNo)
            .isCompleteOn(yesterday),
        isFalse,
      );
      final earlier = shiftHabitDay(yesterday, -1);
      expect(habit.isCompleteOn(earlier), isFalse);
      expect(habit.setCount(earlier, 0).isSlipFreeOn(earlier), isTrue);
    });

    test(
      'quit habits retain an explicit sober mark before their start date',
      () {
        final day = DateTime(2026, 10, 29);
        final habit = Habit(
          id: 'soda',
          name: 'Quit soda',
          type: HabitType.quit,
          startDate: DateTime(2026, 10, 30),
        );

        final sober = habit.setCount(day, 0);

        expect(habit.isCompleteOn(day), isFalse);
        expect(sober.dailyCounts[dayKey(day)], 0);
        expect(sober.isCompleteOn(day), isTrue);
      },
    );

    test('yes/no tracking toggles the selected day', () {
      final today = DateTime(2026, 10, 27);
      final habit = const Habit(
        id: 'read',
        name: 'Read',
        trackingMode: TrackingMode.yesNo,
      );

      final done = habit.toggleDay(today);
      expect(done.isCompleteOn(today), isTrue);
      expect(done.toggleDay(today).isCompleteOn(today), isFalse);
    });

    test('weekly and monthly goals count successful days in their periods', () {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final monday = today.subtract(Duration(days: today.weekday - 1));
      final completedDays = <String, num>{
        for (
          var day = DateTime(today.year, today.month);
          !day.isAfter(today);
          day = day.add(const Duration(days: 1))
        )
          dayKey(day): 1,
      };
      final habit = Habit(
        id: 'read',
        name: 'Read',
        weeklyGoalTarget: 7,
        monthlyGoalTarget: 31,
        goalPeriod: GoalPeriod.weekly,
        dailyCounts: completedDays,
      );

      expect(
        habit.successfulDaysInPeriod(today, GoalPeriod.weekly),
        today.weekday,
      );
      expect(habit.periodGoalReached(today), today.weekday == 7);
      expect(
        habit.successfulDaysInPeriod(today, GoalPeriod.monthly),
        today.day,
      );
      expect(monday.weekday, DateTime.monday);
      expect(
        habit.copyWith(goalPeriod: GoalPeriod.monthly).periodGoalReached(today),
        today.day == 31,
      );
    });

    test('daily goals count completed Build days and slip-free Quit days', () {
      final today = DateTime.now();
      final yesterday = today.subtract(const Duration(days: 1));
      final buildHabit = const Habit(
        id: 'read',
        name: 'Read',
        goalPeriod: GoalPeriod.daily,
      ).setCount(today, 1);
      final quitHabit = const Habit(
        id: 'soda',
        name: 'Quit soda',
        type: HabitType.quit,
        goalPeriod: GoalPeriod.daily,
      ).setCount(yesterday, 1);

      expect(buildHabit.periodGoalReached(today), isTrue);
      expect(quitHabit.successfulDaysInPeriod(yesterday, GoalPeriod.daily), 0);
      expect(quitHabit.periodGoalReached(yesterday), isFalse);
      expect(
        quitHabit.setCount(yesterday, 0).periodGoalReached(yesterday),
        isTrue,
      );
    });

    test('weekday streak skips free days and gives today time to finish', () {
      final monday = DateTime(2026, 11, 9);
      final friday = shiftHabitDay(monday, -3);
      final saturday = shiftHabitDay(friday, 1);
      final habit = Habit(
        id: 'read',
        name: 'Read',
        startDate: friday,
        goalPeriod: GoalPeriod.specificDays,
        dailyCounts: {dayKey(friday): 1, dayKey(saturday): 1},
      );

      expect(habit.currentStreak(monday), 1);
      expect(habit.currentStreak(shiftHabitDay(monday, 1)), 0);
      expect(habit.setCount(monday, 1).currentStreak(monday), 2);
      expect(habit.isCompleteOn(saturday), isTrue);
      expect(habit.repeatMarks(friday, monday, today: monday), {
        dayKey(shiftHabitDay(friday, 2)): RepeatMark.free,
      });
    });

    test('weekly streak counts qualified periods and their completed days', () {
      final monday = DateTime(2026, 11, 9);
      final habit = Habit(
        id: 'read',
        name: 'Read',
        goalPeriod: GoalPeriod.weekly,
        weeklyGoalTarget: 2,
        dailyCounts: {
          for (final offset in [-7, -6, -1, 0, 1])
            dayKey(shiftHabitDay(monday, offset)): 1,
        },
      );

      expect(habit.quotaStreak(monday), (days: 3, periods: 1));
      final tuesday = shiftHabitDay(monday, 1);
      expect(habit.quotaStreak(tuesday), (days: 5, periods: 2));
      expect(habit.quotaStreak(shiftHabitDay(monday, 7)), (
        days: 5,
        periods: 2,
      ));
      expect(habit.quotaStreak(shiftHabitDay(monday, 14)), (
        days: 0,
        periods: 0,
      ));
      expect(habit.currentStreak(tuesday), 5);
      expect(
        habit
            .copyWith(
              buildRepeat: (
                weekdays: repeatWeekdays,
                gapDays: 5,
                countWeeks: true,
                countMonths: false,
                fillWeeks: false,
                fillMonths: false,
                fillGaps: false,
              ),
            )
            .currentStreak(tuesday),
        2,
      );
    });

    test('calendar-day streak counts real completions across a quota', () {
      final monday = DateTime(2026, 11, 9);
      final friday = shiftHabitDay(monday, 4);
      final saturday = shiftHabitDay(friday, 1);
      final habit = Habit(
        id: 'read',
        name: 'Read',
        target: 2,
        goalPeriod: GoalPeriod.weekly,
        weeklyGoalTarget: 3,
        startDate: monday,
        buildRepeat: (
          weekdays: repeatWeekdays,
          gapDays: 5,
          countWeeks: true,
          countMonths: false,
          fillWeeks: true,
          fillMonths: false,
          fillGaps: false,
        ),
        dailyCounts: {
          for (final offset in [0, 2, 4])
            dayKey(shiftHabitDay(monday, offset)): 2,
          dayKey(saturday): 1,
        },
      );

      expect(
        habit.successfulDaysInPeriod(friday, GoalPeriod.weekly, today: friday),
        3,
      );
      expect(habit.repeatMarks(monday, friday, today: friday).values, [
        RepeatMark.filled,
        RepeatMark.filled,
      ]);
      expect(habit.calendarDayStreak(friday), 1);
      expect(habit.calendarDayStreak(saturday), 1);
      expect(habit.calendarDayStreak(shiftHabitDay(saturday, 1)), 0);
      expect(habit.currentStreak(saturday), 1);
    });

    test('quit calendar-day streak honors the start date and resets today', () {
      final today = DateTime(2026, 11, 12);
      final startDate = shiftHabitDay(today, -1);
      final beforeStart = shiftHabitDay(startDate, -1);
      final habit = Habit(
        id: 'soda',
        name: 'Limit soda',
        type: HabitType.quit,
        quitLimit: 2,
        startDate: startDate,
      ).setCount(today, 1);

      expect(habit.calendarDayStreak(today), 2);
      expect(habit.setCount(beforeStart, 0).calendarDayStreak(today), 3);
      expect(habit.setCount(today, 2).calendarDayStreak(today), 0);
      expect(habit.copyWith(quitLimit: 0).calendarDayStreak(today), 0);
    });

    test('best quit streak counts unlogged clean days and stops at slips', () {
      final start = DateTime(2026, 11, 1);
      final today = DateTime(2026, 11, 9);
      final habit = Habit(
        id: 'soda',
        name: 'Limit soda',
        type: HabitType.quit,
        quitLimit: 2,
        startDate: start,
        noteSlipDays: {dayKey(DateTime(2026, 11, 5))},
        dailyCounts: {dayKey(DateTime(2026, 11, 8)): 2},
      );

      expect(habit.calendarDayStreak(today), 1);
      expect(habit.bestCalendarDayStreak(today), 4);
    });

    test('a short month closes without qualifying for a 31-day goal', () {
      final habit = Habit(
        id: 'read',
        name: 'Read',
        goalPeriod: GoalPeriod.monthly,
        monthlyGoalTarget: 31,
        dailyCounts: {
          for (var day = 1; day <= 31; day++) dayKey(DateTime(2026, 1, day)): 1,
          for (var day = 1; day <= 28; day++) dayKey(DateTime(2026, 2, day)): 1,
        },
      );

      expect(habit.quotaStreak(DateTime(2026, 2, 28)), (days: 31, periods: 1));
      expect(habit.quotaStreak(DateTime(2026, 3, 1)), (days: 0, periods: 0));
    });

    test(
      'rolling streak uses civil dates through its deadline and restarts',
      () {
        final first = DateTime(2026, 9, 25);
        final due = DateTime(2026, 9, 30);
        final habit = Habit(
          id: 'read',
          name: 'Read',
          goalPeriod: GoalPeriod.everyFewDays,
          startDate: first,
        ).setCount(first, 1);
        expect(habit.nextCheckInDue(due), due);
        expect(habit.currentStreak(due), 1);
        expect(habit.currentStreak(shiftHabitDay(due, 1)), 0);
        expect(habit.setCount(due, 1).currentStreak(due), 2);
        final late = shiftHabitDay(due, 1);
        expect(habit.setCount(late, 1).currentStreak(late), 1);
        final marks = habit.repeatMarks(first, due, today: due);
        expect(marks.length, 4);
        expect(marks.values, everyElement(RepeatMark.free));
        expect(marks[dayKey(due)], isNull);
      },
    );

    test(
      'fill marks preserve actual check-ins, partial days and future days',
      () {
        final monday = DateTime(2026, 11, 9);
        final tuesday = shiftHabitDay(monday, 1);
        final wednesday = shiftHabitDay(monday, 2);
        final thursday = shiftHabitDay(monday, 3);
        final sunday = shiftHabitDay(monday, 6);
        final habit = Habit(
          id: 'read',
          name: 'Read',
          target: 2,
          startDate: monday,
          goalPeriod: GoalPeriod.weekly,
          weeklyGoalTarget: 2,
          buildRepeat: (
            weekdays: repeatWeekdays,
            gapDays: 5,
            countWeeks: false,
            countMonths: false,
            fillWeeks: true,
            fillMonths: true,
            fillGaps: true,
          ),
          dailyCounts: {
            dayKey(monday): 2,
            dayKey(tuesday): 1,
            dayKey(thursday): 2,
          },
        );

        expect(habit.repeatMarks(monday, sunday, today: wednesday), isEmpty);
        expect(habit.repeatMarks(monday, sunday, today: thursday), {
          dayKey(wednesday): RepeatMark.filled,
        });
        expect(
          habit
              .copyWith(goalPeriod: GoalPeriod.monthly, monthlyGoalTarget: 2)
              .repeatMarks(monday, sunday, today: thursday),
          {dayKey(wednesday): RepeatMark.filled},
        );
        expect(
          habit
              .copyWith(goalPeriod: GoalPeriod.everyFewDays)
              .repeatMarks(monday, sunday, today: thursday),
          {dayKey(wednesday): RepeatMark.filled},
        );
        expect(habit.isCompleteOn(wednesday), isFalse);
        expect(
          habit.successfulDaysInPeriod(
            thursday,
            GoalPeriod.weekly,
            today: thursday,
          ),
          2,
        );
        expect(habit.dailyCounts, hasLength(3));
      },
    );

    test('quit period progress counts slip-free dates only', () {
      final monday = DateTime(2026, 11, 16);
      final today = shiftHabitDay(monday, 2);
      final habit = Habit(
        id: 'soda',
        name: 'Quit soda',
        type: HabitType.quit,
        goalPeriod: GoalPeriod.weekly,
        weeklyGoalTarget: 7,
        startDate: monday,
      ).setCount(shiftHabitDay(monday, 1), 1);

      expect(
        habit.successfulDaysInPeriod(today, GoalPeriod.weekly, today: today),
        2,
      );
    });

    test('quit habits without a start date keep only recorded past days', () {
      final today = DateTime(2026, 11, 19);
      final recorded = shiftHabitDay(today, -3);
      final slip = shiftHabitDay(today, -2);
      final unlogged = shiftHabitDay(today, -1);
      final habit = const Habit(
        id: 'soda',
        name: 'Quit soda',
        type: HabitType.quit,
      ).setCount(recorded, 0).setNoteSlip(slip, true);

      expect(habit.isCompleteOn(recorded, today: today), isTrue);
      expect(habit.isCompleteOn(slip, today: today), isFalse);
      expect(habit.isCompleteOn(unlogged, today: today), isFalse);
      expect(habit.isCompleteOn(today, today: today), isTrue);
      expect(
        habit.successfulDaysInPeriod(today, GoalPeriod.weekly, today: today),
        2,
      );
    });
  });
}
