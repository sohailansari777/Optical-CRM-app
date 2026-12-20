import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/app_state_provider.dart';
import '../auth/presentation/auth_controller.dart';
import '../../data/models/order_model.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/regional_formatter.dart';
import '../../widgets/app_card.dart';
import '../../widgets/status_badge.dart';
import '../../services/pdf_service.dart';
import 'pdf_invoice_modal.dart';
import 'whatsapp_share_modal.dart';
import '../../core/widgets/shop_logo_view.dart';

class OrderDetailsModal extends ConsumerStatefulWidget {
  final OrderModel order;

  const OrderDetailsModal({super.key, required this.order});

  @override
  ConsumerState<OrderDetailsModal> createState() => _OrderDetailsModalState();
}

class _OrderDetailsModalState extends ConsumerState<OrderDetailsModal> {
  late OrderModel _currentOrder;

  @override
  void initState() {
    super.initState();
    _currentOrder = widget.order;
  }

  void _syncWithLatestState() {
    final appOrders = ref.read(appStateProvider).orders;
    final match = appOrders.firstWhere(
      (o) => o.id == _currentOrder.id || o.invoiceNumber == _currentOrder.invoiceNumber,
      orElse: () => _currentOrder,
    );
    if (mounted) {
      setState(() => _currentOrder = match);
    }
  }

