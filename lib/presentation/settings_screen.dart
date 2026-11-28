import 'package:flutter/material.dart';

const _themeLabels = {
  ThemeMode.dark: 'Dark',
  ThemeMode.light: 'Light',
  ThemeMode.system: 'System',
};

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    required this.themeMode,
    required this.onChanged,
    super.key,
  });

  final ThemeMode themeMode;
  final Future<void> Function(ThemeMode) onChanged;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _isSaving = false;

  Future<void> _pickTheme() async {
    if (_isSaving) return;
    final mode = await showDialog<ThemeMode>(
      context: context,
      builder:
          (context) => SimpleDialog(
            title: const Text('Theme'),
            children: [
              for (final option in _themeLabels.entries)
                Semantics(
                  selected: option.key == widget.themeMode,
                  child: SimpleDialogOption(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 14,
                    ),
                    onPressed: () => Navigator.of(context).pop(option.key),
                    child: Row(
                      children: [
                        Expanded(child: Text(option.value)),
                        if (option.key == widget.themeMode)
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

    if (!mounted || mode == null || mode == widget.themeMode) return;
    setState(() => _isSaving = true);
    try {
      await widget.onChanged(mode);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save the theme. Try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
                  'Settings',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 28),
              _SettingsSection(
                title: 'App',
                children: [
                  _SettingsTile(
                    title: 'Theme',
                    icon: Icons.palette_outlined,
                    status: _themeLabels[widget.themeMode]!,
                    onTap: _isSaving ? null : _pickTheme,
                  ),
                  const _SettingsTile(
                    title: 'Habit reminders',
                    icon: Icons.notifications_outlined,
                    accent: Color(0xFF59C4D6),
                  ),
                  const _SettingsTile(
                    title: 'Backup & restore',
                    icon: Icons.backup_outlined,
                    accent: Color(0xFF77AAEE),
                  ),
                  const _SettingsTile(
                    title: 'Language',
                    icon: Icons.translate_rounded,
                    accent: Color(0xFFB09AEF),
                  ),
                  const _SettingsTile(
                    title: 'Help',
                    icon: Icons.help_outline,
                    accent: Color(0xFFEC91B2),
                  ),
                  const _SettingsTile(
                    title: 'Rate the app',
                    icon: Icons.star_outline,
                    accent: Color(0xFFE6B75E),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              const _SettingsSection(
                title: 'About',
                children: [
                  _SettingsTile(
                    title: 'Visit website',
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
    this.status = 'Coming soon',
    this.onTap,
  });

  final String title;
  final IconData icon;
  final Color? accent;
  final String status;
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
      status,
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
