import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/localized.dart';
import 'package:flutter/services.dart';

import '../data/habit_repository.dart';
import '../data/habit_notifications.dart';
import '../data/reminder_check_in.dart' show completeReminderHabit;
import '../domain/habit.dart';
import '../domain/habit_category.dart';
import '../theme/app_colors.dart';
import 'add_habit_screen.dart';
import 'habit_category_picker.dart';
import 'habit_detail_screen.dart';
import 'habit_heatmap.dart';
import 'habit_icons.dart';
import 'habit_note_editor.dart';
import 'habit_reminders_screen.dart';
import 'overall_screen.dart';
import 'recent_habits_table.dart';
import 'today_timeline.dart';
import 'unsaved_changes.dart';

String _formatCount(double value) =>
    value == value.truncateToDouble() ? value.toInt().toString() : '$value';

enum _HabitView {
  progressBars,
  heatmaps,
  lastFiveDays;

  String label(BuildContext context) => switch (this) {
    _HabitView.progressBars => l10n(context).progressBars,
    _HabitView.heatmaps => l10n(context).heatmaps,
    _HabitView.lastFiveDays => l10n(context).lastFiveDays,
  };
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({required this.repository, this.settings, super.key});

  final HabitRepository repository;
  final Widget? settings;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _editablePastDays = 7;

  List<Habit> _habits = [];
  DateTime? _selectedDay;
  Future<void> _habitWrites = Future<void>.value();
  bool _trackingEditorOpen = false;
  bool _handlingReminderActions = false;
  bool _reminderActionAvailable = false;
  bool _isLoading = true;
  bool _hasStorageError = false;
  int _selectedTab = 0;
  _HabitView _habitView = _HabitView.progressBars;
  HabitCompletionFilter _completionFilter = HabitCompletionFilter.all;
  String? _selectedCategoryId;

  @override
  void initState() {
    super.initState();
    HabitNotifications.setReminderActionListener(() {
      _reminderActionAvailable = true;
      unawaited(_handleReminderActions());
    }, onSaved: () => unawaited(_loadHabits()));
    _loadHabits();
  }

  @override
  void dispose() {
    HabitNotifications.setReminderActionListener(null);
    super.dispose();
  }

