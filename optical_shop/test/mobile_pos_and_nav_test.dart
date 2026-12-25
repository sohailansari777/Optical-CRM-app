import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:optical_shop/app/app_shell.dart';
import 'package:optical_shop/features/pos_sales/new_sale_modal.dart';

void main() {
  testWidgets('NewSaleModal on 360px phone gives full-width inputs and usable lens power cells', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: NewSaleModal(onOrderCreated: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Stacked customer & billing inputs on phone should be generous width (not squeezed side-by-side)
    final nameField = find.widgetWithText(TextFormField, 'Customer Name *');
    final phoneField = find.widgetWithText(TextFormField, 'Phone Number (Optional)');
    final totalField = find.widgetWithText(TextFormField, 'Total Cost (₹) *');
    final advanceField = find.widgetWithText(TextFormField, 'Advance Paid (₹)');

    expect(tester.getSize(nameField).width, greaterThan(260));
    expect(tester.getSize(phoneField).width, greaterThan(260));
    expect(tester.getSize(totalField).width, greaterThan(260));
    expect(tester.getSize(advanceField).width, greaterThan(260));

    // Mobile stacked RE / LE Eye Prescription cards exist
    expect(find.text('RE — Right Eye'), findsOneWidget);
    expect(find.text('LE — Left Eye'), findsOneWidget);

    // Every Rx input field (SPH, CYL, Axis, Vision, ADD) must be wide enough to type comfortably
    final allFormFields = find.byType(TextFormField);
    final fieldCount = tester.widgetList(allFormFields).length;
    for (int i = 0; i < fieldCount; i++) {
      final size = tester.getSize(allFormFields.at(i));
      expect(size.width, greaterThanOrEqualTo(48), reason: 'TextFormField #$i was too narrow (${size.width}px) on 360px phone');
    }
  });

  testWidgets('AppShell mobile bottom bar replaces More with Settings', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: AppShell(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final bottomNav = find.byType(BottomNavigationBar);
    expect(bottomNav, findsOneWidget);
    expect(find.descendant(of: bottomNav, matching: find.text('More')), findsNothing);
    expect(find.descendant(of: bottomNav, matching: find.text('Settings')), findsOneWidget);
    expect(find.descendant(of: bottomNav, matching: find.byIcon(Icons.settings_rounded)), findsOneWidget);

    // Tapping bottom Settings navigates directly to Settings screen
    await tester.tap(find.descendant(of: bottomNav, matching: find.text('Settings')));
    await tester.pumpAndSettle();
    expect(find.text('1. SHOP BRANDING & LOGO CONFIGURATION'), findsOneWidget);
  });
}
