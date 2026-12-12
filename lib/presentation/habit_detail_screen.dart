import 'package:flutter/cupertino.dart'
    show CupertinoDatePicker, CupertinoDatePickerMode;
import 'package:flutter/material.dart';

import '../l10n/localized.dart';

import '../data/habit_repository.dart';
import '../domain/habit.dart';
import 'habit_category_picker.dart';
import 'habit_heatmap.dart';
import 'habit_icons.dart';
import 'habit_note_editor.dart';
import 'habit_reminders_screen.dart' show habitReminderTime;
import 'habit_trend.dart';
import 'repeat_picker_screen.dart' show specificDaysLabel;

typedef HabitEditResult = ({Habit? updated, bool removed});

class HabitDetailScreen extends StatefulWidget {
  const HabitDetailScreen({
    required this.habit,
    required this.repository,
    required this.onEdit,
    required this.onTrackDay,
    this.onEditTrackingDay,
    this.onSetSlipDay,
    this.onSetStartDate,
    super.key,
  });

  final Habit habit;
  final HabitRepository repository;
  final Future<HabitEditResult?> Function() onEdit;
  final Future<Habit?> Function(DateTime day) onTrackDay;
  final Future<Habit?> Function(DateTime day)? onEditTrackingDay;
  final Future<Habit?> Function(DateTime day, bool isSlip)? onSetSlipDay;
  final Future<Habit?> Function(DateTime day)? onSetStartDate;

  @override
  State<HabitDetailScreen> createState() => _HabitDetailScreenState();
}

class _HabitDetailScreenState extends State<HabitDetailScreen> {
  late Habit _habit;
  late DateTime _selectedDay;
  late DateTime _visibleMonth;
  Map<String, String> _notes = {};
  Map<String, String> _noteImages = {};
  bool _loadingNotes = true;
  bool _noteError = false;

  @override
  void initState() {
    super.initState();
    _habit = widget.habit;
    final now = DateTime.now();
    _selectedDay = DateTime(now.year, now.month, now.day);
    _visibleMonth = DateTime(now.year, now.month);
    _loadNotes();
  }

  Future<void> _loadNotes() async {
    try {
      final notes = await widget.repository.loadNotes(_habit.id);
      final images = await widget.repository.loadNoteImages(_habit.id);
      if (!mounted) return;
      setState(() {
        _notes = notes;
        _noteImages = images;
        _loadingNotes = false;
        _noteError = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingNotes = false;
        _noteError = true;
      });
    }
  }

  Future<void> _editHabit() async {
    final result = await widget.onEdit();
    if (!mounted || result == null) return;
    if (result.removed) {
      Navigator.of(context).pop();
    } else if (result.updated case final updated?) {
      setState(() => _habit = updated);
    }
  }

  Future<void> _addNote() =>
      _editNoteForDay(DateTime.now(), allowDateChange: true);

  Future<Habit?> _setSlipForDay(DateTime day, bool isSlip) async {
    final updated = await widget.onSetSlipDay?.call(day, isSlip);
    if (updated != null && mounted) setState(() => _habit = updated);
    return updated;
  }

  Future<void> _editNoteForDay(
    DateTime day, {
    bool allowDateChange = false,
  }) async {
    final key = dayKey(day);
    if (!_notes.containsKey(key) && !canCreateHabitNoteOn(day)) return;
    final savedNote = await showHabitNoteEditor(
      context,
      day: day,
      habit: _habit,
      notes: _notes,
      imagePaths: _noteImages,
      repository: widget.repository,
      allowDateChange: allowDateChange,
      onSetSlip: widget.onSetSlipDay == null ? null : _setSlipForDay,
    );
    if (savedNote == null || !mounted) return;

    _applyNoteChange(
      dayKey(savedNote.day),
      savedNote.content,
      savedNote.imagePath,
    );
  }

  void _applyNoteChange(String key, String content, String? imagePath) {
    setState(() {
      if (content.isEmpty) {
        _notes.remove(key);
      } else {
        _notes[key] = content;
      }
      if (imagePath == null) {
        _noteImages.remove(key);
      } else {
        _noteImages[key] = imagePath;
      }
      _noteError = false;
    });
  }

