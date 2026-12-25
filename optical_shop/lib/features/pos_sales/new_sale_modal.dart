import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../providers/app_state_provider.dart';
import '../../data/models/customer_model.dart';
import '../../data/models/frame_model.dart';
import '../../data/models/order_model.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/regional_formatter.dart';
import '../../core/network/api_exceptions.dart';
import '../../widgets/app_card.dart';
import '../auth/presentation/auth_controller.dart';
import '../../core/widgets/shop_logo_view.dart';
import 'post_sale_success_dialog.dart';

const _uuid = Uuid();

class LensProductOption {
  final String id;
  final String name;
  final double price;

  const LensProductOption({
    required this.id,
    required this.name,
    required this.price,
  });

  String get displayName => '$name (${RegionalFormatter.formatCurrency(price)})';

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is LensProductOption && other.id == id);

  @override
  int get hashCode => id.hashCode;
}

class NewSaleModal extends ConsumerStatefulWidget {
  final VoidCallback onOrderCreated;
  final CustomerModel? initialCustomer;

  const NewSaleModal({
    super.key,
    required this.onOrderCreated,
    this.initialCustomer,
  });

  @override
  ConsumerState<NewSaleModal> createState() => _NewSaleModalState();
}

class _NewSaleModalState extends ConsumerState<NewSaleModal> {
  OrderModel? _createdOrder;

  // Live bill creation timestamp initialized from current system time (Asia/Kolkata)
  late final DateTime _billCreationTime;

  // 1. Customer Name — REQUIRED
  final _customerNameCtrl = TextEditingController();
  // 2. Phone Number — OPTIONAL
  final _phoneCtrl = TextEditingController();
  // Address — OPTIONAL
  final _addressCtrl = TextEditingController();
  // 3. Frame Name — OPTIONAL
  final _frameNameCtrl = TextEditingController();
  // 4. Lens Name — OPTIONAL
  final _lensNameCtrl = TextEditingController();
  // 5. Total Cost — REQUIRED
  final _totalCostCtrl = TextEditingController();
  // 6. Advance Paid — OPTIONAL, default ₹0
  final _advancePaidCtrl = TextEditingController(text: '0');
  // 7. Balance Due — automatically calculated as Total Cost - Advance Paid
  double _balanceDue = 0.0;

  // Eye Prescription fields
  final _rxRightSph = TextEditingController();
  final _rxRightCyl = TextEditingController();
  final _rxRightAxis = TextEditingController();
  final _rxRightVision = TextEditingController();
  final _rxRightAdd = TextEditingController();
  final _rxLeftSph = TextEditingController();
  final _rxLeftCyl = TextEditingController();
  final _rxLeftAxis = TextEditingController();
  final _rxLeftVision = TextEditingController();
  final _rxLeftAdd = TextEditingController();

  // Sign dropdown states for SPH, CYL, ADD
  String _rxRightSphSign = '+';
  String _rxRightCylSign = '−';
  String _rxRightAddSign = '+';
  String _rxLeftSphSign = '+';
  String _rxLeftCylSign = '−';
  String _rxLeftAddSign = '+';

  // Optional selection models
  CustomerModel? _selectedCustomer;
  FrameModel? _selectedFrame;

  // Discount defaults to ₹0
  final double _discount = 0.0;

  PaymentMethod _paymentMethod = PaymentMethod.cash;
  bool _isSubmitting = false;

