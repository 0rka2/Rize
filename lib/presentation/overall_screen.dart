import 'package:flutter/material.dart';

import '../l10n/localized.dart';

import '../domain/habit.dart';

class DayCompletion {
  const DayCompletion({required this.done, required this.remaining});

  final List<Habit> done;
  final List<Habit> remaining;

  int get completed => done.length;
  int get active => completed + remaining.length;
}

class OverallScreen extends StatefulWidget {
  const OverallScreen({
    required this.today,
    required this.isLoading,
    required this.completionBetween,
    required this.buildHabitCard,
    this.storageMessage,
    super.key,
  });

  final DateTime today;
  final bool isLoading;
  final Map<DateTime, DayCompletion> Function(DateTime start, DateTime end)
  completionBetween;
  final Widget Function(Habit habit, DateTime day) buildHabitCard;
  final Widget? storageMessage;

  @override
  State<OverallScreen> createState() => _OverallScreenState();
}

class _OverallScreenState extends State<OverallScreen> {
  DateTime? _selectedDay;

  @override
  Widget build(BuildContext context) {
    final today = widget.today;
    final currentMonth = DateTime(today.year, today.month);
    final selectedDay = _selectedDay ?? today;
    final month = DateTime(selectedDay.year, selectedDay.month);
    final isCurrentMonth = month == currentMonth;
    final end =
        isCurrentMonth ? today : DateTime(month.year, month.month + 1, 0);
    final completion =
        widget.isLoading
            ? const <DateTime, DayCompletion>{}
            : widget.completionBetween(month, end);

    void selectDay(DateTime day) {
      setState(() => _selectedDay = day == today ? null : day);
    }

    void changeMonth(int offset) {
      final next = DateTime(month.year, month.month + offset);
      selectDay(
        next == currentMonth ? today : DateTime(next.year, next.month + 1, 0),
      );
    }

    return ListView(
      primary: false,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 16),
      children: [
        Text(
          l10n(context).overall,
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
          _MonthlySummary(completion: completion),
          const SizedBox(height: 10),
          _MonthCalendar(
            month: month,
            today: today,
            selectedDay: selectedDay,
            completion: completion,
            onSelectDay: selectDay,
            onPrevious: () => changeMonth(-1),
            onNext: isCurrentMonth ? null : () => changeMonth(1),
          ),
          const SizedBox(height: 10),
          _DayBreakdown(
            day: selectedDay,
            isToday: selectedDay == today,
            completion: completion[selectedDay],
            buildHabitCard: widget.buildHabitCard,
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
    required this.selectedDay,
    required this.completion,
    required this.onSelectDay,
    required this.onPrevious,
    required this.onNext,
  });

  final DateTime month;
  final DateTime today;
  final DateTime selectedDay;
  final Map<DateTime, DayCompletion> completion;
  final ValueChanged<DateTime> onSelectDay;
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
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: l10n(context).previousMonth,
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
                tooltip: l10n(context).nextMonth,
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
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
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
                      selectedDay: selectedDay,
                      completion: completion,
                      onSelectDay: onSelectDay,
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 8),
          const _CalendarLegend(),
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
    required this.selectedDay,
    required this.completion,
    required this.onSelectDay,
  });

  final DateTime day;
  final DateTime month;
  final DateTime today;
  final DateTime selectedDay;
  final Map<DateTime, DayCompletion> completion;
  final ValueChanged<DateTime> onSelectDay;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (day.month != month.month) return const SizedBox(height: 44);

    final dates = MaterialLocalizations.of(context);
    final result = completion[day];
    final isToday = day == today;
    final isFuture = day.isAfter(today);
    final isSelected = day == selectedDay;
    final dateLabel = dates.formatFullDate(day);
    final dayNumber = Text(
      dates.formatDecimal(day.day),
      style: TextStyle(
        color: isToday ? colors.primary : null,
        fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
      ),
    );

    if (isFuture) {
      return SizedBox(
        height: 44,
        child: Center(
          child: Semantics(
            excludeSemantics: true,
            label: dateLabel,
            child: DefaultTextStyle.merge(
              style: TextStyle(color: colors.onSurfaceVariant),
              child: dayNumber,
            ),
          ),
        ),
      );
    }

    void select() => onSelectDay(day);

    return Semantics(
      button: true,
      selected: isSelected,
      onTap: select,
      excludeSemantics: true,
      label:
          result == null
              ? l10n(context).dateNoHabitsDue(dateLabel)
              : l10n(
                context,
              ).dateHabitCompletion(dateLabel, result.completed, result.active),
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: isSelected ? colors.primary.withValues(alpha: 0.19) : null,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: select,
          child: SizedBox(
            height: 44,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child:
                    result == null
                        ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [dayNumber, const _NoHabitsMark()],
                        )
                        : SizedBox.square(
                          dimension: 34,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              _CompletionRing(
                                value: result.completed / result.active,
                              ),
                              Center(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: dayNumber,
                                ),
                              ),
                            ],
                          ),
                        ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NoHabitsMark extends StatelessWidget {
  const _NoHabitsMark();

  @override
  Widget build(BuildContext context) => Icon(
    Icons.remove_rounded,
    size: 12,
    color: Theme.of(context).colorScheme.onSurfaceVariant,
  );
}

