class FrameModel {
  final String id;
  final String shopId;
  final String name;
  final String brand;
  final String seriesNumber;
  final String sku;
  final String color;
  final String type; // Full Rim, Half Rim, Rimless, Kids, Sports, Sunglasses
  final String size; // Medium, 52-18-140
  final String material;
  final double purchasePrice;
  final double sellingPrice;
  final int stockQuantity;
  final int minimumStock;
  final String supplier;

  FrameModel({
    required this.id,
    required this.shopId,
    required this.name,
    required this.brand,
    required this.seriesNumber,
    required this.sku,
    required this.color,
    required this.type,
    required this.size,
    this.material = 'Acetate',
    required this.purchasePrice,
    required this.sellingPrice,
    required this.stockQuantity,
    this.minimumStock = 5,
    this.supplier = 'Luxottica India',
  });

  bool get isLowStock => stockQuantity <= minimumStock && stockQuantity > 0;
  bool get isOutOfStock => stockQuantity <= 0;

  FrameModel copyWith({
    String? id,
    String? shopId,
    String? name,
    String? brand,
    String? seriesNumber,
    String? sku,
    String? color,
    String? type,
    String? size,
    String? material,
    double? purchasePrice,
    double? sellingPrice,
    int? stockQuantity,
    int? minimumStock,
    String? supplier,
  }) {
    return FrameModel(
      id: id ?? this.id,
      shopId: shopId ?? this.shopId,
      name: name ?? this.name,
      brand: brand ?? this.brand,
      seriesNumber: seriesNumber ?? this.seriesNumber,
      sku: sku ?? this.sku,
      color: color ?? this.color,
      type: type ?? this.type,
      size: size ?? this.size,
      material: material ?? this.material,
      purchasePrice: purchasePrice ?? this.purchasePrice,
      sellingPrice: sellingPrice ?? this.sellingPrice,
      stockQuantity: stockQuantity ?? this.stockQuantity,
      minimumStock: minimumStock ?? this.minimumStock,
      supplier: supplier ?? this.supplier,
    );
  }

  factory FrameModel.fromJson(Map<String, dynamic> json) {
    return FrameModel(
      id: json['id'] as String? ?? json['_id'] as String? ?? '',
      shopId: json['shopId'] as String? ?? '',
      name: json['name'] as String? ?? '',
      brand: json['brand'] as String? ?? '',
      seriesNumber: json['seriesNumber'] as String? ?? json['modelNumber'] as String? ?? '',
      sku: json['sku'] as String? ?? '',
      color: json['color'] as String? ?? '',
      type: json['type'] as String? ?? json['category'] as String? ?? 'Full Rim',
      size: json['size'] as String? ?? 'Medium',
      material: json['material'] as String? ?? 'Acetate',
      purchasePrice: (json['purchasePrice'] as num?)?.toDouble() ?? 0.0,
      sellingPrice: (json['sellingPrice'] as num?)?.toDouble() ?? 0.0,
      stockQuantity: (json['stockQuantity'] as num?)?.toInt() ?? 0,
      minimumStock: (json['minimumStock'] as num?)?.toInt() ?? (json['minStockAlert'] as num?)?.toInt() ?? 5,
      supplier: json['supplier'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'shopId': shopId,
        'name': name,
        'brand': brand,
        'seriesNumber': seriesNumber,
        'sku': sku,
        'color': color,
        'type': type,
        'size': size,
        'material': material,
        'purchasePrice': purchasePrice,
        'sellingPrice': sellingPrice,
        'stockQuantity': stockQuantity,
        'minimumStock': minimumStock,
        'supplier': supplier,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is FrameModel && other.id == id);

  @override
  int get hashCode => id.hashCode;
}
