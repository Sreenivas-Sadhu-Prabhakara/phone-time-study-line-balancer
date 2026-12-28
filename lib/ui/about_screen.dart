import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/analysis.dart';
import '../domain/edits.dart';
import '../domain/numbers.dart';
import '../domain/study.dart';
import 'common.dart';

/// The one setting, the rules the app uses, and what it does not do.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('About')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Flag readings for a second look', style: t.titleLarge),
            const SizedBox(height: 4),
            const Text(
              'A reading further than this from its element\'s median is flagged. The flag changes no figure; '
              'only you can exclude a reading, with a reason. This threshold is this app\'s own prompt, not a '
              'work-study standard.',
            ),
            const SizedBox(height: 8),
            NumberField(
              label: 'Flag when further from the median than',
              suffix: '%',
              initial: '${store.data.flagPercent}',
              parse: (s) {
                final p = parseCount(s, max: 100);
                return p.value == 0 ? const Parsed.bad('Use 1 to 100.') : p;
              },
              onChanged: (v) {
                if (v != null) act(context, (d) => setFlagPercent(d, v));
              },
            ),
            Text('Default ${AppData.defaultFlagPercent}%.', style: t.bodySmall),
            const SizedBox(height: 24),
            Text('The rules this app uses', style: t.titleLarge),
            const SizedBox(height: 4),
            const _Rule('Element time per unit', 'Average of the readings that count ÷ units per occurrence.'),
            const _Rule(
              'Station time',
              'Sum of its elements\' times per unit. With 2 or more operators in parallel, '
                  'the time per unit is the station time ÷ operators.',
            ),
            const _Rule('Takt time', '(Length of the period − planned stops) ÷ units needed in that period.'),
            const _Rule('Bottleneck', 'The station with the longest time per unit per operator.'),
            const _Rule(
              'Balance efficiency',
              'Total work ÷ (operators on the line × bottleneck time). '
                  'Balance delay = 100% − efficiency.',
            ),
            const _Rule('Fewest operators', 'Total work ÷ takt, rounded up.'),
            const _Rule(
              'Readings needed',
              'For ±5% at 95% confidence: N = (40 × √(n·Σx² − (Σx)²) ÷ Σx)². This app also asks for at least '
                  '$minReadingsToJudge readings of every element before calling it enough.',
            ),
            const SizedBox(height: 24),
            Text('What this app does not do', style: t.titleLarge),
            const SizedBox(height: 4),
            const Text(
              '• Times are observed times. There is no performance rating and no allowance for rest, personal needs '
              'or delays, so these are not standard times and must not be used to set piece rates or wages.\n'
              '• It does not split elements between stations for you, and it does not know which elements must come '
              'before others.\n'
              '• It does not apply any law or standard. No rule here comes from a regulation.\n'
              '• Everything stays in this app\'s storage on this one phone. There is no account, server, sync or '
              'backup, and the app makes no network calls. Anyone who can unlock the phone can open it.',
            ),
            const SizedBox(height: 24),
            Text(
              'Part of Open MSME: free, open-source tools for small businesses in India and the Philippines. MIT licence.',
              style: t.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule(this.name, this.text);
  final String name;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(name, style: Theme.of(context).textTheme.titleMedium),
        Text(text),
      ],
    ),
  );
}

/// Shown instead of everything else when the saved studies cannot be read.
class DamagedScreen extends StatelessWidget {
  const DamagedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Saved studies cannot be read')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Notice(
            'The studies saved on this phone are damaged (${store.damagedWhy}). Nothing has been changed and '
            'nothing will be saved over them.',
            warn: true,
          ),
          const Text(
            'Copy the data out first and keep it, so it can be repaired by hand. Then you can set it aside and '
            'start with an empty app; the damaged copy is kept on the phone, not deleted.',
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            icon: const Icon(Icons.copy),
            label: const Text('Copy the damaged data'),
            onPressed: () => Clipboard.setData(ClipboardData(text: store.damagedRaw ?? '')),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: () async {
              final ok = await store.setAsideDamaged();
              if (!ok && context.mounted) {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(const SnackBar(content: Text('The phone would not store the set-aside copy.')));
              }
            },
            child: const Text('Set it aside and start empty'),
          ),
        ],
      ),
    );
  }
}
