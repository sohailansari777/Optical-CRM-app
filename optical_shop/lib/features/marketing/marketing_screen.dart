import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/app_state_provider.dart';
import '../../data/models/campaign_model.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../widgets/app_card.dart';

class MarketingScreen extends ConsumerStatefulWidget {
  const MarketingScreen({super.key});

  @override
  ConsumerState<MarketingScreen> createState() => _MarketingScreenState();
}

class _MarketingScreenState extends ConsumerState<MarketingScreen> {
  String _selectedSegment = 'All Customers';
  MarketingTemplate? _selectedTemplate;
  final _discountCtrl = TextEditingController(text: '20');

  // Actual integration check: WhatsApp Cloud API requires Phone Number ID and Access Token
  static const bool _isWhatsAppConfigured = false;

  @override
  void initState() {
    super.initState();
    final templates = ref.read(appStateProvider).templates;
    if (templates.isNotEmpty) _selectedTemplate = templates.first;
  }

  @override
  void dispose() {
    _discountCtrl.dispose();
    super.dispose();
  }

  void _launchCampaign() {
    if (_selectedTemplate == null) return;
    final appState = ref.read(appStateProvider);
    final shop = appState.shopProfile;

    final sampleCustomerName = appState.customers.isNotEmpty
        ? appState.customers.first.name
        : 'Valued Customer';
    var message = _selectedTemplate!.messageBody
        .replaceAll('{{customer_name}}', sampleCustomerName)
        .replaceAll('{{shop_name}}', shop.shopName)
        .replaceAll('{{discount}}', _discountCtrl.text)
        .replaceAll('{{shop_phone}}', shop.phone)
        .replaceAll('{{shop_address}}', shop.address);

    final recipientsCount = _selectedSegment == 'All Customers'
        ? appState.customers.length
        : _selectedSegment == 'High Value'
            ? appState.customers.where((c) => c.totalSpent >= 10000).length
            : appState.customers.where((c) => c.totalOrdersCount > 1).length;

    ref.read(appStateProvider.notifier).sendCampaign(_selectedTemplate!.title, _selectedSegment, message, recipientsCount);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceElevated,
        shape: RoundedRectangleBorder(borderRadius: AppSpacing.borderRadiusMd),
        title: const Row(
          children: [
            Icon(Icons.info_outline_rounded, color: AppColors.warning),
            SizedBox(width: 8),
            Text('Campaign Queued (Setup Pending)', style: TextStyle(color: AppColors.primaryText, fontSize: 17)),
          ],
        ),
        content: Text(
          'Campaign "${_selectedTemplate!.title}" was recorded in local campaign history ($recipientsCount recipients).\n\nNotice: Live WhatsApp message dispatch requires Meta Cloud API credentials. No messages were sent to real customer numbers during testing.',
          style: const TextStyle(color: AppColors.secondaryText, fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Understood')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = ref.watch(appStateProvider);
    final shop = appState.shopProfile;
    final templates = appState.templates;
    final campaigns = appState.campaigns;

    final previewCustomerName = appState.customers.isNotEmpty
        ? appState.customers.first.name
        : 'Valued Customer';
    var previewMessage = _selectedTemplate?.messageBody ?? '';
    previewMessage = previewMessage
        .replaceAll('{{customer_name}}', previewCustomerName)
        .replaceAll('{{shop_name}}', shop.shopName)
        .replaceAll('{{discount}}', _discountCtrl.text)
        .replaceAll('{{shop_phone}}', shop.phone)
        .replaceAll('{{shop_address}}', shop.address);

    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 768;

    Widget leftPanel = AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Create New Campaign Broadcast', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.primaryText)),
          const SizedBox(height: AppSpacing.md),

          // 1. Target Audience Segment
          const Text('1. SELECT TARGET AUDIENCE SEGMENT', style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.accent, fontSize: 11)),
          const SizedBox(height: AppSpacing.xs),
          DropdownButtonFormField<String>(
            initialValue: _selectedSegment,
            dropdownColor: AppColors.surfaceElevated,
            decoration: const InputDecoration(contentPadding: EdgeInsets.all(AppSpacing.md)),
            items: ['All Customers', 'New Customers (Last 30 Days)', 'Inactive Customers (>90 Days)', 'High Value Customers']
                .map((s) => DropdownMenuItem(value: s, child: Text(s, style: const TextStyle(color: AppColors.primaryText, fontSize: 12.5))))
                .toList(),
            onChanged: (val) => setState(() => _selectedSegment = val!),
          ),
          const SizedBox(height: AppSpacing.md),

          // 2. Select Template
          const Text('2. SELECT MESSAGE ADVERTISEMENT TEMPLATE', style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.accent, fontSize: 11)),
          const SizedBox(height: AppSpacing.xs),
          DropdownButtonFormField<MarketingTemplate>(
            initialValue: _selectedTemplate,
            dropdownColor: AppColors.surfaceElevated,
            decoration: const InputDecoration(contentPadding: EdgeInsets.all(AppSpacing.md)),
            items: templates.map((t) {
              return DropdownMenuItem(value: t, child: Text('${t.title} [${t.category}]', style: const TextStyle(color: AppColors.primaryText, fontSize: 12.5)));
            }).toList(),
            onChanged: (val) => setState(() => _selectedTemplate = val),
          ),
          const SizedBox(height: AppSpacing.md),

          // Dynamic Discount Variable Input
          TextField(
            controller: _discountCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Discount Offer Variable ({{discount}}%)'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: AppSpacing.lg),

          ElevatedButton.icon(
            onPressed: _launchCampaign,
            icon: const Icon(Icons.send_rounded, size: 18),
            label: const Text('Record / Queue Broadcast Campaign'),
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(double.infinity, 45),
              backgroundColor: AppColors.accent,
              foregroundColor: Colors.black,
            ),
          ),
        ],
      ),
    );

    Widget rightPanel = Column(
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: const [
                  Icon(Icons.chat_bubble_outline_rounded, color: AppColors.accent, size: 18),
                  SizedBox(width: AppSpacing.sm),
                  Text('WhatsApp Live Preview', style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.primaryText)),
                ],
              ),
              const Divider(color: AppColors.border),
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: AppColors.surfaceInput,
                  borderRadius: AppSpacing.borderRadiusMd,
                  border: Border.all(color: AppColors.border),
                ),
                child: Text(
                  previewMessage,
                  style: const TextStyle(color: AppColors.primaryText, fontSize: 13, height: 1.4),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),

        // Campaign History Card
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Past Broadcast History', style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.primaryText)),
              const SizedBox(height: AppSpacing.md),
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: campaigns.length,
                itemBuilder: (context, idx) {
                  final cmp = campaigns[idx];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(cmp.title, style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.primaryText, fontSize: 13)),
                    subtitle: Text('Target: ${cmp.targetSegment} • Recipients: ${cmp.totalRecipients}', style: const TextStyle(color: AppColors.secondaryText, fontSize: 11)),
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 2),
                      decoration: BoxDecoration(
                        color: _isWhatsAppConfigured
                            ? AppColors.success.withValues(alpha: 0.15)
                            : AppColors.warning.withValues(alpha: 0.15),
                        borderRadius: AppSpacing.borderRadiusSm,
                      ),
                      child: Text(
                        _isWhatsAppConfigured ? 'DELIVERED' : 'PENDING SETUP',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          color: _isWhatsAppConfigured ? AppColors.success : AppColors.warning,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );

    return SingleChildScrollView(
      padding: EdgeInsets.all(isMobile ? AppSpacing.lg : AppSpacing.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Text('Campaigns', style: TextStyle(fontSize: isMobile ? 20 : 24, fontWeight: FontWeight.bold, color: AppColors.primaryText)),
          const SizedBox(height: AppSpacing.xs),
          Text('Customer segments and message templates', style: TextStyle(color: AppColors.secondaryText, fontSize: isMobile ? 12 : 13)),
          const SizedBox(height: AppSpacing.md),

          // Integration pending notice banner
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: AppColors.warning.withValues(alpha: 0.12),
              borderRadius: AppSpacing.borderRadiusMd,
              border: Border.all(color: AppColors.warning.withValues(alpha: 0.35)),
            ),
            child: Row(
              children: [
                const Icon(Icons.info_outline_rounded, color: AppColors.warning, size: 20),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    'Gateway Notice: Meta WhatsApp Cloud API credentials are not yet configured. Campaign drafts and recipient segments can be previewed, but no real messages will be dispatched.',
                    style: TextStyle(color: AppColors.warning.withValues(alpha: 0.95), fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),

          if (isMobile) ...[
            leftPanel,
            const SizedBox(height: AppSpacing.lg),
            rightPanel,
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: leftPanel),
                const SizedBox(width: AppSpacing.xl),
                Expanded(flex: 2, child: rightPanel),
              ],
            ),
        ],
      ),
    );
  }
}
