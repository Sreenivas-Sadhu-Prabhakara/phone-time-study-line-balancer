import 'package:flutter/material.dart';

import '../domain/edits.dart';
import 'about_screen.dart';
import 'common.dart';
import 'study_screen.dart';

/// The first screen: every saved study, newest first.
class StudiesScreen extends StatelessWidget {
  const StudiesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final studies = store.data.studies;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Time studies'),
        actions: [
          IconButton(
            tooltip: 'About and settings',
            icon: const Icon(Icons.info_outline),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AboutScreen())),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (!store.isPersistent)
              const Notice(
                'This phone gave the app no storage. Studies work but will be lost when the app closes.',
                warn: true,
                icon: Icons.warning_amber,
              ),
            if (studies.isEmpty) ...[
              Text('No studies yet', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              const Text(
                'A study is one line: its stations, the work elements at each, and the stopwatch readings '
                'you take of them. Add the demand and the app works out takt, the bottleneck and the balance.',
              ),
              const SizedBox(height: 16),
            ],
            FilledButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('New study'),
              onPressed: () => _newStudy(context),
            ),
            const SizedBox(height: 12),
            for (final s in studies)
              Card(
                child: ListTile(
                  title: Text(s.name),
                  subtitle: Text(
                    '${s.stations.length} station${s.stations.length == 1 ? '' : 's'} · '
                    'changed ${dayAndTime(s.updatedAt)}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () =>
                      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => StudyScreen(studyId: s.id))),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _newStudy(BuildContext context) async {
    final name = await askText(
      context,
      title: 'New study',
      label: 'Line or product name',
      hint: 'e.g. Line 2, pump assembly',
    );
    if (name == null || !context.mounted) return;
    final store = StoreScope.read(context);
    final id = store.newId('study');
    final ok = await act(context, (d) => addStudy(d, id: id, name: name, now: DateTime.now()));
    if (ok && context.mounted) {
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => StudyScreen(studyId: id)));
    }
  }
}
