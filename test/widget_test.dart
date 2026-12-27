import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_walk/app.dart';
import 'package:open_walk/core/settings_controller.dart';
import 'package:open_walk/core/walk_session.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<SettingsController> pumpApp(
    WidgetTester tester, Map<String, Object> saved) async {
  SharedPreferences.setMockInitialValues(saved);
  final settings = SettingsController(await SharedPreferences.getInstance());
  await tester.pumpWidget(
      OpenWalkApp(settings: settings, session: WalkSession()));
  await tester.pumpAndSettle();
  return settings;
}

void main() {
  for (final code in ['ru', 'en', 'ar']) {
    testWidgets('all sections fit a small screen: $code', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpApp(tester, {'language': code});

      expect(Directionality.of(tester.element(find.byType(NavigationBar))),
          code == 'ar' ? TextDirection.rtl : TextDirection.ltr);
      for (var i = 0; i < 5; i++) {
        await tester.tap(find.byType(NavigationDestination).at(i));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  }

  testWidgets('start, pause, resume and finish', (tester) async {
    await pumpApp(tester, {'language': 'ru'});
    await tester.tap(find.text('Начать'));
    await tester.pump();
    await tester.tap(find.text('Пауза'));
    await tester.pump();
    await tester.tap(find.text('Продолжить'));
    await tester.pump();
    await tester.tap(find.text('Завершить'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Завершить'));
    await tester.pumpAndSettle();
    expect(find.text('Начать'), findsOneWidget);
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
}
