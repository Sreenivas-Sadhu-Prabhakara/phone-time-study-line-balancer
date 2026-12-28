/// Every change the app can make to its data, as pure functions.
///
/// Each returns an [Outcome]: the new data (identical to the old when the
/// change is refused) and a message the user must see, or null. Pure Dart.
library;

import 'study.dart';

class Outcome {
  const Outcome(this.data, [this.message]);
  final AppData data;
  final String? message;
}

Outcome _refuse(AppData d, String why) => Outcome(d, why);

/// Names must be told apart by more than case, spaces or punctuation.
String? _clash(String name, Iterable<String> others, String what) {
  if (name.trim().isEmpty) return 'Give the $what a name.';
  final k = nameKey(name);
  if (k.isEmpty) return 'Give the $what a name with a letter or digit in it.';
  for (final o in others) {
    if (nameKey(o) == k) return 'There is already a $what called "$o". Use one name for one thing.';
  }
  return null;
}

Outcome addStudy(AppData d, {required String id, required String name, required DateTime now}) {
  final clash = _clash(name, d.studies.map((s) => s.name), 'study');
  if (clash != null) return _refuse(d, clash);
  final s = Study(id: id, name: name.trim(), createdAt: now, updatedAt: now);
  return Outcome(d.copyWith(studies: [s, ...d.studies]));
}

Outcome _study(AppData d, String studyId, DateTime now, Outcome Function(Study) f) {
  final s = d.study(studyId);
  if (s == null) return _refuse(d, 'That study is no longer here.');
  return f(s);
}

Outcome _put(AppData d, Study s, DateTime now, [String? message]) =>
    Outcome(d.copyWith(studies: [for (final x in d.studies) x.id == s.id ? s.copyWith(updatedAt: now) : x]), message);

Outcome renameStudy(AppData d, String studyId, String name, DateTime now) => _study(d, studyId, now, (s) {
  final clash = _clash(name, d.studies.where((x) => x.id != studyId).map((x) => x.name), 'study');
  return clash != null ? _refuse(d, clash) : _put(d, s.copyWith(name: name.trim()), now);
});

Outcome deleteStudy(AppData d, String studyId) => Outcome(
  d.copyWith(
    studies: [
      for (final s in d.studies)
        if (s.id != studyId) s,
    ],
  ),
);

/// Sets the period, planned stops and demand. Stops longer than the period
/// are refused here as well as reported by the takt check.
Outcome setDemand(AppData d, String studyId, Demand demand, DateTime now) => _study(d, studyId, now, (s) {
  if (demand.periodMs != null && demand.breaksMs >= demand.periodMs!) {
    return _refuse(d, 'Planned stops must be shorter than the period.');
  }
  if (demand.units == 0) return _refuse(d, 'Demand must be at least 1 unit.');
  return _put(d, s.copyWith(demand: demand), now);
});

Outcome addStation(
  AppData d,
  String studyId, {
  required String id,
  required String name,
  required int operators,
  required DateTime now,
}) => _study(d, studyId, now, (s) {
  final clash = _clash(name, s.stations.map((x) => x.name), 'station');
  if (clash != null) return _refuse(d, clash);
  if (operators < 1) return _refuse(d, 'A station needs at least 1 operator.');
  return _put(
    d,
    s.copyWith(
      stations: [
        ...s.stations,
        Station(id: id, name: name.trim(), operators: operators),
      ],
    ),
    now,
  );
});

Outcome _station(AppData d, String studyId, String stationId, DateTime now, Outcome Function(Study, Station) f) =>
    _study(d, studyId, now, (s) {
      final st = s.station(stationId);
      if (st == null) return _refuse(d, 'That station is no longer here.');
      return f(s, st);
    });

Outcome _putStation(AppData d, Study s, Station st, DateTime now) =>
    _put(d, s.copyWith(stations: [for (final x in s.stations) x.id == st.id ? st : x]), now);

Outcome editStation(AppData d, String studyId, String stationId, String name, int operators, DateTime now) =>
    _station(d, studyId, stationId, now, (s, st) {
      final clash = _clash(name, s.stations.where((x) => x.id != stationId).map((x) => x.name), 'station');
      if (clash != null) return _refuse(d, clash);
      if (operators < 1) return _refuse(d, 'A station needs at least 1 operator.');
      return _putStation(d, s, st.copyWith(name: name.trim(), operators: operators), now);
    });

