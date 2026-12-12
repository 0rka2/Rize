import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/localized.dart';

import '../domain/habit.dart';

enum _TrendRange {
  week(7),
  month(30),
  year(12);

  const _TrendRange(this.length);

  String label(BuildContext context) => switch (this) {
    _TrendRange.week => l10n(context).oneWeek,
    _TrendRange.month => l10n(context).oneMonth,
    _TrendRange.year => l10n(context).oneYear,
  };
  final int length;
}

class _TrendPoint {
  const _TrendPoint({
    required this.date,
    required this.progress,
    required this.description,
    this.slip = false,
  });

  final DateTime date;
  final double? progress;
  final String description;
  final bool slip;
}

class HabitTrend extends StatefulWidget {
  const HabitTrend({required this.habit, required this.today, super.key});

  final Habit habit;
  final DateTime today;

  @override
  State<HabitTrend> createState() => _HabitTrendState();
}

class _HabitTrendState extends State<HabitTrend> {
  _TrendRange _range = _TrendRange.week;
  DateTime? _selection;

  bool get _quit => widget.habit.type == HabitType.quit;

  bool get _usesPercentage =>
      widget.habit.trackingMode == TrackingMode.yesNo ||
      (_quit && !widget.habit.hasQuitLimit);

  bool _countsForProgress(
    DateTime day,
    bool active,
    Map<String, RepeatMark> repeats,
  ) {
    final key = dayKey(day);
    return active &&
        (!repeats.containsKey(key) ||
            widget.habit.dailyCounts.containsKey(key));
  }

  double _progressOn(DateTime day, bool complete) {
    final habit = widget.habit;
    if (_usesPercentage) return complete ? 100 : 0;
    final count = habit.countOn(day);
    if (!_quit) return count;
    return complete ? math.max(0, habit.quitLimit - count) : 0;
  }

  _TrendPoint _dayPoint(DateTime date, Map<String, RepeatMark> repeats) {
    final habit = widget.habit;
    final key = dayKey(date);
    final amount = habit.dailyCounts[key]?.toDouble();
    final active = habit.isActiveOn(date, today: widget.today);
    final complete = active && habit.isCompleteOn(date, today: widget.today);
    final slip = habit.isQuitSlipOn(date);
    final status = switch ((active, slip, complete, repeats[key])) {
      (false, _, _, _) => l10n(context).notStarted,
      (_, true, _, _) => l10n(context).slip,
      (_, _, true, _) when habit.type == HabitType.quit =>
        habit.hasQuitLimit ? l10n(context).underLimit : l10n(context).slipFree,
      (_, _, true, _) => l10n(context).completed,
      (_, _, _, RepeatMark.free) => l10n(context).dayOff,
      (_, _, _, RepeatMark.filled) => l10n(context).coveredByRepeat,
      _ when amount == null => l10n(context).noCheckIn,
      _ => l10n(context).goalNotReached,
    };
    final binary = habit.trackingMode == TrackingMode.yesNo;
    final description = switch (amount) {
      _ when binary => status,
      final value? => '${_withUnit(context, value, habit)} · $status',
      _ when complete => l10n(context).noAmountLogged(status),
      _ => status,
    };
    return _TrendPoint(
      date: date,
      progress:
          _countsForProgress(date, active, repeats)
              ? _progressOn(date, complete)
              : null,
      description: description,
      slip: slip,
    );
  }

  _TrendPoint _monthPoint(DateTime start, Map<String, RepeatMark> repeats) {
    final habit = widget.habit;
    final today = widget.today;
    if (start.isAfter(today)) {
      return _TrendPoint(
        date: start,
        progress: null,
        description: l10n(context).futureMonth,
      );
    }
    final nextMonth = DateTime(start.year, start.month + 1);
    var total = 0.0;
    var eligible = 0;
    var successful = 0;
    var slips = 0;
    for (
      var day = start;
      day.isBefore(nextMonth) && !day.isAfter(today);
      day = shiftHabitDay(day, 1)
    ) {
      final active = habit.isActiveOn(day, today: today);
      if (!_countsForProgress(day, active, repeats)) continue;
      final complete = habit.isCompleteOn(day, today: today);
      eligible++;
      total += _progressOn(day, complete);
      if (complete) successful++;
      if (habit.isQuitSlipOn(day)) slips++;
    }

    final average = eligible == 0 ? null : total / eligible;
    final summary = switch (average) {
      null => l10n(context).noEligibleDays,
      _ when _usesPercentage => l10n(context).trendSuccess(
        _formatAmount(context, average, rounded: true),
        successful,
        eligible,
      ),
      _ => l10n(context).trendAverage(
        _withUnit(context, average, habit, rounded: true),
        _quit ? l10n(context).allowanceSuffix : '',
        eligible,
      ),
    };
    return _TrendPoint(
      date: start,
      progress: average,
      description:
          habit.type == HabitType.quit
              ? '$summary · ${l10n(context).slipCount(slips)}'
              : summary,
      slip: slips > 0,
    );
  }

