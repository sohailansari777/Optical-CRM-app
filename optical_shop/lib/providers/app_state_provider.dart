import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../data/models/shop_profile_model.dart';
import '../data/models/user_model.dart';
import '../data/models/customer_model.dart';
import '../data/models/prescription_model.dart';
import '../data/models/frame_model.dart';
import '../data/models/lens_section_model.dart';
import '../data/models/order_model.dart';
import '../data/models/campaign_model.dart';
import '../data/models/stock_movement_model.dart';
import '../services/pdf_service.dart';
import '../core/utils/kolkata_time.dart';

const _uuid = Uuid();

class AppState {
  final ShopProfileModel shopProfile;
  final UserModel currentUser;
  final List<CustomerModel> customers;
  final List<FrameModel> frames;
  final List<LensSectionModel> lensSections;
  final List<OrderModel> orders;
  final List<MarketingTemplate> templates;
  final List<CampaignModel> campaigns;
  final List<StockMovementModel> stockLogs;
  final String searchQuery;

  AppState({
    required this.shopProfile,
    required this.currentUser,
    required this.customers,
    required this.frames,
    required this.lensSections,
    required this.orders,
    required this.templates,
    required this.campaigns,
    required this.stockLogs,
    this.searchQuery = '',
  });

  AppState copyWith({
    ShopProfileModel? shopProfile,
    UserModel? currentUser,
    List<CustomerModel>? customers,
    List<FrameModel>? frames,
    List<LensSectionModel>? lensSections,
    List<OrderModel>? orders,
    List<MarketingTemplate>? templates,
    List<CampaignModel>? campaigns,
    List<StockMovementModel>? stockLogs,
    String? searchQuery,
  }) {
    return AppState(
      shopProfile: shopProfile ?? this.shopProfile,
      currentUser: currentUser ?? this.currentUser,
      customers: customers ?? List.from(this.customers),
      frames: frames ?? List.from(this.frames),
      lensSections: lensSections ?? List.from(this.lensSections),
      orders: orders ?? List.from(this.orders),
      templates: templates ?? List.from(this.templates),
      campaigns: campaigns ?? List.from(this.campaigns),
      stockLogs: stockLogs ?? List.from(this.stockLogs),
      searchQuery: searchQuery ?? this.searchQuery,
    );
  }

  // Dashboard & Financial Revenue Calculations from real non-refunded, non-cancelled orders
  double get salesRevenue {
    return orders
        .where((o) => !o.isCancelled && o.paymentStatus != PaymentStatus.refunded)
        .fold(0.0, (sum, o) => sum + o.netTotal);
  }

  double get paymentsReceived => amountCollected;

  double get amountCollected {
    return orders.fold(0.0, (sum, o) => sum + o.paidAmount);
  }

  double get outstandingBalance {
    return orders
        .where((o) => !o.isCancelled)
        .fold(0.0, (sum, o) => sum + o.remainingAmount);
  }

  double get refundsPaid => refunds;

  double get refunds {
    return orders.fold(0.0, (sum, o) => sum + o.refundedAmount);
  }

  double get refundsPending {
    return orders
        .where((o) => o.isRefundPending)
        .fold(0.0, (sum, o) => sum + (o.pendingRefundAmount > 0 ? o.pendingRefundAmount : (o.cancellation?.pendingRefundAmount ?? 0.0)));
  }

  double get netCashCollected => netCashCollections;

  double get netCashCollections {
    return (amountCollected - refunds).clamp(0.0, double.infinity);
  }

  double get completedSales {
    return orders
        .where((o) => o.isCompletedSale)
        .fold(0.0, (sum, o) => sum + o.netTotal);
  }

  int get completedOrdersCount => orders.where((o) => o.isCompletedSale).length;

  double get totalOrderValue => orders.fold(0.0, (sum, o) => sum + o.netTotal);

  double get actualLoss {
    return orders
        .where((o) => o.isCancelled)
        .fold(0.0, (sum, o) => sum + (o.cancellation?.actualLoss ?? 0.0));
  }

  int get cancelledOrdersCount => orders.where((o) => o.isCancelled).length;

  double get cancelledOrdersTotal {
    return orders
        .where((o) => o.isCancelled)
        .fold(0.0, (sum, o) => sum + o.netTotal);
  }

  bool get hasCostData {
    return orders.any((o) => !o.isCancelled && o.costPrice != null && o.costPrice! > 0);
  }

  double get cogs {
    return orders
        .where((o) => !o.isCancelled && o.paymentStatus != PaymentStatus.refunded && (o.costPrice ?? 0) > 0)
        .fold(0.0, (sum, o) => sum + (o.costPrice ?? 0.0));
  }

  double? get grossProfit {
    if (!hasCostData) return null;
    final revenueWithCost = orders
        .where((o) => !o.isCancelled && o.paymentStatus != PaymentStatus.refunded && (o.costPrice ?? 0) > 0)
        .fold(0.0, (sum, o) => sum + o.netTotal);
    return revenueWithCost - cogs;
  }

  // Dynamic Sales Calculations from actual saved orders using Asia/Kolkata timezone
  // Valid orders = non-cancelled, non-refunded orders
  double get todaySales {
    return orders
        .where((o) => !o.isCancelled && o.paymentStatus != PaymentStatus.refunded && KolkataTime.isToday(o.orderDate))
        .fold(0.0, (sum, o) => sum + o.netTotal);
  }

  int get todayOrdersCount {
    return orders
        .where((o) => !o.isCancelled && o.paymentStatus != PaymentStatus.refunded && KolkataTime.isToday(o.orderDate))
        .length;
  }

  // Week boundaries: Monday through Sunday in Asia/Kolkata timezone
  double get thisWeekSales {
    return orders
        .where((o) => !o.isCancelled && o.paymentStatus != PaymentStatus.refunded && KolkataTime.isThisWeek(o.orderDate))
        .fold(0.0, (sum, o) => sum + o.netTotal);
  }

  int get thisWeekOrdersCount {
    return orders
        .where((o) => !o.isCancelled && o.paymentStatus != PaymentStatus.refunded && KolkataTime.isThisWeek(o.orderDate))
        .length;
  }

  double get thisMonthSales {
    return orders
        .where((o) => !o.isCancelled && o.paymentStatus != PaymentStatus.refunded && KolkataTime.isThisMonth(o.orderDate))
        .fold(0.0, (sum, o) => sum + o.netTotal);
  }

  int get thisMonthOrdersCount {
    return orders
        .where((o) => !o.isCancelled && o.paymentStatus != PaymentStatus.refunded && KolkataTime.isThisMonth(o.orderDate))
        .length;
  }

  double get thisYearSales {
    return orders
        .where((o) => !o.isCancelled && o.paymentStatus != PaymentStatus.refunded && KolkataTime.isThisYear(o.orderDate))
        .fold(0.0, (sum, o) => sum + o.netTotal);
  }

  int get thisYearOrdersCount {
    return orders
        .where((o) => !o.isCancelled && o.paymentStatus != PaymentStatus.refunded && KolkataTime.isThisYear(o.orderDate))
        .length;
  }

  // Preserved aliases for backwards compatibility
  double get todayRevenue => todaySales;
  double get thisWeekRevenue => thisWeekSales;
  double get thisMonthRevenue => thisMonthSales;
  double get thisYearRevenue => thisYearSales;

  /// Helper: Filter orders falling within a specific calendar day in Asia/Kolkata
  List<OrderModel> getOrdersForDay(DateTime day) {
    return orders
        .where((o) => KolkataTime.isSameDay(o.orderDate, day))
        .toList();
  }

  /// Helper: Filter orders falling within a specific Monday-to-Sunday week in Asia/Kolkata
  List<OrderModel> getOrdersForWeek(DateTime dateInWeek) {
    return orders
        .where((o) => KolkataTime.isSameWeek(o.orderDate, dateInWeek))
        .toList();
  }

  /// Helper: Filter orders falling within a specific calendar month in Asia/Kolkata
  List<OrderModel> getOrdersForMonth(DateTime dateInMonth) {
    return orders
        .where((o) => KolkataTime.isSameMonth(o.orderDate, dateInMonth))
        .toList();
  }

