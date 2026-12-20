import 'prescription_model.dart';

enum PaymentStatus { paid, partiallyPaid, pending, refundPending, partiallyRefunded, refunded }
enum PaymentMethod { cash, upi, card, bankTransfer, other }
enum OrderStatus {
  draft,
  pending,
  confirmed,
  inProgress,
  readyForPickup,
  delivered,
  completed,
  cancelled,
}
enum DeliveryStatus {
  pending,
  inLab,
  readyForPickup,
  delivered,
  returned,
  cancelled,
}

class PaymentTransactionModel {
  final String transactionId;
  final String type; // 'advance', 'payment', 'refund', 'refund_reversal', 'cancellation', 'loss', 'status_change', 'delivery'
  final double amount;
  final PaymentMethod paymentMethod;
  final DateTime date;
  final String notes;
  final String recordedBy;
  final String? userId;
  final String? reference;
  final String? idempotencyKey;

  PaymentTransactionModel({
    required this.transactionId,
    required this.type,
    required this.amount,
    required this.paymentMethod,
    DateTime? date,
    this.notes = '',
    this.recordedBy = 'Staff',
    this.userId,
    this.reference,
    this.idempotencyKey,
  }) : date = date ?? DateTime.now();

  factory PaymentTransactionModel.fromJson(Map<String, dynamic> json) {
    PaymentMethod parseMethod(String? method) {
      if (method == 'upi') return PaymentMethod.upi;
      if (method == 'card') return PaymentMethod.card;
      if (method == 'bank_transfer') return PaymentMethod.bankTransfer;
      if (method == 'cash') return PaymentMethod.cash;
      return PaymentMethod.other;
    }

    return PaymentTransactionModel(
      transactionId: json['transactionId'] as String? ?? json['id'] as String? ?? '',
      type: json['type'] as String? ?? 'payment',
      amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
      paymentMethod: parseMethod(json['paymentMethod'] as String?),
      date: json['date'] != null ? DateTime.tryParse(json['date'].toString()) : null,
      notes: json['notes'] as String? ?? '',
      recordedBy: json['recordedBy'] as String? ?? 'Staff',
      userId: json['userId'] as String?,
      reference: json['reference'] as String?,
      idempotencyKey: json['idempotencyKey'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'transactionId': transactionId,
        'type': type,
        'amount': amount,
        'paymentMethod': paymentMethod.name,
        'date': date.toIso8601String(),
        'notes': notes,
        'recordedBy': recordedBy,
        'userId': userId,
        'reference': reference,
        'idempotencyKey': idempotencyKey,
      };
}

class OrderLossModel {
  final String lossId;
  final String category;
  final double amount;
  final String description;
  final String reference;
  final String recordedBy;
  final DateTime recordedAt;
  final String approvalStatus; // 'approved', 'pending_approval', 'rejected'
  final String approvedBy;
  final DateTime? approvedAt;
  final bool isReversed;
  final String reversalReason;
  final String reversedBy;
  final DateTime? reversedAt;

  OrderLossModel({
    required this.lossId,
    required this.category,
    required this.amount,
    required this.description,
    this.reference = '',
    this.recordedBy = 'Owner',
    DateTime? recordedAt,
    this.approvalStatus = 'approved',
    this.approvedBy = '',
    this.approvedAt,
    this.isReversed = false,
    this.reversalReason = '',
    this.reversedBy = '',
    this.reversedAt,
  }) : recordedAt = recordedAt ?? DateTime.now();

  factory OrderLossModel.fromJson(Map<String, dynamic> json) {
    return OrderLossModel(
      lossId: json['lossId'] as String? ?? json['id'] as String? ?? '',
      category: json['category'] as String? ?? 'Cancellation Expense',
      amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
      description: json['description'] as String? ?? '',
      reference: json['reference'] as String? ?? '',
      recordedBy: json['recordedBy'] as String? ?? 'Owner',
      recordedAt: json['recordedAt'] != null ? DateTime.tryParse(json['recordedAt'].toString()) : null,
      approvalStatus: json['approvalStatus'] as String? ?? 'approved',
      approvedBy: json['approvedBy'] as String? ?? '',
      approvedAt: json['approvedAt'] != null ? DateTime.tryParse(json['approvedAt'].toString()) : null,
      isReversed: json['isReversed'] as bool? ?? false,
      reversalReason: json['reversalReason'] as String? ?? '',
      reversedBy: json['reversedBy'] as String? ?? '',
      reversedAt: json['reversedAt'] != null ? DateTime.tryParse(json['reversedAt'].toString()) : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'lossId': lossId,
        'category': category,
        'amount': amount,
        'description': description,
        'reference': reference,
        'recordedBy': recordedBy,
        'recordedAt': recordedAt.toIso8601String(),
        'approvalStatus': approvalStatus,
        'approvedBy': approvedBy,
        'approvedAt': approvedAt?.toIso8601String(),
        'isReversed': isReversed,
        'reversalReason': reversalReason,
        'reversedBy': reversedBy,
        'reversedAt': reversedAt?.toIso8601String(),
      };

  bool get isApproved => approvalStatus == 'approved';
}

class OrderCancellationModel {
  final DateTime? cancelledAt;
  final String cancelledBy;
  final String reason;
  final double refundAmount;
  final double pendingRefundAmount;
  final bool isRefundPending;
  final double nonRefundableCharge;
  final double incurredCost;
  final double recoveries;
  final double actualLoss;
  final bool restocked;

  OrderCancellationModel({
    this.cancelledAt,
    this.cancelledBy = 'Owner',
    this.reason = '',
    this.refundAmount = 0.0,
    this.pendingRefundAmount = 0.0,
    this.isRefundPending = false,
    this.nonRefundableCharge = 0.0,
    this.incurredCost = 0.0,
    this.recoveries = 0.0,
    this.actualLoss = 0.0,
    this.restocked = false,
  });

  factory OrderCancellationModel.fromJson(Map<String, dynamic> json) {
    return OrderCancellationModel(
      cancelledAt: json['cancelledAt'] != null ? DateTime.tryParse(json['cancelledAt'].toString()) : null,
      cancelledBy: json['cancelledBy'] as String? ?? 'Owner',
      reason: json['reason'] as String? ?? '',
      refundAmount: (json['refundAmount'] as num?)?.toDouble() ?? 0.0,
      pendingRefundAmount: (json['pendingRefundAmount'] as num?)?.toDouble() ?? 0.0,
      isRefundPending: json['isRefundPending'] as bool? ?? false,
      nonRefundableCharge: (json['nonRefundableCharge'] as num?)?.toDouble() ?? 0.0,
      incurredCost: (json['incurredCost'] as num?)?.toDouble() ?? 0.0,
      recoveries: (json['recoveries'] as num?)?.toDouble() ?? 0.0,
      actualLoss: (json['actualLoss'] as num?)?.toDouble() ?? 0.0,
      restocked: json['restocked'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
        'cancelledAt': cancelledAt?.toIso8601String(),
        'cancelledBy': cancelledBy,
        'reason': reason,
        'refundAmount': refundAmount,
        'pendingRefundAmount': pendingRefundAmount,
        'isRefundPending': isRefundPending,
        'nonRefundableCharge': nonRefundableCharge,
        'incurredCost': incurredCost,
        'recoveries': recoveries,
        'actualLoss': actualLoss,
        'restocked': restocked,
      };
}

class OrderItemModel {
  final String id;
  final String title;
  final String category;
  final double price;
  final int quantity;

  OrderItemModel({
    required this.id,
    required this.title,
    required this.category,
    required this.price,
    this.quantity = 1,
  });

  double get totalPrice => price * quantity;

  factory OrderItemModel.fromJson(Map<String, dynamic> json) {
    return OrderItemModel(
      id: json['id'] as String? ?? json['_id'] as String? ?? '',
      title: json['title'] as String? ?? json['name'] as String? ?? '',
      category: json['category'] as String? ?? 'General',
      price: (json['price'] as num?)?.toDouble() ?? 0.0,
      quantity: (json['quantity'] as num?)?.toInt() ?? 1,
    );
  }

  Map<String, dynamic> toJson() => {
        'title': title,
        'category': category,
        'price': price,
        'quantity': quantity,
        'totalPrice': totalPrice,
      };
}

class OrderModel {
  final String id;
  final String shopId;
  final String invoiceNumber;
  final String customerId;
  final String customerName;
  final String customerPhone;
  final String customerEmail;
  final String customerAddress;
  final String frameName;
  final String lensName;
  final double totalCost;
  final double advancePaid;
  final double balanceDue;
  final PrescriptionModel? prescription;
  final List<OrderItemModel> items;
  final double grossSubtotal;
  final double discount;
  final double taxAmount;
  final double netTotal;
  final double paidAmount;
  final double remainingAmount;
  final double refundedAmount;
  final double pendingRefundAmount;
  final PaymentStatus paymentStatus;
  final PaymentMethod paymentMethod;
  final OrderStatus status;
  final DeliveryStatus deliveryStatus;
  final List<PaymentTransactionModel> payments;
  final List<OrderLossModel> losses;
  final OrderCancellationModel? cancellation;
  final double? costPrice;
  final DateTime orderDate;
  final DateTime? deliveryDate;
  final String notes;

  OrderModel({
    required this.id,
    required this.shopId,
    required this.invoiceNumber,
    required this.customerId,
    required this.customerName,
    required this.customerPhone,
    this.customerEmail = '',
    this.customerAddress = '',
    this.frameName = '',
    this.lensName = '',
    double? totalCost,
    double? advancePaid,
    double? balanceDue,
    this.prescription,
    required this.items,
    required this.grossSubtotal,
    this.discount = 0.0,
    required this.taxAmount,
    required this.netTotal,
    required this.paidAmount,
    required this.remainingAmount,
    this.refundedAmount = 0.0,
    this.pendingRefundAmount = 0.0,
    required this.paymentStatus,
    required this.paymentMethod,
    this.status = OrderStatus.confirmed,
    this.deliveryStatus = DeliveryStatus.pending,
    List<PaymentTransactionModel>? payments,
    List<OrderLossModel>? losses,
    this.cancellation,
    this.costPrice,
    DateTime? orderDate,
    this.deliveryDate,
    this.notes = '',
  })  : totalCost = totalCost ?? netTotal,
        advancePaid = advancePaid ?? paidAmount,
        balanceDue = balanceDue ?? remainingAmount,
        payments = payments ?? [],
        losses = losses ?? [],
        orderDate = orderDate ?? DateTime.now();

  bool get isCancelled => status == OrderStatus.cancelled;

  bool get isCompletedSale =>
      !isCancelled &&
      (status == OrderStatus.delivered ||
          status == OrderStatus.completed ||
          deliveryStatus == DeliveryStatus.delivered);

  bool get isRefundPending =>
      paymentStatus == PaymentStatus.refundPending ||
      pendingRefundAmount > 0 ||
      (cancellation?.isRefundPending ?? false);

  String get orderStatusText {
    switch (status) {
      case OrderStatus.draft:
        return 'Draft';
      case OrderStatus.pending:
        return 'Pending';
      case OrderStatus.confirmed:
        return 'Confirmed';
      case OrderStatus.inProgress:
        return 'In Progress';
      case OrderStatus.readyForPickup:
        return 'Ready for Pickup';
      case OrderStatus.delivered:
        return 'Delivered';
      case OrderStatus.completed:
        return 'Completed';
      case OrderStatus.cancelled:
        return 'Cancelled';
    }
  }

  String get deliveryStatusText {
    switch (deliveryStatus) {
      case DeliveryStatus.pending:
        return 'Pending';
      case DeliveryStatus.inLab:
        return 'In Lab';
      case DeliveryStatus.readyForPickup:
        return 'Ready for Pickup';
      case DeliveryStatus.delivered:
        return 'Delivered';
      case DeliveryStatus.returned:
        return 'Returned';
      case DeliveryStatus.cancelled:
        return 'Cancelled';
    }
  }

  String get paymentStatusText {
    switch (paymentStatus) {
      case PaymentStatus.paid:
        return 'Paid';
      case PaymentStatus.partiallyPaid:
        return 'Partial';
      case PaymentStatus.pending:
        return 'Unpaid';
      case PaymentStatus.refundPending:
        return 'Refund Pending';
      case PaymentStatus.partiallyRefunded:
        return 'Partially Refunded';
      case PaymentStatus.refunded:
        return 'Refunded';
    }
  }

  String get paymentMethodText {
    switch (paymentMethod) {
      case PaymentMethod.cash:
        return 'Cash';
      case PaymentMethod.upi:
        return 'UPI';
      case PaymentMethod.card:
        return 'Card';
      case PaymentMethod.bankTransfer:
        return 'Bank Transfer';
      case PaymentMethod.other:
        return 'Other';
    }
  }

  factory OrderModel.fromJson(Map<String, dynamic> json) {
    PaymentStatus parseStatus(String? status) {
      final s = (status ?? 'unpaid').toLowerCase();
      if (s == 'paid') return PaymentStatus.paid;
      if (s == 'partially_paid' || s == 'partial') return PaymentStatus.partiallyPaid;
      if (s == 'refund_pending') return PaymentStatus.refundPending;
      if (s == 'partially_refunded') return PaymentStatus.partiallyRefunded;
      if (s == 'refunded') return PaymentStatus.refunded;
      return PaymentStatus.pending;
    }

    PaymentMethod parseMethod(String? method) {
      if (method == 'upi') return PaymentMethod.upi;
      if (method == 'card') return PaymentMethod.card;
      if (method == 'bank_transfer') return PaymentMethod.bankTransfer;
      if (method == 'cash') return PaymentMethod.cash;
      return PaymentMethod.other;
    }

    OrderStatus parseOrderStatus(String? st) {
      final s = (st ?? 'confirmed').toLowerCase();
      if (s == 'cancelled') return OrderStatus.cancelled;
      if (s == 'delivered') return OrderStatus.delivered;
      if (s == 'completed') return OrderStatus.completed;
      if (s == 'in_progress' || s == 'in_lab') return OrderStatus.inProgress;
      if (s == 'ready_for_pickup' || s == 'ready') return OrderStatus.readyForPickup;
      if (s == 'pending') return OrderStatus.pending;
      if (s == 'draft') return OrderStatus.draft;
      return OrderStatus.confirmed;
    }

    DeliveryStatus parseDeliveryStatus(String? ds) {
      final s = (ds ?? 'pending').toLowerCase();
      if (s == 'delivered') return DeliveryStatus.delivered;
      if (s == 'ready_for_pickup') return DeliveryStatus.readyForPickup;
      if (s == 'in_lab') return DeliveryStatus.inLab;
      if (s == 'returned') return DeliveryStatus.returned;
      if (s == 'cancelled') return DeliveryStatus.cancelled;
      return DeliveryStatus.pending;
    }

    final rawItems = json['items'] as List<dynamic>? ?? [];
    final itemsList = rawItems.map((i) => OrderItemModel.fromJson(i as Map<String, dynamic>)).toList();

    final rawPayments = json['payments'] as List<dynamic>? ?? [];
    final paymentsList = rawPayments.map((p) => PaymentTransactionModel.fromJson(p as Map<String, dynamic>)).toList();

    final rawLosses = json['losses'] as List<dynamic>? ?? [];
    final lossesList = rawLosses.map((l) => OrderLossModel.fromJson(l as Map<String, dynamic>)).toList();

    return OrderModel(
      id: json['id'] as String? ?? json['_id'] as String? ?? '',
      shopId: json['shopId'] as String? ?? '',
      invoiceNumber: json['invoiceNumber'] as String? ?? '',
      customerId: json['customerId'] is Map
          ? ((json['customerId'] as Map)['_id'] ?? (json['customerId'] as Map)['id'])?.toString() ?? ''
          : json['customerId']?.toString() ?? '',
      customerName: json['customerName'] as String? ?? '',
      customerPhone: json['customerPhone'] as String? ?? '',
      customerEmail: json['customerEmail'] as String? ?? '',
      customerAddress: json['customerAddress'] as String? ??
          json['address'] as String? ??
          (json['customerId'] is Map ? (json['customerId'] as Map)['address'] as String? : null) ??
          '',
      frameName: json['frameName'] as String? ?? '',
      lensName: json['lensName'] as String? ?? '',
      totalCost: (json['totalCost'] as num?)?.toDouble() ?? (json['netTotal'] as num?)?.toDouble() ?? (json['total'] as num?)?.toDouble() ?? 0.0,
      advancePaid: (json['advancePaid'] as num?)?.toDouble() ?? (json['paidAmount'] as num?)?.toDouble() ?? 0.0,
      balanceDue: (json['balanceDue'] as num?)?.toDouble() ?? (json['remainingAmount'] as num?)?.toDouble() ?? 0.0,
      prescription: json['prescription'] != null && json['prescription'] is Map<String, dynamic>
          ? PrescriptionModel.fromJson(json['prescription'] as Map<String, dynamic>)
          : null,
      items: itemsList,
      grossSubtotal: (json['grossSubtotal'] as num?)?.toDouble() ?? (json['subtotal'] as num?)?.toDouble() ?? 0.0,
      discount: (json['discount'] as num?)?.toDouble() ?? 0.0,
      taxAmount: (json['taxAmount'] as num?)?.toDouble() ?? (json['tax'] as num?)?.toDouble() ?? 0.0,
      netTotal: (json['netTotal'] as num?)?.toDouble() ?? (json['total'] as num?)?.toDouble() ?? 0.0,
      paidAmount: (json['paidAmount'] as num?)?.toDouble() ?? 0.0,
      remainingAmount: (json['remainingAmount'] as num?)?.toDouble() ?? (json['balanceDue'] as num?)?.toDouble() ?? 0.0,
      refundedAmount: (json['refundedAmount'] as num?)?.toDouble() ?? 0.0,
      pendingRefundAmount: (json['pendingRefundAmount'] as num?)?.toDouble() ?? 0.0,
      paymentStatus: parseStatus(json['paymentStatus'] as String?),
      paymentMethod: parseMethod(json['paymentMethod'] as String?),
      status: parseOrderStatus(json['status'] as String?),
      deliveryStatus: parseDeliveryStatus(json['deliveryStatus'] as String?),
      payments: paymentsList,
      losses: lossesList,
      cancellation: json['cancellation'] != null && json['cancellation'] is Map<String, dynamic>
          ? OrderCancellationModel.fromJson(json['cancellation'] as Map<String, dynamic>)
          : null,
      costPrice: (json['costPrice'] as num?)?.toDouble(),
      orderDate: json['orderDate'] != null ? DateTime.tryParse(json['orderDate'].toString()) : null,
      deliveryDate: json['deliveryDate'] != null ? DateTime.tryParse(json['deliveryDate'].toString()) : null,
      notes: json['notes'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'shopId': shopId,
        'invoiceNumber': invoiceNumber,
        'customerId': customerId,
        'customerName': customerName,
        'customerPhone': customerPhone,
        'customerEmail': customerEmail,
        'customerAddress': customerAddress,
        'frameName': frameName,
        'lensName': lensName,
        'totalCost': totalCost,
        'advancePaid': advancePaid,
        'balanceDue': balanceDue,
        'items': items.map((i) => i.toJson()).toList(),
        'grossSubtotal': grossSubtotal,
        'discount': discount,
        'taxAmount': taxAmount,
        'netTotal': netTotal,
        'paidAmount': paidAmount,
        'remainingAmount': remainingAmount,
        'refundedAmount': refundedAmount,
        'pendingRefundAmount': pendingRefundAmount,
        'paymentStatus': paymentStatus.name,
        'paymentMethod': paymentMethod.name,
        'status': status.name,
        'deliveryStatus': deliveryStatus.name,
        'payments': payments.map((p) => p.toJson()).toList(),
        'losses': losses.map((l) => l.toJson()).toList(),
        'cancellation': cancellation?.toJson(),
        'orderDate': orderDate.toIso8601String(),
        'deliveryDate': deliveryDate?.toIso8601String(),
        'notes': notes,
      };
}
