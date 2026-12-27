import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_walk/app.dart';
import 'package:open_walk/features/award_view.dart';
import 'package:open_walk/features/bar_chart.dart';
import 'package:open_walk/features/help.dart';
import 'package:open_walk/platform/phone.dart';
import 'package:open_walk/platform/updater.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:open_walk/core/settings_controller.dart';
import 'package:open_walk/core/route.dart';
import 'package:open_walk/core/walk.dart';
import 'package:open_walk/core/walk_announcer.dart';
import 'package:open_walk/core/walk_recorder.dart';
import 'package:open_walk/core/walk_sensors.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

Future<SettingsController> pumpApp(
    WidgetTester tester, Map<String, Object> saved,
    {FakeSensors? sensors, MemoryRepository? repository}) async {
  SharedPreferences.setMockInitialValues(saved);
  final settings = SettingsController(await SharedPreferences.getInstance());
  final recorder = WalkRecorder(
      sensors: sensors ?? FakeSensors(),
      repository: repository ?? MemoryRepository());
  await recorder.init();
  addTearDown(recorder.dispose);
  final announcer = WalkAnnouncer(
      recorder: recorder,
      alerts: FakeAlerts(),
      options: () => settings.voice,
      goal: () => settings.goal,
      texts: () => currentTexts(settings.locale),
      speechTexts: () => currentTexts(settings.locale),
      awardName: awardName);
  await tester.pumpWidget(OpenWalkApp(
      settings: settings,
      recorder: recorder,
      announcer: announcer,
      updater: Updater(installer: FakeInstaller())));
  await tester.pumpAndSettle();
  return settings;
}

void main() {
  for (final code in ['ru', 'en', 'ar']) {
    testWidgets('all sections fit a small screen: $code', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final now = DateTime.now();
      final repository = MemoryRepository();
      await repository.create(Walk(
          startedAt: now,
          endedAt: now,
          meters: 12345,
          steps: 23456,
          walkingTime: const Duration(hours: 3)));
      // An unfinished walk shows the fullest version of the main screen.
      await repository.create(Walk(startedAt: now, meters: 1200));
      for (final id in [1, 2]) {
        repository.routes[id] = [
          for (var i = 0; i < 20; i++)
            RoutePoint(fixAt(i * 20, now), startsSegment: i % 10 == 0),
        ];
      }
      await pumpApp(tester, {'language': code}, repository: repository);

      expect(Directionality.of(tester.element(find.byType(NavigationBar))),
          code == 'ar' ? TextDirection.rtl : TextDirection.ltr);
      for (var i = 0; i < 5; i++) {
        await tester.tap(find.byType(NavigationDestination).at(i));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        if (i == 1) {
          expect(find.byType(FlutterMap), findsOneWidget);
          expect(find.byType(TileLayer), findsNothing,
              reason: 'the map must not be downloaded without consent');
        }
        if (i == 3) {
          await tester.drag(find.byType(ListView).last, const Offset(0, -200));
          await tester.pumpAndSettle();
          expect(find.byType(BarChart), findsOneWidget);
          await tester.drag(find.byType(ListView).last, const Offset(0, 600));
          await tester.pumpAndSettle();
          for (final chip in [2, 3, 0]) {
            await tester.tap(find.byType(ChoiceChip).at(chip));
            await tester.pumpAndSettle();
            // The length of the list becomes known only while scrolling.
            for (var n = 0; n < 4; n++) {
              await tester.drag(
                  find.byType(ListView).last, const Offset(0, -1500));
              await tester.pumpAndSettle();
            }
            expect(find.byType(AwardView), findsWidgets);
            expect(tester.takeException(), isNull);
            await tester.drag(
                find.byType(ListView).last, const Offset(0, 6000));
            await tester.pumpAndSettle();
          }
        }
        if (i == 4) {
          await tester.drag(find.byType(ListView).last, const Offset(0, -6000));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
        if (i == 2) {
          await tester.tap(find.byType(ListTile).first);
          await tester.pumpAndSettle();
          expect(find.byType(FlutterMap), findsOneWidget);
          expect(tester.takeException(), isNull);
          // Not over the map, which moves by itself.
          await tester.dragFrom(const Offset(160, 500), const Offset(0, -400));
          await tester.pumpAndSettle();
          await tester.dragFrom(const Offset(20, 540), const Offset(0, -3000));
          await tester.pumpAndSettle();
          expect(find.byType(TextField), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.tap(find.byType(BackButton));
          await tester.pumpAndSettle();
        }
      }
    });
  }

  testWidgets('first walk: explanation, pause, finish, history',
      (tester) async {
    final sensors = FakeSensors()..access = LocationAccess.denied;
    await pumpApp(tester, {'language': 'ru'}, sensors: sensors);
    await tester.tap(find.text('Начать'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Физическая активность'), findsOneWidget);
    await tester.tap(find.text('Продолжить'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Нет доступа к местоположению'), findsOneWidget);
    sensors.step(77);
    await tester.pump();
    await tester.pump();
    expect(find.text('77'), findsOneWidget);

    await tester.tap(find.text('Пауза'));
    // Cancelling a stream completes outside of the fake clock of the test.
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Завершить'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Завершить'));
    await tester.pumpAndSettle();
    expect(find.text('Начать'), findsOneWidget);

    await tester.tap(find.byType(NavigationDestination).at(2));
    await tester.pumpAndSettle();
    expect(find.textContaining('77 шагов'), findsOneWidget);
  });

  testWidgets('default goal is 6 km and changes are saved', (tester) async {
    final settings = await pumpApp(tester, {'language': 'ru'});
    expect(settings.goal.value, 6);
    await tester.tap(find.byType(NavigationDestination).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    expect(find.text('6,5 км'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getDouble('goal.distance'), 6.5);
  });

  testWidgets('automatic start is off and is explained before turning on',
      (tester) async {
    final settings = await pumpApp(tester, {'language': 'ru'});
    expect(settings.walkOptions.autoStart, isFalse);
    expect(settings.walkOptions.autoPause, isTrue);
    await tester.tap(find.byType(NavigationDestination).last);
    await tester.pumpAndSettle();
    final toggle = find.text('Начинать автоматически');
    await tester.scrollUntilVisible(toggle, 100,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.textContaining('постоянное уведомление'), findsOneWidget);
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(settings.walkOptions.autoStart, isFalse);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Включить'));
    await tester.pumpAndSettle();
    expect(settings.walkOptions.autoStart, isTrue);
  });

  for (final code in ['ru', 'en', 'ar']) {
    testWidgets('every function is explained: $code', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpApp(tester, {'language': code});
      final l = currentTexts(Locale(code));
      for (final help in Help.values) {
        showHelp(tester.element(find.byType(NavigationBar)), help);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text(help.text(l)), findsOneWidget);
        await tester.tap(find.text(l.gotIt));
        await tester.pumpAndSettle();
      }
      // A tap on a number of the main screen explains it.
      await tester.tap(find.textContaining(l.steps).first);
      await tester.pumpAndSettle();
      expect(find.text(l.helpSteps), findsOneWidget);
    });
  }

  test('all explanations are listed on the help pages', () {
    expect(
        {
          ...Help.home,
          ...Help.mapPage,
          ...Help.historyPage,
          ...Help.walkPage,
          ...Help.stats,
          ...Help.settings,
        },
        Help.values.toSet());
  });
}
