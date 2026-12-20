import 'prescription_model.dart';

class CustomerModel {
  final String id;
  final String shopId;
  final String name;
  final String phone;
  final String whatsApp;
  final String email;
  final String address;
  final String city;
  final String state;
  final String pincode;
  final String gender;
  final String dob;
  final String notes;
  final DateTime createdAt;
  final PrescriptionModel? prescription;
  final List<PrescriptionModel> prescriptionHistory;
  final double totalSpent;
  final int totalOrdersCount;
  final double outstandingBalance;
  final bool isArchived;
  final DateTime? archivedAt;
  final String? archivedBy;

  CustomerModel({
    required this.id,
    required this.shopId,
    required this.name,
    required this.phone,
    required this.whatsApp,
    this.email = '',
    this.address = '',
    this.city = '',
    this.state = '',
    this.pincode = '',
    this.gender = 'Other',
    this.dob = '',
    this.notes = '',
    DateTime? createdAt,
    this.prescription,
    List<PrescriptionModel>? prescriptionHistory,
    this.totalSpent = 0.0,
    this.totalOrdersCount = 0,
    this.outstandingBalance = 0.0,
    this.isArchived = false,
    this.archivedAt,
    this.archivedBy,
  })  : createdAt = createdAt ?? DateTime.now(),
        prescriptionHistory = prescriptionHistory ?? [];

  CustomerModel copyWith({
    String? id,
    String? shopId,
    String? name,
    String? phone,
    String? whatsApp,
    String? email,
    String? address,
    String? city,
    String? state,
    String? pincode,
    String? gender,
    String? dob,
    String? notes,
    DateTime? createdAt,
    PrescriptionModel? prescription,
    List<PrescriptionModel>? prescriptionHistory,
    double? totalSpent,
    int? totalOrdersCount,
    double? outstandingBalance,
    bool? isArchived,
    DateTime? archivedAt,
    String? archivedBy,
  }) {
    return CustomerModel(
      id: id ?? this.id,
      shopId: shopId ?? this.shopId,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      whatsApp: whatsApp ?? this.whatsApp,
      email: email ?? this.email,
      address: address ?? this.address,
      city: city ?? this.city,
      state: state ?? this.state,
      pincode: pincode ?? this.pincode,
      gender: gender ?? this.gender,
      dob: dob ?? this.dob,
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
      prescription: prescription ?? this.prescription,
      prescriptionHistory: prescriptionHistory ?? this.prescriptionHistory,
      totalSpent: totalSpent ?? this.totalSpent,
      totalOrdersCount: totalOrdersCount ?? this.totalOrdersCount,
      outstandingBalance: outstandingBalance ?? this.outstandingBalance,
      isArchived: isArchived ?? this.isArchived,
      archivedAt: archivedAt ?? this.archivedAt,
      archivedBy: archivedBy ?? this.archivedBy,
    );
  }

  factory CustomerModel.fromJson(Map<String, dynamic> json) {
    return CustomerModel(
      id: json['id'] as String? ?? json['_id'] as String? ?? '',
      shopId: json['shopId'] as String? ?? '',
      name: json['name'] as String? ?? '',
      phone: json['phone'] as String? ?? '',
      whatsApp: json['whatsApp'] as String? ?? json['phone'] as String? ?? '',
      email: json['email'] as String? ?? '',
      address: json['address'] as String? ?? '',
      city: json['city'] as String? ?? '',
      state: json['state'] as String? ?? '',
      pincode: json['pincode'] as String? ?? '',
      gender: json['gender'] as String? ?? 'Other',
      dob: json['dob'] as String? ?? '',
      notes: json['notes'] as String? ?? '',
      createdAt: json['createdAt'] != null ? DateTime.tryParse(json['createdAt'].toString()) : null,
      prescription: json['prescription'] != null && json['prescription'] is Map<String, dynamic>
          ? PrescriptionModel.fromJson(json['prescription'] as Map<String, dynamic>)
          : null,
      prescriptionHistory: json['prescriptionHistory'] is List
          ? (json['prescriptionHistory'] as List)
              .whereType<Map<String, dynamic>>()
              .map((x) => PrescriptionModel.fromJson(x))
              .toList()
          : [],
      totalSpent: (json['totalSpent'] as num?)?.toDouble() ?? 0.0,
      totalOrdersCount: (json['totalOrdersCount'] as num?)?.toInt() ?? 0,
      outstandingBalance: (json['outstandingBalance'] as num?)?.toDouble() ?? 0.0,
      isArchived: json['isArchived'] as bool? ?? false,
      archivedAt: json['archivedAt'] != null ? DateTime.tryParse(json['archivedAt'].toString()) : null,
      archivedBy: json['archivedBy'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'shopId': shopId,
        'name': name,
        'phone': phone,
        'whatsApp': whatsApp,
        'email': email,
        'address': address,
        'city': city,
        'state': state,
        'pincode': pincode,
        'gender': gender,
        'dob': dob,
        'notes': notes,
        'prescription': prescription?.toJson(),
        'prescriptionHistory': prescriptionHistory.map((p) => p.toJson()).toList(),
        'totalSpent': totalSpent,
        'totalOrdersCount': totalOrdersCount,
        'outstandingBalance': outstandingBalance,
        'isArchived': isArchived,
        'archivedAt': archivedAt?.toIso8601String(),
        'archivedBy': archivedBy,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is CustomerModel && other.id == id);

  @override
  int get hashCode => id.hashCode;
}
