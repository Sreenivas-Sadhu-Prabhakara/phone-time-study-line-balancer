/// The stopwatch logic of continuous timing at one station, with no clock of
/// its own: the caller passes "now" in milliseconds from a monotonic watch.
///
/// The watch runs without a reset. Each tap ends the element being done and
/// starts the next one, in the station's order; after the last element the
/// next cycle begins. Pure Dart.
library;

import 'numbers.dart';

class Lap {
  const Lap({required this.elementIndex, required this.cycle, required this.startMs, required this.endMs});

  final int elementIndex;
  final int cycle;
  final int startMs;
  final int endMs;

  int get ms => endMs - startMs;
}

class LapSession {
  LapSession(this.elementCount) {
    if (elementCount < 1) throw ArgumentError('A station needs at least one element to time.');
  }

  final int elementCount;

  bool _running = false;
  int _lapStart = 0;
  int _current = 0;
  int _cycle = 1;
  final List<Lap> _laps = [];

  bool get running => _running;

  /// The element being done now, as an index into the station's list.
  int get current => _current;
  int get cycle => _cycle;
  List<Lap> get laps => List.unmodifiable(_laps);

  void start(int nowMs) {
    _running = true;
    _lapStart = nowMs;
  }

  /// Time on the element being done now.
  int elapsed(int nowMs) => _running ? nowMs - _lapStart : 0;

  /// Ends the element being done now. Returns the lap to record, or an error
  /// text when the lap cannot be a reading (a double tap, or over an hour).
  ({Lap? lap, String? error}) lap(int nowMs) {
    if (!_running) return (lap: null, error: 'Start the watch first.');
    final ms = nowMs - _lapStart;
    if (ms <= 0) return (lap: null, error: 'Tapped twice: nothing was recorded.');
    if (ms > maxReadingMs) {
      return (lap: null, error: 'Over an hour on one element. Nothing recorded; undo or stop and start again.');
    }
    final l = Lap(elementIndex: _current, cycle: _cycle, startMs: _lapStart, endMs: nowMs);
    _laps.add(l);
    _lapStart = nowMs;
    _advance();
    return (lap: l, error: null);
  }

  /// Moves on without a reading, for an element that did not happen in this
  /// cycle (one done once every so many units). The time keeps running into
  /// the next element, which is where it belongs.
  void skip() {
    if (_running) _advance();
  }

  /// Takes back the last lap: its time goes back onto the element it was
  /// recorded for, which becomes the element being done again. Returns the
  /// lap taken back, so the caller can remove its reading.
  Lap? undo() {
    if (_laps.isEmpty) return null;
    final l = _laps.removeLast();
    _lapStart = l.startMs;
    _current = l.elementIndex;
    _cycle = l.cycle;
    return l;
  }

  /// Stops the watch. The element in progress is not a reading: it was never
  /// finished.
  void stop() => _running = false;

  void _advance() {
    _current++;
    if (_current == elementCount) {
      _current = 0;
      _cycle++;
    }
  }
}
