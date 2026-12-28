import 'package:flutter_test/flutter_test.dart';
import 'package:timestudy/domain/lap_session.dart';

void main() {
  test('continuous timing: each tap ends one element and starts the next', () {
    final s = LapSession(3)..start(1000);
    expect(s.lap(13400).lap!.ms, 12400);
    expect(s.lap(31400).lap!.ms, 18000);
    final third = s.lap(61600).lap!;
    expect(third.ms, 30200);
    expect(third.elementIndex, 2);
    expect(s.current, 0);
    expect(s.cycle, 2);
  });

  test('undo puts the time back on the element it was taken from', () {
    final s = LapSession(2)..start(0);
    s.lap(10000); // element 0 done
    s.lap(12000); // tapped too early for element 1
    final back = s.undo()!;
    expect(back.elementIndex, 1);
    expect(s.current, 1);
    // The element 1 reading now runs from 10,000, not 12,000.
    expect(s.lap(30000).lap!.ms, 20000);
  });

  test('undo across a cycle boundary returns to the earlier cycle', () {
    final s = LapSession(2)..start(0);
    s.lap(5000);
    s.lap(9000);
    expect(s.cycle, 2);
    s.undo();
    expect(s.cycle, 1);
    expect(s.current, 1);
  });

  test('skip records nothing and lets the time run on into the next element', () {
    final s = LapSession(3)..start(0);
    s.lap(10000);
    s.skip(); // element 1 did not happen this cycle
    final l = s.lap(25000).lap!;
    expect(l.elementIndex, 2);
    expect(l.ms, 15000);
    expect(s.laps, hasLength(2));
  });

  test('a double tap and an hour-long lap are refused, not recorded', () {
    final s = LapSession(1)..start(0);
    s.lap(5000);
    expect(s.lap(5000).error, contains('twice'));
    expect(s.lap(5000 + 3600001).error, contains('Over an hour'));
    expect(s.laps, hasLength(1));
  });

  test('nothing is recorded before start or for an unfinished element at stop', () {
    final s = LapSession(2);
    expect(s.lap(100).error, isNotNull);
    s.start(0);
    s.lap(1000);
    s.stop();
    expect(s.running, isFalse);
    expect(s.lap(5000).error, isNotNull);
    expect(s.laps, hasLength(1));
  });

  test('a station with no elements cannot be timed', () {
    expect(() => LapSession(0), throwsArgumentError);
  });
}
