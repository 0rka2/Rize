import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/habit_notifications.dart';
import '../domain/habit.dart';
import '../l10n/localized.dart';
import '../theme/app_colors.dart';
import 'unsaved_changes.dart';

Future<void> requestHabitReminderPermissions(BuildContext context) async {
  final permissions = await HabitNotifications.permissions();
  if (!context.mounted) return;

  if (!permissions.notifications) {
    final allowed = await HabitNotifications.requestNotificationPermission();
    if (!context.mounted) return;
    if (!allowed) {
      final strings = l10n(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(strings.reminderPermissionDenied),
          action: SnackBarAction(
            label: strings.settings,
            onPressed: HabitNotifications.openNotificationSettings,
          ),
        ),
      );
      return;
    }
  }

  if (permissions.exactAlarms) return;
  final open = await showDialog<bool>(
    context: context,
    builder: (context) {
      final strings = l10n(context);
      return AlertDialog(
        title: Text(strings.habitReminders),
        content: Text(strings.exactAlarmPermissionDenied),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(strings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(strings.settings),
          ),
        ],
      );
    },
  );
  if (open == true) await HabitNotifications.openExactAlarmSettings();
}

TimeOfDay habitReminderTime(int minute) =>
    TimeOfDay(hour: minute ~/ 60, minute: minute % 60);

DateTime _weekday(int day) => DateTime(2024, 1, day + 1);

String _daysLabel(BuildContext context, int weekdays) {
  final strings = l10n(context);
  final format = DateFormat.E(Localizations.localeOf(context).toString());
  return switch (weekdays) {
    repeatAllDays => strings.daily,
    repeatWeekdays => strings.weekdays,
    repeatWeekends => strings.weekends,
    _ => [
      for (var day = 0; day < 7; day++)
        if (weekdays & (1 << day) != 0) format.format(_weekday(day)),
    ].join(', '),
  };
}

Color _warmSurface(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF3F3025)
        : const Color(0xFFFFF1DC);

BorderSide _warmBorder(BuildContext context) => BorderSide(
  color:
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF805333)
          : const Color(0xFFE4B878),
);

BorderSide _border(BuildContext context) => BorderSide(
  color:
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF44454A)
          : const Color(0xFFDEDEE3),
);

class HabitReminderTile extends StatelessWidget {
  const HabitReminderTile({
    required this.reminders,
    required this.onTap,
    super.key,
  });

  final List<HabitReminder> reminders;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final strings = l10n(context);
    final summary = switch (reminders.length) {
      0 => strings.reminderOff,
      1 =>
        _daysLabel(context, reminders.single.weekdays) +
            ' · ' +
            habitReminderTime(reminders.single.minuteOfDay).format(context),
      _ => strings.reminderCount(reminders.length),
    };
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: _warmSurface(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: _warmBorder(context),
      ),
      clipBehavior: Clip.antiAlias,
      child: _ReminderRow(
        icon: Icons.notifications_none_rounded,
        highlighted: true,
        title: strings.reminders,
        subtitle: summary,
        onTap: onTap,
      ),
    );
  }
}

class HabitRemindersScreen extends StatefulWidget {
  const HabitRemindersScreen({
    required this.habitName,
    required this.reminders,
    required this.color,
    super.key,
  });

  final String habitName;
  final List<HabitReminder> reminders;
  final Color color;

  @override
  State<HabitRemindersScreen> createState() => _HabitRemindersScreenState();
}

