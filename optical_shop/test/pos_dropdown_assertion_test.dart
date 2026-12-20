import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:optical_shop/features/pos_sales/new_sale_modal.dart';
import 'package:optical_shop/data/models/order_model.dart';

void main() {
  group('POS NewSaleModal Dropdown Value Uniqueness & Assertion Tests', () {
    testWidgets('NewSaleModal renders without DropdownButton assertion error', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final container = ProviderContainer();

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: NewSaleModal(
                onOrderCreated: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Ensure modal loaded without any assertion errors
      expect(find.text('New POS Billing Wizard'), findsOneWidget);
      expect(find.text('3. LENS PRODUCT (OPTIONAL)'), findsOneWidget);

      // Verify the lens options dropdown field is removed as requested
      final lensDropdown = find.byWidgetPredicate(
        (w) => w is DropdownButtonFormField<LensProductOption>,
      );
      expect(lensDropdown, findsNothing);

      // Verify clean optional text field for Lens Name is present
      expect(find.text('Lens Name (Optional)'), findsOneWidget);

      // Verify remaining dropdowns (such as Payment Method) render without any DropdownButton assertion errors
      final paymentDropdown = find.byWidgetPredicate(
        (w) => w is DropdownButtonFormField<PaymentMethod>,
      );
      expect(paymentDropdown, findsOneWidget);
    });

    test('LensProductOption implements equality and hashcode based on id', () {
      const opt1 = LensProductOption(
        id: 'lens_prog_160',
        name: 'Progressive Blue Block Lens 1.60',
        price: 3500.0,
      );
      const opt2 = LensProductOption(
        id: 'lens_prog_160',
        name: 'Progressive Blue Block Lens 1.60 (Updated)',
        price: 3600.0,
      );
      const opt3 = LensProductOption(
        id: 'lens_blue_156',
        name: 'Blue Cut Hydrophobic Single Vision 1.56',
        price: 2200.0,
      );

      expect(opt1 == opt2, isTrue);
      expect(opt1 == opt3, isFalse);
      expect(opt1.hashCode, opt2.hashCode);
    });
  });
}
