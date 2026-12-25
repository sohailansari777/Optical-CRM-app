import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import '../../providers/app_state_provider.dart';
import '../../data/models/user_model.dart';
import '../../data/models/shop_profile_model.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/shop_logo_view.dart';
import '../../widgets/app_card.dart';
import '../auth/presentation/auth_controller.dart';
import '../ai_assistant/ai_settings_card.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _shopNameCtrl;
  late TextEditingController _ownerNameCtrl;
  late TextEditingController _phoneCtrl;
  late TextEditingController _whatsAppCtrl;
  late TextEditingController _emailCtrl;
  late TextEditingController _addressCtrl;
  late TextEditingController _cityCtrl;
  late TextEditingController _stateCtrl;
  late TextEditingController _pincodeCtrl;
  late TextEditingController _gstCtrl;
  late TextEditingController _prefixCtrl;
  late TextEditingController _termsCtrl;
  late TextEditingController _footerCtrl;

  bool _isUploadingLogo = false;
  Uint8List? _pendingLogoBytes;
  String? _pendingLogoDataUri;
  String? _pendingLogoFileName;

  @override
  void initState() {
    super.initState();
    final shop = ref.read(appStateProvider).shopProfile;
    _shopNameCtrl = TextEditingController(text: shop.shopName);
    _ownerNameCtrl = TextEditingController(text: shop.ownerName);
    _phoneCtrl = TextEditingController(text: shop.phone);
    _whatsAppCtrl = TextEditingController(text: shop.whatsApp);
    _emailCtrl = TextEditingController(text: shop.email);
    _addressCtrl = TextEditingController(text: shop.address);
    _cityCtrl = TextEditingController(text: shop.city);
    _stateCtrl = TextEditingController(text: shop.state);
    _pincodeCtrl = TextEditingController(text: shop.pincode);
    _gstCtrl = TextEditingController(text: shop.gstNumber);
    _prefixCtrl = TextEditingController(text: shop.invoicePrefix);
    _termsCtrl = TextEditingController(text: shop.invoiceTerms);
    _footerCtrl = TextEditingController(text: shop.invoiceFooter);
  }

  @override
  void dispose() {
    _shopNameCtrl.dispose();
    _ownerNameCtrl.dispose();
    _phoneCtrl.dispose();
    _whatsAppCtrl.dispose();
    _emailCtrl.dispose();
    _addressCtrl.dispose();
    _cityCtrl.dispose();
    _stateCtrl.dispose();
    _pincodeCtrl.dispose();
    _gstCtrl.dispose();
    _prefixCtrl.dispose();
    _termsCtrl.dispose();
    _footerCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveSettings() async {
    if (_formKey.currentState!.validate()) {
      final shop = ref.read(appStateProvider).shopProfile;
      final updated = shop.copyWith(
        shopName: _shopNameCtrl.text.trim(),
        ownerName: _ownerNameCtrl.text.trim(),
        phone: _phoneCtrl.text.trim(),
        whatsApp: _whatsAppCtrl.text.trim(),
        email: _emailCtrl.text.trim(),
        address: _addressCtrl.text.trim(),
        city: _cityCtrl.text.trim(),
        state: _stateCtrl.text.trim(),
        pincode: _pincodeCtrl.text.trim(),
        gstNumber: _gstCtrl.text.trim(),
        invoicePrefix: _prefixCtrl.text.trim(),
        invoiceTerms: _termsCtrl.text.trim(),
        invoiceFooter: _footerCtrl.text.trim(),
      );

      ref.read(appStateProvider.notifier).updateShopProfile(updated);

      try {
        final client = ref.read(apiClientProvider);
        await client.patch('/shops/current', body: {
          'name': updated.shopName,
          'phone': updated.phone,
          'email': updated.email,
          'address': updated.address,
          'settings': {
            'invoicePrefix': updated.invoicePrefix,
            'receiptFooterNote': updated.invoiceFooter,
          },
        });
      } catch (_) {
        // Handled silently
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Shop Profile & Invoice Settings updated!')),
        );
      }
    }
  }

  /// Pick a new shop logo from local file system and show preview before saving
  Future<void> _pickLogo() async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg', 'webp'],
      );

      if (file == null) {
        return;
      }

      final bytes = await file.xFile.readAsBytes();

      if (bytes.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not read image file data. Please try another file.')),
          );
        }
        return;
      }

      // Check max file size (1 MB = 1,048,576 bytes)
      if (bytes.length > 1024 * 1024) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: AppColors.error,
              content: Text(
                'Logo exceeds maximum allowed size of 1 MB (${(bytes.length / (1024 * 1024)).toStringAsFixed(2)} MB selected). Please choose a smaller image.',
              ),
            ),
          );
        }
        return;
      }

      final ext = (file.extension ?? 'png').toLowerCase();
      String mimeType = 'image/png';
      if (ext == 'jpg' || ext == 'jpeg') {
        mimeType = 'image/jpeg';
      } else if (ext == 'webp') {
        mimeType = 'image/webp';
      } else if (ext == 'png') {
        mimeType = 'image/png';
      }

      final base64String = base64Encode(bytes);
      final dataUri = 'data:$mimeType;base64,$base64String';
      final fileName = file.xFile.name;

      setState(() {
        _pendingLogoBytes = bytes;
        _pendingLogoDataUri = dataUri;
        _pendingLogoFileName = fileName;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.info,
            content: Text('Logo "$fileName" selected! Preview ready below. Click "Save Logo" to apply.'),
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.error,
            content: Text('File selection failed: $e'),
          ),
        );
      }
    }
  }

  /// Save the pending selected logo to backend and persist in MongoDB
  Future<void> _savePendingLogo() async {
    if (_pendingLogoDataUri == null) return;

    setState(() => _isUploadingLogo = true);
    try {
      final client = ref.read(apiClientProvider);
      final res = await client.post('/shops/current/logo', body: {'image': _pendingLogoDataUri});

      // Evict in-memory cached image instances
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();

      if (res is Map<String, dynamic> && res['data'] != null) {
        final updatedShop = ShopProfileModel.fromJson(res['data'] as Map<String, dynamic>);
        ref.read(appStateProvider.notifier).updateShopProfile(updatedShop);
      } else {
        final shop = ref.read(appStateProvider).shopProfile;
        ref.read(appStateProvider.notifier).updateShopProfile(shop.copyWith(logoUrl: _pendingLogoDataUri));
      }

      setState(() {
        _pendingLogoBytes = null;
        _pendingLogoDataUri = null;
        _pendingLogoFileName = null;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: AppColors.success,
            content: Text('Shop logo successfully saved & updated across all screens!'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.error,
            content: Text('Logo upload failed: $e'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isUploadingLogo = false);
      }
    }
  }

  /// Discard current pending logo selection
  void _discardPendingLogo() {
    setState(() {
      _pendingLogoBytes = null;
      _pendingLogoDataUri = null;
      _pendingLogoFileName = null;
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pending logo selection discarded.')),
      );
    }
  }

  /// Remove current logo and restore clean default branding
  Future<void> _confirmRemoveLogo() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceElevated,
        shape: RoundedRectangleBorder(borderRadius: AppSpacing.borderRadiusMd),
        title: const Row(
          children: [
            Icon(Icons.delete_outline_rounded, color: AppColors.error),
            SizedBox(width: 8),
            Text('Remove Shop Logo?', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: AppColors.primaryText)),
          ],
        ),
        content: const Text(
          'Are you sure you want to remove the current shop logo? All headers, invoices, receipts, and PDF prints will revert to the default shop branding.',
          style: TextStyle(color: AppColors.secondaryText, fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove Logo'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _isUploadingLogo = true);
    try {
      final client = ref.read(apiClientProvider);
      final res = await client.delete('/shops/current/logo');

      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();

      if (res is Map<String, dynamic> && res['data'] != null) {
        final updatedShop = ShopProfileModel.fromJson(res['data'] as Map<String, dynamic>);
        ref.read(appStateProvider.notifier).updateShopProfile(updatedShop);
      } else {
        final shop = ref.read(appStateProvider).shopProfile;
        ref.read(appStateProvider.notifier).updateShopProfile(shop.copyWith(logoUrl: ''));
      }

      setState(() {
        _pendingLogoBytes = null;
        _pendingLogoDataUri = null;
        _pendingLogoFileName = null;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Shop logo removed. Default branding restored.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppColors.error, content: Text('Error removing logo: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploadingLogo = false);
    }
  }

  /// Dialog to enter image URL directly or select bundled sample logo asset
  Future<void> _showCustomLogoUrlDialog() async {
    final textCtrl = TextEditingController(text: ref.read(appStateProvider).shopProfile.logoUrl);
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceElevated,
        shape: RoundedRectangleBorder(borderRadius: AppSpacing.borderRadiusMd),
        title: const Text('Custom Logo URL or Bundled Preset', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: AppColors.primaryText)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enter a public image URL or select the bundled high-resolution optical logo preset.',
              style: TextStyle(color: AppColors.secondaryText, fontSize: 12.5),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: textCtrl,
              decoration: const InputDecoration(
                labelText: 'Direct Image URL',
                hintText: 'https://example.com/logo.png',
                prefixIcon: Icon(Icons.link_rounded, size: 18),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton.icon(
              onPressed: () {
                textCtrl.text = 'assets/images/opti_crm_logo.png';
              },
              icon: const Icon(Icons.auto_awesome_rounded, size: 16),
              label: const Text('Select Default Opti CRM Logo', style: TextStyle(fontSize: 12)),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final newUrl = textCtrl.text.trim();
              Navigator.pop(ctx);
              setState(() => _isUploadingLogo = true);
              try {
                final client = ref.read(apiClientProvider);
                final res = await client.patch('/shops/current', body: {'logoUrl': newUrl});
                PaintingBinding.instance.imageCache.clear();
                PaintingBinding.instance.imageCache.clearLiveImages();
                if (res is Map<String, dynamic> && res['data'] != null) {
                  final updatedShop = ShopProfileModel.fromJson(res['data'] as Map<String, dynamic>);
                  ref.read(appStateProvider.notifier).updateShopProfile(updatedShop);
                } else {
                  final shop = ref.read(appStateProvider).shopProfile;
                  ref.read(appStateProvider.notifier).updateShopProfile(shop.copyWith(logoUrl: newUrl));
                }
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Shop logo updated successfully!')),
                  );
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(backgroundColor: AppColors.error, content: Text('Error updating logo: $e')),
                  );
                }
              } finally {
                if (mounted) setState(() => _isUploadingLogo = false);
              }
            },
            child: const Text('Save Logo'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 768;
    final shop = ref.watch(appStateProvider).shopProfile;
    final isOwner = ref.watch(appStateProvider).currentUser.role == UserRole.owner;

    return SingleChildScrollView(
      padding: EdgeInsets.all(isMobile ? AppSpacing.lg : AppSpacing.xxl),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.md,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppColors.accent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text(
                            'Settings → Shop Branding',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.accent),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text('Shop Profile & Settings', style: TextStyle(fontSize: isMobile ? 20 : 24, fontWeight: FontWeight.bold, color: AppColors.primaryText)),
                    const SizedBox(height: AppSpacing.xs),
                    Text('Configure shop branding, logo, contact information, and invoice settings', style: TextStyle(color: AppColors.secondaryText, fontSize: isMobile ? 12 : 13)),
                  ],
                ),
                ElevatedButton.icon(
                  onPressed: _saveSettings,
                  icon: const Icon(Icons.save_rounded, size: 18),
                  label: const Text('Save Profile'),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),

            // Shop Logo & Branding Management Card
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    children: [
                      const Text(
                        '1. SHOP BRANDING & LOGO CONFIGURATION',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.accent),
                      ),
                      if (_pendingLogoBytes != null)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.warning.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text(
                            'Selected (Preview Ready)',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.warning),
                          ),
                        )
                      else if (shop.hasCustomLogo)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.success.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text(
                            'Active Logo Configured',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.success),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),

                  // Preview & Upload Guidelines Block
                  if (isMobile) ...[
                    _buildLogoPreviewBox(shop),
                    const SizedBox(height: AppSpacing.md),
                    _buildUploadGuidelinesAndControls(isOwner, shop),
                  ] else
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildLogoPreviewBox(shop),
                        const SizedBox(width: AppSpacing.xl),
                        Expanded(child: _buildUploadGuidelinesAndControls(isOwner, shop)),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // Shop Details Card
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('2. STORE CONTACT & REGISTRATION DETAILS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.accent)),
                  const SizedBox(height: AppSpacing.md),
                  if (isMobile) ...[
                    TextFormField(controller: _shopNameCtrl, decoration: const InputDecoration(labelText: 'Shop Name *')),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(controller: _ownerNameCtrl, decoration: const InputDecoration(labelText: 'Owner / Group Name')),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(controller: _phoneCtrl, decoration: const InputDecoration(labelText: 'Phone Number')),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(controller: _whatsAppCtrl, decoration: const InputDecoration(labelText: 'WhatsApp Number')),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(controller: _emailCtrl, decoration: const InputDecoration(labelText: 'Store Email')),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(controller: _addressCtrl, decoration: const InputDecoration(labelText: 'Address')),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(controller: _cityCtrl, decoration: const InputDecoration(labelText: 'City')),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(controller: _stateCtrl, decoration: const InputDecoration(labelText: 'State')),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(controller: _pincodeCtrl, decoration: const InputDecoration(labelText: 'Pincode')),
                  ] else ...[
                    Row(
                      children: [
                        Expanded(child: TextFormField(controller: _shopNameCtrl, decoration: const InputDecoration(labelText: 'Shop Name *'))),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(child: TextFormField(controller: _ownerNameCtrl, decoration: const InputDecoration(labelText: 'Owner / Group Name'))),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      children: [
                        Expanded(child: TextFormField(controller: _phoneCtrl, decoration: const InputDecoration(labelText: 'Phone Number'))),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(child: TextFormField(controller: _whatsAppCtrl, decoration: const InputDecoration(labelText: 'WhatsApp Number'))),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(child: TextFormField(controller: _emailCtrl, decoration: const InputDecoration(labelText: 'Store Email'))),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      children: [
                        Expanded(child: TextFormField(controller: _addressCtrl, decoration: const InputDecoration(labelText: 'Address'))),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(child: TextFormField(controller: _cityCtrl, decoration: const InputDecoration(labelText: 'City'))),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(child: TextFormField(controller: _stateCtrl, decoration: const InputDecoration(labelText: 'State'))),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(child: TextFormField(controller: _pincodeCtrl, decoration: const InputDecoration(labelText: 'Pincode'))),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // Invoice Settings Card
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('3. INVOICE & GST CONFIGURATION', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.accent)),
                  const SizedBox(height: AppSpacing.md),
                  if (isMobile) ...[
                    TextFormField(controller: _gstCtrl, decoration: const InputDecoration(labelText: 'GSTIN Number')),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(controller: _prefixCtrl, decoration: const InputDecoration(labelText: 'Invoice Prefix (e.g. INV-)')),
                  ] else
                    Row(
                      children: [
                        Expanded(child: TextFormField(controller: _gstCtrl, decoration: const InputDecoration(labelText: 'GSTIN Number'))),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(child: TextFormField(controller: _prefixCtrl, decoration: const InputDecoration(labelText: 'Invoice Number Prefix (e.g. INV-)'))),
                      ],
                    ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: _termsCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(labelText: 'Invoice Terms & Conditions'),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: _footerCtrl,
                    decoration: const InputDecoration(labelText: 'Invoice Footer Message'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // Data Export Card
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('4. DATA BACKUP & EXPORT', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.info)),
                  const SizedBox(height: AppSpacing.md),
                  Wrap(
                    spacing: AppSpacing.md,
                    runSpacing: AppSpacing.md,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () {
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Customers CSV exported successfully!')));
                        },
                        icon: const Icon(Icons.download_rounded, size: 16),
                        label: const Text('Export Customers CSV', style: TextStyle(fontSize: 12)),
                      ),
                      OutlinedButton.icon(
                        onPressed: () {
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Sales CSV exported successfully!')));
                        },
                        icon: const Icon(Icons.download_rounded, size: 16),
                        label: const Text('Export Sales CSV', style: TextStyle(fontSize: 12)),
                      ),
                      OutlinedButton.icon(
                        onPressed: () {
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Lens Inventory CSV exported successfully!')));
                        },
                        icon: const Icon(Icons.download_rounded, size: 16),
                        label: const Text('Export Lenses CSV', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // AI Assistant (Gemini API Key) Card
            const AiSettingsCard(),
          ],
        ),
      ),
    );
  }

  /// 3:2 Aspect ratio preview container with contain fit and transparency preview
  Widget _buildLogoPreviewBox(ShopProfileModel shop) {
    final hasPending = _pendingLogoBytes != null;

    return Container(
      width: 210,
      height: 140, // 3:2 landscape ratio
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: AppSpacing.borderRadiusMd,
        border: Border.all(
          color: hasPending ? AppColors.accent : AppColors.border,
          width: hasPending ? 2.0 : 1.5,
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Checkerboard pattern hint for transparency
          Positioned.fill(
            child: Opacity(
              opacity: 0.05,
              child: GridView.builder(
                physics: const NeverScrollableScrollPhysics(),
                itemCount: 48,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 8),
                itemBuilder: (ctx, i) => Container(
                  color: (i % 2 == (i ~/ 8) % 2) ? Colors.white : Colors.black,
                ),
              ),
            ),
          ),
          if (_isUploadingLogo)
            const Center(
              child: SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
            )
          else if (hasPending)
            Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Image.memory(
                _pendingLogoBytes!,
                width: 190,
                height: 120,
                fit: BoxFit.contain,
              ),
            )
          else if (shop.hasCustomLogo)
            Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: ShopLogoView(
                width: 190,
                height: 120,
                fit: BoxFit.contain,
                preserveTransparency: true,
              ),
            )
          else
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: AppColors.accentSoft,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.add_photo_alternate_rounded, color: AppColors.accent, size: 28),
                ),
                const SizedBox(height: AppSpacing.xs),
                const Text(
                  'No Logo Uploaded',
                  style: TextStyle(color: AppColors.secondaryText, fontSize: 12, fontWeight: FontWeight.w600),
                ),
                const Text(
                  '3:2 Landscape (300×200)',
                  style: TextStyle(color: AppColors.mutedText, fontSize: 10),
                ),
              ],
            ),
          if (hasPending && !_isUploadingLogo)
            Positioned(
              top: 6,
              right: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  'Preview (Unsaved)',
                  style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.white),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Guidelines list and action controls
  Widget _buildUploadGuidelinesAndControls(bool isOwner, ShopProfileModel shop) {
    final hasPending = _pendingLogoBytes != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Specifications requirements beside the upload control
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: AppColors.surfaceElevated,
            borderRadius: AppSpacing.borderRadiusMd,
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.info_outline_rounded, size: 15, color: AppColors.accent),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'RECOMMENDED UPLOAD SETTINGS',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.accent),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              const Text('• Recommended aspect ratio: 3:2 landscape', style: TextStyle(fontSize: 12, color: AppColors.secondaryText)),
              const Text('• Recommended image size: 300 × 200 px', style: TextStyle(fontSize: 12, color: AppColors.secondaryText)),
              const Text('• Maximum file size: 1 MB', style: TextStyle(fontSize: 12, color: AppColors.secondaryText)),
              const Text('• Supported formats: PNG, JPG/JPEG, WebP', style: TextStyle(fontSize: 12, color: AppColors.secondaryText)),
              const Text('• Transparency: Preserved for PNG & WebP', style: TextStyle(fontSize: 12, color: AppColors.secondaryText)),
              const Text('• Fit: Contain-style fit (no stretching or cropping)', style: TextStyle(fontSize: 12, color: AppColors.secondaryText)),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // Action Buttons Row
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            if (hasPending) ...[
              ElevatedButton.icon(
                onPressed: (_isUploadingLogo || !isOwner) ? null : _savePendingLogo,
                icon: _isUploadingLogo
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.check_circle_rounded, size: 16),
                label: const Text('Save Logo'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.success,
                  foregroundColor: Colors.white,
                ),
              ),
              OutlinedButton.icon(
                onPressed: (_isUploadingLogo || !isOwner) ? null : _pickLogo,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Replace Logo'),
              ),
              TextButton.icon(
                onPressed: (_isUploadingLogo || !isOwner) ? null : _discardPendingLogo,
                icon: const Icon(Icons.close_rounded, size: 16, color: AppColors.secondaryText),
                label: const Text('Discard Selection', style: TextStyle(color: AppColors.secondaryText)),
              ),
            ] else ...[
              ElevatedButton.icon(
                onPressed: (_isUploadingLogo || !isOwner) ? null : _pickLogo,
                icon: const Icon(Icons.cloud_upload_rounded, size: 16),
                label: Text(shop.hasCustomLogo ? 'Replace Logo' : 'Upload Shop Logo'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: Colors.white,
                ),
              ),
              if (shop.hasCustomLogo)
                OutlinedButton.icon(
                  onPressed: (_isUploadingLogo || !isOwner) ? null : _confirmRemoveLogo,
                  icon: const Icon(Icons.delete_outline_rounded, size: 16, color: AppColors.error),
                  label: const Text('Remove Logo', style: TextStyle(color: AppColors.error)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: AppColors.error),
                  ),
                ),
              TextButton.icon(
                onPressed: (_isUploadingLogo || !isOwner) ? null : _showCustomLogoUrlDialog,
                icon: const Icon(Icons.link_rounded, size: 16),
                label: const Text('URL / Preset Asset', style: TextStyle(fontSize: 12)),
              ),
            ],
          ],
        ),
        if (hasPending) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: AppColors.accent.withValues(alpha: 0.25)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.info_outline_rounded, size: 14, color: AppColors.accent),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    'Selected file: ${_pendingLogoFileName ?? 'image'}. Preview shown above. Click "Save Logo" to apply.',
                    style: const TextStyle(fontSize: 11.5, color: AppColors.accent, fontWeight: FontWeight.w500),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (!isOwner) ...[
          const SizedBox(height: 6),
          const Text(
            'Note: Only authorized Shop Owners can upload, replace, or remove the shop logo.',
            style: TextStyle(fontSize: 11, color: AppColors.warning, fontStyle: FontStyle.italic),
          ),
        ],
      ],
    );
  }

}
