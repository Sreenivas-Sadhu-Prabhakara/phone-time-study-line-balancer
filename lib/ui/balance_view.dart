import 'package:flutter/material.dart';

import '../domain/analysis.dart';
import '../domain/numbers.dart';
import '../domain/study.dart';
import 'common.dart';

/// Takt, the bottleneck, the balance figures and the line-balance chart.
///
/// Every verdict shows the numbers it came from. Nothing is shown while any
/// station is untimed: a balance of part of a line would look like the whole.
class BalanceView extends StatelessWidget {
  const BalanceView({required this.study, required this.result, super.key});
  final Study study;
  final LineResult result;

  @override
  Widget build(BuildContext context) {
    final r = result;
    final t = Theme.of(context).textTheme;
    final d = study.demand;
    final period = d.periodLabel.isEmpty ? 'the period' : d.periodLabel;
    final b = r.bottlenecks.isEmpty ? null : r.bottlenecks.first;
    final names = r.bottlenecks.map((s) => s.station.name).join(' and ');

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (!r.balanced) ...[
          Text('No balance yet', style: t.titleLarge),
          Notice(
            'Every station needs every element timed before the line can be balanced. Still missing:\n'
            '${r.blockers.map((x) => '• $x').join('\n')}',
            warn: true,
            icon: Icons.block,
          ),
        ],
        if (r.takt.ok)
          Notice(
            'Takt = (${fmtMin(d.periodMs!)} − ${fmtMin(d.breaksMs)} planned stops) ÷ ${groupDigits(d.units!)} units '
            '= ${fmtSec(r.takt.displayMs)} per unit',
            icon: Icons.timer_outlined,
          )
        else
          Notice(
            'No takt time: ${r.takt.problems.join(' ')} Enter it on the Line tab.',
            icon: Icons.timer_off_outlined,
          ),
        if (b != null) ...[
          const SizedBox(height: 8),
          if (r.meetsTakt == false)
            _Verdict(
              warn: true,
              title: r.overTakt.length == 1
                  ? 'Over takt at ${r.overTakt.single.station.name}'
                  : 'Over takt at ${r.overTakt.length} stations',
              body:
                  'Bottleneck $names: ${fmtSec(b.perOperatorMs!)} per unit against takt ${fmtSec(r.takt.displayMs)}, '
                  '${r.marginText}. Stations over takt: ${r.overTakt.map((s) => '${s.station.name} ${fmtSec(s.perOperatorMs!)}').join(', ')}.',
            )
          else if (r.meetsTakt == true)
            _Verdict(
              warn: false,
              title: 'Every station is within takt',
              body:
                  'Bottleneck $names: ${fmtSec(b.perOperatorMs!)} per unit against takt ${fmtSec(r.takt.displayMs)}, '
                  '${r.marginText}. These are observed times with no allowance for rest, delays or '
                  'a slower operator, so a station close to takt may not keep up all day.',
            )
          else
            _Verdict(
              warn: false,
              title: 'Bottleneck: $names',
              body: '${fmtSec(b.perOperatorMs!)} per unit. Enter the demand to compare it with takt.',
            ),
          const SizedBox(height: 16),
          Text('Line balance chart', style: t.titleLarge),
          const SizedBox(height: 4),
          Text(
            r.takt.ok
                ? 'Time per unit at each station, per operator. The line marks takt.'
                : 'Time per unit at each station, per operator.',
          ),
          const SizedBox(height: 8),
          BalanceChart(result: r),
          const SizedBox(height: 16),
          Text('Figures', style: t.titleLarge),
          _Figure('Work content (all stations)', fmtSec(r.totalWorkMs)),
          _Figure('Operators on the line', '${r.totalOperators}'),
          _Figure(
            r.bottlenecks.length == 1 ? 'Bottleneck' : 'Bottlenecks (exact tie)',
            '$names, ${fmtSec(b.perOperatorMs!)} per unit',
          ),
          _Figure(
            'Balance efficiency',
            '${fmtPermille(r.efficiencyPermille!)} = ${fmtSec(r.totalWorkMs)} ÷ (${r.totalOperators} operators × ${fmtSec(b.perOperatorMs!)})',
          ),
          _Figure('Balance delay (idle share)', '${fmtPermille(r.delayPermille!)} = 100% − efficiency'),
          if (r.takt.ok) ...[
            _Figure(
              'Units the bottleneck allows in $period',
              '${groupDigits(r.capacityUnits!)} (needed ${groupDigits(r.takt.units)}) = '
                  '${fmtMin(r.takt.netMs)} ÷ ${fmtSec(b.perOperatorMs!)}, rounded down',
            ),
            _Figure(
              'Fewest operators the work needs',
              '${r.minOperators} = ${fmtSec(r.totalWorkMs)} ÷ ${fmtSec(r.takt.displayMs)}, rounded up, '
                  'if the work could be split perfectly',
            ),
          ],
          const SizedBox(height: 4),
          Text(
            'Efficiency is rounded down and the delay is 100% minus it, so a line short of perfect balance '
            'never shows 100.0%. Verdicts are decided on the exact times, not on the rounded ones shown.',
            style: t.bodySmall,
          ),
        ],
        const SizedBox(height: 16),
        ..._caveats(context),
      ],
    );
  }

  List<Widget> _caveats(BuildContext context) {
    final out = <Widget>[];
    for (final s in result.stations) {
      if (s.flaggedCount > 0) {
        out.add(
          Notice(
            '${s.station.name}: ${s.flaggedCount} reading${s.flaggedCount == 1 ? ' is' : 's are'} far from the usual '
            'time and still counted. Look at ${s.flaggedCount == 1 ? 'it' : 'them'} on the station screen.',
            icon: Icons.flag_outlined,
            warn: true,
          ),
        );
      }
      for (final e in s.shortOfReadings) {
        out.add(
          Notice(
            '${s.station.name}: "${e.element.name}" has ${e.n} reading${e.n == 1 ? '' : 's'}; '
            'take ${e.moreReadingsWanted} more before relying on its time.',
            icon: Icons.playlist_add,
          ),
        );
      }
    }
    if (out.isNotEmpty) {
      out.insert(0, Text('Before you rely on this', style: Theme.of(context).textTheme.titleLarge));
    }
    return out;
  }
}

