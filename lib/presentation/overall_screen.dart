import 'package:flutter/material.dart';

import '../domain/habit.dart';
import '../theme/app_colors.dart';
import 'habit_icons.dart';

typedef _DayCompletion = ({int completed, int active});

class OverallScreen extends StatefulWidget {
  const OverallScreen({
    required this.habits,
    required this.today,
    required this.isLoading,
    required this.isActiveOn,
    required this.onOpenHabit,
    this.storageMessage,
    super.key,
  });

  final List<Habit> habits;
  final DateTime today;
  final bool isLoading;
  final bool Function(Habit habit, DateTime day) isActiveOn;
  final ValueChanged<Habit> onOpenHabit;
  final Widget? storageMessage;

  @override
  State<OverallScreen> createState() => _OverallScreenState();
}

class _OverallScreenState extends State<OverallScreen> {
  DateTime? _selectedMonth;

  Map<DateTime, _DayCompletion> _monthCompletion(DateTime month) {
    final lastDay = DateTime(month.year, month.month + 1, 0);
    final end = lastDay.isAfter(widget.today) ? widget.today : lastDay;
    final repeatMarks = [
      for (final habit in widget.habits)
        habit.repeatMarks(month, end, today: widget.today),
    ];
    final days = <DateTime, _DayCompletion>{};

    for (var day = month; !day.isAfter(end); day = shiftHabitDay(day, 1)) {
      final key = dayKey(day);
      var completed = 0;
      var active = 0;
      for (var index = 0; index < widget.habits.length; index++) {
        final habit = widget.habits[index];
        if (!widget.isActiveOn(habit, day) ||
            repeatMarks[index].containsKey(key)) {
          continue;
        }
        active++;
        if (habit.isCompleteOn(day)) completed++;
      }
      if (active > 0) days[day] = (completed: completed, active: active);
    }
    return days;
  }

