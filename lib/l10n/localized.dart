import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../domain/habit.dart';
import '../domain/habit_category.dart';
import 'generated/app_localizations.dart';

AppLocalizations l10n(BuildContext context) => AppLocalizations.of(context);

String _locale(BuildContext context) =>
    Localizations.localeOf(context).toLanguageTag();

String decimal(BuildContext context, num value) => value
    .toString()
    .replaceFirst(RegExp(r'\.0$'), '')
    .replaceFirst(
      '.',
      NumberFormat.decimalPattern(_locale(context)).symbols.DECIMAL_SEP,
    );

String percent(BuildContext context, double ratio) =>
    NumberFormat.percentPattern(_locale(context)).format(ratio);

String compactDecimal(BuildContext context, num value) =>
    NumberFormat.compact(locale: _locale(context)).format(value);

double? parseDecimal(String value) =>
    double.tryParse(value.trim().replaceAll(',', '.'));

String trackingUnit(BuildContext context, Habit habit) =>
    habit.trackingMode == TrackingMode.count && habit.unit == 'times'
        ? l10n(context).times
        : habit.unit;

String fullWeekday(BuildContext context, int weekday) =>
    DateFormat.EEEE(_locale(context)).format(DateTime(2024, 1, weekday));

String shortWeekday(BuildContext context, int weekday, {bool compact = false}) {
  final locale = _locale(context);
  if (compact && Localizations.localeOf(context).languageCode == 'en') {
    return const ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'][weekday - 1];
  }
  return DateFormat.E(
    locale,
  ).format(DateTime(2024, 1, weekday)).replaceFirst(RegExp(r'\.$'), '');
}

String monthName(
  BuildContext context,
  DateTime date, {
  bool abbreviated = false,
}) {
  final locale = _locale(context);
  return (abbreviated ? DateFormat.LLL(locale) : DateFormat.LLLL(locale))
      .format(date);
}

String trackingDate(BuildContext context, DateTime date) {
  final locale = _locale(context);
  return (Localizations.localeOf(context).languageCode == 'en'
          ? DateFormat('EEE, d MMM', locale)
          : DateFormat.MMMEd(locale))
      .format(date);
}

String categoryLabel(BuildContext context, HabitCategory category) {
  final strings = l10n(context);
  return switch (category.id) {
    'art' => strings.art,
    'finances' => strings.finances,
    'fitness' => strings.fitness,
    'health' => strings.health,
    'nutrition' => strings.nutrition,
    'social' => strings.social,
    'study' => strings.study,
    'work' => strings.work,
    'other' => strings.other,
    'morning' => strings.morning,
    'day' => strings.day,
    'evening' => strings.evening,
    _ => category.name,
  };
}
