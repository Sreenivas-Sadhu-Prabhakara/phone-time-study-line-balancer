/// The data of a time study: a line, its stations, each station's work
/// elements, and every stopwatch reading taken of them.
///
/// Immutable values with exact JSON round-trips. Pure Dart.
library;

/// How a reading got into the study.
enum ReadingSource { stopwatch, typed }

/// One observed time for one element, in one cycle.
///
/// A reading is never edited. A reading that should not count (the operator
/// dropped a part, the watch was started late) is [excluded] with a [reason]
/// and stays on the screen, struck through, so the average can be checked
/// against every number that was taken.
class Reading {
  const Reading({
    required this.id,
    required this.ms,
    required this.at,
    required this.source,
    this.excluded = false,
    this.reason = '',
  });

  final String id;

  /// The observed time in milliseconds. Always at least 1.
  final int ms;

  /// When the reading was recorded on this phone.
  final DateTime at;
  final ReadingSource source;
  final bool excluded;
  final String reason;

  Reading copyWith({bool? excluded, String? reason}) => Reading(
    id: id,
    ms: ms,
    at: at,
    source: source,
    excluded: excluded ?? this.excluded,
    reason: reason ?? this.reason,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'ms': ms,
    'at': at.toIso8601String(),
    'source': source.name,
    'excluded': excluded,
    'reason': reason,
  };

  static Reading fromJson(Object? j) {
    final m = _map(j, 'reading');
    final ms = _int(m, 'ms');
    if (ms < 1) throw FormatException('A reading of $ms ms is not a time.');
    return Reading(
      id: _str(m, 'id'),
      ms: ms,
      at: DateTime.parse(_str(m, 'at')),
      source: _source(_str(m, 'source')),
      excluded: _bool(m, 'excluded'),
      reason: _str(m, 'reason'),
    );
  }
}

/// One work element of a station, for example "pick housing, place in fixture".
class WorkElement {
  const WorkElement({required this.id, required this.name, this.everyUnits = 1, this.readings = const []});

  final String id;
  final String name;

  /// How many units of product share one occurrence of this element. 1 for an
  /// element done on every unit; 20 for "fetch a new box of screws" done once
  /// every 20 units. Its time per unit is the average reading / [everyUnits].
  final int everyUnits;
  final List<Reading> readings;

  WorkElement copyWith({String? name, int? everyUnits, List<Reading>? readings}) => WorkElement(
    id: id,
    name: name ?? this.name,
    everyUnits: everyUnits ?? this.everyUnits,
    readings: readings ?? this.readings,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'everyUnits': everyUnits,
    'readings': [for (final r in readings) r.toJson()],
  };

  static WorkElement fromJson(Object? j) {
    final m = _map(j, 'element');
    final every = _int(m, 'everyUnits');
    if (every < 1) throw FormatException('An element done once every $every units cannot be read.');
    return WorkElement(
      id: _str(m, 'id'),
      name: _str(m, 'name'),
      everyUnits: every,
      readings: [for (final r in _list(m, 'readings')) Reading.fromJson(r)],
    );
  }
}

/// One station (workplace) on the line.
class Station {
  const Station({required this.id, required this.name, this.operators = 1, this.elements = const []});

  final String id;
  final String name;

  /// People (or identical workplaces) doing this station's whole job in
  /// parallel, each on their own unit. Two operators halve the time a unit
  /// waits at this station; they do not halve the work in it.
  final int operators;
  final List<WorkElement> elements;

  Station copyWith({String? name, int? operators, List<WorkElement>? elements}) => Station(
    id: id,
    name: name ?? this.name,
    operators: operators ?? this.operators,
    elements: elements ?? this.elements,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'operators': operators,
    'elements': [for (final e in elements) e.toJson()],
  };

  static Station fromJson(Object? j) {
    final m = _map(j, 'station');
    final ops = _int(m, 'operators');
    if (ops < 1) throw FormatException('A station with $ops operators cannot be read.');
    return Station(
      id: _str(m, 'id'),
      name: _str(m, 'name'),
      operators: ops,
      elements: [for (final e in _list(m, 'elements')) WorkElement.fromJson(e)],
    );
  }
}

/// The demand side of the study: the time the line has, and what it must make
/// in that same time.
///
/// All three figures are for ONE period that the user names (a shift, a day),
/// so takt can never be worked from a day's demand and a shift's minutes.
class Demand {
  const Demand({this.periodLabel = '', this.periodMs, this.breaksMs = 0, this.units});

  /// What the period is, in the user's words: "one shift", "Monday".
  final String periodLabel;

  /// The whole length of the period, in milliseconds. Null until entered.
  final int? periodMs;

  /// Planned stops inside that period (breaks, meetings, cleaning), in ms.
  final int breaksMs;

  /// Units the customer needs out of the line in that period. Null until entered.
  final int? units;

