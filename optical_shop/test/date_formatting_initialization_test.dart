import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:optical_shop/core/utils/regional_formatter.dart';

void main() {
  group('Regional Date Formatting & LocaleData Initialization Tests', () {
    setUpAll(() async {
      await initializeDateFormatting('en_IN', null);
    });

    test('initializeDateFormatting initializes en_IN locale data without throwing', () async {
      expect(() async => await initializeDateFormatting('en_IN', null), returnsNormally);
    });

    test('RegionalFormatter.formatDate formats live present date into Indian standard format', () {
      final now = DateTime.now();
      final formatted = RegionalFormatter.formatDate(now);

      expect(formatted, contains(now.day.toString().padLeft(2, '0')));
      expect(formatted, contains(now.year.toString()));
      expect(formatted.isNotEmpty, isTrue);
    });

    test('RegionalFormatter.formatShortDate formats live present date into dd/MM/yyyy', () {
      final now = DateTime.now();
      final formatted = RegionalFormatter.formatShortDate(now);
      final expectedShort = '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}';

      expect(formatted, equals(expectedShort));
    });

    test('RegionalFormatter.formatDateTime formats live present date and time dynamically', () {
      final now = DateTime.now();
      final formatted = RegionalFormatter.formatDateTime(now);

      expect(formatted, contains(now.year.toString()));
      expect(formatted, contains(now.day.toString().padLeft(2, '0')));
      final isPm = now.hour >= 12;
      expect(formatted.toLowerCase(), contains(isPm ? 'pm' : 'am'));
    });

    test('RegionalFormatter.ensureInitialized is idempotent and safe to call multiple times', () async {
      await expectLater(RegionalFormatter.ensureInitialized(), completes);
      await expectLater(RegionalFormatter.ensureInitialized(), completes);
    });
  });
}