class _Verdict extends StatelessWidget {
  const _Verdict({required this.warn, required this.title, required this.body});
  final bool warn;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final fg = warn ? s.onErrorContainer : s.onPrimaryContainer;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: warn ? s.errorContainer : s.primaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(color: fg)),
          const SizedBox(height: 6),
          Text(body, style: TextStyle(color: fg)),
        ],
      ),
    );
  }
}

/// One labelled figure, stacked so it never runs off a phone screen.
class _Figure extends StatelessWidget {
  const _Figure(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        Text(value, style: Theme.of(context).textTheme.titleMedium),
      ],
    ),
  );
}

/// Horizontal bars, one per station, with takt drawn across them.
///
/// The bars are plain widgets, so each row reads out its own numbers to a
/// screen reader, and the over-takt and bottleneck marks are words, not only
/// a colour.
class BalanceChart extends StatelessWidget {
  const BalanceChart({required this.result, super.key});
  final LineResult result;

  @override
  Widget build(BuildContext context) {
    final r = result;
    final s = Theme.of(context).colorScheme;
    var scale = r.takt.ok ? r.takt.displayMs : 1;
    for (final st in r.stations) {
      if ((st.perOperatorMs ?? 0) > scale) scale = st.perOperatorMs!;
    }
    scale = scale + scale ~/ 10; // headroom so the longest bar and takt both fit
    final taktFrac = r.takt.ok ? r.takt.displayMs / scale : null;

    return Column(
      children: [
        for (final st in r.stations)
          Builder(
            builder: (context) {
              final ms = st.perOperatorMs ?? 0;
              final over = r.takt.ok && !r.takt.fits(st.workMs!, st.operators);
              final isB = r.bottlenecks.contains(st);
              final marks = [if (isB) 'bottleneck', if (over) 'over takt'].join(', ');
              final label =
                  '${st.station.name}: ${fmtSec(ms)} per unit${st.operators > 1 ? ' (${st.operators} operators)' : ''}'
                  '${marks.isEmpty ? '' : ', $marks'}';
              final color = over ? s.error : (isB ? s.tertiary : s.primary);
              return Semantics(
                label: label,
                excludeSemantics: true,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label),
                      const SizedBox(height: 4),
                      LayoutBuilder(
                        builder: (context, c) => SizedBox(
                          height: 22,
                          child: Stack(
                            children: [
                              Container(
                                width: c.maxWidth,
                                decoration: BoxDecoration(
                                  color: s.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              Container(
                                width: c.maxWidth * ms / scale,
                                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
                              ),
                              if (taktFrac != null)
                                Positioned(
                                  left: (c.maxWidth * taktFrac - 1.5).clamp(0, c.maxWidth - 3),
                                  top: 0,
                                  bottom: 0,
                                  child: Container(width: 3, color: s.onSurface),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        if (taktFrac != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                Container(width: 3, height: 16, color: s.onSurface),
                const SizedBox(width: 8),
                Expanded(child: Text('Takt ${fmtSec(r.takt.displayMs)}')),
              ],
            ),
          ),
      ],
    );
  }
}
