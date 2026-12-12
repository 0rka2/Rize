import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../domain/habit.dart';
import '../domain/rank_progress.dart';
import '../l10n/localized.dart';
import 'habit_icons.dart';
import 'rank_copy.dart';

const _tabularFigures = [FontFeature.tabularFigures()];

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
    required this.habits,
    required this.onOpenHabit,
    this.storageMessage,
    super.key,
  });

  final DateTime today;
  final bool isLoading;
  final Map<DateTime, DayCompletion> Function(DateTime start, DateTime end)
  completionBetween;
  final List<Habit> habits;
  final Future<void> Function(Habit habit) onOpenHabit;
  final Widget? storageMessage;

  @override
  State<OverallScreen> createState() => _OverallScreenState();
}

class _OverallScreenState extends State<OverallScreen> {
  DateTime? _selectedDay;

  List<Habit> _completedHabitsOn(DateTime day, DayCompletion? completion) {
    if (completion == null) return const [];
    if (day != widget.today) return completion.done;

    return [
      ...completion.done,
      for (final habit in completion.remaining)
        if (habit.isCompleteOn(day, today: day, allowAtQuitLimit: true)) habit,
    ];
  }

  void _openCompletedDay(DateTime day) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder:
            (_) => _CompletedDayScreen(
              day: day,
              completedHabits:
                  () => _completedHabitsOn(
                    day,
                    widget.completionBetween(day, day)[day],
                  ),
              onOpenHabit: widget.onOpenHabit,
            ),
      ),
    );
  }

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
    final todayCompletion =
        widget.isLoading
            ? null
            : isCurrentMonth
            ? completion[today]
            : widget.completionBetween(today, today)[today];
    final doneToday = _completedHabitsOn(today, todayCompletion);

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
          style: Theme.of(
            context,
          ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 16),
        if (widget.storageMessage case final message?) message,
        if (widget.isLoading)
          const Center(child: CircularProgressIndicator())
        else ...[
          _RankCard(habits: widget.habits, today: today),
          const SizedBox(height: 10),
          _MonthlySummary(completion: completion),
          const SizedBox(height: 10),
          _MonthCalendar(
            month: month,
            today: today,
            selectedDay: selectedDay,
            completion: completion,
            onSelectDay: (day) {
              selectDay(day);
              if (day.isBefore(today)) _openCompletedDay(day);
            },
            onPrevious: () => changeMonth(-1),
            onNext: isCurrentMonth ? null : () => changeMonth(1),
          ),
          if (doneToday.isNotEmpty) ...[
            const SizedBox(height: 10),
            _DoneTodayCard(
              day: today,
              habits: doneToday,
              onOpenHabit: widget.onOpenHabit,
              onSeeAll: () => _openCompletedDay(today),
            ),
          ],
        ],
      ],
    );
  }
}

class _RankCard extends StatelessWidget {
  const _RankCard({required this.habits, required this.today});

  final List<Habit> habits;
  final DateTime today;

  String _rankName(HabitRank rank, BuildContext context) => switch (rank) {
    HabitRank.ember => l10n(context).rankEmber,
    HabitRank.spark => l10n(context).rankSpark,
    HabitRank.flame => l10n(context).rankFlame,
    HabitRank.blaze => l10n(context).rankBlaze,
    HabitRank.inferno => l10n(context).rankInferno,
  };