  @override
  Widget build(BuildContext context) {
    final today = widget.today;
    final currentMonth = DateTime(today.year, today.month);
    final month = _selectedMonth ?? currentMonth;
    final completion = _monthCompletion(month);
    final doneToday = widget.habits.where(
      (habit) => widget.isActiveOn(habit, today) && habit.isCompleteOn(today),
    );

    void changeMonth(int offset) {
      final next = DateTime(month.year, month.month + offset);
      setState(() => _selectedMonth = next == currentMonth ? null : next);
    }

    return ListView(
      primary: false,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      children: [
        Text(
          'Overall',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.7,
          ),
        ),
        const SizedBox(height: 16),
        if (widget.storageMessage case final message?) message,
        if (widget.isLoading)
          const Center(child: CircularProgressIndicator())
        else ...[
          _MonthCalendar(
            month: month,
            today: today,
            completion: completion,
            onPrevious: () => changeMonth(-1),
            onNext: month.isBefore(currentMonth) ? () => changeMonth(1) : null,
          ),
          const SizedBox(height: 12),
          _MonthlySummary(completion: completion),
          const SizedBox(height: 12),
          _OverallCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Done Today',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                if (doneToday.isEmpty)
                  const Text(
                    'No completed habits today.',
                    style: TextStyle(color: AppColors.coolGrey),
                  ),
                for (final habit in doneToday)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      habitIcon(habit.icon),
                      color: Color(habit.colorValue),
                    ),
                    title: Text(habit.name),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => widget.onOpenHabit(habit),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _MonthCalendar extends StatelessWidget {
  const _MonthCalendar({
    required this.month,
    required this.today,
    required this.completion,
    required this.onPrevious,
    required this.onNext,
  });

  final DateTime month;
  final DateTime today;
  final Map<DateTime, _DayCompletion> completion;
  final VoidCallback onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final dates = MaterialLocalizations.of(context);
    final weekOffset = month.weekday - DateTime.monday;
    final firstCell = shiftHabitDay(month, -weekOffset);
    final weeks =
        (weekOffset + DateUtils.getDaysInMonth(month.year, month.month) + 6) ~/
        7;
    return _OverallCard(
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Previous month',
                icon: const Icon(Icons.chevron_left_rounded),
                onPressed: onPrevious,
              ),
              Expanded(
                child: Text(
                  dates.formatMonthYear(month),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Next month',
                icon: const Icon(Icons.chevron_right_rounded),
                onPressed: onNext,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              for (var weekday = 1; weekday <= DateTime.daysPerWeek; weekday++)
                Expanded(
                  child: Text(
                    dates.narrowWeekdays[weekday % DateTime.daysPerWeek],
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.coolGrey),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          for (var week = 0; week < weeks; week++)
            Row(
              children: [
                for (var weekday = 0; weekday < DateTime.daysPerWeek; weekday++)
                  Expanded(
                    child: _CalendarDay(
                      day: shiftHabitDay(
                        firstCell,
                        week * DateTime.daysPerWeek + weekday,
                      ),
                      month: month,
                      today: today,
                      completion: completion,
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _CalendarDay extends StatelessWidget {
  const _CalendarDay({
    required this.day,
    required this.month,
    required this.today,
    required this.completion,
  });

  final DateTime day;
  final DateTime month;
  final DateTime today;
  final Map<DateTime, _DayCompletion> completion;

  @override
  Widget build(BuildContext context) {
    final dates = MaterialLocalizations.of(context);
    final result = completion[day];
    final progress = result == null ? 0.0 : result.completed / result.active;
    final inMonth = day.month == month.month;
    final isToday = day == today && inMonth;
    final color =
        isToday
            ? AppColors.burntOrange
            : inMonth && !day.isAfter(today)
            ? AppColors.offWhite
            : AppColors.coolGrey;
    final dateLabel = dates.formatFullDate(day);

    return Semantics(
      excludeSemantics: true,
      label:
          result == null
              ? dateLabel
              : '$dateLabel, ${result.completed} of ${result.active} habits done',
      child: SizedBox(
        height: 40,
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox.square(
              dimension: 32,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _CompletionRing(
                    value: progress,
                    strokeWidth: 2,
                    trackColor: AppColors.burntOrange.withValues(
                      alpha: result != null || isToday ? 0.28 : 0.08,
                    ),
                  ),
                  Center(
                    child: Text(
                      dates.formatDecimal(day.day),
                      maxLines: 1,
                      style: TextStyle(
                        color: color,
                        fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MonthlySummary extends StatelessWidget {
  const _MonthlySummary({required this.completion});

  final Map<DateTime, _DayCompletion> completion;

  @override
  Widget build(BuildContext context) {
    var completed = 0;
    var active = 0;
    var perfectDays = 0;
    var streak = 0;
    var bestStreak = 0;
    DateTime? previousPerfectDay;
    for (final entry in completion.entries) {
      final result = entry.value;
      completed += result.completed;
      active += result.active;
      if (result.completed == result.active) {
        perfectDays++;
        streak =
            shiftHabitDay(entry.key, -1) == previousPerfectDay ? streak + 1 : 1;
        if (streak > bestStreak) bestStreak = streak;
        previousPerfectDay = entry.key;
      }
    }
    final rate = active == 0 ? 0.0 : completed / active;
    final dailyAverage =
        completion.isEmpty ? 0.0 : completed / completion.length;

    return _OverallCard(
      child: Column(
        children: [
          SizedBox.square(
            dimension: 142,
            child: Stack(
              fit: StackFit.expand,
              children: [
                _CompletionRing(
                  value: rate,
                  strokeWidth: 10,
                  trackColor: AppColors.burntOrange.withValues(alpha: 0.18),
                ),
                Padding(
                  padding: const EdgeInsets.all(15),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      children: [
                        Text(
                          active == 0 ? '—' : '${(rate * 100).round()}%',
                          style: Theme.of(context).textTheme.headlineMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const Text(
                          'Monthly Rate',
                          style: TextStyle(color: AppColors.coolGrey),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            active == 0
                ? 'No habit activity this month'
                : '$completed of $active habit-days complete',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.coolGrey),
          ),
          const SizedBox(height: 20),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SummaryStat(
                icon: Icons.local_fire_department_rounded,
                color: AppColors.burntOrange,
                label: 'Best Streak',
                value: '$bestStreak ${bestStreak == 1 ? 'day' : 'days'}',
              ),
              _SummaryStat(
                icon: Icons.event_available_rounded,
                color: Colors.lightBlueAccent,
                label: 'Perfect Days',
                value: '$perfectDays',
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SummaryStat(
                icon: Icons.task_alt_rounded,
                color: AppColors.successGreen,
                label: 'Habits Done',
                value: '$completed',
              ),
              _SummaryStat(
                icon: Icons.insights_rounded,
                color: Colors.purpleAccent.shade100,
                label: 'Daily Average',
                value: dailyAverage.toStringAsFixed(1),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CompletionRing extends StatelessWidget {
  const _CompletionRing({
    required this.value,
    required this.strokeWidth,
    required this.trackColor,
  });

  final double value;
  final double strokeWidth;
  final Color trackColor;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CircularProgressIndicator(
        value: value,
        color: AppColors.burntOrange,
        backgroundColor: trackColor,
        strokeWidth: strokeWidth,
        strokeAlign: CircularProgressIndicator.strokeAlignInside,
        strokeCap: StrokeCap.round,
        trackGap: 0,
        padding: EdgeInsets.zero,
      ),
    );
  }
}

class _SummaryStat extends StatelessWidget {
  const _SummaryStat({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          CircleAvatar(
            radius: 17,
            backgroundColor: color.withValues(alpha: 0.14),
            foregroundColor: color,
            child: Icon(icon, size: 18),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.coolGrey),
          ),
        ],
      ),
    );
  }
}

class _OverallCard extends StatelessWidget {
  const _OverallCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.charcoalGrey,
      borderRadius: BorderRadius.circular(20),
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    );
  }
}
