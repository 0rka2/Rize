import 'package:flutter/material.dart';

import '../l10n/localized.dart';

import '../domain/habit_category.dart';
import '../theme/app_colors.dart';

typedef CategorySelection =
    ({List<HabitCategory> categories, List<HabitCategory> customCategories});

Future<CategorySelection?> showHabitCategoryPicker(
  BuildContext context, {
  required List<HabitCategory> selected,
  required List<HabitCategory> customCategories,
  required Color color,
}) => showModalBottomSheet<CategorySelection>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  enableDrag: false,
  builder:
      (_) => _CategoryPicker(
        selected: selected,
        customCategories: customCategories,
        color: color,
      ),
);

class _CategoryPicker extends StatefulWidget {
  const _CategoryPicker({
    required this.selected,
    required this.customCategories,
    required this.color,
  });

  final List<HabitCategory> selected;
  final List<HabitCategory> customCategories;
  final Color color;

  @override
  State<_CategoryPicker> createState() => _CategoryPickerState();
}

class _CategoryPickerState extends State<_CategoryPicker> {
  late final _selectedIds =
      widget.selected.map((category) => category.id).toSet();
  late final _customCategories = widget.customCategories.toList();
  bool _editing = false;

  List<HabitCategory> get _categories => [
    ...presetHabitCategories,
    ..._customCategories,
  ];

