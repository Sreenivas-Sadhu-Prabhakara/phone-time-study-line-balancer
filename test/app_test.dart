import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timestudy/data/repository.dart';
import 'package:timestudy/data/store.dart';
import 'package:timestudy/main.dart';

/// The real app on a small phone, over a store held in memory. Any overflow
/// or exception fails the test.
Future<Store> pumpApp(WidgetTester tester, {double textScale = 1.0}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final store = Store(Repository.unavailable());
  await tester.pumpWidget(TimeStudyApp(store: store));
  await tester.pumpAndSettle();
  return store;
}

Future<void> tapText(WidgetTester tester, String text) async {
  if (find.text(text).evaluate().isEmpty) await tester.scrollUntilVisible(find.text(text), -300, scrollable: page);
  final f = find.text(text).last;
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> dialog(WidgetTester tester, String name, [String? count]) async {
  final fields = find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField));
  await tester.enterText(fields.at(0), name);
  if (count != null) await tester.enterText(fields.at(1), count);
  await tester.pumpAndSettle();
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
}

/// The vertical list on screen now (not one on a tab out of view).
final Finder page = find
    .byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down)
    .hitTestable()
    .first;

Future<void> typeReadings(WidgetTester tester, int card, List<String> secs) async {
  for (final s in secs) {
    final field = find.widgetWithText(TextField, 'Type a reading (seconds)').at(card);
    await tester.ensureVisible(field);
    await tester.enterText(field, s);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add reading').at(card));
    await tester.pumpAndSettle();
  }
}

Future<void> walkEveryScreen(WidgetTester tester, double textScale) async {
  final store = await pumpApp(tester, textScale: textScale);
  expect(find.text('No studies yet'), findsOneWidget);
  expect(find.textContaining('will be lost when the app closes'), findsOneWidget);

  // About
  await tester.tap(find.byTooltip('About and settings'));
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(find.text('What this app does not do'), 300, scrollable: page);
  expect(find.textContaining('not standard times'), findsOneWidget);
  await tester.pageBack();
  await tester.pumpAndSettle();

  // A study
  await tapText(tester, 'New study');
  await dialog(tester, 'Line 2');
  expect(find.text('Line 2'), findsWidgets);
  expect(find.textContaining('Not entered yet'), findsOneWidget);

  // Demand: 480 min shift, 30 min of breaks, 600 units → 45.00 s takt.
  await tapText(tester, 'Edit demand');
  await tester.enterText(find.byType(TextField).at(0), 'one shift');
  await tester.enterText(find.byType(TextField).at(1), '480');
  await tester.enterText(find.byType(TextField).at(2), '30');
  await tester.enterText(find.byType(TextField).at(3), '600');
  await tester.pumpAndSettle();
  expect(find.textContaining('= 45.00 s per unit'), findsOneWidget);
  await tapText(tester, 'Save demand');
  expect(find.textContaining('= 45.00 s'), findsOneWidget);

  // Two stations
  await tapText(tester, 'Add station');
  await dialog(tester, 'Assemble', '1');
  await tapText(tester, 'Add station');
  await dialog(tester, 'assemble', '1');
  expect(find.textContaining('already a station called "Assemble"'), findsOneWidget);
  tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).removeCurrentSnackBar();
  await tester.pumpAndSettle();
  await tapText(tester, 'Add station');
  await dialog(tester, 'Test', '2');
  expect(store.data.studies.single.stations, hasLength(2));

  // The balance is blocked until every station is timed.
  await tapText(tester, 'Balance');
  expect(find.text('No balance yet'), findsOneWidget);
  expect(find.textContaining('Test has no work elements yet.'), findsOneWidget);
  await tapText(tester, 'Line');

  // Station 1: two elements, typed readings, one wild.
  await tapText(tester, 'Assemble');
  expect(find.textContaining('No work elements yet'), findsOneWidget);
  await tapText(tester, 'Add work element');
  await dialog(tester, 'Fit cover', '1');
  await tapText(tester, 'Add work element');
  await dialog(tester, 'Refill screws', '20');
  await typeReadings(tester, 0, ['20.0', '21.0', '19.0', '20.0', '40.0']);
  expect(find.textContaining('Flagged: more than 30% from the median 20.00 s'), findsOneWidget);
  expect(find.textContaining('5 counted · average 24.00 s'), findsOneWidget);

  // A comma is refused with what was typed.
  await tester.enterText(find.widgetWithText(TextField, 'Type a reading (seconds)').at(1), '12,5');
  await tester.pumpAndSettle();
  expect(find.textContaining('Cannot read the comma in "12,5"'), findsOneWidget);
  await typeReadings(tester, 1, ['60']);
  expect(find.textContaining('÷ 20 = 3.00 per unit'), findsNothing);
  expect(find.textContaining('÷ 20 = 3.00 s per unit'), findsOneWidget);

  // Exclude the wild reading, with a reason.
  await tapText(tester, '40.000');
  expect(find.text('Exclude from the average'), findsOneWidget);
  await tester.enterText(find.widgetWithText(TextField, 'Why it does not count'), 'dropped the cover');
  await tapText(tester, 'Exclude from the average');
  expect(find.textContaining('4 counted (1 excluded) · average 20.00 s'), findsOneWidget);

  // The stopwatch screen opens, and nothing is recorded without a tap.
  await tapText(tester, 'Time with the stopwatch');
  expect(find.text('Fit cover'), findsOneWidget);
  expect(find.text('Start as "Fit cover" begins'), findsOneWidget);
  await tester.pageBack();
  await tester.pumpAndSettle();
  await tester.pageBack();
  await tester.pumpAndSettle();

  // Station 2
  await tapText(tester, 'Test');
  await tapText(tester, 'Add work element');
  await dialog(tester, 'Leak test', '1');
  await typeReadings(tester, 0, ['50', '52', '48', '50', '50']);
  await tester.pageBack();
  await tester.pumpAndSettle();

  // Assemble = 20.00 + 3.00 = 23.00 s; Test = 50.00 / 2 = 25.00 s per unit.
  await tapText(tester, 'Balance');
  expect(find.text('Every station is within takt'), findsOneWidget);
  expect(
    find.textContaining('Bottleneck Test: 25.00 s per unit against takt 45.00 s, 20.00 s inside takt'),
    findsOneWidget,
  );
  // 73.00 / (3 × 25.00) = 97.33% → 97.3%
  await tester.scrollUntilVisible(find.textContaining('97.3% ='), 200, scrollable: page);
  expect(find.textContaining('97.3% = 73.00 s ÷ (3 operators × 25.00 s)'), findsOneWidget);
  await tester.scrollUntilVisible(find.text('Before you rely on this'), 200, scrollable: page);
  for (final c in ['"Fit cover" has 4 readings; take 1 more', '"Refill screws" has 1 reading; take 4 more']) {
    await tester.scrollUntilVisible(find.textContaining(c), 200, scrollable: page);
    expect(find.textContaining(c), findsOneWidget);
  }
}

