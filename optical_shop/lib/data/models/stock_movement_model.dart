class StockMovementModel {
  final String id;
  final String shopId;
  final String productName;
  final String productType; // Frame, Lens
  final String action; // Sale, Stock Add, Adjustment, Return
  final int quantityChange; // +10, -2
  final int previousStock;
  final int newStock;
  final String createdBy;
  final DateTime timestamp;
  final String reason;

  StockMovementModel({
    required this.id,
    required this.shopId,
    required this.productName,
    required this.productType,
    required this.action,
    required this.quantityChange,
    required this.previousStock,
    required this.newStock,
    required this.createdBy,
    DateTime? timestamp,
    this.reason = '',
  }) : timestamp = timestamp ?? DateTime.now();
}
