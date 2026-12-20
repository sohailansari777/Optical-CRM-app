import 'package:optical_shop/data/models/shop_profile_model.dart';
import 'package:optical_shop/data/models/user_model.dart';
import 'package:optical_shop/data/models/customer_model.dart';
import 'package:optical_shop/data/models/prescription_model.dart';
import 'package:optical_shop/data/models/frame_model.dart';

import 'package:optical_shop/data/models/lens_section_model.dart';
import 'package:optical_shop/providers/app_state_provider.dart';
import 'package:optical_shop/data/models/order_model.dart';
import 'package:optical_shop/data/models/campaign_model.dart';
import 'package:optical_shop/data/models/stock_movement_model.dart';

/// Centralized realistic mock database and repeatable seed data supplier for OptiManager.
class MockDatabase {
  static const String defaultShopId = 'shop_eye_con_01';

  static ShopProfileModel get shopProfile => ShopProfileModel(
    shopId: defaultShopId,
    shopName: 'EYE CON',
    ownerName: 'Nooral Opticals Group',
    logoUrl: 'https://images.unsplash.com/photo-1572635196237-14b3f281503f?w=150',
    phone: '+91 98765 43210',
    whatsApp: '+91 98765 43210',
    email: 'eyecon.opticals@gmail.com',
    address: 'Main Road, City Center, Sector 4',
    city: 'Bokaro Steel City',
    state: 'Jharkhand',
    pincode: '827004',
    gstNumber: '20ABCDE1234F1Z5',
    website: 'www.eyeconopticals.com',
    invoicePrefix: 'INV-',
    startingInvoiceNumber: 1001,
    currency: '₹',
    defaultGstRate: 18.0,
    invoiceTerms: '1. Goods once sold will not be taken back.\n2. 6 Months Warranty on Frame Coating.\n3. Please verify prescription before leaving.',
    invoiceFooter: 'Thank you for trusting EYE CON — Group of Nooral Opticals!',
  );

  static UserModel get currentUser => UserModel(
    id: 'user_01',
    shopId: defaultShopId,
    name: 'Sohail Ahmad',
    email: 'owner@eyecon.com',
    phone: '+91 98765 43210',
    role: UserRole.owner,
  );

