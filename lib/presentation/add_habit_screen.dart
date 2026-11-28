import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../l10n/localized.dart';
import 'package:flutter/services.dart';

import '../domain/habit.dart';
import '../domain/habit_category.dart';
import '../theme/app_colors.dart';
import 'habit_category_picker.dart';
import 'habit_icons.dart';
import 'repeat_picker_screen.dart';
import 'unsaved_changes.dart';

class AddHabitScreen extends StatefulWidget {
  const AddHabitScreen({
    this.habit,
    required this.loadCustomCategories,
    required this.onSave,
    this.onDelete,
    super.key,
  });

  final Habit? habit;
  final Future<List<HabitCategory>> Function() loadCustomCategories;
  final Future<bool> Function(HabitSettings, List<HabitCategory>?) onSave;
  final Future<bool> Function()? onDelete;

  @override
  State<AddHabitScreen> createState() => _AddHabitScreenState();
}

class _AddHabitScreenState extends State<AddHabitScreen> {
  static const _maximumDailyAmount = 999999;
  static const _deleteBackground = Color(0xFFB42318);

  static const _colors = <Color>[
    Color(0xFFFF6B70),
    Color(0xFFFF963D),
    Color(0xFFFFC02E),
    Color(0xFFFFD21F),
    Color(0xFFA4E635),
    Color(0xFF45D97C),
    Color(0xFF2ECC9A),
    Color(0xFF24C7C8),
    Color(0xFF22C8E8),
    Color(0xFF38B8E8),
    Color(0xFF629EF3),
    Color(0xFF8189F5),
    Color(0xFFA789F2),
    Color(0xFFC17CF0),
    Color(0xFFD970EA),
    Color(0xFFEB66B0),
    Color(0xFFF56D8D),
    Color(0xFFE53935),
    Color(0xFF3F51E5),
    Color(0xFF00897B),
    Color(0xFFFFAB91),
  ];

  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _targetController;
  late final TextEditingController _quitLimitController;
  late final TextEditingController _unitController;
  late int _colorValue;
  late String _icon;
  late HabitType _type;
  late TrackingMode _trackingMode;
  late TapAction _tapAction;
  late GoalPeriod _goalPeriod;
  late int _weeklyGoalTarget;
  late int _monthlyGoalTarget;
  late BuildRepeatOptions _buildRepeat;
  late final List<Object> _initialValues;
  late List<HabitCategory> _categories;
  List<HabitCategory>? _initialCustomCategories;
  List<HabitCategory>? _customCategories;
  bool _loadingCategories = false;
  bool _saving = false;
  String? _saveError;

  List<Object> get _values => [
    _nameController.text,
    _descriptionController.text,
    _targetController.text,
    _quitLimitController.text,
    _unitController.text,
    _colorValue,
    _icon,
    _type,
    _trackingMode,
    _tapAction,
    _goalPeriod,
    _weeklyGoalTarget,
    _monthlyGoalTarget,
    _buildRepeat,
  ];

  bool get _hasUnsavedChanges {
    if (!listEquals(_categories, widget.habit?.categories ?? const []) ||
        _customCategoriesChanged) {
      return true;
    }
    final values = _values;
    for (var i = 0; i < values.length; i++) {
      if (values[i] != _initialValues[i]) return true;
    }
    return false;
  }

  bool get _customCategoriesChanged =>
      !listEquals(_customCategories, _initialCustomCategories);