  Map<String, Object?> toJson() => {
    'periodLabel': periodLabel,
    'periodMs': periodMs,
    'breaksMs': breaksMs,
    'units': units,
  };

  static Demand fromJson(Object? j) {
    final m = _map(j, 'demand');
    final d = Demand(
      periodLabel: _str(m, 'periodLabel'),
      periodMs: m['periodMs'] as int?,
      breaksMs: _int(m, 'breaksMs'),
      units: m['units'] as int?,
    );
    // The same limits the Demand screen enforces: a negative figure would give a negative takt.
    if ((d.periodMs ?? 1) < 1 || d.breaksMs < 0 || (d.units ?? 1) < 1) {
      throw const FormatException('The demand figures are out of range.');
    }
    return d;
  }
}

class Study {
  const Study({
    required this.id,
    required this.name,
    required this.createdAt,
    required this.updatedAt,
    this.demand = const Demand(),
    this.stations = const [],
  });

  final String id;
  final String name;
  final DateTime createdAt;
  final DateTime updatedAt;
  final Demand demand;
  final List<Station> stations;

  Study copyWith({String? name, DateTime? updatedAt, Demand? demand, List<Station>? stations}) => Study(
    id: id,
    name: name ?? this.name,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    demand: demand ?? this.demand,
    stations: stations ?? this.stations,
  );

  Station? station(String id) {
    for (final s in stations) {
      if (s.id == id) return s;
    }
    return null;
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'demand': demand.toJson(),
    'stations': [for (final s in stations) s.toJson()],
  };

  static Study fromJson(Object? j) {
    final m = _map(j, 'study');
    return Study(
      id: _str(m, 'id'),
      name: _str(m, 'name'),
      createdAt: DateTime.parse(_str(m, 'createdAt')),
      updatedAt: DateTime.parse(_str(m, 'updatedAt')),
      demand: Demand.fromJson(m['demand']),
      stations: [for (final s in _list(m, 'stations')) Station.fromJson(s)],
    );
  }
}

/// Everything the app keeps.
class AppData {
  const AppData({this.studies = const [], this.flagPercent = defaultFlagPercent});

  /// The default for [flagPercent]. This tool's own choice of when to ask
  /// "look at this one again", not a work-study standard.
  static const int defaultFlagPercent = 30;

  static const AppData empty = AppData();

  /// Format tag, so a later version can migrate instead of guessing.
  static const String format = 'timestudy-v1';

  final List<Study> studies;

  /// A reading further than this many percent from its element's median is
  /// flagged for a second look. The flag never changes any figure.
  final int flagPercent;

  AppData copyWith({List<Study>? studies, int? flagPercent}) =>
      AppData(studies: studies ?? this.studies, flagPercent: flagPercent ?? this.flagPercent);

  Study? study(String id) {
    for (final s in studies) {
      if (s.id == id) return s;
    }
    return null;
  }

  Map<String, Object?> toJson() => {
    'format': format,
    'flagPercent': flagPercent,
    'studies': [for (final s in studies) s.toJson()],
  };

  /// Reads a saved document. Throws [FormatException] on anything it does not
  /// fully understand: a damaged file must never open as an empty one.
  static AppData fromJson(Object? j) {
    final m = _map(j, 'saved data');
    if (m['format'] != format) throw FormatException('Unknown data format "${m['format']}".');
    final flag = _int(m, 'flagPercent');
    if (flag < 1 || flag > 100) throw FormatException('Flag setting $flag% is out of range.');
    return AppData(flagPercent: flag, studies: [for (final s in _list(m, 'studies')) Study.fromJson(s)]);
  }
}

Map<String, Object?> _map(Object? j, String what) {
  if (j is Map<String, Object?>) return j;
  throw FormatException('Expected a $what, found ${j.runtimeType}.');
}

String _str(Map<String, Object?> m, String k) {
  final v = m[k];
  if (v is String) return v;
  throw FormatException('"$k" is missing or not text.');
}

int _int(Map<String, Object?> m, String k) {
  final v = m[k];
  if (v is int) return v;
  throw FormatException('"$k" is missing or not a whole number.');
}

// byName throws ArgumentError, which the loader does not catch: the app crashed at start.
ReadingSource _source(String s) => ReadingSource.values.firstWhere(
  (v) => v.name == s,
  orElse: () => throw FormatException('Unknown reading source "$s".'),
);

List<Object?> _list(Map<String, Object?> m, String k) {
  final v = m[k];
  if (v is List<Object?>) return v;
  throw FormatException('"$k" is missing or not a list.');
}

/// A name with case, spaces and punctuation removed, so "Station 1",
/// "station1" and "Station-1" are seen as the same name.
String nameKey(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9\u0080-\uffff]'), '');

bool _bool(Map<String, Object?> m, String k) {
  final v = m[k];
  if (v is bool) return v;
  throw FormatException('"$k" is missing or not true/false.');
}
