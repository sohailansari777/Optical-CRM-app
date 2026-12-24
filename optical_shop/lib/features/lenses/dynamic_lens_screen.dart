import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/app_state_provider.dart';
import '../auth/presentation/auth_controller.dart';
import '../../data/models/lens_section_model.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../widgets/app_card.dart';
import '../../widgets/status_badge.dart';

class DynamicLensScreen extends ConsumerStatefulWidget {
  const DynamicLensScreen({super.key});

  @override
  ConsumerState<DynamicLensScreen> createState() => _DynamicLensScreenState();
}

class _DynamicLensScreenState extends ConsumerState<DynamicLensScreen> with SingleTickerProviderStateMixin {
  TabController? _tabController;
  int _activeTabIndex = 0;
  String _lensSearchQuery = '';
  String _sphSearchQuery = '';
  String _cylSearchQuery = '';
  String _addSearchQuery = '';
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _sphSearchCtrl = TextEditingController();
  final TextEditingController _cylSearchCtrl = TextEditingController();
  final TextEditingController _addSearchCtrl = TextEditingController();
  Timer? _searchDebounce;
  Timer? _pendingDeleteTimer;
  String? _pendingDeleteSectionId;

  void _onSearchInputChanged() {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 100), () {
      if (!mounted) return;
      final nextText = _searchCtrl.text;
      final nextSph = _sphSearchCtrl.text;
      final nextCyl = _cylSearchCtrl.text;
      final nextAdd = _addSearchCtrl.text;
      if (nextText == _lensSearchQuery &&
          nextSph == _sphSearchQuery &&
          nextCyl == _cylSearchQuery &&
          nextAdd == _addSearchQuery) {
        return;
      }
      setState(() {
        _lensSearchQuery = nextText;
        _sphSearchQuery = nextSph;
        _cylSearchQuery = nextCyl;
        _addSearchQuery = nextAdd;
      });
    });
  }

  static final RegExp _sphColPattern = RegExp(r'\bsph\b', caseSensitive: false);
  static final RegExp _cylColPattern = RegExp(r'\bcyl\b', caseSensitive: false);
  static final RegExp _addColPattern = RegExp(r'\b(add|addition)\b', caseSensitive: false);

  LensColumnModel? _findColumnByPattern(LensSectionModel section, RegExp pattern) {
    for (final col in section.columns) {
      if (pattern.hasMatch(col.name)) return col;
    }
    return null;
  }

  /// Normalizes a stored lens power cell into signed two-decimal form
  /// (e.g. "-2" -> "-2.00", "2.5" -> "+2.50", "PLANO" -> "+0.00").
  String _normalizeCellPower(String raw) {
    final text = raw.trim().toLowerCase().replaceAll(' ', '');
    if (text.isEmpty) return '';
    if (text == 'plano' || text == 'pl' || text == 'pln') return '+0.00';
    final parsed = double.tryParse(text);
    if (parsed != null) {
      if (parsed == 0) {
        return text.startsWith('-') ? '-0.00' : '+0.00';
      }
      final sign = parsed < 0 ? '-' : '+';
      return '$sign${parsed.abs().toStringAsFixed(2)}';
    }
    return text;
  }

  /// Normalizes a typed search prefix (keeps "-" / "+" sign; bare digits default to "+").
  String _normalizeQueryPrefix(String raw) {
    final text = raw.trim().toLowerCase().replaceAll(' ', '');
    if (text.isEmpty) return '';
    if (text == 'plano' || text == 'pl' || text == 'pln') return '+0.00';
    if (text == '-' || text == '+') return text;
    if (text.startsWith('+') || text.startsWith('-')) return text;
    return '+$text';
  }

  /// Progressive optical power prefix matcher:
  /// - "-2" matches "-2.00", "-2.25", "-2.50", "-2.75" (NOT "+2.00" or "-20.00")
  /// - "-2.2" narrows to "-2.25"
  /// - "-2.25" narrows to exact "-2.25"
  /// - "2" matches "+2.00", "+2.25", "+2.50" (NOT "-2.00")
  /// - "-" matches all minus powers; "+" matches all plus powers
  bool _matchesPowerPrefix(String normalizedCell, String normalizedQuery) {
    if (normalizedQuery.isEmpty) return true;
    if (normalizedCell.isEmpty) return false;
    if (normalizedQuery == '-' || normalizedQuery == '+') {
      return normalizedCell.startsWith(normalizedQuery);
    }
    if (!normalizedCell.startsWith(normalizedQuery)) return false;

    // Prevent "-2" from accidentally matching "-20.00" while still matching "-2", "-2.00", "-2.25", etc.
    if (!normalizedQuery.contains('.') && normalizedCell.length > normalizedQuery.length) {
      return normalizedCell[normalizedQuery.length] == '.';
    }
    return true;
  }

  bool _rowMatchesFilters(
    LensSectionModel section,
    LensRowModel row, {
    LensColumnModel? sphCol,
    LensColumnModel? cylCol,
    LensColumnModel? addCol,
    String? precomputedTextQuery,
    String? precomputedSphPrefix,
    String? precomputedCylPrefix,
    String? precomputedAddPrefix,
  }) {
    final textQuery = precomputedTextQuery ?? _lensSearchQuery.trim().toLowerCase();
    if (textQuery.isNotEmpty) {
      final matchesText = row.cells.values.any((val) => val.toLowerCase().contains(textQuery));
      if (!matchesText) return false;
    }

    final sphPrefix = precomputedSphPrefix ?? _normalizeQueryPrefix(_sphSearchQuery);
    if (sphPrefix.isNotEmpty) {
      final col = sphCol ?? _findColumnByPattern(section, _sphColPattern);
      if (col == null) return false;
      final cellVal = _normalizeCellPower(row.cells[col.columnId] ?? '');
      if (!_matchesPowerPrefix(cellVal, sphPrefix)) return false;
    }

    final cylPrefix = precomputedCylPrefix ?? _normalizeQueryPrefix(_cylSearchQuery);
    if (cylPrefix.isNotEmpty) {
      final col = cylCol ?? _findColumnByPattern(section, _cylColPattern);
      if (col == null) return false;
      final cellVal = _normalizeCellPower(row.cells[col.columnId] ?? '');
      if (!_matchesPowerPrefix(cellVal, cylPrefix)) return false;
    }

    final addPrefix = precomputedAddPrefix ?? _normalizeQueryPrefix(_addSearchQuery);
    if (addPrefix.isNotEmpty) {
      final col = addCol ?? _findColumnByPattern(section, _addColPattern);
      if (col == null) return false;
      final cellVal = _normalizeCellPower(row.cells[col.columnId] ?? '');
      if (!_matchesPowerPrefix(cellVal, addPrefix)) return false;
    }

    return true;
  }

  List<LensRowModel> _filterSectionRows(LensSectionModel section) {
    final textQuery = _lensSearchQuery.trim().toLowerCase();
    final sphPrefix = _normalizeQueryPrefix(_sphSearchQuery);
    final cylPrefix = _normalizeQueryPrefix(_cylSearchQuery);
    final addPrefix = _normalizeQueryPrefix(_addSearchQuery);
    if (textQuery.isEmpty && sphPrefix.isEmpty && cylPrefix.isEmpty && addPrefix.isEmpty) {
      return section.rows;
    }

    // Resolve columns and normalized prefixes ONCE per section instead of per row
    final sphCol = sphPrefix.isNotEmpty ? _findColumnByPattern(section, _sphColPattern) : null;
    final cylCol = cylPrefix.isNotEmpty ? _findColumnByPattern(section, _cylColPattern) : null;
    final addCol = addPrefix.isNotEmpty ? _findColumnByPattern(section, _addColPattern) : null;

    return section.rows
        .where((row) => _rowMatchesFilters(
              section,
              row,
              sphCol: sphCol,
              cylCol: cylCol,
              addCol: addCol,
              precomputedTextQuery: textQuery,
              precomputedSphPrefix: sphPrefix,
              precomputedCylPrefix: cylPrefix,
              precomputedAddPrefix: addPrefix,
            ))
        .toList();
  }

  bool get _hasActiveSearch =>
      _lensSearchQuery.trim().isNotEmpty ||
      _sphSearchQuery.trim().isNotEmpty ||
      _cylSearchQuery.trim().isNotEmpty ||
      _addSearchQuery.trim().isNotEmpty;

  void _clearSearchFilters() {
    _searchDebounce?.cancel();
    _searchCtrl.clear();
    _sphSearchCtrl.clear();
    _cylSearchCtrl.clear();
    _addSearchCtrl.clear();
    setState(() {
      _lensSearchQuery = '';
      _sphSearchQuery = '';
      _cylSearchQuery = '';
      _addSearchQuery = '';
    });
  }

  Widget _buildSearchToolbar(bool isMobile) {
    final searchField = TextField(
      controller: _searchCtrl,
      decoration: const InputDecoration(
        hintText: 'Search lens name...',
        prefixIcon: Icon(Icons.search, size: 16),
        contentPadding: EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      ),
      onChanged: (_) => _onSearchInputChanged(),
    );

    final sphField = SizedBox(
      width: isMobile ? 105 : 108,
      child: TextField(
        controller: _sphSearchCtrl,
        keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
        decoration: const InputDecoration(
          labelText: 'SPH',
          hintText: '-1.50',
          contentPadding: EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.sm),
        ),
        onChanged: (_) => _onSearchInputChanged(),
      ),
    );

    final cylField = SizedBox(
      width: isMobile ? 105 : 108,
      child: TextField(
        controller: _cylSearchCtrl,
        keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
        decoration: const InputDecoration(
          labelText: 'CYL',
          hintText: '-0.50',
          contentPadding: EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.sm),
        ),
        onChanged: (_) => _onSearchInputChanged(),
      ),
    );

    final addField = SizedBox(
      width: isMobile ? 105 : 108,
      child: TextField(
        controller: _addSearchCtrl,
        keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
        decoration: const InputDecoration(
          labelText: 'ADD',
          hintText: '+2.00',
          contentPadding: EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.sm),
        ),
        onChanged: (_) => _onSearchInputChanged(),
      ),
    );

    final clearBtn = _hasActiveSearch
        ? TextButton.icon(
            onPressed: _clearSearchFilters,
            icon: const Icon(Icons.close_rounded, size: 16),
            label: const Text('Clear'),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.danger,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            ),
          )
        : const SizedBox.shrink();

    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(width: isMobile ? double.infinity : 210, child: searchField),
        sphField,
        cylField,
        addField,
        clearBtn,
      ],
    );
  }

  static final RegExp _stockNamePattern = RegExp(
    r'\b(qty|quantity|stock|pcs|pieces|units|pair|pairs)\b',
    caseSensitive: false,
  );

  static final RegExp _mixedFractionPattern = RegExp(r'^(-?\d+)\s*(?:\+\s*|\s+)(\d+)\s*/\s*(\d+)$');
  static final RegExp _simpleFractionPattern = RegExp(r'^(-?\d+)\s*/\s*(\d+)$');

  /// Parses optical lens quantity entered in pairs (e.g. "0", "1/2", "0.5", "1", "1 + 1/2", "2 + 1/2", "1 1/2").
  /// - 0 (or <= 0) => Out of Stock
  /// - > 0 and < 1 (e.g. 1/2 or 0.5) => Low Stock (Single lens / half pair)
  /// - >= 1 => In Stock (1 or more complete pairs)
  num? _parseLensPairQty(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;

    final direct = num.tryParse(text);
    if (direct != null) return direct;

    final mixedMatch = _mixedFractionPattern.firstMatch(text);
    if (mixedMatch != null) {
      final whole = num.parse(mixedMatch.group(1)!);
      final numer = num.parse(mixedMatch.group(2)!);
      final denom = num.parse(mixedMatch.group(3)!);
      if (denom == 0) return null;
      final frac = numer / denom;
      return whole < 0 ? whole - frac : whole + frac;
    }

    final fracMatch = _simpleFractionPattern.firstMatch(text);
    if (fracMatch != null) {
      final numer = num.parse(fracMatch.group(1)!);
      final denom = num.parse(fracMatch.group(2)!);
      if (denom == 0) return null;
      return numer / denom;
    }

    return null;
  }

  /// Formats pair quantity using optical shop notation:
  /// 0 => "0", 0.5 => "1/2", 1 => "1", 1.5 => "1 + 1/2", 2.5 => "2 + 1/2".
  String _formatLensPairQty(num value) {
    final clamped = value <= 0 ? 0 : value;
    final halves = (clamped * 2).round();
    if (((clamped * 2) - halves).abs() < 0.0001) {
      final whole = halves ~/ 2;
      final hasHalf = halves.isOdd;
      if (!hasHalf) return '$whole';
      if (whole == 0) return '1/2';
      return '$whole + 1/2';
    }
    return clamped.toString();
  }

  void _flushPendingDelete() {
    if (_pendingDeleteTimer?.isActive ?? false) {
      _pendingDeleteTimer!.cancel();
      final sectionId = _pendingDeleteSectionId;
      if (sectionId != null) {
        ref.read(appStateProvider.notifier).syncLensSectionToBackend(
              sectionId,
              ref.read(apiClientProvider),
            );
      }
    }
    _pendingDeleteTimer = null;
    _pendingDeleteSectionId = null;
  }

  void _deleteRowWithUndo(LensSectionModel section, LensRowModel row) {
    _flushPendingDelete();

    final deletedIndex = section.rows.indexWhere((r) => r.rowId == row.rowId);
    final notifier = ref.read(appStateProvider.notifier);
    final apiClient = ref.read(apiClientProvider);

    // Delete locally right away; delay backend sync for 5s so Undo cancels cleanly
    notifier.deleteLensRow(section.sectionId, row.rowId);

    _pendingDeleteSectionId = section.sectionId;
    _pendingDeleteTimer = Timer(const Duration(seconds: 5), () {
      _pendingDeleteTimer = null;
      _pendingDeleteSectionId = null;
      if (!mounted) return;
      notifier.syncLensSectionToBackend(section.sectionId, apiClient);
    });

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 5),
        padding: EdgeInsets.zero,
        behavior: SnackBarBehavior.floating,
        content: _UndoCountdownContent(
          duration: const Duration(seconds: 5),
          message: 'Lens row deleted.',
          onUndo: () {
            _pendingDeleteTimer?.cancel();
            _pendingDeleteTimer = null;
            _pendingDeleteSectionId = null;
            messenger.hideCurrentSnackBar();
            notifier.restoreLensRow(
              section.sectionId,
              row,
              index: deletedIndex >= 0 ? deletedIndex : null,
            );
          },
          onExpired: () {
            if (!mounted) return;
            messenger.hideCurrentSnackBar();
          },
        ),
      ),
    );
  }

  bool _isStockColumn(LensColumnModel col) {
    return col.isStockLinked ||
        col.type == LensColumnDataType.stock ||
        _stockNamePattern.hasMatch(col.name);
  }

  LensColumnModel? _findStockColumn(LensSectionModel section) {
    for (final col in section.columns) {
      if (col.isStockLinked || col.type == LensColumnDataType.stock) {
        return col;
      }
    }
    for (final col in section.columns) {
      if (_stockNamePattern.hasMatch(col.name)) {
        return col;
      }
    }
    return null;
  }

  ({int outCount, int halfPairCount}) _countStockAlerts(LensSectionModel section) {
    final stockCol = _findStockColumn(section);
    if (stockCol == null) return (outCount: 0, halfPairCount: 0);
    int outCount = 0;
    int halfPairCount = 0;
    for (final row in section.rows) {
      final value = _parseLensPairQty(row.cells[stockCol.columnId] ?? '');
      if (value == null) continue;
      if (value <= 0) {
        outCount++;
      } else if (value < 1) {
        halfPairCount++;
      }
    }
    return (outCount: outCount, halfPairCount: halfPairCount);
  }

  Tab _buildSectionTab(LensSectionModel sec) {
    final alerts = _countStockAlerts(sec);
    final hasStockCol = _findStockColumn(sec) != null;
    return Tab(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(sec.name),
          if (alerts.outCount > 0) ...[
            const SizedBox(width: 6),
            Tooltip(
              message: '${alerts.outCount} out of stock (0 pair)',
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: AppColors.danger,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${alerts.outCount}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
          if (alerts.halfPairCount > 0) ...[
            const SizedBox(width: 4),
            Tooltip(
              message: '${alerts.halfPairCount} half pair (single lens)',
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: AppColors.warning,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${alerts.halfPairCount}½',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
          if (alerts.outCount == 0 && alerts.halfPairCount == 0 && hasStockCol && sec.rows.isNotEmpty) ...[
            const SizedBox(width: 6),
            Container(
              width: 7,
              height: 7,
              decoration: const BoxDecoration(
                color: AppColors.success,
                shape: BoxShape.circle,
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _initTabController();
  }

  void _initTabController() {
    final sections = ref.read(appStateProvider).lensSections;
    _tabController?.dispose();
    final initial = _activeTabIndex < sections.length ? _activeTabIndex : 0;
    _tabController = TabController(length: sections.isNotEmpty ? sections.length : 1, vsync: this, initialIndex: initial);
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _flushPendingDelete();
    _searchCtrl.dispose();
    _sphSearchCtrl.dispose();
    _cylSearchCtrl.dispose();
    _addSearchCtrl.dispose();
    _tabController?.dispose();
    super.dispose();
  }

  void _createNewSectionDialog() {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceElevated,
        shape: RoundedRectangleBorder(borderRadius: AppSpacing.borderRadiusMd),
        title: const Text('Create New Lens Section / Box', style: TextStyle(color: AppColors.primaryText, fontSize: 18, fontWeight: FontWeight.bold)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Section Name',
            hintText: 'e.g. Box 6: Anti-Reflective Blue Cut',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              final name = ctrl.text.trim();
              if (name.isNotEmpty) {
                final success = ref.read(appStateProvider.notifier).addLensSection(
                  name,
                  apiClient: ref.read(apiClientProvider),
                );
                Navigator.pop(ctx);
                if (success) {
                  final sections = ref.read(appStateProvider).lensSections;
                  setState(() {
                    _activeTabIndex = sections.length - 1;
                    _initTabController();
                  });
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Lens Section "$name" created successfully!')),
                  );
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Section "$name" already exists.')),
                  );
                }
              }
            },
            child: const Text('Create Section'),
          ),
        ],
      ),
    );
  }

  void _renameSectionDialog(String sectionId, String currentName) {
    final ctrl = TextEditingController(text: currentName);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceElevated,
        shape: RoundedRectangleBorder(borderRadius: AppSpacing.borderRadiusMd),
        title: const Text('Rename Lens Section', style: TextStyle(color: AppColors.primaryText, fontSize: 18, fontWeight: FontWeight.bold)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Section Name'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              final name = ctrl.text.trim();
              if (name.isNotEmpty) {
                ref.read(appStateProvider.notifier).renameLensSection(
                  sectionId,
                  name,
                  apiClient: ref.read(apiClientProvider),
                );
                Navigator.pop(ctx);
                setState(() => _initTabController());
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Section renamed to "$name"')),
                );
              }
            },
            child: const Text('Save Name'),
          ),
        ],
      ),
    );
  }

  void _confirmDeleteSectionDialog(String sectionId, String sectionName) {
    final sections = ref.read(appStateProvider).lensSections;
    if (sections.length <= 1) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.surfaceElevated,
          title: const Text('Cannot Delete Section', style: TextStyle(color: AppColors.primaryText)),
          content: const Text('At least one lens section must remain in the catalog.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
          ],
        ),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceElevated,
        shape: RoundedRectangleBorder(borderRadius: AppSpacing.borderRadiusMd),
        title: Text('Delete Section: $sectionName?', style: const TextStyle(color: AppColors.primaryText, fontSize: 18, fontWeight: FontWeight.bold)),
        content: const Text(
          'Deleting this section will permanently remove all rows and columns in this section spreadsheet. This action cannot be undone.',
          style: TextStyle(color: AppColors.secondaryText, fontSize: 13),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger, foregroundColor: Colors.white),
            onPressed: () {
              ref.read(appStateProvider.notifier).deleteLensSection(
                sectionId,
                apiClient: ref.read(apiClientProvider),
              );
              Navigator.pop(ctx);
              setState(() {
                _activeTabIndex = 0;
                _initTabController();
              });
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Section "$sectionName" deleted.')),
              );
            },
            child: const Text('Delete Section'),
          ),
        ],
      ),
    );
  }

  void _addColumnDialog(String sectionId) {
    final nameCtrl = TextEditingController();
    LensColumnDataType selectedType = LensColumnDataType.text;
    bool isStockLinked = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          backgroundColor: AppColors.surfaceElevated,
          shape: RoundedRectangleBorder(borderRadius: AppSpacing.borderRadiusMd),
          title: const Text('Add Custom Column to Section', style: TextStyle(color: AppColors.primaryText, fontSize: 18, fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: nameCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'Column Title (e.g. Coating, Index, Price)'),
                ),
                const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<LensColumnDataType>(
                  initialValue: selectedType,
                  dropdownColor: AppColors.surfaceElevated,
                  decoration: const InputDecoration(labelText: 'Column Data Type'),
                  items: LensColumnDataType.values.map((t) {
                    return DropdownMenuItem(
                      value: t,
                      child: Text(t.name.toUpperCase()),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setModalState(() {
                        selectedType = val;
                        if (val == LensColumnDataType.stock) {
                          isStockLinked = true;
                        }
                      });
                    }
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Link to Central Inventory', style: TextStyle(fontSize: 13, color: AppColors.primaryText)),
                  subtitle: const Text('Tracks stock levels and low-stock badge indicators', style: TextStyle(fontSize: 11, color: AppColors.secondaryText)),
                  value: isStockLinked,
                  activeColor: AppColors.accent,
                  onChanged: (val) {
                    setModalState(() => isStockLinked = val ?? false);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                final name = nameCtrl.text.trim();
                if (name.isNotEmpty) {
                  final success = ref.read(appStateProvider.notifier).addLensColumn(sectionId, name, selectedType);
                  Navigator.pop(ctx);
                  if (success) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Column "$name" added successfully!')),
                    );
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('A column named "$name" already exists in this section.')),
                    );
                  }
                }
              },
              child: const Text('Add Column'),
            ),
          ],
        ),
      ),
    );
  }

  void _renameColumnDialog(String sectionId, String columnId, String currentName) {
    final ctrl = TextEditingController(text: currentName);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceElevated,
        shape: RoundedRectangleBorder(borderRadius: AppSpacing.borderRadiusMd),
        title: const Text('Rename Column', style: TextStyle(color: AppColors.primaryText, fontSize: 18, fontWeight: FontWeight.bold)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Column Title'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              final newName = ctrl.text.trim();
              if (newName.isNotEmpty) {
                ref.read(appStateProvider.notifier).renameLensColumn(sectionId, columnId, newName);
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Column renamed to "$newName"')),
                );
              }
            },
            child: const Text('Save Name'),
          ),
        ],
      ),
    );
  }

  void _editColumnSettingsDialog(String sectionId, LensColumnModel col) {
    final nameCtrl = TextEditingController(text: col.name);
    LensColumnDataType selectedType = col.type;
    bool isStockLinked = col.isStockLinked;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          backgroundColor: AppColors.surfaceElevated,
          shape: RoundedRectangleBorder(borderRadius: AppSpacing.borderRadiusMd),
          title: Text('Column Settings: ${col.name}', style: const TextStyle(color: AppColors.primaryText, fontSize: 18, fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Column Name'),
                ),
                const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<LensColumnDataType>(
                  initialValue: selectedType,
                  dropdownColor: AppColors.surfaceElevated,
                  decoration: const InputDecoration(labelText: 'Data Type'),
                  items: LensColumnDataType.values.map((t) {
                    return DropdownMenuItem(
                      value: t,
                      child: Text(t.name.toUpperCase()),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setModalState(() {
                        selectedType = val;
                        if (val == LensColumnDataType.stock) isStockLinked = true;
                      });
                    }
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Link to Central Inventory', style: TextStyle(fontSize: 13, color: AppColors.primaryText)),
                  subtitle: const Text('Tracks stock levels and low-stock badge indicators', style: TextStyle(fontSize: 11, color: AppColors.secondaryText)),
                  value: isStockLinked,
                  activeColor: AppColors.accent,
                  onChanged: (val) => setModalState(() => isStockLinked = val ?? false),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                final newName = nameCtrl.text.trim();
                if (newName.isNotEmpty) {
                  ref.read(appStateProvider.notifier).updateLensColumnSettings(
                    sectionId,
                    col.columnId,
                    name: newName,
                    type: selectedType,
                    isStockLinked: isStockLinked,
                  );
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Settings for "$newName" updated successfully!')),
                  );
                }
              },
              child: const Text('Save Settings'),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDeleteColumnDialog(String sectionId, LensColumnModel col) {
    final section = ref.read(appStateProvider).lensSections.firstWhere(
          (s) => s.sectionId == sectionId,
          orElse: () => LensSectionModel(sectionId: '', shopId: '', name: '', columns: const [], rows: const []),
        );
    if (section.columns.length <= 1) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.surfaceElevated,
          title: const Text('Cannot Delete Last Column', style: TextStyle(color: AppColors.primaryText)),
          content: Text('At least one column must remain in "${section.name}".'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
          ],
        ),
      );
      return;
    }

    final isInventoryLinked = col.isStockLinked || col.type == LensColumnDataType.stock;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceElevated,
        shape: RoundedRectangleBorder(borderRadius: AppSpacing.borderRadiusMd),
        title: Text('Delete Column: ${col.name}?', style: const TextStyle(color: AppColors.primaryText, fontSize: 18, fontWeight: FontWeight.bold)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Deleting this column will remove its values from all rows in this section. This action cannot be undone unless the application supports undo or backup recovery.',
                style: TextStyle(color: AppColors.secondaryText, fontSize: 13, height: 1.4),
              ),
              if (isInventoryLinked) ...[
                const SizedBox(height: AppSpacing.md),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: AppColors.warning.withValues(alpha: 0.12),
                    borderRadius: AppSpacing.borderRadiusSm,
                    border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.warning_amber_rounded, color: AppColors.warning, size: 20),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          'Warning: This column is linked to optical inventory management. Deleting this column will unlink active stock tracking for this lens section. Centralized stock movements and historical transactions will be preserved.',
                          style: TextStyle(color: AppColors.warning.withValues(alpha: 0.95), fontSize: 11.5, height: 1.3),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              final deleted = ref.read(appStateProvider.notifier).deleteLensColumn(sectionId, col.columnId);
              Navigator.pop(ctx);
              if (deleted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Column "${col.name}" deleted successfully.')),
                );
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Failed to delete column "${col.name}".')),
                );
              }
            },
            child: const Text('Delete Column'),
          ),
        ],
      ),
    );
  }

  void _editCellModal(String sectionId, String rowId, LensColumnModel col, String currentValue) {
    final ctrl = TextEditingController(text: currentValue);

    Widget buildInputWidget(BuildContext ctx, StateSetter setModalState) {
      if (col.type == LensColumnDataType.dropdown && col.dropdownOptions.isNotEmpty) {
        String selected = col.dropdownOptions.contains(currentValue) ? currentValue : col.dropdownOptions.first;
        return DropdownButtonFormField<String>(
          initialValue: selected,
          dropdownColor: AppColors.surfaceElevated,
          decoration: InputDecoration(labelText: 'Select ${col.name}'),
          items: col.dropdownOptions.map((opt) => DropdownMenuItem(value: opt, child: Text(opt))).toList(),
          onChanged: (val) {
            if (val != null) ctrl.text = val;
          },
        );
      }

      final isStockCol = _isStockColumn(col);
      final isNumeric = !isStockCol &&
          (col.type == LensColumnDataType.number ||
              col.type == LensColumnDataType.decimal ||
              col.type == LensColumnDataType.currency);

      void adjustDraftQty(double delta) {
        final current = _parseLensPairQty(ctrl.text) ?? 0;
        final next = (current + delta) <= 0 ? 0 : current + delta;
        setModalState(() {
          ctrl.text = _formatLensPairQty(next);
        });
      }

      if (isStockCol) {
        final currentParsed = _parseLensPairQty(ctrl.text) ?? 0;
        final canDecrease = currentParsed > 0;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                OutlinedButton(
                  onPressed: canDecrease ? () => adjustDraftQty(-0.5) : null,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(44, 44),
                    padding: EdgeInsets.zero,
                  ),
                  child: const Icon(Icons.remove_rounded, size: 18),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: TextField(
                    controller: ctrl,
                    autofocus: true,
                    textAlign: TextAlign.center,
                    keyboardType: TextInputType.text,
                    onChanged: (_) => setModalState(() {}),
                    decoration: const InputDecoration(
                      hintText: '0, 1/2, 1, 1 + 1/2',
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                OutlinedButton(
                  onPressed: () => adjustDraftQty(0.5),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(44, 44),
                    padding: EdgeInsets.zero,
                  ),
                  child: const Icon(Icons.add_rounded, size: 18),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            const Text(
              '1 = 1 pair • 1/2 = half pair (low stock) • 1 + 1/2 = 1 pair + 1 lens • 0 = out of stock',
              style: TextStyle(fontSize: 11.5, color: AppColors.secondaryText),
            ),
          ],
        );
      }

      return TextField(
        controller: ctrl,
        autofocus: true,
        keyboardType: isNumeric ? TextInputType.number : TextInputType.text,
        decoration: InputDecoration(
          hintText: 'Enter ${col.name}...',
          prefixText: col.type == LensColumnDataType.currency ? '₹ ' : null,
        ),
      );
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: AppColors.surfaceElevated,
          shape: RoundedRectangleBorder(borderRadius: AppSpacing.borderRadiusMd),
          title: Text('Edit ${col.name}', style: const TextStyle(color: AppColors.primaryText, fontSize: 17, fontWeight: FontWeight.bold)),
          content: buildInputWidget(ctx, setModalState),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                final rawText = ctrl.text.trim();
                String finalValue = rawText;
                if (_isStockColumn(col) && rawText.isNotEmpty) {
                  final parsed = _parseLensPairQty(rawText);
                  if (parsed != null) {
                    finalValue = _formatLensPairQty(parsed);
                  }
                }
                ref.read(appStateProvider.notifier).updateLensCell(
                  sectionId,
                  rowId,
                  col.columnId,
                  finalValue,
                  apiClient: ref.read(apiClientProvider),
                );
                Navigator.pop(ctx);
              },
              child: const Text('Update Value'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = ref.watch(appStateProvider);
    final sections = appState.lensSections;

    if (sections.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text('No lens sections available.', style: TextStyle(color: AppColors.secondaryText)),
            const SizedBox(height: AppSpacing.md),
            ElevatedButton(onPressed: _createNewSectionDialog, child: const Text('+ Create First Section')),
          ],
        ),
      );
    }

    if (_tabController == null || _tabController!.length != sections.length) {
      _initTabController();
    }

    final activeIndex = _activeTabIndex < sections.length ? _activeTabIndex : 0;
    final activeSection = sections[activeIndex];
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 768;

    return Padding(
      padding: EdgeInsets.all(isMobile ? AppSpacing.lg : AppSpacing.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.md,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Dynamic Lens Management',
                    style: TextStyle(fontSize: isMobile ? 20 : 24, fontWeight: FontWeight.bold, color: AppColors.primaryText),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text('Organize lens stock by section and pricing', style: TextStyle(color: AppColors.secondaryText, fontSize: isMobile ? 12 : 13)),
                ],
              ),
              ElevatedButton.icon(
                onPressed: _createNewSectionDialog,
                icon: const Icon(Icons.create_new_folder_rounded, size: 18),
                label: const Text('+ New Section'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          // Section Tabs Selector + Easy Power Search (SPH / CYL)
          TabBar(
            controller: _tabController,
            isScrollable: true,
            indicatorColor: AppColors.accent,
            labelColor: AppColors.accent,
            unselectedLabelColor: AppColors.mutedText,
            onTap: (index) => setState(() => _activeTabIndex = index),
            tabs: sections.map(_buildSectionTab).toList(),
          ),
          const SizedBox(height: AppSpacing.sm),
          _buildSearchToolbar(isMobile),
          if (_hasActiveSearch) ...[
            Builder(
              builder: (context) {
                final otherMatches = <(int index, String name, int count)>[];
                for (int i = 0; i < sections.length; i++) {
                  if (i == activeIndex) continue;
                  final count = _filterSectionRows(sections[i]).length;
                  if (count > 0) {
                    otherMatches.add((i, sections[i].name, count));
                  }
                }
                if (otherMatches.isEmpty) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xs),
                  child: Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text(
                        'Also found in:',
                        style: TextStyle(fontSize: 12, color: AppColors.secondaryText),
                      ),
                      ...otherMatches.map((m) => ActionChip(
                            label: Text('${m.$2} (${m.$3})', style: const TextStyle(fontSize: 11.5)),
                            visualDensity: VisualDensity.compact,
                            backgroundColor: AppColors.accentSoft,
                            side: const BorderSide(color: AppColors.accent),
                            onPressed: () {
                              setState(() => _activeTabIndex = m.$1);
                              _tabController?.animateTo(m.$1);
                            },
                          )),
                    ],
                  ),
                );
              },
            ),
          ],
          const SizedBox(height: AppSpacing.md),

          // Action Toolbar for Active Section
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    activeSection.name,
                    style: TextStyle(fontSize: isMobile ? 16 : 18, fontWeight: FontWeight.bold, color: AppColors.primaryText),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  IconButton(
                    icon: const Icon(Icons.edit_outlined, size: 16, color: AppColors.secondaryText),
                    tooltip: 'Rename Section',
                    onPressed: () => _renameSectionDialog(activeSection.sectionId, activeSection.name),
                  ),
                  if (sections.length > 1)
                    IconButton(
                      icon: const Icon(Icons.delete_outline_rounded, size: 16, color: AppColors.mutedText),
                      tooltip: 'Delete Section',
                      onPressed: () => _confirmDeleteSectionDialog(activeSection.sectionId, activeSection.name),
                    ),
                  const SizedBox(width: AppSpacing.xs),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 2),
                    decoration: BoxDecoration(color: AppColors.surfaceElevated, borderRadius: AppSpacing.borderRadiusSm),
                    child: Text('${activeSection.rows.length} Items', style: const TextStyle(fontSize: 11, color: AppColors.secondaryText)),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _addColumnDialog(activeSection.sectionId),
                    icon: const Icon(Icons.view_column_rounded, size: 16),
                    label: const Text('+ Add Column'),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  ElevatedButton.icon(
                    onPressed: () {
                      ref.read(appStateProvider.notifier).addLensRow(
                        activeSection.sectionId,
                        apiClient: ref.read(apiClientProvider),
                      );
                    },
                    icon: const Icon(Icons.playlist_add_rounded, size: 16),
                    label: const Text('+ Add Row'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          // Spreadsheet Grid Card
          Expanded(
            child: AppCard(
              padding: EdgeInsets.zero,
              child: ClipRRect(
                borderRadius: AppSpacing.borderRadiusMd,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SingleChildScrollView(
                    child: DataTable(
                      headingRowColor: WidgetStateProperty.all(AppColors.surface),
                      dataRowMinHeight: 48,
                      dataRowMaxHeight: 56,
                      columns: [
                        ...activeSection.columns.map((col) {
                          return DataColumn(
                            label: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  col.name,
                                  style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primaryText, fontSize: 13),
                                ),
                                if (col.required) ...[
                                  const SizedBox(width: 3),
                                  const Text('*', style: TextStyle(color: AppColors.accent, fontWeight: FontWeight.bold)),
                                ],
                                const SizedBox(width: 4),
                                PopupMenuButton<String>(
                                  icon: const Icon(Icons.arrow_drop_down, size: 18, color: AppColors.mutedText),
                                  color: AppColors.surfaceElevated,
                                  tooltip: 'Column options for ${col.name}',
                                  onSelected: (action) {
                                    if (action == 'rename') {
                                      _renameColumnDialog(activeSection.sectionId, col.columnId, col.name);
                                    } else if (action == 'settings') {
                                      _editColumnSettingsDialog(activeSection.sectionId, col);
                                    } else if (action == 'delete') {
                                      _confirmDeleteColumnDialog(activeSection.sectionId, col);
                                    }
                                  },
                                  itemBuilder: (context) => [
                                    const PopupMenuItem(
                                      value: 'rename',
                                      child: Row(
                                        children: [
                                          Icon(Icons.edit_outlined, size: 16, color: AppColors.primaryText),
                                          SizedBox(width: 8),
                                          Text('Edit / Rename'),
                                        ],
                                      ),
                                    ),
                                    const PopupMenuItem(
                                      value: 'settings',
                                      child: Row(
                                        children: [
                                          Icon(Icons.tune_rounded, size: 16, color: AppColors.primaryText),
                                          SizedBox(width: 8),
                                          Text('Column Settings'),
                                        ],
                                      ),
                                    ),
                                    PopupMenuItem(
                                      value: 'delete',
                                      enabled: activeSection.columns.length > 1,
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.delete_outline_rounded,
                                            size: 16,
                                            color: activeSection.columns.length > 1 ? AppColors.danger : AppColors.mutedText,
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            'Delete Column',
                                            style: TextStyle(
                                              color: activeSection.columns.length > 1 ? AppColors.danger : AppColors.mutedText,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        }),
                        const DataColumn(label: Text('STOCK STATUS', style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.primaryText, fontSize: 13))),
                        const DataColumn(label: Text('ACTIONS', style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.primaryText, fontSize: 13))),
                      ],
                      rows: () {
                        final stockCol = _findStockColumn(activeSection);
                        return _filterSectionRows(activeSection).map((row) {
                          final parsedStock = stockCol != null
                              ? _parseLensPairQty(row.cells[stockCol.columnId] ?? '')
                              : null;

                        return DataRow(
                          cells: [
                            ...activeSection.columns.map((col) {
                              final cellVal = row.cells[col.columnId] ?? '';
                              final isStockCell = stockCol != null && col.columnId == stockCol.columnId;
                              if (isStockCell) {
                                final qtyVal = _parseLensPairQty(cellVal);
                                final displayQty = qtyVal != null ? _formatLensPairQty(qtyVal) : '';
                                final qtyColor = qtyVal == null
                                    ? AppColors.mutedText
                                    : qtyVal <= 0
                                        ? AppColors.danger
                                        : qtyVal < 1
                                            ? const Color(0xFFB45309)
                                            : AppColors.primaryText;

                                return DataCell(
                                  InkWell(
                                    onTap: () {
                                      _editCellModal(
                                        activeSection.sectionId,
                                        row.rowId,
                                        col,
                                        displayQty.isNotEmpty ? displayQty : cellVal,
                                      );
                                    },
                                    borderRadius: AppSpacing.borderRadiusSm,
                                    child: Container(
                                      constraints: const BoxConstraints(minWidth: 78),
                                      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
                                      decoration: BoxDecoration(
                                        color: qtyVal != null && qtyVal <= 0
                                            ? AppColors.errorBg
                                            : qtyVal != null && qtyVal < 1
                                                ? AppColors.warningBg
                                                : AppColors.surfaceInput,
                                        borderRadius: AppSpacing.borderRadiusSm,
                                        border: Border.all(
                                          color: qtyVal != null && qtyVal <= 0
                                              ? AppColors.danger
                                              : qtyVal != null && qtyVal < 1
                                                  ? AppColors.warning
                                                  : AppColors.border,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            displayQty.isEmpty ? 'Tap to edit...' : displayQty,
                                            style: TextStyle(
                                              color: qtyColor,
                                              fontSize: 12.5,
                                              fontWeight: qtyVal != null ? FontWeight.w700 : FontWeight.normal,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Icon(
                                            Icons.edit_outlined,
                                            size: 13,
                                            color: qtyVal != null && qtyVal <= 0
                                                ? AppColors.danger
                                                : AppColors.mutedText,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              }

                              return DataCell(
                                InkWell(
                                  onTap: () {
                                    _editCellModal(activeSection.sectionId, row.rowId, col, cellVal);
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
                                    decoration: BoxDecoration(
                                      color: AppColors.surfaceInput,
                                      borderRadius: AppSpacing.borderRadiusSm,
                                      border: Border.all(color: AppColors.border),
                                    ),
                                    child: Text(
                                      cellVal.isEmpty ? 'Tap to enter...' : cellVal,
                                      style: TextStyle(
                                        color: cellVal.isEmpty ? AppColors.mutedText : AppColors.primaryText,
                                        fontWeight: col.name == 'Lens Name' ? FontWeight.w600 : FontWeight.normal,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }),
                            DataCell(
                              parsedStock == null
                                  ? const StatusBadge(
                                      label: 'NOT SET',
                                      color: AppColors.mutedText,
                                      icon: Icons.remove_rounded,
                                    )
                                  : parsedStock <= 0
                                      ? StatusBadge.outOfStock()
                                      : parsedStock < 1
                                          ? const StatusBadge(
                                              label: 'HALF PAIR (LOW)',
                                              color: AppColors.warning,
                                              icon: Icons.warning_amber_rounded,
                                            )
                                          : StatusBadge.inStock(),
                            ),
                            DataCell(
                              IconButton(
                                icon: const Icon(Icons.delete_outline_rounded, color: AppColors.danger, size: 18),
                                tooltip: 'Delete Row',
                                onPressed: () => _deleteRowWithUndo(activeSection, row),
                              ),
                            ),
                          ],
                        );
                        }).toList();
                      }(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _UndoCountdownContent extends StatefulWidget {
  final Duration duration;
  final String message;
  final VoidCallback onUndo;
  final VoidCallback onExpired;

  const _UndoCountdownContent({
    required this.duration,
    required this.message,
    required this.onUndo,
    required this.onExpired,
  });

  @override
  State<_UndoCountdownContent> createState() => _UndoCountdownContentState();
}

class _UndoCountdownContentState extends State<_UndoCountdownContent>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _expiredNotified = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
      value: 1.0,
    )..addStatusListener((status) {
        if (status == AnimationStatus.dismissed && !_expiredNotified) {
          _expiredNotified = true;
          widget.onExpired();
        }
      });
    _controller.reverse(from: 1.0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final remainingSeconds = (_controller.value * widget.duration.inSeconds).ceil();
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 10, 8),
              child: Row(
                children: [
                  const Icon(Icons.delete_outline_rounded, size: 18, color: Colors.white70),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.message,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${remainingSeconds}s',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (remainingSeconds > 0)
                    TextButton(
                      onPressed: widget.onUndo,
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.accentLight,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        'UNDO',
                        style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 0.4),
                      ),
                    ),
                ],
              ),
            ),
            ClipRRect(
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(4)),
              child: LinearProgressIndicator(
                value: _controller.value,
                minHeight: 4,
                backgroundColor: Colors.white.withValues(alpha: 0.15),
                valueColor: const AlwaysStoppedAnimation<Color>(AppColors.warning),
              ),
            ),
          ],
        );
      },
    );
  }
}
