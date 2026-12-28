import 'package:flutter/foundation.dart';

import '../domain/edits.dart';
import '../domain/study.dart';
import 'repository.dart';

/// Holds what the app shows and writes every change to the phone.
///
/// A change reaches memory only after it is saved, so the screen never shows
/// a figure the phone has not kept.
class Store extends ChangeNotifier {
  Store(this._repo) {
    switch (_repo.load()) {
      case LoadedOk(:final data):
        _data = data;
      case LoadedDamaged(:final raw, :final why):
        damagedRaw = raw;
        damagedWhy = why;
    }
  }

  final Repository _repo;
  AppData _data = AppData.empty;
  AppData get data => _data;
  bool get isPersistent => _repo.isPersistent;

  /// Set when the stored document could not be read. Nothing is saved while
  /// this is set, so the damaged copy is never overwritten by accident.
  String? damagedRaw;
  String? damagedWhy;

  int _seq = 0;
  String newId(String prefix) => '$prefix-${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}-${++_seq}';

  /// Applies one change. Returns the message the user must see (a refusal or
  /// a failed save), or null.
  ///
  /// Changes run one after another: two laps tapped while a save is still
  /// on its way would otherwise both start from the old data, and the second
  /// save would silently drop the first lap.
  Future<String?> apply(Outcome Function(AppData) change) {
    final run = _queue.then((_) => _applyNow(change));
    _queue = run.then<void>((_) {}, onError: (Object _) {});
    return run;
  }

  Future<void> _queue = Future<void>.value();

  Future<String?> _applyNow(Outcome Function(AppData) change) async {
    if (damagedRaw != null) {
      return 'The saved studies could not be read; nothing can be changed until that is dealt with.';
    }
    final o = change(_data);
    if (identical(o.data, _data)) return o.message;
    if (_repo.isPersistent && !await _repo.save(o.data)) {
      return 'This phone would not store that change, so it was not made.';
    }
    _data = o.data;
    notifyListeners();
    return o.message;
  }

  /// Keeps the damaged document under a side key and starts empty.
  Future<bool> setAsideDamaged() async {
    final raw = damagedRaw;
    if (raw == null) return true;
    if (_repo.isPersistent && !await _repo.setAside(raw)) return false;
    damagedRaw = null;
    damagedWhy = null;
    _data = AppData.empty;
    notifyListeners();
    return true;
  }
}
