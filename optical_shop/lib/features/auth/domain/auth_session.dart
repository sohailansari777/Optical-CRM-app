import '../../../data/models/user_model.dart';
import '../../../data/models/shop_profile_model.dart';

/// Immutable domain model representing authentication tokens.
class AuthTokens {
  final String accessToken;
  final String refreshToken;
  final int expiresIn;

  const AuthTokens({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresIn,
  });

  factory AuthTokens.fromJson(Map<String, dynamic> json) {
    return AuthTokens(
      accessToken: json['accessToken'] as String? ?? '',
      refreshToken: json['refreshToken'] as String? ?? '',
      expiresIn: (json['expiresIn'] as num?)?.toInt() ?? 900,
    );
  }

  Map<String, dynamic> toJson() => {
        'accessToken': accessToken,
        'refreshToken': refreshToken,
        'expiresIn': expiresIn,
      };
}

/// Immutable domain model representing authenticated user profile.
class AuthUser {
  final String id;
  final String name;
  final String email;
  final String role;
  final String mobile;

  const AuthUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.mobile = '',
  });

  UserRole get parsedRole {
    switch (role.toLowerCase()) {
      case 'owner':
        return UserRole.owner;
      case 'manager':
        return UserRole.manager;
      default:
        return UserRole.staff;
    }
  }

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    return AuthUser(
      id: json['id'] as String? ?? json['_id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      email: json['email'] as String? ?? '',
      role: json['role'] as String? ?? 'staff',
      mobile: json['mobile'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        'role': role,
        'mobile': mobile,
      };

  UserModel toUserModel(String shopId) {
    return UserModel(
      id: id,
      shopId: shopId,
      name: name,
      email: email,
      phone: mobile,
      role: parsedRole,
    );
  }
}

/// Immutable domain model representing optical shop profile from backend.
class AuthShop {
  final String id;
  final String name;
  final String logoUrl;
  final String currency;
  final String phone;
  final String email;
  final String address;
  final String timezone;

  const AuthShop({
    required this.id,
    required this.name,
    this.logoUrl = '',
    this.currency = '₹',
    this.currencyCode = 'INR',
    this.phone = '',
    this.email = '',
    this.address = '',
    this.timezone = 'Asia/Kolkata',
  });

  final String currencyCode;

  factory AuthShop.fromJson(Map<String, dynamic> json) {
    final rawCurr = json['currency'] as String? ?? json['currencyCode'] as String? ?? 'INR';
    final symbol = json['currencySymbol'] as String? ?? (rawCurr == 'INR' || rawCurr == 'USD' ? '₹' : rawCurr);
    return AuthShop(
      id: json['id'] as String? ?? json['_id'] as String? ?? '',
      name: json['name'] as String? ?? 'OptiManager Optical',
      logoUrl: json['logoUrl'] as String? ?? '',
      currency: symbol,
      currencyCode: rawCurr == 'USD' ? 'INR' : rawCurr,
      phone: json['phone'] as String? ?? '',
      email: json['email'] as String? ?? '',
      address: json['address'] as String? ?? '',
      timezone: json['timezone'] as String? ?? 'Asia/Kolkata',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'logoUrl': logoUrl,
        'currency': currency,
        'currencyCode': currencyCode,
        'phone': phone,
        'email': email,
        'address': address,
        'timezone': timezone,
      };

  ShopProfileModel toShopProfileModel({String? ownerName}) {
    return ShopProfileModel(
      shopId: id,
      shopName: name,
      ownerName: ownerName ?? 'Shop Owner',
      logoUrl: logoUrl,
      phone: phone,
      whatsApp: phone,
      email: email,
      address: address,
      city: '',
      state: '',
      pincode: '',
      gstNumber: '',
      website: '',
      invoicePrefix: 'INV-',
      startingInvoiceNumber: 1001,
      currency: currency.isEmpty ? '₹' : currency,
      currencyCode: currencyCode,
      countryCode: 'IN',
      locale: 'en_IN',
      timezone: timezone.isEmpty ? 'Asia/Kolkata' : timezone,
      defaultGstRate: 18.0,
      invoiceTerms: '1. Goods once sold will not be taken back.\n2. Please verify prescription before leaving.',
      invoiceFooter: 'Thank you for choosing $name!',
    );
  }
}

/// Consolidated authentication session wrapper.
class AuthSession {
  final AuthTokens tokens;
  final AuthUser user;
  final AuthShop shop;

  const AuthSession({
    required this.tokens,
    required this.user,
    required this.shop,
  });

  factory AuthSession.fromJson(Map<String, dynamic> json) {
    final payload = (json['data'] is Map<String, dynamic>) ? json['data'] as Map<String, dynamic> : json;
    return AuthSession(
      tokens: AuthTokens.fromJson(payload),
      user: AuthUser.fromJson(payload['user'] as Map<String, dynamic>? ?? {}),
      shop: AuthShop.fromJson(payload['shop'] as Map<String, dynamic>? ?? {}),
    );
  }

  Map<String, dynamic> toJson() => {
        ...tokens.toJson(),
        'user': user.toJson(),
        'shop': shop.toJson(),
      };
}
