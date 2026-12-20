import 'dart:io' as io;
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../data/models/order_model.dart';
import '../data/models/shop_profile_model.dart';
import 'pdf_service.dart';

enum WhatsAppShareStatus {
  success,
  dismissed,
  unavailable,
  error,
}

class WhatsAppShareResult {
  final WhatsAppShareStatus status;
  final String message;
  final bool didOpenShare;

  const WhatsAppShareResult({
    required this.status,
    required this.message,
    this.didOpenShare = false,
  });
}

/// Service handling free WhatsApp and Native Bill Sharing for Optical Shop Invoices.
/// Reuses existing PDF generator (PdfService) and does NOT create duplicate orders.
class WhatsAppShareService {
  /// Default marketing message template required by specification.
  static const String defaultMarketingTemplate = '''Namaskaar! 🙏

Thank you for choosing {SHOP_NAME}. 💙

👓 Discover stylish frames and quality lenses for your everyday vision needs.

Visit us again to explore our latest eyewear collection!

Your vision, our priority. ✨''';

  /// Backward-compatible alias for default marketing template.
  static const String defaultTemplate = defaultMarketingTemplate;

  /// Safe fallback when shop name is missing or empty.
  static const String defaultShopNameFallback = 'our optical store';

  /// Resolves the shop name safely, returning the fallback if missing.
  static String resolveShopName(ShopProfileModel? shop) {
    if (shop != null && shop.shopName.trim().isNotEmpty) {
      return shop.shopName.trim();
    }
    return defaultShopNameFallback;
  }

  /// Generates the prepared marketing message replacing {SHOP_NAME} with dynamic shop name.
  /// Does NOT include invoice numbers, billing totals, balance, or customer personal info.
  static String buildMarketingMessage({
    ShopProfileModel? shop,
    String? shopName,
    String? customTemplate,
  }) {
    String resolvedName = '';
    if (shopName != null && shopName.trim().isNotEmpty) {
      resolvedName = shopName.trim();
    } else if (shop != null && shop.shopName.trim().isNotEmpty) {
      resolvedName = shop.shopName.trim();
    }

    if (resolvedName.isEmpty) {
      resolvedName = defaultShopNameFallback;
    }

    final template = (customTemplate != null && customTemplate.trim().isNotEmpty)
        ? customTemplate
        : defaultMarketingTemplate;

    return template
        .replaceAll('{SHOP_NAME}', resolvedName)
        .replaceAll('{shopName}', resolvedName);
  }

  /// Builds the marketing message for an order.
  /// Replaces {SHOP_NAME} with the shop's saved name or safe fallback.
  static String buildMessage({
    required ShopProfileModel shop,
    OrderModel? order,
    String? customTemplate,
  }) {
    return buildMarketingMessage(
      shop: shop,
      customTemplate: customTemplate,
    );
  }

  /// Cleans phone number by removing non-digits and ensuring country code 91 for Indian numbers.
  /// Does NOT blindly prepend 91 if a country code or 91 is already present.
  static String cleanPhoneNumber(String phone) {
    var raw = phone.trim();
    if (raw.isEmpty) return '';

    // Remove leading '+' if present
    if (raw.startsWith('+')) {
      raw = raw.substring(1);
    }

    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return '';

    // If starts with 0091 followed by 10 digits
    if (digits.length == 14 && digits.startsWith('0091')) {
      return digits.substring(2);
    }

    // If 10-digit Indian phone number without country code
    if (digits.length == 10) {
      return '91$digits';
    }

    // If starting with 0 followed by 10 digits (e.g. 09876543210)
    if (digits.length == 11 && digits.startsWith('0')) {
      return '91${digits.substring(1)}';
    }

    // If already 12 digits starting with 91, return as is (do not double prepend)
    if (digits.length == 12 && digits.startsWith('91')) {
      return digits;
    }

    return digits;
  }

  /// Checks if the phone number is valid for WhatsApp.
  /// Validates length (10-15 digits) and verifies 10-digit Indian mobile series (6-9).
  static bool isValidPhoneNumber(String phone) {
    final cleaned = cleanPhoneNumber(phone);
    if (cleaned.length < 10 || cleaned.length > 15) return false;

    // For 12-digit Indian numbers starting with 91, verify standard 10-digit mobile series [6-9]
    if (cleaned.length == 12 && cleaned.startsWith('91')) {
      final nationalPart = cleaned.substring(2);
      return RegExp(r'^[6-9][0-9]{9}$').hasMatch(nationalPart);
    }

    // For 10-digit numbers before prefix
    if (cleaned.length == 10) {
      return RegExp(r'^[6-9][0-9]{9}$').hasMatch(cleaned);
    }

    return true;
  }

  /// Verifies that the PDF bytes are valid and belong to a valid PDF document.
  static bool verifyPdfBytes(Uint8List? bytes) {
    if (bytes == null || bytes.isEmpty) return false;
    // PDF Magic bytes: %PDF- (0x25, 0x50, 0x44, 0x46, 0x2D)
    if (bytes.length < 5) return false;
    return bytes[0] == 0x25 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x44 &&
        bytes[3] == 0x46 &&
        bytes[4] == 0x2D;
  }

