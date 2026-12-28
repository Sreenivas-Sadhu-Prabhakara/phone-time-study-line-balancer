import 'package:flutter_test/flutter_test.dart';
import 'package:timestudy/domain/analysis.dart';
import 'package:timestudy/domain/numbers.dart';

import 'fixtures.dart';

/// The docs page's worked example, checked against the hand calculation
/// written out there.
void main() {
  test('one leak tester: the test station is the bottleneck and over takt', () {
    final r = LineResult.of(workedExample(), 30);
    expect(r.balanced, isTrue);

    // Takt: (480 − 30) min = 27,000 s / 600 = 45.00 s.
    expect(r.takt.netMs, 27000000);
    expect(fmtSec(r.takt.displayMs), '45.00 s');

    // Station times: 12.50 + 18.00; 30.00 + 42.00/20; 52.00; 81.00/4.
    expect([for (final s in r.stations) s.workMs], [30500, 32100, 52000, 20250]);
    expect(r.totalWorkMs, 134850);

    expect(r.bottlenecks.map((s) => s.station.name), ['Leak test']);
    // 134.85 / (4 × 52.00) = 64.83% → 64.8% (rounded down); delay 35.2%.
    expect(fmtPermille(r.efficiencyPermille!), '64.8%');
    expect(fmtPermille(r.delayPermille!), '35.2%');
    expect(r.meetsTakt, isFalse);
    expect(r.overTakt.map((s) => s.station.name), ['Leak test']);
    expect(r.marginText, 'over takt by 7.00 s');
    // 27,000 / 52 = 519.2 → 519 units.
    expect(r.capacityUnits, 519);
    // 134.85 / 45 = 2.997 → 3.
    expect(r.minOperators, 3);
  });

  test('two leak testers: the screw station takes over, and the line fits takt', () {
    final r = LineResult.of(workedExample(testOperators: 2), 30);
    expect(r.stations[2].perOperatorMs, 26000);
    expect(r.bottlenecks.map((s) => s.station.name), ['Screw cover']);
    // 134.85 / (5 × 32.10) = 84.02% → 84.0%.
    expect(fmtPermille(r.efficiencyPermille!), '84.0%');
    expect(r.meetsTakt, isTrue);
    expect(r.marginText, '12.90 s inside takt');
    // 27,000 / 32.1 = 841.1 → 841.
    expect(r.capacityUnits, 841);
  });

  test('before the wild reading is excluded the pack time is 29.00 s, and it is flagged', () {
    final r = LineResult.of(workedExample(excludeWild: false), 30);
    final pack = r.stations[3];
    expect(pack.workMs, 29000);
    expect(pack.elements.single.flaggedIds, {'Bag and label-4'});
    expect(pack.elements.single.medianMs, 20500);
  });

  test('readings needed: the occasional element and the pack element ask for more', () {
    final r = LineResult.of(workedExample(), 30);
    final box = r.stations[1].elements[1];
    // 1600 × (2 × 3536 − 84²) / 84² = 1600 × 16 / 7056 = 3.63 → 4.
    expect(box.cyclesNeeded, 4);
    expect(box.enoughReadings, isFalse);
    expect(box.moreReadingsWanted, 3); // to this tool's floor of 5
    final pack = r.stations[3].elements.single;
    // 1600 × (4 × 1641.5 − 81²) / 81² = 8000 / 6561 = 1.22 → 2; n = 4 < 5.
    expect(pack.cyclesNeeded, 2);
    expect(pack.moreReadingsWanted, 1);
    final housing = r.stations[0].elements[0];
    expect(housing.cyclesNeeded, 1);
    expect(housing.enoughReadings, isTrue);
  });
}
