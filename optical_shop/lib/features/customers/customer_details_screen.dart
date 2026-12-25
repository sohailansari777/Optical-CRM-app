import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/app_state_provider.dart';
import '../../data/models/customer_model.dart';
import '../../data/models/order_model.dart';
import '../../data/models/prescription_model.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/regional_formatter.dart';
import '../../widgets/app_card.dart';
import '../auth/presentation/auth_controller.dart';
import '../pos_sales/new_sale_modal.dart';
import '../invoices/order_details_modal.dart';
import '../invoices/whatsapp_share_modal.dart';

class CustomerDetailsScreen extends ConsumerStatefulWidget {
  final CustomerModel customer;
  final List<OrderModel>? initialOrders;

  const CustomerDetailsScreen({
    super.key,
    required this.customer,
    this.initialOrders,
  });

  @override
  ConsumerState<CustomerDetailsScreen> createState() => _CustomerDetailsScreenState();
}

class _CustomerDetailsScreenState extends ConsumerState<CustomerDetailsScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late CustomerModel _currentCustomer;

  Map<String, dynamic>? _serverStats;
  List<OrderModel> _customerOrders = [];
  List<dynamic> _transactions = [];

  // Filter state for purchase history tab
  String _orderSearchQuery = '';
  String _selectedStatusFilter = 'All';
  String _selectedDateFilter = 'All Time';
  bool _isLoading = false;

  // Prescription editing state
  bool _isEditingRx = false;
  final _rSph = TextEditingController();
  final _rCyl = TextEditingController();
  final _rAxis = TextEditingController();
  final _rAdd = TextEditingController();
  final _rVision = TextEditingController();
  final _rPd = TextEditingController();

  final _lSph = TextEditingController();
  final _lCyl = TextEditingController();
  final _lAxis = TextEditingController();
  final _lAdd = TextEditingController();
  final _lVision = TextEditingController();
  final _lPd = TextEditingController();

  final _docName = TextEditingController();
  final _rxNotes = TextEditingController();

  @override
  void initState() {
    super.initState();
    _currentCustomer = widget.customer;
    if (widget.initialOrders != null) {
      _customerOrders = List.from(widget.initialOrders!);
    }
    _tabController = TabController(length: 4, vsync: this);
    _populateRxFields();
    if (widget.initialOrders == null) {
      _fetchLiveCustomerDetails();
    }
  }

  void _populateRxFields() {
    final rx = _currentCustomer.prescription;
    if (rx != null) {
      _rSph.text = rx.rightEye.sph;
      _rCyl.text = rx.rightEye.cyl;
      _rAxis.text = rx.rightEye.axis.replaceAll('°', '').trim();
      _rAdd.text = rx.rightEye.add;
      _rVision.text = rx.rightEye.vision;
      _rPd.text = rx.rightEye.pd;

      _lSph.text = rx.leftEye.sph;
      _lCyl.text = rx.leftEye.cyl;
      _lAxis.text = rx.leftEye.axis.replaceAll('°', '').trim();
      _lAdd.text = rx.leftEye.add;
      _lVision.text = rx.leftEye.vision;
      _lPd.text = rx.leftEye.pd;

      _docName.text = rx.doctorName;
      _rxNotes.text = rx.notes;
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _rSph.dispose();
    _rCyl.dispose();
    _rAxis.dispose();
    _rAdd.dispose();
    _rVision.dispose();
    _rPd.dispose();
    _lSph.dispose();
    _lCyl.dispose();
    _lAxis.dispose();
    _lAdd.dispose();
    _lVision.dispose();
    _lPd.dispose();
    _docName.dispose();
    _rxNotes.dispose();
    super.dispose();
  }

  Future<void> _fetchLiveCustomerDetails() async {
    setState(() => _isLoading = true);
    try {
      final client = ref.read(apiClientProvider);
      final res = await client.get('/customers/${widget.customer.id}');
      if (res is Map<String, dynamic> && res['data'] != null) {
        final data = res['data'];
        if (mounted) {
          setState(() {
            if (data['customer'] != null) {
              _currentCustomer = CustomerModel.fromJson(data['customer'] as Map<String, dynamic>);
              _populateRxFields();
            }
            if (data['stats'] != null) {
              _serverStats = data['stats'] as Map<String, dynamic>;
            }
            if (data['orders'] is List) {
              _customerOrders = (data['orders'] as List)
                  .map((o) => OrderModel.fromJson(o as Map<String, dynamic>))
                  .toList();
            }
            if (data['transactions'] is List) {
              _transactions = data['transactions'] as List;
            }
            _isLoading = false;
          });
          return;
        }
      }
    } catch (e) {
      debugPrint('[OptiManager] Fallback local customer metrics: $e');
    }

    // Fallback: derive from Riverpod appState if backend is unavailable or offline
    if (mounted) {
      final appOrders = ref.read(appStateProvider).orders.where((o) =>
          o.customerId == widget.customer.id ||
          (o.customerPhone.isNotEmpty &&
              o.customerPhone.replaceAll(RegExp(r'\D'), '') ==
                  widget.customer.phone.replaceAll(RegExp(r'\D'), ''))).toList();

      setState(() {
        _customerOrders = appOrders;
        _isLoading = false;
      });
    }
  }

  Future<void> _savePrescription() async {
    final rAxis = _rAxis.text.trim();
    if (rAxis.isNotEmpty) {
      final val = int.tryParse(rAxis);
      if (val == null || val < 0 || val > 180) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Right Eye Axis must be a numeric value between 0 and 180.')),
        );
        return;
      }
    }

    final lAxis = _lAxis.text.trim();
    if (lAxis.isNotEmpty) {
      final val = int.tryParse(lAxis);
      if (val == null || val < 0 || val > 180) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Left Eye Axis must be a numeric value between 0 and 180.')),
        );
        return;
      }
    }

    final newRx = PrescriptionModel(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      customerId: _currentCustomer.id,
      rightEye: EyeMetrics(
        sph: _rSph.text.trim(),
        cyl: _rCyl.text.trim(),
        axis: rAxis,
        add: _rAdd.text.trim(),
        vision: _rVision.text.trim(),
        pd: _rPd.text.trim().isEmpty ? '62' : _rPd.text.trim(),
      ),
      leftEye: EyeMetrics(
        sph: _lSph.text.trim(),
        cyl: _lCyl.text.trim(),
        axis: lAxis,
        add: _lAdd.text.trim(),
        vision: _lVision.text.trim(),
        pd: _lPd.text.trim().isEmpty ? '62' : _lPd.text.trim(),
      ),
      doctorName: _docName.text.trim(),
      notes: _rxNotes.text.trim(),
      date: DateTime.now(),
    );

    final client = ref.read(apiClientProvider);
    await ref.read(appStateProvider.notifier).updatePrescription(
          _currentCustomer.id,
          newRx,
          apiClient: client,
        );

    setState(() {
      final history = [if (_currentCustomer.prescription != null) _currentCustomer.prescription!, ..._currentCustomer.prescriptionHistory];
      _currentCustomer = _currentCustomer.copyWith(prescription: newRx, prescriptionHistory: history);
      _isEditingRx = false;
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Prescription updated & synchronized with customer record.')),
      );
    }
  }

  void _openNewSaleForCustomer() {
    showDialog(
      context: context,
      builder: (context) => NewSaleModal(
        initialCustomer: _currentCustomer,
        onOrderCreated: () {
          _fetchLiveCustomerDetails();
        },
      ),
    );
  }

  List<OrderModel> get _filteredOrders {
    return _customerOrders.where((o) {
      // Search filter
      if (_orderSearchQuery.isNotEmpty) {
        final q = _orderSearchQuery.toLowerCase();
        final matches = o.invoiceNumber.toLowerCase().contains(q) ||
            o.frameName.toLowerCase().contains(q) ||
            o.lensName.toLowerCase().contains(q) ||
            o.items.any((i) => i.title.toLowerCase().contains(q));
        if (!matches) return false;
      }

      // Status filter
      if (_selectedStatusFilter != 'All') {
        if (_selectedStatusFilter == 'Cancelled' && !o.isCancelled) return false;
        if (_selectedStatusFilter == 'Delivered' && o.status != OrderStatus.delivered) return false;
        if (_selectedStatusFilter == 'Confirmed' && o.status != OrderStatus.confirmed) return false;
        if (_selectedStatusFilter == 'In Progress' && o.status != OrderStatus.inProgress) return false;
        if (_selectedStatusFilter == 'Ready' && o.status != OrderStatus.readyForPickup) return false;
      }

      // Date filter
      if (_selectedDateFilter != 'All Time') {
        final now = DateTime.now();
        if (_selectedDateFilter == 'Today') {
          if (o.orderDate.year != now.year || o.orderDate.month != now.month || o.orderDate.day != now.day) {
            return false;
          }
        } else if (_selectedDateFilter == 'This Week') {
          final weekAgo = now.subtract(const Duration(days: 7));
          if (o.orderDate.isBefore(weekAgo)) return false;
        } else if (_selectedDateFilter == 'This Month') {
          if (o.orderDate.year != now.year || o.orderDate.month != now.month) {
            return false;
          }
        }
      }

      return true;
    }).toList();
  }

  double get _calculatedOutstandingBalance {
    if (_serverStats != null && _serverStats!['outstandingBalance'] != null) {
      return (_serverStats!['outstandingBalance'] as num).toDouble();
    }
    return _customerOrders
        .where((o) => !o.isCancelled)
        .fold(0.0, (sum, o) => sum + o.remainingAmount);
  }

  double get _calculatedTotalPurchases {
    if (_serverStats != null && _serverStats!['totalPurchases'] != null) {
      return (_serverStats!['totalPurchases'] as num).toDouble();
    }
    return _customerOrders
        .where((o) => !o.isCancelled)
        .fold(0.0, (sum, o) => sum + o.netTotal);
  }

  double get _calculatedTotalCollected {
    if (_serverStats != null && _serverStats!['totalCollected'] != null) {
      return (_serverStats!['totalCollected'] as num).toDouble();
    }
    return _customerOrders.fold(0.0, (sum, o) => sum + o.paidAmount);
  }

  double get _calculatedTotalRefunded {
    if (_serverStats != null && _serverStats!['totalRefunded'] != null) {
      return (_serverStats!['totalRefunded'] as num).toDouble();
    }
    return _customerOrders.fold(0.0, (sum, o) => sum + o.refundedAmount);
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 768;
    final c = _currentCustomer;
    final balance = _calculatedOutstandingBalance;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        title: Text(
          c.name,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: AppColors.primaryText),
        ),
        actions: [
          ElevatedButton.icon(
            onPressed: _openNewSaleForCustomer,
            icon: const Icon(Icons.add_shopping_cart_rounded, size: 16),
            label: const Text('New Sale'),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
        ],
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(isMobile ? AppSpacing.md : AppSpacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.only(bottom: AppSpacing.md),
                child: LinearProgressIndicator(color: AppColors.accent, minHeight: 2),
              ),
            // 1. Customer Profile Summary Card
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: AppSpacing.md,
                    runSpacing: AppSpacing.md,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircleAvatar(
                            radius: 28,
                            backgroundColor: AppColors.accent.withValues(alpha: 0.15),
                            child: Text(
                              c.name.isEmpty ? '?' : c.name.substring(0, 1).toUpperCase(),
                              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppColors.accent),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    c.name,
                                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.primaryText),
                                  ),
                                  if (c.isArchived) ...[
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: AppColors.warning.withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: const Text('ARCHIVED', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.warning)),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Mobile: ${c.phone.isEmpty ? "Not Provided" : c.phone} • Email: ${c.email.isEmpty ? "—" : c.email}',
                                style: const TextStyle(color: AppColors.secondaryText, fontSize: 13),
                              ),
                              if (c.address.isNotEmpty || c.city.isNotEmpty)
                                Text(
                                  'Address: ${c.address.isEmpty ? c.city : "${c.address}, ${c.city}"}',
                                  style: const TextStyle(color: AppColors.mutedText, fontSize: 12),
                                ),
                              Text(
                                'Customer ID: ${c.id}',
                                style: const TextStyle(color: AppColors.mutedText, fontSize: 11, fontFamily: 'monospace'),
                              ),
                            ],
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
                        decoration: BoxDecoration(
                          color: balance > 0 ? AppColors.warning.withValues(alpha: 0.12) : AppColors.success.withValues(alpha: 0.12),
                          borderRadius: AppSpacing.borderRadiusMd,
                          border: Border.all(
                            color: balance > 0 ? AppColors.warning.withValues(alpha: 0.4) : AppColors.success.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              balance > 0 ? 'OUTSTANDING BALANCE' : 'BALANCE CLEARED',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: balance > 0 ? AppColors.warning : AppColors.success,
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              RegionalFormatter.formatCurrency(balance),
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: balance > 0 ? AppColors.warning : AppColors.success,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // 2. Authoritative Financial KPI Cards
            LayoutBuilder(
              builder: (context, constraints) {
                final cardWidth = isMobile ? (constraints.maxWidth - AppSpacing.sm) / 2 : (constraints.maxWidth - AppSpacing.md * 3) / 4;
                return Wrap(
                  spacing: isMobile ? AppSpacing.sm : AppSpacing.md,
                  runSpacing: AppSpacing.sm,
                  children: [
                    _buildKpiCard('Total Purchases', RegionalFormatter.formatCurrency(_calculatedTotalPurchases), Icons.shopping_bag_outlined, AppColors.accent, cardWidth),
                    _buildKpiCard('Total Paid / Advance', RegionalFormatter.formatCurrency(_calculatedTotalCollected), Icons.payments_outlined, AppColors.success, cardWidth),
                    _buildKpiCard('Total Refunded', RegionalFormatter.formatCurrency(_calculatedTotalRefunded), Icons.replay_rounded, AppColors.info, cardWidth),
                    _buildKpiCard('Total Orders', '${_customerOrders.length} bills', Icons.receipt_long_outlined, AppColors.primaryText, cardWidth),
                  ],
                );
              },
            ),
            const SizedBox(height: AppSpacing.lg),

            // 3. Tab Navigation Bar
            Container(
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: AppColors.border)),
              ),
              child: TabBar(
                controller: _tabController,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                labelColor: AppColors.accent,
                unselectedLabelColor: AppColors.secondaryText,
                indicatorColor: AppColors.accent,
                indicatorWeight: 3,
                tabs: [
                  Tab(text: 'Purchase History (${_customerOrders.length})'),
                  Tab(text: 'Payment Ledger (${_transactions.isNotEmpty ? _transactions.length : _customerOrders.fold(0, (sum, o) => sum + o.payments.length)})'),
                  const Tab(text: 'Prescription & History'),
                  const Tab(text: 'Personal Details'),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // 4. Tab Contents
            SizedBox(
              height: 600,
              child: TabBarView(
                controller: _tabController,
                children: [
                  // TAB 1: Invoices & Purchase History
                  _buildPurchaseHistoryTab(),

                  // TAB 2: Payment Transactions Ledger
                  _buildPaymentLedgerTab(),

                  // TAB 3: Optical Prescriptions
                  _buildPrescriptionTab(),

                  // TAB 4: Personal Details & Contact Card
                  _buildPersonalDetailsTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildKpiCard(String label, String value, IconData icon, Color color, double width) {
    return Container(
      width: width,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppSpacing.borderRadiusMd,
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 11, color: AppColors.secondaryText), overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(value, style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: color), overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // --- TAB 1: PURCHASE HISTORY ---
  Widget _buildPurchaseHistoryTab() {
    final orders = _filteredOrders;

    return Column(
      children: [
        // Search & Filters bar
        Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 240,
              child: TextField(
                decoration: const InputDecoration(
                  hintText: 'Search invoice or frame...',
                  prefixIcon: Icon(Icons.search_rounded, size: 18),
                  contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
                onChanged: (val) => setState(() => _orderSearchQuery = val),
              ),
            ),
            DropdownButton<String>(
              value: _selectedStatusFilter,
              dropdownColor: AppColors.surfaceElevated,
              underline: const SizedBox(),
              items: ['All', 'Confirmed', 'In Progress', 'Ready', 'Delivered', 'Cancelled'].map((st) {
                return DropdownMenuItem(
                  value: st,
                  child: Text('Status: $st', style: const TextStyle(fontSize: 12, color: AppColors.primaryText)),
                );
              }).toList(),
              onChanged: (val) {
                if (val != null) setState(() => _selectedStatusFilter = val);
              },
            ),
            DropdownButton<String>(
              value: _selectedDateFilter,
              dropdownColor: AppColors.surfaceElevated,
              underline: const SizedBox(),
              items: ['All Time', 'Today', 'This Week', 'This Month'].map((df) {
                return DropdownMenuItem(
                  value: df,
                  child: Text('Date: $df', style: const TextStyle(fontSize: 12, color: AppColors.primaryText)),
                );
              }).toList(),
              onChanged: (val) {
                if (val != null) setState(() => _selectedDateFilter = val);
              },
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),

        Expanded(
          child: orders.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      Icon(Icons.receipt_long_outlined, size: 40, color: AppColors.mutedText),
                      SizedBox(height: 8),
                      Text('No purchase records matching filter criteria', style: TextStyle(color: AppColors.secondaryText)),
                    ],
                  ),
                )
              : ListView.separated(
                  itemCount: orders.length,
                  separatorBuilder: (context, index) => const SizedBox(height: AppSpacing.md),
                  itemBuilder: (context, index) {
                    final o = orders[index];
                    return _buildPurchaseOrderCard(o);
                  },
                ),
        ),
      ],
    );
  }

  void _openOrderDetails(OrderModel o) {
    showDialog(
      context: context,
      builder: (context) => OrderDetailsModal(order: o),
    ).then((_) {
      _fetchLiveCustomerDetails();
    });
  }

  Widget _buildPurchaseOrderCard(OrderModel o) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _openOrderDetails(o),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.02),
                blurRadius: 4,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 720;
              final isVeryNarrow = constraints.maxWidth < 460;
              if (isVeryNarrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildLeftSection(o),
                    const SizedBox(height: 8),
                    _buildRightSection(o, isMobile: true),
                    const SizedBox(height: 10),
                    _buildMiddleSection(o),
                  ],
                );
              }
              if (isNarrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: _buildLeftSection(o)),
                        const SizedBox(width: 8),
                        _buildRightSection(o, isMobile: true),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _buildMiddleSection(o),
                  ],
                );
              }

              // Desktop / Wide layout: Horizontal 3-column
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Left section: Invoice, date, frame, lens
                  Expanded(
                    flex: 3,
                    child: _buildLeftSection(o),
                  ),
                  const SizedBox(width: 14),
                  // Middle section: Lens Power
                  Expanded(
                    flex: 4,
                    child: _buildMiddleSection(o),
                  ),
                  const SizedBox(width: 14),
                  // Right section: Status & Payment
                  Expanded(
                    flex: 3,
                    child: _buildRightSection(o),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  String _getFrameName(OrderModel o) {
    if (o.frameName.trim().isNotEmpty) return o.frameName.trim();
    for (final item in o.items) {
      if (item.category.toLowerCase() == 'frame' && item.title.trim().isNotEmpty) {
        return item.title.trim();
      }
    }
    return '—';
  }

  String _getLensName(OrderModel o) {
    if (o.lensName.trim().isNotEmpty) return o.lensName.trim();
    for (final item in o.items) {
      if (item.category.toLowerCase() == 'lens' && item.title.trim().isNotEmpty) {
        return item.title.trim();
      }
    }
    return '—';
  }

  Widget _buildLeftSection(OrderModel o) {
    final frame = _getFrameName(o);
    final lens = _getLensName(o);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          o.invoiceNumber,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 14,
            color: AppColors.primaryText,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          RegionalFormatter.formatDateTime(o.orderDate),
          style: const TextStyle(
            fontSize: 11,
            color: AppColors.secondaryText,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Frame: $frame',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.primaryText,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          'Lens: $lens',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 12,
            color: AppColors.secondaryText,
          ),
        ),
      ],
    );
  }

  bool _hasRecordedRx(PrescriptionModel? rx) {
    if (rx == null) return false;
    final r = rx.rightEye;
    final l = rx.leftEye;
    final fields = [
      r.sph, r.cyl, r.axis, r.vision, r.add,
      l.sph, l.cyl, l.axis, l.vision, l.add,
    ];
    return fields.any((f) => f.trim().isNotEmpty && f.trim() != '—');
  }

  String _formatRxCell(String? value) {
    if (value == null) return '—';
    final trimmed = value.trim();
    if (trimmed.isEmpty || trimmed == '—') return '—';
    return trimmed;
  }

  Widget _buildMiddleSection(OrderModel o) {
    final rx = o.prescription;
    final hasRx = _hasRecordedRx(rx);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F7FC), // Subtle light lavender/blue panel
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: !hasRx
          ? const Center(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.visibility_off_outlined, size: 14, color: AppColors.mutedText),
                    SizedBox(width: 6),
                    Text(
                      'Prescription not recorded',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.secondaryText,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Padding(
                  padding: EdgeInsets.only(bottom: 4),
                  child: Text(
                    'LENS POWER',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      color: AppColors.secondaryText,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
                // Header: Eye, SPH, CYL, Axis (°), Vision, ADD
                Row(
                  children: [
                    _buildTableHeaderCell('Eye', flex: 2, isEye: true),
                    _buildTableHeaderCell('SPH', flex: 3),
                    _buildTableHeaderCell('CYL', flex: 3),
                    _buildTableHeaderCell('Axis (°)', flex: 3),
                    _buildTableHeaderCell('Vision', flex: 3),
                    _buildTableHeaderCell('ADD', flex: 3),
                  ],
                ),
                const SizedBox(height: 3),
                const Divider(height: 1, thickness: 0.5, color: Color(0xFFE2E8F0)),
                const SizedBox(height: 3),
                // RE Row
                Row(
                  children: [
                    _buildTableDataCell('RE', flex: 2, isEye: true),
                    _buildTableDataCell(_formatRxCell(rx!.rightEye.sph), flex: 3),
                    _buildTableDataCell(_formatRxCell(rx.rightEye.cyl), flex: 3),
                    _buildTableDataCell(_formatRxCell(rx.rightEye.axis), flex: 3),
                    _buildTableDataCell(_formatRxCell(rx.rightEye.vision), flex: 3),
                    _buildTableDataCell(_formatRxCell(rx.rightEye.add), flex: 3),
                  ],
                ),
                const SizedBox(height: 2),
                // LE Row
                Row(
                  children: [
                    _buildTableDataCell('LE', flex: 2, isEye: true),
                    _buildTableDataCell(_formatRxCell(rx.leftEye.sph), flex: 3),
                    _buildTableDataCell(_formatRxCell(rx.leftEye.cyl), flex: 3),
                    _buildTableDataCell(_formatRxCell(rx.leftEye.axis), flex: 3),
                    _buildTableDataCell(_formatRxCell(rx.leftEye.vision), flex: 3),
                    _buildTableDataCell(_formatRxCell(rx.leftEye.add), flex: 3),
                  ],
                ),
              ],
            ),
    );
  }

  Widget _buildTableHeaderCell(String title, {required int flex, bool isEye = false}) {
    return Expanded(
      flex: flex,
      child: Text(
        title,
        textAlign: isEye ? TextAlign.left : TextAlign.center,
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: AppColors.secondaryText,
        ),
      ),
    );
  }

  Widget _buildTableDataCell(String value, {required int flex, bool isEye = false}) {
    return Expanded(
      flex: flex,
      child: Text(
        value,
        textAlign: isEye ? TextAlign.left : TextAlign.center,
        style: TextStyle(
          fontSize: 11,
          fontWeight: isEye ? FontWeight.w700 : FontWeight.w600,
          color: isEye ? AppColors.accentDark : AppColors.primaryText,
        ),
      ),
    );
  }

  Color _getOrderStatusColor(OrderModel o) {
    if (o.isCancelled) return AppColors.error;
    switch (o.status) {
      case OrderStatus.delivered:
      case OrderStatus.completed:
        return AppColors.success;
      case OrderStatus.readyForPickup:
        return AppColors.info;
      case OrderStatus.inProgress:
        return const Color(0xFF6366F1); // Indigo
      case OrderStatus.confirmed:
        return AppColors.accent;
      default:
        return AppColors.warning;
    }
  }

  Color _getPaymentStatusColor(OrderModel o) {
    switch (o.paymentStatus) {
      case PaymentStatus.paid:
        return AppColors.success;
      case PaymentStatus.partiallyPaid:
        return AppColors.warning;
      case PaymentStatus.refunded:
        return AppColors.error;
      case PaymentStatus.refundPending:
        return const Color(0xFFDC2626);
      default:
        return AppColors.secondaryText;
    }
  }

  Widget _buildRightSection(OrderModel o, {bool isMobile = false}) {
    final statusColor = _getOrderStatusColor(o);
    final paymentColor = _getPaymentStatusColor(o);

    return Column(
      crossAxisAlignment: isMobile ? CrossAxisAlignment.start : CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 4,
          alignment: isMobile ? WrapAlignment.start : WrapAlignment.end,
          children: [
            _buildStatusBadge(o.orderStatusText, statusColor),
            _buildStatusBadge(o.paymentStatusText, paymentColor),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Total: ${RegionalFormatter.formatCurrency(o.netTotal)}',
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 13,
            color: AppColors.primaryText,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          'Paid: ${RegionalFormatter.formatCurrency(o.paidAmount)}',
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.success,
          ),
        ),
        if (o.remainingAmount > 0 && !o.isCancelled) ...[
          const SizedBox(height: 2),
          Text(
            'Due: ${RegionalFormatter.formatCurrency(o.remainingAmount)}',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: AppColors.warning,
            ),
          ),
        ],
        if (o.isCancelled) ...[
          const SizedBox(height: 2),
          Text(
            'Refunded: ${RegionalFormatter.formatCurrency(o.refundedAmount)}',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: AppColors.error,
            ),
          ),
        ],
        const SizedBox(height: 6),
        ElevatedButton.icon(
          onPressed: () {
            showDialog(
              context: context,
              builder: (context) => WhatsAppShareModal(order: o),
            );
          },
          icon: const Icon(Icons.chat_rounded, size: 12),
          label: const Text('Send Bill', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold)),
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF25D366),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
      ],
    );
  }

  // --- TAB 2: PAYMENT TRANSACTIONS LEDGER ---
  Widget _buildPaymentLedgerTab() {
    final List<dynamic> txns = [];

    if (_transactions.isNotEmpty) {
      txns.addAll(_transactions);
    } else {
      for (final o in _customerOrders) {
        for (final p in o.payments) {
          txns.add({
            'transactionId': p.transactionId,
            'type': p.type,
            'amount': p.amount,
            'paymentMethod': p.paymentMethod.name,
            'date': p.date,
            'notes': p.notes,
            'recordedBy': p.recordedBy,
            'invoiceNumber': o.invoiceNumber,
          });
        }
      }
    }

    if (txns.isEmpty) {
      return const Center(
        child: Text('No payment transactions recorded for this customer yet.', style: TextStyle(color: AppColors.secondaryText)),
      );
    }

    return ListView.separated(
      itemCount: txns.length,
      separatorBuilder: (context, index) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (context, index) {
        final t = txns[index];
        final type = (t['type'] as String? ?? 'payment').toLowerCase();
        final amount = (t['amount'] as num?)?.toDouble() ?? 0.0;
        final date = t['date'] is DateTime ? t['date'] as DateTime : DateTime.tryParse(t['date'].toString()) ?? DateTime.now();
        final method = (t['paymentMethod'] as String? ?? 'cash').toUpperCase();
        final invoice = t['invoiceNumber'] as String? ?? '';
        final notes = t['notes'] as String? ?? '';
        final recordedBy = t['recordedBy'] as String? ?? 'Staff';

        final isRefund = type == 'refund' || type == 'cancellation';
        final isAdvance = type == 'advance';

        return AppCard(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: isRefund
                      ? AppColors.error.withValues(alpha: 0.12)
                      : isAdvance
                          ? AppColors.accent.withValues(alpha: 0.12)
                          : AppColors.success.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  isRefund
                      ? Icons.undo_rounded
                      : isAdvance
                          ? Icons.archive_outlined
                          : Icons.check_circle_outline_rounded,
                  color: isRefund
                      ? AppColors.error
                      : isAdvance
                          ? AppColors.accent
                          : AppColors.success,
                  size: 20,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          type.toUpperCase(),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: isRefund
                                ? AppColors.error
                                : isAdvance
                                    ? AppColors.accent
                                    : AppColors.success,
                          ),
                        ),
                        if (invoice.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Text('• Invoice: $invoice', style: const TextStyle(fontSize: 12, color: AppColors.secondaryText)),
                        ],
                        const Spacer(),
                        Text(
                          '${isRefund ? "-" : "+"}${RegionalFormatter.formatCurrency(amount)}',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: isRefund ? AppColors.error : AppColors.success,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${RegionalFormatter.formatDateTime(date)} • Method: $method • Recorded by: $recordedBy',
                      style: const TextStyle(fontSize: 11, color: AppColors.mutedText),
                    ),
                    if (notes.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text('Notes: $notes', style: const TextStyle(fontSize: 11, color: AppColors.secondaryText, fontStyle: FontStyle.italic)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // --- TAB 3: OPTICAL PRESCRIPTIONS ---
  Widget _buildPrescriptionTab() {
    final rx = _currentCustomer.prescription;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                rx != null ? 'Prescription on File (Dr. ${rx.doctorName.isEmpty ? "Optometrist" : rx.doctorName})' : 'No Current Prescription',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.primaryText),
              ),
              ElevatedButton.icon(
                onPressed: () => setState(() => _isEditingRx = !_isEditingRx),
                icon: Icon(_isEditingRx ? Icons.close_rounded : Icons.edit_note_rounded, size: 16),
                label: Text(_isEditingRx ? 'Cancel Edit' : 'Edit Prescription'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          if (_isEditingRx)
            _buildRxEditorView()
          else
            _buildRxReadView(rx),

          const SizedBox(height: AppSpacing.xl),
          const Text(
            'Prescription History Log',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.primaryText),
          ),
          const SizedBox(height: AppSpacing.sm),

          if (_currentCustomer.prescriptionHistory.isEmpty)
            const Text('No prior prescription changes logged.', style: TextStyle(color: AppColors.mutedText, fontSize: 12))
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _currentCustomer.prescriptionHistory.length,
              separatorBuilder: (context, index) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final oldRx = _currentCustomer.prescriptionHistory[index];
                final orderRef = (oldRx.orderInvoiceNumber != null && oldRx.orderInvoiceNumber!.isNotEmpty)
                    ? ' • Ref: ${oldRx.orderInvoiceNumber}'
                    : (oldRx.orderId != null && oldRx.orderId!.isNotEmpty ? ' • Order: ${oldRx.orderId}' : '');
                final docStr = oldRx.doctorName.isNotEmpty ? ' • Dr. ${oldRx.doctorName}' : '';
                return AppCard(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              'Date: ${RegionalFormatter.formatDate(oldRx.date)}$orderRef$docStr',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.accent),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: const Text('Prescription History', style: TextStyle(fontSize: 10, color: AppColors.secondaryText)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'RE (OD): SPH ${oldRx.rightEye.sph.isEmpty ? "—" : oldRx.rightEye.sph} | CYL ${oldRx.rightEye.cyl.isEmpty ? "—" : oldRx.rightEye.cyl} | Axis: ${oldRx.rightEye.axis.isEmpty ? "—" : "${oldRx.rightEye.axis}°"} | Vision: ${oldRx.rightEye.vision.isEmpty ? "—" : oldRx.rightEye.vision} | ADD: ${oldRx.rightEye.add.isEmpty ? "—" : oldRx.rightEye.add} | PD: ${oldRx.rightEye.pd.isEmpty ? "—" : oldRx.rightEye.pd}',
                        style: const TextStyle(fontSize: 11, color: AppColors.primaryText),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'LE (OS): SPH ${oldRx.leftEye.sph.isEmpty ? "—" : oldRx.leftEye.sph} | CYL ${oldRx.leftEye.cyl.isEmpty ? "—" : oldRx.leftEye.cyl} | Axis: ${oldRx.leftEye.axis.isEmpty ? "—" : "${oldRx.leftEye.axis}°"} | Vision: ${oldRx.leftEye.vision.isEmpty ? "—" : oldRx.leftEye.vision} | ADD: ${oldRx.leftEye.add.isEmpty ? "—" : oldRx.leftEye.add} | PD: ${oldRx.leftEye.pd.isEmpty ? "—" : oldRx.leftEye.pd}',
                        style: const TextStyle(fontSize: 11, color: AppColors.primaryText),
                      ),
                      if (oldRx.notes.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text('Notes: ${oldRx.notes}', style: const TextStyle(fontSize: 11, color: AppColors.secondaryText, fontStyle: FontStyle.italic)),
                      ],
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildRxReadView(PrescriptionModel? rx) {
    if (rx == null) {
      return Container(
        padding: const EdgeInsets.all(AppSpacing.xl),
        alignment: Alignment.center,
        child: const Text('No prescription recorded. Click "Edit Prescription" to enter patient optical parameters.', style: TextStyle(color: AppColors.secondaryText)),
      );
    }

    final orderRef = (rx.orderInvoiceNumber != null && rx.orderInvoiceNumber!.isNotEmpty)
        ? ' • Associated Order: ${rx.orderInvoiceNumber}'
        : (rx.orderId != null && rx.orderId!.isNotEmpty ? ' • Order ID: ${rx.orderId}' : '');

    return Column(
      children: [
        if (orderRef.isNotEmpty) ...[
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: AppSpacing.sm),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: AppColors.accent.withValues(alpha: 0.2)),
            ),
            child: Text(
              'Recorded on ${RegionalFormatter.formatDate(rx.date)}$orderRef',
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.accent),
            ),
          ),
        ],
        _buildEyeTableCard('RIGHT EYE (OD / RE)', rx.rightEye, AppColors.accent),
        const SizedBox(height: AppSpacing.md),
        _buildEyeTableCard('LEFT EYE (OS / LE)', rx.leftEye, AppColors.success),
        if (rx.notes.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              children: [
                const Icon(Icons.note_alt_outlined, size: 16, color: AppColors.mutedText),
                const SizedBox(width: 8),
                Expanded(child: Text('Clinical Notes: ${rx.notes}', style: const TextStyle(fontSize: 12, color: AppColors.secondaryText))),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildEyeTableCard(String title, EyeMetrics eye, Color accentColor) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppSpacing.borderRadiusMd,
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: accentColor)),
          const SizedBox(height: AppSpacing.sm),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildMetricCell('SPH', eye.sph),
              _buildMetricCell('CYL', eye.cyl),
              _buildMetricCell('AXIS (°)', eye.axis),
              _buildMetricCell('VISION', eye.vision),
              _buildMetricCell('ADD', eye.add),
              _buildMetricCell('PD', eye.pd),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMetricCell(String label, String val) {
    return Column(
      children: [
        Text(label, style: const TextStyle(fontSize: 10, color: AppColors.mutedText, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text(val.isEmpty ? '—' : val, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.primaryText)),
      ],
    );
  }

  Widget _buildRxEditorView() {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(controller: _docName, decoration: const InputDecoration(labelText: 'Prescribing Doctor Name / Clinic')),
          const SizedBox(height: AppSpacing.md),
          const Text('Right Eye (OD / RE)', style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.accent, fontSize: 12)),
          const SizedBox(height: 6),
          LayoutBuilder(
            builder: (context, constraints) {
              final rFields = [
                TextField(controller: _rSph, decoration: const InputDecoration(labelText: 'SPH')),
                TextField(controller: _rCyl, decoration: const InputDecoration(labelText: 'CYL')),
                TextField(
                  controller: _rAxis,
                  keyboardType: const TextInputType.numberWithOptions(decimal: false, signed: false),
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(3),
                  ],
                  decoration: const InputDecoration(labelText: 'Axis (°)', hintText: '0–180'),
                ),
                TextField(controller: _rVision, decoration: const InputDecoration(labelText: 'Vision (6/6)')),
                TextField(controller: _rAdd, decoration: const InputDecoration(labelText: 'ADD')),
                TextField(controller: _rPd, decoration: const InputDecoration(labelText: 'PD')),
              ];
              if (constraints.maxWidth < 600) {
                return Column(
                  children: [
                    Row(children: [Expanded(child: rFields[0]), const SizedBox(width: 8), Expanded(child: rFields[1]), const SizedBox(width: 8), Expanded(child: rFields[2])]),
                    const SizedBox(height: 8),
                    Row(children: [Expanded(child: rFields[3]), const SizedBox(width: 8), Expanded(child: rFields[4]), const SizedBox(width: 8), Expanded(child: rFields[5])]),
                  ],
                );
              }
              return Row(
                children: [
                  for (int i = 0; i < rFields.length; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    Expanded(child: rFields[i]),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.md),
          const Text('Left Eye (OS / LE)', style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.success, fontSize: 12)),
          const SizedBox(height: 6),
          LayoutBuilder(
            builder: (context, constraints) {
              final lFields = [
                TextField(controller: _lSph, decoration: const InputDecoration(labelText: 'SPH')),
                TextField(controller: _lCyl, decoration: const InputDecoration(labelText: 'CYL')),
                TextField(
                  controller: _lAxis,
                  keyboardType: const TextInputType.numberWithOptions(decimal: false, signed: false),
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(3),
                  ],
                  decoration: const InputDecoration(labelText: 'Axis (°)', hintText: '0–180'),
                ),
                TextField(controller: _lVision, decoration: const InputDecoration(labelText: 'Vision (6/6)')),
                TextField(controller: _lAdd, decoration: const InputDecoration(labelText: 'ADD')),
                TextField(controller: _lPd, decoration: const InputDecoration(labelText: 'PD')),
              ];
              if (constraints.maxWidth < 600) {
                return Column(
                  children: [
                    Row(children: [Expanded(child: lFields[0]), const SizedBox(width: 8), Expanded(child: lFields[1]), const SizedBox(width: 8), Expanded(child: lFields[2])]),
                    const SizedBox(height: 8),
                    Row(children: [Expanded(child: lFields[3]), const SizedBox(width: 8), Expanded(child: lFields[4]), const SizedBox(width: 8), Expanded(child: lFields[5])]),
                  ],
                );
              }
              return Row(
                children: [
                  for (int i = 0; i < lFields.length; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    Expanded(child: lFields[i]),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(controller: _rxNotes, decoration: const InputDecoration(labelText: 'Clinical Recommendations & Lens Specifications')),
          const SizedBox(height: AppSpacing.lg),
          ElevatedButton(
            onPressed: _savePrescription,
            style: ElevatedButton.styleFrom(minimumSize: const Size(double.infinity, 45)),
            child: const Text('Save Prescription to Customer History'),
          ),
        ],
      ),
    );
  }

  void _openEditCustomerDialog() {
    final nameCtrl = TextEditingController(text: _currentCustomer.name);
    final phoneCtrl = TextEditingController(text: _currentCustomer.phone);
    final whatsAppCtrl = TextEditingController(text: _currentCustomer.whatsApp);
    final emailCtrl = TextEditingController(text: _currentCustomer.email);
    final addressCtrl = TextEditingController(text: _currentCustomer.address);
    final cityCtrl = TextEditingController(text: _currentCustomer.city);
    final notesCtrl = TextEditingController(text: _currentCustomer.notes);
    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceElevated,
        title: const Text('Edit Customer Contact Details', style: TextStyle(color: AppColors.primaryText, fontSize: 16, fontWeight: FontWeight.bold)),
        content: SizedBox(
          width: 450,
          child: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'Full Name *'),
                    validator: (v) => v == null || v.trim().isEmpty ? 'Name is required' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: phoneCtrl,
                    decoration: const InputDecoration(labelText: 'Mobile Number'),
                    keyboardType: TextInputType.phone,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: whatsAppCtrl,
                    decoration: const InputDecoration(labelText: 'WhatsApp Number'),
                    keyboardType: TextInputType.phone,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: emailCtrl,
                    decoration: const InputDecoration(labelText: 'Email Address'),
                    keyboardType: TextInputType.emailAddress,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: addressCtrl,
                    decoration: const InputDecoration(labelText: 'Street Address'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: cityCtrl,
                    decoration: const InputDecoration(labelText: 'City / Region'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: notesCtrl,
                    decoration: const InputDecoration(labelText: 'Notes'),
                    maxLines: 2,
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              final updates = {
                'name': nameCtrl.text.trim(),
                'phone': phoneCtrl.text.trim(),
                'whatsApp': whatsAppCtrl.text.trim(),
                'email': emailCtrl.text.trim(),
                'address': addressCtrl.text.trim(),
                'city': cityCtrl.text.trim(),
                'notes': notesCtrl.text.trim(),
              };

              final client = ref.read(apiClientProvider);
              final success = await ref.read(appStateProvider.notifier).updateCustomerDetails(
                _currentCustomer.id,
                updates,
                apiClient: client,
              );

              if (ctx.mounted) {
                Navigator.pop(ctx);
              }
              if (mounted) {
                if (success) {
                  setState(() {
                    _currentCustomer = _currentCustomer.copyWith(
                      name: updates['name'],
                      phone: updates['phone'],
                      whatsApp: updates['whatsApp'],
                      email: updates['email'],
                      address: updates['address'],
                      city: updates['city'],
                      notes: updates['notes'],
                    );
                  });
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Customer details updated & synchronized with MongoDB.')),
                  );
                  _fetchLiveCustomerDetails();
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Failed to update customer details.'), backgroundColor: AppColors.error),
                  );
                }
              }
            },
            child: const Text('Save Details'),
          ),
        ],
      ),
    );
  }

  // --- TAB 4: PERSONAL DETAILS ---
  Widget _buildPersonalDetailsTab() {
    final c = _currentCustomer;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Customer Profile Information', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.primaryText)),
              ElevatedButton.icon(
                onPressed: _openEditCustomerDialog,
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('Edit Details'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildDetailRow('Full Name', c.name),
                const Divider(color: AppColors.border),
                _buildDetailRow('Mobile Number', c.phone.isEmpty ? 'Not Provided' : c.phone),
                const Divider(color: AppColors.border),
                _buildDetailRow('WhatsApp Number', c.whatsApp.isEmpty ? c.phone : c.whatsApp),
                const Divider(color: AppColors.border),
                _buildDetailRow('Email Address', c.email.isEmpty ? 'Not Provided' : c.email),
                const Divider(color: AppColors.border),
                _buildDetailRow('Street Address', c.address.isEmpty ? '—' : c.address),
                const Divider(color: AppColors.border),
                _buildDetailRow('City / Region', c.city.isEmpty ? '—' : c.city),
                const Divider(color: AppColors.border),
                _buildDetailRow('Customer ID', c.id),
                const Divider(color: AppColors.border),
                _buildDetailRow('Member Since', RegionalFormatter.formatDate(c.createdAt)),
                const Divider(color: AppColors.border),
                _buildDetailRow('Status', c.isArchived ? 'Archived (${c.archivedBy ?? ""})' : 'Active Account'),
                if (c.notes.isNotEmpty) ...[
                  const Divider(color: AppColors.border),
                  _buildDetailRow('Account Notes', c.notes),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 150,
            child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.secondaryText, fontSize: 13)),
          ),
          Expanded(
            child: Text(value, style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primaryText, fontSize: 13)),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBadge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: color),
      ),
    );
  }
}
