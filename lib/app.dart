import 'package:flutter/material.dart';

import 'core/settings_controller.dart';
import 'core/theme.dart';
import 'core/walk_announcer.dart';
import 'core/walk_recorder.dart';
import 'features/help.dart';
import 'features/history_page.dart';
import 'features/home_page.dart';
import 'features/map_page.dart';
import 'features/settings_page.dart';
import 'features/stats_page.dart';
import 'l10n/app_localizations.dart';
import 'platform/updater.dart';

class OpenWalkApp extends StatelessWidget {
  const OpenWalkApp(
      {super.key,
      required this.settings,
      required this.recorder,
      required this.announcer,
      required this.updater});

  final SettingsController settings;
  final WalkRecorder recorder;
  final WalkAnnouncer announcer;
  final Updater updater;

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
        home: AppShell(
            settings: settings,
            recorder: recorder,
            announcer: announcer,
            updater: updater),
      ),
    );
  }
}

class AppShell extends StatefulWidget {
  const AppShell(
      {super.key,
      required this.settings,
      required this.recorder,
      required this.announcer,
      required this.updater});

  final SettingsController settings;
  final WalkRecorder recorder;
  final WalkAnnouncer announcer;
  final Updater updater;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Waiting for a walk may begin only when the app is on the screen.
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _onShown());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _onShown();
  }

  void _onShown() {
    widget.recorder.onAppResumed();
    if (widget.settings.takeUpdateCheck(DateTime.now())) {
      widget.updater.check(quiet: true);
    }
  }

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
      0 => HomePage(
          settings: widget.settings,
          recorder: widget.recorder,
          announcer: widget.announcer,
          updater: widget.updater),
      1 => MapPage(settings: widget.settings, recorder: widget.recorder),
      2 => HistoryPage(recorder: widget.recorder, settings: widget.settings),
      3 => StatsPage(recorder: widget.recorder, settings: widget.settings),
      _ => SettingsPage(
          settings: widget.settings,
          recorder: widget.recorder,
          updater: widget.updater,
          alerts: widget.announcer.alerts),
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(_index == 0 ? l.appTitle : titles[_index]),
        actions: [
          HelpPage.button(
              context,
              const [
                Help.home,
                Help.mapPage,
                Help.historyPage,
                Help.stats,
                Help.settings,
              ][_index]),
        ],
      ),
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
