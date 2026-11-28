import 'package:flutter/material.dart';

import 'data/habit_repository.dart';
import 'domain/habit.dart';
import 'presentation/home_screen.dart';
import 'presentation/settings_screen.dart';
import 'theme/app_colors.dart';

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
  runApp(RizeApp(repository: repository, initialThemeMode: themeMode));
}

class RizeApp extends StatefulWidget {
  const RizeApp({
    required this.repository,
    this.initialThemeMode = ThemeMode.dark,
    super.key,
  });

  final HabitRepository repository;
  final ThemeMode initialThemeMode;

  @override
  State<RizeApp> createState() => _RizeAppState();
}

class _RizeAppState extends State<RizeApp> {
  late ThemeMode _themeMode = widget.initialThemeMode;

  static final _lightTheme = _buildTheme(
    const ColorScheme.light(
      primary: Color(0xFFA64700),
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

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Rize',
    debugShowCheckedModeBanner: false,
    theme: _lightTheme,
    darkTheme: _darkTheme,
    themeMode: _themeMode,
    home: HomeScreen(
      repository: widget.repository,
      settings: SettingsScreen(
        themeMode: _themeMode,
        onChanged: _changeThemeMode,
      ),
    ),
  );
}