  void _showRecordPaymentDialog() {
    final amountCtrl = TextEditingController(
      text: _currentOrder.remainingAmount.toStringAsFixed(0),
    );
    final notesCtrl = TextEditingController();
    PaymentMethod selectedMethod = PaymentMethod.cash;
    String? errorMsg;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            title: Row(
              children: const [
                Icon(Icons.payment_rounded, color: AppColors.accent),
                SizedBox(width: AppSpacing.sm),
                Text('Record Payment', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Invoice: ${_currentOrder.invoiceNumber}',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primaryText),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Outstanding Balance: ${RegionalFormatter.formatCurrency(_currentOrder.remainingAmount)}',
                    style: const TextStyle(color: AppColors.warning, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Payment Amount (₹) *',
                      hintText: 'e.g. 1500',
                      prefixIcon: const Icon(Icons.currency_rupee_rounded, size: 18),
                      errorText: errorMsg,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  DropdownButtonFormField<PaymentMethod>(
                    initialValue: selectedMethod,
                    decoration: const InputDecoration(
                      labelText: 'Payment Method',
                      prefixIcon: Icon(Icons.account_balance_wallet_outlined, size: 18),
                    ),
                    items: const [
                      DropdownMenuItem(value: PaymentMethod.cash, child: Text('Cash')),
                      DropdownMenuItem(value: PaymentMethod.upi, child: Text('UPI / QR')),
                      DropdownMenuItem(value: PaymentMethod.card, child: Text('Debit / Credit Card')),
                      DropdownMenuItem(value: PaymentMethod.bankTransfer, child: Text('Bank Transfer')),
                      DropdownMenuItem(value: PaymentMethod.other, child: Text('Other')),
                    ],
                    onChanged: (val) {
                      if (val != null) setDialogState(() => selectedMethod = val);
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: notesCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Notes / Reference',
                      hintText: 'e.g. UPI Ref #827361',
                      prefixIcon: Icon(Icons.notes_rounded, size: 18),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.accent, foregroundColor: Colors.black),
                onPressed: () async {
                  final amount = double.tryParse(amountCtrl.text) ?? 0.0;
                  if (amount <= 0) {
                    setDialogState(() => errorMsg = 'Please enter a valid positive amount.');
                    return;
                  }
                  if (amount > _currentOrder.remainingAmount) {
                    setDialogState(() => errorMsg = 'Amount exceeds outstanding balance (₹${_currentOrder.remainingAmount}).');
                    return;
                  }

                  Navigator.pop(ctx);
                  final success = await ref.read(appStateProvider.notifier).recordPayment(
                    _currentOrder.id,
                    amount,
                    paymentMethod: _apiPaymentMethod(selectedMethod),
                    notes: notesCtrl.text.trim(),
                    apiClient: ref.read(apiClientProvider),
                  );

                  if (success) {
                    _syncWithLatestState();
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Payment of ₹${amount.toStringAsFixed(0)} recorded successfully.')),
                      );
                    }
                  }
                },
                child: const Text('Record Payment', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showRecordRefundDialog() {
    final maxRefundable = (_currentOrder.paidAmount - _currentOrder.refundedAmount).clamp(0.0, double.infinity);
    final amountCtrl = TextEditingController(
      text: (_currentOrder.pendingRefundAmount > 0 ? _currentOrder.pendingRefundAmount : maxRefundable).toStringAsFixed(0),
    );
    final reasonCtrl = TextEditingController(text: 'Refund processed to customer');
    PaymentMethod selectedMethod = PaymentMethod.cash;
    String? errorMsg;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            title: Row(
              children: const [
                Icon(Icons.money_off_rounded, color: AppColors.error),
                SizedBox(width: AppSpacing.sm),
                Text('Process Customer Refund', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Bill: ${_currentOrder.invoiceNumber}',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primaryText),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Collected: ${RegionalFormatter.formatCurrency(_currentOrder.paidAmount)} | Already Refunded: ${RegionalFormatter.formatCurrency(_currentOrder.refundedAmount)}',
                    style: const TextStyle(color: AppColors.secondaryText, fontSize: 12),
                  ),
                  if (_currentOrder.pendingRefundAmount > 0) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Pending Refund: ${RegionalFormatter.formatCurrency(_currentOrder.pendingRefundAmount)}',
                      style: const TextStyle(color: AppColors.warning, fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Refund Amount (₹) *',
                      hintText: 'e.g. 1000',
                      prefixIcon: const Icon(Icons.currency_rupee_rounded, size: 18),
                      errorText: errorMsg,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  DropdownButtonFormField<PaymentMethod>(
                    initialValue: selectedMethod,
                    decoration: const InputDecoration(
                      labelText: 'Refund Method',
                      prefixIcon: Icon(Icons.payment_rounded, size: 18),
                    ),
                    items: const [
                      DropdownMenuItem(value: PaymentMethod.cash, child: Text('Cash')),
                      DropdownMenuItem(value: PaymentMethod.upi, child: Text('UPI / QR')),
                      DropdownMenuItem(value: PaymentMethod.card, child: Text('Card Refund')),
                      DropdownMenuItem(value: PaymentMethod.bankTransfer, child: Text('Bank Transfer')),
                      DropdownMenuItem(value: PaymentMethod.other, child: Text('Other')),
                    ],
                    onChanged: (val) {
                      if (val != null) setDialogState(() => selectedMethod = val);
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: reasonCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Reason / Reference',
                      prefixIcon: Icon(Icons.notes_rounded, size: 18),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: Colors.white),
                onPressed: () async {
                  final amount = double.tryParse(amountCtrl.text) ?? 0.0;
                  if (amount <= 0) {
                    setDialogState(() => errorMsg = 'Please enter a valid positive amount.');
                    return;
                  }
                  if (amount > maxRefundable) {
                    setDialogState(() => errorMsg = 'Amount exceeds eligible refundable amount (₹${maxRefundable.toStringAsFixed(0)}).');
                    return;
                  }

                  Navigator.pop(ctx);
                  final success = await ref.read(appStateProvider.notifier).issueRefund(
                    _currentOrder.id,
                    amount,
                    reason: reasonCtrl.text.trim(),
                    paymentMethod: _apiPaymentMethod(selectedMethod),
                    apiClient: ref.read(apiClientProvider),
                  );

                  if (success) {
                    _syncWithLatestState();
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Refund of ₹${amount.toStringAsFixed(0)} processed successfully.')),
                      );
                    }
                  }
                },
                child: const Text('Issue Refund', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showUpdateDeliveryDialog() {
    DeliveryStatus selectedStatus = _currentOrder.deliveryStatus;
    final notesCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            title: Row(
              children: const [
                Icon(Icons.local_shipping_outlined, color: AppColors.accent),
                SizedBox(width: AppSpacing.sm),
                Text('Update Delivery / Handover', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Order: ${_currentOrder.invoiceNumber}', style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: AppSpacing.sm),
                const Text('Product delivery status is managed independently from payment status.', style: TextStyle(fontSize: 12, color: AppColors.secondaryText)),
                const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<DeliveryStatus>(
                  initialValue: selectedStatus,
                  decoration: const InputDecoration(
                    labelText: 'Delivery Status',
                    prefixIcon: Icon(Icons.timeline_rounded, size: 18),
                  ),
                  items: const [
                    DropdownMenuItem(value: DeliveryStatus.pending, child: Text('Pending Processing')),
                    DropdownMenuItem(value: DeliveryStatus.inLab, child: Text('In Lab / Edging')),
                    DropdownMenuItem(value: DeliveryStatus.readyForPickup, child: Text('Ready for Pickup')),
                    DropdownMenuItem(value: DeliveryStatus.delivered, child: Text('Completed / Delivered')),
                    DropdownMenuItem(value: DeliveryStatus.returned, child: Text('Returned')),
                  ],
                  onChanged: (val) {
                    if (val != null) setDialogState(() => selectedStatus = val);
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Notes / Handover Details',
                    hintText: 'e.g. Handed to customer at counter',
                    prefixIcon: Icon(Icons.notes_rounded, size: 18),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.accent, foregroundColor: Colors.black),
                onPressed: () async {
                  Navigator.pop(ctx);
                  final success = await ref.read(appStateProvider.notifier).updateDeliveryStatus(
                    _currentOrder.id,
                    selectedStatus,
                    notes: notesCtrl.text.trim(),
                    apiClient: ref.read(apiClientProvider),
                  );
                  if (success) {
                    _syncWithLatestState();
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Delivery status updated to ${selectedStatus.name.toUpperCase()}.')),
                      );
                    }
                  }
                },
                child: const Text('Update Status', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showRecordLossDialog() {
    final amountCtrl = TextEditingController(text: '0');
    final descCtrl = TextEditingController();
    final categoryCtrl = TextEditingController(text: 'Custom Lens Lab Charge');
    final refCtrl = TextEditingController();
    String? errorMsg;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            title: Row(
              children: const [
                Icon(Icons.inventory_2_outlined, color: AppColors.error),
                SizedBox(width: AppSpacing.sm),
                Text('Record Verified Actual Loss', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Record verified, unrecoverable direct business costs (e.g. customized lenses that cannot be reused, lab cancellation fee).',
                    style: TextStyle(fontSize: 12, color: AppColors.secondaryText),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Loss Amount (₹) *',
                      hintText: 'e.g. 800',
                      prefixIcon: const Icon(Icons.currency_rupee_rounded, size: 18),
                      errorText: errorMsg,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: categoryCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Loss Category',
                      hintText: 'e.g. Custom Lens, Supplier Fee, Damaged Frame',
                      prefixIcon: Icon(Icons.category_outlined, size: 18),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: descCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Reason / Description *',
                      hintText: 'e.g. High index progressive lens edged, unrecoverable',
                      prefixIcon: Icon(Icons.notes_rounded, size: 18),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: refCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Lab Invoice / PO Reference (Optional)',
                      hintText: 'e.g. LAB-INV-4421',
                      prefixIcon: Icon(Icons.tag_rounded, size: 18),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: Colors.white),
                onPressed: () async {
                  final amount = double.tryParse(amountCtrl.text) ?? 0.0;
                  if (amount <= 0) {
                    setDialogState(() => errorMsg = 'Please enter a valid positive amount.');
                    return;
                  }
                  if (descCtrl.text.trim().isEmpty) {
                    setDialogState(() => errorMsg = 'Description is required.');
                    return;
                  }

                  Navigator.pop(ctx);
                  final success = await ref.read(appStateProvider.notifier).recordLoss(
                    _currentOrder.id,
                    amount,
                    category: categoryCtrl.text.trim(),
                    description: descCtrl.text.trim(),
                    reference: refCtrl.text.trim(),
                    apiClient: ref.read(apiClientProvider),
                  );

                  if (success) {
                    _syncWithLatestState();
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Verified loss of ₹${amount.toStringAsFixed(0)} recorded.')),
                      );
                    }
                  }
                },
                child: const Text('Save Loss Record', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showCancelOrderDialog() {
    final reasonCtrl = TextEditingController();
    final refundCtrl = TextEditingController(text: _currentOrder.paidAmount.toStringAsFixed(0));
    final incurredCostCtrl = TextEditingController(text: '0');
    final nonRefundableCtrl = TextEditingController(text: '0');
    final recoveriesCtrl = TextEditingController(text: '0');
    String refundAction = 'immediate'; // 'immediate', 'pending', 'retain'
    bool restockInventory = false;
    String? errorMsg;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final maxRefundable = (_currentOrder.paidAmount - _currentOrder.refundedAmount).clamp(0.0, double.infinity);

          return AlertDialog(
            title: Row(
              children: const [
                Icon(Icons.cancel_outlined, color: AppColors.error),
                SizedBox(width: AppSpacing.sm),
                Text('Cancel Order (Owner Authorization)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
              ],
            ),
            content: SizedBox(
              width: 520,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: AppSpacing.borderRadiusSm,
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('Bill: ${_currentOrder.invoiceNumber}', style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primaryText)),
                              Text('Customer: ${_currentOrder.customerName}', style: const TextStyle(color: AppColors.secondaryText, fontSize: 13)),
                            ],
                          ),
                          const Divider(color: AppColors.border),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('Total Bill: ${RegionalFormatter.formatCurrency(_currentOrder.totalCost)}'),
                              Text('Collected: ${RegionalFormatter.formatCurrency(_currentOrder.paidAmount)}', style: const TextStyle(color: AppColors.success, fontWeight: FontWeight.bold)),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('Eligible for Refund: ${RegionalFormatter.formatCurrency(maxRefundable)}', style: const TextStyle(color: AppColors.accent, fontWeight: FontWeight.bold)),
                              Text('Balance: ${RegionalFormatter.formatCurrency(_currentOrder.remainingAmount)}', style: const TextStyle(color: AppColors.warning)),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextField(
                      controller: reasonCtrl,
                      decoration: InputDecoration(
                        labelText: 'Cancellation Reason *',
                        hintText: 'e.g. Customer cancelled order / changed frame',
                        prefixIcon: const Icon(Icons.edit_note_rounded, size: 18),
                        errorText: errorMsg,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    const Text('ADVANCE PAYMENT SETTLEMENT', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.secondaryText)),
                    const SizedBox(height: 4),
                    DropdownButtonFormField<String>(
                      initialValue: refundAction,
                      decoration: const InputDecoration(
                        labelText: 'Settlement Option',
                        prefixIcon: Icon(Icons.account_balance_wallet_outlined, size: 18),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'immediate', child: Text('1. Issue Immediate Refund')),
                        DropdownMenuItem(value: 'pending', child: Text('2. Mark Refund as Pending (Paid later)')),
                        DropdownMenuItem(value: 'retain', child: Text('3. Retain Advance (Documented charge)')),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setDialogState(() {
                            refundAction = val;
                            if (val == 'retain') {
                              nonRefundableCtrl.text = _currentOrder.paidAmount.toStringAsFixed(0);
                              refundCtrl.text = '0';
                            } else {
                              refundCtrl.text = _currentOrder.paidAmount.toStringAsFixed(0);
                            }
                          });
                        }
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: refundCtrl,
                            enabled: refundAction != 'retain',
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: const InputDecoration(
                              labelText: 'Refund Amount (₹)',
                              hintText: '0 for no refund',
                              prefixIcon: Icon(Icons.money_off_rounded, size: 18),
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: TextField(
                            controller: nonRefundableCtrl,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: const InputDecoration(
                              labelText: 'Retained Charge (₹)',
                              hintText: 'e.g. 500 charge',
                              prefixIcon: Icon(Icons.lock_clock_rounded, size: 18),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    const Text('ACTUAL LOSS TRACKING (VERIFIED COSTS)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.secondaryText)),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: incurredCostCtrl,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: const InputDecoration(
                              labelText: 'Incurred Lab Cost (₹)',
                              hintText: 'Unrecoverable lens/frame cost',
                              prefixIcon: Icon(Icons.inventory_2_outlined, size: 18),
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: TextField(
                            controller: recoveriesCtrl,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: const InputDecoration(
                              labelText: 'Salvage / Recoveries (₹)',
                              hintText: 'Supplier credit / reused part',
                              prefixIcon: Icon(Icons.replay_rounded, size: 18),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Restock Frame to Inventory?', style: TextStyle(fontSize: 13, color: AppColors.primaryText)),
                      subtitle: const Text('Only check if uncut frame was returned to sellable stock. Never auto-restock customized/damaged items.', style: TextStyle(fontSize: 11, color: AppColors.secondaryText)),
                      value: restockInventory,
                      onChanged: (val) => setDialogState(() => restockInventory = val ?? false),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Back'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: Colors.white),
                onPressed: () async {
                  final reason = reasonCtrl.text.trim();
                  if (reason.isEmpty) {
                    setDialogState(() => errorMsg = 'Cancellation reason is required.');
                    return;
                  }
                  final refundAmount = double.tryParse(refundCtrl.text) ?? 0.0;
                  if (refundAmount < 0 || refundAmount > maxRefundable) {
                    setDialogState(() => errorMsg = 'Refund cannot exceed eligible refundable amount (₹${maxRefundable.toStringAsFixed(0)}).');
                    return;
                  }

                  final incurredCost = double.tryParse(incurredCostCtrl.text) ?? 0.0;
                  final nonRefundable = double.tryParse(nonRefundableCtrl.text) ?? 0.0;
                  final recoveries = double.tryParse(recoveriesCtrl.text) ?? 0.0;

                  Navigator.pop(ctx);
                  final success = await ref.read(appStateProvider.notifier).cancelOrder(
                    _currentOrder.id,
                    reason: reason,
                    refundAmount: refundAmount,
                    refundPending: refundAction == 'pending',
                    nonRefundableCharge: nonRefundable,
                    incurredCost: incurredCost,
                    recoveries: recoveries,
                    restockInventory: restockInventory,
                    apiClient: ref.read(apiClientProvider),
                  );

                  if (success) {
                    _syncWithLatestState();
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Order cancelled and financial settlement recorded.')),
                      );
                    }
                  }
                },
                child: const Text('Confirm Cancellation', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showArchiveCustomerDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: const [
            Icon(Icons.archive_outlined, color: AppColors.warning),
            SizedBox(width: AppSpacing.sm),
            Text('Archive Customer', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          ],
        ),
        content: Text(
          'Are you sure you want to archive customer "${_currentOrder.customerName}"? They will be hidden from the active customer directory, but all historical bills, payments, and cancellations will remain permanently preserved.',
          style: const TextStyle(color: AppColors.primaryText, fontSize: 13.5),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.warning, foregroundColor: Colors.black),
            onPressed: () async {
              Navigator.pop(ctx);
              if (_currentOrder.customerId.isNotEmpty) {
                await ref.read(appStateProvider.notifier).archiveCustomer(
                  _currentOrder.customerId,
                  apiClient: ref.read(apiClientProvider),
                );
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Customer "${_currentOrder.customerName}" archived successfully.')),
                  );
                }
              }
            },
            child: const Text('Archive Customer', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  String _apiPaymentMethod(PaymentMethod method) {
    switch (method) {
      case PaymentMethod.bankTransfer:
        return 'bank_transfer';
      case PaymentMethod.cash:
      case PaymentMethod.upi:
      case PaymentMethod.card:
      case PaymentMethod.other:
        return method.name;
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 768;

    return Dialog(
      backgroundColor: AppColors.background,
      shape: RoundedRectangleBorder(borderRadius: AppSpacing.borderRadiusMd),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: isMobile ? screenWidth * 0.95 : 780, maxHeight: 870),
        child: Padding(
          padding: EdgeInsets.all(isMobile ? AppSpacing.md : AppSpacing.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const ShopLogoView(width: 44, height: 34, fit: BoxFit.contain),
                      const SizedBox(width: AppSpacing.md),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: AppSpacing.xs,
                            runSpacing: 4,
                            children: [
                              Text(_currentOrder.invoiceNumber, style: TextStyle(fontSize: isMobile ? 18 : 22, fontWeight: FontWeight.bold, color: AppColors.primaryText)),
                              if (_currentOrder.isCancelled)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(color: AppColors.error.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(4), border: Border.all(color: AppColors.error)),
                                  child: const Text('CANCELLED', style: TextStyle(color: AppColors.error, fontWeight: FontWeight.bold, fontSize: 11)),
                                )
                              else ...[
                                if (_currentOrder.isCompletedSale)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(color: AppColors.success.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(4), border: Border.all(color: AppColors.success)),
                                    child: const Text('COMPLETED SALE', style: TextStyle(color: AppColors.success, fontWeight: FontWeight.bold, fontSize: 11)),
                                  ),
                                _currentOrder.paymentStatus == PaymentStatus.paid
                                    ? StatusBadge.paid()
                                    : (_currentOrder.isRefundPending
                                        ? Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                            decoration: BoxDecoration(color: AppColors.warning.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(4), border: Border.all(color: AppColors.warning)),
                                            child: const Text('REFUND PENDING', style: TextStyle(color: AppColors.warning, fontWeight: FontWeight.bold, fontSize: 11)),
                                          )
                                        : StatusBadge.partial()),
                              ],
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Created: ${RegionalFormatter.formatShortDate(_currentOrder.orderDate)} • Payment: ${_currentOrder.paymentMethodText} • Delivery: ${_currentOrder.deliveryStatusText}',
                            style: const TextStyle(color: AppColors.secondaryText, fontSize: 12),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF25D366),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        ),
                        onPressed: () {
                          showDialog(
                            context: context,
                            builder: (context) => WhatsAppShareModal(order: _currentOrder),
                          );
                        },
                        icon: const Icon(Icons.chat_rounded, size: 15),
                        label: Text(isMobile ? 'WhatsApp' : 'Send via WhatsApp', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, color: AppColors.mutedText),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              const Divider(color: AppColors.border),

              // Scrollable Details
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Customer Summary
                      AppCard(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Row(
                          children: [
                            const CircleAvatar(
                              radius: 18,
                              backgroundColor: AppColors.surface,
                              child: Icon(Icons.person_outline_rounded, color: AppColors.accent, size: 20),
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(_currentOrder.customerName, style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primaryText, fontSize: 14)),
                                  Text(_currentOrder.customerPhone.isNotEmpty ? _currentOrder.customerPhone : 'No phone provided', style: const TextStyle(color: AppColors.secondaryText, fontSize: 12)),
                                ],
                              ),
                            ),
                            if (_currentOrder.customerId.isNotEmpty)
                              OutlinedButton.icon(
                                onPressed: _showArchiveCustomerDialog,
                                icon: const Icon(Icons.archive_outlined, size: 14),
                                label: const Text('Archive', style: TextStyle(fontSize: 11)),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
                                  minimumSize: Size.zero,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),

                      // Financial Breakdown Cards
                      Row(
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              decoration: BoxDecoration(color: AppColors.surface, borderRadius: AppSpacing.borderRadiusSm, border: Border.all(color: AppColors.border)),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Order Value', style: TextStyle(fontSize: 11, color: AppColors.secondaryText)),
                                  const SizedBox(height: 2),
                                  Text(RegionalFormatter.formatCurrency(_currentOrder.totalCost), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.primaryText)),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              decoration: BoxDecoration(color: AppColors.surface, borderRadius: AppSpacing.borderRadiusSm, border: Border.all(color: AppColors.border)),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Received', style: TextStyle(fontSize: 11, color: AppColors.secondaryText)),
                                  const SizedBox(height: 2),
                                  Text(RegionalFormatter.formatCurrency(_currentOrder.paidAmount), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.success)),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              decoration: BoxDecoration(color: AppColors.surface, borderRadius: AppSpacing.borderRadiusSm, border: Border.all(color: AppColors.border)),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Refunded', style: TextStyle(fontSize: 11, color: AppColors.secondaryText)),
                                  const SizedBox(height: 2),
                                  Text(RegionalFormatter.formatCurrency(_currentOrder.refundedAmount), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.error)),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              decoration: BoxDecoration(color: AppColors.surface, borderRadius: AppSpacing.borderRadiusSm, border: Border.all(color: AppColors.border)),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Balance Due', style: TextStyle(fontSize: 11, color: AppColors.secondaryText)),
                                  const SizedBox(height: 2),
                                  Text(
                                    RegionalFormatter.formatCurrency(_currentOrder.remainingAmount),
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: _currentOrder.isCancelled ? AppColors.mutedText : (_currentOrder.remainingAmount > 0 ? AppColors.warning : AppColors.success),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),

                      if (_currentOrder.isRefundPending) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                          decoration: BoxDecoration(
                            color: AppColors.warning.withValues(alpha: 0.12),
                            borderRadius: AppSpacing.borderRadiusSm,
                            border: Border.all(color: AppColors.warning),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: const [
                                  Icon(Icons.pending_actions_rounded, color: AppColors.warning, size: 18),
                                  SizedBox(width: AppSpacing.sm),
                                  Text('Refund Pending Disbursement:', style: TextStyle(color: AppColors.warning, fontWeight: FontWeight.bold, fontSize: 13)),
                                ],
                              ),
                              Row(
                                children: [
                                  Text(
                                    RegionalFormatter.formatCurrency(_currentOrder.pendingRefundAmount > 0 ? _currentOrder.pendingRefundAmount : (_currentOrder.cancellation?.pendingRefundAmount ?? 0)),
                                    style: const TextStyle(color: AppColors.warning, fontWeight: FontWeight.bold, fontSize: 14),
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  ElevatedButton(
                                    style: ElevatedButton.styleFrom(backgroundColor: AppColors.warning, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4)),
                                    onPressed: _showRecordRefundDialog,
                                    child: const Text('Process Refund', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],

                      const SizedBox(height: AppSpacing.md),

                      // Delivery & Status Section
                      AppCard(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('DELIVERY & HANDOVER STATUS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.secondaryText)),
                                const SizedBox(height: 4),
                                Text(
                                  'Status: ${_currentOrder.deliveryStatusText}',
                                  style: TextStyle(fontWeight: FontWeight.bold, color: _currentOrder.isCompletedSale ? AppColors.success : AppColors.primaryText, fontSize: 13),
                                ),
                                if (_currentOrder.deliveryDate != null)
                                  Text('Delivered on: ${RegionalFormatter.formatShortDate(_currentOrder.deliveryDate!)}', style: const TextStyle(fontSize: 11, color: AppColors.secondaryText)),
                              ],
                            ),
                            if (!_currentOrder.isCancelled)
                              OutlinedButton.icon(
                                onPressed: _showUpdateDeliveryDialog,
                                icon: const Icon(Icons.local_shipping_outlined, size: 15),
                                label: Text(_currentOrder.isCompletedSale ? 'Update Status' : 'Deliver / Handover'),
                              ),
                          ],
                        ),
                      ),

                      const SizedBox(height: AppSpacing.md),

                      // Items List
                      const Text('PURCHASED ITEMS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.secondaryText)),
                      const SizedBox(height: AppSpacing.xs),
                      if (_currentOrder.frameName.isNotEmpty || _currentOrder.lensName.isNotEmpty) ...[
                        if (_currentOrder.frameName.isNotEmpty)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.remove_red_eye_outlined, size: 18, color: AppColors.accent),
                            title: Text(_currentOrder.frameName, style: const TextStyle(fontSize: 13, color: AppColors.primaryText)),
                            subtitle: const Text('Frame Product', style: TextStyle(fontSize: 11, color: AppColors.secondaryText)),
                          ),
                        if (_currentOrder.lensName.isNotEmpty)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.lens_outlined, size: 18, color: AppColors.accent),
                            title: Text(_currentOrder.lensName, style: const TextStyle(fontSize: 13, color: AppColors.primaryText)),
                            subtitle: const Text('Lens Specification', style: TextStyle(fontSize: 11, color: AppColors.secondaryText)),
                          ),
                      ] else ...[
                        ..._currentOrder.items.map((it) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text('${it.title} (Qty: ${it.quantity})', style: const TextStyle(fontSize: 13, color: AppColors.primaryText)),
                          trailing: Text(RegionalFormatter.formatCurrency(it.totalPrice), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.primaryText)),
                        )),
                      ],

                      if (_currentOrder.prescription != null) ...[
                        const SizedBox(height: AppSpacing.md),
                        const Text('OPTICAL PRESCRIPTION', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.secondaryText)),
                        const SizedBox(height: AppSpacing.xs),
                        Container(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: AppSpacing.borderRadiusSm,
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceElevated,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Row(
                                  children: [
                                    SizedBox(width: 32, child: Text('Eye', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.secondaryText))),
                                    SizedBox(width: 6),
                                    Expanded(child: Text('SPH', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.secondaryText))),
                                    SizedBox(width: 6),
                                    Expanded(child: Text('CYL', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.secondaryText))),
                                    SizedBox(width: 6),
                                    Expanded(child: Text('Axis (°)', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.secondaryText))),
                                    SizedBox(width: 6),
                                    Expanded(child: Text('Vision', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.secondaryText))),
                                    SizedBox(width: 6),
                                    Expanded(child: Text('ADD', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.secondaryText))),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  const SizedBox(width: 32, child: Text('RE', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.accent))),
                                  const SizedBox(width: 6),
                                  Expanded(child: Text(_currentOrder.prescription!.rightEye.sph.isEmpty ? '—' : _currentOrder.prescription!.rightEye.sph, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.primaryText))),
                                  const SizedBox(width: 6),
                                  Expanded(child: Text(_currentOrder.prescription!.rightEye.cyl.isEmpty ? '—' : _currentOrder.prescription!.rightEye.cyl, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.primaryText))),
                                  const SizedBox(width: 6),
                                  Expanded(child: Text(_currentOrder.prescription!.rightEye.axis.isEmpty ? '—' : _currentOrder.prescription!.rightEye.axis, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.primaryText))),
                                  const SizedBox(width: 6),
                                  Expanded(child: Text(_currentOrder.prescription!.rightEye.vision.isEmpty ? '—' : _currentOrder.prescription!.rightEye.vision, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.primaryText))),
                                  const SizedBox(width: 6),
                                  Expanded(child: Text(_currentOrder.prescription!.rightEye.add.isEmpty ? '—' : _currentOrder.prescription!.rightEye.add, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.primaryText))),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  const SizedBox(width: 32, child: Text('LE', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.success))),
                                  const SizedBox(width: 6),
                                  Expanded(child: Text(_currentOrder.prescription!.leftEye.sph.isEmpty ? '—' : _currentOrder.prescription!.leftEye.sph, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.primaryText))),
                                  const SizedBox(width: 6),
                                  Expanded(child: Text(_currentOrder.prescription!.leftEye.cyl.isEmpty ? '—' : _currentOrder.prescription!.leftEye.cyl, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.primaryText))),
                                  const SizedBox(width: 6),
                                  Expanded(child: Text(_currentOrder.prescription!.leftEye.axis.isEmpty ? '—' : _currentOrder.prescription!.leftEye.axis, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.primaryText))),
                                  const SizedBox(width: 6),
                                  Expanded(child: Text(_currentOrder.prescription!.leftEye.vision.isEmpty ? '—' : _currentOrder.prescription!.leftEye.vision, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.primaryText))),
                                  const SizedBox(width: 6),
                                  Expanded(child: Text(_currentOrder.prescription!.leftEye.add.isEmpty ? '—' : _currentOrder.prescription!.leftEye.add, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.primaryText))),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],

                      const SizedBox(height: AppSpacing.md),

                      // Payment & Transaction History (Append-only)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('AUDITABLE TRANSACTION HISTORY', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.secondaryText)),
                          Wrap(
                            spacing: AppSpacing.xs,
                            children: [
                              if (!_currentOrder.isCancelled && _currentOrder.remainingAmount > 0)
                                TextButton.icon(
                                  onPressed: _showRecordPaymentDialog,
                                  icon: const Icon(Icons.add_circle_outline_rounded, size: 14),
                                  label: const Text('Record Payment', style: TextStyle(fontSize: 12)),
                                ),
                              if ((_currentOrder.paidAmount - _currentOrder.refundedAmount) > 0)
                                TextButton.icon(
                                  onPressed: _showRecordRefundDialog,
                                  icon: const Icon(Icons.money_off_rounded, size: 14, color: AppColors.error),
                                  label: const Text('Issue Refund', style: TextStyle(fontSize: 12, color: AppColors.error)),
                                ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      if (_currentOrder.payments.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          decoration: BoxDecoration(color: AppColors.surface, borderRadius: AppSpacing.borderRadiusSm),
                          child: Row(
                            children: [
                              const Icon(Icons.info_outline, size: 16, color: AppColors.mutedText),
                              const SizedBox(width: AppSpacing.sm),
                              Text('Initial recorded payment: ${RegionalFormatter.formatCurrency(_currentOrder.paidAmount)} (${_currentOrder.paymentMethodText})', style: const TextStyle(fontSize: 12, color: AppColors.secondaryText)),
                            ],
                          ),
                        )
                      else
                        ..._currentOrder.payments.map((p) {
                          final isRefund = p.type == 'refund';
                          final isCancel = p.type == 'cancellation';
                          final isLoss = p.type == 'loss';
                          final isDelivery = p.type == 'delivery';

                          Color badgeColor = AppColors.success;
                          IconData badgeIcon = Icons.check_circle_outline_rounded;
                          if (isRefund) {
                            badgeColor = AppColors.error;
                            badgeIcon = Icons.money_off_rounded;
                          } else if (isCancel) {
                            badgeColor = AppColors.error;
                            badgeIcon = Icons.cancel_outlined;
                          } else if (isLoss) {
                            badgeColor = AppColors.warning;
                            badgeIcon = Icons.inventory_2_outlined;
                          } else if (isDelivery) {
                            badgeColor = AppColors.info;
                            badgeIcon = Icons.local_shipping_outlined;
                          }

                          return Container(
                            margin: const EdgeInsets.only(bottom: AppSpacing.xs),
                            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                            decoration: BoxDecoration(
                              color: isRefund || isCancel ? AppColors.error.withValues(alpha: 0.06) : AppColors.surface,
                              borderRadius: AppSpacing.borderRadiusSm,
                              border: Border.all(color: isRefund || isCancel ? AppColors.error.withValues(alpha: 0.25) : AppColors.border),
                            ),
                            child: Row(
                              children: [
                                Icon(badgeIcon, color: badgeColor, size: 18),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${p.type.toUpperCase()}${p.notes.isNotEmpty ? ' — ${p.notes}' : ''}',
                                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5, color: AppColors.primaryText),
                                      ),
                                      Text('${RegionalFormatter.formatShortDate(p.date)} by ${p.recordedBy}', style: const TextStyle(fontSize: 11, color: AppColors.secondaryText)),
                                    ],
                                  ),
                                ),
                                if (p.amount > 0)
                                  Text(
                                    '${isRefund ? '-' : (isCancel || isLoss ? '' : '+')}${RegionalFormatter.formatCurrency(p.amount)}',
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isRefund ? AppColors.error : (isLoss ? AppColors.warning : AppColors.success)),
                                  ),
                              ],
                            ),
                          );
                        }),

                      // Cancellation Summary if cancelled
                      if (_currentOrder.isCancelled && _currentOrder.cancellation != null) ...[
                        const SizedBox(height: AppSpacing.md),
                        Container(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          decoration: BoxDecoration(
                            color: AppColors.error.withValues(alpha: 0.08),
                            borderRadius: AppSpacing.borderRadiusSm,
                            border: Border.all(color: AppColors.error.withValues(alpha: 0.4)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    children: const [
                                      Icon(Icons.report_problem_outlined, color: AppColors.error, size: 18),
                                      SizedBox(width: AppSpacing.xs),
                                      Text('CANCELLATION & LOSS AUDIT', style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.error, fontSize: 12)),
                                    ],
                                  ),
                                  TextButton.icon(
                                    onPressed: _showRecordLossDialog,
                                    icon: const Icon(Icons.add_outlined, size: 14),
                                    label: const Text('Add Verified Loss', style: TextStyle(fontSize: 11)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text('Reason: ${_currentOrder.cancellation!.reason}', style: const TextStyle(fontSize: 12.5, color: AppColors.primaryText)),
                              Text('Authorized by: ${_currentOrder.cancellation!.cancelledBy}', style: const TextStyle(fontSize: 11.5, color: AppColors.secondaryText)),
                              const Divider(color: AppColors.border),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text('Refund Paid: ${RegionalFormatter.formatCurrency(_currentOrder.cancellation!.refundAmount)}', style: const TextStyle(fontSize: 12, color: AppColors.primaryText)),
                                  Text('Pending Refund: ${RegionalFormatter.formatCurrency(_currentOrder.cancellation!.pendingRefundAmount)}', style: const TextStyle(fontSize: 12, color: AppColors.warning, fontWeight: FontWeight.bold)),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text('Retained Charge: ${RegionalFormatter.formatCurrency(_currentOrder.cancellation!.nonRefundableCharge)}', style: const TextStyle(fontSize: 12, color: AppColors.secondaryText)),
                                  Text('Actual Loss: ${RegionalFormatter.formatCurrency(_currentOrder.cancellation!.actualLoss)}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.error)),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text('Restocked to Inventory: ${_currentOrder.cancellation!.restocked ? 'Yes' : 'No'}', style: const TextStyle(fontSize: 11.5, color: AppColors.secondaryText)),
                            ],
                          ),
                        ),
                      ],

                      // Verified Losses List if any
                      if (_currentOrder.losses.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.md),
                        const Text('VERIFIED LOSS RECORDS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.secondaryText)),
                        const SizedBox(height: AppSpacing.xs),
                        ..._currentOrder.losses.map((l) => Container(
                          margin: const EdgeInsets.only(bottom: 4),
                          padding: const EdgeInsets.all(AppSpacing.sm),
                          decoration: BoxDecoration(color: AppColors.surface, borderRadius: AppSpacing.borderRadiusSm, border: Border.all(color: AppColors.border)),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('${l.category}: ${l.description}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.primaryText)),
                                  Text('Approved by ${l.approvedBy} • ${RegionalFormatter.formatShortDate(l.recordedAt)}', style: const TextStyle(fontSize: 10.5, color: AppColors.secondaryText)),
                                ],
                              ),
                              Text(RegionalFormatter.formatCurrency(l.amount), style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.error, fontSize: 13)),
                            ],
                          ),
                        )),
                      ],
                    ],
                  ),
                ),
              ),

              const SizedBox(height: AppSpacing.md),
              const Divider(color: AppColors.border),

              // Bottom Actions
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (!_currentOrder.isCancelled)
                    OutlinedButton.icon(
                      onPressed: _showCancelOrderDialog,
                      icon: const Icon(Icons.cancel_outlined, color: AppColors.error, size: 16),
                      label: const Text('Cancel Order', style: TextStyle(color: AppColors.error)),
                      style: OutlinedButton.styleFrom(side: const BorderSide(color: AppColors.error)),
                    )
                  else
                    const SizedBox(),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () {
                          showDialog(
                            context: context,
                            builder: (context) => PdfInvoiceModal(
                              order: _currentOrder,
                              initialTemplate: InvoiceTemplate.detailed,
                            ),
                          );
                        },
                        icon: const Icon(Icons.visibility_outlined, size: 16),
                        label: const Text('With Power'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () {
                          showDialog(
                            context: context,
                            builder: (context) => PdfInvoiceModal(
                              order: _currentOrder,
                              initialTemplate: InvoiceTemplate.customerWithoutPower,
                            ),
                          );
                        },
                        icon: const Icon(Icons.receipt_long_outlined, size: 16),
                        label: const Text('Without Power'),
                      ),
                      PopupMenuButton<InvoiceTemplate>(
                        tooltip: 'Choose invoice to send via WhatsApp',
                        onSelected: (template) {
                          showDialog(
                            context: context,
                            builder: (context) => WhatsAppShareModal(
                              order: _currentOrder,
                              initialTemplate: template,
                            ),
                          );
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: InvoiceTemplate.detailed,
                            child: Text('Send With Lens Power'),
                          ),
                          PopupMenuItem(
                            value: InvoiceTemplate.customerWithoutPower,
                            child: Text('Send Without Lens Power'),
                          ),
                        ],
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: const Color(0xFF25D366),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.chat_rounded, size: 16, color: Colors.white),
                              SizedBox(width: 6),
                              Text('Send via WhatsApp', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
                              SizedBox(width: 2),
                              Icon(Icons.arrow_drop_down, size: 18, color: Colors.white),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
