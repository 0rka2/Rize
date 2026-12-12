import 'package:flutter/material.dart';

import 'data/habit_repository.dart';
import 'data/reminder_check_in.dart' as reminders;
import 'domain/habit.dart';
import 'l10n/app_language.dart';
import 'l10n/generated/app_localizations.dart';
import 'presentation/help_screen.dart';
import 'presentation/home_screen.dart';
import 'presentation/settings_screen.dart';
import 'theme/app_colors.dart';

@pragma('vm:entry-point')
void reminderCheckInMain() => reminders.reminderCheckInMain();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final repository = HabitRepository();
  var themeMode = ThemeMode.dark;
  try {
    themeMode = enumFromName(
      ThemeMode.values,
      await repository.loadThemeMode(),
      ThemeMode.dark,
    );
  } catch (_) {
    // Let the app open and show its storage error if the database is unavailable.
  }
  var language = AppLanguage.system;
  try {
    language = AppLanguage.fromCode(await repository.loadLanguage());
  } catch (_) {
    // Fall back to the device language if the database is unavailable.
  }
  var showWelcome = false;
  try {
    showWelcome = !await repository.loadWelcomeSeen();
  } catch (_) {
    // Let the home screen handle unavailable storage.
  }
  runApp(
    RizeApp(
      repository: repository,
      initialThemeMode: themeMode,
      initialLanguage: language,
      showWelcome: showWelcome,
    ),
  );
}

class RizeApp extends StatefulWidget {
  const RizeApp({
    required this.repository,
    this.initialThemeMode = ThemeMode.dark,
    this.initialLanguage = AppLanguage.system,
    this.showWelcome = false,
    super.key,
  });

  final HabitRepository repository;
  final ThemeMode initialThemeMode;
  final AppLanguage initialLanguage;
  final bool showWelcome;

  @override
  State<RizeApp> createState() => _RizeAppState();
}

class _RizeAppState extends State<RizeApp> {
  late ThemeMode _themeMode = widget.initialThemeMode;
  late AppLanguage _language = widget.initialLanguage;
  late bool _showWelcome = widget.showWelcome;
  bool _isDismissingWelcome = false;

  static final _lightTheme = _buildTheme(
    const ColorScheme.light(
      primary: AppColors.lightPrimary,
      onPrimary: AppColors.carbon,
      secondary: Color(0xFF246844),
      surface: Colors.white,
      onSurface: AppColors.carbon,
      onSurfaceVariant: Color(0xFF5B5B65),
    ),
    background: const Color(0xFFF5F5F7),
  );

  static final _darkTheme = _buildTheme(
    const ColorScheme.dark(
      primary: AppColors.burntOrange,
      secondary: AppColors.successGreen,
      surface: AppColors.charcoalGrey,
      error: AppColors.burntOrange,
      onPrimary: AppColors.carbon,
      onSecondary: AppColors.carbon,
      onSurface: AppColors.offWhite,
      onSurfaceVariant: AppColors.coolGrey,
    ),
    background: AppColors.carbon,
  );

  static ThemeData _buildTheme(
    ColorScheme colors, {
    required Color background,
  }) => ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    scaffoldBackgroundColor: background,
    fontFamily: 'Roboto',
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: colors.surface,
      contentTextStyle: TextStyle(color: colors.onSurface),
    ),
  );

  Future<void> _changeThemeMode(ThemeMode mode) async {
    await widget.repository.saveThemeMode(mode.name);
    if (mounted) setState(() => _themeMode = mode);
  }

  Future<void> _changeLanguage(AppLanguage language) async {
    await widget.repository.saveLanguage(language.code ?? 'system');
    if (mounted) setState(() => _language = language);
  }

  Future<void> _dismissWelcome() async {
    if (_isDismissingWelcome) return;
    setState(() => _isDismissingWelcome = true);
    try {
      await widget.repository.saveWelcomeSeen();
    } catch (_) {
      // Users can reach Today even when storage is unavailable.
    }
    if (mounted) setState(() => _showWelcome = false);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Rize',
    debugShowCheckedModeBanner: false,
    theme: _lightTheme,
    darkTheme: _darkTheme,
    themeMode: _themeMode,
    locale: _language.locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home:
        _showWelcome
            ? WelcomeScreen(
              onContinue: _isDismissingWelcome ? null : _dismissWelcome,
            )
            : HomeScreen(
              repository: widget.repository,
              settings: SettingsScreen(
                themeMode: _themeMode,
                onChanged: _changeThemeMode,
                language: _language,
                onLanguageChanged: _changeLanguage,
                repository: widget.repository,
              ),
            ),
  );
}
