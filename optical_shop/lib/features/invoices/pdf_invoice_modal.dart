import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';
import '../../providers/app_state_provider.dart';
import '../../data/models/order_model.dart';
import '../../services/pdf_service.dart';
import '../../services/whatsapp_share_service.dart';
import '../../core/theme/app_theme.dart';
import 'invoice_template_selector.dart';
import 'whatsapp_share_modal.dart';

class PdfInvoiceModal extends ConsumerStatefulWidget {
  final OrderModel order;
  final InvoiceTemplate initialTemplate;

  const PdfInvoiceModal({
    super.key,
    required this.order,
    this.initialTemplate = InvoiceTemplate.detailed,
  });

  @override
  ConsumerState<PdfInvoiceModal> createState() => _PdfInvoiceModalState();
}

class _PdfInvoiceModalState extends ConsumerState<PdfInvoiceModal> {
  late InvoiceTemplate _selectedTemplate;

  @override
  void initState() {
    super.initState();
    _selectedTemplate = widget.initialTemplate;
  }

  @override
  Widget build(BuildContext context) {
    final appState = ref.watch(appStateProvider);
    final shop = appState.shopProfile;
    final order = widget.order;
    final pdfFilename = WhatsAppShareService.buildPdfFilename(
      order.invoiceNumber,
      template: _selectedTemplate,
    );

    return Dialog(
      backgroundColor: AppTheme.cardDark,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppTheme.cardBorderDark),
      ),
      child: Container(
        width: 850,
        height: 740,
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            // Modal Top Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Row(
                    children: [
                      const Icon(Icons.picture_as_pdf_rounded, color: AppTheme.accentCyan, size: 24),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          'Invoice Preview — ${order.invoiceNumber}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
                Row(
                  children: [
                    ElevatedButton.icon(
                      onPressed: () async {
                        final bytes = await PdfService.getOrGenerateInvoicePdf(
                          shop: shop,
                          order: order,
                          template: _selectedTemplate,
                        );
                        if (context.mounted) {
                          showDialog(
                            context: context,
                            builder: (context) => WhatsAppShareModal(
                              order: order,
                              existingPdfBytes: bytes,
                              initialTemplate: _selectedTemplate,
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.chat_rounded, size: 16),
                      label: const Text('Send via WhatsApp', style: TextStyle(fontWeight: FontWeight.bold)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF25D366),
                        foregroundColor: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 12),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.grey),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Two-option Invoice Template Selector
            InvoiceTemplateSelector(
              selectedTemplate: _selectedTemplate,
              onChanged: (template) {
                setState(() {
                  _selectedTemplate = template;
                });
              },
            ),
            const SizedBox(height: 12),

            // Live PDF Preview Widget (uses selected template for preview, print, download & share)
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: PdfPreview(
                  key: ValueKey(_selectedTemplate),
                  build: (format) => PdfService.getOrGenerateInvoicePdf(
                    shop: shop,
                    order: order,
                    template: _selectedTemplate,
                  ),
                  allowPrinting: true,
                  allowSharing: true,
                  canChangeOrientation: false,
                  canChangePageFormat: false,
                  pdfFileName: pdfFilename,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
