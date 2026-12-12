import '../l10n/generated/app_localizations.dart';

extension RankCopy on AppLocalizations {
  String get rankInfoTitle => 'How ranks work';
  String get rankInfoBody =>
      'Complete every habit due that day to build your rank streak. Days with no habits due pause the streak. A missed scheduled day lowers your rank by one and resets your progress to that rank’s starting threshold. Today is only counted once the day ends. Ember starts at 0 days, then Spark at 14, Flame at 30, Blaze at 100, and Inferno at 200.';
  String get currentRank => 'Current rank';
  String get highestRank => 'You reached the highest rank';
  String get rankEmber => 'Ember';
  String get rankSpark => 'Spark';
  String get rankFlame => 'Flame';
  String get rankBlaze => 'Blaze';
  String get rankInferno => 'Inferno';

  String nextRank(String rank) => 'Next rank: $rank';

  String rankDays(int current, int target) => '$current / $target days';

  String daysToNextRank(int count) => '$count more days to reach the next rank';
}
