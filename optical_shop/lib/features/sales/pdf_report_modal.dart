import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';
import '../../providers/app_state_provider.dart';
import '../../data/models/order_model.dart';
import '../../services/pdf_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_colors.dart';

class PdfReportModal extends ConsumerWidget {
  final String periodTitle;
  final List<OrderModel> orders;

  const PdfReportModal({
    super.key,
    required this.periodTitle,
    required this.orders,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appState = ref.watch(appStateProvider);
    final shop = appState.shopProfile;

    final sanitizedTitle = periodTitle.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
    final filename = 'Sales_Records_$sanitizedTitle.pdf';

    return Dialog(
      backgroundColor: AppTheme.cardDark,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppTheme.cardBorderDark),
      ),
      child: Container(
        width: 1000,
        height: 750,
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(Icons.picture_as_pdf_rounded, color: AppColors.accent, size: 24),
                    const SizedBox(width: 10),
                    Text(
                      'Sales Records Report — $periodTitle',
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                  ],
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.grey),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: PdfPreview(
                  build: (format) => PdfService.generateSalesRecordsReportPdf(
                    shop: shop,
                    periodTitle: periodTitle,
                    orders: orders,
                  ),
                  allowPrinting: true,
                  allowSharing: true,
                  canChangeOrientation: true,
                  canChangePageFormat: false,
                  pdfFileName: filename,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
