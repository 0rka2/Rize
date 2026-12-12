import 'package:flutter/widgets.dart';

import 'generated/app_localizations.dart';

enum AppLanguage {
  system(null, ''),
  german('de', 'Deutsch'),
  english('en', 'English'),
  spanish('es', 'Español'),
  russian('ru', 'Русский'),
  korean('ko', '한국어'),
  japanese('ja', '日本語');

  const AppLanguage(this.code, this.nativeName);

  final String? code;
  final String nativeName;

  Locale? get locale => code == null ? null : Locale(code!);

  String label(AppLocalizations strings) =>
      this == system ? strings.systemDefault : nativeName;

  static AppLanguage fromCode(String? code) => values.firstWhere(
    (language) => language.code == code,
    orElse: () => system,
  );
}