  /// Helper: Filter orders falling within a specific calendar year in Asia/Kolkata
  List<OrderModel> getOrdersForYear(int year) {
    return orders
        .where((o) => KolkataTime.toKolkata(o.orderDate).year == year)
        .toList();
  }

  double get pendingPayments {
    return orders
        .where((o) => !o.isCancelled && o.paymentStatus != PaymentStatus.refunded)
        .fold(0.0, (sum, o) => sum + o.remainingAmount);
  }

  int get lowStockFramesCount => frames.where((f) => f.isLowStock || f.isOutOfStock).length;
}


class AppStateNotifier extends Notifier<AppState> {
  @override
  AppState build() {
    return AppState(
      shopProfile: ShopProfileModel(
        shopId: '',
        shopName: '',
        ownerName: '',
        phone: '',
      ),
      currentUser: UserModel(
        id: '',
        shopId: '',
        name: '',
        email: '',
        phone: '',
        role: UserRole.owner,
      ),
      customers: const [],
      frames: const [],
      lensSections: const [],
      orders: const [],
      templates: const [],
      campaigns: const [],
      stockLogs: const [],
    );
  }

  /// Synchronize shop records from backend MongoDB API
  Future<void> loadShopDataFromBackend(dynamic apiClient) async {
    try {
      // 1. Fetch live customers from MongoDB
      final custRes = await apiClient.get('/customers');
      if (custRes is Map<String, dynamic> && custRes['data'] != null) {
        final data = custRes['data'];
        final List? rawList = data is List
            ? data
            : (data is Map<String, dynamic> ? (data['customers'] as List?) : null);
        if (rawList != null) {
          final list = rawList
              .map((item) => CustomerModel.fromJson(item as Map<String, dynamic>))
              .toList();
          state = state.copyWith(customers: list);
        }
      }

      // 2. Fetch live inventory frames from MongoDB
      final frameRes = await apiClient.get('/inventory/frames');
      if (frameRes is Map<String, dynamic> && frameRes['data'] != null) {
        final data = frameRes['data'];
        final List? rawList = data is List
            ? data
            : (data is Map<String, dynamic> ? (data['frames'] as List?) : null);
        if (rawList != null) {
          final list = rawList
              .map((item) => FrameModel.fromJson(item as Map<String, dynamic>))
              .toList();
          state = state.copyWith(frames: list);
        }
      }

      // 3. Fetch live lens sections from MongoDB
      final lensRes = await apiClient.get('/lenses/sections');
      if (lensRes is Map<String, dynamic> && lensRes['data'] != null) {
        final data = lensRes['data'];
        final List? rawList = data is List
            ? data
            : (data is Map<String, dynamic> ? (data['sections'] as List?) : null);
        if (rawList != null) {
          final list = rawList
              .map((item) => LensSectionModel.fromJson(item as Map<String, dynamic>))
              .toList();
          state = state.copyWith(lensSections: list);
        }
      }

      // 4. Fetch live sales orders from MongoDB
      final salesRes = await apiClient.get('/sales');
      if (salesRes is Map<String, dynamic> && salesRes['data'] != null) {
        final data = salesRes['data'];
        final List? rawList = data is List
            ? data
            : (data is Map<String, dynamic> ? (data['orders'] as List?) : null);
        if (rawList != null) {
          final list = rawList
              .map((item) => OrderModel.fromJson(item as Map<String, dynamic>))
              .toList();
          state = state.copyWith(orders: list);
        }
      }

      // 5. Fetch live shop profile (including latest branding and logoUrl) from MongoDB
      try {
        final shopRes = await apiClient.get('/shops/current');
        if (shopRes is Map<String, dynamic> && shopRes['data'] != null) {
          final shopData = shopRes['data'] as Map<String, dynamic>;
          final currentOwner = state.currentUser.name.isNotEmpty
              ? state.currentUser.name
              : state.shopProfile.ownerName;
          final updatedShop = ShopProfileModel.fromJson(shopData).copyWith(
            ownerName: currentOwner,
          );
          state = state.copyWith(shopProfile: updatedShop);
        }
      } catch (shopErr) {
        debugPrint('[OptiManager] Shop branding sync note: $shopErr');
      }
    } catch (e) {
      debugPrint('[OptiManager] Live data sync note: $e');
    }
  }

  /// Fetch public shop branding (logo & shop name) from backend for Login & Register screens
  Future<void> fetchPublicBranding(dynamic apiClient) async {
    try {
      final res = await apiClient.get('/shops/public-branding');
      if (res is Map<String, dynamic> && res['data'] != null) {
        final data = res['data'] as Map<String, dynamic>;
        final shopName = data['shopName'] as String?;
        final logoUrl = data['logoUrl'] as String?;
        final current = state.shopProfile;
        final updated = current.copyWith(
          shopName: (shopName != null && shopName.trim().isNotEmpty)
              ? shopName.trim()
              : current.shopName,
          logoUrl: logoUrl ?? current.logoUrl,
        );
        state = state.copyWith(shopProfile: updated);
      }
    } catch (e) {
      debugPrint('[OptiManager] Public branding sync note: $e');
    }
  }

  void clearDataForNewSession() {
    PdfService.clearAllCache();
    state = state.copyWith(
      customers: const [],
      frames: const [],
      lensSections: const [],
      orders: const [],
      templates: const [],
      campaigns: const [],
      stockLogs: const [],
    );
  }

  void updateSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  void setCurrentUser(UserModel user) {
    state = state.copyWith(currentUser: user);
  }

  void switchRole(UserRole role) {
    final updatedUser = UserModel(
      id: state.currentUser.id,
      shopId: state.currentUser.shopId,
      name: state.currentUser.name,
      email: state.currentUser.email,
      phone: state.currentUser.phone,
      role: role,
    );
    state = state.copyWith(currentUser: updatedUser);
  }

  void updateShopProfile(ShopProfileModel profile) {
    state = state.copyWith(shopProfile: profile);
    PdfService.invalidateCache(shopId: profile.shopId);
    PdfService.clearLogoCache();
  }

  // Customer Management with duplicate prevention and backend persistence
  bool addCustomer(CustomerModel customer, {dynamic apiClient}) {
    final cleanPhone = customer.phone.replaceAll(RegExp(r'\s+'), '');
    final duplicateExists = state.customers.any((c) {
      final existingPhone = c.phone.replaceAll(RegExp(r'\s+'), '');
      return (cleanPhone.isNotEmpty && existingPhone == cleanPhone) || c.id == customer.id;
    });

    if (duplicateExists) {
      return false;
    }

    state = state.copyWith(customers: [customer, ...state.customers]);

    if (apiClient != null) {
      final payload = {
        'name': customer.name,
        'phone': customer.phone,
        'email': customer.email,
        'address': customer.address,
        'city': customer.city,
        'notes': customer.notes,
        if (customer.prescription != null) 'prescription': customer.prescription!.toJson(),
      };
      apiClient.post('/customers', body: payload).then((res) {
        final data = (res is Map<String, dynamic> && res['data'] is Map<String, dynamic>)
            ? res['data'] as Map<String, dynamic>
            : (res is Map<String, dynamic> ? res : null);
        if (data != null && data['customer'] != null && data['customer'] is Map<String, dynamic>) {
          final persisted = CustomerModel.fromJson(data['customer'] as Map<String, dynamic>);
          final updated = state.customers.map((c) => c.id == customer.id ? persisted : c).toList();
          state = state.copyWith(customers: updated);
        }
      }).catchError((e) {
        debugPrint('[OptiManager] Notice saving customer to MongoDB: $e');
      });
    }

    return true;
  }

