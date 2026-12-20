import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/app_state_provider.dart';
import '../../data/models/order_model.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/regional_formatter.dart';
import '../../core/utils/kolkata_time.dart';
import '../../widgets/app_card.dart';
import '../../widgets/status_badge.dart';
import '../invoices/order_details_modal.dart';
import '../invoices/pdf_invoice_modal.dart';
import '../invoices/whatsapp_share_modal.dart';
import 'pdf_report_modal.dart';

enum HistoricalPeriodMode { day, week, month, year }

class SalesDashboardScreen extends ConsumerStatefulWidget {
  final VoidCallback? onOpenNewSale;

  const SalesDashboardScreen({
    super.key,
    this.onOpenNewSale,
  });

  @override
  ConsumerState<SalesDashboardScreen> createState() => _SalesDashboardScreenState();
}

class _SalesDashboardScreenState extends ConsumerState<SalesDashboardScreen> {
  static const int _rowsPerPage = 50;

  HistoricalPeriodMode _periodMode = HistoricalPeriodMode.month;
  DateTime _selectedDate = KolkataTime.now();
  String _searchQuery = '';
  String _statusFilter = 'All';
  int _currentPage = 0;

  // Advance or retreat date based on active period
  void _shiftPeriod(int delta) {
    setState(() {
      _currentPage = 0;
      switch (_periodMode) {
        case HistoricalPeriodMode.day:
          _selectedDate = _selectedDate.add(Duration(days: delta));
          break;
        case HistoricalPeriodMode.week:
          _selectedDate = _selectedDate.add(Duration(days: delta * 7));
          break;
        case HistoricalPeriodMode.month:
          var newYear = _selectedDate.year;
          var newMonth = _selectedDate.month + delta;
          while (newMonth > 12) {
            newYear += 1;
            newMonth -= 12;
          }
          while (newMonth < 1) {
            newYear -= 1;
            newMonth += 12;
          }
          final daysInTargetMonth = DateTime(newYear, newMonth + 1, 0).day;
          final safeDay = _selectedDate.day > daysInTargetMonth ? daysInTargetMonth : _selectedDate.day;
          _selectedDate = DateTime(newYear, newMonth, safeDay, _selectedDate.hour, _selectedDate.minute);
          break;
        case HistoricalPeriodMode.year:
          _selectedDate = DateTime(_selectedDate.year + delta, _selectedDate.month, _selectedDate.day);
          break;
      }
    });
  }

  void _resetToCurrentPeriod() {
    setState(() {
      _selectedDate = KolkataTime.now();
      _currentPage = 0;
    });
  }

  String _getPeriodDisplayTitle() {
    switch (_periodMode) {
      case HistoricalPeriodMode.day:
        return KolkataTime.formatDay(_selectedDate);
      case HistoricalPeriodMode.week:
        return KolkataTime.formatWeekRange(_selectedDate);
      case HistoricalPeriodMode.month:
        return KolkataTime.formatMonth(_selectedDate);
      case HistoricalPeriodMode.year:
        return KolkataTime.formatYear(_selectedDate);
    }
  }

  List<OrderModel> _filterOrdersByPeriod(List<OrderModel> allOrders) {
    final refK = KolkataTime.toKolkata(_selectedDate);
    late final DateTime startIst;
    late final DateTime endIst;

    switch (_periodMode) {
      case HistoricalPeriodMode.day:
        startIst = DateTime.utc(refK.year, refK.month, refK.day);
        endIst = startIst.add(const Duration(days: 1));
        break;
      case HistoricalPeriodMode.week:
        startIst = DateTime.utc(refK.year, refK.month, refK.day)
            .subtract(Duration(days: refK.weekday - 1));
        endIst = startIst.add(const Duration(days: 7));
        break;
      case HistoricalPeriodMode.month:
        startIst = DateTime.utc(refK.year, refK.month, 1);
        endIst = DateTime.utc(refK.year, refK.month + 1, 1);
        break;
      case HistoricalPeriodMode.year:
        startIst = DateTime.utc(refK.year, 1, 1);
        endIst = DateTime.utc(refK.year + 1, 1, 1);
        break;
    }

    const istOffsetMs = 5 * Duration.millisecondsPerHour + 30 * Duration.millisecondsPerMinute;
    final startEpochMs = startIst.millisecondsSinceEpoch - istOffsetMs;
    final endEpochMs = endIst.millisecondsSinceEpoch - istOffsetMs;

    return allOrders.where((o) {
      final ms = o.orderDate.millisecondsSinceEpoch;
      return ms >= startEpochMs && ms < endEpochMs;
    }).toList();
  }

