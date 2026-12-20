import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/app_state_provider.dart';
import '../../data/models/order_model.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/regional_formatter.dart';
import '../../services/pdf_service.dart';
import '../../widgets/app_card.dart';
import '../../widgets/status_badge.dart';
import 'invoice_template_selector.dart';
import 'pdf_invoice_modal.dart';
import 'order_details_modal.dart';
import 'whatsapp_share_modal.dart';

class InvoicesScreen extends ConsumerStatefulWidget {
  const InvoicesScreen({super.key});

  @override
  ConsumerState<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends ConsumerState<InvoicesScreen> {
  String _statusFilter = 'All';
  String _searchQuery = '';
  InvoiceTemplate _defaultTemplate = InvoiceTemplate.detailed;

  void _openOrderDetails(OrderModel o) {
    showDialog(
      context: context,
      builder: (context) => OrderDetailsModal(order: o),
    );
  }

  void _openPdfPreview(OrderModel o, InvoiceTemplate template) {
    showDialog(
      context: context,
      builder: (context) => PdfInvoiceModal(
        order: o,
        initialTemplate: template,
      ),
    );
  }

  void _openWhatsAppShare(OrderModel o, InvoiceTemplate template) {
    showDialog(
      context: context,
      builder: (context) => WhatsAppShareModal(
        order: o,
        initialTemplate: template,
      ),
    );
  }

  Widget _buildInvoiceActionButtons(OrderModel o, {required bool isCompact}) {
    final padding = EdgeInsets.symmetric(
      horizontal: isCompact ? AppSpacing.sm : 10,
      vertical: isCompact ? AppSpacing.xs : 8,
    );
    final fontSize = isCompact ? 11.0 : 12.0;

    return Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        OutlinedButton.icon(
          onPressed: () => _openOrderDetails(o),
          icon: Icon(Icons.manage_accounts_outlined, size: isCompact ? 14 : 15),
          label: Text('Manage', style: TextStyle(fontSize: fontSize)),
          style: OutlinedButton.styleFrom(
            padding: padding,
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
        OutlinedButton.icon(
          onPressed: () => _openPdfPreview(o, InvoiceTemplate.detailed),
          icon: Icon(Icons.visibility_outlined, size: isCompact ? 14 : 15),
          label: Text('With Power', style: TextStyle(fontSize: fontSize)),
          style: OutlinedButton.styleFrom(
            padding: padding,
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            side: BorderSide(
              color: _defaultTemplate == InvoiceTemplate.detailed
                  ? AppColors.accent
                  : AppColors.border,
            ),
          ),
        ),
        OutlinedButton.icon(
          onPressed: () => _openPdfPreview(o, InvoiceTemplate.customerWithoutPower),
          icon: Icon(Icons.receipt_long_outlined, size: isCompact ? 14 : 15),
          label: Text('Without Power', style: TextStyle(fontSize: fontSize)),
          style: OutlinedButton.styleFrom(
            padding: padding,
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            side: BorderSide(
              color: _defaultTemplate == InvoiceTemplate.customerWithoutPower
                  ? AppColors.accent
                  : AppColors.border,
            ),
          ),
        ),
        PopupMenuButton<InvoiceTemplate>(
          tooltip: 'Choose invoice to send on WhatsApp',
          onSelected: (template) => _openWhatsAppShare(o, template),
          itemBuilder: (_) => const [
            PopupMenuItem(
              value: InvoiceTemplate.detailed,
              child: Row(
                children: [
                  Icon(Icons.visibility_outlined, size: 16, color: AppColors.accent),
                  SizedBox(width: 8),
                  Flexible(child: Text('Send With Lens Power')),
                ],
              ),
            ),
            PopupMenuItem(
              value: InvoiceTemplate.customerWithoutPower,
              child: Row(
                children: [
                  Icon(Icons.receipt_long_outlined, size: 16, color: AppColors.accent),
                  SizedBox(width: 8),
                  Flexible(child: Text('Send Without Lens Power')),
                ],
              ),
            ),
          ],
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: const Color(0xFF25D366),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.chat_rounded, size: isCompact ? 12 : 14, color: Colors.white),
                const SizedBox(width: 4),
                Text(
                  'Send',
                  style: TextStyle(
                    fontSize: isCompact ? 10.5 : 11.5,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                Icon(Icons.arrow_drop_down, size: isCompact ? 14 : 16, color: Colors.white),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = ref.watch(appStateProvider);

    final normalizedSearch = _searchQuery.trim().toLowerCase();
    final filteredOrders = appState.orders.where((o) {
      final matchesSearch = normalizedSearch.isEmpty ||
          o.invoiceNumber.toLowerCase().contains(normalizedSearch) ||
          o.customerName.toLowerCase().contains(normalizedSearch) ||
          o.customerPhone.contains(normalizedSearch);

      if (!matchesSearch) return false;
      if (_statusFilter == 'Paid' && (o.paymentStatus != PaymentStatus.paid || o.isCancelled)) return false;
      if (_statusFilter == 'Partially Paid' && (o.paymentStatus != PaymentStatus.partiallyPaid || o.isCancelled)) return false;
      if (_statusFilter == 'Unpaid' && (o.paymentStatus != PaymentStatus.pending || o.isCancelled)) return false;
      if (_statusFilter == 'Refund Pending' && (o.paymentStatus != PaymentStatus.refundPending && o.pendingRefundAmount <= 0)) return false;
      if (_statusFilter == 'Cancelled' && !o.isCancelled) return false;
      return true;
    }).toList();

    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 768;
    final filterOptions = ['All', 'Paid', 'Partially Paid', 'Unpaid', 'Refund Pending', 'Cancelled'];

    return Padding(
      padding: EdgeInsets.all(isMobile ? AppSpacing.lg : AppSpacing.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Text('Invoices', style: TextStyle(fontSize: isMobile ? 20 : 24, fontWeight: FontWeight.bold, color: AppColors.primaryText)),
          const SizedBox(height: AppSpacing.xs),
          Text('Bills, payment statuses, and PDF receipts', style: TextStyle(color: AppColors.secondaryText, fontSize: isMobile ? 12 : 13)),
          const SizedBox(height: AppSpacing.md),

          // Dual Invoice Template Switcher
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: InvoiceTemplateSelector(
              selectedTemplate: _defaultTemplate,
              onChanged: (template) => setState(() => _defaultTemplate = template),
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // Filters Toolbar
          if (isMobile) ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: filterOptions.map((st) {
                  final isSelected = _statusFilter == st;
                  return Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.sm),
                    child: ChoiceChip(
                      label: Text(st),
                      selected: isSelected,
                      selectedColor: AppColors.accent,
                      labelStyle: TextStyle(color: isSelected ? Colors.black : AppColors.primaryText, fontWeight: isSelected ? FontWeight.bold : FontWeight.normal, fontSize: 12),
                      backgroundColor: AppColors.surfaceElevated,
                      onSelected: (val) {
                        if (val) setState(() => _statusFilter = st);
                      },
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              decoration: const InputDecoration(
                hintText: 'Search invoice # or customer...',
                prefixIcon: Icon(Icons.search, size: 18),
                contentPadding: EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm + 2),
              ),
              onChanged: (val) => setState(() => _searchQuery = val),
            ),
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    children: filterOptions.map((st) {
                      final isSelected = _statusFilter == st;
                      return ChoiceChip(
                        label: Text(st),
                        selected: isSelected,
                        selectedColor: AppColors.accent,
                        labelStyle: TextStyle(color: isSelected ? Colors.black : AppColors.primaryText, fontWeight: isSelected ? FontWeight.bold : FontWeight.normal),
                        backgroundColor: AppColors.surfaceElevated,
                        onSelected: (val) {
                          if (val) setState(() => _statusFilter = st);
                        },
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                SizedBox(
                  width: 240,
                  child: TextField(
                    decoration: const InputDecoration(hintText: 'Search invoice # or customer...', prefixIcon: Icon(Icons.search, size: 18)),
                    onChanged: (val) => setState(() => _searchQuery = val),
                  ),
                ),
              ],
            ),
          const SizedBox(height: AppSpacing.lg),

          // Orders List
          Expanded(
            child: AppCard(
              padding: EdgeInsets.all(isMobile ? AppSpacing.md : AppSpacing.lg),
              child: filteredOrders.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: const [
                          Icon(Icons.receipt_long_outlined, size: 48, color: AppColors.mutedText),
                          SizedBox(height: AppSpacing.md),
                          Text('No matching orders found', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.primaryText)),
                          SizedBox(height: AppSpacing.xs),
                          Text('Orders created from POS will appear here with downloadable GST receipts.', style: TextStyle(color: AppColors.secondaryText, fontSize: 13)),
                        ],
                      ),
                    )
                  : ListView.separated(
                      itemCount: filteredOrders.length,
                      separatorBuilder: (context, index) => const Divider(color: AppColors.border),
                      itemBuilder: (context, index) {
                        final o = filteredOrders[index];
                        final isCancelled = o.isCancelled;

                        Widget buildStatusBadges() {
                          if (isCancelled) {
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: AppColors.error.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: AppColors.error),
                              ),
                              child: const Text('CANCELLED', style: TextStyle(color: AppColors.error, fontWeight: FontWeight.bold, fontSize: 10)),
                            );
                          }

                          Widget paymentBadge;
                          if (o.paymentStatus == PaymentStatus.paid) {
                            paymentBadge = StatusBadge.paid();
                          } else if (o.paymentStatus == PaymentStatus.refundPending || o.pendingRefundAmount > 0) {
                            paymentBadge = const StatusBadge(label: 'REFUND PENDING', color: Color(0xFFF59E0B), icon: Icons.hourglass_top_rounded);
                          } else if (o.paymentStatus == PaymentStatus.refunded) {
                            paymentBadge = const StatusBadge(label: 'REFUNDED', color: Color(0xFFF43F5E), icon: Icons.assignment_return_rounded);
                          } else if (o.paymentStatus == PaymentStatus.partiallyPaid) {
                            paymentBadge = StatusBadge.partial();
                          } else {
                            paymentBadge = const StatusBadge(label: 'UNPAID', color: AppColors.danger, icon: Icons.error_outline_rounded);
                          }

                          Color deliveryColor = AppColors.info;
                          if (o.deliveryStatus == DeliveryStatus.delivered) {
                            deliveryColor = AppColors.success;
                          } else if (o.deliveryStatus == DeliveryStatus.readyForPickup) {
                            deliveryColor = const Color(0xFF8B5CF6);
                          }

                          final deliveryBadge = Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: deliveryColor.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: deliveryColor.withValues(alpha: 0.3)),
                            ),
                            child: Text(
                              o.deliveryStatusText.toUpperCase(),
                              style: TextStyle(color: deliveryColor, fontWeight: FontWeight.bold, fontSize: 9.5),
                            ),
                          );

                          return Wrap(
                            spacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              deliveryBadge,
                              paymentBadge,
                            ],
                          );
                        }

                        return isMobile
                            ? InkWell(
                                onTap: () => _openOrderDetails(o),
                                borderRadius: AppSpacing.borderRadiusSm,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm, horizontal: AppSpacing.xs),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          CircleAvatar(
                                            radius: 16,
                                            backgroundColor: isCancelled ? AppColors.error.withValues(alpha: 0.1) : AppColors.surface,
                                            child: Icon(
                                              isCancelled ? Icons.cancel_outlined : Icons.receipt_long_rounded,
                                              color: isCancelled ? AppColors.error : AppColors.accent,
                                              size: 16,
                                            ),
                                          ),
                                          const SizedBox(width: AppSpacing.md),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text('${o.invoiceNumber} — ${o.customerName}', style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.primaryText, fontSize: 13.5)),
                                                Text('Date: ${RegionalFormatter.formatShortDate(o.orderDate)}', style: const TextStyle(color: AppColors.secondaryText, fontSize: 11)),
                                              ],
                                            ),
                                          ),
                                          buildStatusBadges(),
                                        ],
                                      ),
                                      const SizedBox(height: AppSpacing.sm),
                                      Text('${RegionalFormatter.formatCurrency(o.netTotal)} (${o.paymentMethodText})', style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primaryText, fontSize: 13)),
                                      const SizedBox(height: AppSpacing.xs),
                                      _buildInvoiceActionButtons(o, isCompact: true),
                                    ],
                                  ),
                                ),
                              )
                            : InkWell(
                                onTap: () => _openOrderDetails(o),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                                  child: Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 20,
                                        backgroundColor: isCancelled ? AppColors.error.withValues(alpha: 0.1) : AppColors.surface,
                                        child: Icon(
                                          isCancelled ? Icons.cancel_outlined : Icons.receipt_long_rounded,
                                          color: isCancelled ? AppColors.error : AppColors.accent,
                                        ),
                                      ),
                                      const SizedBox(width: AppSpacing.md),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text('${o.invoiceNumber} — ${o.customerName}', style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.primaryText)),
                                            Text('Date: ${RegionalFormatter.formatShortDate(o.orderDate)} • Payment: ${o.paymentMethodText}', style: const TextStyle(color: AppColors.secondaryText, fontSize: 12)),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: AppSpacing.md),
                                      Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        crossAxisAlignment: CrossAxisAlignment.end,
                                        children: [
                                          Text(RegionalFormatter.formatCurrency(o.netTotal), style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primaryText, fontSize: 14)),
                                          const SizedBox(height: 2),
                                          buildStatusBadges(),
                                        ],
                                      ),
                                      const SizedBox(width: AppSpacing.lg),
                                      _buildInvoiceActionButtons(o, isCompact: false),
                                    ],
                                  ),
                                ),
                              );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