  Future<bool> updateCustomerDetails(
    String customerId,
    Map<String, dynamic> updates, {
    dynamic apiClient,
  }) async {
    CustomerModel? updatedCust;
    final updated = state.customers.map((c) {
      if (c.id == customerId) {
        updatedCust = c.copyWith(
          name: updates['name'] as String? ?? c.name,
          phone: updates['phone'] as String? ?? c.phone,
          whatsApp: updates['whatsApp'] as String? ?? c.whatsApp,
          email: updates['email'] as String? ?? c.email,
          address: updates['address'] as String? ?? c.address,
          city: updates['city'] as String? ?? c.city,
          notes: updates['notes'] as String? ?? c.notes,
        );
        return updatedCust!;
      }
      return c;
    }).toList();
    state = state.copyWith(customers: updated);

    if (apiClient != null) {
      try {
        final res = await apiClient.patch('/customers/$customerId', body: updates);
        if (res is Map<String, dynamic> && res['data'] != null && res['data']['customer'] != null) {
          final persisted = CustomerModel.fromJson(res['data']['customer'] as Map<String, dynamic>);
          state = state.copyWith(
            customers: state.customers.map((c) => c.id == customerId ? persisted : c).toList(),
          );
        }
      } catch (e) {
        debugPrint('[OptiManager] Notice updating customer in MongoDB: $e');
        return false;
      }
    }
    return true;
  }

  Future<void> updatePrescription(String customerId, PrescriptionModel rx, {dynamic apiClient}) async {
    final updatedCustomers = state.customers.map((c) {
      if (c.id == customerId) {
        final history = [if (c.prescription != null) c.prescription!, ...c.prescriptionHistory];
        return c.copyWith(prescription: rx, prescriptionHistory: history);
      }
      return c;
    }).toList();

    state = state.copyWith(customers: updatedCustomers);

    if (apiClient != null) {
      try {
        final res = await apiClient.patch('/customers/$customerId', body: {
          'prescription': rx.toJson(),
        });
        if (res is Map<String, dynamic> && res['data'] != null && res['data']['customer'] != null) {
          final persisted = CustomerModel.fromJson(res['data']['customer'] as Map<String, dynamic>);
          state = state.copyWith(
            customers: state.customers.map((c) => c.id == customerId ? persisted : c).toList(),
          );
        }
      } catch (e) {
        debugPrint('[OptiManager] Notice updating prescription to MongoDB: $e');
      }
    }
  }

  // Frame Inventory Management with duplicate SKU check and inventory logging
  bool addFrame(FrameModel frame, {dynamic apiClient}) {
    final cleanSku = frame.sku.trim().toLowerCase();
    final duplicateExists = state.frames.any((f) => f.sku.trim().toLowerCase() == cleanSku || f.id == frame.id);

    if (duplicateExists) {
      return false;
    }

    state = state.copyWith(frames: [frame, ...state.frames]);
    // Log initial stock entry
    _logStockMovement(
      frame.name,
      'Frame',
      'STOCK ADD',
      frame.stockQuantity,
      0,
      frame.stockQuantity,
      'Initial Inventory Entry',
    );

    if (apiClient != null) {
      apiClient.post('/inventory/frames', body: {
        'name': frame.name,
        'brand': frame.brand,
        'modelNumber': frame.seriesNumber,
        'sku': frame.sku,
        'color': frame.color,
        'type': frame.type,
        'category': frame.type,
        'size': frame.size,
        'material': frame.material,
        'purchasePrice': frame.purchasePrice,
        'sellingPrice': frame.sellingPrice,
        'stockQuantity': frame.stockQuantity,
        'minimumStock': frame.minimumStock,
        'supplier': frame.supplier,
      }).then((res) {
        if (res is Map<String, dynamic> && res['data'] != null) {
          final data = res['data'];
          final frameData = data is Map<String, dynamic> && data['frame'] != null ? data['frame'] : data;
          if (frameData is Map<String, dynamic>) {
            final persisted = FrameModel.fromJson(frameData);
            final updated = state.frames.map((f) => f.id == frame.id ? persisted : f).toList();
            state = state.copyWith(frames: updated);
          }
        }
      }).catchError((e) {
        debugPrint('[OptiManager] Notice saving frame to backend: $e');
      });
    }

    return true;
  }

  bool updateFrame(FrameModel frame, {dynamic apiClient}) {
    final updatedFrames = state.frames.map((f) => f.id == frame.id ? frame : f).toList();
    state = state.copyWith(frames: updatedFrames);

    if (apiClient != null) {
      apiClient.put('/inventory/frames/${frame.id}', body: {
        'name': frame.name,
        'brand': frame.brand,
        'modelNumber': frame.seriesNumber,
        'sku': frame.sku,
        'color': frame.color,
        'type': frame.type,
        'category': frame.type,
        'size': frame.size,
        'material': frame.material,
        'purchasePrice': frame.purchasePrice,
        'sellingPrice': frame.sellingPrice,
        'stockQuantity': frame.stockQuantity,
        'minimumStock': frame.minimumStock,
        'supplier': frame.supplier,
      }).catchError((e) {
        debugPrint('[OptiManager] Notice updating frame in backend: $e');
      });
    }
    return true;
  }

  void updateFrameStock(String frameId, int newQuantity, String reason, {dynamic apiClient}) {
    final updatedFrames = state.frames.map((f) {
      if (f.id == frameId) {
        final diff = newQuantity - f.stockQuantity;
        _logStockMovement(
          f.name,
          'Frame',
          diff > 0 ? 'STOCK ADD' : 'ADJUSTMENT',
          diff,
          f.stockQuantity,
          newQuantity,
          reason,
        );
        return f.copyWith(stockQuantity: newQuantity);
      }
      return f;
    }).toList();

    state = state.copyWith(frames: updatedFrames);

    if (apiClient != null) {
      apiClient.patch('/inventory/frames/$frameId/stock', body: {
        'quantity': newQuantity,
        'reason': reason,
      }).catchError((e) {
        debugPrint('[OptiManager] Notice updating frame stock in backend: $e');
      });
    }
  }

  bool deleteFrame(String frameId, {dynamic apiClient}) {
    final target = state.frames.firstWhere((f) => f.id == frameId, orElse: () => state.frames.first);
    final updated = state.frames.where((f) => f.id != frameId).toList();
    state = state.copyWith(frames: updated);

    _logStockMovement(
      target.name,
      'Frame',
      'ADJUSTMENT',
      -target.stockQuantity,
      target.stockQuantity,
      0,
      'Frame deleted from catalog',
    );

    if (apiClient != null) {
      apiClient.delete('/inventory/frames/$frameId').catchError((e) {
        debugPrint('[OptiManager] Notice deleting frame from backend: $e');
      });
    }
    return true;
  }

  // Dynamic Excel-Like Lens Section Management
  bool addLensSection(String name, {dynamic apiClient, int? boxNumber, String? category}) {
    final cleanName = name.trim().toLowerCase();
    if (state.lensSections.any((s) => s.name.trim().toLowerCase() == cleanName)) {
      return false;
    }

    final newSec = LensSectionModel(
      sectionId: 'sec_${_uuid.v4().substring(0, 8)}',
      shopId: state.shopProfile.shopId,
      name: name.trim(),
      columns: [
        LensColumnModel(columnId: 'col_idx', name: 'No.', type: LensColumnDataType.number),
        LensColumnModel(columnId: 'col_name', name: 'Lens Name', type: LensColumnDataType.text, required: true),
        LensColumnModel(columnId: 'col_sph', name: 'SPH', type: LensColumnDataType.text),
        LensColumnModel(columnId: 'col_cyl', name: 'CYL', type: LensColumnDataType.text),
        LensColumnModel(columnId: 'col_price', name: 'Selling Price (₹)', type: LensColumnDataType.currency),
        LensColumnModel(columnId: 'col_stock', name: 'Stock Quantity', type: LensColumnDataType.stock, isStockLinked: true),
      ],
      rows: const [],
    );
    state = state.copyWith(lensSections: [...state.lensSections, newSec]);

    if (apiClient != null) {
      final payload = Map<String, dynamic>.from(newSec.toJson());
      if (boxNumber != null) payload['boxNumber'] = boxNumber;
      if (category != null) payload['category'] = category;
      apiClient.post('/lenses/sections', body: payload).then((res) {
        if (res is Map<String, dynamic> && res['data'] != null) {
          final data = res['data'];
          final secData = data is Map<String, dynamic> && data['section'] != null ? data['section'] : data;
          if (secData is Map<String, dynamic>) {
            final persisted = LensSectionModel.fromJson(secData);
            final updated = state.lensSections.map((s) => s.sectionId == newSec.sectionId ? persisted : s).toList();
            state = state.copyWith(lensSections: updated);
          }
        }
      }).catchError((e) {
        debugPrint('[OptiManager] Notice saving lens section to backend: $e');
      });
    }

    return true;
  }

