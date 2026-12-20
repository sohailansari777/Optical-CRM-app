import 'dart:convert';
import 'dart:io' as io;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../core/utils/kolkata_time.dart';
import '../data/models/shop_profile_model.dart';
import '../data/models/order_model.dart';
import '../data/models/customer_model.dart';

/// Supported invoice PDF templates.
enum InvoiceTemplate {
  detailed,
  customerWithoutPower;

  String get label {
    switch (this) {
      case InvoiceTemplate.detailed:
        return 'Detailed Invoice – With Lens Power';
      case InvoiceTemplate.customerWithoutPower:
        return 'Customer Invoice – Without Lens Power';
    }
  }

  bool get includePrescription => this == InvoiceTemplate.detailed;
}

/// In-memory cached record for an invoice PDF.
class CachedPdfRecord {
  final String shopId;
  final String orderId;
  final String invoiceNumber;
  final InvoiceTemplate template;
  final String fingerprint;
  final Uint8List bytes;
  final String? filePath;
  final DateTime cachedAt;

  const CachedPdfRecord({
    required this.shopId,
    required this.orderId,
    required this.invoiceNumber,
    this.template = InvoiceTemplate.detailed,
    required this.fingerprint,
    required this.bytes,
    this.filePath,
    required this.cachedAt,
  });
}

class PdfService {
  // In-memory cache for generated PDF bytes (fastest retrieval, 0-1ms)
  static final Map<String, CachedPdfRecord> _pdfCache = {};

  // In-memory cache for decoded/fetched shop logo bytes
  static final Map<String, Uint8List> _logoBytesCache = {};

  static String _buildCacheKey(
    String shopId,
    String orderId, [
    InvoiceTemplate template = InvoiceTemplate.detailed,
  ]) {
    return '${shopId.trim()}_${orderId.trim()}_${template.name}';
  }

  /// Computes a content-sensitive fingerprint of shop & order data.
  /// Any change in financial numbers, status, template, or shop branding alters this fingerprint.
  static String computeFingerprint({
    required ShopProfileModel shop,
    required OrderModel order,
    CustomerModel? customer,
    InvoiceTemplate template = InvoiceTemplate.detailed,
  }) {
    return [
      'v2_ref_design',
      template.name,
      shop.shopId,
      shop.shopName,
      shop.address,
      shop.phone,
      shop.resolvedLogoUrl,
      shop.invoiceTerms,
      shop.invoiceFooter,
      order.id,
      order.invoiceNumber,
      order.customerName,
      order.customerPhone,
      order.customerAddress,
      order.netTotal,
      order.paidAmount,
      order.remainingAmount,
      order.paymentStatus.name,
      order.payments.length,
      order.items.length,
      order.orderDate.millisecondsSinceEpoch,
      customer?.address ?? '',
    ].join('|');
  }

  /// High-performance invoice PDF retrieval.
  /// Reuses verified cached PDF bytes if still valid and unchanged,
  /// avoiding redundant generation on modal openings, preview rebuilds, and sharing.
  static Future<Uint8List> getOrGenerateInvoicePdf({
    required ShopProfileModel shop,
    required OrderModel order,
    CustomerModel? customer,
    InvoiceTemplate template = InvoiceTemplate.detailed,
    bool forceRegenerate = false,
  }) async {
    // Multi-shop security validation: invoice must match active shop
    if (order.shopId.isNotEmpty &&
        shop.shopId.isNotEmpty &&
        order.shopId != shop.shopId) {
      throw Exception('Security violation: Cannot access invoice from another shop.');
    }

    final key = _buildCacheKey(shop.shopId, order.id, template);
    final currentFingerprint = computeFingerprint(
      shop: shop,
      order: order,
      customer: customer,
      template: template,
    );

    if (!forceRegenerate && _pdfCache.containsKey(key)) {
      final cached = _pdfCache[key]!;
      // Multi-shop isolation & data freshness verification
      if (cached.shopId == shop.shopId &&
          cached.orderId == order.id &&
          cached.template == template &&
          cached.fingerprint == currentFingerprint &&
          cached.bytes.isNotEmpty) {
        return cached.bytes;
      }
    }

    // Generate fresh PDF
    return generateInvoicePdf(
      shop: shop,
      order: order,
      customer: customer,
      template: template,
    );
  }

  /// Invalidate cached PDF for an order (e.g. after payment, cancellation, or edit).
  static void invalidateCache({String? shopId, String? orderId}) {
    if (orderId != null && shopId != null) {
      _pdfCache.removeWhere((k, v) => v.shopId == shopId && v.orderId == orderId);
    } else if (orderId != null) {
      _pdfCache.removeWhere((k, v) => v.orderId == orderId);
    } else if (shopId != null) {
      _pdfCache.removeWhere((k, v) => v.shopId == shopId);
    } else {
      _pdfCache.clear();
    }
  }

  /// Clear all cached PDFs and logos across all shops.
  static void clearAllCache() {
    _pdfCache.clear();
    _logoBytesCache.clear();
  }

  /// Clear cached logo bytes.
  static void clearLogoCache([String? url]) {
    if (url != null) {
      _logoBytesCache.remove(url);
    } else {
      _logoBytesCache.clear();
    }
  }

  /// Checks if a valid cached PDF exists for the given order, shop, and template.
  static bool isPdfCached({
    required ShopProfileModel shop,
    required OrderModel order,
    CustomerModel? customer,
    InvoiceTemplate template = InvoiceTemplate.detailed,
  }) {
    final key = _buildCacheKey(shop.shopId, order.id, template);
    if (!_pdfCache.containsKey(key)) return false;
    final cached = _pdfCache[key]!;
    final currentFingerprint = computeFingerprint(
      shop: shop,
      order: order,
      customer: customer,
      template: template,
    );
    return cached.shopId == shop.shopId &&
        cached.orderId == order.id &&
        cached.template == template &&
        cached.fingerprint == currentFingerprint &&
        cached.bytes.isNotEmpty;
  }

