import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/habit_notifications.dart';
import '../data/habit_repository.dart';
import '../l10n/app_language.dart';
import '../l10n/localized.dart';
import 'help_screen.dart';
import 'habit_reminders_screen.dart';

String _themeLabel(BuildContext context, ThemeMode mode) => switch (mode) {
  ThemeMode.dark => l10n(context).darkTheme,
  ThemeMode.light => l10n(context).lightTheme,
  ThemeMode.system => l10n(context).systemTheme,
};

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    required this.themeMode,
    required this.onChanged,
    required this.language,
    required this.onLanguageChanged,
    required this.repository,
    super.key,
  });

  final ThemeMode themeMode;
  final Future<void> Function(ThemeMode) onChanged;
  final AppLanguage language;
  final Future<void> Function(AppLanguage) onLanguageChanged;
  final HabitRepository repository;

  void _openPage(BuildContext context, Widget screen) {
    Navigator.of(
      context,
    ).push<void>(MaterialPageRoute<void>(builder: (context) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final strings = l10n(context);
    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
            children: [
              Semantics(
                header: true,
                child: Text(
                  strings.settings,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 28),
              _SettingsSection(
                title: strings.appSection,
                children: [
                  _SettingsTile(
                    title: strings.theme,
                    icon: Icons.palette_outlined,
                    status: _themeLabel(context, themeMode),
                    onTap:
                        () => _openPage(
                          context,
                          _SettingsOptionsScreen<ThemeMode>(
                            title: (context) => l10n(context).theme,
                            options: ThemeMode.values,
                            selected: themeMode,
                            label: _themeLabel,
                            icon:
                                (mode) => switch (mode) {
                                  ThemeMode.system =>
                                    Icons.desktop_windows_outlined,
                                  ThemeMode.light => Icons.light_mode_outlined,
                                  ThemeMode.dark => Icons.dark_mode_outlined,
                                },
                            save: onChanged,
                            errorMessage:
                                (context) => l10n(context).saveThemeError,
                          ),
                        ),
                  ),
                  _SettingsTile(
                    title: strings.backupRestore,
                    icon: Icons.backup_outlined,
                  ),
                  _SettingsTile(
                    title: strings.language,
                    icon: Icons.translate_rounded,
                    status: language.label(strings),
                    onTap:
                        () => _openPage(
                          context,
                          _SettingsOptionsScreen<AppLanguage>(
                            title: (context) => l10n(context).language,
                            options: AppLanguage.values,
                            selected: language,
                            label:
                                (context, language) =>
                                    language.label(l10n(context)),
                            icon:
                                (language) =>
                                    language == AppLanguage.system
                                        ? Icons.phone_android_outlined
                                        : null,
                            save: onLanguageChanged,
                            errorMessage:
                                (context) => l10n(context).saveLanguageError,
                          ),
                        ),
                  ),
                  _SettingsTile(
                    title: strings.habitReminders,
                    icon: Icons.notifications_outlined,
                    status: strings.dailyReminder,
                    onTap:
                        () => _openPage(
                          context,
                          DailyHabitReminderScreen(repository: repository),
                        ),
                  ),
                  _SettingsTile(
                    title: strings.help,
                    icon: Icons.help_outline,
                    onTap: () => _openPage(context, const HelpScreen()),
                  ),
                  _SettingsTile(
                    title: strings.rateApp,
                    icon: Icons.star_outline,
                  ),
                ],
              ),
              const SizedBox(height: 24),
              _SettingsSection(
                title: strings.about,
                children: [
                  _SettingsTile(
                    title: strings.visitWebsite,
                    icon: Icons.language_outlined,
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

class DailyHabitReminderScreen extends StatefulWidget {
  const DailyHabitReminderScreen({required this.repository, super.key});

  final HabitRepository repository;

  @override
  State<DailyHabitReminderScreen> createState() =>
      _DailyHabitReminderScreenState();
}

class _DailyHabitReminderScreenState extends State<DailyHabitReminderScreen> {
  bool _enabled = false;
  TimeOfDay _time = const TimeOfDay(hour: 18, minute: 0);
  int _weekdays = 0x1f;
  final _titleController = TextEditingController();
  final _messageController = TextEditingController();
  bool _loading = true;
  bool _saving = false;

  @override
  void dispose() {
    _titleController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final value = await widget.repository.loadDailyReminder();
      if (value != null && value.startsWith('{')) {
        final settings = jsonDecode(value) as Map<String, dynamic>;
        final minute = settings['minute'] as int?;
        if (minute != null && minute >= 0 && minute < 1440) {
          _enabled = settings['enabled'] as bool? ?? false;
          _time = TimeOfDay(hour: minute ~/ 60, minute: minute % 60);
          _weekdays = settings['weekdays'] as int? ?? 0x1f;
          _titleController.text = settings['title'] as String? ?? '';
          _messageController.text = settings['message'] as String? ?? '';
        }
      } else if (value != null) {
        final parts = value.split(':');
        final minute = parts.length == 2 ? int.tryParse(parts[1]) : null;
        if (minute != null && minute >= 0 && minute < 1440) {
          _enabled = parts[0] == 'true';
          _time = TimeOfDay(hour: minute ~/ 60, minute: minute % 60);
        }
      }
    } catch (_) {
      // Keep the default reminder settings if storage is unavailable.
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    if (_saving) return;
    final strings = l10n(context);
    if (_enabled && _weekdays == 0) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(strings.reminderNeedsDay)));
      return;
    }
    setState(() => _saving = true);
    final minute = _time.hour * 60 + _time.minute;
    try {
      await widget.repository.saveDailyReminder(
        jsonEncode({
          'enabled': _enabled,
          'minute': minute,
          'weekdays': _weekdays,
          'title': _titleController.text.trim(),
          'message': _messageController.text.trim(),
        }),
      );
      await HabitNotifications.setDailyReminder(
        enabled: _enabled,
        minuteOfDay: minute,
        weekdays: _weekdays,
        title:
            _titleController.text.trim().isEmpty
                ? strings.dailyReminder
                : _titleController.text.trim(),
        body:
            _messageController.text.trim().isEmpty
                ? strings.dailyReminderMessage
                : _messageController.text.trim(),
      );
      if (_enabled && mounted) {
        await requestHabitReminderPermissions(context);
      }
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(strings.dailyReminderSaveError)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _repeatSummary(BuildContext context) {
    final locale = Localizations.localeOf(context).toLanguageTag();
    final weekdays = [
      for (var day = 1; day <= 7; day++)
        if (_weekdays & (1 << (day - 1)) != 0)
          DateFormat.E(locale).format(DateTime(2024, 1, day)),
    ];
    if (_weekdays == 0x7f) return l10n(context).daily;
    if (_weekdays == 0x1f) return l10n(context).weekdays;
    if (_weekdays == 0x60) return l10n(context).weekends;
    return weekdays.isEmpty ? l10n(context).reminderOff : weekdays.join(', ');
  }

  Future<void> _chooseRepeat() async {
    final weekdays = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => ReminderRepeatScreen(selectedDays: _weekdays),
      ),
    );
    if (weekdays != null && mounted) setState(() => _weekdays = weekdays);
  }

  @override
  Widget build(BuildContext context) {
    final strings = l10n(context);
    return Scaffold(
      appBar: AppBar(title: Text(strings.dailyReminder)),
      body:
          _loading
              ? const Center(child: CircularProgressIndicator())
              : Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                strings.dailyReminderInstruction,
                                style: Theme.of(
                                  context,
                                ).textTheme.bodyLarge?.copyWith(
                                  color:
                                      Theme.of(
                                        context,
                                      ).colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            Switch(
                              value: _enabled,
                              activeTrackColor:
                                  Theme.of(context).colorScheme.primary,
                              activeThumbColor:
                                  Theme.of(context).colorScheme.onPrimary,
                              inactiveTrackColor:
                                  Theme.of(context).colorScheme.outlineVariant,
                              inactiveThumbColor:
                                  Theme.of(context).colorScheme.surface,
                              onChanged:
                                  _saving
                                      ? null
                                      : (value) =>
                                          setState(() => _enabled = value),
                            ),
                          ],
                        ),
                        Opacity(
                          opacity: _enabled ? 1 : 0.5,
                          child: IgnorePointer(
                            ignoring: !_enabled,
                            child: SizedBox(
                              height: 220,
                              child: Builder(
                                builder: (context) {
                                  final cupertinoTheme = CupertinoTheme.of(
                                    context,
                                  );
                                  return CupertinoTheme(
                                    data: cupertinoTheme.copyWith(
                                      textTheme: cupertinoTheme.textTheme
                                          .copyWith(
                                            dateTimePickerTextStyle:
                                                cupertinoTheme
                                                    .textTheme
                                                    .dateTimePickerTextStyle
                                                    .copyWith(
                                                      fontSize: 30,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                          ),
                                    ),
                                    child: CupertinoDatePicker(
                                      mode: CupertinoDatePickerMode.time,
                                      itemExtent: 46,
                                      use24hFormat:
                                          MediaQuery.alwaysUse24HourFormatOf(
                                            context,
                                          ),
                                      initialDateTime: DateTime(
                                        2024,
                                        1,
                                        1,
                                        _time.hour,
                                        _time.minute,
                                      ),
                                      onDateTimeChanged:
                                          (value) => setState(
                                            () =>
                                                _time = TimeOfDay.fromDateTime(
                                                  value,
                                                ),
                                          ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                        ),
                        Card(
                          child: ListTile(
                            title: Text(strings.reminderRepeatOn),
                            subtitle: Text(_repeatSummary(context)),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: _enabled ? _chooseRepeat : null,
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          strings.customNotification,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          enabled: _enabled,
                          controller: _titleController,
                          maxLength: 60,
                          decoration: _customReminderInput(
                            context,
                            placeholder: strings.customTitle,
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          enabled: _enabled,
                          controller: _messageController,
                          maxLength: 140,
                          minLines: 1,
                          maxLines: 2,
                          decoration: _customReminderInput(
                            context,
                            placeholder: strings.customMessage,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _saving ? null : _save,
                          child: Text(
                            _saving ? strings.saving : strings.saveReminder,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
    );
  }
}

InputDecoration _customReminderInput(
  BuildContext context, {
  required String placeholder,
}) {
  final colors = Theme.of(context).colorScheme;
  final shape = OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: BorderSide(color: colors.outlineVariant),
  );
  return InputDecoration(
    hintText: placeholder,
    filled: true,
    fillColor: colors.surfaceContainerHighest,
    counterText: '',
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    border: shape,
    enabledBorder: shape,
    disabledBorder: shape,
    focusedBorder: shape.copyWith(
      borderSide: BorderSide(color: colors.primary, width: 1.5),
    ),
  );
}

class _SettingsOptionsScreen<T> extends StatefulWidget {
  const _SettingsOptionsScreen({
    required this.title,
    required this.options,
    required this.selected,
    required this.label,
    required this.icon,
    required this.save,
    required this.errorMessage,
  });

  final String Function(BuildContext) title;
  final List<T> options;
  final T selected;
  final String Function(BuildContext, T) label;
  final IconData? Function(T) icon;
  final Future<void> Function(T) save;
  final String Function(BuildContext) errorMessage;

  @override
  State<_SettingsOptionsScreen<T>> createState() =>
      _SettingsOptionsScreenState<T>();
}

class _SettingsOptionsScreenState<T> extends State<_SettingsOptionsScreen<T>> {
  late T _selected = widget.selected;
  bool _isSaving = false;

  Future<void> _select(T option) async {
    if (_isSaving || option == _selected) return;
    setState(() => _isSaving = true);
    try {
      await widget.save(option);
      if (mounted) _selected = option;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(widget.errorMessage(context))));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return PopScope(
      canPop: !_isSaving,
      child: Scaffold(
        appBar: AppBar(
          centerTitle: true,
          backgroundColor: theme.scaffoldBackgroundColor,
          title: Text(
            widget.title(context),
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                children: [
                  _SettingsCard(
                    children: [
                      for (final option in widget.options)
                        _optionTile(option, colors),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _optionTile(T option, ColorScheme colors) {
    final icon = widget.icon(option);
    final selected = option == _selected;
    return ListTile(
      minTileHeight: 52,
      selected: selected,
      selectedColor: colors.onSurface,
      enabled: !_isSaving,
      onTap: () => _select(option),
      leading: icon == null ? null : Icon(icon, color: colors.onSurfaceVariant),
      title: Text(
        widget.label(context, option),
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      trailing:
          selected
              ? CircleAvatar(
                radius: 11,
                backgroundColor: colors.primary,
                foregroundColor: colors.onPrimary,
                child: const Icon(Icons.check_rounded, size: 15),
              )
              : null,
    );
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 4),
          child: Semantics(
            header: true,
            child: Text(
              title.toUpperCase(),
              semanticsLabel: title,
              style: theme.textTheme.titleMedium?.copyWith(
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w700,
                letterSpacing: 1,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        _SettingsCard(dividerIndent: 62, children: children),
      ],
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.children, this.dividerIndent = 0});

  final List<Widget> children;
  final double dividerIndent;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final outline = colors.onSurface.withValues(alpha: 0.12);
    return Card(
      color: colors.surface,
      margin: EdgeInsets.zero,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (final (index, child) in children.indexed) ...[
            if (index > 0)
              Divider(height: 1, indent: dividerIndent, color: outline),
            child,
          ],
        ],
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.title,
    required this.icon,
    this.status,
    this.onTap,
  });

  final String title;
  final IconData icon;
  final String? status;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final tint = colors.primary;
    final statusText =
        status ?? (onTap == null ? l10n(context).comingSoon : null);
    final statusLabel =
        statusText == null
            ? null
            : Text(
              statusText,
              style: theme.textTheme.labelMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            );

    return LayoutBuilder(
      builder: (context, constraints) {
        final showStatusOnRight =
            statusLabel != null &&
            constraints.maxWidth >= MediaQuery.textScalerOf(context).scale(320);
        return ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14),
          horizontalTitleGap: 12,
          minLeadingWidth: 36,
          minTileHeight: 58,
          onTap: onTap,
          leading: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: tint.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: tint, size: 20),
          ),
          title: Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          subtitle: showStatusOnRight ? null : statusLabel,
          trailing:
              showStatusOnRight || onTap != null
                  ? Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      if (showStatusOnRight) statusLabel,
                      if (onTap != null)
                        Icon(
                          Icons.chevron_right_rounded,
                          color: colors.onSurfaceVariant,
                          size: 18,
                        ),
                    ],
                  )
                  : null,
        );
      },
    );
  }
}