  /// Generates fresh, un-mutated seed customer records with consistent spending and order metrics.
  static List<CustomerModel> getSeedCustomers() => [
    CustomerModel(
      id: 'cust_101',
      shopId: defaultShopId,
      name: 'Rahul Kumar',
      phone: '9876543210',
      whatsApp: '9876543210',
      email: 'rahul.kumar@example.com',
      address: 'House #42, Road No 3, Sector 4',
      city: 'Bokaro',
      state: 'Jharkhand',
      pincode: '827004',
      gender: 'Male',
      dob: '1995-08-14',
      totalSpent: 8496.0,
      totalOrdersCount: 1,
      prescription: PrescriptionModel(
        id: 'rx_101',
        customerId: 'cust_101',
        doctorName: 'Dr. A. K. Sharma (M.S. Ophthal)',
        rightEye: EyeMetrics(sph: '-2.50', cyl: '-0.75', axis: '90', add: '+1.50', pd: '31.5'),
        leftEye: EyeMetrics(sph: '-2.00', cyl: '-1.00', axis: '85', add: '+1.50', pd: '31.5'),
        notes: 'Constant wear for computer work. Recommended Blue Block Progressive.',
      ),
      prescriptionHistory: [
        PrescriptionModel(
          id: 'rx_101_old',
          customerId: 'cust_101',
          doctorName: 'Dr. A. K. Sharma',
          date: DateTime.now().subtract(const Duration(days: 240)),
          rightEye: EyeMetrics(sph: '-2.00', cyl: '-0.50', axis: '90', add: '+1.25', pd: '31.5'),
          leftEye: EyeMetrics(sph: '-1.75', cyl: '-0.75', axis: '85', add: '+1.25', pd: '31.5'),
        ),
      ],
    ),
    CustomerModel(
      id: 'cust_102',
      shopId: defaultShopId,
      name: 'Priya Sharma',
      phone: '9812345678',
      whatsApp: '9812345678',
      email: 'priya.sharma@example.com',
      address: 'Flat 302, Green Valley Apartments',
      city: 'Ranchi',
      state: 'Jharkhand',
      pincode: '834001',
      gender: 'Female',
      dob: '1998-11-03',
      totalSpent: 3500.0,
      totalOrdersCount: 1,
      prescription: PrescriptionModel(
        id: 'rx_102',
        customerId: 'cust_102',
        doctorName: 'Dr. R. N. Sinha',
        rightEye: EyeMetrics(sph: '-1.25', cyl: '-0.50', axis: '180', add: '0.00', pd: '30.0'),
        leftEye: EyeMetrics(sph: '-1.50', cyl: '-0.25', axis: '175', add: '0.00', pd: '30.0'),
        notes: 'Single vision anti-glare lenses.',
      ),
    ),
    CustomerModel(
      id: 'cust_103',
      shopId: defaultShopId,
      name: 'Amitabh Verma',
      phone: '9823456789',
      whatsApp: '9823456789',
      email: 'amitabh.verma@example.com',
      address: 'B-12, Co-operative Colony',
      city: 'Bokaro',
      state: 'Jharkhand',
      pincode: '827001',
      gender: 'Male',
      dob: '1972-04-20',
      totalSpent: 0.0,
      totalOrdersCount: 0,
      prescription: PrescriptionModel(
        id: 'rx_103',
        customerId: 'cust_103',
        doctorName: 'Dr. Meena Gupta',
        rightEye: EyeMetrics(sph: '+1.50', cyl: '-0.50', axis: '45', add: '+2.00', pd: '32.0'),
        leftEye: EyeMetrics(sph: '+1.75', cyl: '-0.75', axis: '50', add: '+2.00', pd: '32.0'),
        notes: 'Presbyopia correction. Progressive hard coat advised.',
      ),
    ),
    CustomerModel(
      id: 'cust_104',
      shopId: defaultShopId,
      name: 'Sneha Patel',
      phone: '9834567890',
      whatsApp: '9834567890',
      email: 'sneha.patel@example.com',
      address: 'Sector 9, Quarter 2041',
      city: 'Bokaro',
      state: 'Jharkhand',
      pincode: '827009',
      gender: 'Female',
      dob: '2001-02-15',
      totalSpent: 3540.0,
      totalOrdersCount: 1,
      prescription: PrescriptionModel(
        id: 'rx_104',
        customerId: 'cust_104',
        doctorName: 'Dr. S. K. Mukherjee',
        rightEye: EyeMetrics(sph: '-0.75', cyl: '0.00', axis: '0', add: '0.00', pd: '29.5'),
        leftEye: EyeMetrics(sph: '-0.75', cyl: '-0.25', axis: '180', add: '0.00', pd: '29.5'),
        notes: 'Screen protection blue cut single vision.',
      ),
    ),
    CustomerModel(
      id: 'cust_105',
      shopId: defaultShopId,
      name: 'Vikramaditya Rao',
      phone: '9845678901',
      whatsApp: '9845678901',
      email: 'vikram.rao@example.com',
      address: '404 Cyber Heights, Phase 2',
      city: 'Dhanbad',
      state: 'Jharkhand',
      pincode: '826001',
      gender: 'Male',
      dob: '1988-06-30',
      totalSpent: 0.0,
      totalOrdersCount: 0,
      prescription: PrescriptionModel(
        id: 'rx_105',
        customerId: 'cust_105',
        doctorName: 'Dr. A. K. Sharma',
        rightEye: EyeMetrics(sph: '-3.00', cyl: '-1.25', axis: '75', add: '+1.75', pd: '31.0'),
        leftEye: EyeMetrics(sph: '-2.75', cyl: '-1.00', axis: '80', add: '+1.75', pd: '31.0'),
        notes: 'High astigmatism. Recommend thin index 1.67 lens.',
      ),
    ),
  ];