  bool renameLensSection(String sectionId, String newName, {dynamic apiClient}) {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return false;
    LensSectionModel? targetSec;
    final updated = state.lensSections.map((sec) {
      if (sec.sectionId == sectionId) {
        targetSec = sec.copyWith(name: trimmed);
        return targetSec!;
      }
      return sec;
    }).toList();
    state = state.copyWith(lensSections: updated);

    if (apiClient != null && targetSec != null) {
      apiClient.put('/lenses/sections/$sectionId', body: targetSec!.toJson()).catchError((e) {
        debugPrint('[OptiManager] Notice renaming lens section in backend: $e');
      });
    }
    return true;
  }

  bool deleteLensSection(String sectionId, {dynamic apiClient}) {
    if (state.lensSections.length <= 1) {
      // Must keep at least one section in catalog
      return false;
    }
    final updated = state.lensSections.where((s) => s.sectionId != sectionId).toList();
    state = state.copyWith(lensSections: updated);

    if (apiClient != null) {
      apiClient.delete('/lenses/sections/$sectionId').catchError((e) {
        debugPrint('[OptiManager] Notice deleting lens section from backend: $e');
      });
    }
    return true;
  }

  void syncLensSectionToBackend(String sectionId, dynamic apiClient) {
    if (apiClient == null) return;
    try {
      final sec = state.lensSections.firstWhere((s) => s.sectionId == sectionId);
      apiClient.put('/lenses/sections/$sectionId', body: sec.toJson()).catchError((e) {
        debugPrint('[OptiManager] Notice syncing lens section to backend: $e');
      });
    } catch (_) {}
  }

  // Dynamic Column Operations with Stable Column IDs & Safety Guardrails
  bool addLensColumn(String sectionId, String colName, LensColumnDataType type) {
    final trimmed = colName.trim();
    if (trimmed.isEmpty) return false;

    bool added = false;
    final updated = state.lensSections.map((sec) {
      if (sec.sectionId == sectionId) {
        final nameExists = sec.columns.any((c) => c.name.trim().toLowerCase() == trimmed.toLowerCase());
        if (nameExists) return sec;

        final colId = 'col_${_uuid.v4().substring(0, 8)}';
        final newCol = LensColumnModel(
          columnId: colId,
          name: trimmed,
          type: type,
          isStockLinked: type == LensColumnDataType.stock,
        );
        added = true;
        return sec.copyWith(columns: [...sec.columns, newCol]);
      }
      return sec;
    }).toList();

    if (added) {
      state = state.copyWith(lensSections: updated);
    }
    return added;
  }

  bool renameLensColumn(String sectionId, String columnId, String newName) {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return false;

    final updated = state.lensSections.map((sec) {
      if (sec.sectionId == sectionId) {
        final cols = sec.columns.map((c) => c.columnId == columnId ? c.copyWith(name: trimmed) : c).toList();
        return sec.copyWith(columns: cols);
      }
      return sec;
    }).toList();
    state = state.copyWith(lensSections: updated);
    return true;
  }

  bool updateLensColumnSettings(
    String sectionId,
    String columnId, {
    String? name,
    LensColumnDataType? type,
    bool? isStockLinked,
    List<String>? dropdownOptions,
  }) {
    final updated = state.lensSections.map((sec) {
      if (sec.sectionId == sectionId) {
        final cols = sec.columns.map((c) {
          if (c.columnId == columnId) {
            return c.copyWith(
              name: name?.trim().isNotEmpty == true ? name!.trim() : c.name,
              type: type ?? c.type,
              isStockLinked: isStockLinked ?? c.isStockLinked,
              dropdownOptions: dropdownOptions ?? c.dropdownOptions,
            );
          }
          return c;
        }).toList();
        return sec.copyWith(columns: cols);
      }
      return sec;
    }).toList();
    state = state.copyWith(lensSections: updated);
    return true;
  }

  /// Deletes a specific column from a section and removes its cell values from all rows.
  /// Prevents deletion only if it is the last remaining column in the section.
  bool deleteLensColumn(String sectionId, String columnId) {
    bool deleted = false;
    final updated = state.lensSections.map((sec) {
      if (sec.sectionId == sectionId) {
        final targetCol = sec.columns.firstWhere(
          (c) => c.columnId == columnId,
          orElse: () => LensColumnModel(columnId: '', name: '', type: LensColumnDataType.text),
        );

        // Always keep at least one column so the section table remains usable
        if (targetCol.columnId.isEmpty || sec.columns.length <= 1) {
          return sec;
        }

        // 1. Remove column definition
        final newCols = sec.columns.where((c) => c.columnId != columnId).toList();

        // 2. Remove associated cell values from all rows in this section
        final newRows = sec.rows.map((r) {
          final cleanedCells = Map<String, String>.from(r.cells)..remove(columnId);
          return r.copyWith(cells: cleanedCells);
        }).toList();

        deleted = true;
        return sec.copyWith(columns: newCols, rows: newRows);
      }
      return sec;
    }).toList();

    if (deleted) {
      state = state.copyWith(lensSections: updated);
    }
    return deleted;
  }

  void addLensRow(String sectionId, {dynamic apiClient}) {
    final updated = state.lensSections.map((sec) {
      if (sec.sectionId == sectionId) {
        final rowId = 'row_${_uuid.v4().substring(0, 8)}';
        final initialCells = <String, String>{};
        for (var col in sec.columns) {
          if (col.columnId == 'col_bb_idx' || col.columnId == 'col_bg_idx' || col.columnId == 'col_pr_idx' || col.columnId == 'col_bf_idx' || col.columnId == 'col_sv_idx' || col.columnId == 'col_idx') {
            initialCells[col.columnId] = '${sec.rows.length + 1}';
          } else if (col.type == LensColumnDataType.stock) {
            initialCells[col.columnId] = '10';
          } else {
            initialCells[col.columnId] = '';
          }
        }
        final newRow = LensRowModel(rowId: rowId, sectionId: sectionId, cells: initialCells);
        return sec.copyWith(rows: [...sec.rows, newRow]);
      }
      return sec;
    }).toList();
    state = state.copyWith(lensSections: updated);

    if (apiClient != null) {
      syncLensSectionToBackend(sectionId, apiClient);
    }
  }

  void updateLensCell(String sectionId, String rowId, String columnId, String value, {dynamic apiClient}) {
    final updated = state.lensSections.map((sec) {
      if (sec.sectionId == sectionId) {
        final rows = sec.rows.map((r) {
          if (r.rowId == rowId) {
            final cells = Map<String, String>.from(r.cells);
            cells[columnId] = value;
            return r.copyWith(cells: cells);
          }
          return r;
        }).toList();
        return sec.copyWith(rows: rows);
      }
      return sec;
    }).toList();
    state = state.copyWith(lensSections: updated);

    if (apiClient != null) {
      syncLensSectionToBackend(sectionId, apiClient);
    }
  }

  void deleteLensRow(String sectionId, String rowId, {dynamic apiClient}) {
    final updated = state.lensSections.map((sec) {
      if (sec.sectionId == sectionId) {
        final rows = sec.rows.where((r) => r.rowId != rowId).toList();
        return sec.copyWith(rows: rows);
      }
      return sec;
    }).toList();
    state = state.copyWith(lensSections: updated);

    if (apiClient != null) {
      syncLensSectionToBackend(sectionId, apiClient);
    }
  }

  /// Restores a previously deleted lens row at its original index (used for 5-second Undo).
  void restoreLensRow(String sectionId, LensRowModel row, {int? index, dynamic apiClient}) {
    final updated = state.lensSections.map((sec) {
      if (sec.sectionId == sectionId) {
        if (sec.rows.any((r) => r.rowId == row.rowId)) return sec;
        final rows = List<LensRowModel>.from(sec.rows);
        final insertAt = index != null ? index.clamp(0, rows.length) : rows.length;
        rows.insert(insertAt, row);
        return sec.copyWith(rows: rows);
      }
      return sec;
    }).toList();
    state = state.copyWith(lensSections: updated);

    if (apiClient != null) {
      syncLensSectionToBackend(sectionId, apiClient);
    }
  }