void main() {
  testWidgets('every screen at 390×844', (tester) => walkEveryScreen(tester, 1.0));
  testWidgets('every screen at text scale 1.3', (tester) => walkEveryScreen(tester, 1.3));

  testWidgets('the stopwatch records laps in order, and Undo takes one back', (tester) async {
    final store = await pumpApp(tester);
    await tapText(tester, 'New study');
    await dialog(tester, 'L');
    await tapText(tester, 'Add station');
    await dialog(tester, 'S', '1');
    await tapText(tester, 'S');
    await tapText(tester, 'Add work element');
    await dialog(tester, 'A', '1');
    await tapText(tester, 'Add work element');
    await dialog(tester, 'B', '1');
    await tapText(tester, 'Time with the stopwatch');

    Future<void> tapAfter(String text) => tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 30));
      await tester.pump();
      await tester.tap(find.text(text));
      await tester.pump();
      await Future<void>.delayed(Duration.zero);
      await tester.pump();
    });

    await tapAfter('Start as "A" begins');
    await tapAfter('Done: A');
    await tapAfter('Done: B');
    await tapAfter('Done: A');
    await tester.pump();
    var readings = store.data.studies.single.stations.single.elements.map((e) => e.readings.length).toList();
    expect(readings, [2, 1]);
    expect(find.textContaining('Cycle 2'), findsWidgets);

    await tapAfter('Undo last tap');
    readings = store.data.studies.single.stations.single.elements.map((e) => e.readings.length).toList();
    expect(readings, [1, 1]);
    expect(find.text('Done: A'), findsOneWidget);
    expect(store.data.studies.single.stations.single.elements.first.readings.single.ms, greaterThanOrEqualTo(30));

    await tester.tap(find.text('Stop'));
    await tester.pump();
    expect(find.textContaining('element in progress was not recorded'), findsOneWidget);
  });
}
