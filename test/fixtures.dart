import 'package:timestudy/domain/study.dart';

/// Builds an element from readings typed in seconds as strings, e.g. '12.4'.
WorkElement el(String name, List<String> secs, {int every = 1, Set<int> exclude = const {}}) {
  var i = 0;
  return WorkElement(
    id: 'e-$name',
    name: name,
    everyUnits: every,
    readings: [
      for (final s in secs)
        Reading(
          id: '$name-${i++}',
          ms: _ms(s),
          at: DateTime(2026, 12, 29, 9),
          source: ReadingSource.typed,
          excluded: exclude.contains(i - 1),
          reason: exclude.contains(i - 1) ? 'dropped the label' : '',
        ),
    ],
  );
}

int _ms(String s) {
  final p = s.split('.');
  return int.parse(p[0]) * 1000 + (p.length > 1 ? int.parse(p[1].padRight(3, '0')) : 0);
}

Station st(String name, List<WorkElement> elements, {int operators = 1}) =>
    Station(id: 's-$name', name: name, operators: operators, elements: elements);

/// The made-up worked example on the docs page, after the wild pack reading
/// has been excluded. Hand results are in worked_example_test.dart.
Study workedExample({int testOperators = 1, bool excludeWild = true}) => Study(
  id: 'study-1',
  name: 'Pump assembly line',
  createdAt: DateTime(2026, 12, 29, 8),
  updatedAt: DateTime(2026, 12, 29, 8),
  demand: const Demand(periodLabel: 'one shift', periodMs: 480 * 60000, breaksMs: 30 * 60000, units: 600),
  stations: [
    st('Kit parts', [
      el('Pick housing', ['12.4', '12.8', '12.1', '12.6', '12.6']),
      el('Fit gasket', ['18.0', '18.4', '17.6', '18.2', '17.8']),
    ]),
    st('Screw cover', [
      el('Drive 4 screws', ['30.2', '29.8', '30.5', '29.5', '30.0']),
      el('Fetch screw box', ['40.0', '44.0'], every: 20),
    ]),
    st('Leak test', [
      el('Leak test', ['52.0', '51.0', '53.5', '52.5', '51.0']),
    ], operators: testOperators),
    st('Pack', [
      el('Bag and label', ['20.5', '21.0', '19.5', '20.0', '64.0'], exclude: excludeWild ? {4} : {}),
    ]),
  ],
);