  // POS Order Creation & Billing Flow with accurate inventory deduction and fixed timestamp
  void createOrder(OrderModel order, {String? customerAddress}) {
    final nextInvNumber = state.shopProfile.startingInvoiceNumber + state.orders.length + 1;
    final invNumber = (order.invoiceNumber.isNotEmpty && order.invoiceNumber != 'INV-TMP')
        ? order.invoiceNumber
        : '${state.shopProfile.invoicePrefix}$nextInvNumber';

    final updatedOrder = OrderModel(
      id: order.id,
      shopId: state.shopProfile.shopId,
      invoiceNumber: invNumber,
      customerId: order.customerId,
      customerName: order.customerName,
      customerPhone: order.customerPhone,
      customerEmail: order.customerEmail,
      frameName: order.frameName,
      lensName: order.lensName,
      totalCost: order.totalCost,
      advancePaid: order.advancePaid,
      balanceDue: order.balanceDue,
      prescription: order.prescription,
      items: order.items,
      grossSubtotal: order.grossSubtotal,
      discount: order.discount,
      taxAmount: order.taxAmount,
      netTotal: order.netTotal,
      paidAmount: order.paidAmount,
      remainingAmount: order.remainingAmount,
      paymentStatus: order.paymentStatus,
      paymentMethod: order.paymentMethod,
      orderDate: order.orderDate, // Fixed authoritative creation timestamp
      notes: order.notes,
    );

    // Update Customer Spent, Order Count & Balance, or create if new
    final cleanOrderPhone = order.customerPhone.replaceAll(RegExp(r'\s+'), '');
    final existingIdx = state.customers.indexWhere((c) =>
        c.id == order.customerId ||
        (cleanOrderPhone.isNotEmpty &&
            c.phone.replaceAll(RegExp(r'\s+'), '') == cleanOrderPhone));

    List<CustomerModel> updatedCustomers;
    if (existingIdx != -1) {
      final existing = state.customers[existingIdx];
      updatedCustomers = List<CustomerModel>.from(state.customers);
      updatedCustomers[existingIdx] = existing.copyWith(
        id: order.customerId.isNotEmpty ? order.customerId : existing.id,
        totalSpent: existing.totalSpent + updatedOrder.netTotal,
        totalOrdersCount: existing.totalOrdersCount + 1,
        outstandingBalance: existing.outstandingBalance + updatedOrder.remainingAmount,
        prescription: order.prescription ?? existing.prescription,
        address: (customerAddress != null && customerAddress.isNotEmpty) ? customerAddress : existing.address,
      );
    } else {
      final newCustomer = CustomerModel(
        id: order.customerId.isNotEmpty ? order.customerId : 'cust_${DateTime.now().millisecondsSinceEpoch}',
        shopId: state.shopProfile.shopId,
        name: order.customerName,
        phone: order.customerPhone,
        whatsApp: order.customerPhone,
        address: customerAddress ?? '',
        totalSpent: updatedOrder.netTotal,
        totalOrdersCount: 1,
        outstandingBalance: updatedOrder.remainingAmount,
        prescription: order.prescription,
      );
      updatedCustomers = [newCustomer, ...state.customers];
    }

    // Deduct Frame Stock from inventory if a frame was purchased
    var currentFrames = List<FrameModel>.from(state.frames);
    for (var item in order.items) {
      if (item.category == 'Frame') {
        final frameIndex = currentFrames.indexWhere((f) => item.title.contains(f.sku) || item.title.contains(f.name));
        if (frameIndex != -1) {
          final targetFrame = currentFrames[frameIndex];
          final prevStock = targetFrame.stockQuantity;
          final newStock = (prevStock - item.quantity).clamp(0, 999999);
          currentFrames[frameIndex] = targetFrame.copyWith(stockQuantity: newStock);
          _logStockMovement(
            targetFrame.name,
            'Frame',
            'SALE',
            -item.quantity,
            prevStock,
            newStock,
            'Order #${updatedOrder.invoiceNumber}',
          );
        } else {
          _logStockMovement(
            item.title,
            item.category,
            'SALE',
            -item.quantity,
            10,
            (10 - item.quantity).clamp(0, 999999),
            'Order #${updatedOrder.invoiceNumber}',
          );
        }
      } else {
        _logStockMovement(
          item.title,
          item.category,
          'SALE',
          -item.quantity,
          10,
          (10 - item.quantity).clamp(0, 999999),
          'Order #${updatedOrder.invoiceNumber}',
        );
      }
    }

    state = state.copyWith(
      orders: [updatedOrder, ...state.orders],
      customers: updatedCustomers,
      frames: currentFrames,
    );
  }

  // Marketing Campaigns
  void sendCampaign(String title, String segment, String body, int recipientCount) {
    final cmp = CampaignModel(
      id: 'cmp_${_uuid.v4().substring(0, 8)}',
      shopId: state.shopProfile.shopId,
      title: title,
      targetSegment: segment,
      messageContent: body,
      totalRecipients: recipientCount,
      sentCount: (recipientCount * 0.96).round(),
      failedCount: (recipientCount * 0.04).round(),
    );
    state = state.copyWith(campaigns: [cmp, ...state.campaigns]);
  }

  void addMarketingTemplate(String title, String category, String body) {
    final tpl = MarketingTemplate(
      id: 'tpl_${_uuid.v4().substring(0, 8)}',
      title: title,
      category: category,
      messageBody: body,
    );
    state = state.copyWith(templates: [...state.templates, tpl]);
  }

  void _logStockMovement(String product, String type, String action, int change, int prev, int nextVal, String reason) {
    final log = StockMovementModel(
      id: 'sm_${_uuid.v4().substring(0, 8)}',
      shopId: state.shopProfile.shopId,
      productName: product,
      productType: type,
      action: action,
      quantityChange: change,
      previousStock: prev,
      newStock: nextVal,
      createdBy: state.currentUser.name,
      reason: reason,
    );
    state = state.copyWith(stockLogs: [log, ...state.stockLogs]);
  }

  List<CustomerModel> _updateCustomerById(
    List<CustomerModel> customers,
    String customerId,
    CustomerModel Function(CustomerModel) updater,
  ) {
    if (customerId.isEmpty) return customers;
    final idx = customers.indexWhere((c) => c.id == customerId);
    if (idx == -1) return customers;
    final next = List<CustomerModel>.from(customers);
    next[idx] = updater(next[idx]);
    return next;
  }