  /// Generates fresh, un-mutated seed frame catalog records.
  static List<FrameModel> getSeedFrames() => [
    FrameModel(
      id: 'frame_01',
      shopId: defaultShopId,
      name: 'Ray-Ban Classic Wayfarer',
      brand: 'Ray-Ban',
      seriesNumber: 'RB5228',
      sku: 'RB5228-BLK',
      color: 'Matte Black',
      type: 'Full Rim',
      size: '53-17-140',
      material: 'Acetate',
      purchasePrice: 3200.0,
      sellingPrice: 5500.0,
      stockQuantity: 14, // 15 opening - 1 sold in INV-1001
      minimumStock: 4,
    ),
    FrameModel(
      id: 'frame_02',
      shopId: defaultShopId,
      name: 'Oakley Pitchman R',
      brand: 'Oakley',
      seriesNumber: 'OX8105',
      sku: 'OX8105-SBN',
      color: 'Satin Brown',
      type: 'Full Rim',
      size: '50-19-140',
      material: 'O-Matter',
      purchasePrice: 4100.0,
      sellingPrice: 6800.0,
      stockQuantity: 13, // 3 opening + 10 restocked
      minimumStock: 5,
    ),
    FrameModel(
      id: 'frame_03',
      shopId: defaultShopId,
      name: 'Vogue Eyewear Butterfly',
      brand: 'Vogue',
      seriesNumber: 'VO5312',
      sku: 'VO5312-GLD',
      color: 'Rose Gold',
      type: 'Half Rim',
      size: '51-16-135',
      material: 'Titanium',
      purchasePrice: 2800.0,
      sellingPrice: 4200.0,
      stockQuantity: 8, // 9 opening - 1 sold in INV-1002
      minimumStock: 3,
    ),
    FrameModel(
      id: 'frame_04',
      shopId: defaultShopId,
      name: 'Fastrack Sporty Rectangular',
      brand: 'Fastrack',
      seriesNumber: 'FT-892',
      sku: 'FT892-BLU',
      color: 'Navy Blue',
      type: 'Full Rim',
      size: '54-18-142',
      material: 'TR90',
      purchasePrice: 1100.0,
      sellingPrice: 1950.0,
      stockQuantity: 21, // 22 opening - 1 sold in INV-1003
      minimumStock: 5,
    ),
    FrameModel(
      id: 'frame_05',
      shopId: defaultShopId,
      name: 'Titan Rimless Elegance',
      brand: 'Titan',
      seriesNumber: 'TT-401',
      sku: 'TT401-SLV',
      color: 'Silver Titanium',
      type: 'Rimless',
      size: '52-18-138',
      material: 'Titanium',
      purchasePrice: 3500.0,
      sellingPrice: 5800.0,
      stockQuantity: 2, // Low stock alert state!
      minimumStock: 4,
    ),
  ];

