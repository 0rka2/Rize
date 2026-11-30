import 'package:flutter/material.dart';

import '../l10n/app_language.dart';
import '../l10n/localized.dart';
import 'help_screen.dart';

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
    super.key,
  });

  final ThemeMode themeMode;
  final Future<void> Function(ThemeMode) onChanged;
  final AppLanguage language;
  final Future<void> Function(AppLanguage) onLanguageChanged;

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
                    title: strings.habitReminders,
                    icon: Icons.notifications_outlined,
                    accent: Color(0xFF59C4D6),
                  ),
                  _SettingsTile(
                    title: strings.backupRestore,
                    icon: Icons.backup_outlined,
                    accent: Color(0xFF77AAEE),
                  ),
                  _SettingsTile(
                    title: strings.language,
                    icon: Icons.translate_rounded,
                    accent: Color(0xFFB09AEF),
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
                    title: strings.help,
                    icon: Icons.help_outline,
                    accent: Color(0xFFEC91B2),
                    onTap: () => _openPage(context, const HelpScreen()),
                  ),
                  _SettingsTile(
                    title: strings.rateApp,
                    icon: Icons.star_outline,
                    accent: Color(0xFFE6B75E),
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
                    accent: Color(0xFF65CCA3),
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
    this.accent,
    this.status,
    this.onTap,
  });

  final String title;
  final IconData icon;
  final Color? accent;
  final String? status;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final tint = accent ?? colors.primary;
    final iconColor =
        theme.brightness == Brightness.light
            ? Color.alphaBlend(colors.onSurface.withValues(alpha: 0.45), tint)
            : tint;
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
            child: Icon(icon, color: iconColor, size: 20),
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
