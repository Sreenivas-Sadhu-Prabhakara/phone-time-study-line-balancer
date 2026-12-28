import 'package:flutter/material.dart';

import '../data/store.dart';
import '../domain/edits.dart';
import '../domain/study.dart';
import '../domain/numbers.dart';

/// Hands the store down the tree and rebuilds what depends on it.
class StoreScope extends InheritedNotifier<Store> {
  const StoreScope({required Store super.notifier, required super.child, super.key});

  static Store of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;

  static Store read(BuildContext context) => context.getInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}

/// Applies a change and shows whatever the store has to say about it.
Future<bool> act(BuildContext context, Outcome Function(AppData) change) async {
  final store = StoreScope.read(context);
  final before = store.data;
  final msg = await store.apply(change);
  if (msg != null && context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }
  return !identical(before, store.data);
}

/// A tinted box for something the user must not miss.
class Notice extends StatelessWidget {
  const Notice(this.text, {this.icon = Icons.info_outline, this.warn = false, super.key});
  final String text;
  final IconData icon;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: warn ? s.errorContainer : s.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: warn ? s.onErrorContainer : s.onSecondaryContainer),
          const SizedBox(width: 12),
          Expanded(
            child: Text(text, style: TextStyle(color: warn ? s.onErrorContainer : s.onSecondaryContainer)),
          ),
        ],
      ),
    );
  }
}

/// A number field that reports a value only when it reads cleanly.
///
/// Blank reports null. A typo also reports null — the old value is dropped,
/// never kept behind an error message — and the field says what is wrong.
class NumberField extends StatefulWidget {
  const NumberField({
    required this.label,
    required this.initial,
    required this.parse,
    required this.onChanged,
    this.hint,
    this.suffix,
    super.key,
  });

  final String label;
  final String initial;
  final String? hint;
  final String? suffix;
  final Parsed Function(String) parse;
  final ValueChanged<int?> onChanged;

  @override
  State<NumberField> createState() => _NumberFieldState();
}

class _NumberFieldState extends State<NumberField> {
  late final TextEditingController _c = TextEditingController(text: widget.initial);
  String? _error;

  @override
  void initState() {
    super.initState();
    _error = widget.parse(widget.initial).error;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _c,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    decoration: InputDecoration(
      labelText: widget.label,
      hintText: widget.hint,
      suffixText: widget.suffix,
      errorText: _error,
      errorMaxLines: 4,
    ),
    onChanged: (s) {
      final p = widget.parse(s);
      setState(() => _error = p.error);
      widget.onChanged(p.value);
    },
  );
}

String timeOfDay(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// `29 Dec 2026, 09:05`
String dayAndTime(DateTime t) => '${t.day} ${_months[t.month - 1]} ${t.year}, ${timeOfDay(t)}';

/// Asks for one name, and optionally one whole number with it. Returns null
/// on Cancel. The number field is read with [parseCount]; OK stays disabled
/// until both read cleanly.
Future<({String name, int count})?> askNameAndCount(
  BuildContext context, {
  required String title,
  required String label,
  String? hint,
  String initialName = '',
  String? countLabel,
  String? countHelp,
  int initialCount = 1,
  int maxCount = 1000,
}) => showDialog<({String name, int count})>(
  context: context,
  builder: (_) => _NameCountDialog(
    title: title,
    label: label,
    hint: hint,
    initialName: initialName,
    countLabel: countLabel,
    countHelp: countHelp,
    initialCount: initialCount,
    maxCount: maxCount,
  ),
);

Future<String?> askText(
  BuildContext context, {
  required String title,
  required String label,
  String? hint,
  String initial = '',
}) async => (await askNameAndCount(context, title: title, label: label, hint: hint, initialName: initial))?.name;

class _NameCountDialog extends StatefulWidget {
  const _NameCountDialog({
    required this.title,
    required this.label,
    required this.hint,
    required this.initialName,
    required this.countLabel,
    required this.countHelp,
    required this.initialCount,
    required this.maxCount,
  });

  final String title, label;
  final String? hint, countLabel, countHelp;
  final String initialName;
  final int initialCount, maxCount;

  @override
  State<_NameCountDialog> createState() => _NameCountDialogState();
}

class _NameCountDialogState extends State<_NameCountDialog> {
  late final TextEditingController _name = TextEditingController(text: widget.initialName);
  late int? _count = widget.initialCount;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  bool get _ok => _name.text.trim().isNotEmpty && _count != null && _count! >= 1;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _name,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: widget.label, hintText: widget.hint),
          onChanged: (_) => setState(() {}),
        ),
        if (widget.countLabel != null) ...[
          const SizedBox(height: 12),
          NumberField(
            label: widget.countLabel!,
            initial: '${widget.initialCount}',
            parse: (s) {
              final p = parseCount(s, max: widget.maxCount);
              return p.value == 0 ? const Parsed.bad('Must be at least 1.') : p;
            },
            onChanged: (v) => setState(() => _count = v),
          ),
          if (widget.countHelp != null) ...[const SizedBox(height: 6), Text(widget.countHelp!)],
        ],
      ],
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      TextButton(
        onPressed: _ok ? () => Navigator.pop(context, (name: _name.text.trim(), count: _count!)) : null,
        child: const Text('OK'),
      ),
    ],
  );
}

/// Asks before something that cannot be undone. Says what will be lost.
Future<bool> confirm(BuildContext context, String title, String body, String action) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(action)),
        ],
      ),
    ) ??
    false;