  /// Generates the five requested dynamic lens sections with varied custom column configurations.
  static List<LensSectionModel> getSeedLensSections() => [
    LensSectionModel(
      sectionId: 'sec_01',
      shopId: defaultShopId,
      name: 'Blue Block Blue',
      columns: [
        LensColumnModel(columnId: 'col_bb_idx', name: 'Index No.', type: LensColumnDataType.number),
        LensColumnModel(columnId: 'col_bb_name', name: 'Lens Name', type: LensColumnDataType.text, required: true),
        LensColumnModel(columnId: 'col_bb_sph', name: 'SPH', type: LensColumnDataType.text),
        LensColumnModel(columnId: 'col_bb_cyl', name: 'CYL', type: LensColumnDataType.text),
        LensColumnModel(columnId: 'col_bb_refractive', name: 'Index', type: LensColumnDataType.dropdown, dropdownOptions: ['1.56', '1.60', '1.67', '1.74']),
        LensColumnModel(columnId: 'col_bb_cost', name: 'Purchase Price (₹)', type: LensColumnDataType.currency),
        LensColumnModel(columnId: 'col_bb_price', name: 'Selling Price (₹)', type: LensColumnDataType.currency),
        LensColumnModel(columnId: 'col_bb_stock', name: 'Stock Quantity', type: LensColumnDataType.stock, isStockLinked: true),
      ],
      rows: [
        LensRowModel(
          rowId: 'row_bb_101',
          sectionId: 'sec_01',
          cells: {
            'col_bb_idx': '1',
            'col_bb_name': 'Blue Block Hydrophobic 1.56',
            'col_bb_sph': '-2.00',
            'col_bb_cyl': '-0.50',
            'col_bb_refractive': '1.56',
            'col_bb_cost': '1100',
            'col_bb_price': '2200',
            'col_bb_stock': '18',
          },
        ),
        LensRowModel(
          rowId: 'row_bb_102',
          sectionId: 'sec_01',
          cells: {
            'col_bb_idx': '2',
            'col_bb_name': 'Blue Block Ultra HD 1.60',
            'col_bb_sph': '-1.50',
            'col_bb_cyl': '-1.00',
            'col_bb_refractive': '1.60',
            'col_bb_cost': '1700',
            'col_bb_price': '3400',
            'col_bb_stock': '12',
          },
        ),
        LensRowModel(
          rowId: 'row_bb_103',
          sectionId: 'sec_01',
          cells: {
            'col_bb_idx': '3',
            'col_bb_name': 'Blue Block Slim 1.67 High Index',
            'col_bb_sph': '-4.50',
            'col_bb_cyl': '-1.50',
            'col_bb_refractive': '1.67',
            'col_bb_cost': '2400',
            'col_bb_price': '4800',
            'col_bb_stock': '3', // Low stock state
          },
        ),
        LensRowModel(
          rowId: 'row_bb_104',
          sectionId: 'sec_01',
          cells: {
            'col_bb_idx': '4',
            'col_bb_name': 'Blue Block Thin 1.74 Ultra Slim',
            'col_bb_sph': '-6.00',
            'col_bb_cyl': '-2.00',
            'col_bb_refractive': '1.74',
            'col_bb_cost': '3800',
            'col_bb_price': '7200',
            'col_bb_stock': '0', // Out of stock state
          },
        ),
      ],
    ),
    LensSectionModel(
      sectionId: 'sec_02',
      shopId: defaultShopId,
      name: 'Blue Block Green',
      columns: [
        LensColumnModel(columnId: 'col_bg_idx', name: 'Index No.', type: LensColumnDataType.number),
        LensColumnModel(columnId: 'col_bg_name', name: 'Lens Name', type: LensColumnDataType.text, required: true),
        LensColumnModel(columnId: 'col_bg_sph', name: 'SPH', type: LensColumnDataType.text),
        LensColumnModel(columnId: 'col_bg_cyl', name: 'CYL', type: LensColumnDataType.text),
        LensColumnModel(columnId: 'col_bg_refractive', name: 'Index', type: LensColumnDataType.dropdown, dropdownOptions: ['1.56', '1.60', '1.67']),
        LensColumnModel(columnId: 'col_bg_cost', name: 'Purchase Price (₹)', type: LensColumnDataType.currency),
        LensColumnModel(columnId: 'col_bg_price', name: 'Selling Price (₹)', type: LensColumnDataType.currency),
        LensColumnModel(columnId: 'col_bg_stock', name: 'Stock Quantity', type: LensColumnDataType.stock, isStockLinked: true),
      ],
      rows: [
        LensRowModel(
          rowId: 'row_bg_101',
          sectionId: 'sec_02',
          cells: {
            'col_bg_idx': '1',
            'col_bg_name': 'Green AR Coating 1.56 Anti-Fatigue',
            'col_bg_sph': '-1.75',
            'col_bg_cyl': '-0.75',
            'col_bg_refractive': '1.56',
            'col_bg_cost': '1200',
            'col_bg_price': '2400',
            'col_bg_stock': '14',
          },
        ),
        LensRowModel(
          rowId: 'row_bg_102',
          sectionId: 'sec_02',
          cells: {
            'col_bg_idx': '2',
            'col_bg_name': 'Green EMI Diamond Hard 1.60',
            'col_bg_sph': '-3.00',
            'col_bg_cyl': '-1.00',
            'col_bg_refractive': '1.60',
            'col_bg_cost': '1800',
            'col_bg_price': '3600',
            'col_bg_stock': '2', // Low stock
          },
        ),
      ],
    ),
    LensSectionModel(
      sectionId: 'sec_03',
      shopId: defaultShopId,
      name: 'Progressive Hard Coat',
      columns: [
        LensColumnModel(columnId: 'col_pr_idx', name: 'Index No.', type: LensColumnDataType.number),
        LensColumnModel(columnId: 'col_pr_name', name: 'Lens Name', type: LensColumnDataType.text, required: true),
        LensColumnModel(columnId: 'col_pr_add', name: 'ADD', type: LensColumnDataType.text),
        LensColumnModel(columnId: 'col_pr_corridor', name: 'Corridor (mm)', type: LensColumnDataType.dropdown, dropdownOptions: ['11mm', '13mm', '15mm', '17mm']),
        LensColumnModel(columnId: 'col_pr_cost', name: 'Purchase Price (₹)', type: LensColumnDataType.currency),
        LensColumnModel(columnId: 'col_pr_price', name: 'Selling Price (₹)', type: LensColumnDataType.currency),
        LensColumnModel(columnId: 'col_pr_stock', name: 'Stock Quantity', type: LensColumnDataType.stock, isStockLinked: true),
      ],
      rows: [
        LensRowModel(
          rowId: 'row_pr_101',
          sectionId: 'sec_03',
          cells: {
            'col_pr_idx': '1',
            'col_pr_name': 'Digital FreeForm Progressive HC 1.56',
            'col_pr_add': '+1.00 to +3.00',
            'col_pr_corridor': '13mm',
            'col_pr_cost': '2200',
            'col_pr_price': '4500',
            'col_pr_stock': '8',
          },
        ),
        LensRowModel(
          rowId: 'row_pr_102',
          sectionId: 'sec_03',
          cells: {
            'col_pr_idx': '2',
            'col_pr_name': 'Varilux Comfort Max Hard Coat 1.60',
            'col_pr_add': '+1.25 to +2.50',
            'col_pr_corridor': '15mm',
            'col_pr_cost': '3900',
            'col_pr_price': '7800',
            'col_pr_stock': '5',
          },
        ),
        LensRowModel(
          rowId: 'row_pr_103',
          sectionId: 'sec_03',
          cells: {
            'col_pr_idx': '3',
            'col_pr_name': 'Short Corridor Progressive HC 1.67',
            'col_pr_add': '+1.50 to +3.00',
            'col_pr_corridor': '11mm',
            'col_pr_cost': '4200',
            'col_pr_price': '8500',
            'col_pr_stock': '0', // Out of stock
          },
        ),
      ],
    ),
    LensSectionModel(
      sectionId: 'sec_04',
      shopId: defaultShopId,
      name: 'Bifocal',
      columns: [
        LensColumnModel(columnId: 'col_bf_idx', name: 'Index No.', type: LensColumnDataType.number),
        LensColumnModel(columnId: 'col_bf_name', name: 'Lens Name', type: LensColumnDataType.text, required: true),
        LensColumnModel(columnId: 'col_bf_type', name: 'Segment Type', type: LensColumnDataType.dropdown, dropdownOptions: ['Kryptok Round', 'D-Segment 28', 'Executive']),
        LensColumnModel(columnId: 'col_bf_sph', name: 'SPH', type: LensColumnDataType.text),
        LensColumnModel(columnId: 'col_bf_add', name: 'ADD', type: LensColumnDataType.text),
        LensColumnModel(columnId: 'col_bf_cost', name: 'Purchase Price (₹)', type: LensColumnDataType.currency),
        LensColumnModel(columnId: 'col_bf_price', name: 'Selling Price (₹)', type: LensColumnDataType.currency),
        LensColumnModel(columnId: 'col_bf_stock', name: 'Stock Quantity', type: LensColumnDataType.stock, isStockLinked: true),
      ],
      rows: [
        LensRowModel(
          rowId: 'row_bf_101',
          sectionId: 'sec_04',
          cells: {
            'col_bf_idx': '1',
            'col_bf_name': 'D-Segment 28 Bifocal CR-39',
            'col_bf_type': 'D-Segment 28',
            'col_bf_sph': '+1.00',
            'col_bf_add': '+2.00',
            'col_bf_cost': '600',
            'col_bf_price': '1400',
            'col_bf_stock': '16',
          },
        ),
        LensRowModel(
          rowId: 'row_bf_102',
          sectionId: 'sec_04',
          cells: {
            'col_bf_idx': '2',
            'col_bf_name': 'Kryptok Round 24 Bifocal HC',
            'col_bf_type': 'Kryptok Round',
            'col_bf_sph': '+1.50',
            'col_bf_add': '+2.25',
            'col_bf_cost': '550',
            'col_bf_price': '1250',
            'col_bf_stock': '4', // Low stock
          },
        ),
      ],
    ),
    LensSectionModel(
      sectionId: 'sec_05',
      shopId: defaultShopId,
      name: 'Single Vision',
      columns: [
        LensColumnModel(columnId: 'col_sv_idx', name: 'Index No.', type: LensColumnDataType.number),
        LensColumnModel(columnId: 'col_sv_name', name: 'Lens Name', type: LensColumnDataType.text, required: true),
        LensColumnModel(columnId: 'col_sv_sph', name: 'SPH', type: LensColumnDataType.text),
        LensColumnModel(columnId: 'col_sv_cyl', name: 'CYL', type: LensColumnDataType.text),
        LensColumnModel(columnId: 'col_sv_material', name: 'Material', type: LensColumnDataType.dropdown, dropdownOptions: ['CR-39 Resin', 'Polycarbonate', 'Trivex', 'High Index 1.67']),
        LensColumnModel(columnId: 'col_sv_cost', name: 'Purchase Price (₹)', type: LensColumnDataType.currency),
        LensColumnModel(columnId: 'col_sv_price', name: 'Selling Price (₹)', type: LensColumnDataType.currency),
        LensColumnModel(columnId: 'col_sv_stock', name: 'Stock Quantity', type: LensColumnDataType.stock, isStockLinked: true),
      ],
      rows: [
        LensRowModel(
          rowId: 'row_sv_101',
          sectionId: 'sec_05',
          cells: {
            'col_sv_idx': '1',
            'col_sv_name': 'Single Vision Standard CR-39 Anti-Glare',
            'col_sv_sph': '-1.00',
            'col_sv_cyl': '-0.50',
            'col_sv_material': 'CR-39 Resin',
            'col_sv_cost': '500',
            'col_sv_price': '1200',
            'col_sv_stock': '25',
          },
        ),
        LensRowModel(
          rowId: 'row_sv_102',
          sectionId: 'sec_05',
          cells: {
            'col_sv_idx': '2',
            'col_sv_name': 'Single Vision Polycarbonate Impact Resistant',
            'col_sv_sph': '-2.25',
            'col_sv_cyl': '-0.75',
            'col_sv_material': 'Polycarbonate',
            'col_sv_cost': '950',
            'col_sv_price': '2100',
            'col_sv_stock': '10',
          },
        ),
        LensRowModel(
          rowId: 'row_sv_103',
          sectionId: 'sec_05',
          cells: {
            'col_sv_idx': '3',
            'col_sv_name': 'Single Vision Trivex Ultra Durable',
            'col_sv_sph': '-3.00',
            'col_sv_cyl': '-1.00',
            'col_sv_material': 'Trivex',
            'col_sv_cost': '1400',
            'col_sv_price': '3000',
            'col_sv_stock': '1', // Low stock
          },
        ),
      ],
    ),
  ];

