import 'package:flutter_test/flutter_test.dart';
import 'package:timestudy/domain/numbers.dart';

void main() {
  group('a typed reading (misleading way 6: a time read wrongly)', () {
    test('seconds with up to three decimals', () {
      expect(parseReading('12.5').value, 12500);
      expect(parseReading('12.50').value, 12500);
      expect(parseReading('0.85').value, 850);
      expect(parseReading(' 7 ').value, 7000);
      expect(parseReading('0.001').value, 1);
    });

    test('minutes:seconds', () {
      expect(parseReading('1:05.3').value, 65300);
      expect(parseReading('0:59.999').value, 59999);
      expect(parseReading('10:00').value, 600000);
    });

    test('a minutes:seconds that could be misread is refused', () {
      expect(parseReading('1:5').error, contains('two digits'));
      expect(parseReading('1:65').error, contains('00 to 59.999'));
      expect(parseReading('1:2:3').error, isNotNull);
      expect(parseReading(':30').error, isNotNull);
    });

    test('a decimal comma is refused, never read as ten times the time', () {
      final r = parseReading('12,5');
      expect(r.value, isNull);
      expect(r.error, contains('"12,5"'));
      expect(r.error, contains('Commas only separate thousands'));
      expect(parseReading('1:05,3').error, contains('comma'));
    });

    test('a comma after the colon never drops the minutes', () {
      // Was read as 0.5 s and 0 s: the minutes were thrown away.
      for (final s in ['5:0,000.5', '5:00,000', '1:1,000']) {
        expect(parseReading(s).value, isNull, reason: s);
        expect(parseReading(s).error, contains('"$s"'), reason: s);
      }
    });

    test('zero, negative, too many decimals and over an hour are refused', () {
      expect(parseReading('0').error, contains('not a time'));
      expect(parseReading('0.000').error, contains('not a time'));
      expect(parseReading('-3').error, contains('negative'));
      expect(parseReading('1.2345').error, contains('3 decimal'));
      expect(parseReading('3600.001').error, isNotNull);
      expect(parseReading('60:00.001').error, contains('over an hour'));
      expect(parseReading('abc').error, contains('not a number'));
    });

    test('blank is not zero', () {
      expect(parseReading('').isBlank, isTrue);
      expect(parseReading('   ').isBlank, isTrue);
    });
  });

  group('counts and minutes', () {
    test('both thousands groupings are accepted', () {
      expect(parseCount('1,00,000', max: 10000000).value, 100000);
      expect(parseCount('100,000', max: 10000000).value, 100000);
      expect(parseCount('12,34,567', max: 10000000).value, 1234567);
    });

    test('a misplaced group is refused with what was typed', () {
      for (final bad in ['1,00,00', '80,50', '1,5', '10,0000']) {
        expect(parseCount(bad, max: 10000000).error, contains('"$bad"'), reason: bad);
      }
    });

    test('a count must be whole', () {
      expect(parseCount('12.5', max: 1000).error, contains('whole number'));
    });

    test('minutes become exact milliseconds', () {
      expect(parseMinutes('480').value, 28800000);
      expect(parseMinutes('7.5').value, 450000);
      expect(parseMinutes('0.001').value, 60);
      expect(fmtMin(parseMinutes('7.5').value!), '7.5 min');
      expect(fmtMin(28800000), '480 min');
    });
  });

  group('display', () {
    test('seconds round half up to the hundredth', () {
      expect(fmtSec(12345), '12.35 s');
      expect(fmtSec(12344), '12.34 s');
      expect(fmtSec(45000), '45.00 s');
      expect(fmtSec(1234567), '1,234.57 s');
      expect(fmtSecExact(12345), '12.345 s');
    });

    test('divRound is exact and rounds half up', () {
      expect(divRound(5, 2), 3);
      expect(divRound(4, 3), 1);
      expect(divRound(0, 7), 0);
      expect(divRound(9007199254740, 3), 3002399751580);
    });

    test('permille', () {
      expect(fmtPermille(648), '64.8%');
      expect(fmtPermille(1000), '100.0%');
      expect(fmtPermille(5), '0.5%');
    });
  });
}