  @override
  Widget build(BuildContext context) {
    final progress = calculateRankProgress(habits, today);
    final rank = progress.rank;
    final nextRank = rank.next;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final rankName = _rankName(rank, context);
    final rankAsset = 'assets/ranks/${rank.name}.png';

    return _OverallCard(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
      child: Stack(
        children: [
          PositionedDirectional(
            top: -8,
            end: -8,
            child: IconButton(
              tooltip: l10n(context).rankInfoTitle,
              icon: const Icon(Icons.info_outline_rounded),
              onPressed:
                  () => showDialog<void>(
                    context: context,
                    builder: (_) => const _RankInfoDialog(),
                  ),
            ),
          ),
          Column(
            children: [
              Image.asset(
                rankAsset,
                width: 96,
                height: 96,
                fit: BoxFit.contain,
              ),
              const SizedBox(height: 2),
              Text(
                l10n(context).currentRank,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              Text(
                rankName,
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 16),
              if (nextRank != null) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n(context).nextRank(_rankName(nextRank, context)),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      l10n(
                        context,
                      ).rankDays(progress.days, progress.daysToNextRank),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontFeatures: _tabularFigures,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                LinearProgressIndicator(
                  value: progress.progress,
                  minHeight: 10,
                  borderRadius: BorderRadius.circular(8),
                  color: colors.primary,
                  backgroundColor: colors.onSurfaceVariant.withValues(
                    alpha: 0.24,
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    l10n(context).daysToNextRank(progress.daysRemaining),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ] else ...[
                Text(
                  l10n(context).highestRank,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final item in HabitRank.values)
                    Expanded(
                      child: Column(
                        children: [
                          Opacity(
                            opacity: item == rank ? 1 : 0.48,
                            child: Image.asset(
                              'assets/ranks/${item.name}.png',
                              width: item == rank ? 38 : 30,
                              height: item == rank ? 38 : 30,
                              fit: BoxFit.contain,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _rankName(item, context),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: item == rank ? colors.primary : null,
                              fontWeight:
                                  item == rank
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RankInfoDialog extends StatefulWidget {
  const _RankInfoDialog();

  @override
  State<_RankInfoDialog> createState() => _RankInfoDialogState();
}

class _RankInfoDialogState extends State<_RankInfoDialog> {
  static const _slides = [
    (
      rank: 'ember',
      title: 'Build your flame',
      body: 'Every perfect day adds a little more fire.',
    ),
    (
      rank: 'spark',
      title: 'A spark becomes a flame',
      body: 'Keep showing up for your habits and watch your rank grow.',
    ),
    (
      rank: 'flame',
      title: 'Every flame can rise again',
      body:
          'Miss a day and your rank cools a little. Start again and build it back.',
    ),
  ];

  final _controller = PageController();
  var _currentPage = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Dialog(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
        child: SizedBox(
          height: 390,
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n(context).rankInfoTitle,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: l10n(context).close,
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              Expanded(
                child: PageView.builder(
                  controller: _controller,
                  itemCount: _slides.length,
                  onPageChanged: (page) => setState(() => _currentPage = page),
                  itemBuilder: (context, index) {
                    final slide = _slides[index];
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Image.asset(
                            'assets/ranks/${slide.rank}.png',
                            width: 120,
                            height: 120,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            slide.title,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            slide.body,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                              height: 1.45,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var index = 0; index < _slides.length; index++)
                    Container(
                      width: index == _currentPage ? 18 : 7,
                      height: 7,
                      margin: const EdgeInsetsDirectional.only(end: 5),
                      decoration: BoxDecoration(
                        color:
                            index == _currentPage
                                ? colors.primary
                                : colors.onSurfaceVariant.withValues(
                                  alpha: 0.35,
                                ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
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
    final theme = Theme.of(context);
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
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontSize: 18,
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
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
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
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    if (day.month != month.month) return const SizedBox(height: 44);

    final dates = MaterialLocalizations.of(context);
    final result = completion[day];
    final isToday = day == today;
    final isFuture = day.isAfter(today);
    final isSelected = day == selectedDay;
    final dateLabel = dates.formatFullDate(day);
    final dayNumber = Text(
      dates.formatDecimal(day.day),
      style: theme.textTheme.bodyLarge?.copyWith(
        color:
            isToday
                ? colors.primary
                : isFuture
                ? colors.onSurfaceVariant
                : colors.onSurface,
        fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
        letterSpacing: 0,
        fontFeatures: _tabularFigures,
      ),
    );

    if (isFuture) {
      return SizedBox(
        height: 44,
        child: Center(
          child: Semantics(
            excludeSemantics: true,
            label: dateLabel,
            child: dayNumber,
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
    final theme = Theme.of(context);
    return ExcludeSemantics(
      child: DefaultTextStyle.merge(
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontSize: 13,
          letterSpacing: 0.1,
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
                  Flexible(child: Text(label)),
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
    final caption = theme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
      fontSize: 13,
      height: 1.35,
      letterSpacing: 0.1,
    );
    return _OverallCard(
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n(context).monthCompletion,
                  style: caption?.copyWith(fontWeight: FontWeight.w600),
                ),
                Text(
                  active == 0 ? '—' : percent(context, completed / active),
                  style: theme.headlineLarge?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w800,
                    height: 1.15,
                    fontFeatures: _tabularFigures,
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
                      fontFeatures: _tabularFigures,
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

List<Habit> _sortByCompletionTime(List<Habit> habits, DateTime day) {
  final entries = habits.indexed.toList();
  entries.sort((first, second) {
    final firstTime = first.$2.completionTimeOn(day);
    final secondTime = second.$2.completionTimeOn(day);
    final timeOrder = switch ((firstTime, secondTime)) {
      (final first?, final second?) => second.compareTo(first),
      (null, null) => 0,
      (null, _) => 1,
      _ => -1,
    };
    return timeOrder == 0 ? first.$1.compareTo(second.$1) : timeOrder;
  });
  return entries.map((entry) => entry.$2).toList();
}

class _DoneTodayCard extends StatelessWidget {
  const _DoneTodayCard({
    required this.day,
    required this.habits,
    required this.onOpenHabit,
    required this.onSeeAll,
  });

  static const _previewLimit = 3;
  final DateTime day;
  final List<Habit> habits;
  final Future<void> Function(Habit habit) onOpenHabit;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    final preview = _sortByCompletionTime(habits, day).take(_previewLimit);
    return _OverallCard(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                flex: 3,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Semantics(
                    header: true,
                    child: Text(
                      l10n(context).doneToday,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
              Flexible(
                flex: 2,
                child: TextButton(
                  onPressed: onSeeAll,
                  child: Text(
                    l10n(context).seeAll,
                    textAlign: TextAlign.end,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
          Divider(
            height: 8,
            thickness: 1,
            indent: 8,
            endIndent: 8,
            color: Theme.of(
              context,
            ).colorScheme.onSurface.withValues(alpha: 0.10),
          ),
          for (final habit in preview)
            _CompletedHabitRow(
              habit: habit,
              day: day,
              onTap: () => onOpenHabit(habit),
            ),
        ],
      ),
    );
  }
}

class _CompletedDayScreen extends StatefulWidget {
  const _CompletedDayScreen({
    required this.day,
    required this.completedHabits,
    required this.onOpenHabit,
  });

  final DateTime day;
  final List<Habit> Function() completedHabits;
  final Future<void> Function(Habit habit) onOpenHabit;

  @override
  State<_CompletedDayScreen> createState() => _CompletedDayScreenState();
}

class _CompletedDayScreenState extends State<_CompletedDayScreen> {
  @override
  Widget build(BuildContext context) {
    final day = widget.day;
    final dates = MaterialLocalizations.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final theme = Theme.of(context);
    final habits = _sortByCompletionTime(widget.completedHabits(), day);
    return Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        toolbarHeight: 16 + MediaQuery.textScalerOf(context).scale(60),
        title: Semantics(
          label: dates.formatFullDate(day),
          excludeSemantics: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                fullWeekday(context, day.weekday),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                DateFormat.yMMMMd(locale).format(day),
                style: theme.textTheme.titleLarge?.copyWith(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
      ),
      body: SafeArea(
        child:
            habits.isEmpty
                ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      l10n(context).noHabitsCompleted,
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
                : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: habits.length,
                  itemBuilder: (context, index) {
                    final habit = habits[index];
                    return _CompletedHabitRow(
                      habit: habit,
                      day: day,
                      onTap: () async {
                        await widget.onOpenHabit(habit);
                        if (mounted) setState(() {});
                      },
                    );
                  },
                ),
      ),
    );
  }
}

class _CompletedHabitRow extends StatelessWidget {
  const _CompletedHabitRow({
    required this.habit,
    required this.day,
    required this.onTap,
  });

  final Habit habit;
  final DateTime day;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = Color(habit.colorValue);
    final time = habit.completionTimeOn(day);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(habitIcon(habit.icon), color: color, size: 18),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 3,
              child: Text(
                habit.name,
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w500,
                  height: 1.3,
                  letterSpacing: 0,
                ),
              ),
            ),
            if (time != null) ...[
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  MaterialLocalizations.of(context).formatTimeOfDay(
                    TimeOfDay.fromDateTime(time.toLocal()),
                    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(
                      context,
                    ),
                  ),
                  textAlign: TextAlign.end,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0,
                    fontFeatures: _tabularFigures,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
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
