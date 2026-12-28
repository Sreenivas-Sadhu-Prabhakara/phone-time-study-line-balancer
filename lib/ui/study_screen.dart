import 'package:flutter/material.dart';

import '../domain/analysis.dart';
import '../domain/edits.dart';
import '../domain/numbers.dart';
import '../domain/study.dart';
import 'balance_view.dart';
import 'common.dart';
import 'station_screen.dart';

/// One study: the line (demand and stations) and its balance.
class StudyScreen extends StatelessWidget {
  const StudyScreen({required this.studyId, super.key});
  final String studyId;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final study = store.data.study(studyId);
    if (study == null) return const _Gone();
    final result = LineResult.of(study, store.data.flagPercent);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(study.name),
          actions: [
            PopupMenuButton<String>(
              tooltip: 'Study menu',
              onSelected: (v) => v == 'rename' ? _rename(context, study) : _delete(context, study),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'rename', child: Text('Rename study')),
                PopupMenuItem(value: 'delete', child: Text('Delete study')),
              ],
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Line'),
              Tab(text: 'Balance'),
            ],
          ),
        ),
        body: SafeArea(
          child: TabBarView(
            children: [
              _LineTab(study: study, result: result),
              BalanceView(study: study, result: result),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _rename(BuildContext context, Study s) async {
    final name = await askText(context, title: 'Rename study', label: 'Name', initial: s.name);
    if (name != null && context.mounted) await act(context, (d) => renameStudy(d, s.id, name, DateTime.now()));
  }

  Future<void> _delete(BuildContext context, Study s) async {
    final n = s.stations.fold(0, (a, st) => a + st.elements.fold(0, (b, e) => b + e.readings.length));
    if (!await confirm(
          context,
          'Delete "${s.name}"?',
          'Its ${s.stations.length} stations and $n readings will be gone from this phone.',
          'Delete',
        ) ||
        !context.mounted) {
      return;
    }
    Navigator.of(context).pop();
    await act(context, (d) => deleteStudy(d, s.id));
  }
}

class _Gone extends StatelessWidget {
  const _Gone();
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: const Center(child: Text('This study is no longer here.')),
  );
}

class _LineTab extends StatelessWidget {
  const _LineTab({required this.study, required this.result});
  final Study study;
  final LineResult result;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final d = study.demand;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Demand', style: t.titleLarge),
        const SizedBox(height: 4),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (d.periodMs == null && d.units == null)
                  const Text('Not entered yet. Without it there is no takt time.')
                else ...[
                  Text('Period: ${d.periodLabel.isEmpty ? '(not named)' : d.periodLabel}'),
                  Text('Length: ${d.periodMs == null ? 'not entered' : fmtMin(d.periodMs!)}'),
                  Text('Planned stops: ${fmtMin(d.breaksMs)}'),
                  Text('Units needed: ${d.units == null ? 'not entered' : groupDigits(d.units!)}'),
                ],
                const SizedBox(height: 8),
                if (result.takt.ok)
                  Text(
                    'Takt = (${fmtMin(d.periodMs!)} − ${fmtMin(d.breaksMs)}) ÷ ${groupDigits(d.units!)} units '
                    '= ${fmtSec(result.takt.displayMs)}',
                    style: t.titleMedium,
                  )
                else
                  for (final p in result.takt.problems) Text(p),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Edit demand'),
                  onPressed: () => Navigator.of(
                    context,
                  ).push(MaterialPageRoute<void>(builder: (_) => DemandScreen(studyId: study.id))),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text('Stations, in line order', style: t.titleLarge),
        const SizedBox(height: 4),
        if (study.stations.isEmpty) const Text('No stations yet. Add them in the order the product moves.'),
        for (final s in result.stations)
          Card(
            child: ListTile(
              title: Text(s.station.name),
              subtitle: Text(stationSummary(s)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => StationScreen(studyId: study.id, stationId: s.station.id),
                ),
              ),
            ),
          ),
        const SizedBox(height: 8),
        FilledButton.icon(
          icon: const Icon(Icons.add),
          label: const Text('Add station'),
          onPressed: () => _addStation(context),
        ),
      ],
    );
  }

  Future<void> _addStation(BuildContext context) async {
    final r = await askNameAndCount(
      context,
      title: 'Add station',
      label: 'Station name',
      hint: 'e.g. Station 3, leak test',
      countLabel: 'Operators doing this job in parallel',
      countHelp: 'Each works on their own unit. Usually 1.',
    );
    if (r == null || !context.mounted) return;
    final store = StoreScope.read(context);
    await act(
      context,
      (d) => addStation(d, study.id, id: store.newId('st'), name: r.name, operators: r.count, now: DateTime.now()),
    );
  }
}

