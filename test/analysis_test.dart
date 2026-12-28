import 'package:flutter_test/flutter_test.dart';
import 'package:timestudy/domain/analysis.dart';
import 'package:timestudy/domain/study.dart';

import 'fixtures.dart';

Study line(List<Station> stations, {Demand demand = const Demand()}) => Study(
  id: 's',
  name: 'Line',
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
  demand: demand,
  stations: stations,
);

void main() {
  group('misleading way 1: a wild reading skews the average', () {
    test('it is flagged, but the tool never drops it by itself', () {
      final e = ElementStats.of(el('A', ['10.0', '10.2', '9.8', '25.0']), 30);
      expect(e.flaggedIds, {'A-3'});
      expect(e.meanMs, 13750); // all four still count until a person excludes one
    });

    test('an excluded reading stays on record and leaves the average', () {
      final e = ElementStats.of(el('A', ['10.0', '10.2', '9.8', '25.0'], exclude: {3}), 30);
      expect(e.element.readings, hasLength(4));
      expect(e.excludedCount, 1);
      expect(e.meanMs, 10000);
      expect(e.flaggedIds, isEmpty);
    });

    test('the flag is inclusive at the edge: exactly 30% away is not flagged, just over is', () {
      expect(ElementStats.of(el('A', ['10.0', '10.0', '13.0']), 30).flaggedIds, isEmpty);
      expect(ElementStats.of(el('A', ['10.0', '10.0', '13.001']), 30).flaggedIds, {'A-2'});
    });

    test('two agreeing readings are never "enough", whatever the formula says', () {
      final e = ElementStats.of(el('A', ['10.0', '10.0']), 30);
      expect(e.cyclesNeeded, 0);
      expect(e.enoughReadings, isFalse);
      expect(e.moreReadingsWanted, 3);
    });

    test('a single reading has no spread to judge', () {
      final e = ElementStats.of(el('A', ['10.0']), 30);
      expect(e.cyclesNeeded, isNull);
      expect(e.enoughReadings, isFalse);
    });

    test('a scattered element asks for many more readings', () {
      // n=5, Σx=50, Σx²=6+8²+10²+12²+14² … 36+64+100+144+196 = 540
      // 1600·(5·540 − 2500)/2500 = 1600·200/2500 = 128.
      final e = ElementStats.of(el('A', ['6', '8', '10', '12', '14']), 100);
      expect(e.cyclesNeeded, 128);
      expect(e.moreReadingsWanted, 123);
    });
  });

  group('misleading way 2: a missing element read as zero', () {
    test('an element with no readings blocks the whole result', () {
      final r = LineResult.of(
        line([
          st('S1', [
            el('A', ['10']),
          ]),
          st('S2', [
            el('B', ['20']),
            el('C', []),
          ]),
        ]),
        30,
      );
      expect(r.balanced, isFalse);
      expect(r.blockers, ['S2: "C" has no readings.']);
      expect(r.stations[1].workMs, isNull);
      expect(r.bottlenecks, isEmpty);
      expect(r.efficiencyPermille, isNull);
      expect(r.meetsTakt, isNull);
    });

    test('an element whose every reading is excluded blocks too, and says so', () {
      final r = LineResult.of(
        line([
          st('S1', [
            el('A', ['10'], exclude: {0}),
          ]),
        ]),
        30,
      );
      expect(r.blockers, ['S1: every reading of "A" is excluded.']);
    });

    test('a station with no elements, and a line with no stations, block', () {
      expect(LineResult.of(line([st('S1', [])]), 30).blockers, ['S1 has no work elements yet.']);
      expect(LineResult.of(line([]), 30).blockers, ['Add the stations of the line.']);
    });
  });

  group('misleading way 3: takt from mismatched or gross figures', () {
    test('takt subtracts planned stops and needs all of its figures', () {
      expect(Takt.of(const Demand()).problems, hasLength(2));
      expect(
        Takt.of(const Demand(periodMs: 60000, units: 0)).problems,
        contains('Demand of 0 units has no takt time.'),
      );
      final noTime = Takt.of(const Demand(periodMs: 600000, breaksMs: 600000, units: 10));
      expect(noTime.ok, isFalse);
      expect(noTime.problems.single, contains('leave no working time'));
      final t = Takt.of(const Demand(periodMs: 480 * 60000, breaksMs: 60 * 60000, units: 500));
      expect(t.netMs, 420 * 60000);
      expect(t.displayMs, 50400);
    });

    test('a balanced line with no demand has a bottleneck but no takt verdict', () {
      final r = LineResult.of(
        line([
          st('S1', [
            el('A', ['10']),
          ]),
        ]),
        30,
      );
      expect(r.bottlenecks, hasLength(1));
      expect(r.meetsTakt, isNull);
      expect(r.overTakt, isEmpty);
      expect(r.capacityUnits, isNull);
    });
  });

  group('misleading way 4: a "meets takt" that rounding made up', () {
    // Period 1000 s, 22 units: takt = 45.454545… s, shown as 45.46 s; a
    // 45.455 s station also shows 45.46 s, and is 0.00045 s over.
    const demand = Demand(periodMs: 1000000, units: 22);

    test('a station a fraction of a ms over takt is over, though both show 45.46 s', () {
      final r = LineResult.of(
        line([
          st('S1', [
            el('A', ['45.455']),
          ]),
        ], demand: demand),
        30,
      );
      expect(r.takt.displayMs, 45455);
      expect(r.meetsTakt, isFalse);
      expect(r.marginText, 'over takt by less than 0.01 s');
    });

    test('a station exactly at takt fits, and is told it has nothing to spare', () {
      final r = LineResult.of(
        line([
          st('S1', [
            el('A', ['45']),
          ]),
        ], demand: const Demand(periodMs: 450000, units: 10)),
        30,
      );
      expect(r.meetsTakt, isTrue);
      expect(r.marginText, 'exactly at takt: no time to spare');
    });

    test('efficiency is rounded down, so a line just short of balance never shows 100.0%', () {
      final r = LineResult.of(
        line([
          st('S1', [
            el('A', ['10.000']),
          ]),
          st('S2', [
            el('B', ['10.001']),
          ]),
        ]),
        30,
      );
      // 20.001 / (2 × 10.001) = 99.995% → 99.9%, not 100.0%.
      expect(r.efficiencyPermille, 999);
    });

    test('every station over takt is named, not only the bottleneck', () {
      final r = LineResult.of(
        line([
          st('S1', [
            el('A', ['50']),
          ]),
          st('S2', [
            el('B', ['60']),
          ]),
          st('S3', [
            el('C', ['30']),
          ]),
        ], demand: const Demand(periodMs: 450000, units: 10)),
        30,
      );
      expect(r.overTakt.map((s) => s.station.name), ['S1', 'S2']);
    });
  });

  group('misleading way 5: a false bottleneck', () {
    test('two operators in parallel halve the time per unit at that station', () {
      final r = LineResult.of(
        line([
          st('Weld', [
            el('W', ['60']),
          ], operators: 2),
          st('Grind', [
            el('G', ['40']),
          ]),
        ]),
        30,
      );
      expect(r.bottlenecks.single.station.name, 'Grind');
      expect(r.stations[0].perOperatorMs, 30000);
      // 100 / (3 × 40) = 83.3%.
      expect(r.efficiencyPermille, 833);
    });

    test('an exact tie names every tied station', () {
      final r = LineResult.of(
        line([
          st('A', [
            el('a', ['20']),
          ]),
          st('B', [
            el('b', ['40']),
          ], operators: 2),
          st('C', [
            el('c', ['10']),
          ]),
        ]),
        30,
      );
      expect(r.bottlenecks.map((s) => s.station.name), ['A', 'B']);
    });

    test('an element done once every 20 units adds a twentieth of its time', () {
      final s = StationStats.of(
        st('S', [
          el('main', ['30']),
          el('refill', ['40.01'], every: 20),
        ]),
        30,
      );
      expect(s.elements[1].perUnitMs, 2001); // 40.010 / 20 = 2.0005 → 2.001 (half up)
      expect(s.workMs, 32001);
    });

    test('a per-operator time is rounded only for display; the bottleneck is decided exactly', () {
      // 10.001 / 3 = 3.33367 and 3.334 / 1: shown 3.334 both, but 3.334 is bigger.
      final r = LineResult.of(
        line([
          st('A', [
            el('a', ['10.001']),
          ], operators: 3),
          st('B', [
            el('b', ['3.334']),
          ]),
        ]),
        30,
      );
      expect(r.stations[0].perOperatorMs, 3334);
      expect(r.bottlenecks.single.station.name, 'B');
    });
  });

  test('look-alike names share one key', () {
    expect(nameKey('Station 1'), nameKey('station1'));
    expect(nameKey('Station-1'), nameKey('STATION 1.'));
    expect(nameKey('Station 1'), isNot(nameKey('Station 2')));
  });
}