  @override
  void initState() {
    super.initState();
    final habit = widget.habit;
    _nameController = TextEditingController(text: habit?.name ?? '');
    _descriptionController = TextEditingController(
      text: habit?.description ?? '',
    );
    _targetController = TextEditingController(
      text: (habit?.target ?? 1).toString(),
    );
    final quitLimit = habit?.quitLimit ?? 0;
    _quitLimitController = TextEditingController(
      text:
          quitLimit == quitLimit.truncateToDouble()
              ? quitLimit.toInt().toString()
              : quitLimit.toString(),
    );
    _unitController = TextEditingController(
      text:
          habit?.trackingMode == TrackingMode.measure ? habit?.unit ?? '' : '',
    );
    _colorValue = habit?.colorValue ?? _colors.first.toARGB32();
    _icon = habit?.icon ?? 'spa';
    _type = habit?.type ?? HabitType.build;
    _trackingMode = habit?.trackingMode ?? TrackingMode.count;
    _tapAction = habit?.tapAction ?? TapAction.addOne;
    _goalPeriod = habit?.goalPeriod ?? GoalPeriod.none;
    _weeklyGoalTarget = habit?.weeklyGoalTarget ?? 1;
    _monthlyGoalTarget = habit?.monthlyGoalTarget ?? 1;
    _buildRepeat = habit?.buildRepeat ?? defaultBuildRepeat;
    _categories = habit?.categories ?? const [];
    _initialValues = _values;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _targetController.dispose();
    _quitLimitController.dispose();
    _unitController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _nameController.text.trim();
    final target = parseDecimal(_targetController.text.trim());
    final quitLimit = parseDecimal(_quitLimitController.text.trim());
    final quitLimitError = _dailyAmountError(quitLimit, isQuit: true);
    final unit = _unitController.text.trim();
    final dailyAmountError = switch ((_type, _trackingMode)) {
      (_, TrackingMode.yesNo) => null,
      (HabitType.quit, _) => quitLimitError,
      (HabitType.build, _) => _dailyAmountError(target, isQuit: false),
    };
    final error =
        name.isEmpty
            ? l10n(context).habitNameRequired
            : dailyAmountError ??
                (_trackingMode == TrackingMode.measure && unit.isEmpty
                    ? l10n(context).unitRequired
                    : null);
    if (error != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error)));
      return;
    }

    setState(() {
      _saving = true;
      _saveError = null;
    });
    final saved = await widget.onSave(
      HabitSettings(
        name: name,
        description: _descriptionController.text.trim(),
        colorValue: _colorValue,
        icon: _icon,
        type: _type,
        trackingMode: _trackingMode,
        target: target ?? 1,
        quitLimit:
            quitLimitError == null ? quitLimit! : widget.habit?.quitLimit ?? 0,
        unit:
            _trackingMode == TrackingMode.measure
                ? unit
                : _trackingMode == TrackingMode.count
                ? 'times'
                : '',
        tapAction: _tapAction,
        goalPeriod: _effectiveGoalPeriod,
        weeklyGoalTarget: _weeklyGoalTarget,
        monthlyGoalTarget: _monthlyGoalTarget,
        buildRepeat: _buildRepeat,
        categories: _categories,
      ),
      _customCategoriesChanged ? _customCategories : null,
    );
    if (!mounted) return;
    if (saved) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _saving = false;
      _saveError = l10n(context).saveHabitError;
    });
  }

  Future<void> _deleteHabit() async {
    final habit = widget.habit;
    final delete = widget.onDelete;
    if (_saving ||
        habit == null ||
        delete == null ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }

    final discardNotice = _hasUnsavedChanges ? l10n(context).discardNotice : '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(l10n(context).deleteNamedQuestion(habit.name)),
            content: Text(l10n(context).deleteHabitNotice(discardNotice)),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(l10n(context).cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                style: FilledButton.styleFrom(
                  backgroundColor: _deleteBackground,
                  foregroundColor: Colors.white,
                ),
                child: Text(l10n(context).deletePermanently),
              ),
            ],
          ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _saving = true;
      _saveError = null;
    });
    final deleted = await delete();
    if (!mounted) return;
    if (deleted) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _saving = false;
      _saveError = l10n(context).deleteHabitError;
    });
  }

  String? _dailyAmountError(double? amount, {required bool isQuit}) {
    final label = isQuit ? l10n(context).dailyLimit : l10n(context).dailyGoal;
    if (amount != null && amount > _maximumDailyAmount) {
      return l10n(context).amountTooHigh(label);
    }
    if (amount == null || !amount.isFinite) {
      return l10n(context).numberRequired(label);
    }
    if (isQuit) {
      if (amount < 0) return l10n(context).limitNonnegative;
      if (_trackingMode == TrackingMode.count &&
          amount != amount.truncateToDouble()) {
        return l10n(context).limitWholeNumber;
      }
    } else if (amount <= 0) {
      return l10n(context).goalPositive;
    }
    return null;
  }

  TextEditingController get _dailyAmountController =>
      _type == HabitType.quit ? _quitLimitController : _targetController;

  void _adjustDailyGoal(int amount) {
    final minimum = _type == HabitType.quit ? 0 : 1;
    final enteredAmount = parseDecimal(_dailyAmountController.text);
    final current =
        enteredAmount != null && enteredAmount.isFinite
            ? enteredAmount.clamp(minimum, _maximumDailyAmount).toInt()
            : minimum;
    final next = (current + amount).clamp(minimum, _maximumDailyAmount);
    setState(() => _dailyAmountController.text = '$next');
  }

  @override
  Widget build(BuildContext context) => UnsavedChangesGuard(
    color: Color(_colorValue),
    hasUnsavedChanges: () => _hasUnsavedChanges,
    isSaving: () => _saving,
    onSave: _save,
    child: AbsorbPointer(absorbing: _saving, child: _buildForm(context)),
  );

  Widget _buildForm(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final accent = Color(_colorValue);
    final isQuit = _type == HabitType.quit;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.habit == null
              ? l10n(context).newHabit
              : l10n(context).editHabitTitle,
        ),
        leading: IconButton(
          tooltip: l10n(context).close,
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.close_rounded),
        ),
        backgroundColor: Colors.transparent,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(22, 12, 22, 24),
                children: [
                  Center(
                    child: Column(
                      children: [
                        InkWell(
                          borderRadius: BorderRadius.circular(36),
                          onTap: _chooseIcon,
                          child: Container(
                            width: 76,
                            height: 76,
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(26),
                            ),
                            child: Icon(
                              habitIcon(_icon),
                              color: accent,
                              size: 38,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: _chooseIcon,
                          child: Text(l10n(context).changeIcon),
                        ),
                      ],
                    ),
                  ),
                  _label(l10n(context).name),
                  TextField(
                    key: const Key('habit-name'),
                    controller: _nameController,
                    textCapitalization: TextCapitalization.sentences,
                    maxLength: 60,
                    decoration: _decoration(
                      l10n(context).habitName,
                    ).copyWith(counterText: ''),
                  ),
                  const SizedBox(height: 12),
                  _label(l10n(context).description),
                  TextField(
                    key: const Key('habit-description'),
                    controller: _descriptionController,
                    textCapitalization: TextCapitalization.sentences,
                    maxLength: 120,
                    decoration: _decoration(
                      l10n(context).shortDescription,
                    ).copyWith(counterText: ''),
                  ),
                  const SizedBox(height: 14),
                  _label(l10n(context).color),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final color in _colors)
                        _ColorOption(
                          color: color,
                          selected: _colorValue == color.toARGB32(),
                          onTap:
                              () => setState(
                                () => _colorValue = color.toARGB32(),
                              ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  _label(l10n(context).habitType),
                  _choiceRow<HabitType>(
                    values: HabitType.values,
                    selected: _type,
                    labels: [l10n(context).buildHabit, l10n(context).quitHabit],
                    onSelected: (value) => setState(() => _type = value),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _type == HabitType.build
                        ? l10n(context).markCompletedDays
                        : _trackingMode == TrackingMode.yesNo
                        ? l10n(context).slipFreeSuccess
                        : l10n(context).underLimitSuccess,
                    textAlign: TextAlign.center,
                    style: _hintStyle(context),
                  ),
                  const SizedBox(height: 24),
                  _label(l10n(context).tracking),
                  _choiceRow<TrackingMode>(
                    values: TrackingMode.values,
                    selected: _trackingMode,
                    labels: [
                      l10n(context).yesNo,
                      l10n(context).count,
                      l10n(context).measure,
                    ],
                    onSelected:
                        (value) => setState(() => _trackingMode = value),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _trackingDescription,
                    textAlign: TextAlign.center,
                    style: _hintStyle(context),
                  ),
                  if (_trackingMode == TrackingMode.measure) ...[
                    const SizedBox(height: 20),
                    _label(l10n(context).unit),
                    TextField(
                      key: const Key('habit-unit'),
                      controller: _unitController,
                      textCapitalization: TextCapitalization.sentences,
                      maxLength: 20,
                      decoration: _decoration(
                        l10n(context).unitExamples,
                      ).copyWith(counterText: ''),
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (_trackingMode == TrackingMode.count) ...[
                    const SizedBox(height: 20),
                    _label(
                      isQuit
                          ? l10n(context).dailyLimit
                          : l10n(context).dailyGoal,
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            key: const Key('habit-goal'),
                            controller: _dailyAmountController,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            decoration: _decoration(
                              isQuit
                                  ? l10n(context).zeroPerDay
                                  : l10n(context).onePerDay,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          tooltip:
                              isQuit
                                  ? l10n(context).decreaseDailyLimit
                                  : l10n(context).decreaseDailyGoal,
                          onPressed: () => _adjustDailyGoal(-1),
                          icon: const Icon(Icons.remove),
                        ),
                        IconButton(
                          tooltip:
                              isQuit
                                  ? l10n(context).increaseDailyLimit
                                  : l10n(context).increaseDailyGoal,
                          onPressed: () => _adjustDailyGoal(1),
                          icon: const Icon(Icons.add),
                        ),
                      ],
                    ),
                  ],
                  if (_trackingMode == TrackingMode.measure) ...[
                    _label(
                      isQuit
                          ? l10n(context).dailyLimit
                          : l10n(context).dailyGoal,
                    ),
                    TextField(
                      key: const Key('habit-goal'),
                      controller: _dailyAmountController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                      ],
                      decoration: _decoration(
                        isQuit ? l10n(context).limit : l10n(context).goal,
                      ),
                    ),
                  ],
                  if (isQuit && _trackingMode != TrackingMode.yesNo) ...[
                    const SizedBox(height: 8),
                    Text(
                      l10n(context).stayBelowAmount,
                      style: _hintStyle(context),
                    ),
                  ],
                  if (_trackingMode == TrackingMode.count ||
                      _trackingMode == TrackingMode.measure) ...[
                    const SizedBox(height: 20),
                    _label(l10n(context).onTap),
                    _choiceRow<TapAction>(
                      values: TapAction.values,
                      selected: _tapAction,
                      labels: [l10n(context).addOne, l10n(context).enterTotal],
                      onSelected: (value) => setState(() => _tapAction = value),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      switch (_tapAction) {
                        TapAction.addOne when isQuit =>
                          l10n(context).quickAddLimitHelp,
                        TapAction.addOne => l10n(context).quickAddGoalHelp,
                        TapAction.enterTotal => l10n(context).totalEditorHelp,
                      },
                      textAlign: TextAlign.center,
                      style: _hintStyle(context),
                    ),
                  ],
                  const SizedBox(height: 24),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _label(
                        _type == HabitType.build
                            ? l10n(context).repeat
                            : l10n(context).streakGoal,
                      ),
                      InkWell(
                        key: const Key('streak-goal-selector'),
                        onTap: _chooseGoalPeriod,
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 18,
                          ),
                          decoration: BoxDecoration(
                            color: colors.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: colors.onSurfaceVariant.withValues(
                                alpha: 0.2,
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(child: Text(_goalPeriodLabel)),
                              Icon(
                                Icons.chevron_right_rounded,
                                color: colors.onSurfaceVariant,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  _label(l10n(context).categories),
                  ListTile(
                    key: const Key('habit-categories'),
                    tileColor: colors.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(
                        color: colors.onSurfaceVariant.withValues(alpha: 0.2),
                      ),
                    ),
                    title: Text(
                      _categories.isEmpty
                          ? l10n(context).none
                          : _categories
                              .map(
                                (category) => categoryLabel(context, category),
                              )
                              .join(', '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing:
                        _loadingCategories
                            ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                            : Icon(
                              Icons.chevron_right_rounded,
                              color: colors.onSurfaceVariant,
                            ),
                    onTap: _loadingCategories ? null : _chooseCategories,
                  ),
                  if (widget.habit != null && widget.onDelete != null) ...[
                    const SizedBox(height: 16),
                    _HoldToDeleteButton(onHold: _saving ? null : _deleteHabit),
                  ],
                ],
              ),
            ),
            if (_saveError case final error?)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: Text(
                  error,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.primary),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 8, 22, 18),
              child: SizedBox(
                width: double.infinity,
                height: 54,
                child: FilledButton(
                  onPressed: _saving ? null : _save,
                  style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: AppColors.carbon,
                  ),
                  child: Text(
                    _saving
                        ? l10n(context).saving
                        : widget.habit == null
                        ? l10n(context).saveHabit
                        : l10n(context).saveChanges,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String get _trackingDescription => switch (_trackingMode) {
    TrackingMode.yesNo => l10n(context).yesNoHelp,
    TrackingMode.count =>
      _type == HabitType.quit
          ? l10n(context).quitCountHelp
          : l10n(context).buildCountHelp,
    TrackingMode.measure =>
      _type == HabitType.quit
          ? l10n(context).quitMeasureHelp
          : l10n(context).buildMeasureHelp,
  };

  GoalPeriod get _effectiveGoalPeriod =>
      _type == HabitType.quit && !_quitGoalPeriods.contains(_goalPeriod)
          ? GoalPeriod.none
          : _goalPeriod;

  String get _goalPeriodLabel => switch (_effectiveGoalPeriod) {
    GoalPeriod.none =>
      _type == HabitType.build
          ? l10n(context).noRepeatGoal
          : l10n(context).none,
    GoalPeriod.daily =>
      _type == HabitType.build ? l10n(context).everyDay : l10n(context).daily,
    GoalPeriod.weekly => l10n(context).daysPerWeek(_weeklyGoalTarget),
    GoalPeriod.monthly => l10n(context).daysPerMonth(_monthlyGoalTarget),
    GoalPeriod.specificDays => specificDaysLabel(
      context,
      _buildRepeat.weekdays,
    ),
    GoalPeriod.everyFewDays => l10n(context).everyNDays(_buildRepeat.gapDays),
  };

  Future<void> _chooseGoalPeriod() async {
    if (_type == HabitType.build) {
      final habit =
          widget.habit ?? Habit(id: '', name: '', startDate: DateTime.now());
      final target = parseDecimal(_targetController.text);
      final selection = await showModalBottomSheet<RepeatSelection>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        isDismissible: false,
        enableDrag: false,
        backgroundColor: Colors.transparent,
        builder:
            (_) => RepeatPickerScreen(
              habit: habit.copyWith(
                colorValue: _colorValue,
                type: HabitType.build,
                trackingMode: _trackingMode,
                target:
                    target != null && target.isFinite && target > 0
                        ? target
                        : habit.target,
                goalPeriod: _goalPeriod,
                weeklyGoalTarget: _weeklyGoalTarget,
                monthlyGoalTarget: _monthlyGoalTarget,
                buildRepeat: _buildRepeat,
              ),
            ),
      );
      if (selection == null || !mounted) return;
      setState(() {
        _goalPeriod = selection.period;
        _weeklyGoalTarget = selection.weeklyTarget;
        _monthlyGoalTarget = selection.monthlyTarget;
        _buildRepeat = selection.options;
      });
      return;
    }

    final selection = await showDialog<(GoalPeriod, int, int)>(
      context: context,
      builder:
          (_) => _GoalPeriodDialog(
            color: Color(_colorValue),
            initialPeriod: _effectiveGoalPeriod,
            weeklyTarget: _weeklyGoalTarget,
            monthlyTarget: _monthlyGoalTarget,
          ),
    );
    if (selection == null || !mounted) return;

    setState(() {
      _goalPeriod = selection.$1;
      _weeklyGoalTarget = selection.$2;
      _monthlyGoalTarget = selection.$3;
    });
  }

  Future<void> _chooseCategories() async {
    if (_customCategories == null) {
      setState(() => _loadingCategories = true);
      try {
        final categories = await widget.loadCustomCategories();
        if (!mounted) return;
        _initialCustomCategories = categories;
        _customCategories = categories;
      } catch (_) {
        if (mounted && !_saving) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n(context).loadCategoriesError)),
          );
        }
        return;
      } finally {
        if (mounted) setState(() => _loadingCategories = false);
      }
    }
    if (_saving || ModalRoute.of(context)?.isCurrent != true) return;
    final selection = await showHabitCategoryPicker(
      context,
      selected: _categories,
      customCategories: _customCategories!,
      color: Color(_colorValue),
    );
    if (selection == null || !mounted) return;
    setState(() {
      _categories = selection.categories;
      _customCategories = selection.customCategories;
    });
  }

  void _chooseIcon() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder:
          (context) => SafeArea(
            child: GridView.count(
              shrinkWrap: true,
              crossAxisCount: 4,
              padding: const EdgeInsets.all(20),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              children: [
                for (final entry in habitIcons.entries)
                  IconButton.filledTonal(
                    tooltip: entry.key,
                    onPressed: () {
                      setState(() => _icon = entry.key);
                      Navigator.pop(context);
                    },
                    icon: Icon(entry.value),
                  ),
              ],
            ),
          ),
    );
  }

  Widget _label(String label) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      label.toUpperCase(),
      style: TextStyle(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.5,
      ),
    ),
  );

  Widget _choiceRow<T extends Enum>({
    required List<T> values,
    required T selected,
    required List<String> labels,
    required ValueChanged<T> onSelected,
  }) => SegmentedButton<T>(
    showSelectedIcon: false,
    segments: [
      for (var i = 0; i < values.length; i++)
        ButtonSegment<T>(value: values[i], label: Text(labels[i])),
    ],
    selected: {selected},
    onSelectionChanged: (selection) => onSelected(selection.first),
  );

  InputDecoration _decoration(String hint) => InputDecoration(
    hintText: hint,
    filled: true,
    fillColor: Theme.of(context).colorScheme.surface,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(
        color: Theme.of(
          context,
        ).colorScheme.onSurfaceVariant.withValues(alpha: 0.2),
      ),
    ),
  );

  TextStyle? _hintStyle(BuildContext context) => Theme.of(context)
      .textTheme
      .bodySmall
      ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
}

