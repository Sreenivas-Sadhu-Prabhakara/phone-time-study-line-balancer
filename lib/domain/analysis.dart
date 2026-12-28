/// The arithmetic of a time study and a line balance.
///
/// Rules used (see the README for sources):
/// - Element time per unit = average of the readings that count / units per
///   occurrence, rounded half up to the millisecond.
/// - Station time = sum of its elements' times per unit (observed time: no
///   performance rating and no allowances are applied).
/// - Takt time = (period − planned stops) / units demanded in that period.
/// - Bottleneck = the station with the longest time per operator.
/// - Balance efficiency = total work / (operators × bottleneck time per
///   operator); balance delay = 100% − efficiency.
/// - Minimum operators = total work / takt, rounded up.
/// - Readings needed for ±5% at 95% confidence (the "40" formula):
///   N' = (40·√(n·Σx² − (Σx)²) / Σx)².
///
/// Every verdict is decided on exact integers; rounding happens only for
/// display. Pure Dart.
library;

import 'numbers.dart';
import 'study.dart';

/// Below this many readings the spread of an element is not judged at all.
/// This tool's own floor, not a work-study rule: two or three readings can
/// agree by chance and make the formula say "enough".
const int minReadingsToJudge = 5;

class ElementStats {
  ElementStats._(this.element, this.counted, this.flaggedIds, this.medianMs, this.cyclesNeeded);

  factory ElementStats.of(WorkElement e, int flagPercent) {
    final counted = [
      for (final r in e.readings)
        if (!r.excluded) r.ms,
    ];
    if (counted.isEmpty) return ElementStats._(e, counted, const {}, null, null);
    final sorted = [...counted]..sort();
    final n = sorted.length;
    final median = n.isOdd ? sorted[n ~/ 2] : divRound(sorted[n ~/ 2 - 1] + sorted[n ~/ 2], 2);
    final flagged = <String>{
      for (final r in e.readings)
        if (!r.excluded && (r.ms - median).abs() * 100 > flagPercent * median) r.id,
    };
    int? needed;
    if (n >= 2) {
      var sum = BigInt.zero, sumSq = BigInt.zero;
      for (final x in counted) {
        sum += BigInt.from(x);
        sumSq += BigInt.from(x) * BigInt.from(x);
      }
      final num = BigInt.from(1600) * (BigInt.from(n) * sumSq - sum * sum);
      final den = sum * sum;
      needed = ((num + den - BigInt.one) ~/ den).toInt(); // rounded up
    }
    return ElementStats._(e, counted, flagged, median, needed);
  }

  final WorkElement element;

  /// The readings that count, in milliseconds, in the order taken.
  final List<int> counted;

  /// Readings far from the median, for a second look. Never removed by the tool.
  final Set<String> flaggedIds;
  final int? medianMs;

  /// Readings needed for ±5% at 95% confidence, from the formula. Null below
  /// two readings.
  final int? cyclesNeeded;

  int get n => counted.length;
  int get excludedCount => element.readings.length - n;
  bool get hasTime => n > 0;
  int get sumMs => counted.fold(0, (a, b) => a + b);

  /// Average of the readings that count, rounded half up to the ms.
  int? get meanMs => hasTime ? divRound(sumMs, n) : null;
  int? get minMs => hasTime ? counted.reduce((a, b) => a < b ? a : b) : null;
  int? get maxMs => hasTime ? counted.reduce((a, b) => a > b ? a : b) : null;

  /// Time this element adds to each unit: the average / units per occurrence.
  int? get perUnitMs => hasTime ? divRound(sumMs, n * element.everyUnits) : null;

  /// True only when there are enough readings for the spread they show.
  bool get enoughReadings => n >= minReadingsToJudge && cyclesNeeded != null && n >= cyclesNeeded!;

  /// How many more readings to take, or 0.
  int get moreReadingsWanted {
    if (enoughReadings) return 0;
    final target = cyclesNeeded == null || cyclesNeeded! < minReadingsToJudge ? minReadingsToJudge : cyclesNeeded!;
    return target - n;
  }
}

class StationStats {
  StationStats._(this.station, this.elements);

  factory StationStats.of(Station s, int flagPercent) =>
      StationStats._(s, [for (final e in s.elements) ElementStats.of(e, flagPercent)]);

  final Station station;
  final List<ElementStats> elements;

  int get operators => station.operators;

  /// Elements with no reading that counts. While any exist the station has no
  /// time at all: a missing element is never taken as zero seconds.
  List<ElementStats> get missing => [
    for (final e in elements)
      if (!e.hasTime) e,
  ];

  bool get complete => elements.isNotEmpty && missing.isEmpty;

  /// The work in one unit at this station, in ms. Null while incomplete.
  int? get workMs => complete ? elements.fold<int>(0, (a, e) => a + e.perUnitMs!) : null;

  /// The time a unit spends here per operator, rounded half up, for display.
  /// Verdicts use [workMs] and [operators] exactly.
  int? get perOperatorMs => complete ? divRound(workMs!, operators) : null;

  int get flaggedCount => elements.fold(0, (a, e) => a + e.flaggedIds.length);
  List<ElementStats> get shortOfReadings => [
    for (final e in elements)
      if (e.hasTime && !e.enoughReadings) e,
  ];
}

/// Takt, worked from the three demand figures, or the reasons it cannot be.
class Takt {
  Takt._(this.netMs, this.units, this.problems);