Outcome deleteStation(AppData d, String studyId, String stationId, DateTime now) => _station(
  d,
  studyId,
  stationId,
  now,
  (s, st) => _put(
    d,
    s.copyWith(
      stations: [
        for (final x in s.stations)
          if (x.id != stationId) x,
      ],
    ),
    now,
  ),
);

/// Moves a station one place earlier (-1) or later (+1) along the line.
Outcome moveStation(AppData d, String studyId, String stationId, int by, DateTime now) =>
    _station(d, studyId, stationId, now, (s, st) {
      final list = [...s.stations];
      final i = list.indexWhere((x) => x.id == stationId);
      final j = i + by;
      if (j < 0 || j >= list.length) return Outcome(d);
      list[i] = list[j];
      list[j] = st;
      return _put(d, s.copyWith(stations: list), now);
    });

Outcome addElement(
  AppData d,
  String studyId,
  String stationId, {
  required String id,
  required String name,
  required int everyUnits,
  required DateTime now,
}) => _station(d, studyId, stationId, now, (s, st) {
  final clash = _clash(name, st.elements.map((x) => x.name), 'element at this station');
  if (clash != null) return _refuse(d, clash);
  if (everyUnits < 1) return _refuse(d, '"Once every" must be at least 1 unit.');
  return _putStation(
    d,
    s,
    st.copyWith(
      elements: [
        ...st.elements,
        WorkElement(id: id, name: name.trim(), everyUnits: everyUnits),
      ],
    ),
    now,
  );
});

Outcome _element(
  AppData d,
  String studyId,
  String stationId,
  String elementId,
  DateTime now,
  WorkElement? Function(WorkElement) f, {
  String? Function(Station)? check,
}) => _station(d, studyId, stationId, now, (s, st) {
  if (!st.elements.any((e) => e.id == elementId)) return _refuse(d, 'That element is no longer here.');
  final why = check?.call(st);
  if (why != null) return _refuse(d, why);
  final next = <WorkElement>[];
  for (final e in st.elements) {
    if (e.id != elementId) {
      next.add(e);
      continue;
    }
    final changed = f(e);
    if (changed != null) next.add(changed);
  }
  return _putStation(d, s, st.copyWith(elements: next), now);
});

Outcome editElement(
  AppData d,
  String studyId,
  String stationId,
  String elementId,
  String name,
  int everyUnits,
  DateTime now,
) => _element(
  d,
  studyId,
  stationId,
  elementId,
  now,
  (e) => e.copyWith(name: name.trim(), everyUnits: everyUnits),
  check: (st) =>
      _clash(name, st.elements.where((x) => x.id != elementId).map((x) => x.name), 'element at this station') ??
      (everyUnits < 1 ? '"Once every" must be at least 1 unit.' : null),
);

Outcome deleteElement(AppData d, String studyId, String stationId, String elementId, DateTime now) =>
    _element(d, studyId, stationId, elementId, now, (_) => null);

Outcome addReading(AppData d, String studyId, String stationId, String elementId, Reading r, DateTime now) {
  if (r.ms < 1) return _refuse(d, 'A reading of 0 is not a time.');
  return _element(d, studyId, stationId, elementId, now, (e) => e.copyWith(readings: [...e.readings, r]));
}

/// Takes back a reading just recorded by the stopwatch (its Undo). Typed and
/// older readings are excluded instead, so they stay on record.
Outcome removeReading(AppData d, String studyId, String stationId, String elementId, String readingId, DateTime now) =>
    _element(
      d,
      studyId,
      stationId,
      elementId,
      now,
      (e) => e.copyWith(
        readings: [
          for (final r in e.readings)
            if (r.id != readingId) r,
        ],
      ),
    );

/// Excludes a reading from the average (with a reason) or counts it again.
Outcome setExcluded(
  AppData d,
  String studyId,
  String stationId,
  String elementId,
  String readingId, {
  required bool excluded,
  String reason = '',
  required DateTime now,
}) {
  if (excluded && reason.trim().isEmpty) return _refuse(d, 'Say why this reading does not count.');
  return _element(
    d,
    studyId,
    stationId,
    elementId,
    now,
    (e) => e.copyWith(
      readings: [
        for (final r in e.readings)
          r.id == readingId ? r.copyWith(excluded: excluded, reason: excluded ? reason.trim() : '') : r,
      ],
    ),
  );
}

Outcome setFlagPercent(AppData d, int percent) {
  if (percent < 1 || percent > 100) return _refuse(d, 'Use a number from 1 to 100.');
  return Outcome(d.copyWith(flagPercent: percent));
}