  Future<void> _loadHabits() => _queueHabitWrite(() async {
    try {
      final habits = await widget.repository.loadHabits();
      if (!mounted) return;
      setState(() {
        _replaceHabits(habits);
        _isLoading = false;
        _hasStorageError = false;
      });
      unawaited(_syncReminders(habits));
      unawaited(_handleReminderActions());
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _hasStorageError = true;
      });
    }
  });

  Future<void> _handleReminderActions() async {
    if (!mounted || _isLoading || _hasStorageError || _handlingReminderActions)
      return;
    _handlingReminderActions = true;
    _reminderActionAvailable = false;
    try {
      while (mounted) {
        final action = await HabitNotifications.takeReminderAction();
        if (action == null || !mounted) return;
        await _habitWrites;
        if (!mounted) return;
        final habit =
            _habits
                .where(
                  (habit) =>
                      habit.id == action.habitId && habit.archivedOn == null,
                )
                .firstOrNull;
        if (habit == null) continue;

        final today = DateUtils.dateOnly(DateTime.now());
        if (action.action == 'open' ||
            action.day != dayKey(today) ||
            habit.reminders.isEmpty) {
          unawaited(_openDetails(habit));
          continue;
        }

        final updated = switch (action.action) {
          'log'
              when habit.type == HabitType.quit &&
                  habit.trackingMode == TrackingMode.yesNo =>
            await _openTrackingEditor(habit.id, today),
          'log' when habit.trackingMode == TrackingMode.yesNo =>
            await _completeFromReminder(habit, today),
          'log' => await _trackHabit(habit, today),
          'complete' => await _completeFromReminder(habit, today),
          _ => null,
        };
        if (updated != null) await HabitNotifications.dismissReminder(action);
      }
    } on PlatformException catch (error) {
      debugPrint('Could not handle a reminder action: $error');
    } finally {
      _handlingReminderActions = false;
      if (_reminderActionAvailable) unawaited(_handleReminderActions());
    }
  }

  Future<Habit?> _completeFromReminder(Habit habit, DateTime day) async {
    final result = await _saveTrackingChange(
      habit.id,
      day,
      (current) => completeReminderHabit(current, day, DateTime.now()),
    );
    return result.openEditor
        ? _openTrackingEditor(habit.id, day)
        : result.habit;
  }

  Future<void> _openAddHabit() async {
    await _openHabitEditor();
  }

  Future<HabitEditResult?> _openHabitEditor({Habit? habit}) async {
    Habit? savedHabit;
    final deleted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder:
            (_) => AddHabitScreen(
              habit: habit,
              loadCustomCategories: widget.repository.loadCustomCategories,
              onSave: (settings, customCategories) async {
                savedHabit = await _saveHabitSettings(
                  habit,
                  settings,
                  customCategories,
                );
                return savedHabit != null;
              },
              onDelete: habit == null ? null : () => _deleteHabit(habit.id),
            ),
      ),
    );
    if (deleted == true) return (updated: null, removed: true);
    final updated = savedHabit;
    if (mounted && updated != null && updated.reminders.isNotEmpty) {
      await requestHabitReminderPermissions(context);
    }
    return updated == null ? null : (updated: updated, removed: false);
  }

  Future<bool> _deleteHabit(String id) => _queueHabitWrite(() async {
    if (!mounted) return false;
    return _saveHabits(_habits.where((habit) => habit.id != id).toList());
  });

  Future<Habit?> _saveHabitSettings(
    Habit? habit,
    HabitSettings settings,
    List<HabitCategory>? customCategories,
  ) => _queueHabitWrite(() async {
    if (!mounted) return null;
    final now = DateTime.now();
    final current =
        habit == null
            ? Habit(
              id: now.microsecondsSinceEpoch.toString(),
              name: settings.name,
              startDate: now,
            )
            : _habits.firstWhere((item) => item.id == habit.id);
    final updated = current.withSettings(settings);
    var habits = [
      for (final item in _habits) item.id == updated.id ? updated : item,
      if (habit == null) updated,
    ];
    if (customCategories != null) {
      final catalog = [...presetHabitCategories, ...customCategories];
      habits = [
        for (final item in habits)
          item.copyWith(categories: _orderCategories(item.categories, catalog)),
      ];
    }
    final saved = await _saveHabits(habits, customCategories: customCategories);
    return saved ? habits.firstWhere((item) => item.id == updated.id) : null;
  });

  List<HabitCategory> _orderCategories(
    List<HabitCategory> assigned,
    List<HabitCategory> catalog,
  ) {
    final assignedIds = assigned.map((category) => category.id).toSet();
    return List.unmodifiable(
      catalog.where((category) => assignedIds.contains(category.id)),
    );
  }

  Future<void> _openDetails(Habit habit) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder:
            (_) => HabitDetailScreen(
              habit: habit,
              repository: widget.repository,
              onTrackDay:
                  (day) => _trackHabit(
                    _habits.firstWhere((item) => item.id == habit.id),
                    day,
                  ),
              onEditTrackingDay: (day) => _openTrackingEditor(habit.id, day),
              onSetStartDate:
                  (day) => _queueHabitWrite(() async {
                    if (!mounted) return null;
                    final current = _habits.firstWhere(
                      (item) => item.id == habit.id,
                    );
                    final updatedHabit = current.copyWith(startDate: day);
                    final updated =
                        _habits
                            .map(
                              (item) =>
                                  item.id == habit.id ? updatedHabit : item,
                            )
                            .toList();
                    final saved = await _saveHabits(updated);
                    return saved ? updatedHabit : null;
                  }),
              onSetSlipDay:
                  (day, isSlip) => _setNoteSlip(habit.id, day, isSlip),
              onEdit:
                  () => _openHabitEditor(
                    habit: _habits.firstWhere((item) => item.id == habit.id),
                  ),
            ),
      ),
    );
  }

  Future<Habit?> _trackHabit(Habit habit, DateTime day) async {
    if (_trackingEditorOpen) return null;

    if (habit.trackingMode == TrackingMode.yesNo) {
      final result = await _saveTrackingChange(
        habit.id,
        day,
        (current) => current.toggleDay(day),
      );
      return result.habit;
    }

    if (habit.tapAction == TapAction.addOne) {
      final result = await _saveTrackingChange(
        habit.id,
        day,
        (current) => current.canQuickAddOn(day) ? current.addCount(day) : null,
      );
      if (!result.openEditor) return result.habit;
    }

    return _openTrackingEditor(habit.id, day);
  }

  Future<Habit?> _setNoteSlip(String id, DateTime day, bool isSlip) async {
    final result = await _saveTrackingChange(
      id,
      day,
      (habit) => habit.setNoteSlip(day, isSlip),
    );
    return result.habit;
  }

  Future<Habit?> _openTrackingEditor(String id, DateTime day) async {
    if (!mounted || _trackingEditorOpen) return null;
    _trackingEditorOpen = true;
    try {
      String initialNote = '';
      try {
        initialNote =
            (await widget.repository.loadNotes(id))[dayKey(day)] ?? '';
      } catch (_) {
        // The tracking sheet remains usable if loading the optional note fails.
      }
      await _habitWrites;
      if (!mounted) return null;

      final habit = _habits.where((item) => item.id == id).firstOrNull;
      if (habit == null) return null;
      final savedHabit = await showModalBottomSheet<Habit>(
        context: context,
        isScrollControlled: true,
        isDismissible: true,
        enableDrag: false,
        backgroundColor: Colors.transparent,
        builder:
            (_) => _DailyTrackingSheet(
              habit: habit,
              today: day,
              repository: widget.repository,
              initialNote: initialNote,
              onSetSlip: (day, isSlip) => _setNoteSlip(id, day, isSlip),
              onSave: (count, note) async {
                final result = await _saveTrackingChange(
                  id,
                  day,
                  (current) {
                    // Preserve a slip already saved through the note editor.
                    if (count == current.countOn(day) &&
                        (current.hasNoteSlipOn(day) ||
                            !identical(current, habit))) {
                      return current;
                    }
                    return current.setCount(day, count);
                  },
                  note:
                      note == null
                          ? null
                          : (habitId: id, day: day, content: note),
                );
                return result.habit;
              },
            ),
      );
      if (!mounted) return null;
      if (savedHabit != null) return savedHabit;
      final current = _habits.where((item) => item.id == id).firstOrNull;
      return identical(current, habit) ? null : current;
    } finally {
      _trackingEditorOpen = false;
    }
  }

  Future<({Habit? habit, bool openEditor})> _saveTrackingChange(
    String id,
    DateTime day,
    Habit? Function(Habit) change, {
    ({String habitId, DateTime day, String content})? note,
  }) {
    final now = DateTime.now();
    return _queueHabitWrite(() async {
      if (!mounted) return (habit: null, openEditor: false);
      final current = _habits.where((habit) => habit.id == id).firstOrNull;
      if (current == null) return (habit: null, openEditor: false);
      final changed = change(current);
      if (changed == null) return (habit: null, openEditor: true);
      final updated =
          identical(current, changed)
              ? current
              : current.recordTrackingCompletion(changed, day, now);
      if (identical(current, updated) && note == null) {
        return (habit: current, openEditor: false);
      }
      final saved = await _saveHabits([
        for (final habit in _habits) habit.id == id ? updated : habit,
      ], note: note);
      return (habit: saved ? updated : null, openEditor: false);
    });
  }

  Future<T> _queueHabitWrite<T>(Future<T> Function() action) {
    final write = _habitWrites.then((_) => action());
    _habitWrites = write.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return write;
  }

  Future<bool> _saveHabits(
    List<Habit> habits, {
    List<HabitCategory>? customCategories,
    ({String habitId, DateTime day, String content})? note,
  }) async {
    try {
      await widget.repository.saveHabits(
        habits,
        previousHabits: _habits,
        customCategories: customCategories,
        note: note,
      );
      if (!mounted) return false;
      setState(() {
        _replaceHabits(habits);
        _hasStorageError = false;
      });
      unawaited(_syncReminders(habits));
      return true;
    } catch (_) {
      if (mounted) setState(() => _hasStorageError = true);
      return false;
    }
  }

  Future<void> _syncReminders(List<Habit> habits) {
    final strings = l10n(context);
    return HabitNotifications.sync(
      habits,
      channelName: strings.habitReminders,
      notificationBody: strings.reminderNotificationBody,
      logAction: strings.notificationLogHabit,
      completeAction: strings.complete,
      amountHint: strings.enterTotal,
      doneAction: strings.done,
      increaseAmount: strings.increaseAmount,
      decreaseAmount: strings.decreaseAmount,
      locale: Localizations.localeOf(context).toLanguageTag(),
      unitLabel: (habit) => trackingUnit(context, habit),
      invalidAmount: strings.reminderInvalidAmount,
      reviewCheckIn: strings.reminderReviewCheckIn,
      checkInError: strings.checkInSaveError,
      incompleteReminderDays: _incompleteReminderDays(habits),
    );
  }

  List<String> _incompleteReminderDays(List<Habit> habits) {
    final today = DateUtils.dateOnly(DateTime.now());
    final end = today.add(const Duration(days: 365));
    final repeatMarks = {
      for (final habit in habits)
        habit.id: habit.repeatMarks(today, end, today: today),
    };
    return [
      for (var offset = 0; offset <= 365; offset++)
        if (habits.any((habit) {
          final day = today.add(Duration(days: offset));
          if (!habit.isActiveOn(day, today: today) ||
              habit.isCompleteOn(day, today: today) ||
              repeatMarks[habit.id]!.containsKey(dayKey(day))) {
            return false;
          }
          return true;
        }))
          dayKey(today.add(Duration(days: offset))),
    ];
  }

  void _replaceHabits(List<Habit> habits) {
    _habits = habits;
    if (_selectedCategoryId != null &&
        !habits.any(
          (habit) =>
              habit.archivedOn == null &&
              habit.categories.any(
                (category) => category.id == _selectedCategoryId,
              ),
        )) {
      _selectedCategoryId = null;
    }
  }

  bool _countsTowardCompletion(
    Habit habit,
    DateTime day,
    DateTime today,
    Map<String, RepeatMark> repeatMarks,
  ) =>
      habit.isActiveOn(day, today: today) &&
      !repeatMarks.containsKey(dayKey(day));

  Map<DateTime, DayCompletion> _completionBetween(
    DateTime start,
    DateTime end,
    DateTime today,
  ) {
    final repeatMarks = {
      for (final habit in _habits)
        habit.id: habit.repeatMarks(start, end, today: today),
    };
    final days = <DateTime, DayCompletion>{};
    for (var day = start; !day.isAfter(end); day = shiftHabitDay(day, 1)) {
      final done = <Habit>[];
      final remaining = <Habit>[];
      for (final habit in _habits) {
        if (!_countsTowardCompletion(
          habit,
          day,
          today,
          repeatMarks[habit.id]!,
        )) {
          continue;
        }
        final group = habit.isCompleteOn(day, today: today) ? done : remaining;
        group.add(habit);
      }
      if (done.isNotEmpty || remaining.isNotEmpty) {
        days[day] = DayCompletion(done: done, remaining: remaining);
      }
    }
    return days;
  }

  bool _canTrackTimelineDay(DateTime day, DateTime today) =>
      !day.isBefore(shiftHabitDay(today, -_editablePastDays)) &&
      !day.isAfter(today);

  void _trackTimelineDay(Habit habit, DateTime? selectedDay) {
    final today = DateUtils.dateOnly(DateTime.now());
    final day = selectedDay ?? today;
    if (_canTrackTimelineDay(day, today)) _trackHabit(habit, day);
  }

  @override
  Widget build(BuildContext context) {
    final today = DateUtils.dateOnly(DateTime.now());
    final showRecentDays = _habitView == _HabitView.lastFiveDays;
    final day = showRecentDays ? today : _selectedDay ?? today;
    final isToday = day == today;
    final canTrack = _canTrackTimelineDay(day, today);
    final unarchivedHabits =
        _habits.where((habit) => habit.archivedOn == null).toList();
    final activeHabits =
        unarchivedHabits
            .where((habit) => habit.isActiveOn(day, today: today))
            .toList();
    final eligibleHabits = activeHabits.where(
      (habit) => _countsTowardCompletion(
        habit,
        day,
        today,
        habit.repeatMarks(day, day, today: today),
      ),
    );
    final completionHabits = switch (_completionFilter) {
      HabitCompletionFilter.all =>
        showRecentDays ? unarchivedHabits : activeHabits,
      HabitCompletionFilter.done =>
        eligibleHabits
            .where((habit) => habit.isCompleteOn(day, today: today))
            .toList(),
      HabitCompletionFilter.notDone =>
        eligibleHabits
            .where((habit) => !habit.isCompleteOn(day, today: today))
            .toList(),
    };
    final assignedCategories = {
      for (final habit in unarchivedHabits)
        for (final category in habit.categories) category.id: category,
    };
    final categories =
        assignedCategories.values.toList()..sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
    final selectedCategory = assignedCategories[_selectedCategoryId];
    final visibleHabits =
        selectedCategory == null
            ? completionHabits
            : completionHabits
                .where(
                  (habit) => habit.categories.any(
                    (category) => category.id == selectedCategory.id,
                  ),
                )
                .toList();
    final categoryEmptyMessage =
        selectedCategory == null
            ? null
            : l10n(
              context,
            ).noMatchingHabits(categoryLabel(context, selectedCategory));
    final showHabitMenus = !_isLoading && unarchivedHabits.isNotEmpty;

    return _buildTabs(
      today: today,
      habits: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadHabits,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  20,
                  20,
                  showHabitMenus ? 0 : 18,
                ),
                sliver: SliverToBoxAdapter(
                  child: TodayTimeline(
                    key: ValueKey(showRecentDays),
                    showWeekStrip: !showRecentDays,
                    today: today,
                    selectedDay: day,
                    filter: _completionFilter,
                    onFilterChanged:
                        (filter) => setState(() => _completionFilter = filter),
                    completionForDay: (date) {
                      final result =
                          _completionBetween(date, date, today)[date];
                      return (
                        completed: result?.completed ?? 0,
                        active: result?.active ?? 0,
                      );
                    },
                    onSelectDay:
                        (date) => setState(() {
                          _selectedDay = date == today ? null : date;
                        }),
                    onAddHabit: _isLoading ? null : _openAddHabit,
                  ),
                ),
              ),
              if (showHabitMenus)
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    showRecentDays ? 0 : 8,
                    20,
                    showRecentDays ? 4 : 12,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: Row(
                      children: [
                        PopupMenuButton<_HabitView>(
                          tooltip: l10n(context).changeHabitView,
                          onSelected:
                              (view) => setState(() {
                                if (showRecentDays ||
                                    view == _HabitView.lastFiveDays) {
                                  _selectedDay = null;
                                }
                                _habitView = view;
                              }),
                          itemBuilder:
                              (_) => [
                                for (final view in _HabitView.values)
                                  CheckedPopupMenuItem(
                                    value: view,
                                    checked: _habitView == view,
                                    child: Text(view.label(context)),
                                  ),
                              ],
                          child: _HabitMenuLabel(l10n(context).view),
                        ),
                        if (categories.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: SingleChildScrollView(
                              key: const Key('today-category-filters'),
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                spacing: 8,
                                children: [
                                  for (final category in categories)
                                    _CategoryFilterChip(
                                      label: categoryLabel(context, category),
                                      icon: HabitCategoryIcon(
                                        category: category,
                                      ),
                                      selected:
                                          _selectedCategoryId == category.id,
                                      onSelected: (selected) {
                                        setState(() {
                                          _selectedCategoryId =
                                              selected ? category.id : null;
                                        });
                                      },
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              if (_hasStorageError)
                const SliverPadding(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  sliver: SliverToBoxAdapter(child: _StorageMessage()),
                ),
              if (!canTrack)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  sliver: SliverToBoxAdapter(
                    child: Text(
                      l10n(context).readOnlyTracking(_editablePastDays),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              if (_isLoading)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (showRecentDays && unarchivedHabits.isNotEmpty)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                  sliver: SliverToBoxAdapter(
                    child: RecentHabitsTable(
                      today: today,
                      habits: visibleHabits,
                      emptyMessage:
                          categoryEmptyMessage ??
                          (_completionFilter == HabitCompletionFilter.done
                              ? l10n(context).noDoneToday
                              : l10n(context).noUnfinishedToday),
                      isActiveOn:
                          (habit, date) => habit.isActiveOn(date, today: today),
                      onOpenHabit: _openDetails,
                      onTrackDay: _trackTimelineDay,
                      onEditDay:
                          (habit, day) => _openTrackingEditor(habit.id, day),
                    ),
                  ),
                )
              else if (activeHabits.isEmpty && selectedCategory == null)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child:
                      isToday && unarchivedHabits.isEmpty
                          ? _EmptyState(onAddHabit: _openAddHabit)
                          : Center(child: Text(l10n(context).noHabitsOnDate)),
                )
              else if (visibleHabits.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Text(
                      categoryEmptyMessage ??
                          (_completionFilter == HabitCompletionFilter.done
                              ? l10n(context).noDoneOnDate
                              : l10n(context).noUnfinishedOnDate),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
                  sliver: SliverList.separated(
                    itemCount: visibleHabits.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final habit = visibleHabits[index];
                      return _buildHabitCard(
                        habit,
                        day,
                        today,
                        showHeatmap: _habitView == _HabitView.heatmaps,
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHabitCard(
    Habit habit,
    DateTime day,
    DateTime today, {
    required bool showHeatmap,
  }) {
    final canTrack = _canTrackTimelineDay(day, today);
    return _HabitCard(
      habit: habit,
      day: day,
      isToday: day == today,
      showHeatmap: showHeatmap,
      onOpen: () => _openDetails(habit),
      onEditLog: canTrack ? () => _openTrackingEditor(habit.id, day) : null,
      onTrack: canTrack ? () => _trackTimelineDay(habit, day) : null,
    );
  }

  Widget _buildTabs({required Widget habits, required DateTime today}) {
    final colors = Theme.of(context).colorScheme;
    final settings = widget.settings;
    return Scaffold(
      body: IndexedStack(
        index: _selectedTab,
        children: [
          habits,
          SafeArea(
            child: RefreshIndicator(
              onRefresh: _loadHabits,
              child: OverallScreen(
                today: today,
                isLoading: _isLoading,
                habits: _habits,
                storageMessage:
                    _hasStorageError ? const _StorageMessage() : null,
                completionBetween:
                    (start, end) => _completionBetween(start, end, today),
                onOpenHabit: _openDetails,
              ),
            ),
          ),
          if (settings != null) settings,
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedTab,
        onDestinationSelected: (index) => setState(() => _selectedTab = index),
        backgroundColor: colors.surface,
        indicatorColor: colors.primary.withValues(alpha: 0.2),
        height: 64,
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded, color: colors.primary),
            label: l10n(context).habits,
          ),
          NavigationDestination(
            icon: const Icon(Icons.bar_chart_rounded),
            selectedIcon: Icon(Icons.bar_chart_rounded, color: colors.primary),
            label: l10n(context).overall,
            tooltip: l10n(context).overallPerformance,
          ),
          if (settings != null)
            NavigationDestination(
              icon: const Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings_rounded, color: colors.primary),
              label: l10n(context).settings,
            ),
        ],
      ),
    );
  }
}

class _CategoryFilterChip extends StatelessWidget {
  const _CategoryFilterChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final Widget icon;
  final bool selected;
  final ValueChanged<bool> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ChoiceChip(
      tooltip: label,
      avatar: icon,
      label: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 144),
        child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      iconTheme: IconThemeData(
        color: selected ? colors.primary : colors.onSurface,
      ),
      labelStyle: TextStyle(
        color: selected ? colors.primary : colors.onSurface,
      ),
      backgroundColor: colors.surface,
      selectedColor: colors.primary.withValues(alpha: 0.16),
      shape: const StadiumBorder(),
      showCheckmark: false,
      selected: selected,
      onSelected: onSelected,
    );
  }
}

class _HabitMenuLabel extends StatelessWidget {
  const _HabitMenuLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: ShapeDecoration(
        color: colors.primary.withValues(alpha: 0.16),
        shape: const StadiumBorder(),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: colors.primary),
            ),
          ),
          Icon(Icons.expand_more_rounded, size: 18, color: colors.primary),
        ],
      ),
    );
  }
}

