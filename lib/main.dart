import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/repository.dart';
import 'data/store.dart';
import 'ui/about_screen.dart';
import 'ui/common.dart';
import 'ui/studies_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Repository repo;
  try {
    repo = Repository(await SharedPreferences.getInstance());
  } on Exception {
    repo = Repository.unavailable();
  }
  runApp(TimeStudyApp(store: Store(repo)));
}

class TimeStudyApp extends StatelessWidget {
  const TimeStudyApp({required this.store, super.key});
  final Store store;

  @override
  Widget build(BuildContext context) => StoreScope(
    notifier: store,
    child: MaterialApp(
      title: 'Time Study & Line Balance',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: const Home(),
    ),
  );
}

class Home extends StatelessWidget {
  const Home({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    if (store.damagedRaw != null) return const DamagedScreen();
    return const StudiesScreen();
  }
}
