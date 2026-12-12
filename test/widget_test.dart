import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

import 'package:rize/data/habit_repository.dart';
import 'package:rize/domain/habit.dart';
import 'package:rize/domain/habit_category.dart';
import 'package:rize/l10n/app_language.dart';
import 'package:rize/l10n/generated/app_localizations.dart';
import 'package:rize/main.dart';
import 'package:rize/presentation/add_habit_screen.dart';
import 'package:rize/presentation/habit_heatmap.dart';
import 'package:rize/presentation/habit_detail_screen.dart';
import 'package:rize/presentation/habit_trend.dart';
import 'package:rize/presentation/home_screen.dart';
import 'package:rize/presentation/recent_habits_table.dart';
import 'package:rize/presentation/settings_screen.dart';
import 'package:rize/presentation/today_timeline.dart';
import 'package:rize/theme/app_colors.dart';

class _MemoryHabitRepository extends HabitRepository {
  List<Habit> habits = [];
  List<HabitCategory> customCategories = [];
  final Map<String, String> notes = {};
  final Map<String, String> noteImages = {};
  bool failSavingNotes = false;
  bool failSavingHabits = false;
  Duration saveDelay = Duration.zero;
  String? savedThemeMode;
  String? savedLanguage;
  bool failSavingLanguage = false;
  bool welcomeSeen = false;

  @override
  Future<void> saveThemeMode(String mode) async => savedThemeMode = mode;

  @override
  Future<String?> loadLanguage() async => savedLanguage;

  @override
  Future<void> saveLanguage(String language) async {
    if (failSavingLanguage) throw StateError('Unable to save language');
    savedLanguage = language;
  }

  @override
  Future<bool> loadWelcomeSeen() async => welcomeSeen;

  @override
  Future<void> saveWelcomeSeen() async => welcomeSeen = true;

  @override
  Future<List<Habit>> loadHabits() async => habits;

  @override
  Future<List<HabitCategory>> loadCustomCategories() async => customCategories;

  @override
  Future<void> saveHabits(
    List<Habit> habits, {
    List<Habit>? previousHabits,
    List<HabitCategory>? customCategories,
    ({String habitId, DateTime day, String content})? note,
  }) async {
    if (saveDelay != Duration.zero) await Future<void>.delayed(saveDelay);
    if (failSavingHabits) throw StateError('Unable to save habits');
    if (note != null) await saveNote(note.habitId, note.day, note.content);
    this.habits = habits;
    if (customCategories != null) this.customCategories = customCategories;
  }

  @override
  Future<Map<String, String>> loadNotes(String habitId) async => notes;

  @override
  Future<Map<String, String>> loadNoteImages(String habitId) async =>
      noteImages;

  @override
  Future<String?> saveNote(
    String habitId,
    DateTime day,
    String content, {
    Uint8List? imageBytes,
    String? imageExtension,
    bool removeImage = false,
  }) async {
    if (failSavingNotes) throw StateError('Unable to save note');
    final key = dayKey(day);
    if (content.isEmpty) {
      notes.remove(key);
    } else {
      notes[key] = content;
    }
    if (removeImage) noteImages.remove(key);
    return noteImages[key];
  }
}

Finder _timelineDate(DateTime day) =>
    find.byKey(ValueKey('today-date-${dayKey(day)}'));

Finder _viewMenuItem(String label) => find.ancestor(
  of: find.text(label),
  matching: find.byWidgetPredicate((widget) => widget is CheckedPopupMenuItem),
);

double? _timelineProgress(WidgetTester tester, DateTime day) =>
    tester
        .widget<CircularProgressIndicator>(
          find.descendant(
            of: _timelineDate(day),
            matching: find.byType(CircularProgressIndicator),
          ),
        )
        .value;

Future<void> _selectEarlierTimelineDate(
  WidgetTester tester,
  DateTime day,
) async {
  final date = _timelineDate(day).hitTestable();
  for (var swipes = 0; swipes < 4 && date.evaluate().isEmpty; swipes++) {
    await tester.drag(
      find.byKey(const Key('today-week-timeline')),
      const Offset(650, 0),
    );
    await tester.pumpAndSettle();
  }
  await tester.tap(date);
  await tester.pumpAndSettle();
}

Future<void> _openHabitCategories(WidgetTester tester) async {
  final row = find.byKey(const Key('habit-categories'));
  await tester.scrollUntilVisible(
    row.hitTestable(),
    250,
    scrollable: _habitEditorScroll(),
  );
  await _tapCategoryControl(tester, row);
}

