import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../providers/app_state_provider.dart';
import '../auth/presentation/auth_controller.dart';
import '../../data/models/frame_model.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/regional_formatter.dart';
import '../../widgets/app_card.dart';
import '../../widgets/status_badge.dart';

const _uuid = Uuid();

class FramesScreen extends ConsumerStatefulWidget {
  const FramesScreen({super.key});

  @override
  ConsumerState<FramesScreen> createState() => _FramesScreenState();
}

class _FramesScreenState extends ConsumerState<FramesScreen> {
  String _selectedType = 'All';
  String _searchQuery = '';

  void _openAddFrameDialog() {
    showDialog(
      context: context,
      builder: (context) => const AddFrameDialog(),
    );
  }

  void _openRestockDialog(FrameModel frame) {
    final qtyCtrl = TextEditingController(text: frame.stockQuantity.toString());
    final reasonCtrl = TextEditingController(text: 'Supplier Restock');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceElevated,
        title: Text('Adjust Stock: ${frame.name}', style: const TextStyle(color: AppColors.primaryText)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: qtyCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'New Stock Quantity'),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: reasonCtrl,
              decoration: const InputDecoration(labelText: 'Reason for Adjustment'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              final newQty = int.tryParse(qtyCtrl.text) ?? frame.stockQuantity;
              ref.read(appStateProvider.notifier).updateFrameStock(
                frame.id,
                newQty,
                reasonCtrl.text,
                apiClient: ref.read(apiClientProvider),
              );
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('${frame.name} stock updated to $newQty units!')),
              );
            },
            child: const Text('Save Stock'),
          ),
        ],
      ),
    );
  }

  void _confirmDeleteFrameDialog(FrameModel frame) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceElevated,
        shape: RoundedRectangleBorder(borderRadius: AppSpacing.borderRadiusMd),
        title: Text('Delete Frame: ${frame.name}?', style: const TextStyle(color: AppColors.primaryText, fontSize: 18, fontWeight: FontWeight.bold)),
        content: Text(
          'Are you sure you want to delete this frame (SKU: ${frame.sku})? This operation will remove it from inventory and log to the audit trail.',
          style: const TextStyle(color: AppColors.secondaryText, fontSize: 13),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger, foregroundColor: Colors.white),
            onPressed: () {
              ref.read(appStateProvider.notifier).deleteFrame(frame.id, apiClient: ref.read(apiClientProvider));
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Frame "${frame.name}" deleted from catalog.')),
              );
            },
            child: const Text('Delete Frame'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = ref.watch(appStateProvider);

    final filteredFrames = appState.frames.where((f) {
      final matchesSearch = f.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          f.brand.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          f.sku.toLowerCase().contains(_searchQuery.toLowerCase());

      if (!matchesSearch) return false;
      if (_selectedType != 'All' && f.type != _selectedType) return false;
      return true;
    }).toList();

    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 768;
    final crossAxisCount = screenWidth < 600 ? 1 : screenWidth < 1000 ? 2 : 3;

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
                    'Frames',
                    style: TextStyle(
                      fontSize: isMobile ? 20 : 24,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryText,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Frame stock and SKU levels',
                    style: TextStyle(color: AppColors.secondaryText, fontSize: isMobile ? 12 : 13),
                  ),
                ],
              ),
              ElevatedButton.icon(
                onPressed: _openAddFrameDialog,
                icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
                label: const Text('+ Add Frame'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),

          // Search & Filter Toolbar
          if (isMobile) ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: ['All', 'Full Rim', 'Half Rim', 'Rimless', 'Kids', 'Sunglasses'].map((type) {
                  final isSelected = _selectedType == type;
                  return Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.sm),
                    child: ChoiceChip(
                      label: Text(type),
                      selected: isSelected,
                      selectedColor: AppColors.accent,
                      labelStyle: TextStyle(
                        color: isSelected ? Colors.black : AppColors.primaryText,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                        fontSize: 12,
                      ),
                      backgroundColor: AppColors.surfaceElevated,
                      onSelected: (val) {
                        if (val) setState(() => _selectedType = type);
                      },
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              decoration: const InputDecoration(
                hintText: 'Search SKU, brand, frame name...',
                prefixIcon: Icon(Icons.search, size: 18),
                contentPadding: EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm + 2),
              ),
              onChanged: (val) => setState(() => _searchQuery = val),
            ),
          ] else
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    children: ['All', 'Full Rim', 'Half Rim', 'Rimless', 'Kids', 'Sunglasses'].map((type) {
                      final isSelected = _selectedType == type;
                      return ChoiceChip(
                        label: Text(type),
                        selected: isSelected,
                        selectedColor: AppColors.accent,
                        labelStyle: TextStyle(
                          color: isSelected ? Colors.black : AppColors.primaryText,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                        ),
                        backgroundColor: AppColors.surfaceElevated,
                        onSelected: (val) {
                          if (val) setState(() => _selectedType = type);
                        },
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                SizedBox(
                  width: 260,
                  child: TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search SKU, brand, frame name...',
                      prefixIcon: Icon(Icons.search, size: 18),
                    ),
                    onChanged: (val) => setState(() => _searchQuery = val),
                  ),
                ),
              ],
            ),
          const SizedBox(height: AppSpacing.lg),

          // Frames Catalog Grid
          Expanded(
            child: filteredFrames.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        Icon(Icons.inventory_2_outlined, size: 48, color: AppColors.mutedText),
                        SizedBox(height: AppSpacing.md),
                        Text('No frames in catalog yet', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.primaryText)),
                        SizedBox(height: AppSpacing.xs),
                        Text('Click "+ Add Frame" above to register frames with unique SKU and pricing.', style: TextStyle(color: AppColors.secondaryText, fontSize: 13)),
                      ],
                    ),
                  )
                : GridView.builder(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: crossAxisCount,
                      childAspectRatio: screenWidth < 400 ? 1.5 : 1.7,
                      crossAxisSpacing: AppSpacing.md,
                      mainAxisSpacing: AppSpacing.md,
                    ),
                    itemCount: filteredFrames.length,
                    itemBuilder: (context, index) {
                      final frame = filteredFrames[index];
                      return AppCard(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 3),
                                  decoration: BoxDecoration(color: AppColors.surface, borderRadius: AppSpacing.borderRadiusSm),
                                  child: Text(frame.brand, style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.accent, fontSize: 11)),
                                ),
                                frame.isOutOfStock
                                    ? StatusBadge.outOfStock()
                                    : frame.isLowStock
                                        ? StatusBadge.lowStock()
                                        : StatusBadge.inStock(),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(frame.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.primaryText), overflow: TextOverflow.ellipsis),
                            Text('SKU: ${frame.sku} • Color: ${frame.color}', style: const TextStyle(color: AppColors.secondaryText, fontSize: 11.5)),
                            Text('Size: ${frame.size} • Type: ${frame.type}', style: const TextStyle(color: AppColors.mutedText, fontSize: 11)),
                            const Spacer(),
                            const Divider(color: AppColors.border),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(RegionalFormatter.formatCurrency(frame.sellingPrice), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.primaryText)),
                                    Text('Stock: ${frame.stockQuantity} Pcs', style: TextStyle(fontSize: 11, color: frame.isLowStock ? AppColors.warning : AppColors.secondaryText)),
                                  ],
                                ),
                                Row(
                                  children: [
                                    OutlinedButton.icon(
                                      onPressed: () => _openRestockDialog(frame),
                                      icon: const Icon(Icons.inventory_rounded, size: 14),
                                      label: const Text('Restock', style: TextStyle(fontSize: 11)),
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
                                        minimumSize: Size.zero,
                                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.xs),
                                    IconButton(
                                      tooltip: 'Delete Frame',
                                      icon: const Icon(Icons.delete_outline, size: 16, color: AppColors.mutedText),
                                      onPressed: () => _confirmDeleteFrameDialog(frame),
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class AddFrameDialog extends ConsumerStatefulWidget {
  const AddFrameDialog({super.key});

  @override
  ConsumerState<AddFrameDialog> createState() => _AddFrameDialogState();
}

class _AddFrameDialogState extends ConsumerState<AddFrameDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _brandCtrl = TextEditingController(text: 'Ray-Ban');
  final _skuCtrl = TextEditingController();
  final _colorCtrl = TextEditingController(text: 'Black');
  final _sizeCtrl = TextEditingController(text: '53-18-140');
  final _costCtrl = TextEditingController(text: '2500');
  final _priceCtrl = TextEditingController(text: '4500');
  final _stockCtrl = TextEditingController(text: '10');
  String _type = 'Full Rim';

  bool _isSubmitting = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _brandCtrl.dispose();
    _skuCtrl.dispose();
    _colorCtrl.dispose();
    _sizeCtrl.dispose();
    _costCtrl.dispose();
    _priceCtrl.dispose();
    _stockCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    if (_isSubmitting) return;
    if (_formKey.currentState!.validate()) {
      setState(() => _isSubmitting = true);
      final appState = ref.read(appStateProvider);
      final skuVal = _skuCtrl.text.trim().isEmpty ? 'SKU-${_uuid.v4().substring(0, 6).toUpperCase()}' : _skuCtrl.text.trim();
      final newFrame = FrameModel(
        id: 'frame_${_uuid.v4().substring(0, 8)}',
        shopId: appState.shopProfile.shopId,
        name: _nameCtrl.text.trim(),
        brand: _brandCtrl.text.trim(),
        seriesNumber: 'SER-${_uuid.v4().substring(0, 4).toUpperCase()}',
        sku: skuVal,
        color: _colorCtrl.text.trim(),
        type: _type,
        size: _sizeCtrl.text.trim(),
        purchasePrice: double.tryParse(_costCtrl.text) ?? 2000.0,
        sellingPrice: double.tryParse(_priceCtrl.text) ?? 4000.0,
        stockQuantity: int.tryParse(_stockCtrl.text) ?? 10,
      );

      final added = ref.read(appStateProvider.notifier).addFrame(
        newFrame,
        apiClient: ref.read(apiClientProvider),
      );
      if (added) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Frame ${newFrame.name} added to catalog!')),
        );
      } else {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('A frame with SKU "$skuVal" already exists.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.surfaceElevated,
      shape: RoundedRectangleBorder(borderRadius: AppSpacing.borderRadiusLg, side: const BorderSide(color: AppColors.border)),
      child: Container(
        width: 550,
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Add Frame to Inventory', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.primaryText)),
              const SizedBox(height: AppSpacing.lg),
              Row(
                children: [
                  Expanded(child: TextFormField(controller: _brandCtrl, decoration: const InputDecoration(labelText: 'Brand Name'))),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(child: TextFormField(controller: _nameCtrl, decoration: const InputDecoration(labelText: 'Model / Name *'), validator: (v) => v!.isEmpty ? 'Required' : null)),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(child: TextFormField(controller: _skuCtrl, decoration: const InputDecoration(labelText: 'SKU Number'))),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(child: TextFormField(controller: _colorCtrl, decoration: const InputDecoration(labelText: 'Frame Color'))),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _type,
                      dropdownColor: AppColors.surfaceElevated,
                      decoration: const InputDecoration(labelText: 'Frame Type'),
                      items: ['Full Rim', 'Half Rim', 'Rimless', 'Kids', 'Sports', 'Sunglasses']
                          .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                          .toList(),
                      onChanged: (v) => setState(() => _type = v!),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(child: TextFormField(controller: _sizeCtrl, decoration: const InputDecoration(labelText: 'Size (e.g. 52-18-140)'))),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(child: TextFormField(controller: _costCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Purchase Cost (₹)'))),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(child: TextFormField(controller: _priceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Selling Price (₹)'))),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(child: TextFormField(controller: _stockCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Initial Stock'))),
                ],
              ),
              const SizedBox(height: AppSpacing.xl),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                  const SizedBox(width: AppSpacing.md),
                  ElevatedButton(onPressed: _submit, child: const Text('Save Frame')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
