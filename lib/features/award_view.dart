import 'package:flutter/material.dart';

import '../core/formatters.dart';
import '../core/statistics.dart';
import '../l10n/app_localizations.dart';

String awardName(Award award, AppLocalizations l) {
  final value = formatInteger(award.value, l.localeName);
  return switch (award.kind) {
    AwardKind.walks =>
      award.value == 1 ? l.awardFirstWalk : l.awardWalks(award.value),
    AwardKind.totalKm => l.awardTotalKm(value),
    AwardKind.walkKm => l.awardWalkKm(value),
    AwardKind.daySteps => l.awardDaySteps(value),
    AwardKind.streak => l.awardStreak(award.value),
  };
}

class AwardView extends StatelessWidget {
  const AwardView({super.key, required this.award, required this.earned});

  final Award award;
  final bool earned;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final icon = switch (award.kind) {
      AwardKind.walks => Icons.directions_walk,
      AwardKind.totalKm => Icons.public,
      AwardKind.walkKm => Icons.route,
      AwardKind.daySteps => Icons.bolt,
      AwardKind.streak => Icons.local_fire_department,
    };
    return Semantics(
      label: earned ? l.awardEarned : l.awardNotEarned,
      child: SizedBox(
        width: 88,
        child: Column(
          children: [
            CircleAvatar(
              radius: 28,
              backgroundColor:
                  earned ? colors.primary : colors.surfaceContainerHighest,
              child: Icon(earned ? icon : Icons.lock_outline,
                  color: earned ? colors.onPrimary : colors.outline),
            ),
            const SizedBox(height: 4),
            Text(awardName(award, l),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