  /// Generates fresh seed orders strictly referencing valid customers, frames, and prices.
  static List<OrderModel> getSeedOrders() => [
    OrderModel(
      id: 'ord_1001',
      shopId: defaultShopId,
      invoiceNumber: 'INV-1001',
      customerId: 'cust_101',
      customerName: 'Rahul Kumar',
      customerPhone: '9876543210',
      customerEmail: 'rahul.kumar@example.com',
      grossSubtotal: 7700.0,
      discount: 500.0,
      taxAmount: 1296.0,
      netTotal: 8496.0,
      paidAmount: 8496.0,
      remainingAmount: 0.0,
      paymentStatus: PaymentStatus.paid,
      paymentMethod: PaymentMethod.upi,
      orderDate: DateTime.now().subtract(const Duration(days: 2)),
      items: [
        OrderItemModel(id: 'i1', title: 'Ray-Ban Classic Wayfarer (RB5228-BLK)', category: 'Frame', price: 5500.0),
        OrderItemModel(id: 'i2', title: 'Blue Block Hydrophobic 1.56 Lens', category: 'Lens', price: 2200.0),
      ],
    ),
    OrderModel(
      id: 'ord_1002',
      shopId: defaultShopId,
      invoiceNumber: 'INV-1002',
      customerId: 'cust_102',
      customerName: 'Priya Sharma',
      customerPhone: '9812345678',
      customerEmail: 'priya.sharma@example.com',
      grossSubtotal: 6600.0,
      discount: 400.0,
      taxAmount: 1116.0,
      netTotal: 7316.0,
      paidAmount: 3500.0,
      remainingAmount: 3816.0,
      paymentStatus: PaymentStatus.partiallyPaid,
      paymentMethod: PaymentMethod.cash,
      orderDate: DateTime.now().subtract(const Duration(days: 1)),
      items: [
        OrderItemModel(id: 'i3', title: 'Vogue Eyewear Butterfly (VO5312-GLD)', category: 'Frame', price: 4200.0),
        OrderItemModel(id: 'i4', title: 'Green AR Coating 1.56 Anti-Fatigue', category: 'Lens', price: 2400.0),
      ],
    ),
    OrderModel(
      id: 'ord_1003',
      shopId: defaultShopId,
      invoiceNumber: 'INV-1003',
      customerId: 'cust_104',
      customerName: 'Sneha Patel',
      customerPhone: '9834567890',
      customerEmail: 'sneha.patel@example.com',
      grossSubtotal: 3150.0,
      discount: 150.0,
      taxAmount: 540.0,
      netTotal: 3540.0,
      paidAmount: 3540.0,
      remainingAmount: 0.0,
      paymentStatus: PaymentStatus.paid,
      paymentMethod: PaymentMethod.card,
      orderDate: DateTime.now(),
      items: [
        OrderItemModel(id: 'i5', title: 'Fastrack Sporty Rectangular (FT892-BLU)', category: 'Frame', price: 1950.0),
        OrderItemModel(id: 'i6', title: 'Single Vision Standard CR-39 Anti-Glare', category: 'Lens', price: 1200.0),
      ],
    ),
  ];