  /// Retrieves or generates the invoice PDF bytes using the existing generator.
  /// Reuses cached PDF bytes when available to eliminate loading latency.
  static Future<Uint8List> getExistingInvoicePdf({
    required ShopProfileModel shop,
    required OrderModel order,
    InvoiceTemplate template = InvoiceTemplate.detailed,
  }) async {
    // Reuses the cached or existing generator without altering styling or calculations
    final bytes = await PdfService.getOrGenerateInvoicePdf(
      shop: shop,
      order: order,
      template: template,
    );
    if (!verifyPdfBytes(bytes)) {
      throw Exception('Generated PDF failed integrity verification (invalid PDF header).');
    }
    return bytes;
  }

  /// Builds the downloadable/shareable PDF file name for the selected template.
  static String buildPdfFilename(
    String invoiceNumber, {
    InvoiceTemplate template = InvoiceTemplate.detailed,
  }) {
    final sanitizedNumber = invoiceNumber.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
    return template == InvoiceTemplate.customerWithoutPower
        ? 'Invoice_${sanitizedNumber}_Customer.pdf'
        : 'Invoice_$sanitizedNumber.pdf';
  }

  /// Prepares the XFile attachment for native sharing.
  /// Reuses existing file on disk if available to avoid redundant disk I/O.
  static XFile createPdfXFile(
    Uint8List bytes,
    String invoiceNumber, {
    String? filePath,
    InvoiceTemplate template = InvoiceTemplate.detailed,
  }) {
    final filename = buildPdfFilename(invoiceNumber, template: template);
    if (filePath != null && !kIsWeb) {
      try {
        final existingFile = io.File(filePath);
        if (existingFile.existsSync() && existingFile.lengthSync() == bytes.length) {
          return XFile(existingFile.path, name: filename, mimeType: 'application/pdf');
        }
      } catch (_) {}
    }

    if (kIsWeb) {
      return XFile.fromData(
        bytes,
        name: filename,
        mimeType: 'application/pdf',
      );
    }

    try {
      final tempDir = io.Directory.systemTemp;
      final sep = io.Platform.pathSeparator;
      final file = io.File('${tempDir.path}$sep$filename');
      if (!file.existsSync() || file.lengthSync() != bytes.length) {
        file.writeAsBytesSync(bytes, flush: true);
      }
      return XFile(file.path, name: filename, mimeType: 'application/pdf');
    } catch (_) {
      return XFile.fromData(
        bytes,
        name: filename,
        mimeType: 'application/pdf',
      );
    }
  }

  /// Shares the invoice PDF and prefilled message using native share sheet.
  /// User can select WhatsApp from the native share sheet.
  static Future<WhatsAppShareResult> shareViaNativeSheet({
    required ShopProfileModel shop,
    required OrderModel order,
    required String message,
    Uint8List? preloadedPdfBytes,
    InvoiceTemplate template = InvoiceTemplate.detailed,
    Rect? sharePositionOrigin,
  }) async {
    try {
      // Security check: verify invoice belongs to the active shop if shopId is provided
      if (order.shopId.isNotEmpty &&
          shop.shopId.isNotEmpty &&
          order.shopId != shop.shopId) {
        return const WhatsAppShareResult(
          status: WhatsAppShareStatus.error,
          message: 'Security error: Invoice does not belong to the active shop.',
        );
      }

      final bytes = preloadedPdfBytes ??
          await getExistingInvoicePdf(
            shop: shop,
            order: order,
            template: template,
          );

      if (!verifyPdfBytes(bytes)) {
        return const WhatsAppShareResult(
          status: WhatsAppShareStatus.error,
          message: 'The invoice PDF attachment is corrupted or invalid.',
        );
      }

      final filename = buildPdfFilename(order.invoiceNumber, template: template);
      final cachedFilePath = PdfService.getCachedFilePath(
        shop: shop,
        order: order,
        template: template,
      );
      final xFile = createPdfXFile(
        bytes,
        order.invoiceNumber,
        filePath: cachedFilePath,
        template: template,
      );

      final result = await SharePlus.instance.share(
        ShareParams(
          files: [xFile],
          text: message,
          subject: 'Invoice ${order.invoiceNumber} — ${resolveShopName(shop)}',
          sharePositionOrigin: sharePositionOrigin,
          fileNameOverrides: [filename],
        ),
      );

      switch (result.status) {
        case ShareResultStatus.success:
          return const WhatsAppShareResult(
            status: WhatsAppShareStatus.success,
            message: 'Invoice shared successfully. Please confirm send in WhatsApp.',
            didOpenShare: true,
          );
        case ShareResultStatus.dismissed:
          return const WhatsAppShareResult(
            status: WhatsAppShareStatus.dismissed,
            message: 'Share sheet was closed without selecting an app.',
            didOpenShare: true,
          );
        case ShareResultStatus.unavailable:
          return const WhatsAppShareResult(
            status: WhatsAppShareStatus.unavailable,
            message: 'Native sharing is not available on this device.',
          );
      }
    } catch (e) {
      return WhatsAppShareResult(
        status: WhatsAppShareStatus.error,
        message: 'Could not complete sharing: ${e.toString()}',
      );
    }
  }

  /// Opens WhatsApp direct chat using universal wa.me link with the prefilled message.
  static Future<bool> openWhatsAppDirectChat({
    required String phone,
    required String message,
  }) async {
    final cleaned = cleanPhoneNumber(phone);
    if (cleaned.isEmpty) return false;

    final encodedMessage = Uri.encodeComponent(message);
    final waUrl = Uri.parse('https://wa.me/$cleaned?text=$encodedMessage');

    try {
      return await launchUrl(
        waUrl,
        mode: LaunchMode.externalApplication,
      );
    } catch (e) {
      debugPrint('WhatsApp launch error: $e');
      return false;
    }
  }
}
