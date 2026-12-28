import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timestudy/data/repository.dart';
import 'package:timestudy/data/store.dart';
import 'package:timestudy/domain/edits.dart';
import 'package:timestudy/domain/study.dart';

import 'fixtures.dart';

final now = DateTime(2026, 12, 29, 10);

AppData withStudy() => addStudy(AppData.empty, id: 'a', name: 'Line 2', now: now).data;

class _RefusingRepo extends Repository {
  _RefusingRepo(super.prefs);
  @override
  Future<bool> save(AppData d) async => false;
}

class _SlowRepo extends Repository {
  _SlowRepo(super.prefs);
  @override
  Future<bool> save(AppData d) async {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    return super.save(d);
  }
}

void main() {
  group('one thing typed two ways', () {
    test('a look-alike station name is refused and names the existing one', () {
      var d = addStation(withStudy(), 'a', id: 's1', name: 'Station 1', operators: 1, now: now).data;
      final o = addStation(d, 'a', id: 's2', name: 'station1', operators: 1, now: now);
      expect(identical(o.data, d), isTrue);
      expect(o.message, contains('"Station 1"'));
      d = addElement(d, 'a', 's1', id: 'e1', name: 'Fit gasket', everyUnits: 1, now: now).data;
      expect(
        addElement(d, 'a', 's1', id: 'e2', name: 'fit-gasket ', everyUnits: 1, now: now).message,
        contains('already'),
      );
    });

    test('renaming a station to its own name is fine; to another station\'s is not', () {
      var d = addStation(withStudy(), 'a', id: 's1', name: 'Weld', operators: 1, now: now).data;
      d = addStation(d, 'a', id: 's2', name: 'Grind', operators: 1, now: now).data;
      expect(editStation(d, 'a', 's1', 'weld', 2, now).message, isNull);
      expect(editStation(d, 'a', 's1', 'GRIND', 1, now).message, contains('"Grind"'));
    });

    test('a look-alike study name is refused', () {
      expect(addStudy(withStudy(), id: 'b', name: 'line 2', now: now).message, contains('"Line 2"'));
    });
  });

  test('excluding a reading needs a reason, and counting it again clears it', () {
    var d = AppData(studies: [workedExample(excludeWild: false)]);
    final r0 = setExcluded(
      d,
      'study-1',
      's-Pack',
      'e-Bag and label',
      'Bag and label-4',
      excluded: true,
      reason: ' ',
      now: now,
    );
    expect(r0.message, contains('why'));
    d = setExcluded(
      d,
      'study-1',
      's-Pack',
      'e-Bag and label',
      'Bag and label-4',
      excluded: true,
      reason: 'dropped label',
      now: now,
    ).data;
    var r = d.studies.single.stations[3].elements.single.readings[4];
    expect(r.excluded, isTrue);
    expect(r.reason, 'dropped label');
    d = setExcluded(d, 'study-1', 's-Pack', 'e-Bag and label', 'Bag and label-4', excluded: false, now: now).data;
    r = d.studies.single.stations[3].elements.single.readings[4];
    expect(r.excluded, isFalse);
    expect(r.reason, '');
  });

  test('stops as long as the period are refused before they can be saved', () {
    final o = setDemand(withStudy(), 'a', const Demand(periodMs: 600000, breaksMs: 600000, units: 5), now);
    expect(o.message, contains('shorter'));
  });

  test('stations move along the line and stop at the ends', () {
    var d = addStation(withStudy(), 'a', id: 's1', name: 'A', operators: 1, now: now).data;
    d = addStation(d, 'a', id: 's2', name: 'B', operators: 1, now: now).data;
    d = moveStation(d, 'a', 's2', -1, now).data;
    expect(d.studies.single.stations.map((s) => s.name), ['B', 'A']);
    expect(identical(moveStation(d, 'a', 's2', -1, now).data, d), isTrue);
  });

  test('a study survives a save and a reload exactly', () {
    final d = AppData(studies: [workedExample()], flagPercent: 25);
    final back = AppData.fromJson(jsonDecode(jsonEncode(d.toJson())));
    expect(jsonEncode(back.toJson()), jsonEncode(d.toJson()));
  });

  group('a damaged file never opens as empty', () {
    test('cut-off, empty, wrong-format and zero-time data are all refused', () async {
      final good = jsonEncode(AppData(studies: [workedExample()]).toJson());
      for (final raw in [
        good.substring(0, good.length ~/ 2),
        '',
        '{"format":"other","flagPercent":30,"studies":[]}',
        good.replaceFirst('"ms":12400', '"ms":0'),
        good.replaceFirst('"operators":1', '"operators":"1"'),
        // An unknown reading source threw ArgumentError and crashed the app at start.
        good.replaceFirst('"source":"typed"', '"source":"radio"'),
        // A negative demand loaded and gave a negative takt.
        good.replaceFirst('"units":600', '"units":-600'),
        good.replaceFirst('"breaksMs":1800000', '"breaksMs":-1800000'),
      ]) {
        expect(raw == good, isFalse, reason: 'the fixture must contain the text being damaged');
        SharedPreferences.setMockInitialValues({Repository.key: raw});
        final repo = Repository(await SharedPreferences.getInstance());
        expect(repo.load(), isA<LoadedDamaged>(), reason: raw.length > 60 ? raw.substring(0, 60) : raw);
      }
    });

    test('nothing is saved over damaged data; setting it aside keeps a copy', () async {
      SharedPreferences.setMockInitialValues({Repository.key: '{"format":'});
      final prefs = await SharedPreferences.getInstance();
      final store = Store(Repository(prefs));
      expect(store.damagedRaw, '{"format":');
      final msg = await store.apply((d) => addStudy(d, id: 'x', name: 'X', now: now));
      expect(msg, contains('could not be read'));
      expect(prefs.getString(Repository.key), '{"format":');
      expect(await store.setAsideDamaged(), isTrue);
      expect(prefs.getString(Repository.key), isNull);
      expect(prefs.getKeys().where((k) => k.startsWith(Repository.setAsideKey)).map(prefs.getString), ['{"format":']);
      expect(store.data.studies, isEmpty);
    });

    test('first launch (nothing stored) opens empty', () async {
      SharedPreferences.setMockInitialValues({});
      expect(Repository(await SharedPreferences.getInstance()).load(), isA<LoadedOk>());
    });
  });

  test('a change the phone refuses to store is not shown as made', () async {
    SharedPreferences.setMockInitialValues({});
    final store = Store(_RefusingRepo(await SharedPreferences.getInstance()));
    final msg = await store.apply((d) => addStudy(d, id: 'x', name: 'X', now: now));
    expect(msg, contains('not made'));
    expect(store.data.studies, isEmpty);
  });

  test('two changes made while a save is still on its way are both kept', () async {
    // Two quick stopwatch laps: the second used to start from the data
    // before the first, so the first lap vanished from memory and the phone.
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = Store(_SlowRepo(prefs));
    await Future.wait([
      store.apply((d) => addStudy(d, id: 'a', name: 'Line A', now: now)),
      store.apply((d) => addStudy(d, id: 'b', name: 'Line B', now: now)),
    ]);
    expect(store.data.studies.map((s) => s.name), unorderedEquals(['Line A', 'Line B']));
    expect(Store(Repository(prefs)).data.studies.map((s) => s.name), unorderedEquals(['Line A', 'Line B']));
  });

  test('a saved change is there after a restart', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await Store(Repository(prefs)).apply((d) => addStudy(d, id: 'x', name: 'Line 9', now: now));
    expect(Store(Repository(prefs)).data.studies.single.name, 'Line 9');
  });
}
