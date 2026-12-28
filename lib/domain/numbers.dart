/// Reading and writing the numbers a time study is made of.
///
/// Every time in this app is an `int` of milliseconds and every quantity a
/// whole number of units. Nothing is ever a `double`, so 0.1 s + 0.2 s is
/// exactly 0.3 s and a verdict never flips on a binary rounding error.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

/// The result of reading one typed field.
///
/// A blank field is [isBlank], "not entered", which is never the same as zero.
/// A field that cannot be read has an [error] that quotes what was typed.
class Parsed {
  const Parsed._(this.value, this.error);

  const Parsed.blank() : this._(null, null);
  const Parsed.ok(int v) : this._(v, null);
  const Parsed.bad(String e) : this._(null, e);

  final int? value;
  final String? error;

  bool get isBlank => value == null && error == null;
  bool get isOk => value != null;
}

final RegExp _indianGroups = RegExp(r'^\d{1,2}(,\d{2})*,\d{3}$');
final RegExp _westernGroups = RegExp(r'^\d{1,3}(,\d{3})+$');
final RegExp _digits = RegExp(r'^\d+$');

/// Reads [input] as a non-negative number with at most [scale] decimals and
/// returns it times 10^[scale].
///
/// A comma is accepted only as a well-formed thousands separator, Indian
/// (`1,00,000`) or international (`100,000`). Anything else (`12,5`, `1,00,00`)
/// is refused: dropping the comma would read a decimal comma as a number ten
/// or a hundred times too big.
Parsed parseFixed(String input, int scale, {required int max}) {
  final s = input.trim();
  if (s.isEmpty) return const Parsed.blank();
  if (s.startsWith('-')) return Parsed.bad('"$input" is negative.');

  final parts = s.split('.');
  if (parts.length > 2) return Parsed.bad('"$input" has more than one point.');
  final whole = parts[0];
  final frac = parts.length == 2 ? parts[1] : '';
  if (whole.isEmpty) return Parsed.bad('Write "$input" with a 0 in front, like 0$s.');
  if (parts.length == 2 && frac.isEmpty) return Parsed.bad('"$input" ends in a point.');

  var wholeDigits = whole;
  if (whole.contains(',')) {
    if (!_indianGroups.hasMatch(whole) && !_westernGroups.hasMatch(whole)) {
      return Parsed.bad(
        'Cannot read the comma in "$input". Commas only separate thousands '
        '(1,00,000 or 100,000). For a part, use a point: 12.5',
      );
    }
    wholeDigits = whole.replaceAll(',', '');
  }
  if (!_digits.hasMatch(wholeDigits) || (frac.isNotEmpty && !_digits.hasMatch(frac))) {
    return Parsed.bad('"$input" is not a number.');
  }
  if (frac.length > scale) {
    return Parsed.bad(
      scale == 0 ? '"$input" must be a whole number.' : '"$input" has more than $scale decimal places.',
    );
  }
  if (wholeDigits.length > 12) return Parsed.bad('"$input" is too large.');
  final v = int.parse(wholeDigits) * pow10(scale) + (scale == 0 ? 0 : int.parse(frac.padRight(scale, '0')));
  if (v > max) return Parsed.bad('"$input" is too large for this field.');
  return Parsed.ok(v);
}

/// The longest single element reading accepted: one hour.
const int maxReadingMs = 3600000;

/// Reads one stopwatch reading typed in seconds: `12.5`, `12.50`, `0.85`, or
/// minutes and seconds as `1:05.3` (= 65.3 s).
///
/// Zero is refused (a reading of nothing is a slip, not a time), and so is a
/// time with more than three decimals or a seconds part of 60 or more.
Parsed parseReading(String input) {
  final s = input.trim();
  if (s.isEmpty) return const Parsed.blank();
  int ms;
  if (s.contains(':')) {
    final p = s.split(':');
    if (p.length != 2 || !_digits.hasMatch(p[0])) {
      return Parsed.bad('Cannot read "$input". Write seconds (65.3) or minutes:seconds (1:05.3).');
    }
    // Never hand the seconds part on alone: that dropped the minutes ("5:0,000.5" read as 0.5 s).
    if (p[1].contains(',')) return Parsed.bad('Cannot read the comma in "$input". Write it like 1:05.3.');
    final sec = p[1].split('.');
    if (sec[0].length != 2) {
      return Parsed.bad('Cannot read "$input". After the colon write two digits of seconds, like 1:05.3.');
    }
    final secMs = parseFixed(p[1], 3, max: 59999);
    if (secMs.error != null) {
      return Parsed.bad('The seconds in "$input" must be 00 to 59.999.');
    }
    if (p[0].length > 3) return Parsed.bad('"$input" is too large.');
    ms = int.parse(p[0]) * 60000 + secMs.value!;
  } else {
    final r = parseFixed(s, 3, max: maxReadingMs);
    if (!r.isOk) return r;
    ms = r.value!;
  }
  if (ms == 0) return Parsed.bad('A reading of 0 is not a time. Leave it out instead.');
  if (ms > maxReadingMs) return Parsed.bad('"$input" is over an hour, which is too long for one element.');
  return Parsed.ok(ms);
}

/// Reads a length of time typed in minutes (up to 3 decimals) and returns
/// milliseconds. 1 minute = 60,000 ms, so the conversion is exact.
Parsed parseMinutes(String input, {int maxMinutes = 44640}) {
  final r = parseFixed(input, 3, max: maxMinutes * 1000);
  return r.isOk ? Parsed.ok(r.value! * 60) : r;
}

/// Reads a whole number of units (demand, operators).
Parsed parseCount(String input, {required int max}) => parseFixed(input, 0, max: max);

int pow10(int n) {
  var r = 1;
  for (var i = 0; i < n; i++) {
    r *= 10;
  }
  return r;
}

/// `a / b` rounded half up, for non-negative [a] and positive [b], exactly.
int divRound(int a, int b) => ((BigInt.from(a) * BigInt.two + BigInt.from(b)) ~/ (BigInt.from(b) * BigInt.two)).toInt();

/// Groups digits in the international style: `1234567` → `1,234,567`.
/// A time study is read the same way in both markets this tool serves.
String groupDigits(int v) {
  final s = v.abs().toString();
  final out = StringBuffer(v < 0 ? '−' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
    out.write(s[i]);
  }
  return out.toString();
}

/// Milliseconds as seconds with two decimals, rounded half up: 12345 → `12.35 s`.
String fmtSec(int ms) {
  final cs = divRound(ms, 10);
  return '${groupDigits(cs ~/ 100)}.${(cs % 100).toString().padLeft(2, '0')} s';
}

/// Milliseconds as seconds with three decimals, for a reading as recorded.
String fmtSecExact(int ms) => '${groupDigits(ms ~/ 1000)}.${(ms % 1000).toString().padLeft(3, '0')} s';

/// Milliseconds as minutes, trimmed: 27,000,000 → `450 min`, 90,000 → `1.5 min`.
String fmtMin(int ms) {
  final thousandths = ms ~/ 60; // exact for anything typed through parseMinutes
  final whole = groupDigits(thousandths ~/ 1000);
  final frac = (thousandths % 1000).toString().padLeft(3, '0').replaceFirst(RegExp(r'0+$'), '');
  return frac.isEmpty ? '$whole min' : '$whole.$frac min';
}

/// A share in tenths of a percent (1000 = 100%) as `87.4%`. The caller has
/// already rounded it in whichever direction is the safe one.
String fmtPermille(int pm) => '${pm ~/ 10}.${pm % 10}%';
