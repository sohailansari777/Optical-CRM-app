enum LensColumnDataType { text, number, decimal, currency, date, dropdown, checkbox, stock }

class LensColumnModel {
  final String columnId;
  final String name;
  final LensColumnDataType type;
  final bool required;
  final List<String> dropdownOptions;
  final bool isStockLinked;

  LensColumnModel({
    required this.columnId,
    required this.name,
    required this.type,
    this.required = false,
    this.dropdownOptions = const [],
    this.isStockLinked = false,
  });

  LensColumnModel copyWith({
    String? columnId,
    String? name,
    LensColumnDataType? type,
    bool? required,
    List<String>? dropdownOptions,
    bool? isStockLinked,
  }) {
    return LensColumnModel(
      columnId: columnId ?? this.columnId,
      name: name ?? this.name,
      type: type ?? this.type,
      required: required ?? this.required,
      dropdownOptions: dropdownOptions ?? List.from(this.dropdownOptions),
      isStockLinked: isStockLinked ?? this.isStockLinked,
    );
  }

  factory LensColumnModel.fromJson(Map<String, dynamic> json) {
    LensColumnDataType parseType(String? t) {
      return LensColumnDataType.values.firstWhere(
        (v) => v.name == t,
        orElse: () => LensColumnDataType.text,
      );
    }

    return LensColumnModel(
      columnId: json['columnId'] as String? ?? '',
      name: json['name'] as String? ?? '',
      type: parseType(json['type'] as String?),
      required: json['required'] as bool? ?? false,
      dropdownOptions: (json['dropdownOptions'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? const [],
      isStockLinked: json['isStockLinked'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
        'columnId': columnId,
        'name': name,
        'type': type.name,
        'required': required,
        'dropdownOptions': dropdownOptions,
        'isStockLinked': isStockLinked,
      };
}

class LensRowModel {
  final String rowId;
  final String sectionId;
  final Map<String, String> cells; // columnId -> value

  LensRowModel({
    required this.rowId,
    required this.sectionId,
    required this.cells,
  });

  LensRowModel copyWith({
    String? rowId,
    String? sectionId,
    Map<String, String>? cells,
  }) {
    return LensRowModel(
      rowId: rowId ?? this.rowId,
      sectionId: sectionId ?? this.sectionId,
      cells: cells ?? Map.from(this.cells),
    );
  }

  factory LensRowModel.fromJson(Map<String, dynamic> json) {
    final rawCells = json['cells'] as Map<String, dynamic>? ?? {};
    final stringCells = rawCells.map((k, v) => MapEntry(k, v?.toString() ?? ''));
    return LensRowModel(
      rowId: json['rowId'] as String? ?? '',
      sectionId: json['sectionId'] as String? ?? '',
      cells: stringCells,
    );
  }

  Map<String, dynamic> toJson() => {
        'rowId': rowId,
        'sectionId': sectionId,
        'cells': cells,
      };
}

class LensSectionModel {
  final String sectionId;
  final String shopId;
  final String name; // Box 1: Blue Block Blue, Box 2: Progressive Lenses, etc.
  final List<LensColumnModel> columns;
  final List<LensRowModel> rows;

  LensSectionModel({
    required this.sectionId,
    required this.shopId,
    required this.name,
    required this.columns,
    required this.rows,
  });

  LensSectionModel copyWith({
    String? sectionId,
    String? shopId,
    String? name,
    List<LensColumnModel>? columns,
    List<LensRowModel>? rows,
  }) {
    return LensSectionModel(
      sectionId: sectionId ?? this.sectionId,
      shopId: shopId ?? this.shopId,
      name: name ?? this.name,
      columns: columns ?? List.from(this.columns),
      rows: rows ?? List.from(this.rows),
    );
  }

  factory LensSectionModel.fromJson(Map<String, dynamic> json) {
    final rawCols = json['columns'] as List<dynamic>? ?? [];
    final cols = rawCols.map((c) => LensColumnModel.fromJson(c as Map<String, dynamic>)).toList();
    final rawRows = json['rows'] as List<dynamic>? ?? [];
    final rowsList = rawRows.map((r) => LensRowModel.fromJson(r as Map<String, dynamic>)).toList();

    return LensSectionModel(
      sectionId: json['sectionId'] as String? ?? json['id'] as String? ?? json['_id'] as String? ?? '',
      shopId: json['shopId'] as String? ?? '',
      name: json['name'] as String? ?? '',
      columns: cols,
      rows: rowsList,
    );
  }

  Map<String, dynamic> toJson() => {
        'sectionId': sectionId,
        'shopId': shopId,
        'name': name,
        'columns': columns.map((c) => c.toJson()).toList(),
        'rows': rows.map((r) => r.toJson()).toList(),
      };
}