/// One line about a station's time, or what it still lacks.
String stationSummary(StationStats s) {
  final ops = s.operators == 1 ? '1 operator' : '${s.operators} operators';
  if (s.elements.isEmpty) return 'No work elements yet · $ops';
  if (!s.complete) return 'Not timed yet: ${s.missing.map((e) => e.element.name).join(', ')} · $ops';
  final base = s.operators == 1
      ? '${fmtSec(s.workMs!)} per unit · 1 operator'
      : '${fmtSec(s.workMs!)} of work ÷ $ops = ${fmtSec(s.perOperatorMs!)} per unit';
  final flags = s.flaggedCount == 0 ? '' : ' · ${s.flaggedCount} reading${s.flaggedCount == 1 ? '' : 's'} to look at';
  final short = s.shortOfReadings.isEmpty ? '' : ' · needs more readings';
  return '$base$flags$short';
}

/// Edits the period, planned stops and demand together, so they are always
/// for the same period.
class DemandScreen extends StatefulWidget {
  const DemandScreen({required this.studyId, super.key});
  final String studyId;

  @override
  State<DemandScreen> createState() => _DemandScreenState();
}

class _DemandScreenState extends State<DemandScreen> {
  late final Demand _start = StoreScope.read(context).data.study(widget.studyId)?.demand ?? const Demand();
  late final TextEditingController _label = TextEditingController(text: _start.periodLabel);
  late int? _period = _start.periodMs;
  late int? _breaks = _start.breaksMs;
  late int? _units = _start.units;
  bool _breaksBad = false;

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  String _min(int? ms) => ms == null ? '' : fmtMin(ms).replaceAll(' min', '').replaceAll(',', '');

  @override
  Widget build(BuildContext context) {
    final draft = Demand(periodLabel: _label.text.trim(), periodMs: _period, breaksMs: _breaks ?? 0, units: _units);
    final takt = Takt.of(draft);
    final canSave = !_breaksBad && _period != null && _units != null && takt.ok;
    return Scaffold(
      appBar: AppBar(title: const Text('Demand')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('All three figures are for the same period: one shift, or one day. Not a mix.'),
            const SizedBox(height: 12),
            TextField(
              controller: _label,
              decoration: const InputDecoration(labelText: 'The period', hintText: 'e.g. one shift, one day'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            NumberField(
              label: 'Length of the period (minutes)',
              hint: 'e.g. 480 for an 8-hour shift',
              suffix: 'min',
              initial: _min(_start.periodMs),
              parse: (s) {
                final p = parseMinutes(s);
                return p.value == 0 ? const Parsed.bad('Must be more than 0.') : p;
              },
              onChanged: (v) => setState(() => _period = v),
            ),
            const SizedBox(height: 12),
            NumberField(
              label: 'Planned stops in it (minutes)',
              hint: 'breaks, meetings, cleaning; 0 if none',
              suffix: 'min',
              initial: _min(_start.breaksMs),
              parse: parseMinutes,
              onChanged: (v) => setState(() {
                _breaks = v;
                _breaksBad = v == null;
              }),
            ),
            const SizedBox(height: 12),
            NumberField(
              label: 'Units needed in the same period',
              initial: _start.units == null ? '' : '${_start.units}',
              parse: (s) {
                final p = parseCount(s, max: 100000000);
                return p.value == 0 ? const Parsed.bad('Must be at least 1.') : p;
              },
              onChanged: (v) => setState(() => _units = v),
            ),
            const SizedBox(height: 16),
            if (takt.ok)
              Notice(
                'Takt = (${fmtMin(draft.periodMs!)} − ${fmtMin(draft.breaksMs)}) ÷ ${groupDigits(draft.units!)} units '
                '= ${fmtSec(takt.displayMs)} per unit',
                icon: Icons.timer_outlined,
              )
            else if (_breaksBad)
              const Notice('Planned stops: enter 0 if there are none.', warn: true)
            else
              for (final p in takt.problems) Text(p),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: canSave
                  ? () async {
                      final ok = await act(context, (d) => setDemand(d, widget.studyId, draft, DateTime.now()));
                      if (ok && context.mounted) Navigator.of(context).pop();
                    }
                  : null,
              child: const Text('Save demand'),
            ),
          ],
        ),
      ),
    );
  }
}
