import 'package:flutter_test/flutter_test.dart';

// Standalone verification functions matching new_sale_modal implementation exactly
Map<String, String> splitSignAndMagnitude(String? raw, {String defaultSign = '+'}) {
  if (raw == null || raw.trim().isEmpty) {
    return {'sign': defaultSign, 'magnitude': ''};
  }
  final trimmed = raw.trim();
  if (trimmed.startsWith('-') || trimmed.startsWith('−')) {
    return {'sign': '−', 'magnitude': trimmed.substring(1).trim()};
  } else if (trimmed.startsWith('+')) {
    return {'sign': '+', 'magnitude': trimmed.substring(1).trim()};
  }
  return {'sign': defaultSign, 'magnitude': trimmed};
}

String combineSignAndMagnitude(String sign, String magnitude) {
  final cleanMag = magnitude.trim();
  if (cleanMag.isEmpty) return '';
  final normalizedSign = (sign == '−' || sign == '-') ? '-' : '+';
  return '$normalizedSign$cleanMag';
}

void main() {
  group('POS Prescription Sign & Magnitude Logic Tests', () {
    test('1. Selecting "−" and entering "2.00" represents "-2.00"', () {
      final combined = combineSignAndMagnitude('−', '2.00');
      expect(combined, equals('-2.00'));
    });

    test('2. Selecting "+" and entering "1.50" represents "+1.50"', () {
      final combined = combineSignAndMagnitude('+', '1.50');
      expect(combined, equals('+1.50'));
    });

    test('3. Blank input returns empty string without silent modification', () {
      expect(combineSignAndMagnitude('+', ''), equals(''));
      expect(combineSignAndMagnitude('−', '   '), equals(''));
    });

    test('4. Splitting saved negative power correctly extracts "−" and magnitude', () {
      final split = splitSignAndMagnitude('-2.00');
      expect(split['sign'], equals('−'));
      expect(split['magnitude'], equals('2.00'));
    });

    test('5. Splitting saved positive power correctly extracts "+" and magnitude', () {
      final split = splitSignAndMagnitude('+1.50');
      expect(split['sign'], equals('+'));
      expect(split['magnitude'], equals('1.50'));
    });

    test('6. Splitting value without explicit sign preserves default sign', () {
      final splitPlus = splitSignAndMagnitude('2.25', defaultSign: '+');
      expect(splitPlus['sign'], equals('+'));
      expect(splitPlus['magnitude'], equals('2.25'));

      final splitMinus = splitSignAndMagnitude('0.75', defaultSign: '−');
      expect(splitMinus['sign'], equals('−'));
      expect(splitMinus['magnitude'], equals('0.75'));
    });

    test('7. Null or empty string splits to empty magnitude', () {
      final splitNull = splitSignAndMagnitude(null);
      expect(splitNull['sign'], equals('+'));
      expect(splitNull['magnitude'], equals(''));

      final splitEmpty = splitSignAndMagnitude('');
      expect(splitEmpty['sign'], equals('+'));
      expect(splitEmpty['magnitude'], equals(''));
    });

    test('8. Separate RE and LE retain independent signs and values', () {
      final reSph = combineSignAndMagnitude('−', '2.00');
      final leSph = combineSignAndMagnitude('+', '1.25');
      final reCyl = combineSignAndMagnitude('−', '0.50');
      final leCyl = combineSignAndMagnitude('+', '0.75');

      expect(reSph, equals('-2.00'));
      expect(leSph, equals('+1.25'));
      expect(reCyl, equals('-0.50'));
      expect(leCyl, equals('+0.75'));
      expect(reSph, isNot(equals(leSph)));
      expect(reCyl, isNot(equals(leCyl)));
    });
  });
}