  static List<MarketingTemplate> getSeedMarketingTemplates() => [
    MarketingTemplate(
      id: 'tpl_01',
      title: 'Diwali Special Eyewear Offer',
      category: 'Festival',
      messageBody: '👓 FESTIVAL CELEBRATION SALE!\n\nHello {{customer_name}},\n\nGet up to {{discount}}% OFF on premium Ray-Ban & Vogue eyewear at {{shop_name}}.\n\nVisit us today or call us at {{shop_phone}}.\n📍 {{shop_address}}',
    ),
    MarketingTemplate(
      id: 'tpl_02',
      title: 'Free Eye Checkup Camp',
      category: 'Eye Checkup',
      messageBody: '👁️ FREE EYE CHECKUP CAMP\n\nDear {{customer_name}},\n\n{{shop_name}} is organizing a complimentary computerized eye checkup camp this weekend.\n\nProtect your vision! Reserve your slot now at {{shop_phone}}.',
    ),
    MarketingTemplate(
      id: 'tpl_03',
      title: 'New Collection Arrival',
      category: 'New Collection',
      messageBody: '✨ NEW EYEWEAR COLLECTION ARRIVED!\n\nHi {{customer_name}},\n\nOur latest 2026 Titanium & Blue Block collection has just landed at {{shop_name}}.\n\nDrop by to try out the newest trends!',
    ),
  ];