class _DailyTrackingSheet extends StatefulWidget {
  const _DailyTrackingSheet({
    required this.habit,
    required this.today,
    required this.repository,
    required this.initialNote,
    required this.onSetSlip,
    required this.onSave,
  });

  final Habit habit;
  final DateTime today;
  final HabitRepository repository;
  final String initialNote;
  final Future<Habit?> Function(DateTime day, bool isSlip) onSetSlip;
  final Future<Habit?> Function(double count, String? note) onSave;

  @override
  State<_DailyTrackingSheet> createState() => _DailyTrackingSheetState();
}

class _DailyTrackingSheetState extends State<_DailyTrackingSheet> {
  late Habit _habit;
  late final TextEditingController _countController;
  late final TextEditingController _noteController;
  late double _count;
  late double _initialCount;
  late String _note;
  bool _isEditingNote = false;
  bool _isSaving = false;
  bool _hasCheckInSaveError = false;
  double _dragOffset = 0;
  bool _isDragging = false;

  bool get _hasUnsavedChanges =>
      _count != _initialCount || _noteController.text.trim() != _note;

  bool get _isYesNo => _habit.trackingMode == TrackingMode.yesNo;
  bool get _isQuit => _habit.type == HabitType.quit;
  bool get _hasSavedNoteSlip =>
      _count == _initialCount && _habit.hasNoteSlipOn(widget.today);
  double get _goal => _isYesNo ? 1 : _habit.dailyTrackingThreshold;
  double get _progress =>
      _habit.dailyProgressOn(widget.today, draftCount: _count);

