import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';

/// Returns true only if the user pressed [action].
Future<bool> confirm(BuildContext context,
    {required String title, String? text, required String action}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: Text(title),
      content: text == null ? null : Text(text),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(AppLocalizations.of(context).cancel)),
        TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action)),
      ],
    ),
  );
  return result ?? false;
}