  static List<CampaignModel> getSeedCampaigns() => [
    CampaignModel(
      id: 'cmp_01',
      shopId: defaultShopId,
      title: 'Diwali Special Blast',
      targetSegment: 'All Customers',
      messageContent: 'FESTIVAL CELEBRATION SALE...',
      totalRecipients: 240,
      sentCount: 232,
      failedCount: 8,
      createdAt: DateTime.now().subtract(const Duration(days: 5)),
    ),
  ];

  /// Generates stock movement logs strictly agreeing with inventory opening and sales.
  static List<StockMovementModel> getSeedStockLogs() => [
    StockMovementModel(
      id: 'sm_01',
      shopId: defaultShopId,
      productName: 'Ray-Ban Classic Wayfarer',
      productType: 'Frame',
      action: 'SALE',
      quantityChange: -1,
      previousStock: 15,
      newStock: 14,
      createdBy: 'Sohail Ahmad (Owner)',
      reason: 'Order #INV-1001',
      timestamp: DateTime.now().subtract(const Duration(days: 2)),
    ),
    StockMovementModel(
      id: 'sm_02',
      shopId: defaultShopId,
      productName: 'Oakley Pitchman R',
      productType: 'Frame',
      action: 'STOCK ADD',
      quantityChange: 10,
      previousStock: 3,
      newStock: 13,
      createdBy: 'Sohail Ahmad (Owner)',
      reason: 'Supplier Shipment Luxottica #LUX-4409',
      timestamp: DateTime.now().subtract(const Duration(days: 4)),
    ),
    StockMovementModel(
      id: 'sm_03',
      shopId: defaultShopId,
      productName: 'Vogue Eyewear Butterfly',
      productType: 'Frame',
      action: 'SALE',
      quantityChange: -1,
      previousStock: 9,
      newStock: 8,
      createdBy: 'Sohail Ahmad (Owner)',
      reason: 'Order #INV-1002',
      timestamp: DateTime.now().subtract(const Duration(days: 1)),
    ),
    StockMovementModel(
      id: 'sm_04',
      shopId: defaultShopId,
      productName: 'Fastrack Sporty Rectangular',
      productType: 'Frame',
      action: 'SALE',
      quantityChange: -1,
      previousStock: 22,
      newStock: 21,
      createdBy: 'Sohail Ahmad (Owner)',
      reason: 'Order #INV-1003',
      timestamp: DateTime.now(),
    ),
  ];

  // Static getters providing fresh instances so callers do not share mutable references.
  static List<CustomerModel> get customers => getSeedCustomers();
  static List<FrameModel> get frames => getSeedFrames();
  static List<LensSectionModel> get lensSections => getSeedLensSections();
  static List<OrderModel> get orders => getSeedOrders();
  static List<MarketingTemplate> get marketingTemplates => getSeedMarketingTemplates();
  static List<CampaignModel> get campaigns => getSeedCampaigns();
  static List<StockMovementModel> get stockLogs => getSeedStockLogs();
}


class TestSeedAppStateNotifier extends AppStateNotifier {
  @override
  AppState build() {
    return AppState(
      shopProfile: MockDatabase.shopProfile,
      currentUser: MockDatabase.currentUser,
      customers: MockDatabase.getSeedCustomers(),
      frames: MockDatabase.getSeedFrames(),
      lensSections: MockDatabase.getSeedLensSections(),
      orders: MockDatabase.getSeedOrders(),
      templates: MockDatabase.getSeedMarketingTemplates(),
      campaigns: MockDatabase.getSeedCampaigns(),
      stockLogs: MockDatabase.getSeedStockLogs(),
    );
  }
}