  /// Returns the cached file path if available on disk.
  static String? getCachedFilePath({
    required ShopProfileModel shop,
    required OrderModel order,
    InvoiceTemplate template = InvoiceTemplate.detailed,
  }) {
    final key = _buildCacheKey(shop.shopId, order.id, template);
    return _pdfCache[key]?.filePath;
  }

  // Reference Design Palette Constants
  static final PdfColor _navyHeading = PdfColor.fromHex('#002080');
  static final PdfColor _darkBlue = PdfColor.fromHex('#0F2942');
  static final PdfColor _navyAccent = PdfColor.fromHex('#1E3A8A');
  static final PdfColor _lightBlueBg = PdfColor.fromHex('#F0F7FF');
  static final PdfColor _lightBlueHeaderBg = PdfColor.fromHex('#EBF3FC');
  static final PdfColor _lightBlueBorder = PdfColor.fromHex('#D0E2F7');
  static final PdfColor _tableHeaderBg = PdfColor.fromHex('#ECEFF1');
  static final PdfColor _grayBorder = PdfColor.fromHex('#E0E0E0');
  static final PdfColor _textPrimary = PdfColor.fromHex('#1E293B');
  static final PdfColor _textSecondary = PdfColor.fromHex('#4B5563');
  static final PdfColor _textMuted = PdfColor.fromHex('#94A3B8');

  // Status Badge Colors matching reference design
  static final PdfColor _badgePaidBg = PdfColor.fromHex('#D4F7DC');
  static final PdfColor _badgePaidBorder = PdfColor.fromHex('#86EFAC');
  static final PdfColor _badgePaidText = PdfColor.fromHex('#166534');

  static final PdfColor _statusPaidBg = PdfColor.fromHex('#DCFCE7');
  static final PdfColor _statusPaidText = PdfColor.fromHex('#166534');

  static final PdfColor _statusPartialBg = PdfColor.fromHex('#FEF3C7');
  static final PdfColor _statusPartialBorder = PdfColor.fromHex('#FCD34D');
  static final PdfColor _statusPartialText = PdfColor.fromHex('#9A3412');

  static final PdfColor _statusUnpaidBg = PdfColor.fromHex('#F1F5F9');
  static final PdfColor _statusUnpaidBorder = PdfColor.fromHex('#CBD5E1');
  static final PdfColor _statusUnpaidText = PdfColor.fromHex('#475569');

  // Vector SVG Path for Indian Rupee Symbol (₹)
  static const String _rupeePath =
      'M18 6H6V4h12v2zm0 3H6V7h12v2zm-6 2c2.2 0 4-1.8 4-4H6v2h6c1.1 0 2 .9 2 2s-.9 2-2 2H6v2h4.5l5.5 7h2.5l-6-7.6c2.1-.4 3.5-2.2 3.5-4.4z';

  static pw.Widget _rupeeIcon({double size = 8.5, PdfColor? color}) {
    final effectiveColor = color ?? _textPrimary;
    final hex = effectiveColor.toHex().replaceFirst('#', '');
    return pw.Container(
      width: size,
      height: size,
      margin: const pw.EdgeInsets.only(right: 2),
      child: pw.SvgImage(
        svg: '<svg viewBox="0 0 24 24"><path fill="#$hex" d="$_rupeePath"/></svg>',
      ),
    );
  }

  static String _formatIndianCurrency(double value) {
    final parts = value.toStringAsFixed(2).split('.');
    final whole = parts[0];
    final dec = parts[1];

    if (whole.length <= 3) {
      return '$whole.$dec';
    }
    final last3 = whole.substring(whole.length - 3);
    var remaining = whole.substring(0, whole.length - 3);
    final chunks = <String>[];
    while (remaining.length > 2) {
      chunks.insert(0, remaining.substring(remaining.length - 2));
      remaining = remaining.substring(0, remaining.length - 2);
    }
    if (remaining.isNotEmpty) {
      chunks.insert(0, remaining);
    }
    return '${chunks.join(',')},$last3.$dec';
  }