class _HoldToDeleteButton extends StatefulWidget {
  const _HoldToDeleteButton({required this.onHold});

  final VoidCallback? onHold;

  @override
  State<_HoldToDeleteButton> createState() => _HoldToDeleteButtonState();
}

class _HoldToDeleteButtonState extends State<_HoldToDeleteButton>
    with SingleTickerProviderStateMixin {
  static const _holdDuration = Duration(seconds: 3);
  static const _foreground = Color(0xFFFF8A8A);
  late final _progress = AnimationController(
    vsync: this,
    duration: _holdDuration,
    animationBehavior: AnimationBehavior.preserve,
  );

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  void _finishHold() {
    if (!mounted) return;
    _progress.reset();
    widget.onHold?.call();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final enabled = widget.onHold != null;
    final dangerColor =
        colors.brightness == Brightness.dark ? _foreground : colors.error;
    final color = enabled ? dangerColor : colors.onSurfaceVariant;
    return Semantics(
      excludeSemantics: true,
      button: true,
      enabled: enabled,
      label: l10n(context).deleteHabit,
      hint: l10n(context).holdToDelete,
      onLongPress:
          enabled
              ? () => _progress.forward(from: 0).then((_) => _finishHold())
              : null,
      child: Column(
        children: [
          RawGestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            gestures: {
              if (enabled)
                LongPressGestureRecognizer:
                    GestureRecognizerFactoryWithHandlers<
                      LongPressGestureRecognizer
                    >(
                      () => LongPressGestureRecognizer(duration: _holdDuration),
                      (recognizer) {
                        recognizer.onLongPressDown =
                            (_) => _progress.forward(from: 0);
                        recognizer.onLongPressCancel = _progress.reset;
                        recognizer.onLongPress = _finishHold;
                      },
                    ),
            },
            child: Material(
              color: Colors.transparent,
              shape: StadiumBorder(side: BorderSide(color: color)),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: AnimatedBuilder(
                      animation: _progress,
                      builder:
                          (context, _) => LinearProgressIndicator(
                            value: enabled ? _progress.value : 0,
                            backgroundColor: Colors.transparent,
                            color: dangerColor.withValues(alpha: 0.24),
                            borderRadius: BorderRadius.zero,
                            trackGap: 0,
                            stopIndicatorRadius: 0,
                          ),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.delete_outline, size: 18, color: color),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              l10n(context).deleteHabit,
                              textAlign: TextAlign.center,
                              style: Theme.of(
                                context,
                              ).textTheme.labelLarge?.copyWith(color: color),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            l10n(context).holdToDelete,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

const _quitGoalPeriods = [
  GoalPeriod.none,
  GoalPeriod.daily,
  GoalPeriod.weekly,
  GoalPeriod.monthly,
];

class _GoalPeriodDialog extends StatefulWidget {
  const _GoalPeriodDialog({
    required this.color,
    required this.initialPeriod,
    required this.weeklyTarget,
    required this.monthlyTarget,
  });

  final GoalPeriod initialPeriod;
  final Color color;
  final int weeklyTarget;
  final int monthlyTarget;

  @override
  State<_GoalPeriodDialog> createState() => _GoalPeriodDialogState();
}

class _GoalPeriodDialogState extends State<_GoalPeriodDialog> {
  late GoalPeriod _period;
  late final TextEditingController _weeklyController;
  late final TextEditingController _monthlyController;

  @override
  void initState() {
    super.initState();
    _period = widget.initialPeriod;
    _weeklyController = TextEditingController(text: '${widget.weeklyTarget}');
    _monthlyController = TextEditingController(text: '${widget.monthlyTarget}');
  }

  @override
  void dispose() {
    _weeklyController.dispose();
    _monthlyController.dispose();
    super.dispose();
  }

  TextEditingController get _targetController =>
      _period == GoalPeriod.weekly ? _weeklyController : _monthlyController;

  int get _maximum => _period == GoalPeriod.weekly ? 7 : 31;

  bool get _isValid {
    if (_period == GoalPeriod.none || _period == GoalPeriod.daily) return true;
    final target = int.tryParse(_targetController.text);
    return target != null && target >= 1 && target <= _maximum;
  }

  void _save() {
    if (!_isValid) return;
    Navigator.pop(context, (
      _period,
      int.tryParse(_weeklyController.text) ?? 1,
      int.tryParse(_monthlyController.text) ?? 1,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final hasTarget =
        _period == GoalPeriod.weekly || _period == GoalPeriod.monthly;
    return UnsavedChangesGuard(
      color: widget.color,
      hasUnsavedChanges:
          () =>
              _period != widget.initialPeriod ||
              _weeklyController.text != '${widget.weeklyTarget}' ||
              _monthlyController.text != '${widget.monthlyTarget}',
      onSave: _save,
      child: AlertDialog(
        title: Text(l10n(context).streakGoal),
        scrollable: true,
        content: RadioGroup<GoalPeriod>(
          groupValue: _period,
          onChanged: (value) {
            if (value != null) setState(() => _period = value);
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final period in _quitGoalPeriods)
                RadioListTile<GoalPeriod>(
                  value: period,
                  contentPadding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  title: Text(switch (period) {
                    GoalPeriod.daily => l10n(context).daily,
                    GoalPeriod.weekly => l10n(context).weekly,
                    GoalPeriod.monthly => l10n(context).monthly,
                    _ => l10n(context).none,
                  }),
                  subtitle: switch (period) {
                    GoalPeriod.daily => Text(l10n(context).meetDailyGoal),
                    GoalPeriod.weekly => Text(
                      l10n(context).weeklySuccessfulDays,
                    ),
                    GoalPeriod.monthly => Text(
                      l10n(context).monthlySuccessfulDays,
                    ),
                    _ => Text(l10n(context).noPeriodGoal),
                  },
                ),
              if (hasTarget)
                TextField(
                  key: const Key('period-goal-value'),
                  controller: _targetController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText:
                        _period == GoalPeriod.weekly
                            ? l10n(context).successfulDaysWeekLabel
                            : l10n(context).successfulDaysMonthLabel,
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.maybePop(context),
            child: Text(l10n(context).cancel),
          ),
          FilledButton(
            onPressed: _isValid ? _save : null,
            child: Text(l10n(context).save),
          ),
        ],
      ),
    );
  }
}

class _ColorOption extends StatelessWidget {
  const _ColorOption({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(15),
    child: Container(
      width: 42,
      height: 42,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        border: Border.all(
          color: selected ? color : Colors.transparent,
          width: 2,
        ),
        borderRadius: BorderRadius.circular(15),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(11),
        ),
      ),
    ),
  );
}
