import 'package:flutter/material.dart';

import '../l10n/localized.dart';

class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final strings = l10n(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final outline = colors.onSurface.withValues(alpha: 0.12);
    final questions = [
      (strings.helpEditQuestion, strings.helpEditAnswer),
      (strings.helpQuitQuestion, strings.helpQuitAnswer),
      (strings.helpStreakQuestion, strings.helpStreakAnswer),
      (strings.helpNotesQuestion, strings.helpNotesAnswer),
    ];

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        backgroundColor: theme.scaffoldBackgroundColor,
        title: Text(
          strings.help,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: _GuideList(
        children: [
          _SectionHeading(strings.helpQuickStart),
          const SizedBox(height: 8),
          _GuideCard(
            child: Column(
              children: [
                _GuideItem(
                  Icons.add_rounded,
                  strings.helpCreateHabit,
                  strings.helpCreateHabitTip,
                ),
                Divider(height: 1, color: outline),
                _GuideItem(
                  Icons.checklist_rounded,
                  strings.helpTracking,
                  strings.helpTrackingTip,
                ),
                Divider(height: 1, color: outline),
                _GuideItem(
                  Icons.event_available_outlined,
                  strings.helpToday,
                  strings.helpTodayTip,
                ),
                Divider(height: 1, color: outline),
                _GuideItem(
                  Icons.bar_chart_rounded,
                  strings.helpProgress,
                  strings.helpProgressTip,
                ),
                Divider(height: 1, color: outline),
                _GuideItem(
                  Icons.calendar_month_outlined,
                  strings.helpPastCheckIn,
                  strings.helpPastCheckInTip,
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          _SectionHeading(strings.helpCommonQuestions),
          const SizedBox(height: 8),
          _GuideCard(
            child: ExpansionPanelList.radio(
              dividerColor: outline,
              elevation: 0,
              expandedHeaderPadding: EdgeInsets.zero,
              materialGapSize: 0,
              children: [
                for (final (question, answer) in questions)
                  ExpansionPanelRadio(
                    value: question,
                    backgroundColor: colors.surface,
                    canTapOnHeader: true,
                    headerBuilder:
                        (context, isExpanded) => ListTile(
                          title: Text(
                            question,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    body: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                        child: Text(
                          answer,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({required this.onContinue, super.key});

  final VoidCallback? onContinue;

  @override
  Widget build(BuildContext context) {
    final strings = l10n(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final features = [
      (
        Icons.playlist_add_rounded,
        strings.welcomeHabits,
        strings.welcomeHabitsTip,
      ),
      (
        Icons.checklist_rounded,
        strings.welcomeTracking,
        strings.welcomeTrackingTip,
      ),
      (
        Icons.bar_chart_rounded,
        strings.helpProgress,
        strings.welcomeProgressTip,
      ),
      (
        Icons.calendar_month_outlined,
        strings.welcomeHistory,
        strings.welcomeHistoryTip,
      ),
    ];

    return Scaffold(
      body: _GuideList(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Semantics(
              header: true,
              child: Text(
                strings.welcomeTitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          for (final (icon, title, description) in features)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _GuideCard(child: _GuideItem(icon, title, description)),
            ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: onContinue,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 48),
              foregroundColor:
                  colors.brightness == Brightness.dark
                      ? colors.onPrimary
                      : colors.onSurface,
            ),
            child: Text(strings.welcomeStart, textAlign: TextAlign.center),
          ),
        ],
      ),
    );
  }
}

class _GuideList extends StatelessWidget {
  const _GuideList({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: children,
        ),
      ),
    ),
  );
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 4),
      child: Semantics(
        header: true,
        child: Text(
          title.toUpperCase(),
          semanticsLabel: title,
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w700,
            letterSpacing: 1,
          ),
        ),
      ),
    );
  }
}

class _GuideCard extends StatelessWidget {
  const _GuideCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      color: colors.surface,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.onSurface.withValues(alpha: 0.12)),
      ),
      child: child,
    );
  }
}

class _GuideItem extends StatelessWidget {
  const _GuideItem(this.icon, this.title, this.description);

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              icon,
              size: 20,
              color: Color.alphaBlend(
                colors.onSurface.withValues(alpha: 0.35),
                colors.primary,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
