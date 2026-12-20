import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:optical_shop/providers/app_state_provider.dart';
import 'package:optical_shop/data/models/lens_section_model.dart';
import 'package:optical_shop/features/lenses/dynamic_lens_screen.dart';
import 'fixtures/test_seed_data.dart';

void main() {
  test('Fresh AppState has 0 lens sections and addLensSection adds 0 dummy rows', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(appStateProvider).lensSections, isEmpty);

    final notifier = container.read(appStateProvider.notifier);
    expect(notifier.addLensSection('Custom Box 1'), isTrue);

    final sections = container.read(appStateProvider).lensSections;
    expect(sections.length, 1);
    expect(sections.first.name, 'Custom Box 1');
    expect(sections.first.rows, isEmpty);
  });

  group('Lens Stock Column Management & Deletion Unit Tests', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer(
        overrides: [
          appStateProvider.overrideWith(TestSeedAppStateNotifier.new),
        ],
      );
    });

    tearDown(() {
      container.dispose();
    });

    test('Initializes with 5 dynamic lens sections', () {
      final state = container.read(appStateProvider);
      expect(state.lensSections.length, 5);
      final sectionNames = state.lensSections.map((s) => s.name).toList();
      expect(sectionNames, contains('Blue Block Blue'));
      expect(sectionNames, contains('Blue Block Green'));
      expect(sectionNames, contains('Progressive Hard Coat'));
      expect(sectionNames, contains('Bifocal'));
      expect(sectionNames, contains('Single Vision'));
    });

    test('Can add a new column to a section with unique ID', () {
      final notifier = container.read(appStateProvider.notifier);
      final section = container.read(appStateProvider).lensSections.first;
      final initialColCount = section.columns.length;

      final added = notifier.addLensColumn(section.sectionId, 'Coating Type', LensColumnDataType.text);
      expect(added, isTrue);

      final updatedSection = container.read(appStateProvider).lensSections.firstWhere((s) => s.sectionId == section.sectionId);
      expect(updatedSection.columns.length, initialColCount + 1);
      final addedCol = updatedSection.columns.firstWhere((c) => c.name == 'Coating Type');
      expect(addedCol.columnId, startsWith('col_'));
      expect(addedCol.type, LensColumnDataType.text);
    });

    test('Rejects duplicate column name in the same section', () {
      final notifier = container.read(appStateProvider.notifier);
      final section = container.read(appStateProvider).lensSections.first;
      final initialColCount = section.columns.length;

      // 'SPH' already exists in Blue Block Blue
      final added = notifier.addLensColumn(section.sectionId, 'SPH', LensColumnDataType.text);
      expect(added, isFalse);

      final updatedSection = container.read(appStateProvider).lensSections.firstWhere((s) => s.sectionId == section.sectionId);
      expect(updatedSection.columns.length, initialColCount);
    });

    test('Can rename an existing column', () {
      final notifier = container.read(appStateProvider.notifier);
      final section = container.read(appStateProvider).lensSections.first;

      final success = notifier.renameLensColumn(section.sectionId, 'col_bb_sph', 'Sphere (SPH)');
      expect(success, isTrue);

      final updatedSection = container.read(appStateProvider).lensSections.firstWhere((s) => s.sectionId == section.sectionId);
      final renamedCol = updatedSection.columns.firstWhere((c) => c.columnId == 'col_bb_sph');
      expect(renamedCol.name, 'Sphere (SPH)');
    });

    test('Deleting a column removes only that column and purges cell data from all rows', () {
      final notifier = container.read(appStateProvider.notifier);
      final section = container.read(appStateProvider).lensSections.first;

      // Target 'col_bb_sph'
      expect(section.columns.any((c) => c.columnId == 'col_bb_sph'), isTrue);
      expect(section.rows.first.cells.containsKey('col_bb_sph'), isTrue);
      final otherColId = 'col_bb_cyl';
      expect(section.rows.first.cells.containsKey(otherColId), isTrue);

      final initialColCount = section.columns.length;

      // Execute delete
      final deleted = notifier.deleteLensColumn(section.sectionId, 'col_bb_sph');
      expect(deleted, isTrue);

      final updatedSection = container.read(appStateProvider).lensSections.firstWhere((s) => s.sectionId == section.sectionId);
      expect(updatedSection.columns.length, initialColCount - 1);
      expect(updatedSection.columns.any((c) => c.columnId == 'col_bb_sph'), isFalse);

      // Verify cell data for deleted column was removed from all rows
      for (var row in updatedSection.rows) {
        expect(row.cells.containsKey('col_bb_sph'), isFalse);
        // Verify other columns and rows remain intact
        expect(row.cells.containsKey(otherColId), isTrue);
      }
    });

    test('Required identifier column (Lens Name) cannot be deleted', () {
      final notifier = container.read(appStateProvider.notifier);
      final section = container.read(appStateProvider).lensSections.first;
      final requiredCol = section.columns.firstWhere((c) => c.required);
      expect(requiredCol.name, 'Lens Name');

      final initialColCount = section.columns.length;

      final deleted = notifier.deleteLensColumn(section.sectionId, requiredCol.columnId);
      expect(deleted, isFalse);

      final updatedSection = container.read(appStateProvider).lensSections.firstWhere((s) => s.sectionId == section.sectionId);
      expect(updatedSection.columns.length, initialColCount);
      expect(updatedSection.columns.any((c) => c.columnId == requiredCol.columnId), isTrue);
    });

    test('Can rename section and add rows', () {
      final notifier = container.read(appStateProvider.notifier);
      final section = container.read(appStateProvider).lensSections.first;

      final renamed = notifier.renameLensSection(section.sectionId, 'Box 1: Premium Blue Block');
      expect(renamed, isTrue);

      final initialRowCount = section.rows.length;
      notifier.addLensRow(section.sectionId);

      final updatedSection = container.read(appStateProvider).lensSections.firstWhere((s) => s.sectionId == section.sectionId);
      expect(updatedSection.name, 'Box 1: Premium Blue Block');
      expect(updatedSection.rows.length, initialRowCount + 1);
    });

    test('Can update cell value and delete row', () {
      final notifier = container.read(appStateProvider.notifier);
      final section = container.read(appStateProvider).lensSections.first;
      final targetRow = section.rows.first;

      notifier.updateLensCell(section.sectionId, targetRow.rowId, 'col_bb_name', 'Custom Test Lens HD');

      var updatedSection = container.read(appStateProvider).lensSections.firstWhere((s) => s.sectionId == section.sectionId);
      expect(updatedSection.rows.first.cells['col_bb_name'], 'Custom Test Lens HD');

      // Delete row
      notifier.deleteLensRow(section.sectionId, targetRow.rowId);
      updatedSection = container.read(appStateProvider).lensSections.firstWhere((s) => s.sectionId == section.sectionId);
      expect(updatedSection.rows.any((r) => r.rowId == targetRow.rowId), isFalse);
    });
  });

  group('Lens Stock UI Widget Tests for Column Deletion Confirmation', () {
    testWidgets('Header menu provides Delete Column option with confirmation dialog and cancel behavior', (tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final container = ProviderContainer(
        overrides: [
          appStateProvider.overrideWith(TestSeedAppStateNotifier.new),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: DynamicLensScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify screen rendered
      expect(find.text('Dynamic Lens Management'), findsOneWidget);
      expect(find.text('Blue Block Blue'), findsWidgets);

      // Tap on the popup menu for the 'SPH' column
      final sphText = find.text('SPH');
      expect(sphText, findsOneWidget);

      final dropdownIcons = find.byIcon(Icons.arrow_drop_down);
      expect(dropdownIcons, findsWidgets);

      // Find the dropdown icon corresponding to col_bb_sph (index 2: idx, name, sph)
      await tester.tap(dropdownIcons.at(2));
      await tester.pumpAndSettle();

      // Verify popup items: Edit / Rename, Column Settings, Delete Column
      expect(find.text('Edit / Rename'), findsOneWidget);
      expect(find.text('Column Settings'), findsOneWidget);
      expect(find.text('Delete Column'), findsOneWidget);

      // Tap Delete Column
      await tester.tap(find.text('Delete Column'));
      await tester.pumpAndSettle();

      // Verify confirmation dialog title and content
      expect(find.text('Delete Column: SPH?'), findsOneWidget);
      expect(
        find.textContaining('Deleting this column will remove its values from all rows in this section.'),
        findsOneWidget,
      );

      // 1. Cancel deletion
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // Verify SPH column is still present
      expect(find.text('SPH'), findsOneWidget);

      // 2. Open delete dialog again and confirm deletion
      await tester.tap(dropdownIcons.at(2));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Delete Column'));
      await tester.pumpAndSettle();

      expect(find.text('Delete Column: SPH?'), findsOneWidget);

      // Tap 'Delete Column' confirmation button
      final confirmDeleteBtn = find.widgetWithText(ElevatedButton, 'Delete Column');
      await tester.tap(confirmDeleteBtn);
      await tester.pumpAndSettle();

      // Verify SPH column is no longer displayed in the DataTable!
      expect(find.text('SPH'), findsNothing);
      expect(find.text('Column "SPH" deleted successfully.'), findsOneWidget);
    });

    testWidgets('Deleting an inventory-linked stock column warns user of stock tracking impact', (tester) async {
      tester.view.physicalSize = const Size(2560, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final container = ProviderContainer(
        overrides: [
          appStateProvider.overrideWith(TestSeedAppStateNotifier.new),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: DynamicLensScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Look for 'Stock Quantity' column header
      final stockHeader = find.text('Stock Quantity');
      expect(stockHeader, findsOneWidget);

      // Tap popup menu for Stock Quantity
      final dropdownIcons = find.byIcon(Icons.arrow_drop_down);
      // Stock Quantity is the last column with dropdown in Blue Block Blue (index 7)
      await tester.tap(dropdownIcons.at(7));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Delete Column'));
      await tester.pumpAndSettle();

      // Verify confirmation dialog has inventory-specific warning banner
      expect(find.text('Delete Column: Stock Quantity?'), findsOneWidget);
      expect(find.textContaining('Warning: This column is linked to optical inventory management.'), findsOneWidget);

      // Cancel preserves the stock column
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.text('Stock Quantity'), findsOneWidget);
    });
  });
}