  // Record subsequent payment against balance due
  Future<bool> recordPayment(String orderId, double amount, {String paymentMethod = 'cash', String notes = '', dynamic apiClient}) async {
    if (amount <= 0) return false;

    final orderIndex = state.orders.indexWhere((o) => o.id == orderId);
    final existingOrder = orderIndex != -1 ? state.orders[orderIndex] : null;

    if (apiClient != null) {
      try {
        final res = await apiClient.post('/sales/$orderId/payments', body: {
          'amount': amount,
          'paymentMethod': paymentMethod,
          'notes': notes,
        });
        if (res is Map<String, dynamic> && res['data'] != null && res['data']['order'] != null) {
          final updatedOrder = OrderModel.fromJson(res['data']['order'] as Map<String, dynamic>);
          final updatedOrders = List<OrderModel>.from(state.orders);
          if (orderIndex != -1) {
            updatedOrders[orderIndex] = updatedOrder;
          } else {
            updatedOrders.insert(0, updatedOrder);
          }

          final paidDelta = existingOrder != null
              ? (updatedOrder.paidAmount - existingOrder.paidAmount).clamp(0.0, double.infinity)
              : amount;
          final updatedCustomers = _updateCustomerById(
            state.customers,
            updatedOrder.customerId,
            (c) => c.copyWith(
              outstandingBalance: (c.outstandingBalance - paidDelta).clamp(0.0, double.infinity),
            ),
          );

          state = state.copyWith(orders: updatedOrders, customers: updatedCustomers);
          PdfService.invalidateCache(shopId: updatedOrder.shopId, orderId: updatedOrder.id);
          return true;
        }
      } catch (e) {
        debugPrint('[OptiManager] recordPayment error: $e');
      }
    }

    if (orderIndex == -1 || existingOrder == null) return false;

    final targetOrder = existingOrder;
    if (targetOrder.isCancelled || targetOrder.remainingAmount <= 0) return false;

    final effectiveTotal = targetOrder.netTotal > 0 ? targetOrder.netTotal : targetOrder.totalCost;
    final newPaid = (targetOrder.paidAmount + amount).clamp(0.0, effectiveTotal);
    final actualDelta = (newPaid - targetOrder.paidAmount).clamp(0.0, double.infinity);
    final newRemaining = (effectiveTotal - newPaid).clamp(0.0, double.infinity);
    final newPaymentStatus = newRemaining == 0 ? PaymentStatus.paid : PaymentStatus.partiallyPaid;

    final newTxn = PaymentTransactionModel(
      transactionId: 'TXN_${DateTime.now().millisecondsSinceEpoch}',
      type: 'payment',
      amount: amount,
      paymentMethod: targetOrder.paymentMethod,
      date: DateTime.now(),
      notes: notes.isNotEmpty ? notes : 'Balance payment received',
      recordedBy: state.currentUser.name,
    );

    final updated = OrderModel(
      id: targetOrder.id,
      shopId: targetOrder.shopId,
      invoiceNumber: targetOrder.invoiceNumber,
      customerId: targetOrder.customerId,
      customerName: targetOrder.customerName,
      customerPhone: targetOrder.customerPhone,
      customerEmail: targetOrder.customerEmail,
      frameName: targetOrder.frameName,
      lensName: targetOrder.lensName,
      totalCost: targetOrder.totalCost,
      advancePaid: targetOrder.advancePaid,
      balanceDue: newRemaining,
      prescription: targetOrder.prescription,
      items: targetOrder.items,
      grossSubtotal: targetOrder.grossSubtotal,
      discount: targetOrder.discount,
      taxAmount: targetOrder.taxAmount,
      netTotal: targetOrder.netTotal,
      paidAmount: newPaid,
      remainingAmount: newRemaining,
      refundedAmount: targetOrder.refundedAmount,
      paymentStatus: newPaymentStatus,
      paymentMethod: targetOrder.paymentMethod,
      status: targetOrder.status,
      payments: [...targetOrder.payments, newTxn],
      cancellation: targetOrder.cancellation,
      orderDate: targetOrder.orderDate,
      notes: targetOrder.notes,
    );

    final updatedOrders = List<OrderModel>.from(state.orders);
    updatedOrders[orderIndex] = updated;
    final updatedCustomers = _updateCustomerById(
      state.customers,
      targetOrder.customerId,
      (c) => c.copyWith(
        outstandingBalance: (c.outstandingBalance - actualDelta).clamp(0.0, double.infinity),
      ),
    );
    state = state.copyWith(orders: updatedOrders, customers: updatedCustomers);
    PdfService.invalidateCache(shopId: targetOrder.shopId, orderId: targetOrder.id);
    return true;
  }

  // Cancel order with refund & actual loss tracking (Owner authorized)
  Future<bool> cancelOrder(
    String orderId, {
    required String reason,
    double refundAmount = 0.0,
    String refundMethod = 'cash',
    bool refundPending = false,
    double nonRefundableCharge = 0.0,
    double incurredCost = 0.0,
    double recoveries = 0.0,
    bool restockInventory = false,
    String lossCategory = 'Cancellation Expense',
    String lossDescription = '',
    dynamic apiClient,
  }) async {
    if (reason.trim().isEmpty) return false;

    final orderIndex = state.orders.indexWhere((o) => o.id == orderId);
    final existingOrder = orderIndex != -1 ? state.orders[orderIndex] : null;

    if (apiClient != null) {
      try {
        final res = await apiClient.post('/sales/$orderId/cancel', body: {
          'reason': reason.trim(),
          'refundAmount': refundAmount,
          'refundMethod': refundMethod,
          'refundPending': refundPending,
          'nonRefundableCharge': nonRefundableCharge,
          'incurredCost': incurredCost,
          'recoveries': recoveries,
          'restockInventory': restockInventory,
          'lossCategory': lossCategory,
          'lossDescription': lossDescription,
        });
        if (res is Map<String, dynamic> && res['data'] != null && res['data']['order'] != null) {
          final updatedOrder = OrderModel.fromJson(res['data']['order'] as Map<String, dynamic>);
          final updatedOrders = List<OrderModel>.from(state.orders);
          if (orderIndex != -1) {
            updatedOrders[orderIndex] = updatedOrder;
          }
          final prevRemaining = existingOrder?.remainingAmount ?? 0.0;
          final updatedCustomers = _updateCustomerById(
            state.customers,
            updatedOrder.customerId,
            (c) => c.copyWith(
              totalSpent: (c.totalSpent - updatedOrder.netTotal).clamp(0.0, double.infinity),
              totalOrdersCount: (c.totalOrdersCount - 1).clamp(0, 999999),
              outstandingBalance: (c.outstandingBalance - prevRemaining).clamp(0.0, double.infinity),
            ),
          );
          state = state.copyWith(orders: updatedOrders, customers: updatedCustomers);
          PdfService.invalidateCache(shopId: updatedOrder.shopId, orderId: updatedOrder.id);
          return true;
        }
      } catch (e) {
        debugPrint('[OptiManager] cancelOrder error: $e');
      }
    }

    if (orderIndex == -1 || existingOrder == null) return false;

    final targetOrder = existingOrder;
    if (targetOrder.isCancelled) return false;

    final actualLoss = (incurredCost - recoveries).clamp(0.0, double.infinity);
    final cancellationInfo = OrderCancellationModel(
      cancelledAt: DateTime.now(),
      cancelledBy: state.currentUser.name,
      reason: reason.trim(),
      refundAmount: refundPending ? 0.0 : refundAmount,
      pendingRefundAmount: refundPending ? refundAmount : 0.0,
      isRefundPending: refundPending,
      nonRefundableCharge: nonRefundableCharge,
      incurredCost: incurredCost,
      recoveries: recoveries,
      actualLoss: actualLoss,
      restocked: restockInventory,
    );

    final List<PaymentTransactionModel> txns = List.from(targetOrder.payments);
    if (!refundPending && refundAmount > 0) {
      txns.add(PaymentTransactionModel(
        transactionId: 'REF_${DateTime.now().millisecondsSinceEpoch}',
        type: 'refund',
        amount: refundAmount,
        paymentMethod: targetOrder.paymentMethod,
        date: DateTime.now(),
        notes: 'Cancellation Refund: ${reason.trim()}',
        recordedBy: state.currentUser.name,
      ));
    } else {
      txns.add(PaymentTransactionModel(
        transactionId: 'CAN_${DateTime.now().millisecondsSinceEpoch}',
        type: 'cancellation',
        amount: refundPending ? refundAmount : 0.0,
        paymentMethod: targetOrder.paymentMethod,
        date: DateTime.now(),
        notes: 'Cancelled: ${reason.trim()}${refundPending ? " (Refund Pending: ₹$refundAmount)" : ""}',
        recordedBy: state.currentUser.name,
      ));
    }

    final newRefunded = refundPending ? targetOrder.refundedAmount : targetOrder.refundedAmount + refundAmount;
    final paymentStatus = refundPending
        ? PaymentStatus.refundPending
        : (newRefunded >= targetOrder.paidAmount && targetOrder.paidAmount > 0
            ? PaymentStatus.refunded
            : (newRefunded > 0 ? PaymentStatus.partiallyRefunded : targetOrder.paymentStatus));

    final updated = OrderModel(
      id: targetOrder.id,
      shopId: targetOrder.shopId,
      invoiceNumber: targetOrder.invoiceNumber,
      customerId: targetOrder.customerId,
      customerName: targetOrder.customerName,
      customerPhone: targetOrder.customerPhone,
      customerEmail: targetOrder.customerEmail,
      frameName: targetOrder.frameName,
      lensName: targetOrder.lensName,
      totalCost: targetOrder.totalCost,
      advancePaid: targetOrder.advancePaid,
      balanceDue: 0.0,
      prescription: targetOrder.prescription,
      items: targetOrder.items,
      grossSubtotal: targetOrder.grossSubtotal,
      discount: targetOrder.discount,
      taxAmount: targetOrder.taxAmount,
      netTotal: targetOrder.netTotal,
      paidAmount: targetOrder.paidAmount,
      remainingAmount: 0.0,
      refundedAmount: newRefunded,
      pendingRefundAmount: refundPending ? refundAmount : 0.0,
      paymentStatus: paymentStatus,
      paymentMethod: targetOrder.paymentMethod,
      status: OrderStatus.cancelled,
      deliveryStatus: DeliveryStatus.cancelled,
      payments: txns,
      cancellation: cancellationInfo,
      orderDate: targetOrder.orderDate,
      notes: targetOrder.notes,
    );

    final updatedOrders = List<OrderModel>.from(state.orders);
    updatedOrders[orderIndex] = updated;

    // Adjust customer total metrics and clear cancelled order's unpaid balance
    final updatedCustomers = _updateCustomerById(
      state.customers,
      targetOrder.customerId,
      (c) => c.copyWith(
        totalSpent: (c.totalSpent - targetOrder.netTotal).clamp(0.0, double.infinity),
        totalOrdersCount: (c.totalOrdersCount - 1).clamp(0, 999999),
        outstandingBalance: (c.outstandingBalance - targetOrder.remainingAmount).clamp(0.0, double.infinity),
      ),
    );

    state = state.copyWith(orders: updatedOrders, customers: updatedCustomers);
    PdfService.invalidateCache(shopId: targetOrder.shopId, orderId: targetOrder.id);
    return true;
  }

