import 'dart:async';

import 'package:flutter/material.dart';

import '../domain/edits.dart';
import '../domain/lap_session.dart';
import '../domain/numbers.dart';
import '../domain/study.dart';
import 'common.dart';

/// Continuous timing at one station: one big button ends the element being
/// done and starts the next. Each lap is saved the moment it is tapped.
class StopwatchScreen extends StatefulWidget {
  const StopwatchScreen({required this.studyId, required this.stationId, super.key});
  final String studyId;
  final String stationId;

  @override
  State<StopwatchScreen> createState() => _StopwatchScreenState();
}

class _StopwatchScreenState extends State<StopwatchScreen> {
  // The element list is fixed for the whole session: it cannot change behind it.
  late final List<WorkElement> _elements =
      StoreScope.read(context).data.study(widget.studyId)?.station(widget.stationId)?.elements ?? const [];
  late final LapSession _session = LapSession(_elements.length);
  final Stopwatch _watch = Stopwatch(); // monotonic: unaffected by the phone's clock being changed
  final List<String> _readingIds = []; // one per lap, for Undo
  Timer? _tick;
  String? _message;

  int get _now => _watch.elapsedMilliseconds;

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _start() {
    _watch.start();
    _session.start(_now);
    _tick = Timer.periodic(const Duration(milliseconds: 100), (_) => setState(() {}));
    setState(() => _message = null);
  }

  void _stop() {
    _session.stop();
    _watch.stop();
    _tick?.cancel();
    setState(() => _message = 'Stopped. The element in progress was not recorded.');
  }

  Future<void> _lap() async {
    final r = _session.lap(_now);
    if (r.lap == null) {
      setState(() => _message = r.error);
      return;
    }
    final lap = r.lap!;
    setState(() {}); // show the next element at once, before the save returns
    final store = StoreScope.read(context);
    final reading = Reading(id: store.newId('r'), ms: lap.ms, at: DateTime.now(), source: ReadingSource.stopwatch);
    final el = _elements[lap.elementIndex];
    final msg = await store.apply(
      (d) => addReading(d, widget.studyId, widget.stationId, el.id, reading, DateTime.now()),
    );
    if (msg != null) {
      _session.undo(); // not saved, so not kept here either
      setState(() => _message = 'Not recorded: $msg');
      return;
    }
    _readingIds.add(reading.id);
    setState(() => _message = 'Recorded ${el.name}: ${fmtSec(lap.ms)}');
  }

  Future<void> _undo() async {
    final lap = _session.undo();
    if (lap == null) return;
    final id = _readingIds.removeLast();
    final el = _elements[lap.elementIndex];
    final msg = await StoreScope.read(
      context,
    ).apply((d) => removeReading(d, widget.studyId, widget.stationId, el.id, id, DateTime.now()));
    setState(
      () => _message = msg == null
          ? 'Taken back: ${el.name} ${fmtSec(lap.ms)}. Its time is running again.'
          : 'Could not take it back: $msg',
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final station = StoreScope.of(context).data.study(widget.studyId)?.station(widget.stationId);
    if (station == null || _elements.isEmpty) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This station has nothing to time.')),
      );
    }
    final running = _session.running;
    final current = _elements[_session.current];
    return PopScope(
      canPop: !running,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _message = 'Stop the watch before leaving.');
      },
      child: Scaffold(
        appBar: AppBar(title: Text('Timing ${station.name}')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(running ? 'Cycle ${_session.cycle} · now doing' : 'Starts with', style: t.bodyLarge),
              Text(current.name, style: t.headlineMedium),
              if (current.everyUnits > 1)
                Text('Done once every ${current.everyUnits} units: tap Skip in cycles where it is not done.'),
              const SizedBox(height: 8),
              Semantics(
                liveRegion: false,
                label: 'Time on this element',
                child: Text(
                  fmtSec(_session.elapsed(_now)),
                  style: t.displayMedium?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                ),
              ),
              const SizedBox(height: 16),
              if (!running)
                FilledButton.icon(
                  icon: const Icon(Icons.play_arrow),
                  label: Text('Start as "${current.name}" begins'),
                  onPressed: _start,
                )
              else
                SizedBox(
                  height: 120,
                  child: FilledButton(
                    onPressed: _lap,
                    child: Text('Done: ${current.name}', textAlign: TextAlign.center),
                  ),
                ),
              const SizedBox(height: 12),
              if (running) ...[
                OutlinedButton(
                  onPressed: () => setState(() {
                    _session.skip();
                    _message = 'Skipped ${current.name}: not done this cycle.';
                  }),
                  child: Text('Skip: "${current.name}" not done this cycle'),
                ),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: _session.laps.isEmpty ? null : _undo, child: const Text('Undo last tap')),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: _stop, child: const Text('Stop')),
              ],
              if (_message != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_message!)),
              const SizedBox(height: 12),
              const Text(
                'Keep the screen on while timing. If the app is closed mid-cycle, the laps already tapped are '
                'saved; the element in progress is not.',
              ),
              const SizedBox(height: 16),
              if (_session.laps.isNotEmpty) Text('This run', style: t.titleMedium),
              for (final l in _session.laps.reversed.take(12))
                Text('Cycle ${l.cycle} · ${_elements[l.elementIndex].name}: ${fmtSec(l.ms)}'),
            ],
          ),
        ),
      ),
    );
  }
}