  (String, String) _splitSignAndMagnitude(String raw, {String defaultSign = '+'}) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return (defaultSign, '');
    }
    if (trimmed.startsWith('-') || trimmed.startsWith('−') || trimmed.startsWith('–')) {
      return ('−', trimmed.substring(1).trim());
    }
    if (trimmed.startsWith('+')) {
      return ('+', trimmed.substring(1).trim());
    }
    return (defaultSign, trimmed);
  }

  String _combineSignAndMagnitude(String sign, String magnitude) {
    final cleanMag = magnitude.trim().replaceAll(RegExp(r'^[+\-−–]'), '').trim();
    if (cleanMag.isEmpty) return '';
    final asciiSign = (sign == '−' || sign == '-') ? '-' : '+';
    return '$asciiSign$cleanMag';
  }

  void _clearPrescriptionFields() {
    _rxRightSph.clear();
    _rxRightCyl.clear();
    _rxRightAxis.clear();
    _rxRightVision.clear();
    _rxRightAdd.clear();
    _rxLeftSph.clear();
    _rxLeftCyl.clear();
    _rxLeftAxis.clear();
    _rxLeftVision.clear();
    _rxLeftAdd.clear();
    _rxRightSphSign = '+';
    _rxRightCylSign = '−';
    _rxRightAddSign = '+';
    _rxLeftSphSign = '+';
    _rxLeftCylSign = '−';
    _rxLeftAddSign = '+';
  }

  void _applyCustomerPrescription(CustomerModel c) {
    if (c.prescription != null) {
      final r = c.prescription!.rightEye;
      final l = c.prescription!.leftEye;

      final (rSphSign, rSphMag) = _splitSignAndMagnitude(r.sph, defaultSign: '+');
      final (rCylSign, rCylMag) = _splitSignAndMagnitude(r.cyl, defaultSign: '−');
      final (rAddSign, rAddMag) = _splitSignAndMagnitude(r.add, defaultSign: '+');

      final (lSphSign, lSphMag) = _splitSignAndMagnitude(l.sph, defaultSign: '+');
      final (lCylSign, lCylMag) = _splitSignAndMagnitude(l.cyl, defaultSign: '−');
      final (lAddSign, lAddMag) = _splitSignAndMagnitude(l.add, defaultSign: '+');

      setState(() {
        _rxRightSphSign = rSphSign;
        _rxRightSph.text = rSphMag;

        _rxRightCylSign = rCylSign;
        _rxRightCyl.text = rCylMag;

        _rxRightAxis.text = r.axis.replaceAll('°', '');

        _rxRightVision.text = r.vision;

        _rxRightAddSign = rAddSign;
        _rxRightAdd.text = rAddMag;

        _rxLeftSphSign = lSphSign;
        _rxLeftSph.text = lSphMag;

        _rxLeftCylSign = lCylSign;
        _rxLeftCyl.text = lCylMag;

        _rxLeftAxis.text = l.axis.replaceAll('°', '');

        _rxLeftVision.text = l.vision;

        _rxLeftAddSign = lAddSign;
        _rxLeftAdd.text = lAddMag;
      });
    } else {
      setState(() {
        _clearPrescriptionFields();
      });
    }
  }

  late final String _activeIdempotencyKey;
  CustomerModel? _matchingPhoneCustomer;

  void _onCustomerNameChanged() {
    if (_selectedCustomer != null && _customerNameCtrl.text.trim() != _selectedCustomer!.name.trim()) {
      setState(() {
        _selectedCustomer = null;
      });
    }
  }

  void _onPhoneChanged() {
    if (_selectedCustomer != null) {
      if (_matchingPhoneCustomer != null) setState(() => _matchingPhoneCustomer = null);
      return;
    }
    final raw = _phoneCtrl.text.trim().replaceAll(RegExp(r'\s+'), '');
    if (raw.length >= 7) {
      final customers = ref.read(appStateProvider).customers;
      final match = customers.cast<CustomerModel?>().firstWhere(
        (c) => c != null && c.phone.replaceAll(RegExp(r'\s+'), '') == raw,
        orElse: () => null,
      );
      if (match != _matchingPhoneCustomer) {
        setState(() => _matchingPhoneCustomer = match);
      }
    } else if (_matchingPhoneCustomer != null) {
      setState(() => _matchingPhoneCustomer = null);
    }
  }

  @override
  void initState() {
    super.initState();
    _billCreationTime = DateTime.now();
    _activeIdempotencyKey = 'pos_${DateTime.now().millisecondsSinceEpoch}_${_uuid.v4().substring(0, 8)}';

    final frames = ref.read(appStateProvider).frames;

    if (widget.initialCustomer != null) {
      _selectedCustomer = widget.initialCustomer;
      _customerNameCtrl.text = _selectedCustomer!.name;
      _phoneCtrl.text = _selectedCustomer!.phone;
      _addressCtrl.text = _selectedCustomer!.address;
      _applyCustomerPrescription(_selectedCustomer!);
    } else {
      _selectedCustomer = null;
      _customerNameCtrl.text = '';
      _phoneCtrl.text = '';
      _addressCtrl.text = '';
      _clearPrescriptionFields();
    }

    if (frames.isNotEmpty) {
      _selectedFrame = frames.first;
      _frameNameCtrl.text = '${_selectedFrame!.brand} ${_selectedFrame!.name}'.trim();
      _totalCostCtrl.text = _selectedFrame!.sellingPrice.toStringAsFixed(0);
    } else {
      _totalCostCtrl.text = '';
    }

    _recalculateBalance();

    _totalCostCtrl.addListener(_recalculateBalance);
    _advancePaidCtrl.addListener(_recalculateBalance);
    _customerNameCtrl.addListener(_onCustomerNameChanged);
    _phoneCtrl.addListener(_onPhoneChanged);
  }

  void _recalculateBalance() {
    final total = double.tryParse(_totalCostCtrl.text) ?? 0.0;
    final advance = double.tryParse(_advancePaidCtrl.text) ?? 0.0;
    setState(() {
      _balanceDue = (total - advance).clamp(0.0, double.infinity);
    });
  }

  @override
  void dispose() {
    _totalCostCtrl.removeListener(_recalculateBalance);
    _advancePaidCtrl.removeListener(_recalculateBalance);
    _customerNameCtrl.removeListener(_onCustomerNameChanged);
    _phoneCtrl.removeListener(_onPhoneChanged);
    _customerNameCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    _frameNameCtrl.dispose();
    _lensNameCtrl.dispose();
    _totalCostCtrl.dispose();
    _advancePaidCtrl.dispose();
    _rxRightSph.dispose();
    _rxRightCyl.dispose();
    _rxRightAxis.dispose();
    _rxRightVision.dispose();
    _rxRightAdd.dispose();
    _rxLeftSph.dispose();
    _rxLeftCyl.dispose();
    _rxLeftAxis.dispose();
    _rxLeftVision.dispose();
    _rxLeftAdd.dispose();
    super.dispose();
  }


  Future<void> _completeSale() async {
    if (_isSubmitting) return;

    final customerName = _customerNameCtrl.text.trim();
    if (customerName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Customer Name is required.')),
      );
      return;
    }

    final totalCost = double.tryParse(_totalCostCtrl.text.trim());
    if (totalCost == null || totalCost <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Total Cost must be a valid positive monetary amount.')),
      );
      return;
    }

    final advancePaid = double.tryParse(_advancePaidCtrl.text.trim()) ?? 0.0;
    if (advancePaid < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Advance Paid cannot be negative.')),
      );
      return;
    }

    if (advancePaid > totalCost) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Advance Paid cannot exceed Total Cost.')),
      );
      return;
    }

    final rightSph = _combineSignAndMagnitude(_rxRightSphSign, _rxRightSph.text);
    final rightCyl = _combineSignAndMagnitude(_rxRightCylSign, _rxRightCyl.text);
    final rightAxis = _rxRightAxis.text.trim();
    final rightVision = _rxRightVision.text.trim();
    final rightAdd = _combineSignAndMagnitude(_rxRightAddSign, _rxRightAdd.text);

    final leftSph = _combineSignAndMagnitude(_rxLeftSphSign, _rxLeftSph.text);
    final leftCyl = _combineSignAndMagnitude(_rxLeftCylSign, _rxLeftCyl.text);
    final leftAxis = _rxLeftAxis.text.trim();
    final leftVision = _rxLeftVision.text.trim();
    final leftAdd = _combineSignAndMagnitude(_rxLeftAddSign, _rxLeftAdd.text);

    if (rightAxis.isNotEmpty) {
      final val = int.tryParse(rightAxis);
      if (val == null || val < 0 || val > 180) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Right Eye Axis must be a numeric value between 0 and 180.')),
        );
        return;
      }
    }

    if (leftAxis.isNotEmpty) {
      final val = int.tryParse(leftAxis);
      if (val == null || val < 0 || val > 180) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Left Eye Axis must be a numeric value between 0 and 180.')),
        );
        return;
      }
    }

    setState(() => _isSubmitting = true);

    final balanceDue = (totalCost - advancePaid).clamp(0.0, double.infinity);
    final phone = _phoneCtrl.text.trim();
    final address = _addressCtrl.text.trim();
    final frame = _frameNameCtrl.text.trim();
    final lens = _lensNameCtrl.text.trim();

    Map<String, dynamic>? prescriptionPayload;
    final hasRxInput = rightSph.isNotEmpty ||
        rightCyl.isNotEmpty ||
        rightAxis.isNotEmpty ||
        rightVision.isNotEmpty ||
        rightAdd.isNotEmpty ||
        leftSph.isNotEmpty ||
        leftCyl.isNotEmpty ||
        leftAxis.isNotEmpty ||
        leftVision.isNotEmpty ||
        leftAdd.isNotEmpty;

    if (hasRxInput) {
      prescriptionPayload = {
        'sphRight': rightSph,
        'cylRight': rightCyl,
        'axisRight': rightAxis,
        'visionRight': rightVision,
        'addRight': rightAdd,
        'sphLeft': leftSph,
        'cylLeft': leftCyl,
        'axisLeft': leftAxis,
        'visionLeft': leftVision,
        'addLeft': leftAdd,
        'pd': _selectedCustomer?.prescription?.rightEye.pd ?? '',
        'doctorName': _selectedCustomer?.prescription?.doctorName ?? '',
        'rightEye': {
          'sph': rightSph,
          'cyl': rightCyl,
          'axis': rightAxis,
          'vision': rightVision,
          'add': rightAdd,
          'pd': _selectedCustomer?.prescription?.rightEye.pd ?? '',
        },
        'leftEye': {
          'sph': leftSph,
          'cyl': leftCyl,
          'axis': leftAxis,
          'vision': leftVision,
          'add': leftAdd,
          'pd': _selectedCustomer?.prescription?.leftEye.pd ?? '',
        },
      };
    } else if (_selectedCustomer?.prescription != null) {
      prescriptionPayload = _selectedCustomer!.prescription!.toJson();
    }

    try {
      final client = ref.read(apiClientProvider);
      final salePayload = {
        if (_selectedCustomer != null && _selectedCustomer!.id.isNotEmpty)
          'customerId': _selectedCustomer!.id,
        'customerName': customerName,
        'customerPhone': phone,
        'customerAddress': address,
        'address': address,
        if (prescriptionPayload != null && prescriptionPayload.isNotEmpty)
          'prescription': prescriptionPayload,
        'frameName': frame,
        'lensName': lens,
        'totalCost': totalCost,
        'advancePaid': advancePaid,
        'balanceDue': balanceDue,
        'discount': _discount,
        'paidAmount': advancePaid,
        'paymentMethod': _paymentMethod.name.toLowerCase(),
        'idempotencyKey': _activeIdempotencyKey,
      };

      final response = await client.post('/sales', body: salePayload);
      Map<String, dynamic>? orderData;
      if (response is Map<String, dynamic>) {
        if (response['order'] is Map<String, dynamic>) {
          orderData = response['order'] as Map<String, dynamic>;
        } else if (response['data'] is Map<String, dynamic> && response['data']['order'] is Map<String, dynamic>) {
          orderData = response['data']['order'] as Map<String, dynamic>;
        }
      }

      if (orderData != null) {
        final serverSavedOrder = OrderModel.fromJson(orderData);
        ref.read(appStateProvider.notifier).createOrder(serverSavedOrder, customerAddress: address);
        // Refresh live shop data to guarantee instant customer & inventory synchronization
        await ref.read(appStateProvider.notifier).loadShopDataFromBackend(client);
        if (mounted) {
          setState(() {
            _isSubmitting = false;
            _createdOrder = serverSavedOrder;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Bill ${serverSavedOrder.invoiceNumber} created successfully!'),
              backgroundColor: AppColors.success,
            ),
          );
        }
        return;
      }

      throw const ApiException(
        statusCode: 500,
        code: 'INVALID_SERVER_RESPONSE',
        message: 'Backend did not return verified sale document',
      );
    } catch (e) {
      setState(() => _isSubmitting = false);
      final errorMsg = e is ApiException ? e.message : e.toString();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Billing error: $errorMsg'),
            backgroundColor: AppColors.error,
          ),
        );
      }
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_createdOrder != null) {
      return PostSaleSuccessDialog(
        order: _createdOrder!,
        onDone: () {
          Navigator.pop(context);
          widget.onOrderCreated();
        },
      );
    }

    final appState = ref.watch(appStateProvider);
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;
    final isMobile = screenWidth < 768;

    final availableCustomers = appState.customers;
    final availableFrames = appState.frames;

    final parsedTotal = double.tryParse(_totalCostCtrl.text) ?? 0.0;
    final parsedAdvance = double.tryParse(_advancePaidCtrl.text) ?? 0.0;

    Widget leftForm = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 8. Bill Date & Time — Live with Asia/Kolkata display formatting
        Container(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppSpacing.borderRadiusSm,
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              const Icon(Icons.access_time_rounded, size: 16, color: AppColors.accent),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Bill Date & Time: ${RegionalFormatter.formatDateTime(_billCreationTime)} (Asia/Kolkata)',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.primaryText),
                  maxLines: 2,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // 1 & 2. Customer Information (Customer Name REQUIRED, Phone OPTIONAL)
        const Text(
          '1. CUSTOMER INFORMATION',
          style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.accent, fontSize: 11),
        ),
        const SizedBox(height: AppSpacing.xs),
        if (isMobile) ...[
          TextFormField(
            controller: _customerNameCtrl,
            decoration: const InputDecoration(
              labelText: 'Customer Name *',
              hintText: 'Enter customer name',
              prefixIcon: Icon(Icons.person_outline_rounded, size: 18),
              contentPadding: EdgeInsets.all(AppSpacing.md),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          TextFormField(
            controller: _phoneCtrl,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Phone Number (Optional)',
              hintText: 'Enter mobile number',
              prefixIcon: Icon(Icons.phone_outlined, size: 18),
              contentPadding: EdgeInsets.all(AppSpacing.md),
            ),
          ),
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: TextFormField(
                  controller: _customerNameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Customer Name *',
                    hintText: 'Enter customer name',
                    prefixIcon: Icon(Icons.person_outline_rounded, size: 18),
                    contentPadding: EdgeInsets.all(AppSpacing.md),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                flex: 2,
                child: TextFormField(
                  controller: _phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Phone Number (Optional)',
                    hintText: 'Optional',
                    prefixIcon: Icon(Icons.phone_outlined, size: 18),
                    contentPadding: EdgeInsets.all(AppSpacing.md),
                  ),
                ),
              ),
            ],
          ),
        if (_matchingPhoneCustomer != null && _selectedCustomer == null) ...[
          const SizedBox(height: AppSpacing.xs),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.12),
              borderRadius: AppSpacing.borderRadiusSm,
              border: Border.all(color: AppColors.accent.withValues(alpha: 0.4)),
            ),
            child: Row(
              children: [
                const Icon(Icons.person_search_rounded, size: 16, color: AppColors.accent),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    'Customer "${_matchingPhoneCustomer!.name}" already has mobile "${_phoneCtrl.text.trim()}".',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.primaryText),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    setState(() {
                      _selectedCustomer = _matchingPhoneCustomer;
                      _customerNameCtrl.text = _matchingPhoneCustomer!.name;
                      _phoneCtrl.text = _matchingPhoneCustomer!.phone;
                      _addressCtrl.text = _matchingPhoneCustomer!.address;
                      _applyCustomerPrescription(_matchingPhoneCustomer!);
                      _matchingPhoneCustomer = null;
                    });
                  },
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                  ),
                  child: const Text('Select Customer', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.accent)),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.xs),
        TextFormField(
          controller: _addressCtrl,
          decoration: const InputDecoration(
            labelText: 'Address (Optional)',
            hintText: 'Enter customer address',
            prefixIcon: Icon(Icons.location_on_outlined, size: 18),
            contentPadding: EdgeInsets.all(AppSpacing.md),
          ),
        ),
        if (availableCustomers.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              const Text('Or select existing: ', style: TextStyle(fontSize: 11, color: AppColors.secondaryText)),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: DropdownButton<CustomerModel?>(
                  isDense: true,
                  isExpanded: true,
                  hint: const Text('Choose customer...', style: TextStyle(fontSize: 11, color: AppColors.accent)),
                  value: availableCustomers.contains(_selectedCustomer) ? _selectedCustomer : null,
                  dropdownColor: AppColors.surfaceElevated,
                  underline: const SizedBox(),
                  items: [
                    const DropdownMenuItem<CustomerModel?>(
                      value: null,
                      child: Text(
                        '＋ New Customer / Walk-in',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.accent),
                      ),
                    ),
                    ...availableCustomers.map((c) {
                      return DropdownMenuItem<CustomerModel?>(
                        value: c,
                        child: Text(
                          '${c.name} (${c.phone.isEmpty ? "No phone" : c.phone})',
                          style: const TextStyle(fontSize: 11, color: AppColors.primaryText),
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }),
                  ],
                  onChanged: (c) {
                    setState(() {
                      if (c == null) {
                        _selectedCustomer = null;
                        _customerNameCtrl.clear();
                        _phoneCtrl.clear();
                        _addressCtrl.clear();
                        _clearPrescriptionFields();
                      } else {
                        _selectedCustomer = c;
                        _customerNameCtrl.text = c.name;
                        _phoneCtrl.text = c.phone;
                        _addressCtrl.text = c.address;
                        _applyCustomerPrescription(c);
                      }
                    });
                  },
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.md),

        // 3. Frame Name — OPTIONAL
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Flexible(
              child: Text(
                '2. FRAME PRODUCT (OPTIONAL)',
                style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.accent, fontSize: 11),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (availableFrames.isNotEmpty)
              Flexible(
                child: DropdownButton<FrameModel>(
                  isDense: true,
                  isExpanded: true,
                  hint: const Text('Pick from stock...', style: TextStyle(fontSize: 11, color: AppColors.accent)),
                  value: availableFrames.contains(_selectedFrame) ? _selectedFrame : null,
                  dropdownColor: AppColors.surfaceElevated,
                  underline: const SizedBox(),
                  items: availableFrames.map((f) {
                    return DropdownMenuItem(
                      value: f,
                      child: Text(
                        '${f.brand} ${f.name} (₹${f.sellingPrice.toStringAsFixed(0)})',
                        style: const TextStyle(fontSize: 11, color: AppColors.primaryText),
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: (f) {
                    if (f != null) {
                      setState(() {
                        _selectedFrame = f;
                        _frameNameCtrl.text = '${f.brand} ${f.name}'.trim();
                        final newTotal = f.sellingPrice;
                        _totalCostCtrl.text = newTotal.toStringAsFixed(0);
                        _recalculateBalance();
                      });
                    }
                  },
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        TextFormField(
          controller: _frameNameCtrl,
          decoration: const InputDecoration(
            labelText: 'Frame Name (Optional)',
            hintText: 'e.g. Ray-Ban Aviator (leave blank if not applicable)',
            prefixIcon: Icon(Icons.remove_red_eye_outlined, size: 18),
            contentPadding: EdgeInsets.all(AppSpacing.md),
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // 4. Lens Name — OPTIONAL
        const Text(
          '3. LENS PRODUCT (OPTIONAL)',
          style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.accent, fontSize: 11),
        ),
        const SizedBox(height: AppSpacing.xs),
        TextFormField(
          controller: _lensNameCtrl,
          decoration: const InputDecoration(
            labelText: 'Lens Name (Optional)',
            hintText: 'e.g. Progressive Blue Block (leave blank if not applicable)',
            prefixIcon: Icon(Icons.lens_outlined, size: 18),
            contentPadding: EdgeInsets.all(AppSpacing.md),
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // 4. Eye Prescription Section — Directly Connected in POS
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppSpacing.borderRadiusSm,
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.remove_red_eye_rounded, size: 16, color: AppColors.accent),
                  SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      '4. EYE PRESCRIPTION (OPTIONAL)',
                      style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.accent, fontSize: 11),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              if (isMobile) ...[
                _buildMobileEyeCard(
                  label: 'RE — Right Eye',
                  accentColor: AppColors.accent,
                  sphSign: _rxRightSphSign,
                  onSphSignChanged: (s) => setState(() => _rxRightSphSign = s ?? '+'),
                  sphController: _rxRightSph,
                  cylSign: _rxRightCylSign,
                  onCylSignChanged: (s) => setState(() => _rxRightCylSign = s ?? '−'),
                  cylController: _rxRightCyl,
                  axisController: _rxRightAxis,
                  visionController: _rxRightVision,
                  addSign: _rxRightAddSign,
                  onAddSignChanged: (s) => setState(() => _rxRightAddSign = s ?? '+'),
                  addController: _rxRightAdd,
                ),
                const SizedBox(height: AppSpacing.sm),
                _buildMobileEyeCard(
                  label: 'LE — Left Eye',
                  accentColor: AppColors.success,
                  sphSign: _rxLeftSphSign,
                  onSphSignChanged: (s) => setState(() => _rxLeftSphSign = s ?? '+'),
                  sphController: _rxLeftSph,
                  cylSign: _rxLeftCylSign,
                  onCylSignChanged: (s) => setState(() => _rxLeftCylSign = s ?? '−'),
                  cylController: _rxLeftCyl,
                  axisController: _rxLeftAxis,
                  visionController: _rxLeftVision,
                  addSign: _rxLeftAddSign,
                  onAddSignChanged: (s) => setState(() => _rxLeftAddSign = s ?? '+'),
                  addController: _rxLeftAdd,
                ),
              ] else ...[
                // Table Header
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Row(
                    children: [
                      SizedBox(width: 32, child: Text('Eye', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.secondaryText))),
                      SizedBox(width: 6),
                      Expanded(child: Text('SPH', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.secondaryText))),
                      SizedBox(width: 6),
                      Expanded(child: Text('CYL', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.secondaryText))),
                      SizedBox(width: 6),
                      Expanded(child: Text('Axis (°)', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.secondaryText))),
                      SizedBox(width: 6),
                      Expanded(child: Text('Vision', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.secondaryText))),
                      SizedBox(width: 6),
                      Expanded(child: Text('ADD', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.secondaryText))),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                // Row 1: RE — Right Eye
                Row(
                  children: [
                    const SizedBox(
                      width: 32,
                      child: Text('RE', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.accent)),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _buildPowerCell(
                        sign: _rxRightSphSign,
                        onSignChanged: (s) => setState(() => _rxRightSphSign = s ?? '+'),
                        controller: _rxRightSph,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _buildPowerCell(
                        sign: _rxRightCylSign,
                        onSignChanged: (s) => setState(() => _rxRightCylSign = s ?? '−'),
                        controller: _rxRightCyl,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _buildAxisCell(controller: _rxRightAxis),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _buildVisionCell(controller: _rxRightVision),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _buildPowerCell(
                        sign: _rxRightAddSign,
                        onSignChanged: (s) => setState(() => _rxRightAddSign = s ?? '+'),
                        controller: _rxRightAdd,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                // Row 2: LE — Left Eye
                Row(
                  children: [
                    const SizedBox(
                      width: 32,
                      child: Text('LE', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.success)),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _buildPowerCell(
                        sign: _rxLeftSphSign,
                        onSignChanged: (s) => setState(() => _rxLeftSphSign = s ?? '+'),
                        controller: _rxLeftSph,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _buildPowerCell(
                        sign: _rxLeftCylSign,
                        onSignChanged: (s) => setState(() => _rxLeftCylSign = s ?? '−'),
                        controller: _rxLeftCyl,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _buildAxisCell(controller: _rxLeftAxis),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _buildVisionCell(controller: _rxLeftVision),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _buildPowerCell(
                        sign: _rxLeftAddSign,
                        onSignChanged: (s) => setState(() => _rxLeftAddSign = s ?? '+'),
                        controller: _rxLeftAdd,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // 5 & 6. Billing Calculations (Total Cost REQUIRED, Advance Paid OPTIONAL)
        const Text(
          '5. BILLING & PAYMENT',
          style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.accent, fontSize: 11),
        ),
        const SizedBox(height: AppSpacing.xs),
        if (isMobile) ...[
          TextFormField(
            controller: _totalCostCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Total Cost (₹) *',
              hintText: 'e.g. 3500',
              prefixIcon: Icon(Icons.currency_rupee_rounded, size: 18),
              contentPadding: EdgeInsets.all(AppSpacing.md),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          TextFormField(
            controller: _advancePaidCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Advance Paid (₹)',
              hintText: 'Default 0',
              prefixIcon: Icon(Icons.payments_outlined, size: 18),
              contentPadding: EdgeInsets.all(AppSpacing.md),
            ),
          ),
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextFormField(
                  controller: _totalCostCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Total Cost (₹) *',
                    hintText: 'e.g. 3500',
                    prefixIcon: Icon(Icons.currency_rupee_rounded, size: 18),
                    contentPadding: EdgeInsets.all(AppSpacing.md),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: TextFormField(
                  controller: _advancePaidCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Advance Paid (₹)',
                    hintText: 'Default 0',
                    prefixIcon: Icon(Icons.payments_outlined, size: 18),
                    contentPadding: EdgeInsets.all(AppSpacing.md),
                  ),
                ),
              ),
            ],
          ),
        const SizedBox(height: AppSpacing.sm),

        // 7. Balance Due — Auto-calculated badge
        Container(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm + 2),
          decoration: BoxDecoration(
            color: _balanceDue <= 0 ? AppColors.success.withValues(alpha: 0.12) : AppColors.warning.withValues(alpha: 0.12),
            borderRadius: AppSpacing.borderRadiusSm,
            border: Border.all(
              color: _balanceDue <= 0 ? AppColors.success.withValues(alpha: 0.3) : AppColors.warning.withValues(alpha: 0.3),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(
                      _balanceDue <= 0 ? Icons.check_circle_outline_rounded : Icons.account_balance_wallet_outlined,
                      size: 16,
                      color: _balanceDue <= 0 ? AppColors.success : AppColors.warning,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    const Flexible(
                      child: Text(
                        'Balance Due (Auto-calculated):',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.primaryText),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Text(
                RegionalFormatter.formatCurrency(_balanceDue),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: _balanceDue <= 0 ? AppColors.success : AppColors.warning,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // Payment Method Dropdown
        DropdownButtonFormField<PaymentMethod>(
          initialValue: _paymentMethod,
          isExpanded: true,
          dropdownColor: AppColors.surfaceElevated,
          decoration: const InputDecoration(
            labelText: 'Payment Method',
            contentPadding: EdgeInsets.all(AppSpacing.md),
          ),
          items: PaymentMethod.values
              .map((m) => DropdownMenuItem(value: m, child: Text(m.name.toUpperCase())))
              .toList(),
          onChanged: (m) => setState(() => _paymentMethod = m!),
        ),
      ],
    );

    Widget rightSummary = AppCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Bill Summary', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.primaryText)),
          const SizedBox(height: AppSpacing.md),
          _buildSummaryRow(
            'Customer',
            _customerNameCtrl.text.trim().isEmpty ? 'Walk-in Customer' : _customerNameCtrl.text.trim(),
          ),
          _buildSummaryRow(
            'Phone',
            _phoneCtrl.text.trim().isEmpty ? 'Not provided' : _phoneCtrl.text.trim(),
          ),
          if (_frameNameCtrl.text.trim().isNotEmpty)
            _buildSummaryRow('Frame Item', _frameNameCtrl.text.trim()),
          if (_lensNameCtrl.text.trim().isNotEmpty)
            _buildSummaryRow('Lens Item', _lensNameCtrl.text.trim()),
          if (_rxRightSph.text.trim().isNotEmpty || _rxLeftSph.text.trim().isNotEmpty)
            _buildSummaryRow(
              'Prescription (Rx)',
              'RE: ${_rxRightSph.text.trim().isEmpty ? "—" : _rxRightSph.text.trim()} | LE: ${_rxLeftSph.text.trim().isEmpty ? "—" : _rxLeftSph.text.trim()}',
              color: AppColors.accent,
            ),
          const Divider(color: AppColors.border),
          _buildSummaryRow('Total Cost', RegionalFormatter.formatCurrency(parsedTotal)),
          _buildSummaryRow(
            'Advance Paid',
            RegionalFormatter.formatCurrency(parsedAdvance),
            color: AppColors.success,
          ),
          _buildSummaryRow(
            'Balance Due',
            RegionalFormatter.formatCurrency(_balanceDue),
            color: _balanceDue > 0 ? AppColors.warning : AppColors.success,
          ),
          _buildSummaryRow(
            'Discount Applied',
            '₹0.00',
            color: AppColors.secondaryText,
          ),
          const Divider(color: AppColors.border),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text('Net Payable', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.primaryText)),
              ),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    RegionalFormatter.formatCurrency(parsedTotal),
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.accent),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    return Dialog(
      insetPadding: isMobile
          ? const EdgeInsets.symmetric(horizontal: 10, vertical: 16)
          : const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      backgroundColor: AppColors.surfaceElevated,
      shape: RoundedRectangleBorder(borderRadius: AppSpacing.borderRadiusLg, side: const BorderSide(color: AppColors.border)),
      child: Container(
        width: screenWidth > 900 ? 880 : screenWidth * 0.96,
        height: isMobile ? screenHeight * 0.92 : null,
        padding: EdgeInsets.all(isMobile ? AppSpacing.md : AppSpacing.xl),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        const ShopLogoView(width: 40, height: 32, fit: BoxFit.contain),
                        const SizedBox(width: AppSpacing.md),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('New POS Billing Wizard', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.primaryText)),
                              Text('Simple bill form with live Kolkata timestamp and automatic balance calculation', style: TextStyle(fontSize: 11, color: AppColors.secondaryText), maxLines: 2),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: AppColors.secondaryText),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              if (isMobile) ...[
                leftForm,
                const SizedBox(height: AppSpacing.lg),
                rightSummary,
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 3, child: leftForm),
                    const SizedBox(width: AppSpacing.xl),
                    Expanded(flex: 2, child: rightSummary),
                  ],
                ),
              const SizedBox(height: AppSpacing.xl),
              if (isMobile)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ElevatedButton.icon(
                      onPressed: _isSubmitting ? null : _completeSale,
                      icon: _isSubmitting
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                          : const Icon(Icons.check_circle_rounded, size: 18),
                      label: Text(_isSubmitting ? 'Processing Bill...' : 'Complete Sale & Generate Bill'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.accent,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    TextButton(
                      onPressed: _isSubmitting ? null : () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                  ],
                )
              else
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: _isSubmitting ? null : () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    ElevatedButton.icon(
                      onPressed: _isSubmitting ? null : _completeSale,
                      icon: _isSubmitting
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                          : const Icon(Icons.check_circle_rounded, size: 18),
                      label: Text(_isSubmitting ? 'Processing Bill...' : 'Complete Sale & Generate Bill'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.accent,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl, vertical: AppSpacing.md),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMobileEyeCard({
    required String label,
    required Color accentColor,
    required String sphSign,
    required ValueChanged<String?> onSphSignChanged,
    required TextEditingController sphController,
    required String cylSign,
    required ValueChanged<String?> onCylSignChanged,
    required TextEditingController cylController,
    required TextEditingController axisController,
    required TextEditingController visionController,
    required String addSign,
    required ValueChanged<String?> onAddSignChanged,
    required TextEditingController addController,
  }) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: AppSpacing.borderRadiusSm,
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: accentColor),
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('SPH', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: AppColors.secondaryText)),
                    const SizedBox(height: 3),
                    _buildPowerCell(sign: sphSign, onSignChanged: onSphSignChanged, controller: sphController),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('CYL', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: AppColors.secondaryText)),
                    const SizedBox(height: 3),
                    _buildPowerCell(sign: cylSign, onSignChanged: onCylSignChanged, controller: cylController),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Axis (°)', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: AppColors.secondaryText)),
                    const SizedBox(height: 3),
                    _buildAxisCell(controller: axisController),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Vision', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: AppColors.secondaryText)),
                    const SizedBox(height: 3),
                    _buildVisionCell(controller: visionController),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('ADD', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: AppColors.secondaryText)),
                    const SizedBox(height: 3),
                    _buildPowerCell(sign: addSign, onSignChanged: onAddSignChanged, controller: addController),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPowerCell({
    required String sign,
    required ValueChanged<String?> onSignChanged,
    required TextEditingController controller,
  }) {
    final activeSign = (sign == '−' || sign == '-') ? '−' : '+';
    return Container(
      height: 38,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: double.infinity,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              border: Border(right: BorderSide(color: AppColors.border)),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: activeSign,
                isDense: true,
                iconSize: 12,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primaryText,
                ),
                dropdownColor: AppColors.surfaceElevated,
                items: const [
                  DropdownMenuItem(
                    value: '+',
                    child: Text('+', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  ),
                  DropdownMenuItem(
                    value: '−',
                    child: Text('−', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  ),
                ],
                onChanged: onSignChanged,
              ),
            ),
          ),
          Expanded(
            child: TextFormField(
              controller: controller,
              keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: false),
              style: const TextStyle(fontSize: 12),
              decoration: const InputDecoration(
                isDense: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVisionCell({
    required TextEditingController controller,
  }) {
    return Container(
      height: 38,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppColors.border),
      ),
      child: TextFormField(
        controller: controller,
        keyboardType: TextInputType.text,
        style: const TextStyle(fontSize: 12),
        decoration: const InputDecoration(
          isDense: true,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        ),
      ),
    );
  }

  Widget _buildAxisCell({
    required TextEditingController controller,
  }) {
    return Container(
      height: 38,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppColors.border),
      ),
      child: TextFormField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: false, signed: false),
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(3),
        ],
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 12),
        decoration: const InputDecoration(
          hintText: '0–180',
          hintStyle: TextStyle(fontSize: 10.5, color: AppColors.secondaryText),
          isDense: true,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        ),
      ),
    );
  }

  Widget _buildSummaryRow(String label, String value, {Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 12.5, color: AppColors.secondaryText),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Flexible(
            child: Text(
              value,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color ?? AppColors.primaryText),
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
            ),
          ),
        ],
      ),
    );
  }
}
