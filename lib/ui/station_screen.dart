import 'package:flutter/material.dart';

import '../domain/analysis.dart';
import '../domain/edits.dart';
import '../domain/numbers.dart';
import '../domain/study.dart';
import 'common.dart';
import 'stopwatch_screen.dart';
import 'study_screen.dart' show stationSummary;

/// One station: its work elements and every reading taken of them.
class StationScreen extends StatelessWidget {
  const StationScreen({required this.studyId, required this.stationId, super.key});
  final String studyId;
  final String stationId;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final study = store.data.study(studyId);
    final station = study?.station(stationId);
    if (study == null || station == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This station is no longer here.')),
      );
    }
    final stats = StationStats.of(station, store.data.flagPercent);
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(station.name),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Station menu',
            onSelected: (v) => switch (v) {
              'edit' => _edit(context, station),
              'up' => act(context, (d) => moveStation(d, studyId, stationId, -1, DateTime.now())),
              'down' => act(context, (d) => moveStation(d, studyId, stationId, 1, DateTime.now())),
              _ => _delete(context, station),
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('Name and operators')),
              PopupMenuItem(value: 'up', child: Text('Move earlier in the line')),
              PopupMenuItem(value: 'down', child: Text('Move later in the line')),
              PopupMenuItem(value: 'delete', child: Text('Delete station')),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(stationSummary(stats), style: t.titleMedium),
            const SizedBox(height: 12),
            FilledButton.icon(
              icon: const Icon(Icons.timer_outlined),
              label: const Text('Time with the stopwatch'),
              onPressed: station.elements.isEmpty
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => StopwatchScreen(studyId: studyId, stationId: stationId),
                      ),
                    ),
            ),
            if (station.elements.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('Add the work elements first: the steps of the job, in order, each with a clear end.'),
              ),
            const SizedBox(height: 16),
            for (final e in stats.elements) _ElementCard(studyId: studyId, stationId: stationId, stats: e),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('Add work element'),
              onPressed: () => _addElement(context),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _edit(BuildContext context, Station s) async {
    final r = await askNameAndCount(
      context,
      title: 'Station',
      label: 'Station name',
      initialName: s.name,
      countLabel: 'Operators doing this job in parallel',
      countHelp: 'Each works on their own unit.',
      initialCount: s.operators,
    );
    if (r != null && context.mounted) {
      await act(context, (d) => editStation(d, studyId, stationId, r.name, r.count, DateTime.now()));
    }
  }

  Future<void> _delete(BuildContext context, Station s) async {
    final n = s.elements.fold(0, (a, e) => a + e.readings.length);
    if (!await confirm(
          context,
          'Delete ${s.name}?',
          'Its ${s.elements.length} elements and $n readings will be gone.',
          'Delete',
        ) ||
        !context.mounted) {
      return;
    }
    Navigator.of(context).pop();
    await act(context, (d) => deleteStation(d, studyId, stationId, DateTime.now()));
  }

  Future<void> _addElement(BuildContext context) async {
    final r = await askNameAndCount(
      context,
      title: 'Add work element',
      label: 'What is done',
      hint: 'e.g. fit gasket, ends when the part is set down',
      countLabel: 'Done once every how many units',
      countHelp: '1 if it is done on every unit. 20 for something like "fetch a box of screws" done once per 20 units.',
    );
    if (r == null || !context.mounted) return;
    final store = StoreScope.read(context);
    await act(
      context,
      (d) => addElement(
        d,
        studyId,
        stationId,
        id: store.newId('el'),
        name: r.name,
        everyUnits: r.count,
        now: DateTime.now(),
      ),
    );
  }
}

class _ElementCard extends StatefulWidget {
  const _ElementCard({required this.studyId, required this.stationId, required this.stats});
  final String studyId;
  final String stationId;
  final ElementStats stats;

  @override
  State<_ElementCard> createState() => _ElementCardState();
}

class _ElementCardState extends State<_ElementCard> {
  final TextEditingController _c = TextEditingController();
  Parsed _p = const Parsed.blank();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  WorkElement get e => widget.stats.element;