  factory Takt.of(Demand d) {
    final problems = <String>[];
    if (d.periodMs == null) problems.add('Enter the length of the period.');
    if (d.units == null) problems.add('Enter how many units are needed in the period.');
    if (d.units == 0) problems.add('Demand of 0 units has no takt time.');
    if (d.periodMs != null && d.breaksMs >= d.periodMs!) {
      problems.add('Planned stops (${fmtMin(d.breaksMs)}) leave no working time in a ${fmtMin(d.periodMs!)} period.');
    }
    final ok = problems.isEmpty;
    return Takt._(ok ? d.periodMs! - d.breaksMs : 0, ok ? d.units! : 0, problems);
  }

  /// Working time available in the period, in ms.
  final int netMs;

  /// Units demanded in the same period.
  final int units;
  final List<String> problems;

  bool get ok => problems.isEmpty;

  /// Takt in ms, rounded half up, for display only.
  int get displayMs => divRound(netMs, units);

  /// True when [workMs] shared by [operators] fits inside takt, exactly.
  bool fits(int workMs, int operators) =>
      BigInt.from(workMs) * BigInt.from(units) <= BigInt.from(netMs) * BigInt.from(operators);
}

class LineResult {
  LineResult._(this.stations, this.takt, this.blockers, this.bottlenecks);

  factory LineResult.of(Study study, int flagPercent) {
    final stats = [for (final s in study.stations) StationStats.of(s, flagPercent)];
    final blockers = <String>[];
    if (stats.isEmpty) blockers.add('Add the stations of the line.');
    for (final s in stats) {
      if (s.elements.isEmpty) {
        blockers.add('${s.station.name} has no work elements yet.');
      } else {
        for (final e in s.missing) {
          blockers.add(
            e.element.readings.isEmpty
                ? '${s.station.name}: "${e.element.name}" has no readings.'
                : '${s.station.name}: every reading of "${e.element.name}" is excluded.',
          );
        }
      }
    }
    var bottlenecks = <StationStats>[];
    if (blockers.isEmpty) {
      for (final s in stats) {
        if (bottlenecks.isEmpty) {
          bottlenecks = [s];
          continue;
        }
        final b = bottlenecks.first;
        // Compare work/operators exactly: s.work·b.ops against b.work·s.ops.
        final c = (s.workMs! * b.operators).compareTo(b.workMs! * s.operators);
        if (c > 0) {
          bottlenecks = [s];
        } else if (c == 0) {
          bottlenecks.add(s);
        }
      }
    }
    return LineResult._(stats, Takt.of(study.demand), blockers, bottlenecks);
  }

  final List<StationStats> stations;
  final Takt takt;

  /// Why the line cannot be balanced yet. While this is not empty there is
  /// no bottleneck and no efficiency: a partial answer would look complete.
  final List<String> blockers;

  /// The station(s) with the longest time per operator. More than one only on
  /// an exact tie, and then every one is named.
  final List<StationStats> bottlenecks;

  bool get balanced => blockers.isEmpty;

  int get totalWorkMs => stations.fold(0, (a, s) => a + (s.workMs ?? 0));
  int get totalOperators => stations.fold(0, (a, s) => a + s.operators);

  StationStats? get _b => bottlenecks.isEmpty ? null : bottlenecks.first;

  /// Balance efficiency in tenths of a percent, rounded DOWN so a line short
  /// of perfect balance never reads 100.0%.
  int? get efficiencyPermille {
    final b = _b;
    if (b == null) return null;
    final num = BigInt.from(totalWorkMs) * BigInt.from(b.operators) * BigInt.from(1000);
    final den = BigInt.from(totalOperators) * BigInt.from(b.workMs!);
    return (num ~/ den).toInt();
  }

  /// 100% − efficiency, so the two always add up to 100.0% as shown.
  int? get delayPermille => efficiencyPermille == null ? null : 1000 - efficiencyPermille!;

  /// Stations slower than takt. Empty does not mean "fine" unless [takt] is ok
  /// and the line is [balanced]; check [meetsTakt].
  List<StationStats> get overTakt => !(takt.ok && balanced)
      ? const []
      : [
          for (final s in stations)
            if (!takt.fits(s.workMs!, s.operators)) s,
        ];

  /// Null when there is not enough to decide.
  bool? get meetsTakt => takt.ok && balanced ? overTakt.isEmpty : null;

  /// Units the line can make in the period, paced by the bottleneck, rounded
  /// down (a part-unit is not a unit).
  int? get capacityUnits {
    final b = _b;
    if (b == null || !takt.ok) return null;
    return (BigInt.from(takt.netMs) * BigInt.from(b.operators) ~/ BigInt.from(b.workMs!)).toInt();
  }

  /// Fewest operators that could carry the total work inside takt, if the
  /// work could be split perfectly: total work / takt, rounded up.
  int? get minOperators {
    if (!balanced || !takt.ok) return null;
    final num = BigInt.from(totalWorkMs) * BigInt.from(takt.units);
    final den = BigInt.from(takt.netMs);
    return ((num + den - BigInt.one) ~/ den).toInt();
  }

  /// How far the bottleneck is from takt, in words, e.g. "1.25 s inside takt"
  /// or "over takt by 0.80 s". Never rounds an overrun to "0.00 s".
  String? get marginText {
    final b = _b;
    if (b == null || !takt.ok) return null;
    // margin = netMs/units − work/ops = (netMs·ops − work·units) / (units·ops)
    final num = BigInt.from(takt.netMs) * BigInt.from(b.operators) - BigInt.from(b.workMs!) * BigInt.from(takt.units);
    final den = BigInt.from(takt.units) * BigInt.from(b.operators);
    if (num == BigInt.zero) return 'exactly at takt: no time to spare';
    final absMs = ((num.abs() * BigInt.two + den) ~/ (den * BigInt.two)).toInt();
    final text = absMs < 5 ? 'less than 0.01 s' : fmtSec(absMs);
    return num.isNegative ? 'over takt by $text' : '$text inside takt';
  }
}