  Future<void> _createCategory() async {
    final category = await showModalBottomSheet<HabitCategory>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder:
          (_) => _CreateCategorySheet(
            existingNames:
                _categories.map((item) => item.name.toLowerCase()).toSet(),
            color: widget.color,
          ),
    );
    if (category == null || !mounted) return;
    setState(() {
      _customCategories.add(category);
      _selectedIds.add(category.id);
    });
  }

  Future<void> _deleteCategory(HabitCategory category) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(l10n(context).deleteNamedQuestion(category.name)),
            content: Text(l10n(context).removeCategoryNotice),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(l10n(context).cancel),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(l10n(context).delete),
              ),
            ],
          ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _selectedIds.remove(category.id);
      _customCategories.remove(category);
    });
  }

  @override
  Widget build(BuildContext context) => FractionallySizedBox(
    heightFactor: 0.85,
    child: SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _editing
                      ? l10n(context).editCustomCategories
                      : l10n(context).categories,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              if (_editing || _customCategories.isNotEmpty)
                TextButton(
                  onPressed: () => setState(() => _editing = !_editing),
                  child: Text(
                    _editing ? l10n(context).done : l10n(context).edit,
                  ),
                ),
              IconButton(
                tooltip: l10n(context).closeCategories,
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(child: _editing ? _customCategoryList() : _categoryChips()),
          const SizedBox(height: 12),
          FilledButton(
            style: _saveStyle(widget.color),
            onPressed:
                () => Navigator.pop(context, (
                  categories: List<HabitCategory>.unmodifiable(
                    _categories.where(
                      (category) => _selectedIds.contains(category.id),
                    ),
                  ),
                  customCategories: List<HabitCategory>.unmodifiable(
                    _customCategories,
                  ),
                )),
            child: Text(l10n(context).save),
          ),
        ],
      ),
    ),
  );

  Widget _categoryChips() => SingleChildScrollView(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n(context).pickCategories),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final category in _categories)
              FilterChip(
                key: ValueKey(category.id),
                avatar: HabitCategoryIcon(category: category),
                label: Text(categoryLabel(context, category)),
                selected: _selectedIds.contains(category.id),
                selectedColor: widget.color.withValues(alpha: 0.24),
                onSelected:
                    (selected) => setState(() {
                      if (selected) {
                        _selectedIds.add(category.id);
                      } else {
                        _selectedIds.remove(category.id);
                      }
                    }),
              ),
            ActionChip(
              avatar: const Icon(Icons.add, size: 18),
              label: Text(l10n(context).createYourOwn),
              onPressed: _createCategory,
            ),
          ],
        ),
      ],
    ),
  );

  Widget _customCategoryList() {
    if (_customCategories.isEmpty)
      return Text(l10n(context).noCustomCategories);
    return ReorderableListView(
      buildDefaultDragHandles: false,
      onReorderItem:
          (oldIndex, newIndex) => setState(() {
            _customCategories.insert(
              newIndex,
              _customCategories.removeAt(oldIndex),
            );
          }),
      children: [
        for (final (index, category) in _customCategories.indexed)
          ListTile(
            key: ValueKey(category.id),
            contentPadding: EdgeInsets.zero,
            leading: HabitCategoryIcon(category: category),
            title: Text(category.name),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: l10n(context).deleteNamed(category.name),
                  onPressed: () => _deleteCategory(category),
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
                ReorderableDragStartListener(
                  index: index,
                  child: Tooltip(
                    message: l10n(context).reorderNamed(category.name),
                    child: const ColoredBox(
                      color: Colors.transparent,
                      child: SizedBox.square(
                        dimension: 48,
                        child: Icon(Icons.drag_handle_rounded),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _CreateCategorySheet extends StatefulWidget {
  const _CreateCategorySheet({
    required this.existingNames,
    required this.color,
  });

  final Set<String> existingNames;
  final Color color;

  @override
  State<_CreateCategorySheet> createState() => _CreateCategorySheetState();
}

class _CreateCategorySheetState extends State<_CreateCategorySheet> {
  Map<String, String> get _emojis => {
    '🏷️': l10n(context).emojiLabel,
    '🎨': l10n(context).art,
    '💰': l10n(context).emojiMoney,
    '💪': l10n(context).emojiStrength,
    '❤️': l10n(context).emojiHeart,
    '🥗': l10n(context).emojiSalad,
    '🤝': l10n(context).emojiHandshake,
    '📚': l10n(context).emojiBooks,
    '💼': l10n(context).emojiBriefcase,
    '☀️': l10n(context).emojiSun,
    '🌙': l10n(context).emojiMoon,
    '🌱': l10n(context).emojiSeedling,
    '🧘': l10n(context).emojiMeditation,
    '🏃': l10n(context).emojiRunning,
    '🚲': l10n(context).emojiBicycle,
    '💧': l10n(context).emojiWater,
    '🎵': l10n(context).emojiMusic,
    '🏠': l10n(context).emojiHome,
    '🐾': l10n(context).emojiPawPrints,
    '🧹': l10n(context).emojiBroom,
    '✈️': l10n(context).emojiAirplane,
    '🎯': l10n(context).emojiTarget,
    '✨': l10n(context).emojiSparkles,
    '😊': l10n(context).emojiSmile,
  };

  String _name = '';
  String _emoji = '🏷️';

  Future<void> _chooseEmoji() async {
    final emoji = await showDialog<String>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(l10n(context).chooseEmoji),
            scrollable: true,
            content: Wrap(
              children: [
                for (final entry in _emojis.entries)
                  IconButton(
                    tooltip: entry.value,
                    isSelected: entry.key == _emoji,
                    onPressed: () => Navigator.pop(context, entry.key),
                    icon: Text(entry.key, style: const TextStyle(fontSize: 22)),
                  ),
              ],
            ),
          ),
    );
    if (emoji != null && mounted) setState(() => _emoji = emoji);
  }

  @override
  Widget build(BuildContext context) {
    final duplicate = widget.existingNames.contains(_name.toLowerCase());
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n(context).createCategory,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(l10n(context).pickEmojiAndName),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  IconButton.filledTonal(
                    tooltip: l10n(context).chooseEmoji,
                    onPressed: _chooseEmoji,
                    icon: Text(_emoji, style: const TextStyle(fontSize: 22)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const Key('category-name'),
                      maxLength: 40,
                      textCapitalization: TextCapitalization.sentences,
                      onChanged:
                          (value) => setState(() => _name = value.trim()),
                      decoration: InputDecoration(
                        border: const OutlineInputBorder(),
                        labelText: l10n(context).categoryName,
                        counterText: '',
                        errorText:
                            duplicate ? l10n(context).duplicateCategory : null,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  IconButton(
                    tooltip: l10n(context).backToCategories,
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      style: _saveStyle(widget.color),
                      onPressed:
                          _name.isEmpty || duplicate
                              ? null
                              : () {
                                Navigator.pop<HabitCategory>(context, (
                                  id:
                                      'custom:${DateTime.now().microsecondsSinceEpoch}',
                                  name: _name,
                                  emoji: _emoji,
                                ));
                              },
                      child: Text(l10n(context).save),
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

class HabitCategoryIcon extends StatelessWidget {
  const HabitCategoryIcon({required this.category, super.key});

  static const _presetIcons = <String, IconData>{
    'art': Icons.palette_outlined,
    'finances': Icons.payments_outlined,
    'fitness': Icons.directions_bike_outlined,
    'health': Icons.favorite_border_rounded,
    'nutrition': Icons.restaurant_outlined,
    'social': Icons.people_outline_rounded,
    'study': Icons.school_outlined,
    'work': Icons.work_outline_rounded,
    'other': Icons.diamond_outlined,
    'morning': Icons.wb_twilight_rounded,
    'day': Icons.light_mode_outlined,
    'evening': Icons.bedtime_outlined,
  };

  final HabitCategory category;

  @override
  Widget build(BuildContext context) {
    final emoji = category.emoji;
    return ExcludeSemantics(
      child:
          emoji == null
              ? Icon(_presetIcons[category.id], size: 18)
              : Text(emoji, style: const TextStyle(fontSize: 16)),
    );
  }
}

ButtonStyle _saveStyle(Color color) => FilledButton.styleFrom(
  backgroundColor: color,
  foregroundColor:
      ThemeData.estimateBrightnessForColor(color) == Brightness.dark
          ? AppColors.offWhite
          : AppColors.carbon,
  minimumSize: const Size.fromHeight(50),
);