class _HabitRemindersScreenState extends State<HabitRemindersScreen> {
  late final _reminders = [...widget.reminders];
  late Future<HabitNotificationPermissions> _permissions;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _permissions = HabitNotifications.permissions();
    _lifecycle = AppLifecycleListener(
      onResume:
          () => setState(() => _permissions = HabitNotifications.permissions()),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _done() =>
      Navigator.of(context).pop(List<HabitReminder>.unmodifiable(_reminders));

  Future<void> _edit([int? index]) async {
    final result = await Navigator.of(
      context,
    ).push<({HabitReminder? reminder})>(
      MaterialPageRoute(
        builder:
            (_) => _ReminderEditor(
              habitName: widget.habitName,
              initial: index == null ? null : _reminders[index],
            ),
      ),
    );
    if (!mounted || result == null) return;
    final reminder = result.reminder;
    setState(() {
      if (index != null) _reminders.removeAt(index);
      if (reminder != null && !_reminders.contains(reminder)) {
        _reminders.insert(index ?? _reminders.length, reminder);
      }
    });
  }

  Future<void> _preview() => showDialog<void>(
    context: context,
    barrierColor: const Color(0x77000000),
    builder: (context) {
      final strings = l10n(context);
      final theme = Theme.of(context);
      final muted = theme.colorScheme.onSurfaceVariant;
      return Dialog(
        constraints: const BoxConstraints(maxWidth: 346),
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        backgroundColor: theme.colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: _border(context),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const _IconBadge(
                    Icons.notifications_none_rounded,
                    filled: true,
                    size: 30,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(child: Text('Rize')),
                  Text(
                    habitReminderTime(
                      _reminders.first.minuteOfDay,
                    ).format(context),
                    style: TextStyle(color: muted),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                widget.habitName.isEmpty ? strings.newHabit : widget.habitName,
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                strings.reminderNotificationBody,
                style: TextStyle(color: muted),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.pop(context),
                style: TextButton.styleFrom(
                  foregroundColor: theme.colorScheme.onSurface,
                ),
                child: Text(strings.closeReminderPreview),
              ),
            ],
          ),
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final strings = l10n(context);
    final colors = Theme.of(context).colorScheme;
    return UnsavedChangesGuard(
      hasUnsavedChanges: () => !listEquals(_reminders, widget.reminders),
      onSave: _done,
      color: widget.color,
      child: _ReminderPage(
        title: strings.reminders,
        habitName: widget.habitName,
        footerLabel: strings.done,
        onSubmit: _done,
        children: [
          if (_reminders.isNotEmpty)
            FutureBuilder<HabitNotificationPermissions>(
              future: _permissions,
              builder: (context, snapshot) {
                final permissions = snapshot.data;
                if (permissions == null ||
                    (permissions.notifications && permissions.exactAlarms)) {
                  return const SizedBox.shrink();
                }
                return _ReminderPermissionCard(permissions: permissions);
              },
            ),
          if (_reminders.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                strings.noReminders,
                textAlign: TextAlign.center,
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
            )
          else
            Card(
              margin: EdgeInsets.zero,
              elevation: 0,
              color: colors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: _border(context),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final (index, reminder) in _reminders.indexed) ...[
                    if (index > 0)
                      Divider(height: 1, color: _border(context).color),
                    _ReminderRow(
                      icon: Icons.alarm_outlined,
                      title: habitReminderTime(
                        reminder.minuteOfDay,
                      ).format(context),
                      subtitle: _daysLabel(context, reminder.weekdays),
                      onTap: () => _edit(index),
                    ),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _edit,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              backgroundColor: colors.surface,
              foregroundColor: colors.onSurface,
              side: _border(context),
            ),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: Text(strings.addReminder),
          ),
          if (_reminders.isNotEmpty) ...[
            const SizedBox(height: 6),
            TextButton.icon(
              onPressed: _preview,
              style: TextButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                foregroundColor: colors.onSurface,
              ),
              icon: const Icon(Icons.notifications_none_rounded, size: 18),
              label: Text(strings.previewNotification),
            ),
          ],
          const SizedBox(height: 16),
          Text(
            strings.reminderScheduleHint,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _ReminderPermissionCard extends StatelessWidget {
  const _ReminderPermissionCard({required this.permissions});

  final HabitNotificationPermissions permissions;

  @override
  Widget build(BuildContext context) {
    final strings = l10n(context);
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      elevation: 0,
      color: _warmSurface(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: _warmBorder(context),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _IconBadge(
                  permissions.notifications
                      ? Icons.schedule_rounded
                      : Icons.notifications_off_outlined,
                  filled: true,
                  size: 36,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        strings.reminderPermissionTitle,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        permissions.notifications
                            ? strings.exactAlarmPermissionDenied
                            : strings.reminderPermissionDenied,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed:
                  permissions.notifications
                      ? HabitNotifications.openExactAlarmSettings
                      : HabitNotifications.openNotificationSettings,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                backgroundColor: theme.colorScheme.surface,
                foregroundColor: theme.colorScheme.onSurface,
                side: _warmBorder(context),
              ),
              icon: const Icon(Icons.settings_outlined, size: 18),
              label: Text(strings.settings),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReminderEditor extends StatefulWidget {
  const _ReminderEditor({required this.habitName, required this.initial});

  final String habitName;
  final HabitReminder? initial;

  @override
  State<_ReminderEditor> createState() => _ReminderEditorState();
}

class _ReminderEditorState extends State<_ReminderEditor> {
  late var _time = habitReminderTime(widget.initial?.minuteOfDay ?? 8 * 60);
  late var _days = widget.initial?.weekdays ?? repeatAllDays;

  Future<void> _pickTime() async {
    final time = await showTimePicker(context: context, initialTime: _time);
    if (mounted && time != null) setState(() => _time = time);
  }

  void _save() {
    final HabitReminder reminder = (
      minuteOfDay: _time.hour * 60 + _time.minute,
      weekdays: _days,
    );
    Navigator.pop(context, (reminder: reminder));
  }

  @override
  Widget build(BuildContext context) {
    final strings = l10n(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final error =
        theme.brightness == Brightness.dark
            ? const Color(0xFFFFAD9F)
            : const Color(0xFFA12820);
    return _ReminderPage(
      title:
          widget.initial == null ? strings.addReminder : strings.editReminder,
      habitName: widget.habitName,
      footerLabel: strings.saveReminder,
      onSubmit: _days == 0 ? null : _save,
      children: [
        Material(
          color: colors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
            side: _border(context),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _pickTime,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              child: Row(
                children: [
                  const _IconBadge(Icons.schedule_rounded),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      strings.reminderTime,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  Flexible(
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 44),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: theme.scaffoldBackgroundColor,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      alignment: AlignmentDirectional.centerEnd,
                      child: Text(
                        _time.format(context),
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          strings.reminderRepeatOn,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        _WeekdayButtons(
          days: _days,
          onToggle: (day) => setState(() => _days ^= 1 << day),
        ),
        if (_days == 0)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(
                strings.reminderNeedsDay,
                style: TextStyle(color: error),
              ),
            ),
          ),
        if (widget.initial != null) ...[
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed:
                  () => Navigator.pop(context, (
                    reminder: null as HabitReminder?,
                  )),
              style: TextButton.styleFrom(foregroundColor: error),
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
              label: Text(strings.removeReminder),
            ),
          ),
        ],
      ],
    );
  }
}

class _WeekdayButtons extends StatelessWidget {
  const _WeekdayButtons({required this.days, required this.onToggle});

  final int days;
  final ValueChanged<int> onToggle;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final locale = Localizations.localeOf(context).toString();
    final shortDay = DateFormat.E(locale);
    final fullDay = DateFormat.EEEE(locale);
    final minimumWidth = MediaQuery.textScalerOf(context).scale(12) * 3.75;
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 4.0;
        final columns =
            constraints.maxWidth >= minimumWidth * 7 + gap * 6
                ? 7
                : ((constraints.maxWidth + gap) / (minimumWidth + gap))
                    .floor()
                    .clamp(1, 4);
        final width = (constraints.maxWidth - (columns - 1) * gap) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (var day = 0; day < 7; day++)
              SizedBox(
                width: width,
                child: Tooltip(
                  message: fullDay.format(_weekday(day)),
                  child: Semantics(
                    selected: days & (1 << day) != 0,
                    child: OutlinedButton(
                      onPressed: () => onToggle(day),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 52),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 2,
                          vertical: 6,
                        ),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        backgroundColor:
                            days & (1 << day) != 0
                                ? _warmSurface(context)
                                : colors.surface,
                        foregroundColor:
                            days & (1 << day) != 0
                                ? colors.onSurface
                                : colors.onSurfaceVariant,
                        side:
                            days & (1 << day) != 0
                                ? _warmBorder(context)
                                : _border(context),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: Text(
                        shortDay.format(_weekday(day)),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight:
                              days & (1 << day) != 0
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ReminderPage extends StatelessWidget {
  const _ReminderPage({
    required this.title,
    required this.habitName,
    required this.footerLabel,
    required this.onSubmit,
    required this.children,
  });

  final String title;
  final String habitName;
  final String footerLabel;
  final VoidCallback? onSubmit;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final headerHeight = MediaQuery.textScalerOf(context).scale(37) + 37;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: colors.surface,
        automaticallyImplyLeading: false,
        centerTitle: false,
        titleSpacing: 16,
        toolbarHeight: headerHeight,
        surfaceTintColor: Colors.transparent,
        shape: Border(bottom: _border(context)),
        title: Row(
          children: [
            IconButton(
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              style: IconButton.styleFrom(
                backgroundColor: theme.scaffoldBackgroundColor,
                minimumSize: const Size.square(44),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
              onPressed: () => Navigator.maybePop(context),
              icon: const BackButtonIcon(),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w700,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (habitName.isNotEmpty)
                    Text(
                      habitName,
                      style: TextStyle(
                        fontSize: 14,
                        color: colors.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: children,
            ),
          ),
        ),
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border(top: _border(context)),
        ),
        child: SafeArea(
          top: false,
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 13),
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: onSubmit,
                  child: Text(footerLabel),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReminderRow extends StatelessWidget {
  const _ReminderRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.highlighted = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      minTileHeight: 66,
      horizontalTitleGap: 12,
      leading: _IconBadge(icon, filled: highlighted),
      title: Text(
        title,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(color: colors.onSurfaceVariant),
      ),
      trailing: Icon(
        Icons.chevron_right_rounded,
        size: 18,
        color: colors.onSurfaceVariant,
      ),
      onTap: onTap,
    );
  }
}

class _IconBadge extends StatelessWidget {
  const _IconBadge(this.icon, {this.filled = false, this.size = 38});

  final IconData icon;
  final bool filled;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: filled ? colors.primary : _warmSurface(context),
        borderRadius: BorderRadius.circular(size == 30 ? 8 : 11),
      ),
      child: Icon(
        icon,
        size: 19,
        color: filled ? AppColors.carbon : colors.onSurface,
      ),
    );
  }
}