  @override
  void initState() {
    super.initState();
    _habit = widget.habit;
    _count = _habit.countOn(widget.today);
    _initialCount = _count;
    _note = widget.initialNote;
    _countController = TextEditingController(text: _formatCount(_count));
    _noteController = TextEditingController(text: _note);
  }

  @override
  void dispose() {
    _countController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _setCount(double value) {
    final next =
        _isYesNo
            ? value.clamp(0, 1).toDouble()
            : value.clamp(0, 999999).toDouble();
    setState(() {
      _count = next;
      _countController.text = _formatCount(next);
    });
  }

  void _readCount(String value) {
    final parsed = parseDecimal(value);
    setState(() => _count = (parsed ?? 0).clamp(0, 999999).toDouble());
  }

  Future<void> _editNote() async {
    if (!_isQuit) {
      setState(() => _isEditingNote = true);
      return;
    }

    FocusScope.of(context).unfocus();
    final noteImages = await widget.repository.loadNoteImages(_habit.id);
    final savedNote = await showHabitNoteEditor(
      context,
      day: widget.today,
      habit: _habit,
      notes: {if (_note.isNotEmpty) dayKey(widget.today): _note},
      imagePaths: noteImages,
      repository: widget.repository,
      allowDateChange: false,
      onSetSlip: _setNoteSlip,
    );
    if (savedNote != null && mounted) {
      setState(() {
        _note = savedNote.content;
        _noteController.text = _note;
      });
    }
  }

  Future<Habit?> _setNoteSlip(DateTime day, bool isSlip) async {
    final updated = await widget.onSetSlip(day, isSlip);
    if (updated == null || !mounted) return updated;

    setState(() {
      final countChanged = _count != _initialCount;
      _habit = updated;
      _initialCount = updated.countOn(day);
      if (!countChanged) {
        _count = _initialCount;
        _countController.text = _formatCount(_count);
      }
    });
    return updated;
  }

  Future<void> _saveNote() async {
    if (_isSaving) return;
    if (_note.isEmpty && !canCreateHabitNoteOn(widget.today)) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n(context).futureNoteError)));
      return;
    }
    final note = _noteController.text.trim();
    FocusScope.of(context).unfocus();
    setState(() => _isSaving = true);
    try {
      await widget.repository.saveNote(_habit.id, widget.today, note);
      if (mounted) {
        setState(() {
          _note = note;
          _isEditingNote = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n(context).noteSaveError)));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _saveTracking() async {
    if (_isSaving) return;
    final note = _noteController.text.trim();
    FocusScope.of(context).unfocus();
    setState(() {
      _isSaving = true;
      _hasCheckInSaveError = false;
    });
    final habit = await widget.onSave(_count, note == _note ? null : note);
    if (!mounted) return;
    if (habit == null) {
      setState(() {
        _isSaving = false;
        _hasCheckInSaveError = true;
      });
      return;
    }
    Navigator.of(context).pop(habit);
  }

  Future<void> _requestClose() => Navigator.of(context).maybePop();

  void _updateDrag(DragUpdateDetails details) {
    setState(() {
      _isDragging = true;
      _dragOffset = (_dragOffset + details.delta.dy).clamp(0, double.infinity);
    });
  }

  void _endDrag(DragEndDetails details) {
    final shouldClose =
        _dragOffset >= 64 ||
        (_dragOffset > 0 && (details.primaryVelocity ?? 0) > 200);
    if (!shouldClose || _hasUnsavedChanges) _resetDrag();
    if (shouldClose) _requestClose();
  }

  void _resetDrag() {
    setState(() {
      _isDragging = false;
      _dragOffset = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final accent = Color(_habit.colorValue);
    final savedUnit = trackingUnit(context, _habit);
    final unit = savedUnit.isEmpty ? l10n(context).times : savedUnit;
    final isToday = dayKey(widget.today) == dayKey(DateTime.now());
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return UnsavedChangesGuard(
      color: accent,
      hasUnsavedChanges: () => _hasUnsavedChanges,
      isSaving: () => _isSaving,
      onSave: _saveTracking,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(bottom: bottomInset),
          child: AnimatedContainer(
            duration:
                _isDragging ? Duration.zero : const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            transform: Matrix4.translationValues(0, _dragOffset, 0),
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 20),
            decoration: BoxDecoration(
              color:
                  Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xFF171719)
                      : Theme.of(context).scaffoldBackgroundColor,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(30),
              ),
              border: Border.all(
                color: colors.onSurfaceVariant.withValues(alpha: 0.16),
              ),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    key: const Key('tracking-drag-handle'),
                    behavior: HitTestBehavior.opaque,
                    onVerticalDragUpdate: _isSaving ? null : _updateDrag,
                    onVerticalDragEnd: _isSaving ? null : _endDrag,
                    onVerticalDragCancel: _isSaving ? null : _resetDrag,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Center(
                        child: Container(
                          width: 48,
                          height: 5,
                          decoration: BoxDecoration(
                            color: colors.onSurfaceVariant.withValues(
                              alpha: 0.35,
                            ),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Container(
                        width: 54,
                        height: 54,
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(17),
                        ),
                        child: Icon(
                          habitIcon(_habit.icon),
                          color: accent,
                          size: 28,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _habit.name,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            if (_habit.description.isNotEmpty)
                              Text(
                                _habit.description,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: colors.onSurfaceVariant),
                              ),
                            const SizedBox(height: 3),
                            Text(
                              isToday
                                  ? l10n(
                                    context,
                                  ).todayTrackingDate(_dateLabel(widget.today))
                                  : _dateLabel(widget.today),
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: colors.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: l10n(context).close,
                        onPressed: _isSaving ? null : _requestClose,
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  if (_isYesNo)
                    _yesNoControls()
                  else
                    Row(
                      children: [
                        _stepButton(
                          Icons.remove_rounded,
                          l10n(context).decreaseAmount,
                          () => _setCount(_count - 1),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Container(
                            height: 82,
                            decoration: BoxDecoration(
                              color: colors.surface,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: colors.onSurfaceVariant.withValues(
                                  alpha: 0.15,
                                ),
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Flexible(
                                  child: SizedBox(
                                    width: 112,
                                    child: TextField(
                                      key: const Key('tracking-count'),
                                      controller: _countController,
                                      onChanged: _readCount,
                                      enabled: !_isSaving,
                                      keyboardType:
                                          TextInputType.numberWithOptions(
                                            decimal:
                                                _habit.trackingMode ==
                                                TrackingMode.measure,
                                          ),
                                      inputFormatters: [
                                        _habit.trackingMode ==
                                                TrackingMode.measure
                                            ? FilteringTextInputFormatter.allow(
                                              RegExp(r'[0-9.,]'),
                                            )
                                            : FilteringTextInputFormatter
                                                .digitsOnly,
                                      ],
                                      textAlign: TextAlign.center,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.headlineMedium?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                      decoration: const InputDecoration(
                                        border: InputBorder.none,
                                        isCollapsed: true,
                                      ),
                                    ),
                                  ),
                                ),
                                Flexible(
                                  child: Text(
                                    unit,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleMedium?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        _stepButton(
                          Icons.add_rounded,
                          l10n(context).increaseAmount,
                          () => _setCount(_count + 1),
                        ),
                      ],
                    ),
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(5),
                    child: LinearProgressIndicator(
                      value: _progress,
                      minHeight: 7,
                      backgroundColor: colors.onSurfaceVariant.withValues(
                        alpha: 0.2,
                      ),
                      color: accent,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _goalLabel(unit),
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: colors.onSurfaceVariant),
                        ),
                      ),
                      Text(
                        percent(context, _progress),
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  if (!_isYesNo) ...[
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: _quickButton(
                            '+1',
                            () => _setCount(_count + 1),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _quickButton(
                            '+5',
                            () => _setCount(_count + 5),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (!_isQuit) ...[
                          Expanded(
                            child: _quickButton(
                              l10n(context).goal,
                              () => _setCount(_habit.target),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: _quickButton(
                            l10n(context).reset,
                            () => _setCount(0),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (_isEditingNote) ...[
                    const SizedBox(height: 14),
                    TextField(
                      key: const Key('tracking-note-input'),
                      controller: _noteController,
                      enabled: !_isSaving,
                      autofocus: true,
                      maxLines: 3,
                      maxLength: 500,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText:
                            isToday
                                ? l10n(context).todaysNote
                                : l10n(context).noteForDate,
                        hintText:
                            isToday
                                ? l10n(context).addNoteAboutToday
                                : l10n(context).addNoteForThisDate,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: _isSaving ? null : _saveNote,
                        icon: const Icon(Icons.save_rounded),
                        label: Text(l10n(context).saveNote),
                      ),
                    ),
                  ],
                  if (_hasCheckInSaveError) ...[
                    const SizedBox(height: 12),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        l10n(context).checkInSaveError,
                        style: TextStyle(color: colors.error),
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      IconButton.filledTonal(
                        key: const Key('tracking-note'),
                        tooltip:
                            _isEditingNote
                                ? l10n(context).editingNote
                                : (_note.isEmpty
                                    ? l10n(context).addNote
                                    : l10n(context).editNote),
                        onPressed:
                            !_isSaving &&
                                    !_isEditingNote &&
                                    (_note.isNotEmpty ||
                                        canCreateHabitNoteOn(widget.today))
                                ? _editNote
                                : null,
                        icon: Icon(
                          _note.isEmpty
                              ? Icons.edit_note_rounded
                              : Icons.sticky_note_2_rounded,
                        ),
                        style: IconButton.styleFrom(
                          minimumSize: const Size(56, 56),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: SizedBox(
                          height: 56,
                          child: FilledButton(
                            key: const Key('tracking-save'),
                            onPressed: _isSaving ? null : _saveTracking,
                            style: FilledButton.styleFrom(
                              backgroundColor: accent,
                              foregroundColor: AppColors.carbon,
                              shape: const StadiumBorder(),
                            ),
                            child: Text(
                              _isSaving
                                  ? l10n(context).saving
                                  : _saveLabel(unit),
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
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
          ),
        ),
      ),
    );
  }

  Widget _yesNoControls() => Row(
    children: [
      Expanded(
        child: _quickButton(
          _isQuit ? l10n(context).slipFree : l10n(context).notDone,
          () => _setCount(0),
          selected: _count == 0,
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: _quickButton(
          _isQuit ? l10n(context).slipRecorded : l10n(context).done,
          () => _setCount(1),
          selected: _count > 0,
        ),
      ),
    ],
  );

  Widget _stepButton(IconData icon, String tooltip, VoidCallback onPressed) =>
      SizedBox(
        width: 58,
        height: 82,
        child: OutlinedButton(
          onPressed: _isSaving ? null : onPressed,
          style: OutlinedButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.onSurface,
            side: BorderSide(
              color: Theme.of(
                context,
              ).colorScheme.onSurfaceVariant.withValues(alpha: 0.18),
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(17),
            ),
            padding: EdgeInsets.zero,
          ),
          child: Tooltip(message: tooltip, child: Icon(icon, size: 24)),
        ),
      );

  Widget _quickButton(
    String label,
    VoidCallback onPressed, {
    bool selected = false,
  }) => OutlinedButton(
    onPressed: _isSaving ? null : onPressed,
    style: OutlinedButton.styleFrom(
      foregroundColor:
          selected
              ? Theme.of(context).colorScheme.onSurface
              : Theme.of(context).colorScheme.onSurfaceVariant,
      backgroundColor:
          selected ? Theme.of(context).colorScheme.surface : Colors.transparent,
      side: BorderSide(
        color: Theme.of(
          context,
        ).colorScheme.onSurfaceVariant.withValues(alpha: 0.16),
      ),
      shape: const StadiumBorder(),
      padding: const EdgeInsets.symmetric(vertical: 13),
    ),
    child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
  );

  String _goalLabel(String unit) {
    if (_hasSavedNoteSlip) return l10n(context).slipRecorded;
    if (_isQuit && _habit.hasQuitLimit) {
      return l10n(context).stayUnder(decimal(context, _habit.quitLimit), unit);
    }
    if (_isQuit) return l10n(context).goalZero(unit);
    return l10n(context).goalAmount(decimal(context, _goal), unit);
  }

  String _saveLabel(String unit) {
    if (_isYesNo) {
      final selected = _count > 0;
      return _isQuit
          ? (selected ? l10n(context).saveSlip : l10n(context).saveSlipFree)
          : (selected ? l10n(context).saveAsDone : l10n(context).saveAsNotDone);
    }
    return l10n(context).saveAmount(decimal(context, _count), unit);
  }

  String _dateLabel(DateTime date) => trackingDate(context, date);
}

class _HabitCard extends StatelessWidget {
  static const _quitTrackingColor = Color(0xFFFF6B70);

  const _HabitCard({
    required this.habit,
    required this.day,
    required this.isToday,
    required this.onOpen,
    this.showHeatmap = false,
    this.onEditLog,
    this.onTrack,
  });

  final Habit habit;
  final DateTime day;
  final bool isToday;
  final bool showHeatmap;
  final VoidCallback onOpen;
  final VoidCallback? onEditLog;
  final VoidCallback? onTrack;

  String _progressLabel(
    BuildContext context,
    double amount,
    double threshold,
    bool complete,
  ) {
    final isYesNo = habit.trackingMode == TrackingMode.yesNo;
    final status = switch (habit.type) {
      HabitType.build when isYesNo =>
        complete ? l10n(context).completed : l10n(context).notCompleted,
      HabitType.build => null,
      HabitType.quit when habit.isQuitSlipOn(day) =>
        habit.hasQuitLimit && !habit.hasNoteSlipOn(day)
            ? l10n(context).limitReached
            : l10n(context).slipRecorded,
      HabitType.quit when !complete => l10n(context).notStarted,
      HabitType.quit when habit.hasQuitLimit => l10n(context).underLimit,
      HabitType.quit => l10n(context).slipFree,
    };

    final details = [if (status != null) status];
    if (!isYesNo) {
      final savedUnit = trackingUnit(context, habit).trim();
      final unit = savedUnit.isEmpty ? l10n(context).times : savedUnit;
      details.add(
        '${decimal(context, amount)} / ${decimal(context, threshold)} $unit',
      );
    }
    return isToday
        ? l10n(context).statusToday(details.join(' · '))
        : details.join(' · ');
  }

  String _trackTooltip(BuildContext context, bool complete) {
    if (onTrack == null) return l10n(context).trackingUnavailable;
    if (habit.trackingMode != TrackingMode.yesNo) {
      return isToday ? l10n(context).trackToday : l10n(context).trackDate;
    }
    if (habit.type == HabitType.build) {
      return complete
          ? l10n(context).markIncomplete
          : l10n(context).markComplete;
    }
    if (complete) return l10n(context).recordSlip;
    return isToday ? l10n(context).clearTodaySlip : l10n(context).clearSlip;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = Color(habit.colorValue);
    final isQuit = habit.type == HabitType.quit;
    final trackingColor = isQuit ? _quitTrackingColor : color;
    final complete = habit.isCompleteOn(day);
    final amount = habit.countOn(day);
    final showQuitCount = isQuit && amount > 0;
    final threshold = habit.dailyTrackingThreshold;
    final fillStrength = habit.dailyProgressOn(day);
    final cornerRadius = BorderRadius.circular(22);
    final outlineColor =
        onTrack == null
            ? colors.onSurfaceVariant.withValues(alpha: 0.38)
            : trackingColor;
    return Material(
      color: colors.surface,
      borderRadius: cornerRadius,
      child: InkWell(
        onTap: onOpen,
        borderRadius: cornerRadius,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: cornerRadius,
            border: Border.all(
              color: colors.onSurfaceVariant.withValues(alpha: 0.16),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(17),
                    ),
                    child: Icon(habitIcon(habit.icon), color: color, size: 27),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          habit.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _progressLabel(context, amount, threshold, complete),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: colors.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox.square(
                    dimension: 54,
                    child: GestureDetector(
                      // A disabled tracking button should not open habit details.
                      onTap: onTrack == null ? () {} : null,
                      behavior: HitTestBehavior.opaque,
                      excludeFromSemantics: true,
                      child: IconButton.filled(
                        tooltip: _trackTooltip(context, complete),
                        onPressed: onTrack,
                        onLongPress: onEditLog,
                        style: IconButton.styleFrom(
                          backgroundColor:
                              complete ? trackingColor : Colors.transparent,
                          disabledBackgroundColor:
                              complete ? null : Colors.transparent,
                          foregroundColor:
                              complete ? AppColors.carbon : trackingColor,
                          side:
                              complete
                                  ? BorderSide.none
                                  : BorderSide(color: outlineColor),
                          shape: const CircleBorder(),
                        ),
                        icon:
                            showQuitCount
                                ? FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    decimal(context, amount),
                                    style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                )
                                : Icon(
                                  isQuit || complete
                                      ? Icons.check_rounded
                                      : Icons.add_rounded,
                                  size: 30,
                                ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (showHeatmap)
                HabitHeatmap(
                  habit: habit,
                  startDate: shiftHabitDay(day, -179),
                  endDate: day,
                  showMonthLabels: false,
                  showWeekdayLabels: false,
                )
              else
                ExcludeSemantics(
                  child: LinearProgressIndicator(
                    value: fillStrength,
                    minHeight: 4,
                    borderRadius: BorderRadius.circular(2),
                    backgroundColor: colors.onSurfaceVariant.withValues(
                      alpha: 0.16,
                    ),
                    color: color,
                    trackGap: 0,
                    stopIndicatorRadius: 0,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onAddHabit});

  final VoidCallback onAddHabit;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(32, 12, 32, 60),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 76,
          height: 76,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(26),
          ),
          child: Icon(
            Icons.spa_outlined,
            color: Theme.of(context).colorScheme.primary,
            size: 36,
          ),
        ),
        const SizedBox(height: 22),
        Text(
          l10n(context).emptyHabitsTitle,
          textAlign: TextAlign.center,
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(
          l10n(context).emptyHabitsSubtitle,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: onAddHabit,
          icon: const Icon(Icons.add_rounded),
          label: Text(l10n(context).addFirstHabit),
        ),
      ],
    ),
  );
}

class _StorageMessage extends StatelessWidget {
  const _StorageMessage();

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      l10n(context).storageError,
      style: TextStyle(color: Theme.of(context).colorScheme.primary),
    ),
  );
}
