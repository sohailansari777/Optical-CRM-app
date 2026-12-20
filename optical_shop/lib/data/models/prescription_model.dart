class EyeMetrics {
  final String sph;
  final String cyl;
  final String axis;
  final String add;
  final String pd;
  final String prism;
  final String base;
  final String vision;

  EyeMetrics({
    this.sph = '',
    this.cyl = '',
    this.axis = '',
    this.add = '',
    this.pd = '',
    this.prism = '',
    this.base = '',
    this.vision = '',
  });

  Map<String, dynamic> toJson() => {
        'sph': sph,
        'cyl': cyl,
        'axis': axis,
        'add': add,
        'pd': pd,
        'prism': prism,
        'base': base,
        'vision': vision,
      };

  factory EyeMetrics.fromJson(Map<String, dynamic> json) => EyeMetrics(
        sph: json['sph']?.toString() ?? '',
        cyl: json['cyl']?.toString() ?? '',
        axis: json['axis']?.toString() ?? '',
        add: json['add']?.toString() ?? '',
        pd: json['pd']?.toString() ?? '',
        prism: json['prism']?.toString() ?? '',
        base: json['base']?.toString() ?? '',
        vision: json['vision']?.toString() ?? '',
      );
}

class PrescriptionModel {
  final String id;
  final String customerId;
  final EyeMetrics rightEye; // OD / RE
  final EyeMetrics leftEye; // OS / LE
  final String doctorName;
  final DateTime date;
  final String notes;
  final String? orderId;
  final String? orderInvoiceNumber;

  PrescriptionModel({
    required this.id,
    required this.customerId,
    required this.rightEye,
    required this.leftEye,
    this.doctorName = '',
    DateTime? date,
    this.notes = '',
    this.orderId,
    this.orderInvoiceNumber,
  }) : date = date ?? DateTime.now();

  Map<String, dynamic> toJson() => {
        'id': id,
        'customerId': customerId,
        'rightEye': rightEye.toJson(),
        'leftEye': leftEye.toJson(),
        'doctorName': doctorName,
        'date': date.toIso8601String(),
        'notes': notes,
        if (orderId != null) 'orderId': orderId,
        if (orderInvoiceNumber != null) 'orderInvoiceNumber': orderInvoiceNumber,
        // Flat representation for backend & export compatibility
        'sphRight': rightEye.sph,
        'cylRight': rightEye.cyl,
        'axisRight': rightEye.axis,
        'addRight': rightEye.add,
        'visionRight': rightEye.vision,
        'sphLeft': leftEye.sph,
        'cylLeft': leftEye.cyl,
        'axisLeft': leftEye.axis,
        'addLeft': leftEye.add,
        'visionLeft': leftEye.vision,
        'pd': rightEye.pd.isNotEmpty ? rightEye.pd : leftEye.pd,
      };

  factory PrescriptionModel.fromJson(Map<String, dynamic> json) {
    EyeMetrics rEye;
    EyeMetrics lEye;

    if (json['rightEye'] is Map<String, dynamic>) {
      rEye = EyeMetrics.fromJson(json['rightEye'] as Map<String, dynamic>);
    } else {
      rEye = EyeMetrics(
        sph: json['sphRight']?.toString() ?? '',
        cyl: json['cylRight']?.toString() ?? '',
        axis: json['axisRight']?.toString() ?? '',
        add: json['addRight']?.toString() ?? '',
        vision: json['visionRight']?.toString() ?? '',
        pd: json['pd']?.toString() ?? '',
      );
    }

    if (json['leftEye'] is Map<String, dynamic>) {
      lEye = EyeMetrics.fromJson(json['leftEye'] as Map<String, dynamic>);
    } else {
      lEye = EyeMetrics(
        sph: json['sphLeft']?.toString() ?? '',
        cyl: json['cylLeft']?.toString() ?? '',
        axis: json['axisLeft']?.toString() ?? '',
        add: json['addLeft']?.toString() ?? '',
        vision: json['visionLeft']?.toString() ?? '',
        pd: json['pd']?.toString() ?? '',
      );
    }

    DateTime rxDate;
    if (json['date'] != null) {
      rxDate = DateTime.tryParse(json['date'].toString()) ?? DateTime.now();
    } else {
      rxDate = DateTime.now();
    }

    return PrescriptionModel(
      id: json['id']?.toString() ?? json['_id']?.toString() ?? '',
      customerId: json['customerId']?.toString() ?? '',
      rightEye: rEye,
      leftEye: lEye,
      doctorName: json['doctorName']?.toString() ?? '',
      date: rxDate,
      notes: json['notes']?.toString() ?? '',
      orderId: json['orderId']?.toString(),
      orderInvoiceNumber: json['orderInvoiceNumber']?.toString(),
    );
  }
}