  @override
  Widget build(BuildContext context) {
    final st = widget.stats;
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(e.name, style: t.titleMedium)),
                PopupMenuButton<String>(
                  tooltip: 'Element menu',
                  onSelected: (v) => v == 'edit' ? _edit(context) : _delete(context),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Name and frequency')),
                    PopupMenuItem(value: 'delete', child: Text('Delete element')),
                  ],
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (e.everyUnits > 1) Text('Done once every ${e.everyUnits} units'),
                  Text(_statsLine(st)),
                  if (st.hasTime) Text(_readingsAdvice(st), style: t.bodySmall),
                  const SizedBox(height: 8),
                  if (e.readings.isNotEmpty)
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final r in e.readings)
                          Tooltip(
                            message: r.excluded
                                ? 'Excluded: ${r.reason}'
                                : (st.flaggedIds.contains(r.id) ? 'Far from the usual time' : 'Counted'),
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(48, 44),
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                textStyle: const TextStyle(fontSize: 16),
                              ),
                              icon: st.flaggedIds.contains(r.id)
                                  ? Icon(Icons.flag, color: cs.error, size: 18)
                                  : (r.excluded ? const Icon(Icons.block, size: 18) : const SizedBox.shrink()),
                              label: Text(
                                fmtSecExact(r.ms).replaceAll(' s', ''),
                                style: r.excluded ? const TextStyle(decoration: TextDecoration.lineThrough) : null,
                              ),
                              onPressed: () => _readingSheet(context, r, st.flaggedIds.contains(r.id)),
                            ),
                          ),
                      ],
                    ),
                  if (st.flaggedIds.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'Flagged: more than ${StoreScope.of(context).data.flagPercent}% from the median '
                        '${fmtSec(st.medianMs!)}. Still counted until you exclude it with a reason.',
                        style: TextStyle(color: cs.error),
                      ),
                    ),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _c,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: InputDecoration(
                            labelText: 'Type a reading (seconds)',
                            hintText: '12.4 or 1:05.3',
                            suffixText: 's',
                            errorText: _p.error,
                            errorMaxLines: 4,
                          ),
                          onChanged: (s) => setState(() => _p = parseReading(s)),
                          onSubmitted: (_) => _add(context),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: IconButton.filledTonal(
                          tooltip: 'Add reading',
                          iconSize: 28,
                          icon: const Icon(Icons.add),
                          onPressed: _p.isOk ? () => _add(context) : null,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _add(BuildContext context) async {
    final ms = _p.value;
    if (ms == null) return;
    final store = StoreScope.read(context);
    final r = Reading(id: store.newId('r'), ms: ms, at: DateTime.now(), source: ReadingSource.typed);
    final ok = await act(context, (d) => addReading(d, widget.studyId, widget.stationId, e.id, r, DateTime.now()));
    if (ok && mounted) {
      _c.clear();
      setState(() => _p = const Parsed.blank());
    }
  }

  Future<void> _edit(BuildContext context) async {
    final r = await askNameAndCount(
      context,
      title: 'Work element',
      label: 'What is done',
      initialName: e.name,
      countLabel: 'Done once every how many units',
      initialCount: e.everyUnits,
    );
    if (r != null && context.mounted) {
      await act(
        context,
        (d) => editElement(d, widget.studyId, widget.stationId, e.id, r.name, r.count, DateTime.now()),
      );
    }
  }

  Future<void> _delete(BuildContext context) async {
    if (!await confirm(context, 'Delete "${e.name}"?', 'Its ${e.readings.length} readings will be gone.', 'Delete') ||
        !context.mounted) {
      return;
    }
    await act(context, (d) => deleteElement(d, widget.studyId, widget.stationId, e.id, DateTime.now()));
  }

  Future<void> _readingSheet(BuildContext context, Reading r, bool flagged) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _ReadingSheet(
      reading: r,
      flagged: flagged,
      onExclude: (why) => act(
        context,
        (d) => setExcluded(
          d,
          widget.studyId,
          widget.stationId,
          e.id,
          r.id,
          excluded: true,
          reason: why,
          now: DateTime.now(),
        ),
      ),
      onInclude: () => act(
        context,
        (d) => setExcluded(d, widget.studyId, widget.stationId, e.id, r.id, excluded: false, now: DateTime.now()),
      ),
    ),
  );
}

/// Excludes one reading with a reason, or counts it again. Owns its text
/// field, so the field lives exactly as long as the sheet does.
class _ReadingSheet extends StatefulWidget {
  const _ReadingSheet({required this.reading, required this.flagged, required this.onExclude, required this.onInclude});
  final Reading reading;
  final bool flagged;
  final Future<bool> Function(String why) onExclude;
  final Future<bool> Function() onInclude;

  @override
  State<_ReadingSheet> createState() => _ReadingSheetState();
}

class _ReadingSheetState extends State<_ReadingSheet> {
  final TextEditingController _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.reading;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Reading ${fmtSecExact(r.ms)}', style: Theme.of(context).textTheme.titleLarge),
          Text('${r.source == ReadingSource.stopwatch ? 'Stopwatch' : 'Typed'}, recorded ${dayAndTime(r.at)}'),
          if (widget.flagged) const Text('Far from the usual time for this element.'),
          const SizedBox(height: 12),
          if (r.excluded) ...[
            Text('Excluded from the average: ${r.reason}'),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () async {
                if (await widget.onInclude() && context.mounted) Navigator.pop(context);
              },
              child: const Text('Count it again'),
            ),
          ] else ...[
            const Text(
              'Exclude a reading only when you saw why it is not normal work: a dropped part, a missed tap, '
              'a stop to talk. It stays on record, struck through.',
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _reason,
              decoration: const InputDecoration(labelText: 'Why it does not count'),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () async {
                if (await widget.onExclude(_reason.text) && context.mounted) Navigator.pop(context);
              },
              child: const Text('Exclude from the average'),
            ),
          ],
        ],
      ),
    );
  }
}

String _statsLine(ElementStats s) {
  if (s.element.readings.isEmpty) return 'No readings yet.';
  final ex = s.excludedCount == 0 ? '' : ' (${s.excludedCount} excluded)';
  if (!s.hasTime) return 'Every reading is excluded$ex: no time.';
  final avg = 'average ${fmtSec(s.meanMs!)}';
  final range = s.n > 1 ? ' · ${fmtSec(s.minMs!)} to ${fmtSec(s.maxMs!)}' : '';
  final per = s.element.everyUnits > 1 ? ' · ÷ ${s.element.everyUnits} = ${fmtSec(s.perUnitMs!)} per unit' : '';
  return '${s.n} counted$ex · $avg$range$per';
}

String _readingsAdvice(ElementStats s) {
  if (s.enoughReadings) {
    return 'Enough readings for ±5% at 95% confidence (formula: ${s.cyclesNeeded}; this app asks for at least $minReadingsToJudge).';
  }
  if (s.cyclesNeeded == null) {
    return 'Take ${s.moreReadingsWanted} more: one reading has no spread to judge.';
  }
  return 'Take ${s.moreReadingsWanted} more for ±5% at 95% confidence '
      '(formula: ${s.cyclesNeeded}; this app asks for at least $minReadingsToJudge).';
}
