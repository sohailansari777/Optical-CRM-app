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

    test('Lens Name column can be deleted while keeping at least one column in section', () {
      final notifier = container.read(appStateProvider.notifier);
      final section = container.read(appStateProvider).lensSections.first;
      final lensNameCol = section.columns.firstWhere((c) => c.name == 'Lens Name');
      final initialColCount = section.columns.length;

      // Deleting Lens Name succeeds when other columns remain
      final deleted = notifier.deleteLensColumn(section.sectionId, lensNameCol.columnId);
      expect(deleted, isTrue);

      var updatedSection = container.read(appStateProvider).lensSections.firstWhere((s) => s.sectionId == section.sectionId);
      expect(updatedSection.columns.length, initialColCount - 1);
      expect(updatedSection.columns.any((c) => c.columnId == lensNameCol.columnId), isFalse);

      // Keep deleting until only 1 column remains; deleting the last column is prevented
      while (updatedSection.columns.length > 1) {
        final col = updatedSection.columns.last;
        expect(notifier.deleteLensColumn(section.sectionId, col.columnId), isTrue);
        updatedSection = container.read(appStateProvider).lensSections.firstWhere((s) => s.sectionId == section.sectionId);
      }
      expect(updatedSection.columns.length, 1);
      expect(notifier.deleteLensColumn(section.sectionId, updatedSection.columns.first.columnId), isFalse);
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

      // Tap on the popup menu for the 'SPH' column in DataTable
      final tableFinder = find.byType(DataTable);
      final sphText = find.descendant(of: tableFinder, matching: find.text('SPH'));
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

      // Verify SPH column is still present in DataTable
      expect(find.descendant(of: tableFinder, matching: find.text('SPH')), findsOneWidget);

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
      expect(find.descendant(of: tableFinder, matching: find.text('SPH')), findsNothing);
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

    testWidgets('Shows red out-of-stock count badge on box tabs and green dot for stocked boxes', (tester) async {
      tester.view.physicalSize = const Size(2560, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final container = ProviderContainer(
        overrides: [
          appStateProvider.overrideWith(
            () => _BadgeLensAppStateNotifier([
              LensSectionModel(
                sectionId: 'box_a',
                shopId: 'shop_1',
                name: 'Box A',
                columns: [
                  LensColumnModel(columnId: 'c_name', name: 'Lens Name', type: LensColumnDataType.text, required: true),
                  LensColumnModel(columnId: 'c_qty', name: 'Qty', type: LensColumnDataType.number),
                ],
                rows: [
                  LensRowModel(rowId: 'r1', sectionId: 'box_a', cells: {'c_name': 'Blue Cut -1.50', 'c_qty': '0'}),
                  LensRowModel(rowId: 'r2', sectionId: 'box_a', cells: {'c_name': 'Blue Cut -2.00', 'c_qty': '0'}),
                  LensRowModel(rowId: 'r3', sectionId: 'box_a', cells: {'c_name': 'Single Lens Half', 'c_qty': '1/2'}),
                  LensRowModel(rowId: 'r4', sectionId: 'box_a', cells: {'c_name': 'Clear -1.00', 'c_qty': '1'}),
                  LensRowModel(rowId: 'r5', sectionId: 'box_a', cells: {'c_name': 'Mixed Pair', 'c_qty': '1 + 1/2'}),
                  LensRowModel(rowId: 'r6', sectionId: 'box_a', cells: {'c_name': 'Blank Row', 'c_qty': ''}),
                ],
              ),
              LensSectionModel(
                sectionId: 'box_b',
                shopId: 'shop_1',
                name: 'Box B',
                columns: [
                  LensColumnModel(columnId: 'c_name', name: 'Lens Name', type: LensColumnDataType.text, required: true),
                  LensColumnModel(columnId: 'c_qty', name: 'Qty', type: LensColumnDataType.number),
                ],
                rows: [
                  LensRowModel(rowId: 'r7', sectionId: 'box_b', cells: {'c_name': 'Photo Gray', 'c_qty': '2'}),
                ],
              ),
            ]),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(body: DynamicLensScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Box A tab shows red badge '2' (out of stock) and amber badge '1½' (half pair)
      final tabBarFinder = find.byType(TabBar);
      expect(find.descendant(of: tabBarFinder, matching: find.text('Box A')), findsOneWidget);
      expect(find.descendant(of: tabBarFinder, matching: find.text('2')), findsOneWidget);
      expect(find.descendant(of: tabBarFinder, matching: find.text('1½')), findsOneWidget);
      expect(find.descendant(of: tabBarFinder, matching: find.text('Box B')), findsOneWidget);

      // Pair-based stock statuses: 0 = OUT OF STOCK, 1/2 = HALF PAIR (LOW), 1 & 1 + 1/2 = IN STOCK, blank = NOT SET
      expect(find.text('1 + 1/2'), findsOneWidget);
      expect(find.text('OUT OF STOCK'), findsNWidgets(2));
      expect(find.text('HALF PAIR (LOW)'), findsOneWidget);
      expect(find.text('IN STOCK'), findsNWidgets(2));
      expect(find.text('NOT SET'), findsOneWidget);

      // No direct inline +/- stepper buttons on the table grid
      expect(find.byIcon(Icons.add_rounded), findsNothing);

      // Open Edit dialog on "1 + 1/2", tap "+" twice => "2" => "2 + 1/2", then tap Update Value
      await tester.tap(find.text('1 + 1/2'));
      await tester.pumpAndSettle();
      expect(find.text('Edit Qty'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.add_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.add_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Update Value'));
      await tester.pumpAndSettle();
      expect(find.text('2 + 1/2'), findsOneWidget);

      // Cancel inside Edit modal discards draft stepper changes
      await tester.tap(find.text('1/2'));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.byIcon(Icons.remove_rounded)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('1/2'), findsOneWidget);
      expect(find.descendant(of: tabBarFinder, matching: find.text('1½')), findsOneWidget);

      // Delete row r3 ("Single Lens Half") -> shows countdown (5s) + shrinking progress bar + UNDO
      await tester.tap(find.byTooltip('Delete Row').at(2));
      await tester.pump();
      expect(find.text('Single Lens Half'), findsNothing);
      expect(find.text('Lens row deleted.'), findsOneWidget);
      expect(find.text('5s'), findsOneWidget);
      expect(find.text('UNDO'), findsOneWidget);

      final barStart = tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
      expect(barStart.value, 1.0);

      // Advance 2 seconds -> countdown drops to 3s and progress bar shrinks (~0.6)
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('3s'), findsOneWidget);
      final barMid = tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
      expect(barMid.value!, lessThan(0.65));
      expect(barMid.value!, greaterThan(0.55));

      // Tap UNDO before expiry -> row restored & SnackBar closed
      await tester.tap(find.text('UNDO'));
      await tester.pumpAndSettle();
      expect(find.text('Single Lens Half'), findsOneWidget);
      expect(find.descendant(of: tabBarFinder, matching: find.text('1½')), findsOneWidget);

      // Delete again and let full 5s timer finish -> UNDO option disappears
      await tester.tap(find.byTooltip('Delete Row').at(2));
      await tester.pump();
      expect(find.text('UNDO'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('UNDO'), findsNothing);
      expect(find.text('Single Lens Half'), findsNothing);
    });

    testWidgets('Searches specific SPH and CYL power with smart matching and cross-box jump', (tester) async {
      tester.view.physicalSize = const Size(2560, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      List<LensColumnModel> cols(String p) => [
            LensColumnModel(columnId: '${p}_name', name: 'Lens Name', type: LensColumnDataType.text, required: true),
            LensColumnModel(columnId: '${p}_sph', name: 'SPH', type: LensColumnDataType.text),
            LensColumnModel(columnId: '${p}_cyl', name: 'CYL', type: LensColumnDataType.text),
            LensColumnModel(columnId: '${p}_qty', name: 'Qty', type: LensColumnDataType.stock, isStockLinked: true),
          ];

      final container = ProviderContainer(
        overrides: [
          appStateProvider.overrideWith(
            () => _BadgeLensAppStateNotifier([
              LensSectionModel(
                sectionId: 'b1',
                shopId: 'shop_1',
                name: 'Box 1',
                columns: cols('b1'),
                rows: [
                  LensRowModel(rowId: 'r1', sectionId: 'b1', cells: {'b1_name': 'Minus 1.50 A', 'b1_sph': '-1.50', 'b1_cyl': '-0.50', 'b1_qty': '2'}),
                  LensRowModel(rowId: 'r2', sectionId: 'b1', cells: {'b1_name': 'Minus 1.50 B', 'b1_sph': '-1.50', 'b1_cyl': '0.00', 'b1_qty': '1'}),
                  LensRowModel(rowId: 'r3', sectionId: 'b1', cells: {'b1_name': 'Plus 1.50', 'b1_sph': '+1.50', 'b1_cyl': '-1.50', 'b1_qty': '3'}),
                ],
              ),
              LensSectionModel(
                sectionId: 'b2',
                shopId: 'shop_1',
                name: 'Box 2',
                columns: cols('b2'),
                rows: [
                  LensRowModel(rowId: 'r4', sectionId: 'b2', cells: {'b2_name': 'Photo -1.50', 'b2_sph': '-1.50', 'b2_cyl': '-0.50', 'b2_qty': '1/2'}),
                ],
              ),
            ]),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Scaffold(body: DynamicLensScreen())),
        ),
      );
      await tester.pumpAndSettle();

      // Enter SPH "-1.5" -> matches "-1.50" rows only (excludes +1.50 even though its CYL is -1.50!)
      await tester.enterText(find.widgetWithText(TextField, 'SPH'), '-1.5');
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pumpAndSettle();
      expect(find.text('Minus 1.50 A'), findsOneWidget);
      expect(find.text('Minus 1.50 B'), findsOneWidget);
      expect(find.text('Plus 1.50'), findsNothing);

      // Add CYL "-0.5" -> narrows to exact combo AND shows cross-box chip for Box 2
      await tester.enterText(find.widgetWithText(TextField, 'CYL'), '-0.5');
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pumpAndSettle();
      expect(find.text('Minus 1.50 A'), findsOneWidget);
      expect(find.text('Minus 1.50 B'), findsNothing);
      expect(find.text('Box 2 (1)'), findsOneWidget);

      // Tap cross-box chip to jump straight to Box 2
      await tester.tap(find.text('Box 2 (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Photo -1.50'), findsOneWidget);

      // Tap Clear resets filters
      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();
      expect(find.text('Clear'), findsNothing);
    });

    testWidgets('Searches Addition (ADD) power across boxes with smart numeric matching', (tester) async {
      tester.view.physicalSize = const Size(2560, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final cols = [
        LensColumnModel(columnId: 'p_name', name: 'Lens Name', type: LensColumnDataType.text, required: true),
        LensColumnModel(columnId: 'p_sph', name: 'SPH', type: LensColumnDataType.text),
        LensColumnModel(columnId: 'p_add', name: 'ADD', type: LensColumnDataType.text),
        LensColumnModel(columnId: 'p_qty', name: 'Qty', type: LensColumnDataType.stock, isStockLinked: true),
      ];

      final container = ProviderContainer(
        overrides: [
          appStateProvider.overrideWith(
            () => _BadgeLensAppStateNotifier([
              LensSectionModel(
                sectionId: 'prog',
                shopId: 'shop_1',
                name: 'Box Progressive',
                columns: cols,
                rows: [
                  LensRowModel(rowId: 'p1', sectionId: 'prog', cells: {'p_name': 'Prog 1.50', 'p_sph': '+1.00', 'p_add': '+1.50', 'p_qty': '2'}),
                  LensRowModel(rowId: 'p2', sectionId: 'prog', cells: {'p_name': 'Prog 2.00', 'p_sph': '+1.00', 'p_add': '+2.00', 'p_qty': '1 + 1/2'}),
                ],
              ),
            ]),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Scaffold(body: DynamicLensScreen())),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextField, 'ADD'), '2');
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pumpAndSettle();
      expect(find.text('Prog 2.00'), findsOneWidget);
      expect(find.text('Prog 1.50'), findsNothing);
    });

    testWidgets('Progressive SPH prefix search narrows results step by step (-2 -> -2.2 -> -2.25)', (tester) async {
      tester.view.physicalSize = const Size(2560, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final cols = [
        LensColumnModel(columnId: 'n', name: 'Lens Name', type: LensColumnDataType.text, required: true),
        LensColumnModel(columnId: 's', name: 'SPH', type: LensColumnDataType.text),
        LensColumnModel(columnId: 'q', name: 'Qty', type: LensColumnDataType.stock, isStockLinked: true),
      ];

      final container = ProviderContainer(
        overrides: [
          appStateProvider.overrideWith(
            () => _BadgeLensAppStateNotifier([
              LensSectionModel(
                sectionId: 'bx',
                shopId: 'shop_1',
                name: 'Box Minus',
                columns: cols,
                rows: [
                  LensRowModel(rowId: '1', sectionId: 'bx', cells: {'n': 'Power -2.00', 's': '-2.00', 'q': '2'}),
                  LensRowModel(rowId: '2', sectionId: 'bx', cells: {'n': 'Power -2.25', 's': '-2.25', 'q': '1'}),
                  LensRowModel(rowId: '3', sectionId: 'bx', cells: {'n': 'Power -2.50', 's': '-2.50', 'q': '1'}),
                  LensRowModel(rowId: '4', sectionId: 'bx', cells: {'n': 'Power +2.00', 's': '+2.00', 'q': '3'}),
                  LensRowModel(rowId: '5', sectionId: 'bx', cells: {'n': 'Power -20.00', 's': '-20.00', 'q': '1'}),
                ],
              ),
            ]),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Scaffold(body: DynamicLensScreen())),
        ),
      );
      await tester.pumpAndSettle();

      // Step 1: "-2" shows -2.00, -2.25, -2.50 (NOT +2.00 and NOT -20.00)
      await tester.enterText(find.widgetWithText(TextField, 'SPH'), '-2');
      await tester.pump(const Duration(milliseconds: 160));
      await tester.pumpAndSettle();
      expect(find.text('Power -2.00'), findsOneWidget);
      expect(find.text('Power -2.25'), findsOneWidget);
      expect(find.text('Power -2.50'), findsOneWidget);
      expect(find.text('Power +2.00'), findsNothing);
      expect(find.text('Power -20.00'), findsNothing);

      // Step 2: "-2.2" narrows to -2.25 only
      await tester.enterText(find.widgetWithText(TextField, 'SPH'), '-2.2');
      await tester.pump(const Duration(milliseconds: 160));
      await tester.pumpAndSettle();
      expect(find.text('Power -2.25'), findsOneWidget);
      expect(find.text('Power -2.00'), findsNothing);
      expect(find.text('Power -2.50'), findsNothing);

      // Step 3: "-2.25" keeps exact -2.25
      await tester.enterText(find.widgetWithText(TextField, 'SPH'), '-2.25');
      await tester.pump(const Duration(milliseconds: 160));
      await tester.pumpAndSettle();
      expect(find.text('Power -2.25'), findsOneWidget);
    });
  });
}

class _BadgeLensAppStateNotifier extends AppStateNotifier {
  _BadgeLensAppStateNotifier(this._sections);
  final List<LensSectionModel> _sections;

  @override
  AppState build() {
    return super.build().copyWith(lensSections: _sections);
  }
}