  static pw.Widget _formatPrice(
    double amount, {
    double fontSize = 8.5,
    pw.FontWeight fontWeight = pw.FontWeight.normal,
    PdfColor? color,
    bool isNegative = false,
  }) {
    final effectiveColor = color ?? _textPrimary;
    return pw.Row(
      mainAxisSize: pw.MainAxisSize.min,
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        if (isNegative)
          pw.Text(
            '- ',
            style: pw.TextStyle(fontSize: fontSize, fontWeight: fontWeight, color: effectiveColor),
          ),
        _rupeeIcon(size: fontSize * 0.88, color: effectiveColor),
        pw.Text(
          _formatIndianCurrency(amount.abs()),
          style: pw.TextStyle(fontSize: fontSize, fontWeight: fontWeight, color: effectiveColor),
        ),
      ],
    );
  }

  static pw.Widget _buildStatusBadge(PaymentStatus status) {
    PdfColor bg;
    PdfColor border;
    PdfColor text;
    String label;

    switch (status) {
      case PaymentStatus.paid:
        bg = _badgePaidBg;
        border = _badgePaidBorder;
        text = _badgePaidText;
        label = 'PAID';
        break;
      case PaymentStatus.partiallyPaid:
        bg = _statusPartialBg;
        border = _statusPartialBorder;
        text = _statusPartialText;
        label = 'PARTIALLY PAID';
        break;
      case PaymentStatus.pending:
        bg = _statusUnpaidBg;
        border = _statusUnpaidBorder;
        text = _statusUnpaidText;
        label = 'UNPAID';
        break;
      case PaymentStatus.refundPending:
        bg = _statusPartialBg;
        border = _statusPartialBorder;
        text = _statusPartialText;
        label = 'REFUND PENDING';
        break;
      case PaymentStatus.partiallyRefunded:
        bg = _statusPartialBg;
        border = _statusPartialBorder;
        text = _statusPartialText;
        label = 'PARTIALLY REFUNDED';
        break;
      case PaymentStatus.refunded:
        bg = PdfColor.fromHex('#FEE2E2');
        border = PdfColor.fromHex('#FCA5A5');
        text = PdfColor.fromHex('#991B1B');
        label = 'REFUNDED';
        break;
    }

    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: pw.BoxDecoration(
        color: bg,
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
        border: pw.Border.all(color: border, width: 0.5),
      ),
      child: pw.Text(
        label,
        style: pw.TextStyle(
          fontSize: 8,
          fontWeight: pw.FontWeight.bold,
          color: text,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  static String _formatInvoiceDate(DateTime dt) {
    final kolkataDt = KolkataTime.toKolkata(dt);
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${kolkataDt.day} ${months[kolkataDt.month - 1]} ${kolkataDt.year}';
  }

  static String _formatCategory(String cat) {
    final trimmed = cat.trim();
    if (trimmed.isEmpty) return 'General';
    final lower = trimmed.toLowerCase();
    if (lower == 'frames' || lower == 'frame') return 'Frame';
    if (lower == 'lenses' || lower == 'lens') return 'Lens';
    if (lower == 'contact lens' || lower == 'contact lenses' || lower == 'contacts') return 'Contact Lens';
    if (lower == 'sunglass' || lower == 'sunglasses') return 'Sunglasses';
    if (lower == 'accessories' || lower == 'accessory') return 'Accessory';
    return trimmed[0].toUpperCase() + trimmed.substring(1);
  }

  static String _formatOpticalPower(String? raw) {
    if (raw == null || raw.trim().isEmpty || raw.trim() == '-') return '-';
    final trimmed = raw.trim();
    final normalized = trimmed.replaceAll('−', '-');
    final numVal = double.tryParse(normalized);
    if (numVal != null) {
      if (numVal == 0) return '0.00';
      final sign = numVal > 0 ? '+' : '';
      return '$sign${numVal.toStringAsFixed(2)}';
    }
    return trimmed;
  }

  static String _formatAxis(String? raw) {
    if (raw == null || raw.trim().isEmpty || raw.trim() == '-') return '-';
    final trimmed = raw.trim();
    if (trimmed.endsWith('°') || trimmed.toLowerCase().endsWith('deg')) {
      return trimmed;
    }
    final numVal = int.tryParse(trimmed);
    if (numVal != null) {
      return '$numVal';
    }
    return trimmed;
  }

  static String _formatOptionalValue(String? raw) {
    if (raw == null || raw.trim().isEmpty || raw.trim() == '-') return '-';
    return raw.trim();
  }

  static String _sanitizePdfText(String text) {
    return text.replaceAll('—', '-').replaceAll('–', '-');
  }

  static pw.Widget _buildSectionHeaderBanner(String title) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 5.5),
      decoration: pw.BoxDecoration(
        color: _lightBlueHeaderBg,
        border: pw.Border.all(color: _grayBorder, width: 0.5),
      ),
      child: pw.Text(
        title,
        style: pw.TextStyle(
          fontSize: 8.5,
          fontWeight: pw.FontWeight.bold,
          color: _navyHeading,
          letterSpacing: 0.4,
        ),
      ),
    );
  }

  static pw.Widget _buildDetailRow({
    required String label,
    required String value,
    pw.Widget? customValueWidget,
    double labelWidth = 50,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2.5),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.SizedBox(
            width: labelWidth,
            child: pw.Text(
              label,
              style: pw.TextStyle(
                fontSize: 8.5,
                color: _textSecondary,
              ),
            ),
          ),
          pw.Text(
            ':  ',
            style: pw.TextStyle(
              fontSize: 8.5,
              color: _textSecondary,
            ),
          ),
          if (customValueWidget != null)
            customValueWidget
          else
            pw.Expanded(
              child: pw.Text(
                value.trim().isNotEmpty ? value.trim() : '-',
                style: pw.TextStyle(
                  fontSize: 8.5,
                  fontWeight: pw.FontWeight.normal,
                  color: _textPrimary,
                ),
                maxLines: 2,
              ),
            ),
        ],
      ),
    );
  }

  static pw.Widget _buildTableCell(
    String text, {
    bool isHeader = false,
    pw.TextAlign align = pw.TextAlign.left,
    double fontSize = 8.0,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5.5),
      child: pw.Text(
        text,
        style: pw.TextStyle(
          fontSize: fontSize,
          fontWeight: isHeader ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: isHeader ? _navyHeading : _textPrimary,
        ),
        textAlign: align,
      ),
    );
  }

  static pw.Widget _buildTotalLine({
    required String label,
    required double amount,
    bool isNegative = false,
    bool isBold = false,
    PdfColor? labelColor,
    PdfColor? amountColor,
    double fontSize = 8.5,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2.2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: fontSize,
              fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
              color: labelColor ?? _textSecondary,
            ),
          ),
          _formatPrice(
            amount,
            fontSize: fontSize,
            fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
            color: amountColor ?? _textPrimary,
            isNegative: isNegative,
          ),
        ],
      ),
    );
  }

  static Future<Uint8List> generateInvoicePdf({
    required ShopProfileModel shop,
    required OrderModel order,
    CustomerModel? customer,
    InvoiceTemplate template = InvoiceTemplate.detailed,
    bool compress = true,
  }) async {
    final pdf = pw.Document(compress: compress);

    // Load custom shop logo if available (using memory cache to avoid repeated HTTP fetches & base64 decodes)
    pw.MemoryImage? logoImage;
    if (shop.hasCustomLogo) {
      try {
        final url = shop.resolvedLogoUrl;
        Uint8List? cachedLogoBytes = _logoBytesCache[url];
        if (cachedLogoBytes == null || cachedLogoBytes.isEmpty) {
          if (url.startsWith('data:image/')) {
            final commaIdx = url.indexOf(',');
            final base64Str = commaIdx != -1 ? url.substring(commaIdx + 1) : url;
            cachedLogoBytes = base64Decode(base64Str);
          } else if (url.startsWith('http://') || url.startsWith('https://')) {
            final res = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 4));
            if (res.statusCode == 200 && res.bodyBytes.isNotEmpty) {
              cachedLogoBytes = res.bodyBytes;
            }
          }
          if (cachedLogoBytes != null && cachedLogoBytes.isNotEmpty) {
            _logoBytesCache[url] = cachedLogoBytes;
          }
        }
        if (cachedLogoBytes != null && cachedLogoBytes.isNotEmpty) {
          logoImage = pw.MemoryImage(cachedLogoBytes);
        }
      } catch (_) {
        // Fall back gracefully if logo network fetch fails
      }
    }

    // Resolve address
    final resolvedAddress = order.customerAddress.trim().isNotEmpty
        ? order.customerAddress.trim()
        : (customer?.address.trim().isNotEmpty == true ? customer!.address.trim() : '');

    // Check if prescription has PD recorded (only evaluated for Detailed template)
    final includePrescription = template.includePrescription && order.prescription != null;
    final hasPd = includePrescription &&
        (order.prescription!.rightEye.pd.trim().isNotEmpty ||
            order.prescription!.leftEye.pd.trim().isNotEmpty);

    // Prepare purchased items list
    final displayItems = <({
      String title,
      String category,
      int quantity,
    })>[];

    if (order.items.isNotEmpty) {
      for (final item in order.items) {
        displayItems.add((
          title: item.title,
          category: _formatCategory(item.category),
          quantity: item.quantity,
        ));
      }
    } else {
      if (order.frameName.trim().isNotEmpty) {
        displayItems.add((
          title: order.frameName.trim(),
          category: 'Frame',
          quantity: 1,
        ));
      }
      if (order.lensName.trim().isNotEmpty) {
        displayItems.add((
          title: order.lensName.trim(),
          category: 'Lens',
          quantity: 1,
        ));
      }
      if (displayItems.isEmpty) {
        displayItems.add((
          title: 'General Sale',
          category: 'General',
          quantity: 1,
        ));
      }
    }

    // Shop address formatted
    final shopAddressParts = [
      if (shop.address.trim().isNotEmpty) shop.address.trim(),
      if (shop.city.trim().isNotEmpty) shop.city.trim(),
      if (shop.state.trim().isNotEmpty) shop.state.trim(),
      if (shop.pincode.trim().isNotEmpty) shop.pincode.trim(),
    ];
    final formattedShopAddress = shopAddressParts.join(', ');

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 32, vertical: 26),
        build: (pw.Context context) {
          return [
            // 1. Header: Left (Logo & Shop Info), Right (Light-Blue INVOICE Box)
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                // Left: Shop Info & optional Logo
                pw.Expanded(
                  flex: 6,
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      if (logoImage != null)
                        pw.Container(
                          width: 60,
                          height: 60,
                          margin: const pw.EdgeInsets.only(right: 12),
                          child: pw.Image(logoImage, fit: pw.BoxFit.contain),
                        ),
                      pw.Expanded(
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(
                              _sanitizePdfText(shop.shopName.trim().isNotEmpty ? shop.shopName.trim() : 'Optical Shop'),
                              style: pw.TextStyle(
                                fontSize: 18,
                                fontWeight: pw.FontWeight.bold,
                                color: _navyHeading,
                              ),
                            ),
                            if (formattedShopAddress.isNotEmpty) ...[
                              pw.SizedBox(height: 3),
                              pw.Text(
                                _sanitizePdfText(formattedShopAddress),
                                style: pw.TextStyle(fontSize: 8.5, color: _textSecondary),
                              ),
                            ],
                            if (shop.phone.trim().isNotEmpty) ...[
                              pw.SizedBox(height: 2),
                              pw.Text(
                                'Phone: ${shop.phone.trim()}',
                                style: pw.TextStyle(fontSize: 8.5, color: _textSecondary),
                              ),
                            ],
                            if (shop.email.trim().isNotEmpty) ...[
                              pw.SizedBox(height: 2),
                              pw.Text(
                                'Email: ${shop.email.trim()}',
                                style: pw.TextStyle(fontSize: 8.5, color: _textSecondary),
                              ),
                            ],
                            if (shop.gstNumber.trim().isNotEmpty) ...[
                              pw.SizedBox(height: 2),
                              pw.Text(
                                'GSTIN: ${shop.gstNumber.trim()}',
                                style: pw.TextStyle(fontSize: 8.5, color: _textSecondary),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                pw.SizedBox(width: 14),
                // Right: INVOICE Card Container (Light-Blue Tinted Box)
                pw.Container(
                  width: 175,
                  padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: pw.BoxDecoration(
                    color: _lightBlueHeaderBg,
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                    border: pw.Border.all(color: _lightBlueBorder, width: 0.5),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text(
                        'INVOICE',
                        style: pw.TextStyle(
                          fontSize: 18,
                          fontWeight: pw.FontWeight.bold,
                          color: _navyHeading,
                          letterSpacing: 0.8,
                        ),
                      ),
                      pw.SizedBox(height: 5),
                      pw.RichText(
                        text: pw.TextSpan(
                          children: [
                            pw.TextSpan(
                              text: 'No: ',
                              style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.bold,
                                color: _textPrimary,
                              ),
                            ),
                            pw.TextSpan(
                              text: order.invoiceNumber,
                              style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.bold,
                                color: _textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      pw.SizedBox(height: 3),
                      pw.Text(
                        'Date: ${_formatInvoiceDate(order.orderDate)}',
                        style: pw.TextStyle(fontSize: 8.5, color: _textPrimary),
                      ),
                      pw.SizedBox(height: 6),
                      _buildStatusBadge(order.paymentStatus),
                    ],
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 12),
            pw.Divider(color: _grayBorder, thickness: 0.5),
            pw.SizedBox(height: 10),

            // 2. Customer Details & Payment Method (Side-by-Side Cards)
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                // Left: Customer Details Card
                pw.Expanded(
                  child: pw.Container(
                    decoration: pw.BoxDecoration(
                      color: PdfColors.white,
                      borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                      border: pw.Border.all(color: _grayBorder, width: 0.5),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Container(
                          width: double.infinity,
                          padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 5.5),
                          color: _lightBlueHeaderBg,
                          child: pw.Text(
                            'CUSTOMER DETAILS',
                            style: pw.TextStyle(
                              fontSize: 8.5,
                              fontWeight: pw.FontWeight.bold,
                              color: _navyHeading,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                        pw.Divider(color: _grayBorder, thickness: 0.5, height: 0.5),
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(8),
                          child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              _buildDetailRow(label: 'Name', value: order.customerName),
                              _buildDetailRow(label: 'Phone', value: order.customerPhone),
                              _buildDetailRow(label: 'Address', value: resolvedAddress),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                pw.SizedBox(width: 12),
                // Right: Payment Method Card
                pw.Expanded(
                  child: pw.Container(
                    decoration: pw.BoxDecoration(
                      color: PdfColors.white,
                      borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                      border: pw.Border.all(color: _grayBorder, width: 0.5),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Container(
                          width: double.infinity,
                          padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 5.5),
                          color: _lightBlueHeaderBg,
                          child: pw.Text(
                            'PAYMENT METHOD',
                            style: pw.TextStyle(
                              fontSize: 8.5,
                              fontWeight: pw.FontWeight.bold,
                              color: _navyHeading,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                        pw.Divider(color: _grayBorder, thickness: 0.5, height: 0.5),
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(8),
                          child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              _buildDetailRow(label: 'Method', value: order.paymentMethodText),
                              _buildDetailRow(
                                label: 'Status',
                                value: '',
                                customValueWidget: _buildStatusBadge(order.paymentStatus),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 12),

            // 3. Optical Prescription Table (OD/OS) — only in Invoice 1 (Detailed)
            if (includePrescription) ...[
              _buildSectionHeaderBanner('OPTICAL PRESCRIPTION'),
              pw.Table(
                border: pw.TableBorder.all(color: _grayBorder, width: 0.5),
                columnWidths: hasPd
                    ? const {
                        0: pw.FlexColumnWidth(3.0),
                        1: pw.FlexColumnWidth(1.8),
                        2: pw.FlexColumnWidth(1.8),
                        3: pw.FlexColumnWidth(1.8),
                        4: pw.FlexColumnWidth(1.8),
                        5: pw.FlexColumnWidth(1.8),
                      }
                    : const {
                        0: pw.FlexColumnWidth(3.2),
                        1: pw.FlexColumnWidth(2.0),
                        2: pw.FlexColumnWidth(2.0),
                        3: pw.FlexColumnWidth(2.0),
                        4: pw.FlexColumnWidth(2.0),
                      },
                children: [
                  pw.TableRow(
                    decoration: pw.BoxDecoration(color: _tableHeaderBg),
                    children: [
                      _buildTableCell('Eye (OD/OS)', isHeader: true, align: pw.TextAlign.center),
                      _buildTableCell('SPH', isHeader: true, align: pw.TextAlign.center),
                      _buildTableCell('CYL', isHeader: true, align: pw.TextAlign.center),
                      _buildTableCell('AXIS', isHeader: true, align: pw.TextAlign.center),
                      _buildTableCell('ADD', isHeader: true, align: pw.TextAlign.center),
                      if (hasPd) _buildTableCell('PD', isHeader: true, align: pw.TextAlign.center),
                    ],
                  ),
                  pw.TableRow(
                    children: [
                      _buildTableCell('Right Eye (OD)', align: pw.TextAlign.left),
                      _buildTableCell(_formatOpticalPower(order.prescription!.rightEye.sph), align: pw.TextAlign.center),
                      _buildTableCell(_formatOpticalPower(order.prescription!.rightEye.cyl), align: pw.TextAlign.center),
                      _buildTableCell(_formatAxis(order.prescription!.rightEye.axis), align: pw.TextAlign.center),
                      _buildTableCell(_formatOpticalPower(order.prescription!.rightEye.add), align: pw.TextAlign.center),
                      if (hasPd) _buildTableCell(_formatOptionalValue(order.prescription!.rightEye.pd), align: pw.TextAlign.center),
                    ],
                  ),
                  pw.TableRow(
                    children: [
                      _buildTableCell('Left Eye (OS)', align: pw.TextAlign.left),
                      _buildTableCell(_formatOpticalPower(order.prescription!.leftEye.sph), align: pw.TextAlign.center),
                      _buildTableCell(_formatOpticalPower(order.prescription!.leftEye.cyl), align: pw.TextAlign.center),
                      _buildTableCell(_formatAxis(order.prescription!.leftEye.axis), align: pw.TextAlign.center),
                      _buildTableCell(_formatOpticalPower(order.prescription!.leftEye.add), align: pw.TextAlign.center),
                      if (hasPd) _buildTableCell(_formatOptionalValue(order.prescription!.leftEye.pd), align: pw.TextAlign.center),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 12),
            ],

            // 4. Purchased Items Table (4 Columns: #, Item Description, Category, Qty)
            _buildSectionHeaderBanner('PURCHASED ITEMS'),
            pw.Table(
              border: pw.TableBorder.all(color: _grayBorder, width: 0.5),
              columnWidths: const {
                0: pw.FixedColumnWidth(30),
                1: pw.FlexColumnWidth(5.0),
                2: pw.FlexColumnWidth(2.5),
                3: pw.FixedColumnWidth(40),
              },
              children: [
                pw.TableRow(
                  decoration: pw.BoxDecoration(color: _tableHeaderBg),
                  children: [
                    _buildTableCell('#', isHeader: true, align: pw.TextAlign.center),
                    _buildTableCell('Item Description', isHeader: true, align: pw.TextAlign.left),
                    _buildTableCell('Category', isHeader: true, align: pw.TextAlign.left),
                    _buildTableCell('Qty', isHeader: true, align: pw.TextAlign.center),
                  ],
                ),
                ...List.generate(displayItems.length, (index) {
                  final item = displayItems[index];
                  return pw.TableRow(
                    children: [
                      _buildTableCell('${index + 1}', align: pw.TextAlign.center),
                      _buildTableCell(item.title, align: pw.TextAlign.left),
                      _buildTableCell(item.category, align: pw.TextAlign.left),
                      _buildTableCell('${item.quantity}', align: pw.TextAlign.center),
                    ],
                  );
                }),
              ],
            ),
            pw.SizedBox(height: 12),

            // 5. Invoice Totals and Payment Summary Card
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.end,
              children: [
                pw.Container(
                  width: 240,
                  padding: const pw.EdgeInsets.all(8),
                  decoration: pw.BoxDecoration(
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                    border: pw.Border.all(color: _grayBorder, width: 0.5),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      _buildTotalLine(label: 'Subtotal:', amount: order.grossSubtotal),
                      _buildTotalLine(label: 'Discount:', amount: order.discount, isNegative: true),
                      _buildTotalLine(
                        label: 'GST (${shop.defaultGstRate.toStringAsFixed(0)}%):',
                        amount: order.taxAmount,
                      ),
                      pw.Container(
                        width: double.infinity,
                        margin: const pw.EdgeInsets.symmetric(vertical: 4),
                        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                        decoration: pw.BoxDecoration(
                          color: _lightBlueHeaderBg,
                          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(3)),
                        ),
                        child: pw.Row(
                          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: pw.CrossAxisAlignment.center,
                          children: [
                            pw.Text(
                              'TOTAL AMOUNT:',
                              style: pw.TextStyle(
                                fontSize: 9.5,
                                fontWeight: pw.FontWeight.bold,
                                color: _navyHeading,
                              ),
                            ),
                            _formatPrice(
                              order.netTotal,
                              fontSize: 10.5,
                              fontWeight: pw.FontWeight.bold,
                              color: _navyHeading,
                            ),
                          ],
                        ),
                      ),
                      _buildTotalLine(label: 'Amount Paid:', amount: order.paidAmount),
                      if (order.remainingAmount > 0)
                        _buildTotalLine(
                          label: 'Balance Due:',
                          amount: order.remainingAmount,
                          isBold: true,
                          labelColor: PdfColor.fromHex('#991B1B'),
                          amountColor: PdfColor.fromHex('#991B1B'),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 14),

            // 6. Divider, Terms & Conditions & Authorized Signature
            pw.Divider(color: _grayBorder, thickness: 0.5),
            pw.SizedBox(height: 8),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                // Left: Terms & Conditions
                pw.Expanded(
                  flex: 6,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'Terms & Conditions:',
                        style: pw.TextStyle(
                          fontSize: 8,
                          fontWeight: pw.FontWeight.bold,
                          color: _navyHeading,
                        ),
                      ),
                      pw.SizedBox(height: 3),
                      if (shop.invoiceTerms.trim().isNotEmpty) ...[
                        ..._sanitizePdfText(shop.invoiceTerms.trim()).split('\n').map((line) => pw.Padding(
                              padding: const pw.EdgeInsets.only(bottom: 1.5),
                              child: pw.Text(
                                line.trim(),
                                style: pw.TextStyle(fontSize: 7.5, color: _textSecondary),
                              ),
                            )),
                      ] else ...[
                        pw.Text(
                          '1. Goods once sold will not be taken back.',
                          style: pw.TextStyle(fontSize: 7.5, color: _textSecondary),
                        ),
                        pw.SizedBox(height: 1.5),
                        pw.Text(
                          '2. Please collect your prescription before leaving.',
                          style: pw.TextStyle(fontSize: 7.5, color: _textSecondary),
                        ),
                      ],
                    ],
                  ),
                ),
                pw.SizedBox(width: 20),
                // Right: Authorized Signature
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    pw.Text(
                      '---------------------------------',
                      style: pw.TextStyle(fontSize: 8, color: _textSecondary),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      'Authorized Signature',
                      style: pw.TextStyle(
                        fontSize: 7.5,
                        color: _textSecondary,
                      ),
                      textAlign: pw.TextAlign.center,
                    ),
                  ],
                ),
              ],
            ),
            if (shop.invoiceFooter.trim().isNotEmpty) ...[
              pw.SizedBox(height: 8),
              pw.Center(
                child: pw.Text(
                  _sanitizePdfText(shop.invoiceFooter.trim()),
                  style: pw.TextStyle(fontSize: 7, color: _textSecondary),
                ),
              ),
            ],
          ];
        },
      ),
    );

    final bytes = await pdf.save();

    // Cache the freshly generated bytes with its fingerprint
    final key = _buildCacheKey(shop.shopId, order.id, template);
    String? localFilePath;
    if (!kIsWeb) {
      try {
        final sanitizedNumber = order.invoiceNumber.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
        final filename = 'Invoice_${shop.shopId}_${template.name}_$sanitizedNumber.pdf';
        final tempDir = io.Directory.systemTemp;
        final sep = io.Platform.pathSeparator;
        final file = io.File('${tempDir.path}$sep$filename');
        file.writeAsBytesSync(bytes, flush: true);
        localFilePath = file.path;
      } catch (_) {
        // Fall back gracefully if file write fails
      }
    }

    _pdfCache[key] = CachedPdfRecord(
      shopId: shop.shopId,
      orderId: order.id,
      invoiceNumber: order.invoiceNumber,
      template: template,
      fingerprint: computeFingerprint(
        shop: shop,
        order: order,
        customer: customer,
        template: template,
      ),
      bytes: bytes,
      filePath: localFilePath,
      cachedAt: DateTime.now(),
    );

    return bytes;
  }

  static String _formatDate(DateTime dt) {
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
  }

  /// High-performance export of Sales Records for a historical period to PDF.
  /// Includes shop branding, report title, period in header, executive totals,
  /// and full spreadsheet records table without a date column.
  static Future<Uint8List> generateSalesRecordsReportPdf({
    required ShopProfileModel shop,
    required String periodTitle,
    required List<OrderModel> orders,
  }) async {
    final pdf = pw.Document();
    final safePeriodTitle = periodTitle.replaceAll('—', '-').replaceAll('–', '-');

    final validOrders = orders.where((o) => !o.isCancelled && o.paymentStatus != PaymentStatus.refunded).toList();
    final totalSales = validOrders.fold(0.0, (sum, o) => sum + o.netTotal);
    final totalPaid = orders.fold(0.0, (sum, o) => sum + o.paidAmount);
    final totalRemaining = orders.where((o) => !o.isCancelled).fold(0.0, (sum, o) => sum + o.remainingAmount);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(26),
        build: (pw.Context context) {
          return [
            // Report Header
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      shop.shopName.isEmpty ? 'Optical Shop' : shop.shopName,
                      style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold, color: _darkBlue),
                    ),
                    if (shop.address.isNotEmpty)
                      pw.Padding(
                        padding: const pw.EdgeInsets.only(top: 2),
                        child: pw.Text(shop.address, style: pw.TextStyle(fontSize: 8, color: _textSecondary)),
                      ),
                    if (shop.phone.isNotEmpty)
                      pw.Padding(
                        padding: const pw.EdgeInsets.only(top: 1),
                        child: pw.Text('Contact: ${shop.phone}', style: pw.TextStyle(fontSize: 8, color: _textSecondary)),
                      ),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
                      decoration: pw.BoxDecoration(
                        color: _lightBlueBg,
                        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                        border: pw.Border.all(color: _lightBlueBorder, width: 0.8),
                      ),
                      child: pw.Text(
                        'SALES RECORDS REPORT',
                        style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: _navyAccent),
                      ),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      'Period: $safePeriodTitle',
                      style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: _textPrimary),
                    ),
                    pw.Text(
                      'Generated: ${_formatDate(DateTime.now())} (Asia/Kolkata)',
                      style: pw.TextStyle(fontSize: 7.5, color: _textMuted),
                    ),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 10),
            pw.Divider(color: _grayBorder, thickness: 0.8),
            pw.SizedBox(height: 8),

            // Financial Summary Metrics Box
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#F8FAFC'),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(5)),
                border: pw.Border.all(color: _grayBorder, width: 0.8),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
                children: [
                  _buildKpiPdfCell('TOTAL SALES', totalSales, isCurrency: true),
                  _buildKpiPdfCell('AMOUNT PAID', totalPaid, isCurrency: true),
                  _buildKpiPdfCell('BALANCE DUE', totalRemaining, isCurrency: true),
                  _buildKpiPdfCell('TOTAL INVOICES', validOrders.length.toDouble(), isCurrency: false),
                ],
              ),
            ),
            pw.SizedBox(height: 12),

            // Spreadsheet Records Table (NO Date column)
            if (orders.isEmpty)
              pw.Container(
                padding: const pw.EdgeInsets.all(20),
                alignment: pw.Alignment.center,
                child: pw.Text('No sales records found for this period.', style: pw.TextStyle(color: _textSecondary, fontSize: 9)),
              )
            else
              pw.Table(
                border: pw.TableBorder.all(color: _grayBorder, width: 0.5),
                columnWidths: const {
                  0: pw.FlexColumnWidth(1.4), // Invoice No.
                  1: pw.FlexColumnWidth(2.0), // Customer Name
                  2: pw.FlexColumnWidth(1.4), // Mobile
                  3: pw.FlexColumnWidth(3.0), // Purchased Items
                  4: pw.FlexColumnWidth(1.4), // Total Amount
                  5: pw.FlexColumnWidth(1.4), // Amount Paid
                  6: pw.FlexColumnWidth(1.4), // Balance Due
                  7: pw.FlexColumnWidth(1.4), // Payment Status
                },
                children: [
                  // Table Header
                  pw.TableRow(
                    decoration: pw.BoxDecoration(color: _lightBlueBg),
                    children: [
                      _buildReportHeaderCell('INVOICE NO.'),
                      _buildReportHeaderCell('CUSTOMER NAME'),
                      _buildReportHeaderCell('MOBILE'),
                      _buildReportHeaderCell('PURCHASED ITEMS'),
                      _buildReportHeaderCell('TOTAL AMOUNT', align: pw.TextAlign.right),
                      _buildReportHeaderCell('AMOUNT PAID', align: pw.TextAlign.right),
                      _buildReportHeaderCell('BALANCE DUE', align: pw.TextAlign.right),
                      _buildReportHeaderCell('STATUS', align: pw.TextAlign.center),
                    ],
                  ),
                  // Table Rows
                  ...orders.map((o) {
                    final itemsSummary = o.items.isNotEmpty
                        ? o.items.map((i) => i.title).join(', ')
                        : [o.frameName, o.lensName].where((s) => s.isNotEmpty).join(' + ');

                    return pw.TableRow(
                      decoration: o.isCancelled
                          ? pw.BoxDecoration(color: PdfColor.fromHex('#FEF2F2'))
                          : const pw.BoxDecoration(),
                      children: [
                        _buildReportItemCell(o.invoiceNumber, isBold: true, color: _navyAccent),
                        _buildReportItemCell(o.customerName),
                        _buildReportItemCell(o.customerPhone),
                        _buildReportItemCell(itemsSummary.isEmpty ? 'General Sale' : itemsSummary),
                        _buildReportCurrencyCell(o.netTotal),
                        _buildReportCurrencyCell(o.paidAmount),
                        _buildReportCurrencyCell(o.remainingAmount, color: o.remainingAmount > 0 ? PdfColor.fromHex('#B45309') : null),
                        _buildReportStatusCell(o),
                      ],
                    );
                  }),
                  // Summary Totals Row
                  pw.TableRow(
                    decoration: pw.BoxDecoration(color: PdfColor.fromHex('#F1F5F9')),
                    children: [
                      _buildReportItemCell('TOTAL (${validOrders.length} Invoices)', isBold: true),
                      _buildReportItemCell(''),
                      _buildReportItemCell(''),
                      _buildReportItemCell(''),
                      _buildReportCurrencyCell(totalSales, isBold: true),
                      _buildReportCurrencyCell(totalPaid, isBold: true),
                      _buildReportCurrencyCell(totalRemaining, isBold: true),
                      _buildReportItemCell(''),
                    ],
                  ),
                ],
              ),
          ];
        },
      ),
    );

    return await pdf.save();
  }

  static pw.Widget _buildKpiPdfCell(String label, double value, {required bool isCurrency}) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.Text(
          label,
          style: pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold, color: _textSecondary),
        ),
        pw.SizedBox(height: 2),
        if (isCurrency)
          _formatPrice(value, fontSize: 10, fontWeight: pw.FontWeight.bold, color: _darkBlue)
        else
          pw.Text(
            value.toInt().toString(),
            style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: _darkBlue),
          ),
      ],
    );
  }

  static pw.Widget _buildReportHeaderCell(String text, {pw.TextAlign align = pw.TextAlign.left}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5),
      child: pw.Text(
        text,
        style: pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold, color: _navyAccent),
        textAlign: align,
      ),
    );
  }

  static pw.Widget _buildReportItemCell(String text, {bool isBold = false, PdfColor? color}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4.5),
      child: pw.Text(
        text,
        style: pw.TextStyle(
          fontSize: 7.5,
          fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: color ?? _textPrimary,
        ),
      ),
    );
  }

  static pw.Widget _buildReportCurrencyCell(double amount, {bool isBold = false, PdfColor? color}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4.5),
      child: pw.Align(
        alignment: pw.Alignment.centerRight,
        child: _formatPrice(
          amount,
          fontSize: 7.5,
          fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: color ?? _textPrimary,
        ),
      ),
    );
  }

  static pw.Widget _buildReportStatusCell(OrderModel o) {
    String label;
    PdfColor bg;
    PdfColor text;
    if (o.isCancelled) {
      label = 'CANCELLED';
      bg = PdfColor.fromHex('#FEE2E2');
      text = PdfColor.fromHex('#991B1B');
    } else if (o.paymentStatus == PaymentStatus.paid) {
      label = 'PAID';
      bg = _statusPaidBg;
      text = _statusPaidText;
    } else if (o.paymentStatus == PaymentStatus.partiallyPaid) {
      label = 'PARTIAL';
      bg = _statusPartialBg;
      text = _statusPartialText;
    } else if (o.paymentStatus == PaymentStatus.refundPending || o.pendingRefundAmount > 0) {
      label = 'REFUND PENDING';
      bg = _statusPartialBg;
      text = _statusPartialText;
    } else {
      label = 'UNPAID';
      bg = _statusUnpaidBg;
      text = _statusUnpaidText;
    }

    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: pw.Center(
        child: pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          decoration: pw.BoxDecoration(
            color: bg,
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(3)),
          ),
          child: pw.Text(
            label,
            style: pw.TextStyle(fontSize: 6.5, fontWeight: pw.FontWeight.bold, color: text),
          ),
        ),
      ),
    );
  }
}
