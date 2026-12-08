import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/habit.dart';
import '../domain/habit_category.dart';
import '../l10n/localized.dart';
import 'habit_category_picker.dart';
import 'habit_icons.dart';
import 'habit_reminders_screen.dart';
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
  late List<HabitReminder> _reminders;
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
        !listEquals(_reminders, widget.habit?.reminders ?? const []) ||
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
    _reminders = habit?.reminders ?? const [];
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
        reminders: _reminders,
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
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final strings = l10n(context);
    final isEditing = widget.habit != null;

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        backgroundColor: theme.scaffoldBackgroundColor,
        title: ValueListenableBuilder<TextEditingValue>(
          valueListenable: _nameController,
          builder: (context, value, _) {
            final name = value.text.trim();
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(habitIcon(_icon), color: _habitIconColor, size: 24),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    name.isNotEmpty
                        ? name
                        : isEditing
                        ? strings.editHabitTitle
                        : strings.newHabit,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
        leading: IconButton(
          tooltip: strings.close,
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.close_rounded),
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 600),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    children: [
                      _habitFields(),
                      const SizedBox(height: 16),
                      _trackingSettings(),
                      const SizedBox(height: 16),
                      _scheduleSettings(),
                      if (isEditing && widget.onDelete != null) ...[
                        const SizedBox(height: 16),
                        _HoldToDeleteButton(
                          onHold: _saving ? null : _deleteHabit,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.surface,
                border: Border(top: _outline),
              ),
              child: SafeArea(
                top: false,
                minimum: const EdgeInsets.only(bottom: 8),
                child: Center(
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_saveError case final error?)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Text(
                                error,
                                textAlign: TextAlign.center,
                                style: TextStyle(color: colors.onSurface),
                              ),
                            ),
                          FilledButton(
                            onPressed: _saving ? null : _save,
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(50),
                            ),
                            child: Text(
                              _saving
                                  ? strings.saving
                                  : isEditing
                                  ? strings.saveChanges
                                  : strings.saveHabit,
                            ),
                          ),
                        ],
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
  }

  Color get _habitIconColor => Color.alphaBlend(
    Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.30),
    Color(_colorValue),
  );

  Widget _habitFields() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final strings = l10n(context);
    final accent = Color(_colorValue);
    final dividerSide = BorderSide(
      color: colors.onSurface.withValues(alpha: 0.32),
      width: 1.5,
    );
    final focusFill = WidgetStateColor.resolveWith(
      (states) =>
          states.contains(WidgetState.focused)
              ? colors.primary.withValues(alpha: 0.12)
              : Colors.transparent,
    );

    InputDecoration fieldDecoration(String label, {bool isName = false}) =>
        InputDecoration(
          labelText: label,
          labelStyle:
              isName
                  ? theme.textTheme.titleMedium?.copyWith(
                    color: colors.onSurface,
                    fontWeight: FontWeight.w600,
                  )
                  : theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurface,
                  ),
          counterText: '',
          isDense: true,
          filled: true,
          fillColor: focusFill,
          constraints: const BoxConstraints(minHeight: 48),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: dividerSide,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: dividerSide,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: colors.primary, width: 1.5),
          ),
        );

    return _card(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
          child: Row(
            children: [
              _habitIconEditor(),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  children: [
                    TextField(
                      key: const Key('habit-name'),
                      controller: _nameController,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.next,
                      maxLength: 60,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      decoration: fieldDecoration(
                        strings.habitName,
                        isName: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      key: const Key('habit-description'),
                      controller: _descriptionController,
                      textCapitalization: TextCapitalization.sentences,
                      maxLength: 120,
                      decoration: fieldDecoration(strings.descriptionOptional),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        ListTile(
          key: const Key('habit-color'),
          minTileHeight: 64,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16),
          title: Text(
            strings.color,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 28,
                decoration: ShapeDecoration(
                  color: accent,
                  shape: StadiumBorder(side: _outline),
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                color: colors.onSurfaceVariant,
                size: 24,
              ),
            ],
          ),
          onTap: _chooseColor,
        ),
      ],
    );
  }

  Widget _habitIconEditor() {
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      width: 72,
      height: 78,
      child: Stack(
        children: [
          PositionedDirectional(
            start: 0,
            top: 7,
            child: Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: Color(_colorValue).withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Icon(habitIcon(_icon), size: 32, color: _habitIconColor),
            ),
          ),
          PositionedDirectional(
            end: 0,
            bottom: 0,
            child: IconButton(
              tooltip: l10n(context).changeIcon,
              onPressed: _chooseIcon,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 48, height: 48),
              icon: Container(
                width: 28,
                height: 28,
                decoration: ShapeDecoration(
                  color: colors.surface,
                  shape: CircleBorder(
                    side: BorderSide(
                      color: colors.onSurface.withValues(alpha: 0.32),
                    ),
                  ),
                ),
                child: Icon(
                  Icons.edit_outlined,
                  color: colors.onSurface,
                  size: 16,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _trackingSettings() {
    final strings = l10n(context);
    final isQuit = _type == HabitType.quit;

    return _card(
      padding: const EdgeInsets.all(16),
      children: [
        _label(strings.habitType),
        _choiceRow<HabitType>(
          values: HabitType.values,
          selected: _type,
          labels: [strings.buildHabit, strings.quitHabit],
          onSelected: (value) => setState(() => _type = value),
        ),
        const SizedBox(height: 8),
        Text(
          _type == HabitType.build
              ? strings.markCompletedDays
              : _trackingMode == TrackingMode.yesNo
              ? strings.slipFreeSuccess
              : strings.underLimitSuccess,
          style: _hintStyle(context),
        ),
        const SizedBox(height: 24),
        _label(strings.tracking),
        _choiceRow<TrackingMode>(
          values: TrackingMode.values,
          selected: _trackingMode,
          labels: [strings.yesNo, strings.count, strings.measure],
          onSelected: (value) => setState(() => _trackingMode = value),
        ),
        const SizedBox(height: 8),
        Text(_trackingDescription, style: _hintStyle(context)),
        if (_trackingMode == TrackingMode.measure) ...[
          const SizedBox(height: 20),
          _label(strings.unit),
          TextField(
            key: const Key('habit-unit'),
            controller: _unitController,
            textCapitalization: TextCapitalization.sentences,
            maxLength: 20,
            decoration: _decoration(
              strings.unitExamples,
            ).copyWith(counterText: ''),
          ),
          const SizedBox(height: 14),
        ],
        if (_trackingMode == TrackingMode.count) ...[
          const SizedBox(height: 20),
          _label(isQuit ? strings.dailyLimit : strings.dailyGoal),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('habit-goal'),
                  controller: _dailyAmountController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: _decoration(
                    isQuit ? strings.zeroPerDay : strings.onePerDay,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip:
                    isQuit
                        ? strings.decreaseDailyLimit
                        : strings.decreaseDailyGoal,
                onPressed: () => _adjustDailyGoal(-1),
                icon: const Icon(Icons.remove),
              ),
              IconButton(
                tooltip:
                    isQuit
                        ? strings.increaseDailyLimit
                        : strings.increaseDailyGoal,
                onPressed: () => _adjustDailyGoal(1),
                icon: const Icon(Icons.add),
              ),
            ],
          ),
        ],
        if (_trackingMode == TrackingMode.measure) ...[
          _label(isQuit ? strings.dailyLimit : strings.dailyGoal),
          TextField(
            key: const Key('habit-goal'),
            controller: _dailyAmountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
            ],
            decoration: _decoration(isQuit ? strings.limit : strings.goal),
          ),
        ],
        if (isQuit && _trackingMode != TrackingMode.yesNo) ...[
          const SizedBox(height: 8),
          Text(strings.stayBelowAmount, style: _hintStyle(context)),
        ],
        if (_trackingMode == TrackingMode.count ||
            _trackingMode == TrackingMode.measure) ...[
          const SizedBox(height: 20),
          _label(strings.onTap),
          _choiceRow<TapAction>(
            values: TapAction.values,
            selected: _tapAction,
            labels: [strings.addOne, strings.enterTotal],
            onSelected: (value) => setState(() => _tapAction = value),
          ),
          const SizedBox(height: 8),
          Text(switch (_tapAction) {
            TapAction.addOne when isQuit => strings.quickAddLimitHelp,
            TapAction.addOne => strings.quickAddGoalHelp,
            TapAction.enterTotal => strings.totalEditorHelp,
          }, style: _hintStyle(context)),
        ],
      ],
    );
  }

  Widget _scheduleSettings() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final strings = l10n(context);
    final isBuild = _type == HabitType.build;

    Widget leading(IconData icon) => Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Icon(icon, size: 20, color: colors.onSurface),
    );

    final chevron = Icon(
      Icons.chevron_right_rounded,
      color: colors.onSurfaceVariant,
      size: 18,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _card(
          children: [
            ListTile(
              key: const Key('streak-goal-selector'),
              leading: leading(
                isBuild ? Icons.event_repeat_outlined : Icons.flag_outlined,
              ),
              title: Text(isBuild ? strings.repeat : strings.streakGoal),
              subtitle: Text(_goalPeriodLabel),
              trailing: chevron,
              onTap: _chooseGoalPeriod,
            ),
          ],
        ),
        const SizedBox(height: 12),
        HabitReminderTile(reminders: _reminders, onTap: _chooseReminders),
        const SizedBox(height: 12),
        _card(
          children: [
            ListTile(
              key: const Key('habit-categories'),
              leading: leading(Icons.category_outlined),
              title: Text(strings.categories),
              subtitle:
                  _categories.isEmpty
                      ? Text(strings.none)
                      : Padding(
                        padding: const EdgeInsets.only(top: 4, bottom: 4),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            for (final category in _categories)
                              Chip(
                                avatar: HabitCategoryIcon(category: category),
                                iconTheme: IconThemeData(
                                  color: colors.onSurfaceVariant,
                                ),
                                label: Text(
                                  categoryLabel(context, category),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                backgroundColor: colors.onSurface.withValues(
                                  alpha: 0.06,
                                ),
                                materialTapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                                shape: const StadiumBorder(),
                                side: BorderSide.none,
                              ),
                          ],
                        ),
                      ),
              trailing:
                  _loadingCategories
                      ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                      : chevron,
              onTap: _loadingCategories ? null : _chooseCategories,
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _chooseReminders() async {
    final reminders = await Navigator.of(context).push<List<HabitReminder>>(
      MaterialPageRoute(
        builder:
            (_) => HabitRemindersScreen(
              habitName: _nameController.text.trim(),
              reminders: _reminders,
              color: Color(_colorValue),
            ),
      ),
    );
    if (mounted && reminders != null) setState(() => _reminders = reminders);
  }

  BorderSide get _outline => BorderSide(
    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.12),
  );

  Widget _card({
    required List<Widget> children,
    EdgeInsetsGeometry padding = EdgeInsets.zero,
  }) => Card(
    color: Theme.of(context).colorScheme.surface,
    margin: EdgeInsets.zero,
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: _outline,
    ),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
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

  Future<void> _chooseIcon() async {
    final accent = Color(_colorValue);
    final selection = await _showPicker<String>(
      title: l10n(context).changeIcon,
      initial: _icon,
      buildOptions: (context, selected, select) {
        final colors = Theme.of(context).colorScheme;
        return Wrap(
          alignment: WrapAlignment.center,
          spacing: 4,
          runSpacing: 4,
          children: [
            for (final entry in habitIcons.entries)
              IconButton(
                tooltip: entry.key,
                isSelected: entry.key == selected,
                style: IconButton.styleFrom(
                  minimumSize: const Size.square(48),
                  foregroundColor: colors.onSurface,
                  backgroundColor:
                      entry.key == selected
                          ? accent.withValues(alpha: 0.22)
                          : colors.onSurface.withValues(alpha: 0.06),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  side:
                      entry.key == selected
                          ? BorderSide(color: accent, width: 2)
                          : null,
                ),
                onPressed: () => select(entry.key),
                icon: Icon(entry.value),
              ),
          ],
        );
      },
    );
    if (selection == null || !mounted) return;
    setState(() => _icon = selection);
  }

  Future<void> _chooseColor() async {
    final selection = await _showPicker<Color>(
      title: l10n(context).color,
      initial: Color(_colorValue),
      buildOptions:
          (context, selected, select) => Wrap(
            alignment: WrapAlignment.center,
            spacing: 2,
            runSpacing: 2,
            children: [
              for (final color in _colors)
                _ColorOption(
                  color: color,
                  selected: selected == color,
                  onTap: () => select(color),
                ),
            ],
          ),
    );
    if (selection == null || !mounted) return;
    setState(() => _colorValue = selection.toARGB32());
  }

  Future<T?> _showPicker<T>({
    required String title,
    required T initial,
    required Widget Function(BuildContext, T, ValueChanged<T>) buildOptions,
  }) {
    FocusScope.of(context).unfocus();
    var selected = initial;
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      constraints: const BoxConstraints(maxWidth: 600),
      builder:
          (context) => StatefulBuilder(
            builder:
                (context, setSheetState) => SafeArea(
                  top: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ListTile(
                        title: Text(
                          title,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        trailing: IconButton(
                          tooltip: l10n(context).close,
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ),
                      Flexible(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                          child: buildOptions(
                            context,
                            selected,
                            (value) => setSheetState(() => selected = value),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        child: FilledButton(
                          onPressed: () => Navigator.pop(context, selected),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                          ),
                          child: Text(l10n(context).done),
                        ),
                      ),
                    ],
                  ),
                ),
          ),
    );
  }

  Widget _label(String label) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      label.toUpperCase(),
      semanticsLabel: label,
      style: Theme.of(context).textTheme.labelLarge?.copyWith(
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
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return SegmentedButton<T>(
      expandedInsets: EdgeInsets.zero,
      showSelectedIcon: false,
      segments: [
        for (var i = 0; i < values.length; i++)
          ButtonSegment<T>(
            value: values[i],
            label: Text(labels[i], textAlign: TextAlign.center),
          ),
      ],
      selected: {selected},
      onSelectionChanged: (selection) => onSelected(selection.first),
      style: SegmentedButton.styleFrom(
        foregroundColor: colors.onSurfaceVariant,
        selectedForegroundColor: colors.onSurface,
        selectedBackgroundColor: Color.alphaBlend(
          colors.primary.withValues(alpha: 0.20),
          colors.surface,
        ),
        side: _outline,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: theme.textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  InputDecoration _decoration(String hint) {
    final colors = Theme.of(context).colorScheme;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: _outline,
    );
    return InputDecoration(
      hintText: hint,
      filled: true,
      fillColor: Theme.of(context).scaffoldBackgroundColor,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: BorderSide(color: colors.primary, width: 2),
      ),
    );
  }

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
  Widget build(BuildContext context) {
    final hex = (color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0');
    return Semantics(
      button: true,
      selected: selected,
      child: Tooltip(
        message: '#${hex.toUpperCase()}',
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            width: 48,
            height: 48,
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              border: Border.all(
                color: selected ? color : Colors.transparent,
                width: 2,
              ),
              borderRadius: BorderRadius.circular(14),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(9),
              ),
              child:
                  selected
                      ? Icon(
                        Icons.check_rounded,
                        size: 18,
                        color:
                            color.computeLuminance() > 0.179
                                ? Colors.black
                                : Colors.white,
                      )
                      : null,
            ),
          ),
        ),
      ),
    );
  }
}