  Future<void> _pickCustomDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      helpText: 'Select Date for Sales Records',
    );
    if (picked != null) {
      setState(() {
        _selectedDate = picked;
        _currentPage = 0;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = ref.watch(appStateProvider);
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 820;

    // Filtered orders for the selected historical period
    final periodOrders = _filterOrdersByPeriod(appState.orders);

    // Single-pass aggregation for period metrics & table rows
    final normalizedSearch = _searchQuery.trim().toLowerCase();
    final tableOrders = <OrderModel>[];
    double historicalTotalSales = 0.0;
    double historicalAmountPaid = 0.0;
    double historicalOutstanding = 0.0;
    int historicalInvoicesCount = 0;
    double tableTotalNet = 0.0;
    double tableTotalPaid = 0.0;
    double tableTotalBalance = 0.0;

    for (final o in periodOrders) {
      historicalAmountPaid += o.paidAmount;
      if (!o.isCancelled) {
        historicalOutstanding += o.remainingAmount;
        if (o.paymentStatus != PaymentStatus.refunded) {
          historicalTotalSales += o.netTotal;
          historicalInvoicesCount += 1;
        }
      }

      if (normalizedSearch.isNotEmpty) {
        final matchesSearch = o.invoiceNumber.toLowerCase().contains(normalizedSearch) ||
            o.customerName.toLowerCase().contains(normalizedSearch) ||
            o.customerPhone.contains(normalizedSearch);
        if (!matchesSearch) continue;
      }

      if (_statusFilter == 'Paid' && (o.paymentStatus != PaymentStatus.paid || o.isCancelled)) continue;
      if (_statusFilter == 'Partially Paid' && (o.paymentStatus != PaymentStatus.partiallyPaid || o.isCancelled)) continue;
      if (_statusFilter == 'Unpaid' && (o.paymentStatus != PaymentStatus.pending || o.isCancelled)) continue;
      if (_statusFilter == 'Refund Pending' && (o.paymentStatus != PaymentStatus.refundPending && o.pendingRefundAmount <= 0)) continue;
      if (_statusFilter == 'Cancelled' && !o.isCancelled) continue;

      tableOrders.add(o);
      tableTotalPaid += o.paidAmount;
      if (!o.isCancelled) {
        tableTotalBalance += o.remainingAmount;
        if (o.paymentStatus != PaymentStatus.refunded) {
          tableTotalNet += o.netTotal;
        }
      }
    }

    final totalPages = tableOrders.isEmpty
        ? 1
        : (tableOrders.length + _rowsPerPage - 1) ~/ _rowsPerPage;
    final currentPage = _currentPage.clamp(0, totalPages - 1);
    final startIndex = tableOrders.isEmpty ? 0 : currentPage * _rowsPerPage;
    final endIndex = tableOrders.isEmpty
        ? 0
        : (startIndex + _rowsPerPage).clamp(0, tableOrders.length);
    final pagedOrders = tableOrders.sublist(startIndex, endIndex);

    final periodTitle = _getPeriodDisplayTitle();
    final statusFilterOptions = ['All', 'Paid', 'Partially Paid', 'Unpaid', 'Refund Pending', 'Cancelled'];

    return SingleChildScrollView(
      padding: EdgeInsets.all(isMobile ? AppSpacing.md : AppSpacing.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Screen Header
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.md,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Sales & Invoices',
                    style: TextStyle(
                      fontSize: isMobile ? 20 : 25,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryText,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Revenue summary and order history',
                    style: TextStyle(color: AppColors.secondaryText, fontSize: isMobile ? 12 : 13),
                  ),
                ],
              ),
              if (widget.onOpenNewSale != null)
                ElevatedButton.icon(
                  onPressed: widget.onOpenNewSale,
                  icon: const Icon(Icons.add_shopping_cart_rounded, size: 18),
                  label: const Text('New Sale / POS'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.buttonNavy,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),

          // =========================================================================
          // 1. SALES SUMMARY CARDS (Top 3 Prominent Cards)
          // =========================================================================
          Text(
            'CURRENT SALES PERIODS',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: AppColors.mutedText,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          LayoutBuilder(
            builder: (context, constraints) {
              final cardWidth = isMobile ? constraints.maxWidth : (constraints.maxWidth - (AppSpacing.md * 2)) / 3;

              return Wrap(
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.md,
                children: [
                  // Card 1: Today's Sales
                  _buildSummaryCard(
                    title: "Today's Sales",
                    amount: RegionalFormatter.formatCurrency(appState.todaySales),
                    invoiceCountText: "${appState.todayOrdersCount} ${appState.todayOrdersCount == 1 ? 'invoice' : 'invoices'} today",
                    badgeText: 'Asia/Kolkata Today',
                    icon: Icons.today_rounded,
                    accentColor: const Color(0xFF0284C7),
                    width: cardWidth,
                  ),
                  // Card 2: This Week's Sales
                  _buildSummaryCard(
                    title: "This Week's Sales",
                    amount: RegionalFormatter.formatCurrency(appState.thisWeekSales),
                    invoiceCountText: "${appState.thisWeekOrdersCount} ${appState.thisWeekOrdersCount == 1 ? 'invoice' : 'invoices'} this week",
                    badgeText: 'Monday – Sunday',
                    icon: Icons.date_range_rounded,
                    accentColor: const Color(0xFF10B981),
                    width: cardWidth,
                  ),
                  // Card 3: This Month's Sales
                  _buildSummaryCard(
                    title: "This Month's Sales",
                    amount: RegionalFormatter.formatCurrency(appState.thisMonthSales),
                    invoiceCountText: "${appState.thisMonthOrdersCount} ${appState.thisMonthOrdersCount == 1 ? 'invoice' : 'invoices'} this month",
                    badgeText: KolkataTime.formatMonth(KolkataTime.now()),
                    icon: Icons.calendar_month_rounded,
                    accentColor: const Color(0xFF8B5CF6),
                    width: cardWidth,
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.xxl),

          // =========================================================================
          // 2. HISTORICAL PERIOD SELECTION & SUMMARY (Clearly distinct from current)
          // =========================================================================
          AppCard(
            backgroundColor: AppColors.surface,
            padding: EdgeInsets.all(isMobile ? AppSpacing.md : AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Historical Section Header
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: AppColors.accent.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Icon(Icons.history_rounded, size: 18, color: AppColors.accent),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Flexible(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: const [
                                Text(
                                  'HISTORICAL PERIOD AUDIT',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.accent,
                                    letterSpacing: 0.6,
                                  ),
                                ),
                                Text(
                                  'Select previous day, week, month or year to query archive ledger',
                                  style: TextStyle(fontSize: 11.5, color: AppColors.secondaryText),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      TextButton.icon(
                        onPressed: _resetToCurrentPeriod,
                        icon: const Icon(Icons.restore_rounded, size: 15),
                        label: const Text('Current Period', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                const Divider(color: AppColors.border),
                const SizedBox(height: AppSpacing.md),

                // Selector Mode Tabs & Date Navigator Bar
                Wrap(
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.sm,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    // Mode Selector (Day / Week / Month / Year)
                    SegmentedButton<HistoricalPeriodMode>(
                      segments: const [
                        ButtonSegment(value: HistoricalPeriodMode.day, label: Text('Day'), icon: Icon(Icons.view_day_outlined, size: 16)),
                        ButtonSegment(value: HistoricalPeriodMode.week, label: Text('Week'), icon: Icon(Icons.view_week_outlined, size: 16)),
                        ButtonSegment(value: HistoricalPeriodMode.month, label: Text('Month'), icon: Icon(Icons.calendar_view_month_outlined, size: 16)),
                        ButtonSegment(value: HistoricalPeriodMode.year, label: Text('Year'), icon: Icon(Icons.calendar_today_outlined, size: 16)),
                      ],
                      selected: {_periodMode},
                      onSelectionChanged: (newSelection) {
                        setState(() {
                          _periodMode = newSelection.first;
                          _currentPage = 0;
                        });
                      },
                      style: ButtonStyle(
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),

                    // Date Navigator (< [Period Display] >)
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.border),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.chevron_left_rounded, size: 20),
                            onPressed: () => _shiftPeriod(-1),
                            tooltip: 'Previous period',
                            visualDensity: VisualDensity.compact,
                          ),
                          InkWell(
                            onTap: _periodMode == HistoricalPeriodMode.day ? _pickCustomDate : null,
                            borderRadius: BorderRadius.circular(4),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              child: Row(
                                children: [
                                  Icon(
                                    _periodMode == HistoricalPeriodMode.day
                                        ? Icons.event_rounded
                                        : Icons.date_range_rounded,
                                    size: 16,
                                    color: AppColors.accent,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    periodTitle,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13.5,
                                      color: AppColors.primaryText,
                                    ),
                                  ),
                                  if (_periodMode == HistoricalPeriodMode.day) ...[
                                    const SizedBox(width: 4),
                                    const Icon(Icons.arrow_drop_down, size: 16, color: AppColors.secondaryText),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.chevron_right_rounded, size: 20),
                            onPressed: () => _shiftPeriod(1),
                            tooltip: 'Next period',
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),

                // Historical Period Summary Card (Distinct from Current Cards)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFCBD5E1), width: 1),
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.spaceAround,
                    runSpacing: AppSpacing.md,
                    spacing: AppSpacing.lg,
                    children: [
                      _buildHistoricalMetric(
                        label: 'HISTORICAL SALES',
                        value: RegionalFormatter.formatCurrency(historicalTotalSales),
                        color: AppColors.primaryText,
                        icon: Icons.payments_outlined,
                      ),
                      _buildHistoricalMetric(
                        label: 'VALID INVOICES',
                        value: '$historicalInvoicesCount',
                        color: AppColors.accent,
                        icon: Icons.receipt_long_outlined,
                      ),
                      _buildHistoricalMetric(
                        label: 'AMOUNT PAID',
                        value: RegionalFormatter.formatCurrency(historicalAmountPaid),
                        color: AppColors.success,
                        icon: Icons.check_circle_outline_rounded,
                      ),
                      _buildHistoricalMetric(
                        label: 'BALANCE DUE',
                        value: RegionalFormatter.formatCurrency(historicalOutstanding),
                        color: historicalOutstanding > 0 ? const Color(0xFFD97706) : AppColors.secondaryText,
                        icon: Icons.pending_actions_rounded,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),

          // =========================================================================
          // 3. SPREADSHEET TABLE (NO Date Column)
          // =========================================================================
          AppCard(
            padding: EdgeInsets.all(isMobile ? AppSpacing.md : AppSpacing.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Table Title & Download PDF Button
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.md,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Sales Records — $periodTitle',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryText,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Select a record to view items and prescription details.',
                          style: const TextStyle(fontSize: 12, color: AppColors.secondaryText),
                        ),
                      ],
                    ),
                    ElevatedButton.icon(
                      onPressed: () {
                        showDialog(
                          context: context,
                          builder: (context) => PdfReportModal(
                            periodTitle: periodTitle,
                            orders: tableOrders,
                          ),
                        );
                      },
                      icon: const Icon(Icons.picture_as_pdf_rounded, size: 16),
                      label: const Text('Download PDF'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.accent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 10),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),

                // Table Filters Bar (Status chips & Search box)
                if (isMobile) ...[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: statusFilterOptions.map((st) {
                        final isSelected = _statusFilter == st;
                        return Padding(
                          padding: const EdgeInsets.only(right: AppSpacing.xs),
                          child: ChoiceChip(
                            label: Text(st),
                            selected: isSelected,
                            selectedColor: AppColors.accent,
                            labelStyle: TextStyle(
                              color: isSelected ? Colors.white : AppColors.primaryText,
                              fontSize: 11,
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                            ),
                            backgroundColor: AppColors.background,
                            onSelected: (val) {
                              if (val) {
                                setState(() {
                                  _statusFilter = st;
                                  _currentPage = 0;
                                });
                              }
                            },
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search invoice #, customer, mobile...',
                      prefixIcon: Icon(Icons.search, size: 18),
                      contentPadding: EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                    ),
                    onChanged: (val) => setState(() {
                      _searchQuery = val;
                      _currentPage = 0;
                    }),
                  ),
                ] else
                  Row(
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: AppSpacing.xs,
                          runSpacing: AppSpacing.xs,
                          children: statusFilterOptions.map((st) {
                            final isSelected = _statusFilter == st;
                            return ChoiceChip(
                              label: Text(st),
                              selected: isSelected,
                              selectedColor: AppColors.accent,
                              labelStyle: TextStyle(
                                color: isSelected ? Colors.white : AppColors.primaryText,
                                fontSize: 12,
                                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                              ),
                              backgroundColor: AppColors.background,
                              onSelected: (val) {
                                if (val) {
                                  setState(() {
                                    _statusFilter = st;
                                    _currentPage = 0;
                                  });
                                }
                              },
                            );
                          }).toList(),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      SizedBox(
                        width: 270,
                        child: TextField(
                          decoration: const InputDecoration(
                            hintText: 'Search invoice #, customer, mobile...',
                            prefixIcon: Icon(Icons.search, size: 18),
                            isDense: true,
                          ),
                          onChanged: (val) => setState(() {
                            _searchQuery = val;
                            _currentPage = 0;
                          }),
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: AppSpacing.lg),

                // Spreadsheet Records Table (STRICTLY NO DATE COLUMN)
                if (tableOrders.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 40),
                    child: Center(
                      child: Column(
                        children: [
                          const Icon(Icons.receipt_long_outlined, size: 48, color: AppColors.mutedText),
                          const SizedBox(height: AppSpacing.md),
                          Text(
                            'No sales records found for $periodTitle',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.primaryText),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          const Text(
                            'Sales recorded in POS will automatically display in this ledger.',
                            style: TextStyle(color: AppColors.secondaryText, fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 1120),
                      child: Table(
                        columnWidths: const {
                          0: FlexColumnWidth(1.2), // Invoice No.
                          1: FlexColumnWidth(1.6), // Customer Name
                          2: FlexColumnWidth(1.3), // Mobile
                          3: FlexColumnWidth(2.4), // Purchased Items
                          4: FlexColumnWidth(1.3), // Total Amount
                          5: FlexColumnWidth(1.3), // Amount Paid
                          6: FlexColumnWidth(1.3), // Balance Due
                          7: FlexColumnWidth(1.6), // Payment Status
                          8: FlexColumnWidth(2.0), // Actions
                        },
                        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                        children: [
                          // Table Header (STRICTLY NO DATE COLUMN)
                          TableRow(
                            decoration: const BoxDecoration(
                              color: Color(0xFFF8FAFC),
                              border: Border(
                                top: BorderSide(color: AppColors.border),
                                bottom: BorderSide(color: AppColors.border, width: 1.5),
                              ),
                            ),
                            children: [
                              _buildTableHeaderCell('INVOICE NO.'),
                              _buildTableHeaderCell('CUSTOMER NAME'),
                              _buildTableHeaderCell('MOBILE'),
                              _buildTableHeaderCell('PURCHASED ITEMS'),
                              _buildTableHeaderCell('TOTAL AMOUNT', align: TextAlign.right),
                              _buildTableHeaderCell('AMOUNT PAID', align: TextAlign.right),
                              _buildTableHeaderCell('BALANCE DUE', align: TextAlign.right),
                              _buildTableHeaderCell('STATUS', align: TextAlign.center),
                              _buildTableHeaderCell('ACTIONS', align: TextAlign.center),
                            ],
                          ),
                          // Table Data Rows
                          ...pagedOrders.map((o) {
                            final isCancelled = o.isCancelled;
                            final itemsSummary = o.items.isNotEmpty
                                ? o.items.map((i) => i.title).join(', ')
                                : [o.frameName, o.lensName].where((s) => s.isNotEmpty).join(' + ');

                            Widget statusWidget;
                            if (isCancelled) {
                              statusWidget = Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                decoration: BoxDecoration(
                                  color: AppColors.error.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: AppColors.error),
                                ),
                                child: const Text(
                                  'CANCELLED',
                                  style: TextStyle(color: AppColors.error, fontWeight: FontWeight.bold, fontSize: 10),
                                  textAlign: TextAlign.center,
                                ),
                              );
                            } else if (o.paymentStatus == PaymentStatus.paid) {
                              statusWidget = StatusBadge.paid();
                            } else if (o.paymentStatus == PaymentStatus.partiallyPaid) {
                              statusWidget = StatusBadge.partial();
                            } else if (o.paymentStatus == PaymentStatus.refundPending || o.pendingRefundAmount > 0) {
                              statusWidget = const StatusBadge(label: 'REFUND PENDING', color: Color(0xFFF59E0B), icon: Icons.hourglass_top_rounded);
                            } else {
                              statusWidget = const StatusBadge(label: 'UNPAID', color: AppColors.danger, icon: Icons.error_outline_rounded);
                            }

                            return TableRow(
                              decoration: BoxDecoration(
                                color: isCancelled ? AppColors.error.withValues(alpha: 0.03) : Colors.transparent,
                                border: const Border(bottom: BorderSide(color: AppColors.border, width: 0.8)),
                              ),
                              children: [
                                // 1. Invoice No.
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                                  child: InkWell(
                                    onTap: () {
                                      showDialog(context: context, builder: (_) => OrderDetailsModal(order: o));
                                    },
                                    child: Text(
                                      o.invoiceNumber,
                                      style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.accent, fontSize: 13),
                                    ),
                                  ),
                                ),
                                // 2. Customer Name
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                                  child: Text(
                                    o.customerName,
                                    style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.primaryText, fontSize: 13),
                                  ),
                                ),
                                // 3. Mobile
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                                  child: Text(
                                    o.customerPhone,
                                    style: const TextStyle(color: AppColors.secondaryText, fontSize: 12),
                                  ),
                                ),
                                // 4. Purchased Items
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                                  child: Text(
                                    itemsSummary.isEmpty ? 'General Order' : itemsSummary,
                                    style: const TextStyle(fontSize: 12, color: AppColors.primaryText),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                // 5. Total Amount
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                                  child: Text(
                                    RegionalFormatter.formatCurrency(o.netTotal),
                                    style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primaryText, fontSize: 13),
                                    textAlign: TextAlign.right,
                                  ),
                                ),
                                // 6. Amount Paid
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                                  child: Text(
                                    RegionalFormatter.formatCurrency(o.paidAmount),
                                    style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.success, fontSize: 13),
                                    textAlign: TextAlign.right,
                                  ),
                                ),
                                // 7. Balance Due
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                                  child: Text(
                                    RegionalFormatter.formatCurrency(o.remainingAmount),
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: o.remainingAmount > 0 ? const Color(0xFFD97706) : AppColors.secondaryText,
                                      fontSize: 13,
                                    ),
                                    textAlign: TextAlign.right,
                                  ),
                                ),
                                // 8. Payment Status
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                                  child: Center(child: statusWidget),
                                ),
                                // 9. Actions (Manage, PDF, WhatsApp)
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        icon: const Icon(Icons.info_outline_rounded, size: 18),
                                        tooltip: 'View Details & Date',
                                        onPressed: () {
                                          showDialog(context: context, builder: (_) => OrderDetailsModal(order: o));
                                        },
                                        visualDensity: VisualDensity.compact,
                                        padding: const EdgeInsets.all(4),
                                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.picture_as_pdf_outlined, size: 18, color: AppColors.accent),
                                        tooltip: 'Invoice PDF',
                                        onPressed: () {
                                          showDialog(context: context, builder: (_) => PdfInvoiceModal(order: o));
                                        },
                                        visualDensity: VisualDensity.compact,
                                        padding: const EdgeInsets.all(4),
                                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18, color: Color(0xFF25D366)),
                                        tooltip: 'WhatsApp Receipt',
                                        onPressed: () {
                                          showDialog(context: context, builder: (_) => WhatsAppShareModal(order: o));
                                        },
                                        visualDensity: VisualDensity.compact,
                                        padding: const EdgeInsets.all(4),
                                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            );
                          }),
                          // Table Footer Summary Row
                          TableRow(
                            decoration: const BoxDecoration(
                              color: Color(0xFFF1F5F9),
                              border: Border(
                                top: BorderSide(color: AppColors.border, width: 1.5),
                                bottom: BorderSide(color: AppColors.border),
                              ),
                            ),
                            children: [
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                                child: Text(
                                  'TOTAL (${tableOrders.length} records)',
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: AppColors.primaryText),
                                ),
                              ),
                              const SizedBox(),
                              const SizedBox(),
                              const SizedBox(),
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                                child: Text(
                                  RegionalFormatter.formatCurrency(tableTotalNet),
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: AppColors.primaryText),
                                  textAlign: TextAlign.right,
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                                child: Text(
                                  RegionalFormatter.formatCurrency(tableTotalPaid),
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: AppColors.success),
                                  textAlign: TextAlign.right,
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                                child: Text(
                                  RegionalFormatter.formatCurrency(tableTotalBalance),
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: Color(0xFFD97706)),
                                  textAlign: TextAlign.right,
                                ),
                              ),
                              const SizedBox(),
                              const SizedBox(),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                if (tableOrders.length > _rowsPerPage)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.md),
                    child: SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: AppSpacing.md,
                        runSpacing: AppSpacing.sm,
                        children: [
                          Text(
                            'Showing ${startIndex + 1}–$endIndex of ${tableOrders.length} records',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.secondaryText,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              OutlinedButton.icon(
                                onPressed: currentPage > 0
                                    ? () => setState(() => _currentPage = currentPage - 1)
                                    : null,
                                icon: const Icon(Icons.chevron_left_rounded, size: 18),
                                label: const Text('Previous', style: TextStyle(fontSize: 12)),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                                child: Text(
                                  'Page ${currentPage + 1} of $totalPages',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.primaryText,
                                  ),
                                ),
                              ),
                              OutlinedButton.icon(
                                onPressed: currentPage < totalPages - 1
                                    ? () => setState(() => _currentPage = currentPage + 1)
                                    : null,
                                icon: const Icon(Icons.chevron_right_rounded, size: 18),
                                label: const Text('Next', style: TextStyle(fontSize: 12)),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryCard({
    required String title,
    required String amount,
    required String invoiceCountText,
    required String badgeText,
    required IconData icon,
    required Color accentColor,
    required double width,
  }) {
    return Container(
      width: width,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  title.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColors.secondaryText,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 12, color: accentColor),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          badgeText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: accentColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              amount,
              maxLines: 1,
              softWrap: false,
              style: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.bold,
                color: AppColors.primaryText,
                letterSpacing: -0.5,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            invoiceCountText,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: AppColors.secondaryText,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoricalMetric({
    required String label,
    required String value,
    required Color color,
    required IconData icon,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircleAvatar(
          radius: 16,
          backgroundColor: color.withValues(alpha: 0.1),
          child: Icon(icon, size: 16, color: color),
        ),
        const SizedBox(width: AppSpacing.sm),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.mutedText, letterSpacing: 0.5),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildTableHeaderCell(String title, {TextAlign align = TextAlign.left}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: AppColors.mutedText,
          letterSpacing: 0.5,
        ),
        textAlign: align,
      ),
    );
  }
}
