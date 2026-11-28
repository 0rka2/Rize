import 'package:flutter/material.dart';

import '../l10n/app_language.dart';
import '../l10n/localized.dart';

class SettingsScreen extends StatefulWidget {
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

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _isSaving = false;

  String _themeLabel(ThemeMode mode) => switch (mode) {
    ThemeMode.dark => l10n(context).darkTheme,
    ThemeMode.light => l10n(context).lightTheme,
    ThemeMode.system => l10n(context).systemTheme,
  };

  Future<void> _pickOption<T>({
    required String title,
    required List<T> options,
    required T selected,
    required String Function(T) label,
    required Future<void> Function(T) save,
    required String errorMessage,
  }) async {
    if (_isSaving) return;
    final choice = await showDialog<T>(
      context: context,
      builder:
          (context) => SimpleDialog(
            title: Text(title),
            children: [
              for (final option in options)
                Semantics(
                  selected: option == selected,
                  child: SimpleDialogOption(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 14,
                    ),
                    onPressed: () => Navigator.of(context).pop(option),
                    child: Row(
                      children: [
                        Expanded(child: Text(label(option))),
                        if (option == selected)
                          Icon(
                            Icons.check_rounded,
                            size: 20,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
    );

    if (!mounted || choice == null || choice == selected) return;
    setState(() => _isSaving = true);
    try {
      await save(choice);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(errorMessage)));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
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
                    status: _themeLabel(widget.themeMode),
                    onTap:
                        _isSaving
                            ? null
                            : () => _pickOption(
                              title: strings.theme,
                              options: const [
                                ThemeMode.dark,
                                ThemeMode.light,
                                ThemeMode.system,
                              ],
                              selected: widget.themeMode,
                              label: _themeLabel,
                              save: widget.onChanged,
                              errorMessage: strings.saveThemeError,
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
                    status: widget.language.label(strings),
                    onTap:
                        _isSaving
                            ? null
                            : () => _pickOption(
                              title: strings.language,
                              options: AppLanguage.values,
                              selected: widget.language,
                              label: (language) => language.label(strings),
                              save: widget.onLanguageChanged,
                              errorMessage: strings.saveLanguageError,
                            ),
                  ),
                  _SettingsTile(
                    title: strings.help,
                    icon: Icons.help_outline,
                    accent: Color(0xFFEC91B2),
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

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final outline = colors.onSurface.withValues(alpha: 0.12);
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
        Card(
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
                if (index > 0) Divider(height: 1, indent: 62, color: outline),
                child,
              ],
            ],
          ),
        ),
      ],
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
    final statusLabel = Text(
      status ?? l10n(context).comingSoon,
      style: theme.textTheme.labelMedium?.copyWith(
        color: colors.onSurfaceVariant,
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final showStatusOnRight =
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
