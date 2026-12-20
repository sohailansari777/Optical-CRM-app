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
    if (col.required) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.surfaceElevated,
          title: const Text('Cannot Delete Required Column', style: TextStyle(color: AppColors.primaryText)),
          content: Text('Column "${col.name}" is a required identifier for this lens section and cannot be removed.'),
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

      final isNumeric = col.type == LensColumnDataType.number ||
          col.type == LensColumnDataType.decimal ||
          col.type == LensColumnDataType.currency ||
          col.type == LensColumnDataType.stock;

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
                ref.read(appStateProvider.notifier).updateLensCell(
                  sectionId,
                  rowId,
                  col.columnId,
                  ctrl.text.trim(),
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

          // Section Tabs Selector
          if (isMobile) ...[
            TabBar(
              controller: _tabController,
              isScrollable: true,
              indicatorColor: AppColors.accent,
              labelColor: AppColors.accent,
              unselectedLabelColor: AppColors.mutedText,
              onTap: (index) => setState(() => _activeTabIndex = index),
              tabs: sections.map((sec) => Tab(text: sec.name)).toList(),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              decoration: const InputDecoration(
                hintText: 'Search lenses in box...',
                prefixIcon: Icon(Icons.search, size: 16),
                contentPadding: EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
              ),
              onChanged: (val) => setState(() => _lensSearchQuery = val),
            ),
          ] else
            Row(
              children: [
                Expanded(
                  child: TabBar(
                    controller: _tabController,
                    isScrollable: true,
                    indicatorColor: AppColors.accent,
                    labelColor: AppColors.accent,
                    unselectedLabelColor: AppColors.mutedText,
                    onTap: (index) => setState(() => _activeTabIndex = index),
                    tabs: sections.map((sec) => Tab(text: sec.name)).toList(),
                  ),
                ),
                const SizedBox(width: AppSpacing.lg),
                SizedBox(
                  width: 220,
                  child: TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search lenses in box...',
                      prefixIcon: Icon(Icons.search, size: 16),
                      contentPadding: EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                    ),
                    onChanged: (val) => setState(() => _lensSearchQuery = val),
                  ),
                ),
              ],
            ),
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
                                      enabled: !col.required,
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.delete_outline_rounded,
                                            size: 16,
                                            color: col.required ? AppColors.mutedText : AppColors.danger,
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            'Delete Column',
                                            style: TextStyle(
                                              color: col.required ? AppColors.mutedText : AppColors.danger,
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
                      rows: activeSection.rows.where((row) {
                        if (_lensSearchQuery.isEmpty) return true;
                        return row.cells.values.any((val) => val.toLowerCase().contains(_lensSearchQuery.toLowerCase()));
                      }).map((row) {
                        final stockCol = activeSection.columns.firstWhere(
                          (c) => c.isStockLinked || c.type == LensColumnDataType.stock,
                          orElse: () => LensColumnModel(columnId: '', name: '', type: LensColumnDataType.text),
                        );

                        final stockVal = int.tryParse(row.cells[stockCol.columnId] ?? '0') ?? 0;

                        return DataRow(
                          cells: [
                            ...activeSection.columns.map((col) {
                              final cellVal = row.cells[col.columnId] ?? '';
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
                              stockVal <= 0
                                  ? StatusBadge.outOfStock()
                                  : stockVal <= 5
                                      ? StatusBadge.lowStock()
                                      : StatusBadge.inStock(),
                            ),
                            DataCell(
                              IconButton(
                                icon: const Icon(Icons.delete_outline_rounded, color: AppColors.danger, size: 18),
                                tooltip: 'Delete Row',
                                onPressed: () {
                                  ref.read(appStateProvider.notifier).deleteLensRow(
                                    activeSection.sectionId,
                                    row.rowId,
                                    apiClient: ref.read(apiClientProvider),
                                  );
                                },
                              ),
                            ),
                          ],
                        );
                      }).toList(),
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
