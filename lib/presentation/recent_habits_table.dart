import 'package:flutter/material.dart';

import '../l10n/localized.dart';

import '../domain/habit.dart';
import 'habit_icons.dart';

const _tileRadius = 8.0;
const _pastDayOpacity = 0.6;

class RecentHabitsTable extends StatelessWidget {
  const RecentHabitsTable({
    required this.today,
    required this.habits,
    required this.isActiveOn,
    required this.onOpenHabit,
    required this.onTrackDay,
    required this.onEditDay,
    this.emptyMessage,
    super.key,
  });

  final DateTime today;
  final List<Habit> habits;
  final bool Function(Habit, DateTime) isActiveOn;
  final ValueChanged<Habit> onOpenHabit;
  final void Function(Habit, DateTime) onTrackDay;
  final void Function(Habit, DateTime) onEditDay;
  final String? emptyMessage;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final days = List.generate(5, (index) => shiftHabitDay(today, index - 4));
    final dates = MaterialLocalizations.of(context);
    final range =
        days.first.year == today.year
            ? '${dates.formatShortMonthDay(days.first)} – ${dates.formatShortMonthDay(today)}'
            : '${dates.formatShortDate(days.first)} – ${dates.formatShortDate(today)}';
    final border = BorderSide(
      color: Theme.of(
        context,
      ).colorScheme.onSurfaceVariant.withValues(alpha: 0.16),
    );
    final textTheme = Theme.of(context).textTheme;

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n(context).lastFiveDays,
                style: textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                range,
                textAlign: TextAlign.end,
                style: textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Material(
          color: colors.surface,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: border,
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              const habitColumnWeight = 2.7;
              final dayColumnWidth =
                  constraints.maxWidth / (habitColumnWeight + days.length);
              final tileSize = (dayColumnWidth * 0.75).clamp(0.0, 48.0);
              return Table(
                defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                border: TableBorder(horizontalInside: border),
                columnWidths: const {0: FlexColumnWidth(habitColumnWeight)},
                children: [
                  TableRow(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          l10n(context).habitCount(habits.length),
                          style: textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      for (final day in days)
                        Opacity(
                          opacity: day == today ? 1 : _pastDayOpacity,
                          child: _dateHeading(context, day, tileSize),
                        ),
                    ],
                  ),
                  for (final habit in habits)
                    _habitRow(context, habit, days, tileSize),
                ],
              );
            },
          ),
        ),
        if (habits.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(emptyMessage ?? l10n(context).noHabits),
          ),
      ],
    );
  }

  Widget _dateHeading(BuildContext context, DateTime day, double tileSize) {
    final colors = Theme.of(context).colorScheme;
    final dates = MaterialLocalizations.of(context);
    final isToday = day == today;
    final textTheme = Theme.of(context).textTheme;

    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
        padding: const EdgeInsets.symmetric(vertical: 7),
        constraints: BoxConstraints(minWidth: tileSize),
        decoration:
            isToday
                ? BoxDecoration(
                  color: Theme.of(
                    context,
                  ).colorScheme.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                )
                : null,
        child: Semantics(
          label:
              isToday
                  ? l10n(context).todayDate(dates.formatFullDate(day))
                  : dates.formatFullDate(day),
          excludeSemantics: true,
          child: Column(
            children: [
              Text(
                shortWeekday(context, day.weekday, compact: true),
                style: textTheme.labelMedium?.copyWith(
                  color: isToday ? colors.primary : colors.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                dates.formatDecimal(day.day),
                style: textTheme.titleSmall?.copyWith(
                  color: isToday ? colors.primary : colors.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  TableRow _habitRow(
    BuildContext context,
    Habit habit,
    List<DateTime> days,
    double tileSize,
  ) {
    final color = Color(habit.colorValue);
    final streak = habit.calendarDayStreak(today);
    final streakCount = MaterialLocalizations.of(context).formatDecimal(streak);
    final repeat = habit.repeatMarks(days.first, today, today: today);
    final textTheme = Theme.of(context).textTheme;
    return TableRow(
      children: [
        InkWell(
          onTap: () => onOpenHabit(habit),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Row(
              children: [
                Container(
                  width: tileSize,
                  height: tileSize,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(_tileRadius),
                  ),
                  child: Icon(
                    habitIcon(habit.icon),
                    color: color,
                    size: tileSize * 0.6,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        habit.name,
                        style: textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '🔥$streakCount',
                        semanticsLabel: l10n(
                          context,
                        ).recentStreak(l10n(context).dayCount(streak)),
                        style: textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        for (final day in days)
          _DayMarker(
            habit: habit,
            day: day,
            isToday: day == today,
            active: isActiveOn(habit, day),
            size: tileSize,
            repeat: repeat[dayKey(day)],
            onTap: () => onTrackDay(habit, day),
            onLongPress: () => onEditDay(habit, day),
          ),
      ],
    );
  }
}

class _DayMarker extends StatelessWidget {
  const _DayMarker({
    required this.habit,
    required this.day,
    required this.isToday,
    required this.active,
    required this.size,
    required this.repeat,
    required this.onTap,
    required this.onLongPress,
  });

  final Habit habit;
  final DateTime day;
  final bool isToday;
  final bool active;
  final double size;
  final RepeatMark? repeat;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final color = Color(habit.colorValue);
    final slip = active && habit.isQuitSlipOn(day);
    final progress = active ? habit.dailyProgressOn(day) : 0.0;
    final complete = progress == 1;
    final partial = progress > 0 && !complete;
    final status = switch ((active, slip, complete, partial, repeat)) {
      (false, _, _, _, _) => l10n(context).notStarted,
      (_, true, _, _, _) => l10n(context).slipRecorded,
      (_, _, _, true, _) when habit.type == HabitType.quit => l10n(
        context,
      ).allowanceLeft((progress * 100).round()),
      (_, _, true, _, _) => l10n(context).complete,
      (_, _, _, true, _) => l10n(context).inProgress,
      (_, _, _, _, RepeatMark.free) => l10n(context).dayOff,
      (_, _, _, _, RepeatMark.filled) => l10n(context).coveredByRepeat,
      _ => l10n(context).incomplete,
    };
    final muted = !active || repeat != null;
    final date = MaterialLocalizations.of(context).formatFullDate(day);
    final label = '${habit.name}, $date, $status';

    final marker = Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        label: label,
        button: true,
        enabled: active,
        child: InkWell(
          key: ValueKey('recent-${habit.id}-${dayKey(day)}'),
          onTap: active ? onTap : null,
          onLongPress: active ? onLongPress : null,
          child: SizedBox(
            height: 56,
            child: Center(
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  color:
                      complete
                          ? color
                          : color.withValues(alpha: muted ? 0.07 : 0.13),
                  borderRadius: BorderRadius.circular(_tileRadius),
                ),
                alignment: Alignment.center,
                child:
                    slip
                        ? Icon(Icons.close_rounded, size: 20, color: color)
                        : partial
                        ? SizedBox.square(
                          dimension: size * 0.7,
                          child: CircularProgressIndicator(
                            value: progress,
                            strokeWidth: 2.5,
                            color: color,
                            backgroundColor: color.withValues(alpha: 0.25),
                          ),
                        )
                        : null,
              ),
            ),
          ),
        ),
      ),
    );
    return Opacity(
      opacity: isToday || complete ? 1 : _pastDayOpacity,
      child: marker,
    );
  }
}