Future<void> _tapCategoryControl(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _habitEditorScroll() =>
    find
        .descendant(
          of: find.byType(AddHabitScreen),
          matching: find.byType(Scrollable),
        )
        .first;

Future<void> _openDeleteHabitDialog(WidgetTester tester) async {
  final button = find.text('Delete habit');
  await tester.scrollUntilVisible(
    button.hitTestable(),
    250,
    scrollable: _habitEditorScroll(),
  );
  await tester.pumpAndSettle();
  final gesture = await tester.startGesture(tester.getCenter(button));
  await tester.pump(const Duration(milliseconds: 2999));
  expect(find.byType(AlertDialog), findsNothing);
  await tester.pump(const Duration(milliseconds: 1));
  await gesture.up();
  await tester.pumpAndSettle();
  expect(find.byType(AlertDialog), findsOneWidget);
}

Future<void> _confirmDeleteHabit(WidgetTester tester) => _tapCategoryControl(
  tester,
  find.descendant(
    of: find.byType(AlertDialog),
    matching: find.widgetWithText(FilledButton, 'Delete permanently'),
  ),
);

Finder _overallCompletion(DateTime day, String completion) {
  final date = const DefaultMaterialLocalizations().formatFullDate(day);
  return find.byWidgetPredicate(
    (widget) =>
        widget is Semantics && widget.properties.label == '$date, $completion',
  );
}

void _setCategoryTestViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(420, 850);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _scrollToHabitDetail(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target.hitTestable(),
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

Future<void> _pumpTrend(
  WidgetTester tester,
  Habit habit,
  DateTime today,
) async {
  await tester.binding.setSurfaceSize(const Size(320, 840));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(
        body: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: SingleChildScrollView(
              child: HabitTrend(habit: habit, today: today),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('notification actions use the habit tracking settings', (
    tester,
  ) async {
    const channel = MethodChannel('rize/habit_notifications');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final today = DateUtils.dateOnly(DateTime.now());
    const reminders = [(minuteOfDay: 480, weekdays: repeatAllDays)];
    final repository =
        _MemoryHabitRepository()
          ..habits = [
            const Habit(
              id: 'count',
              name: 'Read',
              target: 4,
              reminders: reminders,
            ),
            const Habit(
              id: 'measure',
              name: 'Run',
              trackingMode: TrackingMode.measure,
              tapAction: TapAction.enterTotal,
              reminders: reminders,
            ),
          ];
    Map<String, String> action(String kind, String id) => {
      'action': kind,
      'habitId': id,
      'day': dayKey(today),
      'trigger': '1',
    };
    final pending = [action('log', 'count')];
    messenger.setMockMethodCallHandler(channel, (call) async {
      return call.method == 'takeReminderAction' && pending.isNotEmpty
          ? pending.removeAt(0)
          : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    _setCategoryTestViewport(tester);
    await tester.pumpWidget(RizeApp(repository: repository));
    await tester.pumpAndSettle();
    expect(repository.habits.first.countOn(today), 1);

    Future<void> notify(Map<String, String> data) async {
      pending.add(data);
      await messenger.handlePlatformMessage(
        channel.name,
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('reminderActionAvailable'),
        ),
        (_) {},
      );
      await tester.pumpAndSettle();
    }

    await notify(action('complete', 'count'));
    expect(repository.habits.first.countOn(today), 4);
    final completion = repository.habits.first.completionTimeOn(today);
    expect(completion, isNotNull);
    await notify(action('complete', 'count'));
    expect(repository.habits.first.completionTimeOn(today), completion);
    await notify(action('log', 'measure'));
    expect(find.byKey(const Key('tracking-count')), findsOneWidget);
    expect(repository.habits.last.countOn(today), 0);
  });

  testWidgets('habit reminder changes are saved and can be removed', (
    tester,
  ) async {
    const channel = MethodChannel('rize/habit_notifications');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var scheduledHabits = <dynamic>[];
    var notificationsAllowed = false;
    var exactAlarmsAllowed = false;
    const exactAlarmsOff =
        'Reminders are off. Allow Alarms & reminders in Android settings to receive them at the selected time.';
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'sync') {
        final schedule =
            jsonDecode(call.arguments as String) as Map<String, dynamic>;
        scheduledHabits = schedule['habits'] as List<dynamic>;
      }
      if (call.method == 'permissions') {
        return {
          'notifications': notificationsAllowed,
          'exactAlarms': exactAlarmsAllowed,
        };
      }
      if (call.method == 'requestNotificationPermission') {
        notificationsAllowed = true;
        return true;
      }
      if (call.method == 'openExactAlarmSettings') {
        exactAlarmsAllowed = true;
        return true;
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    _setCategoryTestViewport(tester);
    final repository = _MemoryHabitRepository();
    await tester.pumpWidget(RizeApp(repository: repository));
    await tester.pumpAndSettle();

    Future<void> tap(Finder finder) => _tapCategoryControl(tester, finder);

    await tap(find.byTooltip('Add habit'));
    await tester.enterText(find.byKey(const Key('habit-name')), 'Read');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    final reminderTile = find.widgetWithText(ListTile, 'Reminders');
    await tester.scrollUntilVisible(
      reminderTile,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tap(reminderTile);
    await tap(find.text('Add reminder'));
    expect(find.text('Repeat on'), findsOneWidget);
    expect(find.text('Time'), findsOneWidget);
    final originalSize = tester.view.physicalSize;
    tester.view.physicalSize = const Size(320, 700);
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byTooltip('Monday')).height, 52);
    expect(
      tester.getCenter(find.byTooltip('Sunday')).dy,
      greaterThan(tester.getCenter(find.byTooltip('Monday')).dy),
    );
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = originalSize;
    await tester.pumpAndSettle();
    await tap(find.byTooltip('Monday'));
    await tap(find.text('Save reminder'));
    await tap(find.text('Preview notification'));
    expect(find.text('Time for your habit.'), findsOneWidget);
    await tap(find.text('Close preview'));
    await tap(find.text('Done'));
    expect(repository.habits, isEmpty);
    await _openHabitCategories(tester);
    await tap(find.widgetWithText(FilterChip, 'Art'));
    await tap(find.text('Save'));
    await tap(find.text('Save habit'));
    expect(notificationsAllowed, isTrue);
    expect(find.text(exactAlarmsOff), findsOneWidget);
    await tap(find.text('Cancel'));
    expect(exactAlarmsAllowed, isFalse);
    expect(repository.habits.single.reminders, [
      (minuteOfDay: 480, weekdays: repeatAllDays & ~1),
    ]);
    expect(scheduledHabits.single['skipDate'], isEmpty);
    await tap(find.byTooltip('Track today'));
    expect(scheduledHabits.single['skipDate'], dayKey(DateTime.now()));

    await tap(find.text('Read'));
    final alarmChip = find.widgetWithText(Chip, '8:00 AM');
    final categoryChip = find.widgetWithText(Chip, 'Art');
    expect(alarmChip, findsOneWidget);
    expect(
      tester.getTopLeft(alarmChip).dx,
      lessThan(tester.getTopLeft(categoryChip).dx),
    );
    await tap(find.byTooltip('Edit habit'));
    await tester.scrollUntilVisible(
      reminderTile,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tap(reminderTile);
    expect(find.text(exactAlarmsOff), findsOneWidget);
    expect(find.text('Reminders need permission'), findsOneWidget);
    tester.view.physicalSize = const Size(320, 700);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Settings').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tap(find.text('Settings'));
    tester.view.physicalSize = originalSize;
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    await tester.pumpAndSettle();
    expect(exactAlarmsAllowed, isTrue);
    await tap(find.textContaining('Tue, Wed'));
    await tap(find.text('Remove reminder'));
    await tap(find.text('Done'));
    await tap(find.text('Save changes'));
    expect(repository.habits.single.reminders, isEmpty);
    expect(scheduledHabits, isEmpty);
    expect(alarmChip, findsNothing);
    expect(categoryChip, findsOneWidget);
  });

  testWidgets(
    'Language applies in place, persists, and can follow the device',
    (tester) async {
      _setCategoryTestViewport(tester);
      final dispatcher = tester.binding.platformDispatcher;
      dispatcher.localesTestValue = const [Locale('it'), Locale('de', 'DE')];
      addTearDown(dispatcher.clearLocalesTestValue);
      final repository = _MemoryHabitRepository();
      await tester.pumpWidget(RizeApp(repository: repository));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(NavigationDestination, 'Einstellungen'),
      );
      await tester.pumpAndSettle();

      Finder languageTile(String label) => find.widgetWithText(ListTile, label);
      Future<void> openLanguagePage(String title) async {
        await tester.tap(languageTile(title));
        await tester.pumpAndSettle();
        expect(find.widgetWithText(AppBar, title), findsOneWidget);
      }

      Future<void> choose(String choice) async {
        await tester.tap(languageTile(choice));
        await tester.pumpAndSettle();
      }

      await openLanguagePage('Sprache');
      expect(
        tester
            .widgetList<ListTile>(find.byType(ListTile))
            .map((option) => (option.title as Text).data),
        [
          'Systemstandard',
          'Deutsch',
          'English',
          'Español',
          'Русский',
          '한국어',
          '日本語',
        ],
      );
      expect(
        tester.widget<ListTile>(languageTile('Systemstandard')).selected,
        isTrue,
      );
      await choose('Español');
      expect(repository.savedLanguage, 'es');
      expect(find.widgetWithText(AppBar, 'Idioma'), findsOneWidget);
      expect(tester.widget<ListTile>(languageTile('Español')).selected, isTrue);

      repository.failSavingLanguage = true;
      await choose('English');
      expect(repository.savedLanguage, 'es');
      expect(tester.widget<ListTile>(languageTile('Español')).selected, isTrue);
      expect(
        find.text('No se pudo guardar el idioma. Inténtalo de nuevo.'),
        findsOneWidget,
      );
      repository.failSavingLanguage = false;

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen).hitTestable(), findsOneWidget);
      expect(
        find.descendant(
          of: languageTile('Idioma'),
          matching: find.text('Español'),
        ),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        RizeApp(
          repository: repository,
          initialLanguage: AppLanguage.fromCode(
            await repository.loadLanguage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(NavigationDestination, 'Hábitos'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(NavigationDestination, 'Ajustes'));
      await tester.pumpAndSettle();
      await openLanguagePage('Idioma');
      await choose('Predeterminado del sistema');
      expect(repository.savedLanguage, 'system');
      expect(find.widgetWithText(AppBar, 'Sprache'), findsOneWidget);
      expect(
        tester.widget<ListTile>(languageTile('Systemstandard')).selected,
        isTrue,
      );
      dispatcher.localesTestValue = const [Locale('it')];
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Language'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(languageTile('Language'), findsOneWidget);
    },
  );

  testWidgets(
    'All six languages render habits and calendars on a narrow screen',
    (tester) async {
      tester.view.physicalSize = const Size(360, 760);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final repository =
          _MemoryHabitRepository()
            ..habits = [
              Habit(
                id: 'localized-habit',
                name: 'Read Jane Austen',
                unit: 'chapters',
                trackingMode: TrackingMode.measure,
                startDate: DateTime.now(),
                categories: [
                  presetHabitCategories.first,
                  (id: 'custom:1', name: 'My own category', emoji: '📖'),
                ],
              ),
            ];
      for (final language in AppLanguage.values.where(
        (value) => value.locale != null,
      )) {
        await tester.pumpWidget(
          RizeApp(
            key: ValueKey(language),
            repository: repository,
            initialLanguage: language,
          ),
        );
        await tester.pumpAndSettle();
        final home = tester.element(find.byType(HomeScreen));
        expect(Localizations.localeOf(home), language.locale);
        final strings = AppLocalizations.of(home);
        expect(find.textContaining('chapters'), findsWidgets);
        await tester.tap(find.text('Read Jane Austen').first);
        await tester.pumpAndSettle();
        expect(find.text(strings.habitDetail), findsOneWidget);
        expect(find.text(strings.art), findsOneWidget);
        expect(find.text('My own category'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: language.nativeName);
      }
    },
  );

  testWidgets(
    'German tracking accepts a comma decimal and keeps the custom unit',
    (tester) async {
      _setCategoryTestViewport(tester);
      final repository =
          _MemoryHabitRepository()
            ..habits = [
              Habit(
                id: 'measured',
                name: 'Read Jane Austen',
                unit: 'chapters',
                trackingMode: TrackingMode.measure,
                tapAction: TapAction.enterTotal,
                startDate: DateTime.now(),
              ),
            ];
      await tester.pumpWidget(
        RizeApp(repository: repository, initialLanguage: AppLanguage.german),
      );
      await tester.pumpAndSettle();
      final strings = AppLocalizations.of(
        tester.element(find.byType(HomeScreen)),
      );
      await tester.tap(find.byTooltip(strings.trackToday));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('tracking-count')), '1,5');
      expect(find.text('1,5'), findsOneWidget);
      await tester.tap(find.byKey(const Key('tracking-save')));
      await tester.pumpAndSettle();
      expect(repository.habits.single.countOn(DateTime.now()), 1.5);
      expect(repository.habits.single.unit, 'chapters');
    },
  );

  testWidgets('Settings shows placeholders and saves the app theme', (
    tester,
  ) async {
    _setCategoryTestViewport(tester);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final repository = _MemoryHabitRepository();
    await tester.pumpWidget(RizeApp(repository: repository));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(NavigationDestination, 'Settings'));
    await tester.pumpAndSettle();

    final settings = find.byType(SettingsScreen);
    expect(find.text('APP'), findsOneWidget);
    expect(find.text('ABOUT'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'Set per habit'), findsOneWidget);
    for (final label in ['Backup & restore', 'Rate the app', 'Visit website']) {
      final tile = find.widgetWithText(ListTile, label);
      expect(
        find.descendant(of: tile, matching: find.text('Coming soon')),
        findsOneWidget,
      );
      expect(tester.widget<ListTile>(tile).onTap, isNull);
    }

    tester.view.physicalSize = const Size(320, 600);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();

    final themeTile = find.widgetWithText(ListTile, 'Theme');
    final themePage = find.widgetWithText(AppBar, 'Theme');
    Brightness brightness() => Theme.of(tester.element(themePage)).brightness;
    void expectThemeLabel(String label) => expect(
      find.descendant(of: themeTile, matching: find.text(label)),
      findsOneWidget,
    );
    Future<void> selectTheme(String label) async {
      final option = find.widgetWithText(ListTile, label);
      await tester.tap(option);
      await tester.pumpAndSettle();
      expect(tester.widget<ListTile>(option).selected, isTrue);
      expect(
        find.descendant(of: option, matching: find.byIcon(Icons.check_rounded)),
        findsOneWidget,
      );
    }

    expectThemeLabel('Dark');
    await tester.tap(themeTile);
    await tester.pumpAndSettle();
    expect(themePage, findsOneWidget);
    expect(brightness(), Brightness.dark);
    expect(
      tester.widget<ListTile>(find.widgetWithText(ListTile, 'Dark')).selected,
      isTrue,
    );
    await selectTheme('Light');
    expect(brightness(), Brightness.light);
    expect(repository.savedThemeMode, 'light');

    await selectTheme('System');
    expect(brightness(), Brightness.light);
    expect(repository.savedThemeMode, 'system');
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expect(brightness(), Brightness.dark);

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();
    await selectTheme('Dark');
    expect(brightness(), Brightness.dark);
    expect(repository.savedThemeMode, 'dark');
    await selectTheme('Light');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(settings.hitTestable(), findsOneWidget);
    expectThemeLabel('Light');
    final colors = Theme.of(tester.element(settings)).colorScheme;
    expect(colors.primary, const Color(0xFFF28500));
    expect(
      tester.widget<Icon>(find.byIcon(Icons.palette_outlined)).color,
      colors.primary,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Settings Help shows Quick start and expandable questions', (
    tester,
  ) async {
    _setCategoryTestViewport(tester);
    await tester.pumpWidget(RizeApp(repository: _MemoryHabitRepository()));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(NavigationDestination, 'Settings'));
    await tester.pumpAndSettle();
    final helpTile = find.widgetWithText(ListTile, 'Help');
    expect(
      find.descendant(of: helpTile, matching: find.text('Coming soon')),
      findsNothing,
    );
    await tester.tap(helpTile);
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, 'Help'), findsOneWidget);
    expect(find.text('QUICK START'), findsOneWidget);
    expect(find.text('Edit a past check-in'), findsOneWidget);
    final question = find.text('How do I edit a check-in?');
    final answer = find.textContaining('Press and hold the tracking button');
    final panelBody = find.ancestor(
      of: answer,
      matching: find.byType(AnimatedCrossFade),
    );
    CrossFadeState answerState() =>
        tester.widget<AnimatedCrossFade>(panelBody).crossFadeState;
    await tester.ensureVisible(question);
    await tester.pumpAndSettle();
    expect(answerState(), CrossFadeState.showFirst);
    await tester.tap(question);
    await tester.pumpAndSettle();
    expect(answerState(), CrossFadeState.showSecond);
    await tester.tap(question);
    await tester.pumpAndSettle();
    expect(answerState(), CrossFadeState.showFirst);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(helpTile.hitTestable(), findsOneWidget);
  });

  testWidgets('Welcome saves dismissal when users tap Get started', (
    tester,
  ) async {
    _setCategoryTestViewport(tester);
    final repository = _MemoryHabitRepository();
    Future<void> launch() async {
      await tester.pumpWidget(
        RizeApp(
          repository: repository,
          showWelcome: !await repository.loadWelcomeSeen(),
        ),
      );
      await tester.pumpAndSettle();
    }

    await launch();
    expect(find.text('Welcome to Rize'), findsOneWidget);
    expect(find.text('Edit past check-ins'), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
    expect(find.text('Skip'), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'Get started'));
    await tester.pumpAndSettle();
    expect(repository.welcomeSeen, isTrue);
    expect(find.byType(HomeScreen), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await launch();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('Welcome to Rize'), findsNothing);
  });

  testWidgets('existing archived habits stay hidden and count in past totals', (
    tester,
  ) async {
    _setCategoryTestViewport(tester);
    final today = DateUtils.dateOnly(DateTime.now());
    final yesterday = shiftHabitDay(today, -1);
    final habit = Habit(
      id: 'read',
      name: 'Read',
      startDate: yesterday,
      archivedOn: today,
      dailyCounts: {dayKey(yesterday): 1, dayKey(today): 1},
      categories: [presetHabitCategories.first],
    );
    final repository =
        _MemoryHabitRepository()
          ..habits = [habit, Habit(id: 'walk', name: 'Walk', startDate: today)]
          ..notes[dayKey(yesterday)] = 'Read a chapter';
    await tester.pumpWidget(RizeApp(repository: repository));
    await tester.pumpAndSettle();

    expect(find.text('Read'), findsNothing);
    expect(find.text(presetHabitCategories.first.name), findsNothing);

    await tester.tap(find.text('View'));
    await tester.pumpAndSettle();
    await _tapCategoryControl(tester, _viewMenuItem('Last 5 days'));
    expect(find.text('Read'), findsNothing);
    await _tapCategoryControl(
      tester,
      find.byKey(ValueKey('recent-walk-${dayKey(today)}')),
    );
    expect(repository.habits.first.archivedOn, today);
    expect(repository.habits.first.dailyCounts, habit.dailyCounts);
    expect(repository.habits.first.categories, habit.categories);
    expect(await repository.loadNotes('read'), {
      dayKey(yesterday): 'Read a chapter',
    });

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(RizeApp(repository: repository));
    await tester.pumpAndSettle();
    expect(find.text('Read'), findsNothing);
    await _tapCategoryControl(
      tester,
      find.widgetWithText(NavigationDestination, 'Overall'),
    );
    expect(_overallCompletion(today, '1 of 1 habits done'), findsOneWidget);
    if (yesterday.month != today.month) {
      await _tapCategoryControl(tester, find.byTooltip('Previous month'));
    }
    expect(_overallCompletion(yesterday, '1 of 1 habits done'), findsOneWidget);
  });

  testWidgets('deleting a habit can be retried without losing the edit draft', (
    tester,
  ) async {
    _setCategoryTestViewport(tester);
    final today = DateUtils.dateOnly(DateTime.now());
    final yesterday = shiftHabitDay(today, -1);
    final category = presetHabitCategories.first;
    final repository =
        _MemoryHabitRepository()
          ..habits = [
            Habit(
              id: 'read',
              name: 'Read',
              startDate: yesterday,
              dailyCounts: {dayKey(yesterday): 1, dayKey(today): 1},
              categories: [category],
            ),
            Habit(
              id: 'walk',
              name: 'Walk',
              startDate: today,
              dailyCounts: {dayKey(today): 1},
              categories: [category],
            ),
          ];
    await tester.pumpWidget(RizeApp(repository: repository));
    await tester.pumpAndSettle();
    await _tapCategoryControl(tester, find.byTooltip('Add habit'));
    await tester.drag(
      find.descendant(
        of: find.byType(AddHabitScreen),
        matching: find.byType(ListView),
      ),
      const Offset(0, -1400),
    );
    await tester.pumpAndSettle();
    expect(find.text('Archive habit'), findsNothing);
    expect(find.text('Delete habit'), findsNothing);
    await _tapCategoryControl(tester, find.byTooltip('Close'));

    final overallTab = find.widgetWithText(NavigationDestination, 'Overall');
    await _tapCategoryControl(tester, find.text('Read'));
    await _tapCategoryControl(tester, find.byTooltip('Edit habit'));
    final name = find.byKey(const Key('habit-name'));
    await tester.enterText(name, 'Draft name');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    final deleteButton = find.text('Delete habit');
    await tester.scrollUntilVisible(
      deleteButton.hitTestable(),
      250,
      scrollable: _habitEditorScroll(),
    );
    await _tapCategoryControl(tester, deleteButton);
    expect(find.byType(AlertDialog), findsNothing);

    final progress = find.byType(LinearProgressIndicator);
    final shortHold = await tester.startGesture(tester.getCenter(deleteButton));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(
      tester.widget<LinearProgressIndicator>(progress).value,
      closeTo(1 / 3, 0.01),
    );
    await shortHold.up();
    await tester.pump();
    expect(tester.widget<LinearProgressIndicator>(progress).value, 0);
    expect(find.byType(AlertDialog), findsNothing);

    await _openDeleteHabitDialog(tester);
    expect(find.textContaining('permanently deletes'), findsOneWidget);
    expect(
      find.textContaining('unsaved changes will be discarded'),
      findsOneWidget,
    );
    await _tapCategoryControl(tester, find.text('Cancel'));
    expect(find.byType(AddHabitScreen), findsOneWidget);
    expect(find.text('Archive habit'), findsNothing);
    expect(repository.habits.length, 2);

    repository.failSavingHabits = true;
    await _openDeleteHabitDialog(tester);
    await _confirmDeleteHabit(tester);
    expect(find.text('Could not delete the habit. Try again.'), findsOneWidget);
    expect(repository.habits.length, 2);
    await tester.scrollUntilVisible(
      name,
      -250,
      scrollable: _habitEditorScroll(),
    );
    expect(tester.widget<TextField>(name).controller!.text, 'Draft name');

    repository.failSavingHabits = false;
    await _openDeleteHabitDialog(tester);
    await _confirmDeleteHabit(tester);
    expect(find.byType(AddHabitScreen), findsNothing);
    expect(find.byType(HabitDetailScreen), findsNothing);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      0,
    );
    expect(find.text('Read'), findsNothing);
    expect(repository.habits.single.name, 'Walk');
    expect(repository.habits.single.categories, [category]);
    await _tapCategoryControl(tester, overallTab);
    expect(_overallCompletion(today, '1 of 1 habits done'), findsOneWidget);
    if (yesterday.month != today.month) {
      await _tapCategoryControl(tester, find.byTooltip('Previous month'));
    }
    expect(_overallCompletion(yesterday, '1 of 1 habits done'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(RizeApp(repository: repository));
    await tester.pumpAndSettle();
    expect(find.text('Read'), findsNothing);
    expect(find.text('Walk'), findsOneWidget);
  });

  testWidgets('Overall combines live check-ins and keeps each tab in place', (
    tester,
  ) async {
    _setCategoryTestViewport(tester);
    final today = DateUtils.dateOnly(DateTime.now());
    final repository =
        _MemoryHabitRepository()
          ..habits = [
            Habit(
              id: 'read',
              name: 'Read',
              startDate: today,
              dailyCounts: {dayKey(today): 1},
            ),
            Habit(id: 'walk', name: 'Walk', startDate: today),
          ];
    await tester.pumpWidget(RizeApp(repository: repository));
    await tester.pumpAndSettle();

    await tester.tap(find.text('View'));
    await tester.pumpAndSettle();
    await tester.tap(_viewMenuItem('Last 5 days'));
    await tester.pumpAndSettle();

    final overallTab = find.widgetWithText(NavigationDestination, 'Overall');
    final habitsTab = find.widgetWithText(NavigationDestination, 'Habits');
    final settingsTab = find.widgetWithText(NavigationDestination, 'Settings');
    await tester.tap(overallTab);
    await tester.pumpAndSettle();
    expect(find.text('50%'), findsOneWidget);

    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(find.text('No habit activity this month'), findsOneWidget);

    await tester.tap(settingsTab);
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen).hitTestable(), findsOneWidget);

    await tester.tap(habitsTab);
    await tester.pumpAndSettle();
    expect(find.byType(RecentHabitsTable), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('recent-walk-${dayKey(today)}')));
    await tester.pumpAndSettle();

    await tester.tap(overallTab);
    await tester.pumpAndSettle();
    expect(find.text('No habit activity this month'), findsOneWidget);
    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle();
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('2 of 2 habit-days complete'), findsOneWidget);
  });

  testWidgets('Overall updates Done Today only after a successful check-in', (
    tester,
  ) async {
    _setCategoryTestViewport(tester);
    final today = DateUtils.dateOnly(DateTime.now());
    final repository =
        _MemoryHabitRepository()
          ..habits = [
            Habit(
              id: 'walk',
              name: 'Walk',
              startDate: today,
              trackingMode: TrackingMode.yesNo,
            ),
          ];
    await tester.pumpWidget(RizeApp(repository: repository));
    await tester.pumpAndSettle();

    final overall = find.widgetWithText(NavigationDestination, 'Overall');
    final habits = find.widgetWithText(NavigationDestination, 'Habits');
    final markComplete = find.byTooltip('Mark complete');
    final seeAll = find.text('See all');
    await _tapCategoryControl(tester, overall);
    expect(find.text('Done Today'), findsNothing);
    expect(seeAll, findsNothing);
    expect(find.text('Walk'), findsNothing);

    await _tapCategoryControl(tester, habits);
    repository.failSavingHabits = true;
    await _tapCategoryControl(tester, markComplete);
    expect(repository.habits.single.completionTimeOn(today), isNull);
    await _tapCategoryControl(tester, overall);
    expect(find.text('Done Today'), findsNothing);

    await _tapCategoryControl(tester, habits);
    repository.failSavingHabits = false;
    await _tapCategoryControl(tester, markComplete);
    final time = repository.habits.single.completionTimeOn(today)!;
    await _tapCategoryControl(tester, overall);
    expect(find.text('Done Today'), findsOneWidget);
    expect(find.text('Walk'), findsOneWidget);
    final divider = find.byType(Divider);
    expect(
      tester.getCenter(divider).dy,
      greaterThan(tester.getBottomLeft(find.text('Done Today')).dy),
    );
    expect(
      tester.getCenter(divider).dy,
      lessThan(tester.getTopLeft(find.text('Walk')).dy),
    );
    expect(
      find.text(
        const DefaultMaterialLocalizations().formatTimeOfDay(
          TimeOfDay.fromDateTime(time.toLocal()),
        ),
      ),
      findsOneWidget,
    );
    await _tapCategoryControl(tester, seeAll);
    expect(find.text('Done Today'), findsNothing);
    expect(find.text('Walk'), findsOneWidget);
    await _tapCategoryControl(tester, find.byType(BackButton));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(RizeApp(repository: repository));
    await tester.pumpAndSettle();
    await _tapCategoryControl(tester, overall);
    expect(find.text('Walk'), findsOneWidget);
    expect(repository.habits.single.completionTimeOn(today), time);

    await _tapCategoryControl(tester, habits);
    await _tapCategoryControl(tester, find.byTooltip('Mark incomplete'));
    expect(repository.habits.single.completionTimeOn(today), isNull);
    await _tapCategoryControl(tester, overall);
    expect(find.text('Done Today'), findsNothing);
  });

  testWidgets('Overall previews three recent completions and opens See all', (
    tester,
  ) async {
    _setCategoryTestViewport(tester);
    final today = DateUtils.dateOnly(DateTime.now());
    final key = dayKey(today);
    Habit completed(String name, int hour) => Habit(
      id: name,
      name: name,
      startDate: today,
      dailyCounts: {key: 1},
      completionTimes: {key: today.add(Duration(hours: hour))},
    );
    final repository =
        _MemoryHabitRepository()
          ..habits = [
            completed('Read', 9),
            Habit(
              id: 'soda',
              name: 'Skip soda',
              startDate: today,
              type: HabitType.quit,
            ),
            completed('Stretch', 14),
            completed('Walk', 11),
            Habit(id: 'water', name: 'Drink water', startDate: today),
          ];
    await tester.pumpWidget(RizeApp(repository: repository));
    await tester.pumpAndSettle();
    final overall = find.widgetWithText(NavigationDestination, 'Overall');
    await _tapCategoryControl(tester, overall);
    final seeAll = find.text('See all');
    await tester.ensureVisible(seeAll);
    await tester.pumpAndSettle();

    expect(find.text('Done Today'), findsOneWidget);
    expect(find.text('Drink water'), findsNothing);
    expect(find.text('Skip soda'), findsNothing);
    final rows = ['Stretch', 'Walk', 'Read'];
    final positions = [
      for (final name in rows) tester.getTopLeft(find.text(name)).dy,
    ];
    expect(positions, orderedEquals([...positions]..sort()));
    expect(positions.toSet(), hasLength(3));

    await _tapCategoryControl(tester, seeAll);
    final dateHeading = find.text(DateFormat.yMMMMd('en').format(today));
    final weekday = find.text(DateFormat.EEEE('en').format(today));
    expect(dateHeading, findsOneWidget);
    expect(weekday, findsOneWidget);
    expect(
      tester.getTopLeft(weekday).dy,
      lessThan(tester.getTopLeft(dateHeading).dy),
    );
    expect(find.text('Done Today'), findsNothing);
    expect(find.text('Drink water'), findsNothing);
    expect(find.text('Skip soda'), findsOneWidget);
    for (final name in rows) {
      expect(find.text(name), findsOneWidget);
    }

    await _tapCategoryControl(tester, find.text('Stretch'));
    expect(find.byType(HabitDetailScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(dateHeading, findsOneWidget);
    await _tapCategoryControl(tester, find.byType(BackButton));
    expect(find.text('Done Today'), findsOneWidget);
    expect(seeAll.hitTestable(), findsOneWidget);

    repository.habits = [
      for (final habit in repository.habits)
        if (habit.id != 'Read') habit,
    ];
    final refresh = tester.widget<RefreshIndicator>(
      find.ancestor(
        of: find.text('Done Today'),
        matching: find.byType(RefreshIndicator),
      ),
    );
    await refresh.onRefresh();
    await tester.pumpAndSettle();
    expect(find.text('Stretch'), findsOneWidget);
    expect(find.text('Walk'), findsOneWidget);
    expect(find.text('Skip soda'), findsOneWidget);
    expect(seeAll, findsOneWidget);
  });

  testWidgets('Overall lists quit habits up to and including their limit', (
    tester,
  ) async {
    _setCategoryTestViewport(tester);
    final today = DateUtils.dateOnly(DateTime.now());
    final key = dayKey(today);
    Habit quitHabit(String name, {double? count, bool slipped = false}) =>
        Habit(
          id: name,
          name: name,
          startDate: today,
          type: HabitType.quit,
          quitLimit: 2,
          dailyCounts: {if (count != null) key: count},
          noteSlipDays: {if (slipped) key},
        );
    final repository =
        _MemoryHabitRepository()
          ..habits = [
            quitHabit('No check-in'),
            quitHabit('At the limit', count: 2),
            quitHabit('Over the limit', count: 3),
            quitHabit('Recorded slip', slipped: true),
          ];
    await tester.pumpWidget(RizeApp(repository: repository));
    await tester.pumpAndSettle();
    await _tapCategoryControl(
      tester,
      find.widgetWithText(NavigationDestination, 'Overall'),
    );

    void expectEligibleHabits() {
      expect(find.text('No check-in'), findsOneWidget);
      expect(find.text('At the limit'), findsOneWidget);
      expect(find.text('Over the limit'), findsNothing);
      expect(find.text('Recorded slip'), findsNothing);
    }

    expect(find.text('Done Today'), findsOneWidget);
    expectEligibleHabits();
    await _tapCategoryControl(tester, find.text('See all'));
    expect(find.text('Done Today'), findsNothing);
    expectEligibleHabits();
  });

  testWidgets('Overall opens the selected date without replacing Done Today', (
    tester,
  ) async {
    _setCategoryTestViewport(tester);
    final today = DateUtils.dateOnly(DateTime.now());
    final completedDay = DateTime(today.year, today.month, 0);
    final missedDay = shiftHabitDay(completedDay, -1);
    final repository =
        _MemoryHabitRepository()
          ..habits = [
            Habit(
              id: 'read',
              name: 'Read',
              startDate: missedDay,
              dailyCounts: {dayKey(completedDay): 1},
              completionTimes: {
                dayKey(completedDay): DateTime(
                  completedDay.year,
                  completedDay.month,
                  completedDay.day,
                  18,
                ),
              },
            ),
            Habit(
              id: 'walk',
              name: 'Walk',
              startDate: today,
              dailyCounts: {dayKey(today): 1},
            ),
            Habit(id: 'water', name: 'Water', startDate: missedDay),
          ];
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData.fromView(
          tester.view,
        ).copyWith(alwaysUse24HourFormat: true),
        child: RizeApp(repository: repository),
      ),
    );
    await tester.pumpAndSettle();
    await _tapCategoryControl(
      tester,
      find.widgetWithText(NavigationDestination, 'Overall'),
    );

    await _tapCategoryControl(tester, find.byTooltip('Previous month'));
    expect(find.text('Done Today'), findsOneWidget);
    expect(find.text('Walk'), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);

    final completedDate = _overallCompletion(
      completedDay,
      '1 of 2 habits done',
    );
    await _tapCategoryControl(tester, completedDate);
    final dateFormat = DateFormat.yMMMMd('en');
    expect(find.text(dateFormat.format(completedDay)), findsOneWidget);
    expect(find.text('Read'), findsOneWidget);
    expect(find.text('18:00'), findsOneWidget);
    expect(find.text('Walk'), findsNothing);
    expect(find.text('Water'), findsNothing);

    await _tapCategoryControl(tester, find.byType(BackButton));
    expect(tester.widget<Semantics>(completedDate).properties.selected, isTrue);
    expect(find.text('Done Today'), findsOneWidget);

    await _tapCategoryControl(
      tester,
      _overallCompletion(missedDay, '0 of 2 habits done'),
    );
    expect(find.text(dateFormat.format(missedDay)), findsOneWidget);
    expect(find.text('No habits were completed on this day.'), findsOneWidget);
    expect(find.text('Read'), findsNothing);
  });

  testWidgets('completion views exclude days off until progress is logged', (
    tester,
  ) async {
    _setCategoryTestViewport(tester);
    final today = DateUtils.dateOnly(DateTime.now());
    final yesterday = shiftHabitDay(today, -1);
    final repository =
        _MemoryHabitRepository()
          ..habits = [
            Habit(
              id: 'read',
              name: 'Read',
              startDate: today,
              dailyCounts: {dayKey(today): 1},
            ),
            Habit(
              id: 'walk',
              name: 'Walk',
              startDate: today,
              target: 2,
              goalPeriod: GoalPeriod.specificDays,
              buildRepeat: (
                weekdays: 1 << (yesterday.weekday - 1),
                gapDays: 5,
                countWeeks: false,
                countMonths: false,
                fillWeeks: false,
                fillMonths: false,
                fillGaps: false,
              ),
            ),
            Habit(
              id: 'stretch',
              name: 'Stretch',
              startDate: yesterday,
              goalPeriod: GoalPeriod.everyFewDays,
              buildRepeat: (
                weekdays: repeatWeekdays,
                gapDays: 5,
                countWeeks: false,
                countMonths: false,
                fillWeeks: false,
                fillMonths: false,
                fillGaps: true,
              ),
              dailyCounts: {dayKey(yesterday): 1},
            ),
          ];
    await tester.pumpWidget(RizeApp(repository: repository));
    await tester.pumpAndSettle();

    final habitsTab = find.widgetWithText(NavigationDestination, 'Habits');
    final overallTab = find.widgetWithText(NavigationDestination, 'Overall');
    final date = const DefaultMaterialLocalizations().formatFullDate(today);
    Future<void> filterBy(String label) async {
      await tester.tap(find.byTooltip('Filter habits'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(CheckedPopupMenuItem<HabitCompletionFilter>, label),
      );
      await tester.pumpAndSettle();
    }

    Future<void> expectCompletion(int done, int total) async {
      if (_timelineDate(today).evaluate().isNotEmpty) {
        expect(_timelineProgress(tester, today), done / total);
      }
      await tester.tap(overallTab);
      await tester.pumpAndSettle();
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Semantics &&
              widget.properties.label == '$date, $done of $total habits done',
        ),
        findsOneWidget,
      );
      await tester.tap(habitsTab);
      await tester.pumpAndSettle();
    }

    expect(find.text('Walk'), findsOneWidget);
    expect(find.text('Stretch'), findsOneWidget);
    await expectCompletion(1, 1);

    await filterBy('Not done');
    expect(find.text('Walk'), findsNothing);
    expect(find.text('Stretch'), findsNothing);

    await tester.tap(find.text('View'));
    await tester.pumpAndSettle();
    await tester.tap(_viewMenuItem('Last 5 days'));
    await tester.pumpAndSettle();
    expect(find.text('Walk'), findsNothing);
    expect(find.text('Stretch'), findsNothing);

    await filterBy('All');
    expect(find.text('Stretch'), findsOneWidget);
    final walkToday = find.byKey(ValueKey('recent-walk-${dayKey(today)}'));
    await tester.tap(walkToday);
    await tester.pumpAndSettle();
    await expectCompletion(1, 2);
    await filterBy('Not done');
    expect(find.text('Walk'), findsOneWidget);
    expect(find.text('Stretch'), findsNothing);

    await tester.tap(walkToday);
    await tester.pumpAndSettle();
    expect(find.text('Walk'), findsNothing);
    await expectCompletion(2, 2);
    await filterBy('Done');
    expect(find.text('Walk'), findsOneWidget);
    expect(find.text('Stretch'), findsNothing);
  });

  testWidgets(
    'habit editor saves multiple presets and clears them from details',
    (tester) async {
      _setCategoryTestViewport(tester);
      final repository = _MemoryHabitRepository();
      await tester.pumpWidget(RizeApp(repository: repository));
      await tester.pumpAndSettle();
      final fitnessOption = find.widgetWithText(FilterChip, 'Fitness');
      final morningOption = find.widgetWithText(FilterChip, 'Morning');
      await _tapCategoryControl(tester, find.text('Add your first habit'));
      await tester.enterText(find.byKey(const Key('habit-name')), 'Run');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await _openHabitCategories(tester);
      await _tapCategoryControl(tester, fitnessOption);
      await _tapCategoryControl(tester, morningOption);
      await _tapCategoryControl(tester, find.text('Save'));
      final fitnessChip = find.widgetWithText(Chip, 'Fitness');
      final morningChip = find.widgetWithText(Chip, 'Morning');
      expect(
        find.descendant(
          of: fitnessChip,
          matching: find.byIcon(Icons.directions_bike_outlined),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: morningChip,
          matching: find.byIcon(Icons.wb_twilight_rounded),
        ),
        findsOneWidget,
      );
      await _tapCategoryControl(tester, find.text('Save habit'));
      expect(repository.habits.single.categories.map((item) => item.id), [
        'fitness',
        'morning',
      ]);

      await _tapCategoryControl(tester, find.text('Run'));
      expect(find.widgetWithText(Chip, 'Fitness'), findsOneWidget);
      expect(find.widgetWithText(Chip, 'Morning'), findsOneWidget);
      await _tapCategoryControl(tester, find.byTooltip('Edit habit'));
      await _openHabitCategories(tester);
      expect(tester.widget<FilterChip>(fitnessOption).selected, isTrue);
      expect(tester.widget<FilterChip>(morningOption).selected, isTrue);
      await _tapCategoryControl(tester, fitnessOption);
      await _tapCategoryControl(tester, morningOption);
      await _tapCategoryControl(tester, find.text('Save'));
      expect(find.text('None'), findsOneWidget);
      await _tapCategoryControl(tester, find.text('Save changes'));
      expect(repository.habits.single.categories, isEmpty);
      expect(find.widgetWithText(Chip, 'Fitness'), findsNothing);
      expect(find.widgetWithText(Chip, 'Morning'), findsNothing);
    },
  );

  testWidgets(
    'custom category drafts can be discarded and retried after a failed save',
    (tester) async {
      _setCategoryTestViewport(tester);
      final repository =
          _MemoryHabitRepository()
            ..habits = [const Habit(id: 'read', name: 'Read')];
      await tester.pumpWidget(RizeApp(repository: repository));
      await tester.pumpAndSettle();
      await _tapCategoryControl(tester, find.text('Read'));
      final name = find.byKey(const Key('category-name'));

      Future<void> draftCategory() async {
        await _tapCategoryControl(tester, find.byTooltip('Edit habit'));
        await _openHabitCategories(tester);
        await _tapCategoryControl(tester, find.text('Create your own'));
        final save = find.widgetWithText(FilledButton, 'Save').last;
        expect(tester.widget<FilledButton>(save).onPressed, isNull);
        await tester.enterText(name, ' fItNeSs ');
        await tester.pumpAndSettle();
        expect(find.text('This category already exists.'), findsOneWidget);
        expect(tester.widget<FilledButton>(save).onPressed, isNull);
        await tester.enterText(name, ' Garden ');
        await _tapCategoryControl(tester, find.byTooltip('Choose an emoji'));
        await _tapCategoryControl(tester, find.byTooltip('Seedling'));
        await _tapCategoryControl(tester, save);
        expect(
          tester
              .widget<FilterChip>(find.widgetWithText(FilterChip, 'Garden'))
              .selected,
          isTrue,
        );
        await _tapCategoryControl(tester, find.text('Save'));
      }

      await draftCategory();
      await _tapCategoryControl(tester, find.byTooltip('Close'));
      await _tapCategoryControl(tester, find.text('Discard'));
      expect(repository.customCategories, isEmpty);
      expect(find.widgetWithText(Chip, 'Garden'), findsNothing);

      await draftCategory();
      repository.failSavingHabits = true;
      await _tapCategoryControl(tester, find.text('Save changes'));
      expect(find.text('Could not save the habit. Try again.'), findsOneWidget);
      expect(
        find.descendant(
          of: find.widgetWithText(Chip, 'Garden'),
          matching: find.text('🌱'),
        ),
        findsOneWidget,
      );
      expect(repository.customCategories, isEmpty);
      expect(repository.habits.single.categories, isEmpty);

      repository.failSavingHabits = false;
      await _tapCategoryControl(tester, find.text('Save changes'));
      expect(repository.customCategories.single.name, 'Garden');
      expect(repository.customCategories.single.emoji, '🌱');
      expect(repository.habits.single.categories, repository.customCategories);
      expect(find.widgetWithText(Chip, 'Garden'), findsOneWidget);
      expect(find.text('🌱'), findsOneWidget);
    },
  );

  testWidgets(
    'custom categories are reusable, reorderable, and deleted from all habits',
    (tester) async {
      _setCategoryTestViewport(tester);
      const garden = (id: 'custom:garden', name: 'Garden', emoji: '🌱');
      const music = (id: 'custom:music', name: 'Music', emoji: '🎵');
      final repository =
          _MemoryHabitRepository()
            ..customCategories = [garden, music]
            ..habits = [
              const Habit(
                id: 'first',
                name: 'Water plants',
                categories: [garden],
              ),
              const Habit(id: 'second', name: 'Sow seeds'),
            ];
      await tester.pumpWidget(RizeApp(repository: repository));
      await tester.pumpAndSettle();
      await _tapCategoryControl(tester, find.text('Sow seeds'));
      await _tapCategoryControl(tester, find.byTooltip('Edit habit'));
      await _openHabitCategories(tester);
      await _tapCategoryControl(tester, find.text('Garden'));
      await _tapCategoryControl(tester, find.text('Edit'));
      expect(find.text('Fitness'), findsNothing);
      final handle = find.byTooltip('Reorder Garden');
      final drag = await tester.startGesture(tester.getCenter(handle));
      await drag.moveBy(const Offset(0, 20));
      await tester.pump();
      await drag.moveBy(const Offset(0, 120));
      await tester.pumpAndSettle();
      await drag.up();
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('Music')).dy,
        lessThan(tester.getTopLeft(find.text('Garden')).dy),
      );
      await _tapCategoryControl(tester, find.text('Done'));
      await _tapCategoryControl(tester, find.text('Save'));
      await _tapCategoryControl(tester, find.text('Save changes'));
      expect(repository.customCategories, [music, garden]);
      expect(repository.habits.last.categories, [garden]);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await tester.pumpWidget(RizeApp(repository: repository));
      await tester.pumpAndSettle();
      await _tapCategoryControl(tester, find.text('Sow seeds'));
      await _tapCategoryControl(tester, find.byTooltip('Edit habit'));
      await _openHabitCategories(tester);
      await _tapCategoryControl(tester, find.text('Edit'));
      final gardenRow = find.widgetWithText(ListTile, 'Garden').hitTestable();
      final musicRow = find.widgetWithText(ListTile, 'Music').hitTestable();
      expect(
        tester.getTopLeft(musicRow).dy,
        lessThan(tester.getTopLeft(gardenRow).dy),
      );
      await _tapCategoryControl(tester, find.byTooltip('Delete Garden'));
      expect(
        find.text(
          'Saving will remove this category from every habit that uses it.',
        ),
        findsOneWidget,
      );
      await _tapCategoryControl(tester, find.text('Delete'));
      await _tapCategoryControl(tester, find.text('Save'));
      expect(repository.customCategories, [music, garden]);
      await _tapCategoryControl(tester, find.text('Save changes'));
      expect(repository.customCategories, [music]);
      expect(
        repository.habits.every((habit) => habit.categories.isEmpty),
        isTrue,
      );
      expect(find.widgetWithText(Chip, 'Garden'), findsNothing);
    },
  );

  testWidgets('habit icon and color are confirmed in separate pickers', (
    tester,
  ) async {
    final repository = _MemoryHabitRepository();
    await tester.pumpWidget(RizeApp(repository: repository));
    await tester.pumpAndSettle();

    Future<void> tap(Finder finder) async {
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Finder iconOption(String name) => find.byWidgetPredicate(
      (widget) => widget is IconButton && widget.tooltip == name,
    );

    final editIcon = find.byTooltip('Change icon');
    final colorRow = find.byKey(const Key('habit-color'));
    final book = iconOption('book');
    final blue = find.byTooltip('#3F51E5');

    await tap(find.text('Add your first habit'));
    await tap(find.byIcon(Icons.spa_outlined).last);
    expect(find.byType(BottomSheet), findsNothing);
    await tap(editIcon);
    expect(blue, findsNothing);
    await tap(book);
    await tap(find.byTooltip('Close').last);
    await tap(editIcon);
    expect(tester.widget<IconButton>(book).isSelected, isFalse);
    expect(tester.widget<IconButton>(iconOption('spa')).isSelected, isTrue);

    await tap(book);
    await tap(find.text('Done'));
    await tap(colorRow);
    expect(book, findsNothing);
    await tap(blue);
    await tap(find.byTooltip('Close').last);
    await tap(colorRow);
    expect(
      find.descendant(of: blue, matching: find.byIcon(Icons.check_rounded)),
      findsNothing,
    );
    await tap(blue);
    await tap(find.text('Done'));
    await tester.enterText(find.byKey(const Key('habit-name')), 'Read');
    await tester.pump();
    final title = find.byType(AppBar);
    expect(
      find.descendant(
        of: title,
        matching: find.byIcon(Icons.menu_book_rounded),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: title, matching: find.text('Read')),
      findsOneWidget,
    );
    await tap(find.text('Save habit'));
    expect(repository.habits.single.icon, 'book');
    expect(repository.habits.single.colorValue, 0xFF3F51E5);

    await tap(find.text('Read'));
    await tap(find.byTooltip('Edit habit'));
    await tap(editIcon);
    expect(tester.widget<IconButton>(book).isSelected, isTrue);
  });

  testWidgets('habit form protects edits on close and system back', (
    tester,
  ) async {
    final repository = _MemoryHabitRepository();
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: HomeScreen(repository: repository),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add your first habit'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('habit-name')), 'Read');
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Save your changes?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byType(AppBar), matching: find.text('Read')),
      findsOneWidget,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(repository.habits.single.name, 'Read');

    await tester.tap(find.text('Read'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit habit'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('habit-description')),
      'New description',
    );
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(repository.habits.single.description, isEmpty);
  });

  testWidgets('unchanged and reverted habit forms close without prompting', (
    tester,
  ) async {
    final repository = _MemoryHabitRepository();
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: HomeScreen(repository: repository),
      ),
    );
    await tester.pumpAndSettle();
    for (final changeThenRevert in [false, true]) {
      await tester.tap(find.text('Add your first habit'));
      await tester.pumpAndSettle();
      if (changeThenRevert) {
        await tester.enterText(find.byKey(const Key('habit-name')), 'Read');
        await tester.enterText(find.byKey(const Key('habit-name')), '');
      }
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Save your changes?'), findsNothing);
      expect(find.text('Add your first habit'), findsOneWidget);
    }
  });

  testWidgets(
    'habit option edits prompt and invalid saves keep the form open',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: HomeScreen(repository: _MemoryHabitRepository()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add your first habit'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Quit a habit'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Quit a habit'));
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Save your changes?'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('New Habit'), findsOneWidget);
      expect(find.text('Enter a habit name.'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.text('Add your first habit'), findsOneWidget);
    },
  );

  for (final type in HabitType.values) {
    for (final mode in [TrackingMode.count, TrackingMode.measure]) {
      testWidgets('daily amount validation for ${type.name} ${mode.name}', (
        tester,
      ) async {
        final isQuit = type == HabitType.quit;
        final isMeasure = mode == TrackingMode.measure;
        final label = isQuit ? 'Daily limit' : 'Daily goal';
        final repository =
            _MemoryHabitRepository()
              ..habits = [
                Habit(
                  id: 'habit',
                  name: 'Test habit',
                  type: type,
                  trackingMode: mode,
                  unit: isMeasure ? 'minutes' : 'times',
                ),
              ];
        await tester.pumpWidget(RizeApp(repository: repository));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Test habit'));
        await tester.pumpAndSettle();

        final amount = find.byKey(const Key('habit-goal'));
        final unit = find.byKey(const Key('habit-unit'));
        final save = find.text('Save changes');

        Future<void> openEditor() async {
          await tester.tap(find.byTooltip('Edit habit'));
          await tester.pumpAndSettle();
          await tester.scrollUntilVisible(
            amount,
            200,
            scrollable: find.byType(Scrollable).first,
          );
        }

        double savedAmount() =>
            isQuit
                ? repository.habits.single.quitLimit
                : repository.habits.single.target;

        await openEditor();
        final originalAmount = savedAmount();
        final invalidAmounts = [
          ('6299999999', '$label must be 999,999 or less.'),
          ('1000000', '$label must be 999,999 or less.'),
          ('', '$label must be a number.'),
          if (isMeasure) ...[
            ('999999.1', '$label must be 999,999 or less.'),
            ('1.2.3', '$label must be a number.'),
          ],
          if (!isQuit) ('0', 'Daily goal must be greater than 0.'),
        ];

        Future<void> expectError(String message) async {
          await tester.tap(save);
          await tester.pumpAndSettle();
          expect(find.text(message), findsOneWidget);
          expect(find.byType(AddHabitScreen), findsOneWidget);
          expect(savedAmount(), originalAmount);
          await tester.pump(const Duration(seconds: 4));
          await tester.pumpAndSettle();
        }

        for (final (input, message) in invalidAmounts) {
          await tester.enterText(amount, input);
          await expectError(message);
        }

        if (isMeasure) {
          await tester.enterText(amount, '999999');
          await tester.scrollUntilVisible(
            unit,
            -150,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.enterText(unit, ' ');
          await expectError('Enter a measurement unit, such as minutes or km.');
          await tester.enterText(unit, 'minutes');
        }

        final validAmounts = [999999, isQuit ? 0 : 1, if (isMeasure) 0.5];
        for (final (index, value) in validAmounts.indexed) {
          if (index > 0) await openEditor();
          await tester.scrollUntilVisible(
            amount,
            150,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.enterText(amount, '$value');
          await tester.tap(save);
          await tester.pumpAndSettle();
          expect(find.byType(AddHabitScreen), findsNothing);
          expect(savedAmount(), value);
        }
      });
    }
  }

  testWidgets('heatmap month labels use three-letter abbreviations', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: SizedBox(
            width: 360,
            child: HabitHeatmap(
              habit: const Habit(id: 'read', name: 'Read'),
              startDate: DateTime(2026, 1, 1),
              endDate: DateTime(2026, 3, 31),
              noteDays: const {},
              onSelectDay: (_) {},
            ),
          ),
        ),
      ),
    );

    expect(find.text('Jan'), findsOneWidget);
    expect(find.text('Feb'), findsOneWidget);
    expect(find.text('Mar'), findsOneWidget);
  });

  testWidgets('scrollable heatmap opens at recent dates and keeps taps', (
    tester,
  ) async {
    final today = DateTime.now();
    DateTime? selectedDay;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: HabitHeatmap(
              habit: const Habit(id: 'read', name: 'Read'),
              startDate: DateTime(today.year - 2, today.month, today.day),
              endDate: today,
              onSelectDay: (day) => selectedDay = day,
              scrollable: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final scrollable = tester.widget<SingleChildScrollView>(
      find.byType(SingleChildScrollView),
    );
    expect(
      scrollable.controller!.offset,
      scrollable.controller!.position.maxScrollExtent,
    );

    final todayCell = find.byKey(ValueKey('habit-heatmap-${dayKey(today)}'));
    await tester.tap(todayCell);
    expect(dayKey(selectedDay!), dayKey(today));

    await tester.drag(find.byType(HabitHeatmap), const Offset(100, 0));
    await tester.pumpAndSettle();
    expect(
      scrollable.controller!.offset,
      lessThan(scrollable.controller!.position.maxScrollExtent),
    );
    expect(find.text('Mo'), findsOneWidget);
  });

  testWidgets('detail heatmap shows a rolling 12 months of history', (
    tester,
  ) async {
    final today = DateTime.now();
    final oldNoteDay = DateTime(today.year - 2, today.month, today.day);
    final oldCheckInDay = DateTime(today.year - 1, today.month, today.day);
    final repository =
        _MemoryHabitRepository()..notes[dayKey(oldNoteDay)] = 'Old note';
    final habit = Habit(
      id: 'read',
      name: 'Read',
      dailyCounts: {dayKey(oldCheckInDay): 1},
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: HabitDetailScreen(
          key: const ValueKey('history-detail'),
          habit: habit,
          repository: repository,
          onEdit: () async => null,
          onTrackDay: (_) async => null,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _scrollToHabitDetail(tester, find.byType(HabitHeatmap));
    expect(
      find.byKey(ValueKey('habit-heatmap-${dayKey(oldNoteDay)}')),
      findsNothing,
    );
    expect(
      find.byKey(ValueKey('habit-heatmap-${dayKey(oldCheckInDay)}')),
      findsOneWidget,
    );

    final emptyRepository = _MemoryHabitRepository();
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: HabitDetailScreen(
          key: const ValueKey('empty-detail'),
          habit: const Habit(id: 'empty', name: 'Empty'),
          repository: emptyRepository,
          onEdit: () async => null,
          onTrackDay: (_) async => null,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _scrollToHabitDetail(tester, find.byType(HabitHeatmap));
    final insideRange = today.subtract(const Duration(days: 220));
    final outsideRange = today.subtract(const Duration(days: 400));
    expect(
      find.byKey(ValueKey('habit-heatmap-${dayKey(insideRange)}')),
      findsOneWidget,
    );
    expect(
      find.byKey(ValueKey('habit-heatmap-${dayKey(outsideRange)}')),
      findsNothing,
    );
  });

  testWidgets('detail cards update after a check-in and a repeat edit', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 1280));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final today = DateUtils.dateOnly(DateTime.now());
    const color = Color(0xFFA4E635);
    var habit = const Habit(
      id: 'read',
      name: 'Read',
      goalPeriod: GoalPeriod.weekly,
      colorValue: 0xFFA4E635,
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: HabitDetailScreen(
          habit: habit,
          repository: _MemoryHabitRepository(),
          onEdit: () async {
            habit = habit.copyWith(
              goalPeriod: GoalPeriod.monthly,
              monthlyGoalTarget: 7,
            );
            return (updated: habit, removed: false);
          },
          onTrackDay: (day) async => habit = habit.setCount(day, 1),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final cards = find.byType(HabitProgressIndicators);
    Finder cardIcon(IconData icon) =>
        find.descendant(of: cards, matching: find.byIcon(icon));

    expect(find.text('Habit detail'), findsOneWidget);
    expect(tester.widget<AppBar>(find.byType(AppBar)).centerTitle, isTrue);
    expect(find.text('Current streak'), findsOneWidget);
    expect(find.text('Weekly goal'), findsOneWidget);
    final flameIcon = cardIcon(Icons.local_fire_department_rounded);
    final targetIcon = cardIcon(Icons.track_changes_rounded);
    final streak = tester.getCenter(flameIcon);
    final goal = tester.getCenter(targetIcon);
    final history = tester.getRect(find.text('History'));
    expect(streak.dy, closeTo(goal.dy, 0.01));
    expect(goal.dx, greaterThan(streak.dx));
    expect(tester.getBottomLeft(cards).dy, lessThan(history.top));
    expect(
      history.bottom,
      lessThan(tester.getTopLeft(find.byType(HabitHeatmap)).dy),
    );
    expect(find.text('0 days'), findsOneWidget);
    expect(find.text('0 / 1 day'), findsOneWidget);
    expect(tester.widget<Icon>(targetIcon).color, color);

    final todayCell = find.byKey(ValueKey('calendar-day-${dayKey(today)}'));
    await _scrollToHabitDetail(tester, todayCell);
    await tester.tap(todayCell);
    await tester.pumpAndSettle();
    Future<void> scrollToProgress() async {
      final detailScroll = tester.state<ScrollableState>(
        find.byType(Scrollable).first,
      );
      detailScroll.position.jumpTo(0);
      await tester.pumpAndSettle();
    }

    await scrollToProgress();
    expect(find.text('1 day'), findsOneWidget);
    expect(find.text('1 / 1 day'), findsOneWidget);
    expect(cardIcon(Icons.check_rounded), findsOneWidget);

    await tester.tap(find.byTooltip('Edit habit'));
    await tester.pumpAndSettle();
    expect(find.text('Monthly goal'), findsOneWidget);
    expect(find.text('1 / 7 days'), findsOneWidget);
    expect(targetIcon, findsOneWidget);

    final previousMonth = find.byTooltip('Previous month');
    await _scrollToHabitDetail(tester, previousMonth);
    await tester.tap(previousMonth);
    await tester.pumpAndSettle();
    await scrollToProgress();
    expect(find.text('1 / 7 days'), findsOneWidget);
  });

  testWidgets('habit detail shows the trend chart below History', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final today = DateUtils.dateOnly(DateTime.now());
    final olderDay = shiftHabitDay(today, -12);
    final habit = Habit(
      id: 'exercise',
      name: 'Exercise',
      trackingMode: TrackingMode.measure,
      target: 60,
      unit: 'minutes',
      startDate: olderDay,
      dailyCounts: {
        dayKey(olderDay): 80,
        dayKey(shiftHabitDay(today, -2)): 60,
        dayKey(shiftHabitDay(today, -1)): 75,
        dayKey(today): 40,
      },
    );
    await tester.pumpWidget(
      RizeApp(repository: _MemoryHabitRepository()..habits = [habit]),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Exercise'));
    await tester.pumpAndSettle();
    final trend = find.text('Trending');
    expect(find.text('Habit detail'), findsOneWidget);
    expect(find.textContaining('Completed this month ·'), findsNothing);
    expect(find.textContaining('Best streak ·'), findsNothing);
    expect(find.text('History').hitTestable(), findsOneWidget);
    expect(find.byTooltip('Previous month').hitTestable(), findsOneWidget);
    expect(trend.hitTestable(), findsNothing);
    await _scrollToHabitDetail(tester, trend);
    expect(trend.hitTestable(), findsOneWidget);
    expect(find.byType(ExpansionTile), findsNothing);
    expect(find.text('1 Week'), findsOneWidget);
    expect(find.text('75 minutes'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
    expect(find.text('Not done'), findsOneWidget);
    expect(find.text('40 minutes · Goal not reached'), findsOneWidget);

    final todayKey = dayKey(today);
    final partial = tester.getSize(find.byKey(ValueKey('trend-bar-$todayKey')));
    final goal = tester.getSize(find.byKey(ValueKey('trend-track-$todayKey')));
    final aboveGoal = tester.getSize(
      find.byKey(ValueKey('trend-bar-${dayKey(shiftHabitDay(today, -1))}')),
    );
    expect(partial.height / goal.height, closeTo(40 / 60, 0.001));
    expect(aboveGoal.height / goal.height, closeTo(75 / 60, 0.001));

    final olderBar = find.byKey(ValueKey('trend-day-${dayKey(olderDay)}'));
    expect(olderBar, findsNothing);
    final month = find.text('1 Month');
    await tester.ensureVisible(month);
    await tester.tap(month);
    await tester.pumpAndSettle();
    await tester.ensureVisible(olderBar);
    await tester.tap(olderBar);
    await tester.pumpAndSettle();
    expect(find.text('80 minutes · Completed'), findsOneWidget);
  });

  testWidgets('Trend supports dragging and stepping through daily statuses', (
    tester,
  ) async {
    final today = DateTime(2025, 1, 6);
    await _pumpTrend(
      tester,
      Habit(
        id: 'walk',
        name: 'Walk',
        goalPeriod: GoalPeriod.specificDays,
        startDate: DateTime(2025, 1, 3),
        dailyCounts: {'2025-01-05': 1},
      ),
      today,
    );
    expect(find.text('No check-in'), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(
            find.byWidgetPredicate(
              (widget) => widget is IconButton && widget.tooltip == 'Next day',
            ),
          )
          .onPressed,
      isNull,
    );

    await tester.ensureVisible(find.byTooltip('Previous day'));
    await tester.tap(find.byTooltip('Previous day'));
    await tester.pumpAndSettle();
    expect(find.text('1 times · Completed'), findsOneWidget);
    await tester.tap(find.byTooltip('Previous day'));
    await tester.pumpAndSettle();
    expect(find.text('Day off'), findsOneWidget);

    final last30Days = find.text('1 Month');
    await tester.ensureVisible(last30Days);
    await tester.tap(last30Days);
    await tester.pumpAndSettle();
    expect(find.text('Day off'), findsOneWidget);
    final from = tester.getCenter(
      find.byKey(const ValueKey('trend-day-2025-01-04')),
    );
    final to = tester.getCenter(
      find.byKey(const ValueKey('trend-day-2024-12-21')),
    );
    await tester.dragFrom(from, to - from);
    await tester.pumpAndSettle();
    expect(find.text('Saturday, December 21, 2024'), findsOneWidget);
    expect(find.text('Not started'), findsOneWidget);
    expect(find.byKey(const ValueKey('trend-track-2024-12-21')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Trend averages all eligible days in the current calendar year', (
    tester,
  ) async {
    await _pumpTrend(
      tester,
      Habit(
        id: 'read',
        name: 'Read',
        unit: 'pages',
        target: 60,
        startDate: DateTime(2025, 1, 3),
        goalPeriod: GoalPeriod.specificDays,
        dailyCounts: {
          '2024-12-31': 80,
          '2025-01-05': 40,
          '2025-01-06': 80,
          '2025-01-08': 200,
          '2025-02-01': 200,
        },
      ),
      DateTime(2025, 1, 7),
    );
    await tester.tap(find.text('1 Year'));
    await tester.pumpAndSettle();

    expect(find.text('2025'), findsOneWidget);
    expect(find.text('January 2025'), findsOneWidget);
    expect(find.text('Jan'), findsOneWidget);
    expect(find.text('Dec'), findsOneWidget);
    expect(find.text('30 pages average · 4 eligible days'), findsOneWidget);
    expect(find.byKey(const ValueKey('trend-month-2024-12-01')), findsNothing);
    expect(find.byKey(const ValueKey('trend-track-2025-02-01')), findsNothing);
    expect(find.byKey(const ValueKey('trend-bar-2025-12-01')), findsNothing);
    expect(
      find.byKey(const ValueKey('trend-month-2025-12-01')),
      findsOneWidget,
    );

    final nextMonth = find.byTooltip('Next trend month');
    await tester.ensureVisible(nextMonth);
    await tester.tap(nextMonth);
    await tester.pumpAndSettle();
    expect(find.text('February 2025'), findsOneWidget);
    expect(find.text('Future month'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Trend fills remaining quit allowance and marks slips', (
    tester,
  ) async {
    final today = DateTime(2025, 1, 6);
    await _pumpTrend(
      tester,
      Habit(
        id: 'soda',
        name: 'Soda',
        type: HabitType.quit,
        quitLimit: 3,
        unit: 'cans',
        startDate: DateTime(2024, 11, 1),
        dailyCounts: {
          '2024-01-31': 10,
          '2024-12-31': 6,
          '2025-01-02': 0,
          '2025-01-03': 3,
          '2025-01-05': 1,
          '2025-01-07': 100,
        },
        noteSlipDays: {'2025-01-04'},
      ),
      today,
    );
    expect(find.text('Under limit · No amount logged'), findsOneWidget);
    final limitTrack = find.byKey(const ValueKey('trend-track-2025-01-06'));
    final limit = tester.getSize(limitTrack);
    expect(find.text('Daily limit · 3 cans'), findsNothing);
    expect(
      tester.getSize(find.byKey(const ValueKey('trend-bar-2025-01-06'))),
      limit,
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('trend-bar-2025-01-02'))),
      limit,
    );
    final partiallyUsed = tester.getSize(
      find.byKey(const ValueKey('trend-bar-2025-01-05')),
    );
    expect(partiallyUsed.height / limit.height, closeTo(2 / 3, 0.001));
    expect(find.byKey(const ValueKey('trend-slip-2025-01-04')), findsOneWidget);
    expect(find.byKey(const ValueKey('trend-bar-2025-01-04')), findsNothing);
    expect(find.byKey(const ValueKey('trend-bar-2025-01-03')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('trend-day-2025-01-02')));
    await tester.pumpAndSettle();
    expect(find.text('0 cans · Under limit'), findsOneWidget);

    await tester.tap(find.text('1 Year'));
    await tester.pumpAndSettle();
    expect(find.text('3 cans'), findsOneWidget);
    expect(
      find.text('1.83 cans average allowance left · 6 eligible days · 2 slips'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('trend-slip-2025-01-01')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Trend shows the monthly yes/no success rate', (tester) async {
    await _pumpTrend(
      tester,
      Habit(
        id: 'smoke',
        name: 'Smoking',
        type: HabitType.quit,
        trackingMode: TrackingMode.yesNo,
        startDate: DateTime(2025, 1),
        noteSlipDays: {'2025-01-03', '2025-01-07'},
      ),
      DateTime(2025, 1, 6),
    );
    await tester.tap(find.text('1 Year'));
    await tester.pumpAndSettle();
    expect(find.text('100%'), findsOneWidget);
    expect(
      find.text('83.33% · 5 successful days out of 6 · 1 slip'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('trend-bar-2025-01-01')), findsOneWidget);
    expect(find.byKey(const ValueKey('trend-bar-2024-12-01')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('detail cards show the configured repeat schedule', (
    tester,
  ) async {
    const buildHabit = Habit(id: 'read', name: 'Read');
    const quitHabit = Habit(id: 'soda', name: 'Soda', type: HabitType.quit);
    final schedules = [
      (buildHabit, 'No repeat goal'),
      (buildHabit.copyWith(goalPeriod: GoalPeriod.daily), 'Every day'),
      (buildHabit.copyWith(goalPeriod: GoalPeriod.specificDays), 'Mon–Fri'),
      (
        buildHabit.copyWith(goalPeriod: GoalPeriod.everyFewDays),
        'Every 5 days',
      ),
      (quitHabit, 'Slip-free days'),
      (quitHabit.copyWith(quitLimit: 2), 'Everyday'),
    ];

    for (final (habit, label) in schedules) {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: HabitDetailScreen(
            key: ValueKey(label),
            habit: habit,
            repository: _MemoryHabitRepository(),
            onEdit: () async => null,
            onTrackDay: (_) async => null,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Repeat'), findsOneWidget);
      expect(find.text(label), findsOneWidget);
    }
  });

  testWidgets('detail cards stack at larger text sizes on narrow screens', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const streakLabel = '2 days';
    const repeatLabel = 'Mon, Tue, Wed, Thu, Fri, Sat';
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: 2,
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 22),
            child: HabitProgressIndicators(
              streakLabel: streakLabel,
              goalTitle: 'Repeat',
              goalLabel: repeatLabel,
              goalReached: false,
              color: Color(0xFFA4E635),
            ),
          ),
        ),
      ),
    );

    final streak = tester.getRect(find.text(streakLabel));
    final repeat = tester.getRect(find.text(repeatLabel));
    expect(repeat.top, greaterThan(streak.bottom));
    expect(repeat.right, lessThanOrEqualTo(320));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Today cards wrap measured progress and show the daily bar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final today = DateTime.now();
    final habit = Habit(
      id: 'water',
      name: 'Drink water',
      colorValue: 0xFF4CAF50,
      trackingMode: TrackingMode.measure,
      target: 1000,
      unit: 'millilitres',
      dailyCounts: {
        dayKey(today): 300.5,
        dayKey(shiftHabitDay(today, -1)): 1000,
      },
    );
    final repository = _MemoryHabitRepository()..habits = [habit];

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: HomeScreen(repository: repository),
      ),
    );
    await tester.pumpAndSettle();

    final subtitle = find.text('300.5 / 1000 millilitres today');
    final name = find.text('Drink water');
    expect(subtitle, findsOneWidget);
    expect(
      tester.getTopLeft(subtitle).dy,
      greaterThan(tester.getBottomLeft(name).dy),
    );
    expect(
      tester.getSize(subtitle).height,
      greaterThan(tester.getSize(name).height),
    );
    expect(find.byType(HabitHeatmap), findsNothing);
    final bar = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(bar.value, closeTo(0.3005, 0.0001));
    expect(bar.color, Color(habit.colorValue));
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('View'));
    await tester.pumpAndSettle();
    await tester.tap(_viewMenuItem('Heatmaps'));
    await tester.pumpAndSettle();
    final heatmap = find.byType(HabitHeatmap);
    expect(heatmap, findsOneWidget);
    expect(
      tester.widget<HabitHeatmap>(heatmap).endDate,
      DateUtils.dateOnly(today),
    );
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(subtitle, findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('View'));
    await tester.pumpAndSettle();
    await tester.tap(_viewMenuItem('Progress bars'));
    await tester.pumpAndSettle();
    expect(heatmap, findsNothing);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
  });

  testWidgets(
    'Today category filter combines with dates, completion and views',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final today = DateUtils.dateOnly(DateTime.now());
      final yesterday = shiftHabitDay(today, -1);
      const custom = (
        id: 'outdoor',
        name: 'Weekly outdoor conditioning programme',
        emoji: '🌳',
      );
      final fitness = presetHabitCategories.firstWhere(
        (item) => item.id == 'fitness',
      );
      final run = Habit(
        id: 'run',
        name: 'Run',
        startDate: today,
        dailyCounts: {dayKey(today): 1},
        categories: [custom, fitness],
      );
      final stretch = Habit(
        id: 'stretch',
        name: 'Stretch',
        startDate: yesterday,
        categories: [fitness],
      );
      final read = Habit(id: 'read', name: 'Read', startDate: yesterday);
      final repository =
          _MemoryHabitRepository()..habits = [run, stretch, read];
      await tester.pumpWidget(RizeApp(repository: repository));
      await tester.pumpAndSettle();

      final categoryFilters = find.byKey(const Key('today-category-filters'));
      final viewButton = find.byTooltip('Change habit view');
      Finder categoryOption(String label) => find.byWidgetPredicate(
        (widget) => widget is ChoiceChip && widget.tooltip == label,
      );

      Future<void> openMenu(Finder button) async {
        await tester.tap(button);
        await tester.pumpAndSettle();
      }

      Future<void> chooseOption(Finder option) async {
        await tester.tap(option);
        await tester.pumpAndSettle();
      }

      expect(find.text('Read'), findsOneWidget);
      final fitnessOption = categoryOption('Fitness');
      final customOption = categoryOption(custom.name);
      expect(categoryOption('All categories'), findsNothing);
      expect(tester.widget<ChoiceChip>(fitnessOption).selected, isFalse);
      expect(
        tester.getTopLeft(fitnessOption).dx,
        lessThan(tester.getTopLeft(customOption).dx),
      );
      expect(
        tester.getTopRight(customOption).dx,
        greaterThan(tester.getTopRight(categoryFilters).dx),
      );
      await tester.drag(categoryFilters, const Offset(-240, 0));
      await tester.pumpAndSettle();
      await chooseOption(customOption.hitTestable());
      expect(tester.widget<ChoiceChip>(customOption).selected, isTrue);
      expect(
        tester.getCenter(categoryFilters).dy,
        tester.getCenter(viewButton).dy,
      );
      expect(
        tester.getTopLeft(categoryFilters).dx,
        greaterThan(tester.getTopRight(viewButton).dx),
      );
      expect(tester.getTopRight(categoryFilters).dx, lessThanOrEqualTo(300));
      expect(tester.takeException(), isNull);
      expect(find.text('Run'), findsOneWidget);
      expect(find.text('Stretch'), findsNothing);
      expect(find.text('Read'), findsNothing);
      expect(_timelineProgress(tester, today), closeTo(1 / 3, 0.001));

      await _selectEarlierTimelineDate(tester, yesterday);
      final emptyMessage = find.text('No matching habits in ${custom.name}');
      expect(emptyMessage, findsOneWidget);
      await tester.tap(_timelineDate(today));
      await tester.pumpAndSettle();

      final completionButton = find.byTooltip('Filter habits');
      Finder completionOption(String label) => find.widgetWithText(
        CheckedPopupMenuItem<HabitCompletionFilter>,
        label,
      );
      await openMenu(completionButton);
      await chooseOption(completionOption('Not done'));
      expect(emptyMessage, findsOneWidget);
      await openMenu(completionButton);
      await chooseOption(completionOption('Done'));
      expect(find.text('Run'), findsOneWidget);

      await openMenu(viewButton);
      await chooseOption(_viewMenuItem('Heatmaps'));
      expect(find.byType(HabitHeatmap), findsOneWidget);
      expect(find.text('Run'), findsOneWidget);
      await openMenu(viewButton);
      await chooseOption(_viewMenuItem('Last 5 days'));
      expect(find.byType(RecentHabitsTable), findsOneWidget);
      await openMenu(completionButton);
      await chooseOption(completionOption('All'));
      expect(find.text('Run'), findsOneWidget);
      expect(find.text('Stretch'), findsNothing);
      expect(find.text('Read'), findsNothing);

      expect(tester.widget<ChoiceChip>(customOption).selected, isTrue);
      await chooseOption(customOption.hitTestable());
      expect(tester.widget<ChoiceChip>(customOption).selected, isFalse);
      expect(find.text('Stretch'), findsOneWidget);
      expect(find.text('Read'), findsOneWidget);

      await tester.drag(categoryFilters, const Offset(240, 0));
      await tester.pumpAndSettle();

      await chooseOption(fitnessOption);
      expect(find.text('Run'), findsOneWidget);
      expect(find.text('Stretch'), findsOneWidget);
      expect(find.text('Read'), findsNothing);

      await tester.drag(categoryFilters, const Offset(-240, 0));
      await tester.pumpAndSettle();
      await chooseOption(customOption.hitTestable());
      expect(tester.widget<ChoiceChip>(fitnessOption).selected, isFalse);
      expect(tester.widget<ChoiceChip>(customOption).selected, isTrue);
      expect(find.text('Run'), findsOneWidget);
      expect(find.text('Stretch'), findsNothing);
      expect(find.text('Read'), findsNothing);

      repository.habits = [
        run.copyWith(categories: [fitness]),
        stretch,
        read,
      ];
      final refresh =
          tester
              .state<RefreshIndicatorState>(find.byType(RefreshIndicator))
              .show();
      await tester.pumpAndSettle();
      await refresh;
      expect(customOption, findsNothing);
      expect(tester.widget<ChoiceChip>(fitnessOption).selected, isFalse);
      expect(find.text('Read'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Last 5 days keeps a fixed range and tracks the tapped date', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final today = DateUtils.dateOnly(DateTime.now());
    final yesterday = shiftHabitDay(today, -1);
    final habit = Habit(id: 'read', name: 'Read', startDate: yesterday);
    final repository = _MemoryHabitRepository()..habits = [habit];
    await tester.pumpWidget(RizeApp(repository: repository));
    await tester.pumpAndSettle();

    Future<void> chooseView(String label) async {
      await tester.tap(find.text('View'));
      await tester.pumpAndSettle();
      await tester.tap(_viewMenuItem(label));
      await tester.pumpAndSettle();
    }

    final timeline = find.byKey(const Key('today-week-timeline'));
    await tester.drag(timeline, const Offset(235, 0));
    await tester.pumpAndSettle();
    await tester.tap(_timelineDate(shiftHabitDay(today, -7)));
    await tester.pumpAndSettle();
    await chooseView('Last 5 days');
    expect(timeline, findsNothing);
    expect(find.text('Last 5 days'), findsOneWidget);
    expect(find.text('1 habit'), findsOneWidget);
    expect(find.text('🔥0'), findsOneWidget);
    for (var offset = -4; offset <= 0; offset++) {
      final day = shiftHabitDay(today, offset);
      final marker = find.byKey(ValueKey('recent-read-${dayKey(day)}'));
      final rect = tester.getRect(marker);
      expect(rect.left, greaterThanOrEqualTo(20));
      expect(rect.right, lessThanOrEqualTo(300));
      expect(rect.height, greaterThanOrEqualTo(48));
      if (offset < -1) {
        final cell = tester.widget<InkWell>(marker);
        expect(cell.onTap, isNull);
        expect(cell.onLongPress, isNull);
      }
    }
    final marker = find.byKey(ValueKey('recent-read-${dayKey(yesterday)}'));
    final tile = find.descendant(of: marker, matching: find.byType(Container));
    expect(tester.widget<Container>(tile).child, isNull);
    await tester.tap(marker);
    await tester.pumpAndSettle();
    expect(repository.habits.single.countOn(yesterday), 1);
    expect(repository.habits.single.countOn(today), 0);
    expect(
      tester.widget<Text>(find.text('🔥1')).semanticsLabel,
      '1 day streak',
    );
    await tester.longPress(marker);
    await tester.pumpAndSettle();
    final input = find.byKey(const Key('tracking-count'));
    expect(tester.widget<TextField>(input).controller!.text, '1');
    await tester.enterText(input, '2');
    await tester.tap(find.byKey(const Key('tracking-save')));
    await tester.pumpAndSettle();
    expect(repository.habits.single.countOn(yesterday), 2);
    expect(repository.habits.single.countOn(today), 0);

    await tester.tap(find.text('Read'));
    await tester.pumpAndSettle();
    expect(find.text('1 day'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await chooseView('Heatmaps');
    expect(timeline, findsOneWidget);
    expect(_timelineDate(today).hitTestable(), findsOneWidget);
    expect(find.byType(HabitHeatmap), findsOneWidget);
    await chooseView('Progress bars');
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Last 5 days includes both months when the range crosses a boundary',
    (tester) async {
      tester.view.physicalSize = const Size(320, 600);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: RecentHabitsTable(
              today: DateTime(2026, 11, 2),
              habits: const [Habit(id: 'walk', name: 'Walk')],
              isActiveOn: (_, _) => true,
              onOpenHabit: (_) {},
              onTrackDay: (_, _) {},
              onEditDay: (_, _) {},
            ),
          ),
        ),
      );
      expect(find.text('Oct 29 – Nov 2'), findsOneWidget);
      expect(
        tester.getRect(find.text('Oct 29 – Nov 2')).right,
        tester.getRect(find.byType(Table)).right,
      );
      for (final day in [29, 30, 31, 1, 2]) {
        final date = DateTime(2026, day > 2 ? 10 : 11, day);
        final dateLabel = find.text('$day');
        final marker = find.byKey(ValueKey('recent-walk-${dayKey(date)}'));
        expect(
          tester.getCenter(dateLabel).dx,
          closeTo(tester.getCenter(marker).dx, 0.1),
        );
      }
      expect(
        tester.widget<Text>(find.text('2')).style?.color,
        Theme.of(tester.element(find.text('2'))).colorScheme.primary,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Today header fits seven dates and all completion filters', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 600);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final today = DateTime(2027, 1, 7);
    var selectedDay = today;
    var filter = HabitCompletionFilter.all;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: StatefulBuilder(
              builder:
                  (context, setState) => TodayTimeline(
                    today: today,
                    selectedDay: selectedDay,
                    completionForDay: (day) => (completed: 2, active: 3),
                    onSelectDay: (day) => setState(() => selectedDay = day),
                    onAddHabit: () {},
                    filter: filter,
                    onFilterChanged: (value) => setState(() => filter = value),
                  ),
            ),
          ),
        ),
      ),
    );

    expect(tester.getCenter(find.text('Today')).dx, closeTo(160, 1));
    expect(find.text('January 2027'), findsOneWidget);
    expect(find.byTooltip('Add habit'), findsOneWidget);
    for (var day = 4; day <= 10; day++) {
      final bounds = tester.getRect(_timelineDate(DateTime(2027, 1, day)));
      expect(bounds.left, greaterThanOrEqualTo(20));
      expect(bounds.right, lessThanOrEqualTo(300));
    }
    expect(_timelineProgress(tester, today), closeTo(2 / 3, 0.001));
    expect(
      find.byTooltip(
        'Thursday, January 7, 2027 · 67% complete (2 of 3 habits)',
      ),
      findsOneWidget,
    );

    final tomorrow = shiftHabitDay(today, 1);
    final yesterday = shiftHabitDay(today, -1);
    expect(_timelineProgress(tester, yesterday), closeTo(2 / 3, 0.001));
    for (final offset in [1, 2, 3]) {
      expect(
        find.descendant(
          of: _timelineDate(shiftHabitDay(today, offset)),
          matching: find.byType(CircularProgressIndicator),
        ),
        findsNothing,
      );
    }
    expect(
      tester.widget<Semantics>(_timelineDate(tomorrow)).properties.enabled,
      isFalse,
    );
    await tester.tap(_timelineDate(tomorrow), warnIfMissed: false);
    expect(selectedDay, today);

    final menu = find.byType(CheckedPopupMenuItem<HabitCompletionFilter>);
    for (final choice in [
      HabitCompletionFilter.done,
      HabitCompletionFilter.notDone,
      HabitCompletionFilter.all,
    ]) {
      await tester.tap(find.byTooltip('Filter habits'));
      await tester.pumpAndSettle();
      final items = tester
          .widgetList<CheckedPopupMenuItem<HabitCompletionFilter>>(menu);
      expect(items.map((item) => item.value), HabitCompletionFilter.values);
      expect(items.singleWhere((item) => item.checked).value, filter);
      await tester.tap(
        find.widgetWithText(
          CheckedPopupMenuItem<HabitCompletionFilter>,
          choice.label(tester.element(find.byType(TodayTimeline))),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(choice.label(tester.element(find.byType(TodayTimeline)))),
        findsOneWidget,
      );
      expect(tester.getCenter(find.text('Today')).dx, closeTo(160, 1));
      expect(selectedDay, today);
    }

    final timeline = find.byKey(const Key('today-week-timeline'));
    await tester.drag(timeline, const Offset(235, 0));
    await tester.pumpAndSettle();
    final newYearRange = find.text('Dec 28, 2026 – Jan 3, 2027');
    expect(find.text('December – January'), findsNothing);
    expect(newYearRange, findsOneWidget);
    expect(selectedDay, today);

    final pastDay = DateTime(2027, 1, 2);
    await tester.tap(_timelineDate(pastDay));
    await tester.pumpAndSettle();
    expect(selectedDay, pastDay);
    expect(newYearRange, findsOneWidget);
    expect(_timelineProgress(tester, pastDay), closeTo(2 / 3, 0.001));

    await tester.drag(timeline, const Offset(235, 0));
    await tester.pumpAndSettle();
    expect(find.text('December'), findsOneWidget);
    final pastRange = find.text('21 – 27, 2026');
    expect(pastRange, findsOneWidget);
    expect(selectedDay, pastDay);

    for (var week = 0; week < 3; week++) {
      await tester.drag(timeline, const Offset(235, 0));
      await tester.pumpAndSettle();
    }
    final crossMonthRange = find.text('Nov 30 – Dec 6');
    expect(crossMonthRange, findsOneWidget);
    expect(find.text('2026'), findsOneWidget);

    await tester.tap(crossMonthRange);
    await tester.pumpAndSettle();
    expect(find.text('January 2027'), findsOneWidget);
    expect(selectedDay, today);
    expect(_timelineDate(today).hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Today filters active habits by the selected date across views', (
    tester,
  ) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final yesterday = shiftHabitDay(today, -1);
    final earlier = shiftHabitDay(today, -2);
    final repository =
        _MemoryHabitRepository()
          ..habits = [
            Habit(
              id: 'read',
              name: 'Read',
              startDate: today,
              dailyCounts: {dayKey(today): 1},
            ),
            Habit(
              id: 'water',
              name: 'Drink water',
              target: 2,
              startDate: earlier,
              dailyCounts: {
                dayKey(today): 1,
                dayKey(yesterday): 1,
                dayKey(earlier): 2,
              },
            ),
            Habit(
              id: 'soda',
              name: 'Limit soda',
              type: HabitType.quit,
              startDate: earlier,
              trackingMode: TrackingMode.yesNo,
              noteSlipDays: {dayKey(today), dayKey(yesterday)},
            ),
          ];
    await tester.pumpWidget(RizeApp(repository: repository));
    await tester.pumpAndSettle();

    Future<void> filterBy(String label) async {
      await tester.tap(find.byTooltip('Filter habits'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(CheckedPopupMenuItem<HabitCompletionFilter>, label),
      );
      await tester.pumpAndSettle();
    }

    Future<void> switchView(String label) async {
      await tester.tap(find.byTooltip('Change habit view'));
      await tester.pumpAndSettle();
      await tester.tap(_viewMenuItem(label));
      await tester.pumpAndSettle();
    }

    expect(find.text('Read'), findsOneWidget);
    expect(find.text('Drink water'), findsOneWidget);
    expect(find.text('Limit soda'), findsOneWidget);
    await filterBy('Done');
    expect(find.text('Read'), findsOneWidget);
    expect(find.text('Drink water'), findsNothing);
    expect(find.text('Limit soda'), findsNothing);
    expect(_timelineProgress(tester, today), closeTo(1 / 3, 0.001));

    await _selectEarlierTimelineDate(tester, yesterday);
    expect(find.text('No done habits on this date'), findsOneWidget);
    await filterBy('Not done');
    expect(find.text('Read'), findsNothing);
    expect(find.text('Drink water'), findsOneWidget);
    expect(find.text('Limit soda'), findsOneWidget);

    final waterCard =
        find
            .ancestor(
              of: find.text('Drink water'),
              matching: find.byType(InkWell),
            )
            .first;
    await tester.tap(
      find.descendant(
        of: waterCard,
        matching: find.byTooltip('Track this date'),
      ),
    );
    await tester.pumpAndSettle();
    expect(repository.habits[1].countOn(yesterday), 2);
    expect(find.text('Drink water'), findsNothing);
    expect(find.text('Limit soda'), findsOneWidget);
    expect(_timelineProgress(tester, yesterday), 0.5);

    await _selectEarlierTimelineDate(tester, earlier);
    expect(find.text('No unfinished habits on this date'), findsOneWidget);
    await switchView('Heatmaps');
    expect(find.byTooltip('Filter habits'), findsOneWidget);
    expect(find.text('No unfinished habits on this date'), findsOneWidget);
    await switchView('Last 5 days');
    final recentTable = find.byType(RecentHabitsTable);
    final table = find.descendant(
      of: recentTable,
      matching: find.byType(Table),
    );
    final filterMenu = find.byTooltip('Filter habits');
    expect(
      find.descendant(of: filterMenu, matching: find.text('Not done')),
      findsOneWidget,
    );
    expect(find.text('Read'), findsNothing);
    expect(find.text('Drink water'), findsOneWidget);
    expect(find.text('Limit soda'), findsOneWidget);

    final header = tester.widget<Table>(table).children.first;
    expect(header.children, hasLength(6));
    final headingOpacities = header.children.skip(1).cast<Opacity>();
    expect(headingOpacities.map((heading) => heading.opacity), [
      0.6,
      0.6,
      0.6,
      0.6,
      1,
    ]);
    final todayHeading = headingOpacities.last.child as Center;
    expect((todayHeading.child as Container).decoration, isNotNull);

    Finder waterCell(DateTime date) =>
        find.byKey(ValueKey('recent-water-${dayKey(date)}'));
    double waterCellOpacity(DateTime date) =>
        tester
            .widget<Opacity>(
              find
                  .ancestor(of: waterCell(date), matching: find.byType(Opacity))
                  .first,
            )
            .opacity;
    expect(waterCellOpacity(shiftHabitDay(earlier, -1)), 0.6);
    expect(waterCellOpacity(yesterday), 1);
    expect(waterCellOpacity(today), 1);
    // Editing an earlier date must leave the row visible.
    final oldest = shiftHabitDay(today, -4);
    expect(tester.widget<InkWell>(waterCell(oldest)).onTap, isNull);
    await tester.tap(find.byKey(ValueKey('recent-soda-${dayKey(yesterday)}')));
    await tester.pumpAndSettle();
    expect(repository.habits[2].isCompleteOn(yesterday), isTrue);
    expect(find.text('Limit soda'), findsOneWidget);
    await tester.tap(waterCell(today));
    await tester.pumpAndSettle();
    expect(find.text('Drink water'), findsNothing);
    await tester.tap(find.byKey(ValueKey('recent-soda-${dayKey(today)}')));
    await tester.pumpAndSettle();
    expect(find.text('No unfinished habits today'), findsOneWidget);
    expect(tester.widget<Table>(table).children.single.children, hasLength(6));

    await filterBy('Done');
    expect(find.text('Read'), findsOneWidget);
    expect(find.text('Drink water'), findsOneWidget);
    expect(find.text('Limit soda'), findsOneWidget);
    expect(waterCellOpacity(yesterday), waterCellOpacity(today));
    await switchView('Progress bars');
    expect(
      find.descendant(
        of: find.byTooltip('Filter habits'),
        matching: find.text('Done'),
      ),
      findsOneWidget,
    );
    expect(find.text('Read'), findsOneWidget);
    expect(find.text('Drink water'), findsOneWidget);
    expect(find.text('Limit soda'), findsOneWidget);
  });

  testWidgets(
    'Today timeline updates historical progress and applies the edit window',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 664));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final today = DateUtils.dateOnly(DateTime.now());
      final editable = shiftHabitDay(today, -7);
      final readOnly = shiftHabitDay(today, -8);
      final repository =
          _MemoryHabitRepository()
            ..habits = [
              Habit(
                id: 'read',
                name: 'Read',
                target: 2,
                startDate: readOnly,
                dailyCounts: {dayKey(editable): 2, dayKey(readOnly): 1},
              ),
              Habit(
                id: 'water',
                name: 'Drink water',
                target: 2,
                startDate: readOnly,
                dailyCounts: {dayKey(editable): 1, dayKey(today): 2},
              ),
              Habit(
                id: 'soda',
                name: 'Limit soda',
                type: HabitType.quit,
                quitLimit: 3,
                startDate: readOnly,
                noteSlipDays: {dayKey(editable)},
              ),
              Habit(id: 'walk', name: 'Walk', startDate: today),
            ];
      await tester.pumpWidget(RizeApp(repository: repository));
      await tester.pumpAndSettle();

      expect(_timelineProgress(tester, today), 0.5);
      expect(find.text('Walk'), findsOneWidget);
      await _selectEarlierTimelineDate(tester, editable);
      expect(find.text('Walk'), findsNothing);
      expect(find.text('Slip recorded · 0 / 3 times'), findsOneWidget);
      expect(_timelineProgress(tester, editable), closeTo(1 / 3, 0.001));
      final neighboringDay = shiftHabitDay(
        editable,
        editable.weekday == DateTime.sunday ? -1 : 1,
      );
      expect(_timelineProgress(tester, neighboringDay), closeTo(1 / 3, 0.001));
      final waterCard =
          find
              .ancestor(
                of: find.text('Drink water'),
                matching: find.byType(InkWell),
              )
              .first;
      await tester.tap(
        find.descendant(
          of: waterCard,
          matching: find.byTooltip('Track this date'),
        ),
      );
      await tester.pumpAndSettle();
      expect(repository.habits[1].countOn(editable), 2);
      expect(repository.habits[1].countOn(today), 2);
      expect(_timelineProgress(tester, editable), closeTo(2 / 3, 0.001));
      expect(_timelineProgress(tester, neighboringDay), closeTo(1 / 3, 0.001));

      await _selectEarlierTimelineDate(tester, readOnly);
      expect(
        find.text('Read-only · Tracking is available for the past 7 days.'),
        findsOneWidget,
      );
      final disabled = find.byWidgetPredicate(
        (widget) =>
            widget is IconButton &&
            widget.tooltip == 'Tracking unavailable for this date',
      );
      expect(disabled, findsNWidgets(3));
      expect(
        tester
            .widgetList<IconButton>(disabled)
            .every((button) => button.onPressed == null),
        isTrue,
      );
      await tester.tap(disabled.first, warnIfMissed: false);
      await tester.longPress(disabled.first, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tracking-save')), findsNothing);
      expect(repository.habits.first.countOn(readOnly), 1);
      expect(_timelineProgress(tester, readOnly), closeTo(1 / 3, 0.001));

      await tester.tap(find.byTooltip('Back to today'));
      await tester.pumpAndSettle();
      expect(_timelineDate(today).hitTestable(), findsOneWidget);
      expect(_timelineProgress(tester, today), 0.5);
      expect(find.text('Walk'), findsOneWidget);
      expect(disabled, findsNothing);
    },
  );

  testWidgets(
    'Today timeline preserves older records and handles an empty day',
    (tester) async {
      final today = DateUtils.dateOnly(DateTime.now());
      final history = shiftHabitDay(today, -3);
      final emptyDay = shiftHabitDay(today, -10);
      final repository =
          _MemoryHabitRepository()
            ..habits = [
              Habit(
                id: 'legacy',
                name: 'Legacy build',
                dailyCounts: {dayKey(shiftHabitDay(history, -1)): 1},
              ),
              Habit(
                id: 'slip',
                name: 'Recorded slip',
                type: HabitType.quit,
                trackingMode: TrackingMode.yesNo,
                startDate: today,
                noteSlipDays: {dayKey(history)},
              ),
              const Habit(id: 'unknown', name: 'No history yet'),
            ];
      await tester.pumpWidget(RizeApp(repository: repository));
      await tester.pumpAndSettle();

      await _selectEarlierTimelineDate(tester, history);
      expect(find.text('Legacy build'), findsOneWidget);
      expect(find.text('Recorded slip'), findsOneWidget);
      expect(find.text('No history yet'), findsNothing);
      expect(_timelineProgress(tester, history), 0);
      expect(
        tester.widget<Semantics>(_timelineDate(history)).properties.value,
        '0% complete (0 of 2 habits)',
      );

      await _selectEarlierTimelineDate(tester, emptyDay);
      expect(find.text('No habits on this date'), findsOneWidget);
      expect(_timelineProgress(tester, emptyDay), 0);
      expect(
        tester.widget<Semantics>(_timelineDate(emptyDay)).properties.value,
        '0% complete (0 of 0 habits)',
      );
    },
  );

  testWidgets('quit heatmaps use the habit colour and leave slip days dark', (
    tester,
  ) async {
    final today = DateTime.now();
    final slipDay = today.subtract(const Duration(days: 1));
    final repository =
        _MemoryHabitRepository()
          ..habits = [
            Habit(
              id: 'quit-soda',
              name: 'Quit soda',
              type: HabitType.quit,
              colorValue: AppColors.burntOrange.toARGB32(),
              startDate: today,
              dailyCounts: {
                dayKey(slipDay): 1,
                dayKey(today.subtract(const Duration(days: 2))): 0,
              },
            ),
          ];

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: HomeScreen(repository: repository),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quit soda'));
    await tester.pumpAndSettle();

    await _scrollToHabitDetail(tester, find.byType(HabitHeatmap));
    final slip = tester.widget<Container>(
      find.byKey(ValueKey('habit-heatmap-${dayKey(slipDay)}')),
    );
    final slipFreeDay = tester.widget<Container>(
      find.byKey(
        ValueKey(
          'habit-heatmap-${dayKey(today.subtract(const Duration(days: 2)))}',
        ),
      ),
    );
    expect(
      (slip.decoration! as BoxDecoration).color,
      Theme.of(
        tester.element(find.byType(HabitHeatmap)),
      ).scaffoldBackgroundColor,
    );
    expect(
      (slipFreeDay.decoration! as BoxDecoration).color,
      AppColors.burntOrange,
    );
  });

  testWidgets('quit-habit calendar distinguishes slips from slip-free days', (
    tester,
  ) async {
    final today = DateTime.now();
    final previousMonth = DateTime(today.year, today.month - 1);
    final slipDay = DateTime(previousMonth.year, previousMonth.month, 2);
    final soberDay = DateTime(previousMonth.year, previousMonth.month, 3);
    final habit = Habit(
      id: 'quit-soda',
      name: 'Quit soda',
      type: HabitType.quit,
      colorValue: AppColors.burntOrange.toARGB32(),
      startDate: today,
      dailyCounts: {dayKey(slipDay): 1, dayKey(soberDay): 0},
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: HabitDetailScreen(
          habit: habit,
          repository: _MemoryHabitRepository(),
          onEdit: () async => null,
          onTrackDay: (_) async => null,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _scrollToHabitDetail(tester, find.byTooltip('Previous month'));
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();

    Finder marker(DateTime day, IconData icon) => find.descendant(
      of: find.byKey(ValueKey('calendar-day-${dayKey(day)}')),
      matching: find.byIcon(icon),
    );

    expect(marker(slipDay, Icons.close_rounded), findsOneWidget);
    expect(
      tester.widget<Icon>(marker(soberDay, Icons.check_rounded)).color,
      AppColors.burntOrange,
    );
  });

  testWidgets('calendar shows build ratios and updates them after tracking', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final today = DateTime.now();
    final month = DateTime(today.year, today.month - 1);
    final partialDay = DateTime(month.year, month.month, 2);
    final completeDay = shiftHabitDay(partialDay, 1);
    final emptyDay = shiftHabitDay(completeDay, 1);
    final freeDay = shiftHabitDay(
      month,
      7 + (DateTime.saturday - month.weekday) % 7,
    );
    final adjacentDay = DateTime(today.year, today.month);
    final futureDay = DateTime(today.year, today.month + 1, 2);
    var habit = Habit(
      id: 'walk',
      name: 'Walk',
      target: 5.5,
      trackingMode: TrackingMode.measure,
      unit: 'km',
      goalPeriod: GoalPeriod.specificDays,
      startDate: month,
      dailyCounts: {
        dayKey(partialDay): 2.25,
        dayKey(completeDay): 12500,
        dayKey(adjacentDay): 5.5,
        dayKey(futureDay): 5.5,
      },
    );
    final repository =
        _MemoryHabitRepository()
          ..notes[dayKey(partialDay)] = 'Walked before breakfast';

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        builder:
            (context, child) => MediaQuery.withClampedTextScaling(
              minScaleFactor: 1.5,
              child: child!,
            ),
        home: HabitDetailScreen(
          habit: habit,
          repository: repository,
          onEdit: () async => null,
          onTrackDay: (day) async => habit = habit.setCount(day, 5.5),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _scrollToHabitDetail(tester, find.byTooltip('Previous month'));
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();

    Finder cell(DateTime day) =>
        find.byKey(ValueKey('calendar-day-${dayKey(day)}'));
    Finder inCell(DateTime day, Finder matching) =>
        find.descendant(of: cell(day), matching: matching);
    Finder bar(DateTime day) =>
        inCell(day, find.byType(LinearProgressIndicator));

    expect(inCell(partialDay, find.text('2.25/5.5')), findsOneWidget);
    expect(
      inCell(partialDay, find.byIcon(Icons.notes_rounded)),
      findsOneWidget,
    );
    expect(
      tester.widget<LinearProgressIndicator>(bar(partialDay)).value,
      closeTo(2.25 / 5.5, 0.001),
    );
    expect(inCell(completeDay, find.text('12.5k/5.5')), findsOneWidget);
    expect(tester.widget<LinearProgressIndicator>(bar(completeDay)).value, 1);
    expect(
      find.bySemanticsLabel(RegExp('12500 of 5.5 km.*Daily goal reached')),
      findsOneWidget,
    );
    expect(inCell(emptyDay, find.text('0/5.5')), findsOneWidget);
    expect(tester.widget<LinearProgressIndicator>(bar(emptyDay)).value, 0);
    expect(bar(adjacentDay), findsNothing);
    expect(tester.widget<LinearProgressIndicator>(bar(freeDay)).value, 0);
    expect(inCell(freeDay, find.text('0/5.5')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Free day')), findsNothing);

    final lastDay = shiftHabitDay(month, 42 - month.weekday);
    expect(
      tester.getRect(cell(lastDay)).bottom,
      closeTo(tester.getRect(find.byType(PageView)).bottom, 0.01),
    );
    await tester.tap(cell(partialDay));
    await tester.pumpAndSettle();
    expect(inCell(partialDay, find.text('5.5/5.5')), findsOneWidget);
    expect(tester.widget<LinearProgressIndicator>(bar(partialDay)).value, 1);

    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byTooltip('Next month'));
      await tester.pumpAndSettle();
    }
    expect(cell(futureDay), findsOneWidget);
    expect(bar(futureDay), findsNothing);
  });

  testWidgets('quit calendar bars show the remaining daily allowance', (
    tester,
  ) async {
    final now = DateTime.now();
    final month = DateTime(now.year, now.month - 1);
    final start = DateTime(month.year, month.month, 2);
    final habit = Habit(
      id: 'soda',
      name: 'Limit soda',
      type: HabitType.quit,
      quitLimit: 5,
      startDate: start,
      dailyCounts: {
        dayKey(shiftHabitDay(start, 1)): 2,
        dayKey(shiftHabitDay(start, 2)): 5,
        dayKey(shiftHabitDay(start, 3)): 7,
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: HabitDetailScreen(
          habit: habit,
          repository: _MemoryHabitRepository(),
          onEdit: () async => null,
          onTrackDay: (_) async => null,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _scrollToHabitDetail(tester, find.byTooltip('Previous month'));
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();

    expect(
      find.text('Amount / limit · Bar shows how much is left'),
      findsOneWidget,
    );
    for (final (offset, label, remaining) in [
      (0, '0/5', 1.0),
      (1, '2/5', 0.6),
      (2, '5/5', 0.0),
      (3, '7/5', 0.0),
    ]) {
      final day = shiftHabitDay(start, offset);
      final cell = find.byKey(ValueKey('calendar-day-${dayKey(day)}'));
      expect(
        find.descendant(of: cell, matching: find.text(label)),
        findsOneWidget,
      );
      final bar = find.descendant(
        of: cell,
        matching: find.byType(LinearProgressIndicator),
      );
      expect(
        tester.widget<LinearProgressIndicator>(bar).value,
        closeTo(remaining, 0.001),
      );
      expect(
        find.descendant(of: cell, matching: find.byIcon(Icons.close_rounded)),
        offset >= 2 ? findsOneWidget : findsNothing,
      );
    }
  });

  testWidgets('calendar swipes keep the header fixed and navigation in sync', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final today = DateUtils.dateOnly(DateTime.now());
    final trackedDays = <DateTime>[];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: HabitDetailScreen(
          habit: Habit(id: 'calendar-swipe', name: 'Read'),
          repository: _MemoryHabitRepository(),
          onEdit: () async => null,
          onTrackDay: (day) async {
            trackedDays.add(day);
            return null;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    final pager = find.byType(PageView);
    await Scrollable.ensureVisible(tester.element(pager), alignment: 0.5);
    await tester.pumpAndSettle();
    final monthButton = find.widgetWithText(
      OutlinedButton,
      MaterialLocalizations.of(tester.element(pager)).formatMonthYear(today),
    );
    final headerPosition = tester.getTopLeft(monthButton);
    final weekdaysPosition = tester.getTopLeft(find.text('Mon'));
    final todayPosition = tester.getTopLeft(find.text('Today'));

    String monthLabel(int offset) => MaterialLocalizations.of(
      tester.element(pager),
    ).formatMonthYear(DateTime(today.year, today.month + offset));

    await tester.drag(pager, const Offset(-400, 0));
    await tester.pumpAndSettle();
    expect(find.text(monthLabel(1)), findsOneWidget);
    expect(
      tester.getTopLeft(find.widgetWithText(OutlinedButton, monthLabel(1))),
      headerPosition,
    );
    expect(tester.getTopLeft(find.text('Mon')), weekdaysPosition);
    expect(tester.getTopLeft(find.text('Today')), todayPosition);
    expect(trackedDays, isEmpty);

    await tester.drag(pager, const Offset(400, 0));
    await tester.pumpAndSettle();
    expect(find.text(monthLabel(0)), findsOneWidget);

    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(find.text(monthLabel(-1)), findsOneWidget);
    await tester.drag(pager, const Offset(-400, 0));
    await tester.pumpAndSettle();
    expect(find.text(monthLabel(0)), findsOneWidget);

    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle();
    expect(find.text(monthLabel(1)), findsOneWidget);
    await tester.tap(find.text('Today'));
    await tester.pumpAndSettle();
    expect(find.text(monthLabel(0)), findsOneWidget);
    expect(trackedDays, isEmpty);

    await tester.tap(find.byKey(ValueKey('calendar-day-${dayKey(today)}')));
    await tester.pumpAndSettle();
    expect(trackedDays, [today]);

    await tester.tap(find.widgetWithText(OutlinedButton, monthLabel(0)));
    await tester.pumpAndSettle();
    expect(find.text('Choose Date'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text(monthLabel(0)), findsOneWidget);
  });

  testWidgets('confirming an earlier quit date updates the start date', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final today = DateUtils.dateOnly(DateTime.now());
    final earlierDay = today.subtract(const Duration(days: 1));
    final habit = Habit(
      id: 'quit-soda',
      name: 'Quit soda',
      type: HabitType.quit,
      startDate: today,
    );
    DateTime? savedStartDate;

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: HabitDetailScreen(
          habit: habit,
          repository: _MemoryHabitRepository(),
          onEdit: () async => null,
          onTrackDay: (_) async => null,
          onSetStartDate: (day) async {
            savedStartDate = day;
            return habit.copyWith(startDate: day);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    final dayCell = find.byKey(ValueKey('calendar-day-${dayKey(earlierDay)}'));
    await _scrollToHabitDetail(tester, dayCell);
    await tester.tap(dayCell);
    await tester.pumpAndSettle();

    expect(find.text('Start tracking earlier?'), findsOneWidget);
    expect(savedStartDate, isNull);
    await tester.tap(find.textContaining('Start from '));
    await tester.pumpAndSettle();

    expect(savedStartDate, earlierDay);
  });

  testWidgets('canceling an earlier quit date leaves it unchanged', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final today = DateUtils.dateOnly(DateTime.now());
    final earlierDay = today.subtract(const Duration(days: 1));
    final habit = Habit(
      id: 'quit-soda',
      name: 'Quit soda',
      type: HabitType.quit,
      startDate: today,
    );
    var startDateWasSaved = false;
    var trackingWasCalled = false;

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: HabitDetailScreen(
          habit: habit,
          repository: _MemoryHabitRepository(),
          onEdit: () async => null,
          onTrackDay: (_) async {
            trackingWasCalled = true;
            return null;
          },
          onSetStartDate: (_) async {
            startDateWasSaved = true;
            return null;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    final dayCell = find.byKey(ValueKey('calendar-day-${dayKey(earlierDay)}'));
    await _scrollToHabitDetail(tester, dayCell);
    await tester.tap(dayCell);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(startDateWasSaved, isFalse);
    expect(trackingWasCalled, isFalse);
  });

  testWidgets('add-one tap opens the editor after reaching the build goal', (
    tester,
  ) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final repository =
        _MemoryHabitRepository()
          ..habits = [
            Habit(
              id: 'read',
              name: 'Read',
              target: 5,
              dailyCounts: {dayKey(today): 4},
            ),
          ];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: HomeScreen(repository: repository),
      ),
    );
    await tester.pumpAndSettle();

    final trackButton = find.byWidgetPredicate(
      (widget) => widget is IconButton && widget.tooltip == 'Track today',
    );
    IconButton button() => tester.widget<IconButton>(trackButton);
    Color? buttonFill() => button().style!.backgroundColor!.resolve({});
    expect(button().style!.shape!.resolve({}), isA<CircleBorder>());
    expect(buttonFill(), Colors.transparent);
    expect((button().icon as Icon).icon, Icons.add_rounded);

    await tester.tap(find.byTooltip('Track today'));
    await tester.pumpAndSettle();
    expect(repository.habits.single.countOn(today), 5);
    expect(buttonFill(), Color(repository.habits.single.colorValue));
    expect((button().icon as Icon).icon, Icons.check_rounded);
    expect(find.byKey(const Key('tracking-count')), findsNothing);

    await tester.tap(find.byTooltip('Track today'));
    await tester.pumpAndSettle();
    final input = find.byKey(const Key('tracking-count'));
    expect(tester.widget<TextField>(input).controller!.text, '5');
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(input, findsNothing);
    expect(repository.habits.single.countOn(today), 5);
  });

  for (final type in HabitType.values) {
    testWidgets(
      'calendar add-one opens the editor after the ${type.name} cutoff',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final today = DateTime.now();
        final day = DateTime(today.year, today.month);
        final repository =
            _MemoryHabitRepository()
              ..habits = [
                Habit(
                  id: 'read',
                  name: 'Read',
                  type: type,
                  target: 5,
                  quitLimit: 5,
                  startDate: day,
                  dailyCounts: {dayKey(day): 4},
                ),
              ];
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: HomeScreen(repository: repository),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Read'));
        await tester.pumpAndSettle();

        final dayCell = find.byKey(ValueKey('calendar-day-${dayKey(day)}'));
        await tester.scrollUntilVisible(
          dayCell,
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(dayCell);
        await tester.pumpAndSettle();
        expect(repository.habits.single.countOn(day), 5);
        expect(find.byKey(const Key('tracking-count')), findsNothing);

        await tester.tap(dayCell);
        await tester.pumpAndSettle();
        final input = find.byKey(const Key('tracking-count'));
        expect(tester.widget<TextField>(input).controller!.text, '5');
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        expect(input, findsNothing);
        expect(repository.habits.single.countOn(day), 5);
      },
    );
  }

  testWidgets('long-pressing a calendar day opens its note editor', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final today = DateTime.now();
    final day = DateTime(today.year, today.month, today.day - 1);
    final repository =
        _MemoryHabitRepository()
          ..habits = [
            const Habit(
              id: 'read',
              name: 'Read',
              trackingMode: TrackingMode.yesNo,
            ),
          ];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: HomeScreen(repository: repository),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Read'));
    await tester.pumpAndSettle();

    final dayCell = find.byKey(ValueKey('calendar-day-${dayKey(day)}'));
    await _scrollToHabitDetail(tester, dayCell);
    await tester.longPress(dayCell);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Note for yesterday');
    await tester.tap(find.byTooltip('Close note editor'));
    await tester.pumpAndSettle();
    expect(find.text('Save your changes?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Note for yesterday'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Save'),
      ),
    );
    await tester.pumpAndSettle();
    expect(repository.notes[dayKey(day)], 'Note for yesterday');
  });

  for (final mode in [TrackingMode.count, TrackingMode.measure]) {
    testWidgets('calendar long press edits the selected ${mode.name}', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(450, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final today = DateUtils.dateOnly(DateTime.now());
      final day = shiftHabitDay(today, -1);
      final repository =
          _MemoryHabitRepository()
            ..habits = [
              Habit(id: 'read', name: 'Read', trackingMode: mode, target: 5),
            ];
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: HomeScreen(repository: repository),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Read'));
      await tester.pumpAndSettle();
      await _scrollToHabitDetail(tester, find.byTooltip('Previous month'));
      if (day.month != today.month) {
        await tester.tap(find.byTooltip('Previous month'));
        await tester.pumpAndSettle();
      }

      final dayCell = find.byKey(ValueKey('calendar-day-${dayKey(day)}'));
      await _scrollToHabitDetail(tester, dayCell);
      await tester.longPress(dayCell);
      await tester.pumpAndSettle();
      final input = find.byKey(const Key('tracking-count'));
      expect(tester.widget<TextField>(input).controller!.text, '0');
      expect(repository.habits.single.dailyCounts, isEmpty);

      await tester.enterText(input, '3');
      await tester.tap(find.byKey(const Key('tracking-save')));
      await tester.pumpAndSettle();
      expect(repository.habits.single.dailyCounts, {dayKey(day): 3});
      expect(
        find.descendant(of: dayCell, matching: find.text('3/5')),
        findsOneWidget,
      );
    });
  }

  testWidgets('tracking handle follows a downward drag and dismisses', (
    tester,
  ) async {
    final repository =
        _MemoryHabitRepository()
          ..habits = [
            const Habit(
              id: 'walk',
              name: 'Walk',
              tapAction: TapAction.enterTotal,
            ),
          ];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: HomeScreen(repository: repository),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Track today'));
    await tester.pumpAndSettle();

    final handle = find.byKey(const Key('tracking-drag-handle'));
    final initialTop = tester.getTopLeft(handle).dy;
    await tester.timedDrag(
      handle,
      const Offset(0, -120),
      const Duration(milliseconds: 600),
    );
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(handle).dy, initialTop);

    final drag = await tester.startGesture(tester.getCenter(handle));
    await drag.moveBy(const Offset(0, 25));
    await drag.moveBy(const Offset(0, 15));
    await tester.pump();
    expect(tester.getTopLeft(handle).dy, greaterThan(initialTop));
    await tester.pump(const Duration(milliseconds: 300));
    await drag.up();
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(handle).dy, initialTop);

    await tester.timedDrag(
      handle,
      const Offset(0, 120),
      const Duration(milliseconds: 800),
    );
    await tester.pumpAndSettle();
    expect(handle, findsNothing);
  });

  testWidgets('tracking editor prompts before discarding unsaved changes', (
    tester,
  ) async {
    final repository =
        _MemoryHabitRepository()
          ..habits = [
            const Habit(
              id: 'walk',
              name: 'Walk',
              target: 5,
              trackingMode: TrackingMode.measure,
              tapAction: TapAction.enterTotal,
            ),
          ];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: HomeScreen(repository: repository),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Track today'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('tracking-count')), '2');
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Save your changes?'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tracking-count')), findsOneWidget);

    await tester.timedDrag(
      find.byKey(const Key('tracking-drag-handle')),
      const Offset(0, 180),
      const Duration(milliseconds: 1000),
    );
    await tester.pumpAndSettle();
    expect(find.text('Save your changes?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await tester.tapAt(const Offset(400, 40));
    await tester.pumpAndSettle();
    expect(find.text('Save your changes?'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(repository.habits.single.countOn(DateTime.now()), 2);

    await tester.tap(find.byTooltip('Track today'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('tracking-count')), '3');
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(repository.habits.single.countOn(DateTime.now()), 2);
  });

  testWidgets(
    'tracking sheet keeps count and note drafts until save succeeds',
    (tester) async {
      _setCategoryTestViewport(tester);
      final today = DateUtils.dateOnly(DateTime.now());
      final repository =
          _MemoryHabitRepository()
            ..habits = [
              Habit(
                id: 'walk',
                name: 'Walk',
                target: 2,
                tapAction: TapAction.enterTotal,
                startDate: today,
              ),
            ]
            ..failSavingNotes = true
            ..saveDelay = const Duration(seconds: 1);
      await tester.pumpWidget(RizeApp(repository: repository));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Walk'));
      await tester.pumpAndSettle();

      final dateCell = find.byKey(ValueKey('calendar-day-${dayKey(today)}'));
      await tester.scrollUntilVisible(
        dateCell.hitTestable(),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(dateCell);
      await tester.pumpAndSettle();
      final count = find.byKey(const Key('tracking-count'));
      final note = find.byKey(const Key('tracking-note-input'));
      final save = find.byKey(const Key('tracking-save'));
      await tester.enterText(count, '2');
      await tester.tap(find.byKey(const Key('tracking-note')));
      await tester.pumpAndSettle();
      await tester.enterText(note, 'Walked after lunch');

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Saving…'), findsOneWidget);
      expect(tester.widget<TextField>(count).enabled, isFalse);
      expect(tester.widget<TextField>(note).enabled, isFalse);
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(save, findsOneWidget);
      expect(repository.habits.single.countOn(today), 0);
      expect(repository.notes, isEmpty);

      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(
        find.text('Your check-in could not be saved. Please try again.'),
        findsOneWidget,
      );
      expect(tester.widget<TextField>(count).controller!.text, '2');
      expect(
        tester.widget<TextField>(note).controller!.text,
        'Walked after lunch',
      );
      expect(repository.habits.single.countOn(today), 0);
      expect(repository.notes, isEmpty);

      repository.failSavingNotes = false;
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pump();
      expect(save, findsOneWidget);
      expect(repository.notes, isEmpty);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(save, findsNothing);
      expect(repository.habits.single.countOn(today), 2);
      expect(repository.notes[dayKey(today)], 'Walked after lunch');
      expect(
        find.descendant(of: dateCell, matching: find.text('2/2')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: dateCell,
          matching: find.byIcon(Icons.notes_rounded),
        ),
        findsOneWidget,
      );

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_timelineProgress(tester, today), 1);
    },
  );

  testWidgets(
    'creates, tracks, opens details, adds a note, and edits a habit',
    (tester) async {
      final repository = _MemoryHabitRepository();
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: HomeScreen(repository: repository),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Add your first habit'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('habit-name')),
        'Drink water',
      );
      await tester.enterText(
        find.byKey(const Key('habit-description')),
        'Stay hydrated',
      );
      await tester.tap(find.text('Save habit'));
      await tester.pumpAndSettle();

      expect(repository.habits.single.name, 'Drink water');
      expect(repository.habits.single.description, 'Stay hydrated');
      expect(repository.habits.single.target, 1);
      expect(repository.habits.single.unit, 'times');

      await tester.tap(find.byTooltip('Track today'));
      await tester.pumpAndSettle();
      expect(repository.habits.single.countOn(DateTime.now()), 1);
      expect(find.byKey(const Key('tracking-count')), findsNothing);

      await tester.tap(find.text('Drink water'));
      await tester.pumpAndSettle();
      expect(find.text('Stay hydrated'), findsOneWidget);
      await _scrollToHabitDetail(tester, find.byType(HabitHeatmap));
      expect(find.text('Mo'), findsOneWidget);
      await _scrollToHabitDetail(tester, find.byTooltip('Previous month'));
      expect(find.text('Today'), findsOneWidget);
      expect(find.byTooltip('Previous month'), findsOneWidget);

      final addNote = find.byTooltip('Add note');
      await tester.scrollUntilVisible(
        addNote,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Notes'), findsOneWidget);
      expect(find.text('No notes yet'), findsOneWidget);
      await tester.tap(addNote);
      await tester.pumpAndSettle();
      final sheet = find.byType(BottomSheet);
      expect(
        find.descendant(of: sheet, matching: find.text('Today')),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField), 'A note for another day');
      await tester.tap(find.byTooltip('Choose note date'));
      await tester.pumpAndSettle();
      final today = DateTime.now();
      final noteDay = DateTime(today.year, today.month, today.day - 1);
      final calendar = tester.widget<CalendarDatePicker>(
        find.byType(CalendarDatePicker),
      );
      expect(calendar.firstDate, DateTime(1900));
      expect(calendar.lastDate, DateUtils.dateOnly(today));
      if (noteDay.month != today.month) {
        await tester.tap(find.byTooltip('Previous month').hitTestable());
        await tester.pumpAndSettle();
      }
      await tester.tap(
        find.descendant(
          of: find.byType(CalendarDatePicker),
          matching: find.text('${noteDay.day}'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('A note for another day'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('A note for another day'), findsOneWidget);

      final notePreview = find.text('A note for another day');
      await tester.ensureVisible(notePreview);
      await tester.pumpAndSettle();
      await tester.tap(notePreview);
      await tester.pumpAndSettle();
      expect(sheet, findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller?.text,
        'A note for another day',
      );
      await tester.enterText(find.byType(TextField), 'Edited from the preview');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Edited from the preview'), findsOneWidget);

      await tester.tap(find.byTooltip('Edit habit'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('habit-name')),
        'Drink more water',
      );
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(repository.habits.single.name, 'Drink more water');
      expect(repository.habits.single.countOn(DateTime.now()), 1);
      expect(repository.notes[dayKey(noteDay)], 'Edited from the preview');
    },
  );

  testWidgets('notes preview, list, add, edit, delete, and stay in sync', (
    tester,
  ) async {
    final today = DateTime.now();
    final repository =
        _MemoryHabitRepository()
          ..habits = [const Habit(id: 'read', name: 'Read')]
          ..notes[dayKey(today)] = 'Today note'
          ..notes[dayKey(DateTime(today.year, today.month, today.day - 3))] =
              'Three days ago'
          ..notes[dayKey(today.subtract(const Duration(days: 2)))] =
              'Two days ago'
          ..notes[dayKey(today.subtract(const Duration(days: 5)))] = 'Old note';

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: HomeScreen(repository: repository),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Read'));
    await tester.pumpAndSettle();
    await _scrollToHabitDetail(tester, find.text('Today note'));

    expect(find.text('Notes'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('notes-count'))).data, '4');
    expect(find.text('Today note'), findsOneWidget);
    expect(find.text('Two days ago'), findsOneWidget);
    expect(find.text('Old note'), findsNothing);

    final allNotes = find.text('All notes');
    await tester.ensureVisible(allNotes);
    await tester.pumpAndSettle();
    await tester.tap(allNotes);
    await tester.pumpAndSettle();
    expect(find.text('Old note'), findsOneWidget);

    await tester.tap(find.text('Today note'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Updated today');
    repository.failSavingNotes = true;
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(
      find.text('Your note could not be saved. Please try again.'),
      findsOneWidget,
    );
    expect(find.text('Updated today'), findsOneWidget);

    repository.failSavingNotes = false;
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(repository.notes[dayKey(today)], 'Updated today');

    await tester.tap(find.byTooltip('Add note for a date'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Choose note date'));
    await tester.pumpAndSettle();
    final addedDay = DateTime(today.year, today.month, today.day - 4);
    if (addedDay.month != today.month) {
      await tester.tap(find.byTooltip('Previous month').hitTestable());
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('${addedDay.day}'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Added on another day');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(repository.notes[dayKey(addedDay)], 'Added on another day');

    await tester.tap(find.text('Added on another day'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '   ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(repository.notes.containsKey(dayKey(addedDay)), isFalse);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const Key('notes-count'))).data, '4');
    expect(find.text('Updated today'), findsOneWidget);
    expect(find.text('Added on another day'), findsNothing);
  });

  testWidgets('the card corner toggles a quit habit slip directly', (
    tester,
  ) async {
    final repository =
        _MemoryHabitRepository()
          ..habits = [
            const Habit(
              id: 'quit-soda',
              name: 'Quit soda',
              type: HabitType.quit,
              trackingMode: TrackingMode.yesNo,
            ),
          ];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: HomeScreen(repository: repository),
      ),
    );
    await tester.pumpAndSettle();

    expect(repository.habits.single.isCompleteOn(DateTime.now()), isTrue);
    expect(find.text('Slip-free today'), findsOneWidget);
    await tester.tap(find.byTooltip('Record a slip'));
    await tester.pumpAndSettle();
    expect(repository.habits.single.countOn(DateTime.now()), 1);
    expect(repository.habits.single.isCompleteOn(DateTime.now()), isFalse);
    expect(find.text('Slip recorded today'), findsOneWidget);
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      0,
    );

    await tester.tap(find.byTooltip('Clear today’s slip'));
    await tester.pumpAndSettle();
    expect(repository.habits.single.countOn(DateTime.now()), 0);
    expect(repository.habits.single.isCompleteOn(DateTime.now()), isTrue);
    expect(find.text('Slip-free today'), findsOneWidget);
    expect(find.byKey(const Key('tracking-save')), findsNothing);
  });

  testWidgets(
    'quit note editor shares slip status across detail entry points',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final today = DateUtils.dateOnly(DateTime.now());
      final yesterday = DateTime(today.year, today.month, today.day - 1);
      final repository =
          _MemoryHabitRepository()
            ..habits = [
              Habit(
                id: 'quit-soda',
                name: 'Limit soda',
                type: HabitType.quit,
                quitLimit: 8,
                startDate: yesterday,
                colorValue: Colors.green.toARGB32(),
                dailyCounts: {dayKey(today): 2, dayKey(yesterday): 8},
              ),
            ];
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: HomeScreen(repository: repository),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Limit soda'));
      await tester.pumpAndSettle();

      final dayCell = find.byKey(ValueKey('calendar-day-${dayKey(today)}'));
      final progressBar = find.descendant(
        of: dayCell,
        matching: find.byType(LinearProgressIndicator),
      );
      final addNote = find.byTooltip('Add note');
      await _scrollToHabitDetail(tester, addNote);
      await tester.tap(addNote);
      await tester.pumpAndSettle();
      expect(tester.widget<LinearProgressIndicator>(progressBar).value, 0.75);
      final slipSwitch = find.byType(SwitchListTile);
      expect(tester.widget<SwitchListTile>(slipSwitch).value, isFalse);
      expect(
        tester.widget<SwitchListTile>(slipSwitch).activeTrackColor,
        Color(Colors.green.toARGB32()),
      );
      await tester.enterText(find.byType(TextField), 'A draft note');

      repository.failSavingHabits = true;
      await tester.tap(find.text('Mark as slip'));
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(slipSwitch).value, isFalse);
      expect(
        find.text('Your slip status could not be saved. Please try again.'),
        findsOneWidget,
      );
      expect(find.text('A draft note'), findsOneWidget);

      repository.failSavingHabits = false;
      repository.saveDelay = const Duration(milliseconds: 200);
      await tester.tap(find.text('Mark as slip'));
      await tester.pump();
      expect(tester.widget<SwitchListTile>(slipSwitch).onChanged, isNull);
      await tester.pump(repository.saveDelay);
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(slipSwitch).value, isTrue);
      repository.saveDelay = Duration.zero;
      expect(repository.habits.single.isCompleteOn(today), isFalse);
      expect(repository.habits.single.countOn(today), 2);
      expect(tester.widget<LinearProgressIndicator>(progressBar).value, 0);
      expect(repository.notes, isEmpty);
      expect(find.text('A draft note'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(repository.notes[dayKey(today)], 'A draft note');
      expect(
        find.descendant(
          of: dayCell,
          matching: find.byIcon(Icons.close_rounded),
        ),
        findsOneWidget,
      );

      final preview = find.text('A draft note');
      await tester.scrollUntilVisible(
        preview,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(preview);
      await tester.pumpAndSettle();
      await tester.tap(preview);
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(slipSwitch).value, isTrue);
      await tester.tap(find.text('Mark as slip'));
      await tester.pumpAndSettle();
      expect(repository.habits.single.isCompleteOn(today), isTrue);
      expect(repository.habits.single.countOn(today), 2);
      expect(tester.widget<LinearProgressIndicator>(progressBar).value, 0.75);
      await tester.tap(find.byTooltip('Close note editor'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('All notes'));
      await tester.tap(find.text('All notes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('A draft note'));
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(slipSwitch).value, isFalse);
      await tester.tap(find.byTooltip('Close note editor'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add note for a date'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Choose note date'));
      await tester.pumpAndSettle();
      if (yesterday.month != today.month) {
        await tester.tap(find.byTooltip('Previous month').hitTestable());
        await tester.pumpAndSettle();
      }
      await tester.tap(
        find.descendant(
          of: find.byType(CalendarDatePicker),
          matching: find.text('${yesterday.day}'),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(slipSwitch).value, isTrue);
      await tester.tap(find.text('Mark as slip'));
      await tester.pumpAndSettle();
      expect(repository.habits.single.isSlipFreeOn(yesterday), isTrue);
    },
  );

  testWidgets(
    'tracking opens the same quit note editor and keeps count drafts',
    (tester) async {
      final today = DateUtils.dateOnly(DateTime.now());
      final repository =
          _MemoryHabitRepository()
            ..habits = [
              Habit(
                id: 'quit-soda',
                name: 'Limit soda',
                type: HabitType.quit,
                quitLimit: 8,
                tapAction: TapAction.enterTotal,
                startDate: today,
                dailyCounts: {dayKey(today): 2},
              ),
            ];
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: HomeScreen(repository: repository),
        ),
      );
      await tester.pumpAndSettle();
      final track = find.byTooltip('Track today');
      final noteButton = find.byKey(const Key('tracking-note'));
      final count = find.byKey(const Key('tracking-count'));
      final save = find.byKey(const Key('tracking-save'));

      await tester.tap(track);
      await tester.pumpAndSettle();
      await tester.tap(noteButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mark as slip'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Close note editor'));
      await tester.pumpAndSettle();
      expect(find.text('Slip recorded'), findsOneWidget);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(repository.habits.single.hasNoteSlipOn(today), isTrue);
      expect(find.text('Slip recorded · 2 / 8 times today'), findsOneWidget);
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        0,
      );

      await tester.tap(track);
      await tester.pumpAndSettle();
      await tester.enterText(count, '3');
      await tester.tap(noteButton);
      await tester.pumpAndSettle();
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isTrue,
      );
      await tester.tap(find.text('Mark as slip'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mark as slip'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Close note editor'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(count).controller!.text, '3');
      expect(repository.habits.single.countOn(today), 2);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(repository.habits.single.countOn(today), 3);
      expect(repository.habits.single.hasNoteSlipOn(today), isFalse);
    },
  );

  testWidgets('quit habits save and track against a daily count limit', (
    tester,
  ) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final repository =
        _MemoryHabitRepository()
          ..habits = [
            Habit(
              id: 'soda',
              name: 'Limit soda',
              type: HabitType.quit,
              startDate: today,
            ),
          ];
    await tester.pumpWidget(RizeApp(repository: repository));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Limit soda'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit habit'));
    await tester.pumpAndSettle();

    final goal = find.byKey(const Key('habit-goal'));
    await tester.scrollUntilVisible(
      find.text('DAILY LIMIT'),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('DAILY LIMIT'), findsOneWidget);
    expect(tester.widget<TextField>(goal).controller!.text, '0');
    await tester.enterText(goal, '5');
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(repository.habits.single.quitLimit, 5);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    final cell = find.byKey(ValueKey('habit-heatmap-${dayKey(today)}'));
    Color? heatmapColor() =>
        (tester.widget<Container>(cell).decoration! as BoxDecoration).color;
    double? dailyBarValue() =>
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value;
    final track = find.byTooltip('Track today');
    final input = find.byKey(const Key('tracking-count'));
    const quitRed = Color(0xFFFF6B70);
    Finder counter(String count) =>
        find.descendant(of: track, matching: find.text(count));
    final checkmark = find.descendant(
      of: track,
      matching: find.byIcon(Icons.check_rounded),
    );
    ButtonStyle trackStyle() =>
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (widget) =>
                    widget is IconButton && widget.tooltip == 'Track today',
              ),
            )
            .style!;
    Color? buttonFill() => trackStyle().backgroundColor?.resolve({});
    Color? buttonForeground() => trackStyle().foregroundColor?.resolve({});

    expect(buttonFill(), quitRed);
    expect(buttonForeground(), AppColors.carbon);
    expect(checkmark, findsOneWidget);
    expect(find.text('Under limit · 0 / 5 times today'), findsOneWidget);
    expect(dailyBarValue(), 1);
    for (var i = 0; i < 2; i++) {
      await tester.tap(track);
    }
    await tester.pumpAndSettle();
    expect(checkmark, findsNothing);
    expect(counter('2'), findsOneWidget);
    expect(buttonFill(), quitRed);
    expect(find.text('Under limit · 2 / 5 times today'), findsOneWidget);
    expect(dailyBarValue(), closeTo(0.6, 0.001));
    for (var i = 0; i < 2; i++) {
      await tester.tap(track);
    }
    await tester.pumpAndSettle();
    expect(input, findsNothing);
    expect(repository.habits.single.countOn(today), 4);
    expect(repository.habits.single.isCompleteOn(today), isTrue);
    expect(dailyBarValue(), closeTo(0.2, 0.001));
    expect(buttonFill(), quitRed);
    expect(buttonForeground(), AppColors.carbon);
    expect(counter('4'), findsOneWidget);

    await tester.tap(find.text('Limit soda'));
    await tester.pumpAndSettle();
    await _scrollToHabitDetail(tester, find.byType(HabitHeatmap));
    expect(heatmapColor()!.a, closeTo(0.2, 0.001));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    repository.saveDelay = const Duration(milliseconds: 20);
    await tester.tap(track);
    await tester.tap(track);
    await tester.tap(track);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(input).controller!.text, '5');
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(input, findsNothing);
    expect(repository.habits.single.countOn(today), 5);
    expect(repository.habits.single.isCompleteOn(today), isFalse);
    expect(find.text('Limit reached · 5 / 5 times today'), findsOneWidget);
    expect(dailyBarValue(), 0);
    expect(buttonFill(), Colors.transparent);
    expect(buttonForeground(), quitRed);
    expect(trackStyle().side!.resolve({}), const BorderSide(color: quitRed));
    expect(counter('5'), findsOneWidget);
    expect(checkmark, findsNothing);
    await tester.tap(find.text('Limit soda'));
    await tester.pumpAndSettle();
    expect(find.text('0 days'), findsOneWidget);

    await tester.tap(find.byTooltip('Edit habit'));
    await tester.pumpAndSettle();
    final enterTotal = find.text('Enter total');
    await tester.scrollUntilVisible(
      enterTotal,
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(enterTotal);
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await tester.tap(track);
    await tester.pumpAndSettle();
    expect(find.text('Stay under 5 times'), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);
    await tester.enterText(input, '4');
    await tester.pump();
    expect(find.text('20%'), findsOneWidget);
    expect(
      tester
          .widget<LinearProgressIndicator>(
            find.descendant(
              of: find.byType(BottomSheet),
              matching: find.byType(LinearProgressIndicator),
            ),
          )
          .value,
      closeTo(0.2, 0.001),
    );
    await tester.tap(find.byKey(const Key('tracking-save')));
    await tester.pumpAndSettle();
    expect(repository.habits.single.countOn(today), 4);
    expect(counter('4'), findsOneWidget);

    await tester.tap(find.text('View'));
    await tester.pumpAndSettle();
    await tester.tap(_viewMenuItem('Last 5 days'));
    await tester.pumpAndSettle();
    final marker = find.byKey(ValueKey('recent-soda-${dayKey(today)}'));
    final ring = find.descendant(
      of: marker,
      matching: find.byType(CircularProgressIndicator),
    );
    expect(
      tester.widget<CircularProgressIndicator>(ring).value,
      closeTo(0.2, 0.001),
    );
    await tester.tap(marker);
    await tester.pumpAndSettle();
    await tester.enterText(input, '5');
    await tester.tap(find.byKey(const Key('tracking-save')));
    await tester.pumpAndSettle();
    expect(ring, findsNothing);
    expect(
      find.descendant(of: marker, matching: find.byIcon(Icons.close_rounded)),
      findsOneWidget,
    );
  });

  for (final (type, cutoff, initial, expected) in [
    (HabitType.quit, 0.0, 0.0, 0.0),
    (HabitType.build, 2.5, 2.0, 2.5),
    (HabitType.quit, 2.5, 2.0, 3.0),
  ]) {
    testWidgets('add-one handles a ${type.name} cutoff of $cutoff', (
      tester,
    ) async {
      final today = DateUtils.dateOnly(DateTime.now());
      final habit = Habit(
        id: 'test',
        name: 'Track amount',
        type: type,
        startDate: today,
        trackingMode: TrackingMode.measure,
        target: type == HabitType.build ? cutoff : 1,
        quitLimit: type == HabitType.quit ? cutoff : 0,
        dailyCounts: {if (initial > 0) dayKey(today): initial},
      );
      final repository = _MemoryHabitRepository()..habits = [habit];
      await tester.pumpWidget(RizeApp(repository: repository));
      await tester.pumpAndSettle();

      final track = find.byTooltip('Track today');
      final input = find.byKey(const Key('tracking-count'));
      if (cutoff == 0) {
        expect(find.text('Slip-free · 0 / 0 times today'), findsOneWidget);
        expect(
          tester
              .widget<LinearProgressIndicator>(
                find.byType(LinearProgressIndicator),
              )
              .value,
          1,
        );
      }
      if (initial < cutoff) {
        await tester.tap(track);
        await tester.pumpAndSettle();
        expect(input, findsNothing);
        expect(repository.habits.single.countOn(today), expected);
      }
      await tester.tap(track);
      await tester.pumpAndSettle();
      expect(
        double.parse(tester.widget<TextField>(input).controller!.text),
        expected,
      );
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(input, findsNothing);
      expect(repository.habits.single.countOn(today), expected);
      if (cutoff == 0) expect(repository.habits.single.dailyCounts, isEmpty);
    });
  }

  testWidgets('enter-total tracking saves fractional measured amounts', (
    tester,
  ) async {
    final repository =
        _MemoryHabitRepository()
          ..habits = [
            const Habit(
              id: 'walk',
              name: 'Walk',
              unit: 'km',
              target: 5,
              trackingMode: TrackingMode.measure,
              tapAction: TapAction.enterTotal,
            ),
          ];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: HomeScreen(repository: repository),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Track today'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('tracking-count')), '7.5');
    await tester.tap(find.byKey(const Key('tracking-save')));
    await tester.pumpAndSettle();

    expect(repository.habits.single.countOn(DateTime.now()), 7.5);
    expect(repository.habits.single.isCompleteOn(DateTime.now()), isTrue);
  });

  testWidgets('tracking sheet quick actions save the selected count', (
    tester,
  ) async {
    final repository =
        _MemoryHabitRepository()
          ..habits = [
            const Habit(
              id: 'read',
              name: 'Read',
              target: 3,
              unit: 'pages',
              tapAction: TapAction.enterTotal,
              dailyCounts: {},
            ).copyWith(dailyCounts: {dayKey(DateTime.now()): 1}),
          ];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: HomeScreen(repository: repository),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Track today'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+5'));
    await tester.pump();
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('tracking-count')))
          .controller!
          .text,
      '6',
    );
    await tester.tap(find.text('Goal'));
    await tester.pump();
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('tracking-count')))
          .controller!
          .text,
      '3',
    );
    await tester.tap(find.text('+1'));
    await tester.tap(find.text('Reset'));
    await tester.pump();
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('tracking-count')))
          .controller!
          .text,
      '0',
    );
    await tester.tap(find.text('+5'));
    await tester.tap(find.byKey(const Key('tracking-save')));
    await tester.pumpAndSettle();
    expect(repository.habits.single.countOn(DateTime.now()), 5);
  });

  for (final (mode, tapAction) in [
    (TrackingMode.yesNo, TapAction.addOne),
    (TrackingMode.count, TapAction.addOne),
    (TrackingMode.count, TapAction.enterTotal),
    (TrackingMode.measure, TapAction.addOne),
    (TrackingMode.measure, TapAction.enterTotal),
  ]) {
    testWidgets(
      'long pressing the tickbox edits ${mode.name} (${tapAction.name})',
      (tester) async {
        final today = DateUtils.dateOnly(DateTime.now());
        final yesterday = shiftHabitDay(today, -1);
        final habit = Habit(
          id: 'walk',
          name: 'Walk',
          startDate: yesterday,
          trackingMode: mode,
          tapAction: tapAction,
          target: 5,
        );
        final repository = _MemoryHabitRepository()..habits = [habit];
        await tester.pumpWidget(RizeApp(repository: repository));
        await tester.pumpAndSettle();
        await _selectEarlierTimelineDate(tester, yesterday);

        final isYesNo = mode == TrackingMode.yesNo;
        await tester.longPress(
          find.byTooltip(isYesNo ? 'Mark complete' : 'Track this date'),
        );
        await tester.pumpAndSettle();

        final save = find.byKey(const Key('tracking-save'));
        expect(save, findsOneWidget);
        expect(repository.habits.single.dailyCounts, isEmpty);

        final amount = mode == TrackingMode.measure ? 2.5 : 2;
        if (isYesNo) {
          await tester.tap(find.widgetWithText(OutlinedButton, 'Done'));
        } else {
          await tester.enterText(
            find.byKey(const Key('tracking-count')),
            '$amount',
          );
        }
        await tester.tap(save);
        await tester.pumpAndSettle();

        expect(repository.habits.single.dailyCounts, {
          dayKey(yesterday): isYesNo ? 1 : amount,
        });
      },
    );
  }

  testWidgets('yes-no tracking toggles immediately', (tester) async {
    final repository =
        _MemoryHabitRepository()
          ..habits = [
            const Habit(
              id: 'stretch',
              name: 'Stretch',
              trackingMode: TrackingMode.yesNo,
            ),
          ];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: HomeScreen(repository: repository),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Mark complete'));
    await tester.pumpAndSettle();
    expect(repository.habits.single.countOn(DateTime.now()), 1);

    await tester.tap(find.byTooltip('Mark incomplete'));
    await tester.pumpAndSettle();
    expect(repository.habits.single.countOn(DateTime.now()), 0);
    expect(find.byKey(const Key('tracking-save')), findsNothing);
  });

  testWidgets('build habit repeat settings work on a narrow screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _MemoryHabitRepository();
    await tester.pumpWidget(RizeApp(repository: repository));
    await tester.pumpAndSettle();

    Future<void> tap(Finder finder) async {
      if (finder.hitTestable().evaluate().isEmpty) {
        if (finder.evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            finder,
            180,
            scrollable: find.byType(Scrollable).last,
          );
        } else {
          await tester.ensureVisible(finder);
        }
        await tester.pump();
      }
      expect(finder.hitTestable(), findsOneWidget);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Future<void> openRepeat() async {
      final selector = find.byKey(const Key('streak-goal-selector'));
      await tester.scrollUntilVisible(
        selector,
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tap(selector);
    }

    Future<void> pick(String label) async {
      final option = find.text(label);
      if (option.evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          option,
          -180,
          scrollable: find.byType(Scrollable).last,
        );
      }
      await tap(option);
    }

    Finder stepperButton(String tooltip) => find.byWidgetPredicate(
      (widget) => widget is IconButton && widget.tooltip == tooltip,
      description: 'IconButton with tooltip "$tooltip"',
    );

    final increaseWeek = stepperButton('Increase week target');
    final decreaseWeek = stepperButton('Decrease week target');
    final increaseMonth = stepperButton('Increase month target');
    final decreaseMonth = stepperButton('Decrease month target');
    const habitColor = Color(0xFF3F51E5);
    final selectionMark = find.byIcon(Icons.check_circle);
    final specificDays = find.widgetWithText(ListTile, 'On specific days');

    Future<void> verifySpecificDaysLabel(String label) async {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: specificDays, matching: find.text(label)),
        findsOneWidget,
      );
    }

    await tap(find.text('Add your first habit'));
    await tester.enterText(find.byKey(const Key('habit-name')), 'Read');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tap(find.byKey(const Key('habit-color')));
    await tap(find.byTooltip('#3F51E5'));
    await tap(find.text('Done'));
    await openRepeat();
    expect(find.text('Goal & Streak'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'No repeat goal'), findsOneWidget);

    await tap(find.text('Every day'));
    expect(tester.widget<Icon>(selectionMark).color, habitColor);
    expect(
      tester
          .widget<ListTile>(find.widgetWithText(ListTile, 'Every day'))
          .selected,
      isTrue,
    );
    await tap(find.text('On specific days'));
    final monday = stepperButton('Monday');
    final sunday = stepperButton('Sunday');
    expect(
      tester.widget<IconButton>(monday).style?.backgroundColor?.resolve({}),
      habitColor,
    );
    expect(tester.getCenter(monday).dy, tester.getCenter(sunday).dy);
    expect(tester.getSize(sunday).shortestSide, greaterThanOrEqualTo(44));
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Weekdays'))
          .selected,
      isTrue,
    );
    await verifySpecificDaysLabel('Mon–Fri');
    await tap(specificDays);
    await tap(find.text('Every day'));
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Every day'))
          .selected,
      isTrue,
    );
    await verifySpecificDaysLabel('Every day');
    await tap(specificDays);
    await tap(find.text('Weekends'));
    await tap(stepperButton('Saturday'));
    expect(
      tester.widget<IconButton>(stepperButton('Sunday')).onPressed,
      isNull,
    );
    await tap(monday);
    await verifySpecificDaysLabel('Mon, Sun');
    await tap(specificDays);
    await tap(find.text('Weekends'));
    await verifySpecificDaysLabel('Sat, Sun');
    expect(tester.widget<ListTile>(specificDays).selected, isTrue);
    await tap(find.byTooltip('Back').last);
    expect(find.text('Sat, Sun'), findsOneWidget);
    await openRepeat();

    await tap(find.text('Times a week'));
    expect(tester.widget<IconButton>(decreaseWeek).onPressed, isNull);
    for (var target = 1; target < 7; target++) {
      await tap(increaseWeek);
    }
    expect(tester.widget<IconButton>(increaseWeek).onPressed, isNull);
    await tap(find.text('Weeks'));
    await tap(find.byType(Switch));

    await pick('Times a month');
    expect(tester.widget<IconButton>(decreaseMonth).onPressed, isNull);
    expect(
      tester.getSize(increaseMonth).shortestSide,
      greaterThanOrEqualTo(48),
    );
    for (var target = 1; target < 31; target++) {
      await tap(increaseMonth);
    }
    expect(tester.widget<IconButton>(increaseMonth).onPressed, isNull);
    expect(find.text('31 / month'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);

    await pick('Every few days');
    expect(find.text('Every 5 days'), findsOneWidget);
    final decreaseGap = stepperButton('Decrease interval target');
    await tap(decreaseGap);
    await tap(decreaseGap);
    await tap(decreaseGap);
    expect(tester.widget<IconButton>(decreaseGap).onPressed, isNull);
    final increaseGap = stepperButton('Increase interval target');
    for (var target = 2; target < 31; target++) {
      await tap(increaseGap);
    }
    expect(tester.widget<IconButton>(increaseGap).onPressed, isNull);
    await tap(find.byType(Switch));

    await pick('Times a week');
    expect(find.text('7 / week'), findsOneWidget);
    await tap(decreaseWeek);
    await pick('Times a month');
    expect(find.text('31 / month'), findsOneWidget);
    await tap(find.byTooltip('Back').last);
    expect(find.text('Save your changes?'), findsNothing);
    expect(find.text('31 days / month'), findsOneWidget);
    expect(repository.habits, isEmpty);
    tester.view.physicalSize = const Size(800, 600);
    await tester.pumpAndSettle();
    await tap(find.text('Save habit'));

    final saved = repository.habits.single;
    expect(saved.goalPeriod, GoalPeriod.monthly);
    expect(saved.weeklyGoalTarget, 6);
    expect(saved.monthlyGoalTarget, 31);
    expect(saved.buildRepeat.weekdays, repeatWeekends);
    expect(saved.buildRepeat.gapDays, 31);
    expect(saved.buildRepeat.countWeeks, isTrue);
    expect(saved.buildRepeat.countMonths, isFalse);
    expect(saved.buildRepeat.fillWeeks, isTrue);
    expect(saved.buildRepeat.fillMonths, isFalse);
    expect(saved.buildRepeat.fillGaps, isTrue);

    await tap(find.text('Read'));
    await tap(find.byTooltip('Edit habit'));
    await openRepeat();
    expect(find.text('31 / month'), findsOneWidget);
    await tap(decreaseMonth);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Save your changes?'), findsNothing);
    expect(find.text('30 days / month'), findsOneWidget);

    await openRepeat();
    expect(find.text('30 / month'), findsOneWidget);
    await tap(find.text('No repeat goal'));
    await tap(find.byTooltip('Back').last);
    expect(find.text('Save your changes?'), findsNothing);
    await tap(find.text('Save changes'));
    expect(repository.habits.single.goalPeriod, GoalPeriod.none);
    expect(repository.habits.single.monthlyGoalTarget, 30);
    expect(repository.habits.single.buildRepeat, saved.buildRepeat);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'repeat fill stays in habit history and still allows a real check-in',
    (tester) async {
      tester.view.physicalSize = const Size(450, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final today = DateUtils.dateOnly(DateTime.now());
      final start = shiftHabitDay(today, -2);
      final habit = Habit(
        id: 'stretch',
        name: 'Stretch',
        trackingMode: TrackingMode.yesNo,
        goalPeriod: GoalPeriod.everyFewDays,
        startDate: start,
        buildRepeat: (
          weekdays: repeatWeekdays,
          gapDays: 5,
          countWeeks: false,
          countMonths: false,
          fillWeeks: false,
          fillMonths: false,
          fillGaps: true,
        ),
        dailyCounts: {dayKey(start): 1},
      );
      final repository =
          _MemoryHabitRepository()
            ..habits = [habit]
            ..notes[dayKey(today)] = 'A note for the free day';
      await tester.pumpWidget(RizeApp(repository: repository));
      await tester.pumpAndSettle();

      final color = Color(habit.colorValue);
      final heatmapDay = find.byKey(ValueKey('habit-heatmap-${dayKey(today)}'));
      BoxDecoration heatmapDecoration() =>
          tester.widget<Container>(heatmapDay).decoration! as BoxDecoration;
      double? dailyBarValue() =>
          tester
              .widget<LinearProgressIndicator>(
                find.byType(LinearProgressIndicator),
              )
              .value;
      expect(find.text('Not completed today'), findsOneWidget);
      expect(dailyBarValue(), 0);
      expect(repository.habits.single.dailyCounts, hasLength(1));

      await tester.tap(find.text('Stretch'));
      await tester.pumpAndSettle();
      expect(find.text('0 days'), findsOneWidget);
      expect(find.text('Every 5 days'), findsOneWidget);
      expect(heatmapDecoration().color, color.withValues(alpha: 0.18));
      final calendarDay = find.byKey(ValueKey('calendar-day-${dayKey(today)}'));
      expect(
        find.descendant(of: calendarDay, matching: find.text('Covered')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: calendarDay,
          matching: find.byIcon(Icons.notes_rounded),
        ),
        findsOneWidget,
      );

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Mark complete'));
      await tester.pumpAndSettle();
      expect(find.text('Completed today'), findsOneWidget);
      expect(dailyBarValue(), 1);
      expect(repository.habits.single.dailyCounts, hasLength(2));
      await tester.tap(find.text('Stretch'));
      await tester.pumpAndSettle();
      expect(heatmapDecoration().color, color);
      expect(find.text('1 day'), findsOneWidget);
      expect(
        find.descendant(
          of: calendarDay,
          matching: find.byIcon(Icons.check_rounded),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('quit habits still open the streak goal dialog', (tester) async {
    final repository = _MemoryHabitRepository();
    await tester.pumpWidget(RizeApp(repository: repository));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add your first habit'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Quit a habit'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Quit a habit'));
    await tester.pumpAndSettle();

    final selector = find.byKey(const Key('streak-goal-selector'));
    await tester.scrollUntilVisible(
      selector,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(selector);
    await tester.pumpAndSettle();

    final dialog = find.widgetWithText(AlertDialog, 'Streak Goal');
    expect(dialog, findsOneWidget);
    expect(find.text('Repeat'), findsNothing);
    await tester.tap(
      find.descendant(of: dialog, matching: find.text('Weekly')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('period-goal-value')), findsOneWidget);
  });
}
