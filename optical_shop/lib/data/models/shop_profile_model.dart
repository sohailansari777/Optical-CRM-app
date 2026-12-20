import '../../core/config/app_config.dart';

class ShopProfileModel {
  final String shopId;
  final String shopName;
  final String ownerName;
  final String logoUrl;
  final String phone;
  final String whatsApp;
  final String email;
  final String address;
  final String city;
  final String state;
  final String pincode;
  final String gstNumber;
  final String website;
  final String invoicePrefix;
  final int startingInvoiceNumber;
  final String currency;
  final String currencyCode;
  final String countryCode;
  final String locale;
  final String timezone;
  final double defaultGstRate;
  final String invoiceTerms;
  final String invoiceFooter;

  ShopProfileModel({
    required this.shopId,
    required this.shopName,
    required this.ownerName,
    this.logoUrl = '',
    required this.phone,
    this.whatsApp = '',
    this.email = '',
    this.address = '',
    this.city = '',
    this.state = '',
    this.pincode = '',
    this.gstNumber = '',
    this.website = '',
    this.invoicePrefix = 'INV-',
    this.startingInvoiceNumber = 1001,
    this.currency = '₹',
    this.currencyCode = 'INR',
    this.countryCode = 'IN',
    this.locale = 'en_IN',
    this.timezone = 'Asia/Kolkata',
    this.defaultGstRate = 18.0,
    this.invoiceTerms = 'Goods once sold will not be taken back.',
    this.invoiceFooter = 'Thank you for choosing us for your vision care!',
  });

  bool get hasCustomLogo => logoUrl.trim().isNotEmpty;

  /// Resolves the logo URL into a fully-qualified URL or data URI.
  /// If it is a relative path (e.g. /uploads/logos/...), prepends backend origin.
  String get resolvedLogoUrl {
    final trimmed = logoUrl.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('http://') ||
        trimmed.startsWith('https://') ||
        trimmed.startsWith('data:') ||
        trimmed.startsWith('assets/')) {
      return trimmed;
    }
    // Relative server path like /uploads/logos/...
    final base = AppConfig.apiBaseUrl;
    try {
      final uri = Uri.parse(base);
      final origin = uri.hasPort ? '${uri.scheme}://${uri.host}:${uri.port}' : '${uri.scheme}://${uri.host}';
      if (trimmed.startsWith('/')) {
        return '$origin$trimmed';
      }
      return '$origin/$trimmed';
    } catch (_) {
      return trimmed;
    }
  }

  ShopProfileModel copyWith({
    String? shopId,
    String? shopName,
    String? ownerName,
    String? logoUrl,
    String? phone,
    String? whatsApp,
    String? email,
    String? address,
    String? city,
    String? state,
    String? pincode,
    String? gstNumber,
    String? website,
    String? invoicePrefix,
    int? startingInvoiceNumber,
    String? currency,
    String? currencyCode,
    String? countryCode,
    String? locale,
    String? timezone,
    double? defaultGstRate,
    String? invoiceTerms,
    String? invoiceFooter,
  }) {
    return ShopProfileModel(
      shopId: shopId ?? this.shopId,
      shopName: shopName ?? this.shopName,
      ownerName: ownerName ?? this.ownerName,
      logoUrl: logoUrl ?? this.logoUrl,
      phone: phone ?? this.phone,
      whatsApp: whatsApp ?? this.whatsApp,
      email: email ?? this.email,
      address: address ?? this.address,
      city: city ?? this.city,
      state: state ?? this.state,
      pincode: pincode ?? this.pincode,
      gstNumber: gstNumber ?? this.gstNumber,
      website: website ?? this.website,
      invoicePrefix: invoicePrefix ?? this.invoicePrefix,
      startingInvoiceNumber: startingInvoiceNumber ?? this.startingInvoiceNumber,
      currency: currency ?? this.currency,
      currencyCode: currencyCode ?? this.currencyCode,
      countryCode: countryCode ?? this.countryCode,
      locale: locale ?? this.locale,
      timezone: timezone ?? this.timezone,
      defaultGstRate: defaultGstRate ?? this.defaultGstRate,
      invoiceTerms: invoiceTerms ?? this.invoiceTerms,
      invoiceFooter: invoiceFooter ?? this.invoiceFooter,
    );
  }

  factory ShopProfileModel.fromJson(Map<String, dynamic> json) {
    return ShopProfileModel(
      shopId: json['id'] as String? ?? json['_id'] as String? ?? 'shop_default',
      shopName: json['name'] as String? ?? json['shopName'] as String? ?? 'OptiManager Optical Store',
      ownerName: json['ownerName'] as String? ?? 'Shop Owner',
      logoUrl: json['logoUrl'] as String? ?? '',
      phone: json['phone'] as String? ?? '',
      whatsApp: json['whatsApp'] as String? ?? json['phone'] as String? ?? '',
      email: json['email'] as String? ?? '',
      address: json['address'] as String? ?? '',
      city: json['city'] as String? ?? '',
      state: json['state'] as String? ?? '',
      pincode: json['pincode'] as String? ?? '',
      gstNumber: json['gstNumber'] as String? ?? '',
      website: json['website'] as String? ?? '',
      invoicePrefix: json['settings']?['invoicePrefix'] as String? ?? json['invoicePrefix'] as String? ?? 'INV-',
      startingInvoiceNumber: json['startingInvoiceNumber'] as int? ?? 1001,
      currency: json['currencySymbol'] as String? ?? (json['currency'] == 'USD' ? '₹' : (json['currency'] as String? ?? '₹')),
      currencyCode: json['currencyCode'] as String? ?? (json['currency'] as String? ?? 'INR'),
      countryCode: json['countryCode'] as String? ?? 'IN',
      locale: json['locale'] as String? ?? 'en_IN',
      timezone: json['timezone'] as String? ?? 'Asia/Kolkata',
      defaultGstRate: (json['settings']?['taxPercentage'] as num?)?.toDouble() ?? (json['defaultGstRate'] as num?)?.toDouble() ?? 18.0,
      invoiceTerms: json['invoiceTerms'] as String? ?? 'Goods once sold will not be taken back.',
      invoiceFooter: json['settings']?['receiptFooterNote'] as String? ?? json['invoiceFooter'] as String? ?? 'Thank you for choosing us!',
    );
  }
}
