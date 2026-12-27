import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';

class EmptySection extends StatelessWidget {
  const EmptySection({super.key, required this.icon, required this.title, this.text});

  final IconData icon;
  final String title;

  /// By default says that the section is not ready yet.
  final String? text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          children: [
            Icon(icon, size: 72, color: theme.colorScheme.primary),
            const SizedBox(height: 16),
            Text(title,
                textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(text ?? AppLocalizations.of(context).comingSoon,
                textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