  Future<void> _openAllNotes() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder:
            (_) => HabitNotesScreen(
              habit: _habit,
              repository: widget.repository,
              initialNotes: _notes,
              onSetSlipDay: widget.onSetSlipDay == null ? null : _setSlipForDay,
              onNotesChanged: (notes) {
                if (!mounted) return;
                setState(() {
                  _notes = notes;
                  _noteError = false;
                });
              },
            ),
      ),
    );
  }

  List<MapEntry<String, String>> _sortedNotes() {
    final entries = _notes.entries.toList();
    entries.sort((a, b) => b.key.compareTo(a.key));
    return entries;
  }

  void _changeMonth(int offset) {
    setState(() {
      _visibleMonth = DateTime(
        _visibleMonth.year,
        _visibleMonth.month + offset,
      );
    });
  }

  Future<void> _chooseMonth() async {
    var chosenMonth = _visibleMonth;
    final month = await showModalBottomSheet<DateTime>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder:
          (context) => SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n(context).chooseDate,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 180,
                    child: CupertinoDatePicker(
                      mode: CupertinoDatePickerMode.monthYear,
                      initialDateTime: _visibleMonth,
                      onDateTimeChanged: (date) => chosenMonth = date,
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => Navigator.pop(context, chosenMonth),
                    child: Text(l10n(context).go),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(l10n(context).cancel),
                  ),
                ],
              ),
            ),
          ),
    );
    if (!mounted || month == null) return;
    setState(() => _visibleMonth = month);
  }

  void _selectDay(DateTime day) {
    setState(() {
      _selectedDay = DateTime(day.year, day.month, day.day);
      _visibleMonth = DateTime(day.year, day.month);
    });
  }

  Future<void> _handleCalendarDayTap(DateTime day) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final startDate = DateUtils.dateOnly(_habit.startDate ?? today);
    final selectedDay = DateUtils.dateOnly(day);
    _selectDay(day);

    if (_habit.type == HabitType.quit &&
        selectedDay.isBefore(startDate) &&
        !selectedDay.isAfter(today)) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => _EarlierStartDateDialog(date: selectedDay),
      );
      if (confirmed != true || !mounted || widget.onSetStartDate == null) {
        return;
      }

      final updated = await widget.onSetStartDate!(selectedDay);
      if (updated != null && mounted) setState(() => _habit = updated);
      return;
    }

    await _trackCalendarDay(day, widget.onTrackDay);
  }

  Future<void> _handleCalendarDayLongPress(DateTime day) async {
    _selectDay(day);
    if (_habit.trackingMode == TrackingMode.yesNo) {
      await _editNoteForDay(day);
    } else if (widget.onEditTrackingDay case final editTrackingDay?) {
      await _trackCalendarDay(day, editTrackingDay);
    }
  }

  Future<void> _trackCalendarDay(
    DateTime day,
    Future<Habit?> Function(DateTime day) track,
  ) async {
    final updated = await track(day);
    if (!mounted) return;
    if (updated != null) setState(() => _habit = updated);
    if (updated != null || _habit.type == HabitType.quit) await _loadNotes();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = Color(_habit.colorValue);
    final textTheme = Theme.of(context).textTheme;
    final sectionHeading = textTheme.titleLarge?.copyWith(
      fontWeight: FontWeight.w700,
    );
    final recentNotes = _sortedNotes().take(3).toList();
    final reminders = _habit.reminders;
    final showEmptyNotes = !_loadingNotes && !_noteError && recentNotes.isEmpty;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final heatmapStart = _heatmapStart(today);
    final streak = _habit.calendarDayStreak(today);
    final (goalTitle, goalLabel, goalReached) = _repeatProgress(
      context,
      _habit,
      today,
    );
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Text(l10n(context).habitDetail),
        actions: [
          IconButton(
            tooltip: l10n(context).editHabit,
            onPressed: _editHabit,
            icon: const Icon(Icons.edit_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 28),
          children: [
            Row(
              children: [
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(19),
                  ),
                  child: Icon(habitIcon(_habit.icon), color: color, size: 30),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _habit.name,
                        style: textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (_habit.description.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          _habit.description,
                          style: textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            if (reminders.isNotEmpty || _habit.categories.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  if (reminders.isNotEmpty)
                    Chip(
                      avatar: Icon(
                        Icons.alarm_outlined,
                        size: 18,
                        semanticLabel:
                            reminders.length == 1
                                ? l10n(context).reminders
                                : null,
                      ),
                      label: Text(
                        reminders.length == 1
                            ? habitReminderTime(
                              reminders.single.minuteOfDay,
                            ).format(context)
                            : l10n(context).reminderCount(reminders.length),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  for (final category in _habit.categories)
                    Chip(
                      avatar: HabitCategoryIcon(category: category),
                      label: Text(
                        categoryLabel(context, category),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            HabitProgressIndicators(
              streakLabel: l10n(context).dayCount(streak),
              goalTitle: goalTitle,
              goalLabel: goalLabel,
              goalReached: goalReached,
              color: color,
            ),
            const SizedBox(height: 12),
            Semantics(
              header: true,
              child: Text(l10n(context).history, style: sectionHeading),
            ),
            const SizedBox(height: 8),
            _HeatmapCard(
              habit: _habit,
              noteDays: _notes.keys.toSet(),
              startDate: heatmapStart,
              endDate: today,
              onSelectDay: _selectDay,
            ),
            const SizedBox(height: 12),
            _CalendarCard(
              habit: _habit,
              noteDays: _notes.keys.toSet(),
              visibleMonth: _visibleMonth,
              selectedDay: _selectedDay,
              onChooseMonth: _chooseMonth,
              onMonthChanged: (month) {
                setState(() => _visibleMonth = month);
              },
              onPreviousMonth: () => _changeMonth(-1),
              onNextMonth: () => _changeMonth(1),
              onSelectDay: _selectDay,
              onTrackDay: _handleCalendarDayTap,
              onEditDay:
                  _habit.trackingMode == TrackingMode.yesNo ||
                          widget.onEditTrackingDay != null
                      ? _handleCalendarDayLongPress
                      : null,
            ),
            const SizedBox(height: 12),
            HabitTrend(habit: _habit, today: today),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(l10n(context).notes, style: sectionHeading),
                  ),
                ),
                if (!showEmptyNotes) ...[
                  Text(
                    decimal(context, _notes.length),
                    key: const Key('notes-count'),
                    style: textTheme.titleMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 10),
                  TextButton.icon(
                    onPressed: _openAllNotes,
                    icon: const Icon(Icons.chevron_right_rounded),
                    label: Text(l10n(context).allNotes),
                    iconAlignment: IconAlignment.end,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(17),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: colors.onSurfaceVariant.withValues(alpha: 0.16),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: [
                  if (showEmptyNotes)
                    _EmptyNotes(onAdd: _addNote)
                  else if (_loadingNotes)
                    const Center(child: CircularProgressIndicator())
                  else
                    for (final entry in recentNotes)
                      _NotePreviewCard(
                        entry: entry,
                        hasImage: _noteImages.containsKey(entry.key),
                        onTap: () => _editNoteForDay(_dateFromKey(entry.key)),
                      ),
                ],
              ),
            ),
            if (_noteError) ...[
              const SizedBox(height: 12),
              Text(
                l10n(context).noteSaveLoadError,
                style: TextStyle(color: colors.primary),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _EmptyNotes extends StatelessWidget {
  const _EmptyNotes({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final accentBackground = colors.primary.withValues(alpha: 0.14);

    return Row(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: accentBackground,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(Icons.edit_note_rounded, color: colors.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n(context).noNotesYet,
                style: textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                l10n(context).notePrompt,
                style: textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          tooltip: l10n(context).addNote,
          onPressed: onAdd,
          style: IconButton.styleFrom(
            backgroundColor: accentBackground,
            foregroundColor: colors.primary,
          ),
          icon: const Icon(Icons.add_rounded),
        ),
      ],
    );
  }
}

class HabitNotesScreen extends StatefulWidget {
  const HabitNotesScreen({
    required this.habit,
    required this.repository,
    required this.initialNotes,
    required this.onSetSlipDay,
    required this.onNotesChanged,
    super.key,
  });

  final Habit habit;
  final HabitRepository repository;
  final Map<String, String> initialNotes;
  final Future<Habit?> Function(DateTime day, bool isSlip)? onSetSlipDay;
  final ValueChanged<Map<String, String>> onNotesChanged;

  @override
  State<HabitNotesScreen> createState() => _HabitNotesScreenState();
}

class _HabitNotesScreenState extends State<HabitNotesScreen> {
  late Map<String, String> _notes;
  Map<String, String> _noteImages = {};
  late Habit _habit;
  bool _loading = true;
  bool _loadError = false;

  @override
  void initState() {
    super.initState();
    _notes = Map.of(widget.initialNotes);
    _habit = widget.habit;
    _loadNotes();
  }

  Future<void> _loadNotes() async {
    try {
      final notes = await widget.repository.loadNotes(widget.habit.id);
      final images = await widget.repository.loadNoteImages(widget.habit.id);
      if (!mounted) return;
      setState(() {
        _notes = notes;
        _noteImages = images;
        _loading = false;
        _loadError = false;
      });
      widget.onNotesChanged(Map.of(notes));
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = true;
      });
    }
  }

  List<MapEntry<String, String>> get _sortedNotes {
    final entries = _notes.entries.toList();
    entries.sort((a, b) => b.key.compareTo(a.key));
    return entries;
  }

  Future<void> _editNote(DateTime day, {bool allowDateChange = false}) async {
    final savedNote = await showHabitNoteEditor(
      context,
      day: day,
      habit: _habit,
      notes: _notes,
      imagePaths: _noteImages,
      repository: widget.repository,
      allowDateChange: allowDateChange,
      onSetSlip: widget.onSetSlipDay == null ? null : _setSlipForDay,
    );
    if (savedNote == null || !mounted) return;

    final key = dayKey(savedNote.day);
    final content = savedNote.content;
    final updated = Map<String, String>.of(_notes);
    if (content.isEmpty) {
      updated.remove(key);
    } else {
      updated[key] = content;
    }
    if (savedNote.imagePath == null) {
      _noteImages.remove(key);
    } else {
      _noteImages[key] = savedNote.imagePath!;
    }
    setState(() => _notes = updated);
    widget.onNotesChanged(Map.of(updated));
  }

  Future<void> _addNote() => _editNote(DateTime.now(), allowDateChange: true);

  Future<Habit?> _setSlipForDay(DateTime day, bool isSlip) async {
    final updated = await widget.onSetSlipDay?.call(day, isSlip);
    if (updated != null && mounted) setState(() => _habit = updated);
    return updated;
  }

  String _dateLabel(String key) {
    final parts = key.split('-').map(int.parse).toList();
    return MaterialLocalizations.of(
      context,
    ).formatMediumDate(DateTime(parts[0], parts[1], parts[2]));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n(context).notes),
          Text(
            _habit.name,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          tooltip: l10n(context).addNoteForDate,
          onPressed: _addNote,
          icon: const Icon(Icons.add_rounded),
        ),
      ],
    ),
    body: SafeArea(
      child:
          _loading && _notes.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                children: [
                  if (_loadError)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        l10n(context).notesLoadError,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                  if (_notes.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 36),
                      child: Center(
                        child: Text(
                          l10n(context).noNotesYetHelp,
                          style: Theme.of(
                            context,
                          ).textTheme.bodyLarge?.copyWith(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    )
                  else
                    for (final entry in _sortedNotes)
                      _FullNoteCard(
                        entry: entry,
                        hasImage: _noteImages.containsKey(entry.key),
                        dateLabel: _dateLabel(entry.key),
                        onEdit: () => _editNote(_dateFromKey(entry.key)),
                      ),
                ],
              ),
    ),
  );
}

class _FullNoteCard extends StatelessWidget {
  const _FullNoteCard({
    required this.entry,
    required this.hasImage,
    required this.dateLabel,
    required this.onEdit,
  });

  final MapEntry<String, String> entry;
  final bool hasImage;
  final String dateLabel;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: onEdit,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(16, 12, 10, 14),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: Theme.of(
              context,
            ).colorScheme.onSurfaceVariant.withValues(alpha: 0.16),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.circle,
                  size: 8,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    dateLabel,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (hasImage)
                  Tooltip(
                    message: l10n(context).noteImageAttached,
                    child: Icon(
                      Icons.image_outlined,
                      size: 18,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            Text(
              entry.value,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ],
        ),
      ),
    ),
  );
}

class _NotePreviewCard extends StatelessWidget {
  const _NotePreviewCard({
    required this.entry,
    required this.hasImage,
    required this.onTap,
  });

  final MapEntry<String, String> entry;
  final bool hasImage;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final parts = entry.key.split('-').map(int.parse).toList();
    final date = DateTime(parts[0], parts[1], parts[2]);
    final label = MaterialLocalizations.of(context).formatMediumDate(date);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Theme.of(context).scaffoldBackgroundColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: Theme.of(
                context,
              ).colorScheme.onSurfaceVariant.withValues(alpha: 0.14),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (hasImage)
                    Tooltip(
                      message: l10n(context).noteImageAttached,
                      child: Icon(
                        Icons.image_outlined,
                        size: 18,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                entry.value,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EarlierStartDateDialog extends StatelessWidget {
  const _EarlierStartDateDialog({required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final formattedDate = MaterialLocalizations.of(
      context,
    ).formatMediumDate(date);
    return AlertDialog(
      title: Text(l10n(context).startEarlier),
      content: Text(l10n(context).startEarlierNotice(formattedDate)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n(context).cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(l10n(context).startFrom(formattedDate)),
        ),
      ],
    );
  }
}

DateTime _dateFromKey(String key) {
  final parts = key.split('-').map(int.parse).toList();
  return DateTime(parts[0], parts[1], parts[2]);
}

class _HeatmapCard extends StatelessWidget {
  const _HeatmapCard({
    required this.habit,
    required this.noteDays,
    required this.startDate,
    required this.endDate,
    required this.onSelectDay,
  });

  final Habit habit;
  final Set<String> noteDays;
  final DateTime startDate;
  final DateTime endDate;
  final ValueChanged<DateTime> onSelectDay;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(
        color: Theme.of(
          context,
        ).colorScheme.onSurfaceVariant.withValues(alpha: 0.16),
      ),
    ),
    child: HabitHeatmap(
      habit: habit,
      startDate: startDate,
      endDate: endDate,
      noteDays: noteDays,
      onSelectDay: onSelectDay,
      scrollable: true,
    ),
  );
}

class _CalendarCard extends StatefulWidget {
  const _CalendarCard({
    required this.habit,
    required this.noteDays,
    required this.visibleMonth,
    required this.selectedDay,
    required this.onChooseMonth,
    required this.onMonthChanged,
    required this.onPreviousMonth,
    required this.onNextMonth,
    required this.onSelectDay,
    required this.onTrackDay,
    required this.onEditDay,
  });

  final Habit habit;
  final Set<String> noteDays;
  final DateTime visibleMonth;
  final DateTime selectedDay;
  final VoidCallback onChooseMonth;
  final ValueChanged<DateTime> onMonthChanged;
  final VoidCallback onPreviousMonth;
  final VoidCallback onNextMonth;
  final ValueChanged<DateTime> onSelectDay;
  final ValueChanged<DateTime> onTrackDay;
  final ValueChanged<DateTime>? onEditDay;

  @override
  State<_CalendarCard> createState() => _CalendarCardState();
}

class _CalendarCardState extends State<_CalendarCard> {
  late final PageController _pageController;

  int _pageForMonth(DateTime month) => month.year * 12 + month.month - 1;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(
      initialPage: _pageForMonth(widget.visibleMonth),
    );
  }

  @override
  void didUpdateWidget(covariant _CalendarCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_pageForMonth(oldWidget.visibleMonth) !=
        _pageForMonth(widget.visibleMonth)) {
      final page = _pageForMonth(widget.visibleMonth);
      if (_pageController.hasClients && _pageController.page?.round() != page) {
        _pageController.jumpToPage(page);
      }
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final localToday = DateUtils.dateOnly(DateTime.now());
    final weekdays = [
      for (var day = 1; day <= 7; day++) shortWeekday(context, day),
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: colors.onSurfaceVariant.withValues(alpha: 0.16),
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: l10n(context).previousMonth,
                onPressed: widget.onPreviousMonth,
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Expanded(
                child: Center(
                  child: OutlinedButton.icon(
                    onPressed: widget.onChooseMonth,
                    iconAlignment: IconAlignment.end,
                    icon: const Icon(Icons.expand_more_rounded),
                    label: Text(
                      MaterialLocalizations.of(
                        context,
                      ).formatMonthYear(widget.visibleMonth),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: l10n(context).nextMonth,
                onPressed: widget.onNextMonth,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
          if (widget.habit.type == HabitType.quit && widget.habit.hasQuitLimit)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                l10n(context).allowanceBar,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          Row(
            children: [
              for (final label in weekdays)
                Expanded(
                  child: Center(
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              final cellWidth = (constraints.maxWidth - 3 * 6) / 7;
              final cellHeight = cellWidth.clamp(
                _CalendarDayCell.minHeight(MediaQuery.textScalerOf(context)),
                double.infinity,
              );
              return SizedBox(
                height: cellHeight * 6 + 5 * 5,
                child: PageView.builder(
                  controller: _pageController,
                  onPageChanged: (page) {
                    if (page != _pageForMonth(widget.visibleMonth)) {
                      widget.onMonthChanged(
                        DateTime(page ~/ 12, page % 12 + 1),
                      );
                    }
                  },
                  itemBuilder:
                      (context, page) => _buildMonthGrid(
                        DateTime(page ~/ 12, page % 12 + 1),
                        cellHeight,
                        localToday,
                      ),
                ),
              );
            },
          ),
          const SizedBox(height: 10),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => widget.onSelectDay(localToday),
              icon: const Icon(Icons.today_rounded, size: 18),
              label: Text(l10n(context).today),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMonthGrid(DateTime month, double cellHeight, DateTime today) {
    final firstDay = DateTime(month.year, month.month);
    final gridStart = shiftHabitDay(firstDay, 1 - firstDay.weekday);
    final repeatMarks = widget.habit.repeatMarks(
      gridStart,
      shiftHabitDay(gridStart, 41),
      today: today,
    );
    return GridView.builder(
      padding: EdgeInsets.zero,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: 42,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 7,
        mainAxisSpacing: 5,
        crossAxisSpacing: 3,
        mainAxisExtent: cellHeight,
      ),
      itemBuilder: (context, index) {
        final day = shiftHabitDay(gridStart, index);
        final key = dayKey(day);
        final hasNote = widget.noteDays.contains(key);
        final editDay = widget.onEditDay;
        final canEdit =
            !day.isAfter(today) ||
            (hasNote && widget.habit.trackingMode == TrackingMode.yesNo);
        return InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => widget.onTrackDay(day),
          onLongPress: canEdit && editDay != null ? () => editDay(day) : null,
          child: _CalendarDayCell(
            day: day,
            habit: widget.habit,
            showDetails: day.month == month.month && !day.isAfter(today),
            isSelected: key == dayKey(widget.selectedDay),
            isToday: day == today,
            hasNote: hasNote,
            coveredByRepeat: repeatMarks[key] == RepeatMark.filled,
          ),
        );
      },
    );
  }
}

class _CalendarDayCell extends StatelessWidget {
  const _CalendarDayCell({
    required this.day,
    required this.habit,
    required this.showDetails,
    required this.isSelected,
    required this.isToday,
    required this.hasNote,
    required this.coveredByRepeat,
  });

  static const _dateSize = 12.0;
  static const _detailSize = 10.0;
  static const _lineHeight = 1.2;
  static const _padding = EdgeInsets.symmetric(horizontal: 3, vertical: 4);
  static const _borderWidth = 1.0;
  static const _detailGap = 3.0;
  static const _barRowHeight = 10.0;

  static double minHeight(TextScaler scaler) =>
      (scaler.scale(_dateSize) * _lineHeight).ceilToDouble() +
      (scaler.scale(_detailSize) * _lineHeight).ceilToDouble() +
      _padding.vertical +
      _borderWidth * 2 +
      _detailGap * 2 +
      _barRowHeight;

  final DateTime day;
  final Habit habit;
  final bool showDetails;
  final bool isSelected;
  final bool isToday;
  final bool hasNote;
  final bool coveredByRepeat;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final accent = Color(habit.colorValue);
    final warning = colors.error;
    final isQuit = habit.type == HabitType.quit;
    final amount = habit.countOn(day);
    final threshold = habit.dailyTrackingThreshold;
    final complete = showDetails && habit.isCompleteOn(day);
    final slip = showDetails && habit.isQuitSlipOn(day);
    final numeric =
        isQuit
            ? habit.hasQuitLimit
            : habit.trackingMode != TrackingMode.yesNo && threshold > 0;
    final showRatio = showDetails && numeric;
    final showNote = showDetails && hasNote;
    final showCovered = showDetails && coveredByRepeat;

    final status = switch ((isQuit, complete, slip)) {
      (true, _, true) when habit.hasNoteSlipOn(day) =>
        l10n(context).slipRecorded,
      (true, _, true) when numeric && amount > threshold =>
        l10n(context).dailyLimitExceeded,
      (true, _, true) =>
        numeric ? l10n(context).dailyLimitReached : l10n(context).slipRecorded,
      (true, true, _) =>
        numeric ? l10n(context).belowDailyLimit : l10n(context).slipFree,
      (false, true, _) =>
        numeric ? l10n(context).dailyGoalReached : l10n(context).completed,
      (false, false, _) when showRatio && amount > 0 =>
        l10n(context).inProgress,
      _ => showCovered ? l10n(context).coveredByRepeatCapitalized : null,
    };
    final unit = trackingUnit(context, habit).trim();
    final details = [
      MaterialLocalizations.of(context).formatFullDate(day),
      if (showRatio)
        l10n(context).progressOf(
          decimal(context, amount),
          decimal(context, threshold),
          unit.isEmpty ? '' : ' $unit',
        ),
      if (status != null) status,
      if (showNote) l10n(context).hasNote,
    ];

    return Semantics(
      label: details.join('. '),
      excludeSemantics: true,
      selected: isSelected,
      child: Container(
        key: ValueKey('calendar-day-${dayKey(day)}'),
        padding: _padding,
        decoration: BoxDecoration(
          color:
              isSelected || (complete && !isQuit)
                  ? accent.withValues(alpha: 0.18)
                  : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected || isToday ? accent : Colors.transparent,
            width: _borderWidth,
          ),
        ),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: _label(
                    decimal(context, day.day),
                    _dateSize,
                    showDetails ? colors.onSurface : colors.onSurfaceVariant,
                  ),
                ),
                if (showNote)
                  Icon(Icons.notes_rounded, size: 9, color: colors.onSurface),
              ],
            ),
            if (showRatio) ...[
              const SizedBox(height: _detailGap),
              _label(
                '${_compactAmount(context, amount)}/${_compactAmount(context, threshold)}',
                _detailSize,
                slip ? warning : colors.onSurface,
              ),
              const SizedBox(height: _detailGap),
              SizedBox(
                height: _barRowHeight,
                child: Row(
                  children: [
                    Expanded(
                      child: LinearProgressIndicator(
                        value: habit.dailyProgressOn(day),
                        minHeight: 3,
                        borderRadius: BorderRadius.circular(2),
                        backgroundColor: (slip ? warning : colors.onSurface)
                            .withValues(alpha: slip ? 0.38 : 0.20),
                        color: accent,
                        trackGap: 0,
                        stopIndicatorRadius: 0,
                      ),
                    ),
                    if (slip) ...[
                      const SizedBox(width: 2),
                      Icon(
                        Icons.close_rounded,
                        size: _barRowHeight,
                        color: warning,
                      ),
                    ] else if (showCovered && amount == 0) ...[
                      const SizedBox(width: 2),
                      Expanded(
                        child: _label(
                          l10n(context).covered,
                          _detailSize,
                          colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ] else if (complete || slip) ...[
              const SizedBox(height: _detailGap),
              Icon(
                slip ? Icons.close_rounded : Icons.check_rounded,
                size: 14,
                color: slip ? warning : accent,
              ),
            ] else if (showCovered) ...[
              const SizedBox(height: _detailGap),
              _label(
                l10n(context).covered,
                _detailSize,
                colors.onSurfaceVariant,
              ),
            ],
          ],
        ),
      ),
    );
  }

  static Widget _label(String text, double size, Color color) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(
      text,
      maxLines: 1,
      style: TextStyle(
        fontSize: size,
        height: _lineHeight,
        fontWeight: FontWeight.w600,
        color: color,
      ),
    ),
  );

  static String _compactAmount(BuildContext context, double value) {
    if (value > 0 && value < 0.01) return value.toStringAsExponential(1);
    if (Localizations.localeOf(context).languageCode != 'en' && value >= 1000) {
      return compactDecimal(context, value);
    }
    final (scaled, decimals, suffix) = switch (value) {
      >= 1000000 => (value / 1000000, 1, 'M'),
      >= 1000 => (value / 1000, 1, 'k'),
      _ => (value, 2, ''),
    };
    return '${decimal(context, double.parse(scaled.toStringAsFixed(decimals)))}$suffix';
  }
}

(String, String, bool) _repeatProgress(
  BuildContext context,
  Habit habit,
  DateTime today,
) {
  switch (habit.goalPeriod) {
    case GoalPeriod.none:
      if (habit.type == HabitType.build) {
        return (l10n(context).repeat, l10n(context).noRepeatGoal, false);
      }
      return (
        l10n(context).repeat,
        habit.hasQuitLimit
            ? l10n(context).everyday
            : l10n(context).slipFreeDays,
        false,
      );
    case GoalPeriod.daily:
      return (l10n(context).repeat, l10n(context).everyDay, false);
    case GoalPeriod.specificDays:
      return (
        l10n(context).repeat,
        specificDaysLabel(context, habit.buildRepeat.weekdays),
        false,
      );
    case GoalPeriod.everyFewDays:
      return (
        l10n(context).repeat,
        l10n(context).everyNDays(habit.buildRepeat.gapDays),
        false,
      );
    case GoalPeriod.weekly:
    case GoalPeriod.monthly:
      final weekly = habit.goalPeriod == GoalPeriod.weekly;
      final target = weekly ? habit.weeklyGoalTarget : habit.monthlyGoalTarget;
      final title =
          weekly ? l10n(context).weeklyGoal : l10n(context).monthlyGoal;
      final progress = habit.successfulDaysInPeriod(
        today,
        habit.goalPeriod,
        today: today,
      );
      return (
        title,
        '${decimal(context, progress)} / ${l10n(context).dayCount(target)}',
        progress >= target,
      );
  }
}

DateTime _addMonths(DateTime date, int months) {
  final firstOfMonth = DateTime(date.year, date.month + months, 1);
  final lastDay = DateTime(firstOfMonth.year, firstOfMonth.month + 1, 0).day;
  return DateTime(
    firstOfMonth.year,
    firstOfMonth.month,
    date.day > lastDay ? lastDay : date.day,
  );
}

DateTime _heatmapStart(DateTime today) => _addMonths(today, -12);
