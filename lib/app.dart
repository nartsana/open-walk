import 'package:flutter/material.dart';

import 'core/settings_controller.dart';
import 'core/theme.dart';
import 'core/walk_session.dart';
import 'features/empty_section.dart';
import 'features/home_page.dart';
import 'features/settings_page.dart';
import 'l10n/app_localizations.dart';

class OpenWalkApp extends StatelessWidget {
  const OpenWalkApp({super.key, required this.settings, required this.session});

  final SettingsController settings;
  final WalkSession session;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => MaterialApp(
        debugShowCheckedModeBanner: false,
        onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
        locale: settings.locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        // English goes first: it is the fallback for unsupported languages.
        supportedLocales: SettingsController.supportedLocales,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: settings.themeMode,
        home: AppShell(settings: settings, session: session),
      ),
    );
  }
}

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.settings, required this.session});

  final SettingsController settings;
  final WalkSession session;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final titles = [
      l.navHome,
      l.navMap,
      l.navHistory,
      l.navStats,
      l.navSettings,
    ];
    final page = switch (_index) {
      0 => HomePage(settings: widget.settings, session: widget.session),
      1 => EmptySection(icon: Icons.map_outlined, title: l.mapEmpty),
      2 => EmptySection(icon: Icons.history, title: l.historyEmpty),
      3 => EmptySection(icon: Icons.bar_chart, title: l.statsEmpty),
      _ => SettingsPage(settings: widget.settings),
    };
    return Scaffold(
      appBar: AppBar(title: Text(_index == 0 ? l.appTitle : titles[_index])),
      body: SafeArea(child: page),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
        destinations: [
          NavigationDestination(
              icon: const Icon(Icons.directions_walk), label: titles[0]),
          NavigationDestination(
              icon: const Icon(Icons.map_outlined), label: titles[1]),
          NavigationDestination(
              icon: const Icon(Icons.history), label: titles[2]),
          NavigationDestination(
              icon: const Icon(Icons.bar_chart), label: titles[3]),
          NavigationDestination(
              icon: const Icon(Icons.settings_outlined), label: titles[4]),
        ],
      ),
    );
  }
}
