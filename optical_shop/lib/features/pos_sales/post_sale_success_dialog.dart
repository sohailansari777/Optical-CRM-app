import 'package:flutter/material.dart';
import '../../data/models/order_model.dart';
import '../../services/pdf_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/regional_formatter.dart';
import '../invoices/invoice_template_selector.dart';
import '../invoices/whatsapp_share_modal.dart';
import '../invoices/pdf_invoice_modal.dart';

/// Post-sale success dialog displayed immediately after a bill is saved.
/// Offers direct 1-tap WhatsApp sharing and PDF preview with template selection.
class PostSaleSuccessDialog extends StatefulWidget {
  final OrderModel order;
  final VoidCallback? onDone;

  const PostSaleSuccessDialog({
    super.key,
    required this.order,
    this.onDone,
  });

  @override
  State<PostSaleSuccessDialog> createState() => _PostSaleSuccessDialogState();
}

class _PostSaleSuccessDialogState extends State<PostSaleSuccessDialog> {
  static const Color _whatsAppGreen = Color(0xFF25D366);
  InvoiceTemplate _selectedTemplate = InvoiceTemplate.detailed;

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 600;

    return Dialog(
      backgroundColor: AppTheme.cardDark,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppTheme.cardBorderDark),
      ),
      insetPadding: EdgeInsets.symmetric(
        horizontal: isMobile ? 16 : 40,
        vertical: 24,
      ),
      child: Container(
        width: 540,
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Success Celebration Icon & Title
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: AppColors.success.withValues(alpha: 0.15),
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.success.withValues(alpha: 0.4), width: 2),
              ),
              child: const Icon(
                Icons.check_circle_rounded,
                color: AppColors.success,
                size: 36,
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Bill Created Successfully!',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Invoice #${order.invoiceNumber} is saved and ready to share',
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.secondaryText,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 18),

            // Bill Summary Details Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Customer Name',
                        style: TextStyle(color: AppColors.secondaryText, fontSize: 12),
                      ),
                      Text(
                        order.customerName,
                        style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primaryText, fontSize: 13),
                      ),
                    ],
                  ),
                  if (order.customerPhone.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Phone (WhatsApp)',
                          style: TextStyle(color: AppColors.secondaryText, fontSize: 12),
                        ),
                        Text(
                          order.customerPhone,
                          style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.primaryText, fontSize: 12.5),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 8),
                  const Divider(color: AppColors.border, height: 1),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Total Bill Amount',
                        style: TextStyle(color: AppColors.secondaryText, fontSize: 12),
                      ),
                      Text(
                        RegionalFormatter.formatCurrency(order.netTotal),
                        style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.accent, fontSize: 14),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Paid Amount',
                        style: TextStyle(color: AppColors.secondaryText, fontSize: 12),
                      ),
                      Text(
                        RegionalFormatter.formatCurrency(order.paidAmount),
                        style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.success, fontSize: 13),
                      ),
                    ],
                  ),
                  if (order.remainingAmount > 0) ...[
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Balance Due',
                          style: TextStyle(color: AppColors.warning, fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                        Text(
                          RegionalFormatter.formatCurrency(order.remainingAmount),
                          style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.warning, fontSize: 13),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Invoice Template Selector (With Power vs Without Power)
            InvoiceTemplateSelector(
              selectedTemplate: _selectedTemplate,
              onChanged: (template) => setState(() => _selectedTemplate = template),
            ),
            const SizedBox(height: 16),

            // Primary Action: Send via WhatsApp
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.pop(context); // Close success dialog
                  showDialog(
                    context: context,
                    builder: (ctx) => WhatsAppShareModal(
                      order: order,
                      initialTemplate: _selectedTemplate,
                      onShareCompleted: widget.onDone,
                    ),
                  );
                },
                icon: const Icon(Icons.chat_rounded, size: 20, color: Colors.white),
                label: const Text(
                  'Send via WhatsApp',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: Colors.white,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _whatsAppGreen,
                  elevation: 2,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
            const SizedBox(height: 10),

            // Secondary Actions Row: View PDF / Done
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      showDialog(
                        context: context,
                        builder: (ctx) => PdfInvoiceModal(
                          order: order,
                          initialTemplate: _selectedTemplate,
                        ),
                      );
                    },
                    icon: const Icon(Icons.picture_as_pdf_rounded, size: 16),
                    label: const Text('View PDF'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextButton(
                    onPressed: () {
                      Navigator.pop(context);
                      widget.onDone?.call();
                    },
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: const Text(
                      'Done',
                      style: TextStyle(
                        color: AppColors.secondaryText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