  // Issue partial or full refund on an order (Owner Authorized)
  Future<bool> issueRefund(
    String orderId,
    double amount, {
    String reason = '',
    String paymentMethod = 'cash',
    dynamic apiClient,
  }) async {
    if (amount <= 0) return false;

    if (apiClient != null) {
      try {
        final res = await apiClient.post('/sales/$orderId/refunds', body: {
          'amount': amount,
          'reason': reason,
          'paymentMethod': paymentMethod,
        });
        if (res is Map<String, dynamic> && res['data'] != null && res['data']['order'] != null) {
          final updatedOrder = OrderModel.fromJson(res['data']['order'] as Map<String, dynamic>);
          state = state.copyWith(
            orders: state.orders.map((o) => o.id == orderId ? updatedOrder : o).toList(),
          );
          PdfService.invalidateCache(shopId: updatedOrder.shopId, orderId: updatedOrder.id);
          return true;
        }
      } catch (e) {
        debugPrint('[OptiManager] issueRefund error: $e');
      }
    }

    final orderIndex = state.orders.indexWhere((o) => o.id == orderId);
    if (orderIndex == -1) return false;

    final targetOrder = state.orders[orderIndex];
    final maxRefundable = (targetOrder.paidAmount - targetOrder.refundedAmount).clamp(0.0, double.infinity);
    if (amount > maxRefundable) return false;

    final newRefunded = targetOrder.refundedAmount + amount;
    final newPending = (targetOrder.pendingRefundAmount - amount).clamp(0.0, double.infinity);

    final newPaymentStatus = (newRefunded >= targetOrder.paidAmount && targetOrder.paidAmount > 0)
        ? PaymentStatus.refunded
        : (newRefunded > 0 ? PaymentStatus.partiallyRefunded : targetOrder.paymentStatus);

    PaymentMethod parseMethod(String method) {
      if (method == 'upi') return PaymentMethod.upi;
      if (method == 'card') return PaymentMethod.card;
      if (method == 'bank_transfer') return PaymentMethod.bankTransfer;
      if (method == 'cash') return PaymentMethod.cash;
      return PaymentMethod.other;
    }

    final refundTxn = PaymentTransactionModel(
      transactionId: 'REF_${DateTime.now().millisecondsSinceEpoch}',
      type: 'refund',
      amount: amount,
      paymentMethod: parseMethod(paymentMethod),
      date: DateTime.now(),
      notes: reason.isNotEmpty ? reason : 'Customer refund issued',
      recordedBy: state.currentUser.name,
    );

    final updated = OrderModel(
      id: targetOrder.id,
      shopId: targetOrder.shopId,
      invoiceNumber: targetOrder.invoiceNumber,
      customerId: targetOrder.customerId,
      customerName: targetOrder.customerName,
      customerPhone: targetOrder.customerPhone,
      customerEmail: targetOrder.customerEmail,
      frameName: targetOrder.frameName,
      lensName: targetOrder.lensName,
      totalCost: targetOrder.totalCost,
      advancePaid: targetOrder.advancePaid,
      balanceDue: targetOrder.balanceDue,
      prescription: targetOrder.prescription,
      items: targetOrder.items,
      grossSubtotal: targetOrder.grossSubtotal,
      discount: targetOrder.discount,
      taxAmount: targetOrder.taxAmount,
      netTotal: targetOrder.netTotal,
      paidAmount: targetOrder.paidAmount,
      remainingAmount: targetOrder.remainingAmount,
      refundedAmount: newRefunded,
      pendingRefundAmount: newPending,
      paymentStatus: newPaymentStatus,
      paymentMethod: targetOrder.paymentMethod,
      status: targetOrder.status,
      deliveryStatus: targetOrder.deliveryStatus,
      payments: [...targetOrder.payments, refundTxn],
      cancellation: targetOrder.cancellation != null
          ? OrderCancellationModel(
              cancelledAt: targetOrder.cancellation!.cancelledAt,
              cancelledBy: targetOrder.cancellation!.cancelledBy,
              reason: targetOrder.cancellation!.reason,
              refundAmount: targetOrder.cancellation!.refundAmount + amount,
              pendingRefundAmount: newPending,
              isRefundPending: newPending > 0,
              nonRefundableCharge: targetOrder.cancellation!.nonRefundableCharge,
              incurredCost: targetOrder.cancellation!.incurredCost,
              recoveries: targetOrder.cancellation!.recoveries,
              actualLoss: targetOrder.cancellation!.actualLoss,
              restocked: targetOrder.cancellation!.restocked,
            )
          : null,
      orderDate: targetOrder.orderDate,
      notes: targetOrder.notes,
    );

    final updatedOrders = List<OrderModel>.from(state.orders);
    updatedOrders[orderIndex] = updated;
    state = state.copyWith(orders: updatedOrders);
    PdfService.invalidateCache(shopId: targetOrder.shopId, orderId: targetOrder.id);
    return true;
  }

