import 'habit.dart';

enum HabitRank { ember, spark, flame, blaze, inferno }

extension HabitRankDetails on HabitRank {
  int get threshold => switch (this) {
    HabitRank.ember => 0,
    HabitRank.spark => 14,
    HabitRank.flame => 30,
    HabitRank.blaze => 100,
    HabitRank.inferno => 200,
  };

  HabitRank? get next => switch (this) {
    HabitRank.ember => HabitRank.spark,
    HabitRank.spark => HabitRank.flame,
    HabitRank.flame => HabitRank.blaze,
    HabitRank.blaze => HabitRank.inferno,
    HabitRank.inferno => null,
  };

  HabitRank get previous => switch (this) {
    HabitRank.ember => HabitRank.ember,
    HabitRank.spark => HabitRank.ember,
    HabitRank.flame => HabitRank.spark,
    HabitRank.blaze => HabitRank.flame,
    HabitRank.inferno => HabitRank.blaze,
  };
}

class RankProgress {
  const RankProgress({required this.rank, required this.days});

  final HabitRank rank;
  final int days;

  int get daysToNextRank => rank.next?.threshold ?? rank.threshold;
  int get daysRemaining => (daysToNextRank - days).clamp(0, daysToNextRank);
  double get progress =>
      rank.next == null ? 1 : (days / daysToNextRank).clamp(0.0, 1.0);
}

RankProgress calculateRankProgress(List<Habit> habits, DateTime today) {
  final yesterday = shiftHabitDay(today, -1);
  var firstDay = yesterday;
  for (final habit in habits) {
    final candidates = <DateTime>[
      if (habit.startDate != null) shiftHabitDay(habit.startDate!, 0),
      for (final key in habit.dailyCounts.keys)
        if (DateTime.tryParse(key) case final date?) shiftHabitDay(date, 0),
      for (final key in habit.noteSlipDays)
        if (DateTime.tryParse(key) case final date?) shiftHabitDay(date, 0),
    ];
    for (final date in candidates) {
      if (date.isBefore(firstDay)) firstDay = date;
    }
  }

  final repeats = {
    for (final habit in habits)
      habit.id: habit.repeatMarks(firstDay, yesterday, today: today),
  };
  var rank = HabitRank.ember;
  var days = 0;
  for (
    var day = firstDay;
    !day.isAfter(yesterday);
    day = shiftHabitDay(day, 1)
  ) {
    final dueHabits = habits.where((habit) {
      return habit.isActiveOn(day, today: today) &&
          !repeats[habit.id]!.containsKey(dayKey(day));
    });
    if (dueHabits.isEmpty) continue;

    final allComplete = dueHabits.every(
      (habit) => habit.isCompleteOn(day, today: today),
    );
    if (!allComplete) {
      rank = rank.previous;
      days = rank.threshold;
      continue;
    }

    days++;
    final nextRank = rank.next;
    if (nextRank != null && days >= nextRank.threshold) rank = nextRank;
  }
  return RankProgress(rank: rank, days: days);
}