class _CalendarLegend extends StatelessWidget {
  const _CalendarLegend();

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: DefaultTextStyle.merge(
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          fontSize: 12,
        ),
        child: Wrap(
          spacing: 14,
          runSpacing: 4,
          alignment: WrapAlignment.center,
          children: [
            for (final (value, label) in [
              (1.0, l10n(context).allDone),
              (0.0, l10n(context).noneDone),
              (null, l10n(context).noneDue),
            ])
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (value == null)
                    const _NoHabitsMark()
                  else
                    SizedBox.square(
                      dimension: 11,
                      child: _CompletionRing(value: value),
                    ),
                  const SizedBox(width: 5),
                  Text(label),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _MonthlySummary extends StatelessWidget {
  const _MonthlySummary({required this.completion});

  final Map<DateTime, DayCompletion> completion;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    var completed = 0;
    var active = 0;
    var perfectDays = 0;
    for (final result in completion.values) {
      completed += result.completed;
      active += result.active;
      if (result.remaining.isEmpty) perfectDays++;
    }

    final theme = Theme.of(context).textTheme;
    final caption = theme.bodySmall?.copyWith(color: colors.onSurfaceVariant);
    return _OverallCard(
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n(context).monthCompletion, style: caption),
                Text(
                  active == 0 ? '—' : percent(context, completed / active),
                  style: theme.headlineMedium?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  active == 0
                      ? l10n(context).noActivityMonth
                      : l10n(context).habitDaysComplete(completed, active),
                  style: caption,
                ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Container(
              decoration: BoxDecoration(
                border: BorderDirectional(
                  start: BorderSide(
                    color: colors.onSurfaceVariant.withValues(alpha: 0.3),
                  ),
                ),
              ),
              padding: const EdgeInsetsDirectional.only(start: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    decimal(context, perfectDays),
                    style: theme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(l10n(context).perfectDays, style: caption),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DayBreakdown extends StatelessWidget {
  const _DayBreakdown({
    required this.day,
    required this.isToday,
    required this.completion,
    required this.buildHabitCard,
  });

  final DateTime day;
  final bool isToday;
  final DayCompletion? completion;
  final Widget Function(Habit habit, DateTime day) buildHabitCard;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final date = MaterialLocalizations.of(context).formatMediumDate(day);
    final result = completion;
    final theme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                liveRegion: true,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Expanded(
                      flex: 3,
                      child: Text(
                        isToday ? l10n(context).todayWithDate(date) : date,
                        style: theme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (result != null) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: Text(
                          l10n(
                            context,
                          ).fractionDone(result.completed, result.active),
                          textAlign: TextAlign.end,
                          style: theme.labelLarge?.copyWith(
                            color: colors.primary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (result == null) ...[
                const SizedBox(height: 4),
                Text(
                  l10n(context).noHabitsDue,
                  style: TextStyle(color: colors.onSurfaceVariant),
                ),
              ],
            ],
          ),
        ),
        if (result != null) ...[
          Divider(
            height: 12,
            indent: 4,
            endIndent: 4,
            color: colors.onSurfaceVariant.withValues(alpha: 0.2),
          ),
          if (result.done.isNotEmpty)
            ..._habitCards(context, l10n(context).done, result.done),
          if (result.remaining.isNotEmpty)
            ..._habitCards(
              context,
              isToday ? l10n(context).stillToDo : l10n(context).missed,
              result.remaining,
            ),
        ],
      ],
    );
  }

  List<Widget> _habitCards(
    BuildContext context,
    String label,
    List<Habit> habits,
  ) {
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
        child: Semantics(
          header: true,
          child: Text(
            label,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
      for (final habit in habits)
        Padding(
          key: ValueKey(habit.id),
          padding: const EdgeInsets.only(top: 8),
          child: buildHabitCard(habit, day),
        ),
    ];
  }
}

class _CompletionRing extends StatelessWidget {
  const _CompletionRing({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    return CircularProgressIndicator(
      value: value,
      color: Theme.of(context).colorScheme.primary,
      backgroundColor: Theme.of(
        context,
      ).colorScheme.onSurfaceVariant.withValues(alpha: 0.42),
      strokeWidth: 2.5,
      strokeAlign: CircularProgressIndicator.strokeAlignInside,
      strokeCap: StrokeCap.round,
      trackGap: 0,
      padding: EdgeInsets.zero,
    );
  }
}

class _OverallCard extends StatelessWidget {
  const _OverallCard({
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(20),
      child: Padding(padding: padding, child: child),
    );
  }
}