  // Update order delivery and handover status
  Future<bool> updateDeliveryStatus(
    String orderId,
    DeliveryStatus deliveryStatus, {
    String notes = '',
    dynamic apiClient,
  }) async {
    String apiDeliveryStatus = 'pending';
    switch (deliveryStatus) {
      case DeliveryStatus.delivered:
        apiDeliveryStatus = 'delivered';
        break;
      case DeliveryStatus.readyForPickup:
        apiDeliveryStatus = 'ready_for_pickup';
        break;
      case DeliveryStatus.inLab:
        apiDeliveryStatus = 'in_lab';
        break;
      case DeliveryStatus.returned:
        apiDeliveryStatus = 'returned';
        break;
      case DeliveryStatus.cancelled:
        apiDeliveryStatus = 'cancelled';
        break;
      case DeliveryStatus.pending:
        apiDeliveryStatus = 'pending';
        break;
    }

    if (apiClient != null) {
      try {
        final res = await apiClient.patch('/sales/$orderId/delivery', body: {
          'deliveryStatus': apiDeliveryStatus,
          'notes': notes,
        });
        if (res is Map<String, dynamic> && res['data'] != null && res['data']['order'] != null) {
          final updatedOrder = OrderModel.fromJson(res['data']['order'] as Map<String, dynamic>);
          state = state.copyWith(
            orders: state.orders.map((o) => o.id == orderId ? updatedOrder : o).toList(),
          );
          return true;
        }
      } catch (e) {
        debugPrint('[OptiManager] updateDeliveryStatus error: $e');
      }
    }

    final orderIndex = state.orders.indexWhere((o) => o.id == orderId);
    if (orderIndex == -1) return false;

    final targetOrder = state.orders[orderIndex];
    final isDelivered = deliveryStatus == DeliveryStatus.delivered;
    final newOrderStatus = isDelivered ? OrderStatus.delivered : targetOrder.status;

    final updated = OrderModel(
      id: targetOrder.id,
      shopId: targetOrder.shopId,
      invoiceNumber: targetOrder.invoiceNumber,
      customerId: targetOrder.customerId,
      customerName: targetOrder.customerName,
      customerPhone: targetOrder.customerPhone,
      customerEmail: targetOrder.customerEmail,
      frameName: targetOrder.frameName,
      lensName: targetOrder.lensName,
      totalCost: targetOrder.totalCost,
      advancePaid: targetOrder.advancePaid,
      balanceDue: targetOrder.balanceDue,
      prescription: targetOrder.prescription,
      items: targetOrder.items,
      grossSubtotal: targetOrder.grossSubtotal,
      discount: targetOrder.discount,
      taxAmount: targetOrder.taxAmount,
      netTotal: targetOrder.netTotal,
      paidAmount: targetOrder.paidAmount,
      remainingAmount: targetOrder.remainingAmount,
      refundedAmount: targetOrder.refundedAmount,
      pendingRefundAmount: targetOrder.pendingRefundAmount,
      paymentStatus: targetOrder.paymentStatus,
      paymentMethod: targetOrder.paymentMethod,
      status: newOrderStatus,
      deliveryStatus: deliveryStatus,
      payments: [
        ...targetOrder.payments,
        PaymentTransactionModel(
          transactionId: 'EVT_${DateTime.now().millisecondsSinceEpoch}',
          type: 'delivery',
          amount: 0.0,
          paymentMethod: PaymentMethod.other,
          date: DateTime.now(),
          notes: 'Delivery status updated to ${deliveryStatus.name}. $notes'.trim(),
          recordedBy: state.currentUser.name,
        ),
      ],
      cancellation: targetOrder.cancellation,
      orderDate: targetOrder.orderDate,
      deliveryDate: isDelivered ? DateTime.now() : targetOrder.deliveryDate,
      notes: targetOrder.notes,
    );

    final updatedOrders = List<OrderModel>.from(state.orders);
    updatedOrders[orderIndex] = updated;
    state = state.copyWith(orders: updatedOrders);
    return true;
  }

  // Record documented cancellation cost / loss (Owner Authorized)
  Future<bool> recordLoss(
    String orderId,
    double amount, {
    String category = 'Cancellation Expense',
    String description = '',
    String reference = '',
    double recoveries = 0.0,
    dynamic apiClient,
  }) async {
    if (amount <= 0) return false;

    if (apiClient != null) {
      try {
        final res = await apiClient.post('/sales/$orderId/losses', body: {
          'amount': amount,
          'category': category,
          'description': description,
          'reference': reference,
          'recoveries': recoveries,
        });
        if (res is Map<String, dynamic> && res['data'] != null && res['data']['order'] != null) {
          final updatedOrder = OrderModel.fromJson(res['data']['order'] as Map<String, dynamic>);
          state = state.copyWith(
            orders: state.orders.map((o) => o.id == orderId ? updatedOrder : o).toList(),
          );
          return true;
        }
      } catch (e) {
        debugPrint('[OptiManager] recordLoss error: $e');
      }
    }

    final orderIndex = state.orders.indexWhere((o) => o.id == orderId);
    if (orderIndex == -1) return false;

    final targetOrder = state.orders[orderIndex];
    final lossId = 'LOSS_${DateTime.now().millisecondsSinceEpoch}';
    final newLoss = OrderLossModel(
      lossId: lossId,
      category: category,
      amount: amount,
      description: description,
      reference: reference,
      recordedBy: state.currentUser.name,
      approvalStatus: 'approved',
      approvedBy: state.currentUser.name,
      approvedAt: DateTime.now(),
    );

    final newLosses = [...targetOrder.losses, newLoss];
    final actualLoss = (amount - recoveries).clamp(0.0, double.infinity);

    final updated = OrderModel(
      id: targetOrder.id,
      shopId: targetOrder.shopId,
      invoiceNumber: targetOrder.invoiceNumber,
      customerId: targetOrder.customerId,
      customerName: targetOrder.customerName,
      customerPhone: targetOrder.customerPhone,
      customerEmail: targetOrder.customerEmail,
      frameName: targetOrder.frameName,
      lensName: targetOrder.lensName,
      totalCost: targetOrder.totalCost,
      advancePaid: targetOrder.advancePaid,
      balanceDue: targetOrder.balanceDue,
      prescription: targetOrder.prescription,
      items: targetOrder.items,
      grossSubtotal: targetOrder.grossSubtotal,
      discount: targetOrder.discount,
      taxAmount: targetOrder.taxAmount,
      netTotal: targetOrder.netTotal,
      paidAmount: targetOrder.paidAmount,
      remainingAmount: targetOrder.remainingAmount,
      refundedAmount: targetOrder.refundedAmount,
      pendingRefundAmount: targetOrder.pendingRefundAmount,
      paymentStatus: targetOrder.paymentStatus,
      paymentMethod: targetOrder.paymentMethod,
      status: targetOrder.status,
      deliveryStatus: targetOrder.deliveryStatus,
      payments: [
        ...targetOrder.payments,
        PaymentTransactionModel(
          transactionId: lossId,
          type: 'loss',
          amount: actualLoss,
          paymentMethod: PaymentMethod.other,
          date: DateTime.now(),
          notes: 'Loss recorded: [$category] $description',
          recordedBy: state.currentUser.name,
        ),
      ],
      losses: newLosses,
      cancellation: targetOrder.cancellation != null
          ? OrderCancellationModel(
              cancelledAt: targetOrder.cancellation!.cancelledAt,
              cancelledBy: targetOrder.cancellation!.cancelledBy,
              reason: targetOrder.cancellation!.reason,
              refundAmount: targetOrder.cancellation!.refundAmount,
              pendingRefundAmount: targetOrder.cancellation!.pendingRefundAmount,
              isRefundPending: targetOrder.cancellation!.isRefundPending,
              nonRefundableCharge: targetOrder.cancellation!.nonRefundableCharge,
              incurredCost: (targetOrder.cancellation!.incurredCost + amount),
              recoveries: recoveries > 0 ? recoveries : targetOrder.cancellation!.recoveries,
              actualLoss: (targetOrder.cancellation!.actualLoss + actualLoss),
              restocked: targetOrder.cancellation!.restocked,
            )
          : null,
      orderDate: targetOrder.orderDate,
      notes: targetOrder.notes,
    );

    final updatedOrders = List<OrderModel>.from(state.orders);
    updatedOrders[orderIndex] = updated;
    state = state.copyWith(orders: updatedOrders);
    PdfService.invalidateCache(shopId: targetOrder.shopId, orderId: targetOrder.id);
    return true;
  }

  // Customer Archival
  Future<bool> archiveCustomer(String customerId, {String reason = '', dynamic apiClient}) async {
    if (apiClient != null) {
      try {
        await apiClient.patch('/customers/$customerId/archive', body: {'reason': reason});
      } catch (e) {
        debugPrint('[OptiManager] archiveCustomer error: $e');
      }
    }
    state = state.copyWith(
      customers: state.customers
          .map((c) => c.id == customerId
              ? c.copyWith(isArchived: true, archivedAt: DateTime.now(), archivedBy: state.currentUser.name)
              : c)
          .toList(),
    );
    return true;
  }

  Future<bool> unarchiveCustomer(String customerId, {dynamic apiClient}) async {
    if (apiClient != null) {
      try {
        await apiClient.patch('/customers/$customerId/unarchive');
      } catch (e) {
        debugPrint('[OptiManager] unarchiveCustomer error: $e');
      }
    }
    state = state.copyWith(
      customers: state.customers
          .map((c) => c.id == customerId
              ? c.copyWith(isArchived: false, archivedAt: null, archivedBy: null)
              : c)
          .toList(),
    );
    return true;
  }
}


final appStateProvider = NotifierProvider<AppStateNotifier, AppState>(AppStateNotifier.new);