  void _select(DateTime date) {
    if (_range == _TrendRange.year && !date.isAfter(widget.today)) {
      final today = widget.today;
      final end = DateTime(date.year, date.month + 1, 0);
      date = end.isAfter(today) ? today : end;
    }
    if (_selection == date) return;
    setState(() => _selection = date);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final habit = widget.habit;
    final dates = MaterialLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final today = widget.today;
    final yearly = _range == _TrendRange.year;
    final firstDay =
        yearly ? DateTime(today.year) : shiftHabitDay(today, 1 - _range.length);
    final repeats = habit.repeatMarks(firstDay, today, today: today);
    final points = [
      for (var index = 0; index < _range.length; index++)
        yearly
            ? _monthPoint(DateTime(today.year, index + 1), repeats)
            : _dayPoint(shiftHabitDay(firstDay, index), repeats),
    ];
    final selection = _selection ?? today;
    final period =
        yearly ? DateTime(selection.year, selection.month) : selection;
    final match = points.indexWhere((point) => point.date == period);
    final index =
        match < 0 ? (yearly ? today.month - 1 : points.length - 1) : match;
    final selected = points[index];
    final first = points.first.date;
    final last = points.last.date;
    final formatDate =
        first.year == last.year
            ? dates.formatShortMonthDay
            : dates.formatShortDate;
    final dateRange =
        yearly
            ? dates.formatYear(today)
            : '${formatDate(first)} – ${formatDate(last)}';
    final periodName =
        yearly ? l10n(context).monthUnit : l10n(context).calendarDay;
    return Card(
      margin: EdgeInsets.zero,
      color: colors.surface,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _TrendHeader(
              range: _range,
              onChanged: (range) {
                if (_range == range) return;
                setState(() {
                  if (range != _TrendRange.year &&
                      (selection.isAfter(today) ||
                          selection.isBefore(
                            shiftHabitDay(today, 1 - range.length),
                          ))) {
                    _selection = today;
                  }
                  _range = range;
                });
              },
            ),
            const SizedBox(height: 8),
            Text(dateRange, style: TextStyle(color: colors.onSurfaceVariant)),
            const SizedBox(height: 18),
            _TrendChart(
              habit: habit,
              points: points,
              range: _range,
              usesPercentage: _usesPercentage,
              selected: selected.date,
              onSelect: _select,
            ),
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    yearly
                        ? dates.formatMonthYear(selected.date)
                        : dates.formatFullDate(selected.date),
                    style: text.titleSmall,
                  ),
                ),
                IconButton(
                  tooltip:
                      yearly
                          ? l10n(context).previousTrendMonth
                          : l10n(context).previousNamed(periodName),
                  onPressed:
                      index == 0 ? null : () => _select(points[index - 1].date),
                  icon: const Icon(Icons.chevron_left),
                ),
                IconButton(
                  tooltip:
                      yearly
                          ? l10n(context).nextTrendMonth
                          : l10n(context).nextNamed(periodName),
                  onPressed:
                      index == points.length - 1
                          ? null
                          : () => _select(points[index + 1].date),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            Text(
              selected.description,
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _TrendHeader extends StatelessWidget {
  const _TrendHeader({required this.range, required this.onChanged});

  final _TrendRange range;
  final ValueChanged<_TrendRange> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final title = Semantics(
      header: true,
      child: Text(
        l10n(context).trending,
        style: Theme.of(
          context,
        ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      ),
    );
    final selector = Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      borderRadius: BorderRadius.circular(28),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Row(
          children: [
            for (final option in _TrendRange.values)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: option == range,
                  child: Material(
                    color:
                        option == range
                            ? colors.onSurfaceVariant.withValues(alpha: 0.24)
                            : Colors.transparent,
                    borderRadius: BorderRadius.circular(24),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => onChanged(option),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 44),
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 6,
                            ),
                            child: Text(
                              option.label(context),
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.labelLarge
                                  ?.copyWith(color: colors.onSurface),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >=
            MediaQuery.textScalerOf(context).scale(310)) {
          return Row(spacing: 12, children: [title, Expanded(child: selector)]);
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [title, selector],
        );
      },
    );
  }
}

class _TrendChart extends StatelessWidget {
  const _TrendChart({
    required this.habit,
    required this.points,
    required this.range,
    required this.usesPercentage,
    required this.selected,
    required this.onSelect,
  });

  static const _height = 168.0;
  static const _slipColor = Color(0xFFFF7272);

  final Habit habit;
  final List<_TrendPoint> points;
  final _TrendRange range;
  final bool usesPercentage;
  final DateTime selected;
  final ValueChanged<DateTime> onSelect;

  bool get _yearly => range == _TrendRange.year;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final goal = usesPercentage ? 100.0 : habit.dailyTrackingThreshold;
    final maximum = points.fold(
      goal,
      (value, point) => math.max(value, point.progress ?? 0),
    );
    final ticks =
        usesPercentage ? [100.0, 75.0, 50.0, 25.0, 0.0] : _axisTicks(maximum);
    final scale = ticks.first;
    final color = Color(habit.colorValue);
    final trackColor = Color.alphaBlend(
      color.withValues(alpha: 0.27),
      colors.surface,
    );
    final textScaler = MediaQuery.textScalerOf(context);
    final tickHeight = textScaler.scale(16);
    final dates = MaterialLocalizations.of(context);
    final label = Theme.of(
      context,
    ).textTheme.labelSmall?.copyWith(color: colors.onSurfaceVariant);

    return LayoutBuilder(
      builder: (context, constraints) {
        final axisWidth = (constraints.maxWidth * 0.22).clamp(44.0, 84.0);
        final plotWidth = constraints.maxWidth - axisWidth;
        final showAllDates = plotWidth / points.length >= textScaler.scale(19);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: axisWidth,
                  height: _height + tickHeight,
                  child: Stack(
                    children: [
                      for (final tick in ticks)
                        PositionedDirectional(
                          start: 0,
                          end: 6,
                          top: _height * (1 - tick / scale),
                          height: tickHeight,
                          child: Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                _axisLabel(context, tick),
                                style: label,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    children: [
                      SizedBox(height: tickHeight / 2),
                      _plot(context, plotWidth, scale, goal, color, trackColor),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          for (var index = 0; index < points.length; index++)
                            Expanded(
                              child: ExcludeSemantics(
                                child: SizedBox(
                                  height: tickHeight,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      _dateLabel(
                                        context,
                                        index,
                                        dates,
                                        showAllDates,
                                      ),
                                      style:
                                          points[index].date == selected
                                              ? label?.copyWith(
                                                color: colors.onSurface,
                                              )
                                              : label,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Padding(
              padding: EdgeInsetsDirectional.only(start: axisWidth),
              child: Wrap(
                spacing: 12,
                runSpacing: 6,
                children: [
                  _ChartLegend(
                    marker: _LegendSwatch(color: color),
                    label: l10n(context).done,
                  ),
                  _ChartLegend(
                    marker: _LegendSwatch(color: trackColor),
                    label: l10n(context).notDone,
                  ),
                  if (habit.type == HabitType.quit)
                    _ChartLegend(
                      marker: Icon(Icons.close, size: 12, color: _slipColor),
                      label: l10n(context).slip,
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _plot(
    BuildContext context,
    double width,
    double scale,
    double goal,
    Color color,
    Color trackColor,
  ) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final dates = MaterialLocalizations.of(context);
    final formatDate = _yearly ? dates.formatMonthYear : dates.formatFullDate;
    final barWidth = math.min(12.0, width / points.length * 0.36);

    return SizedBox(
      height: _height,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onHorizontalDragUpdate: (details) {
          final column = (details.localPosition.dx / width * points.length)
              .floor()
              .clamp(0, points.length - 1);
          final index = rtl ? points.length - 1 - column : column;
          onSelect(points[index].date);
        },
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final point in points)
              Expanded(
                child: Semantics(
                  label: '${formatDate(point.date)}. ${point.description}',
                  selected: point.date == selected,
                  button: true,
                  child: InkWell(
                    key: ValueKey(
                      'trend-${_yearly ? 'month' : 'day'}-${dayKey(point.date)}',
                    ),
                    onTap: () => onSelect(point.date),
                    child: _bar(
                      point,
                      barWidth,
                      scale,
                      goal,
                      color,
                      trackColor,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _bar(
    _TrendPoint point,
    double width,
    double scale,
    double goal,
    Color color,
    Color trackColor,
  ) {
    final progress = point.progress;
    final date = dayKey(point.date);
    return ColoredBox(
      color:
          point.date == selected
              ? color.withValues(alpha: 0.09)
              : Colors.transparent,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          if (progress != null && goal > 0)
            _roundedBar(
              key: ValueKey('trend-track-$date'),
              width: width,
              height: goal / scale * _height,
              color: trackColor,
            ),
          if (progress != null && progress > 0)
            _roundedBar(
              key: ValueKey('trend-bar-$date'),
              width: width,
              height: progress / scale * _height,
              color: color,
            ),
          if (point.slip)
            Positioned(
              top: 2,
              left: 0,
              right: 0,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Icon(
                    Icons.close,
                    key: ValueKey('trend-slip-$date'),
                    size: 12,
                    color: _slipColor,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _roundedBar({
    required Key key,
    required double width,
    required double height,
    required Color color,
  }) => Container(
    key: key,
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(width / 2),
    ),
  );

  String _dateLabel(
    BuildContext context,
    int index,
    MaterialLocalizations dates,
    bool showAllDates,
  ) {
    final date = points[index].date;
    if (_yearly) return monthName(context, date, abbreviated: true);
    final day = dates.formatDecimal(date.day);
    if (range == _TrendRange.week) {
      return '${dates.formatDecimal(date.month)}.$day';
    }
    return showAllDates ||
            index == points.length - 1 ||
            (index % 7 == 0 && index < points.length - 3)
        ? day
        : '';
  }

  String _axisLabel(BuildContext context, double value) {
    if (usesPercentage) return '${value.toInt()}%';
    return _withUnit(context, value, habit, rounded: value >= 0.01);
  }
}

List<double> _axisTicks(double maximum) {
  if (maximum <= 0) return [1, 0.5, 0];
  final desiredStep = maximum / 3;
  final magnitude = math.pow(10, (math.log(desiredStep) / math.ln10).floor());
  final step =
      [
        1,
        2,
        2.5,
        3,
        4,
        5,
        7.5,
        10,
      ].firstWhere((factor) => factor * magnitude >= desiredStep) *
      magnitude;
  final intervals = (maximum / step).ceil();
  return [for (var tick = intervals; tick >= 0; tick--) tick * step.toDouble()];
}

String _withUnit(
  BuildContext context,
  double value,
  Habit habit, {
  bool rounded = false,
}) {
  final unit = trackingUnit(context, habit).trim();
  return '${_formatAmount(context, value, rounded: rounded)}${unit.isEmpty ? '' : ' $unit'}';
}

String _formatAmount(
  BuildContext context,
  double value, {
  bool rounded = false,
}) {
  if (value == value.truncateToDouble()) return value.toInt().toString();
  if (!rounded) return decimal(context, value);
  if (value > 0 && value < 0.01) return '<${decimal(context, 0.01)}';
  return decimal(context, double.parse(value.toStringAsFixed(2)));
}

class _LegendSwatch extends StatelessWidget {
  const _LegendSwatch({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) =>
      SizedBox(width: 10, height: 10, child: ColoredBox(color: color));
}

class _ChartLegend extends StatelessWidget {
  const _ChartLegend({required this.marker, required this.label});

  final Widget marker;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        marker,
        Flexible(
          child: Text(label, style: Theme.of(context).textTheme.labelSmall),
        ),
      ],
    );
  }
}
