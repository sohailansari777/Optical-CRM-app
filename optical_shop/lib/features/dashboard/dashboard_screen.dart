import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../providers/app_state_provider.dart';
import '../../data/models/order_model.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/kolkata_time.dart';
import '../../core/utils/regional_formatter.dart';
import '../../widgets/app_card.dart';
import '../../widgets/status_badge.dart';
import '../../core/widgets/shop_logo_view.dart';
import '../invoices/order_details_modal.dart';
import '../invoices/pdf_invoice_modal.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  final VoidCallback onOpenNewSale;
  final ValueChanged<String> onNavigate;

  const DashboardScreen({
    super.key,
    required this.onOpenNewSale,
    required this.onNavigate,
  });

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  static const int _istOffsetMs =
      5 * Duration.millisecondsPerHour + 30 * Duration.millisecondsPerMinute;

  String _selectedChartFilter = 'Weekly';
  String _selectedChartMetric = 'Revenue';
  String _dateFilter = 'All Time';

  List<OrderModel> _getFilteredOrders(List<OrderModel> orders) {
    if (_dateFilter == 'All Time') return orders;

    final nowK = KolkataTime.now();
    late final DateTime startIst;
    late final DateTime endIst;

    switch (_dateFilter) {
      case 'Today':
        startIst = DateTime.utc(nowK.year, nowK.month, nowK.day);
        endIst = startIst.add(const Duration(days: 1));
        break;
      case 'This Week':
        final cutoffMs =
            DateTime.now().subtract(const Duration(days: 7)).millisecondsSinceEpoch;
        return orders
            .where((o) => o.orderDate.millisecondsSinceEpoch > cutoffMs)
            .toList();
      case 'This Month':
        startIst = DateTime.utc(nowK.year, nowK.month, 1);
        endIst = DateTime.utc(nowK.year, nowK.month + 1, 1);
        break;
      default:
        return orders;
    }

    final startMs = startIst.millisecondsSinceEpoch - _istOffsetMs;
    final endMs = endIst.millisecondsSinceEpoch - _istOffsetMs;
    return orders.where((o) {
      final ms = o.orderDate.millisecondsSinceEpoch;
      return ms >= startMs && ms < endMs;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final appState = ref.watch(appStateProvider);
    final shop = appState.shopProfile;
    final user = appState.currentUser;
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 768;

    final todaySalesCount = appState.todayOrdersCount;

    return SingleChildScrollView(
      padding: EdgeInsets.all(isMobile ? AppSpacing.lg : AppSpacing.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Banner Welcome Header
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.md,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const ShopLogoView(width: 48, height: 36, fit: BoxFit.contain),
                  const SizedBox(width: AppSpacing.md),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user.name.isEmpty ? 'Dashboard' : 'Welcome back, ${user.name}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: isMobile ? 22 : 26,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryText,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          shop.shopName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: AppColors.secondaryText, fontSize: isMobile ? 12 : 13.5),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              ElevatedButton.icon(
                onPressed: widget.onOpenNewSale,
                icon: const Icon(Icons.add_shopping_cart_rounded, size: 18),
                label: const Text('Create Sale / POS'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xxl),

          // 4 Main Revenue Overview Cards
          if (isMobile) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: const [
                Flexible(
                  child: Text(
                    'REVENUE METRICS',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.mutedText, letterSpacing: 0.8),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                SizedBox(width: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.swipe_left_rounded, size: 14, color: AppColors.accent),
                    SizedBox(width: 4),
                    Text(
                      'Swipe →',
                      style: TextStyle(fontSize: 11, color: AppColors.accent, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            SizedBox(
              height: 154,
              child: ListView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                children: [
                  _buildKpiCard(
                    title: "Today's Sales",
                    value: RegionalFormatter.formatCurrency(appState.todaySales),
                    subtitle: "$todaySalesCount ${todaySalesCount == 1 ? 'Sale' : 'Sales'} today",
                    icon: Icons.today_rounded,
                    accentColor: AppColors.accent,
                    cardWidth: 260,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  _buildKpiCard(
                    title: "This Week's Sales",
                    value: RegionalFormatter.formatCurrency(appState.thisWeekSales),
                    subtitle: "${appState.thisWeekOrdersCount} ${appState.thisWeekOrdersCount == 1 ? 'Sale' : 'Sales'} this week",
                    icon: Icons.date_range_rounded,
                    accentColor: AppColors.info,
                    cardWidth: 260,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  _buildKpiCard(
                    title: "This Month's Sales",
                    value: RegionalFormatter.formatCurrency(appState.thisMonthSales),
                    subtitle: "${appState.thisMonthOrdersCount} ${appState.thisMonthOrdersCount == 1 ? 'Order' : 'Orders'} this month",
                    icon: Icons.calendar_month_rounded,
                    accentColor: const Color(0xFF8B5CF6),
                    cardWidth: 260,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  _buildKpiCard(
                    title: "Pending Payments",
                    value: RegionalFormatter.formatCurrency(appState.pendingPayments),
                    subtitle: "${appState.orders.where((o) => o.remainingAmount > 0).length} Orders unpaid",
                    icon: Icons.account_balance_wallet_rounded,
                    accentColor: AppColors.warning,
                    cardWidth: 260,
                  ),
                ],
              ),
            ),
          ] else
            LayoutBuilder(
              builder: (context, constraints) {
                final double width = (constraints.maxWidth - 36) / 4;

                return Wrap(
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.md,
                  children: [
                    _buildKpiCard(
                      title: "Today's Sales",
                      value: RegionalFormatter.formatCurrency(appState.todaySales),
                      subtitle: "$todaySalesCount ${todaySalesCount == 1 ? 'Sale' : 'Sales'} today",
                      icon: Icons.today_rounded,
                      accentColor: AppColors.accent,
                      cardWidth: width,
                    ),
                    _buildKpiCard(
                      title: "This Week's Sales",
                      value: RegionalFormatter.formatCurrency(appState.thisWeekSales),
                      subtitle: "${appState.thisWeekOrdersCount} ${appState.thisWeekOrdersCount == 1 ? 'Sale' : 'Sales'} this week",
                      icon: Icons.date_range_rounded,
                      accentColor: AppColors.info,
                      cardWidth: width,
                    ),
                    _buildKpiCard(
                      title: "This Month's Sales",
                      value: RegionalFormatter.formatCurrency(appState.thisMonthSales),
                      subtitle: "${appState.thisMonthOrdersCount} ${appState.thisMonthOrdersCount == 1 ? 'Order' : 'Orders'} this month",
                      icon: Icons.calendar_month_rounded,
                      accentColor: const Color(0xFF8B5CF6),
                      cardWidth: width,
                    ),
                    _buildKpiCard(
                      title: "Pending Payments",
                      value: RegionalFormatter.formatCurrency(appState.pendingPayments),
                      subtitle: "${appState.orders.where((o) => o.remainingAmount > 0).length} Orders unpaid",
                      icon: Icons.account_balance_wallet_rounded,
                      accentColor: AppColors.warning,
                      cardWidth: width,
                    ),
                  ],
                );
              },
            ),
          const SizedBox(height: AppSpacing.xxl),

          // 9 Clearly Labelled Financial Metrics & Cash Reconciliation
          _buildFinancialReconciliationSection(appState, isMobile),
          const SizedBox(height: AppSpacing.xxl),

          // Analytics Section: Revenue Chart & Secondary Metrics
          if (isMobile) ...[
            _buildChartCard(context),
            const SizedBox(height: AppSpacing.lg),
            _buildMiniTilesColumn(appState),
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: _buildChartCard(context)),
                const SizedBox(width: AppSpacing.xl),
                Expanded(flex: 2, child: _buildMiniTilesColumn(appState)),
              ],
            ),
          const SizedBox(height: AppSpacing.xxl),

          // Recent Orders Table Section
          AppCard(
            padding: EdgeInsets.all(isMobile ? AppSpacing.lg : AppSpacing.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    children: [
                      const Text(
                        'Sales Records — Recent Activity',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.primaryText),
                      ),
                      TextButton(
                        onPressed: () => widget.onNavigate('sales'),
                        child: const Text('View All Records →', style: TextStyle(fontSize: 12, color: AppColors.accent)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                if (appState.orders.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxl),
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: const [
                          Icon(Icons.receipt_long_outlined, size: 44, color: AppColors.mutedText),
                          SizedBox(height: AppSpacing.md),
                          Text('No sales recorded yet', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.primaryText)),
                          SizedBox(height: AppSpacing.xs),
                          Text('Complete sales in POS to view recent invoices and revenue records.', style: TextStyle(color: AppColors.secondaryText, fontSize: 13)),
                        ],
                      ),
                    ),
                  )
                else
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 700),
                      child: Table(
                        columnWidths: const {
                          0: FlexColumnWidth(1.2), // INVOICE NO.
                          1: FlexColumnWidth(1.6), // CUSTOMER
                          2: FlexColumnWidth(2.4), // PURCHASED ITEMS
                          3: FlexColumnWidth(1.2), // TOTAL
                          4: FlexColumnWidth(1.1), // STATUS
                          5: FlexColumnWidth(1.4), // ACTION
                        },
                        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                        children: [
                          TableRow(
                            decoration: const BoxDecoration(
                              border: Border(bottom: BorderSide(color: AppColors.border, width: 1.5)),
                            ),
                            children: ['INVOICE NO.', 'CUSTOMER', 'PURCHASED ITEMS', 'TOTAL', 'STATUS', 'ACTION'].map((h) {
                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm, horizontal: 6),
                                child: Text(
                                  h,
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: AppColors.mutedText),
                                  textAlign: h == 'TOTAL' ? TextAlign.right : (h == 'STATUS' || h == 'ACTION' ? TextAlign.center : TextAlign.left),
                                ),
                              );
                            }).toList(),
                          ),
                          ...appState.orders.take(10).map((o) {
                            final itemsSummary = o.items.isNotEmpty
                                ? o.items.map((i) => i.title).join(', ')
                                : [o.frameName, o.lensName].where((s) => s.isNotEmpty).join(' + ');

                            return TableRow(
                              decoration: const BoxDecoration(
                                border: Border(bottom: BorderSide(color: AppColors.border)),
                              ),
                              children: [
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.md, horizontal: 6),
                                  child: InkWell(
                                    onTap: () => showDialog(context: context, builder: (_) => OrderDetailsModal(order: o)),
                                    child: Text(o.invoiceNumber, style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.accent)),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.md, horizontal: 6),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(o.customerName, style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.primaryText)),
                                      Text(o.customerPhone, style: const TextStyle(fontSize: 11, color: AppColors.secondaryText)),
                                    ],
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.md, horizontal: 6),
                                  child: Text(
                                    itemsSummary.isEmpty ? 'General Sale' : itemsSummary,
                                    style: const TextStyle(fontSize: 12, color: AppColors.primaryText),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.md, horizontal: 6),
                                  child: Text(
                                    RegionalFormatter.formatCurrency(o.netTotal),
                                    style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primaryText),
                                    textAlign: TextAlign.right,
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.md, horizontal: 6),
                                  child: Center(
                                    child: o.paymentStatus == PaymentStatus.paid ? StatusBadge.paid() : StatusBadge.partial(),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.md, horizontal: 6),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      IconButton(
                                        icon: const Icon(Icons.info_outline_rounded, size: 16),
                                        tooltip: 'View Details & Date',
                                        onPressed: () => showDialog(context: context, builder: (_) => OrderDetailsModal(order: o)),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.picture_as_pdf_outlined, size: 16, color: AppColors.accent),
                                        tooltip: 'Invoice PDF',
                                        onPressed: () => showDialog(context: context, builder: (_) => PdfInvoiceModal(order: o)),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            );
                          }),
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

  Widget _buildChartCard(BuildContext context) {
    final appState = ref.watch(appStateProvider);
    final isCustomersMetric = _selectedChartMetric == 'Customers';
    final isNarrowChart = MediaQuery.of(context).size.width < 520;
    final nowK = KolkataTime.now();

    final barValues = List<double>.filled(7, 0.0);
    final labels = List<String>.filled(7, '');

    if (_selectedChartFilter == 'Weekly') {
      const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      final todayStartIst = DateTime.utc(nowK.year, nowK.month, nowK.day);
      final windowStartIst = todayStartIst.subtract(const Duration(days: 6));
      final windowStartMs = windowStartIst.millisecondsSinceEpoch - _istOffsetMs;
      final windowEndMs =
          todayStartIst.add(const Duration(days: 1)).millisecondsSinceEpoch - _istOffsetMs;

      for (int i = 0; i < 7; i++) {
        final day = windowStartIst.add(Duration(days: i));
        labels[i] = weekdays[day.weekday - 1];
      }

      if (isCustomersMetric) {
        for (final c in appState.customers) {
          final ms = c.createdAt.millisecondsSinceEpoch;
          if (ms < windowStartMs || ms >= windowEndMs) continue;
          final idx = (ms - windowStartMs) ~/ Duration.millisecondsPerDay;
          if (idx >= 0 && idx < 7) {
            barValues[idx] += 1.0;
          }
        }
      } else {
        for (final o in appState.orders) {
          final ms = o.orderDate.millisecondsSinceEpoch;
          if (ms < windowStartMs || ms >= windowEndMs) continue;
          final idx = (ms - windowStartMs) ~/ Duration.millisecondsPerDay;
          if (idx >= 0 && idx < 7) {
            final net = (o.paidAmount - o.refundedAmount).clamp(0.0, double.infinity);
            barValues[idx] += net;
          }
        }
      }
    } else {
      const monthNames = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
      final bucketByMonthKey = <int, int>{};
      final startMonth = DateTime.utc(nowK.year, nowK.month - 6, 1);
      final endMonth = DateTime.utc(nowK.year, nowK.month + 1, 1);
      final startMs = startMonth.millisecondsSinceEpoch - _istOffsetMs;
      final endMs = endMonth.millisecondsSinceEpoch - _istOffsetMs;

      for (int i = 0; i < 7; i++) {
        final mDate = DateTime.utc(nowK.year, nowK.month - 6 + i, 1);
        labels[i] = monthNames[mDate.month - 1];
        bucketByMonthKey[mDate.year * 12 + mDate.month] = i;
      }

      if (isCustomersMetric) {
        for (final c in appState.customers) {
          final ms = c.createdAt.millisecondsSinceEpoch;
          if (ms < startMs || ms >= endMs) continue;
          final k = KolkataTime.toKolkata(c.createdAt);
          final idx = bucketByMonthKey[k.year * 12 + k.month];
          if (idx != null) {
            barValues[idx] += 1.0;
          }
        }
      } else {
        for (final o in appState.orders) {
          final ms = o.orderDate.millisecondsSinceEpoch;
          if (ms < startMs || ms >= endMs) continue;
          final k = KolkataTime.toKolkata(o.orderDate);
          final idx = bucketByMonthKey[k.year * 12 + k.month];
          if (idx != null) {
            final net = (o.paidAmount - o.refundedAmount).clamp(0.0, double.infinity);
            barValues[idx] += net;
          }
        }
      }
    }

    final double maxVal = barValues.fold(0.0, (m, v) => v > m ? v : m);
    final double windowSum = barValues.fold(0.0, (s, v) => s + v);
    final bool hasData = maxVal > 0;
    final axisScale = RegionalFormatter.computeNiceAxisScale(maxVal);
    final periodSummaryText = isCustomersMetric
        ? '${RegionalFormatter.formatCount(appState.customers.length)} total'
        : '${RegionalFormatter.formatCompactAxisCurrency(windowSum)} (${_selectedChartFilter == 'Weekly' ? '7d' : '7m'})';

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    isCustomersMetric ? 'Customer Growth' : 'Revenue Analytics',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.primaryText),
                  ),
                  Text(
                    isCustomersMetric
                        ? 'Bucketed registrations • $periodSummaryText'
                        : 'Net collections trend • $periodSummaryText',
                    style: const TextStyle(fontSize: 11.5, color: AppColors.secondaryText),
                  ),
                ],
              ),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceInput,
                      borderRadius: AppSpacing.borderRadiusSm,
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: ['Revenue', 'Customers'].map((metric) {
                        final selected = _selectedChartMetric == metric;
                        return InkWell(
                          onTap: () {
                            if (!selected) setState(() => _selectedChartMetric = metric);
                          },
                          borderRadius: AppSpacing.borderRadiusSm,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: selected ? AppColors.accent : Colors.transparent,
                              borderRadius: AppSpacing.borderRadiusSm,
                            ),
                            child: Text(
                              metric,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: selected ? Colors.white : AppColors.secondaryText,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceInput,
                      borderRadius: AppSpacing.borderRadiusSm,
                      border: Border.all(color: AppColors.border),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _selectedChartFilter,
                        dropdownColor: AppColors.surfaceElevated,
                        style: const TextStyle(fontSize: 11, color: AppColors.primaryText),
                        items: ['Weekly', 'Monthly']
                            .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                            .toList(),
                        onChanged: (val) {
                          if (val != null) setState(() => _selectedChartFilter = val);
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          if (!hasData)
            Container(
              height: 210,
              alignment: Alignment.center,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.bar_chart_rounded, size: 42, color: AppColors.mutedText),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    isCustomersMetric ? 'No customer registrations in this window' : 'No sales recorded yet',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.primaryText),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    isCustomersMetric
                        ? 'Switch period or add customers to view growth trends.'
                        : 'Revenue trends will appear here once sales are recorded.',
                    style: const TextStyle(fontSize: 12, color: AppColors.secondaryText),
                  ),
                ],
              ),
            )
          else
            SizedBox(
              height: 210,
              child: BarChart(
                BarChartData(
                  alignment: BarChartAlignment.spaceAround,
                  minY: 0,
                  maxY: axisScale.maxY,
                  barTouchData: BarTouchData(
                    enabled: true,
                    touchTooltipData: BarTouchTooltipData(
                      fitInsideHorizontally: true,
                      fitInsideVertically: true,
                      getTooltipColor: (_) => AppColors.primaryText,
                      getTooltipItem: (group, groupIndex, rod, rodIndex) {
                        final label = (groupIndex >= 0 && groupIndex < labels.length)
                            ? labels[groupIndex]
                            : '';
                        final formattedVal = isCustomersMetric
                            ? '${RegionalFormatter.formatCount(rod.toY.round())} customers'
                            : RegionalFormatter.formatCurrencyCompact(rod.toY);
                        return BarTooltipItem(
                          '$label\n$formattedVal',
                          const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 11.5,
                          ),
                        );
                      },
                    ),
                  ),
                  titlesData: FlTitlesData(
                    show: true,
                    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: isCustomersMetric
                            ? (isNarrowChart ? 42 : 48)
                            : (isNarrowChart ? 48 : 58),
                        interval: axisScale.interval,
                        minIncluded: true,
                        maxIncluded: true,
                        getTitlesWidget: (val, meta) {
                          final formatted = isCustomersMetric
                              ? RegionalFormatter.formatCompactCount(val)
                              : RegionalFormatter.formatCompactAxisCurrency(val);
                          return SideTitleWidget(
                            meta: meta,
                            space: 6,
                            child: Text(
                              formatted,
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.clip,
                              style: TextStyle(
                                color: AppColors.secondaryText,
                                fontSize: isNarrowChart ? 9.5 : 10.5,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 28,
                        getTitlesWidget: (val, meta) {
                          final idx = val.toInt();
                          final title = idx >= 0 && idx < labels.length ? labels[idx] : '';
                          return SideTitleWidget(
                            meta: meta,
                            space: 8,
                            child: Text(
                              title,
                              maxLines: 1,
                              softWrap: false,
                              style: TextStyle(
                                color: AppColors.secondaryText,
                                fontSize: isNarrowChart ? 9.5 : 11,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: axisScale.interval,
                    getDrawingHorizontalLine: (_) => FlLine(
                      color: AppColors.border.withValues(alpha: 0.45),
                      strokeWidth: 1,
                      dashArray: [4, 4],
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  barGroups: List.generate(7, (i) {
                    final baseColor = isCustomersMetric
                        ? (i % 2 == 1 ? const Color(0xFF0284C7) : AppColors.info)
                        : (i % 2 == 1 ? AppColors.accentDark : AppColors.accent);
                    return _makeBarGroup(
                      i,
                      barValues[i],
                      baseColor,
                    );
                  }),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMiniTilesColumn(dynamic appState) {
    return Column(
      children: [
        _buildStatMiniTile('Total Customers', RegionalFormatter.formatCount(appState.customers.length as int), Icons.people_alt_rounded, AppColors.info),
        const SizedBox(height: AppSpacing.md),
        _buildStatMiniTile('Low Stock Products', RegionalFormatter.formatCount(appState.lowStockFramesCount as int), Icons.warning_amber_rounded, AppColors.warning,
            onTap: () => widget.onNavigate('frames')),
        const SizedBox(height: AppSpacing.md),
        _buildStatMiniTile('Active Marketing Campaigns', RegionalFormatter.formatCount(appState.campaigns.length as int), Icons.mark_email_read_rounded, AppColors.accent,
            onTap: () => widget.onNavigate('marketing')),
        const SizedBox(height: AppSpacing.md),
        _buildStatMiniTile('Total Orders Processed', RegionalFormatter.formatCount(appState.orders.length as int), Icons.receipt_long_rounded, const Color(0xFF8B5CF6)),
      ],
    );
  }

  Widget _buildKpiCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
    required double cardWidth,
  }) {
    return AppCard(
      width: cardWidth,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.mutedText, letterSpacing: 0.5),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.15),
                  borderRadius: AppSpacing.borderRadiusSm,
                ),
                child: Icon(icon, color: accentColor, size: 18),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              softWrap: false,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: AppColors.primaryText,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: accentColor),
          ),
        ],
      ),
    );
  }

  Widget _buildStatMiniTile(String label, String value, IconData icon, Color color, {VoidCallback? onTap}) {
    return AppCard(
      onTap: onTap,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpacing.sm + 2),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: AppSpacing.borderRadiusSm,
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: AppColors.secondaryText)),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    maxLines: 1,
                    softWrap: false,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryText,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (onTap != null) const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: AppColors.mutedText),
        ],
      ),
    );
  }

  BarChartGroupData _makeBarGroup(int x, double y, Color color) {
    return BarChartGroupData(
      x: x,
      barRods: [
        BarChartRodData(
          toY: y,
          color: color,
          width: 18,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
        ),
      ],
    );
  }

  Widget _buildFinancialReconciliationSection(dynamic appState, bool isMobile) {
    final List<OrderModel> orders = (appState.orders as List).cast<OrderModel>();
    final filtered = _getFilteredOrders(orders);

    double totalOrderVal = 0.0;
    double completedSalesVal = 0.0;
    int completedOrdersCount = 0;
    double paymentsReceivedVal = 0.0;
    double refundsPaidVal = 0.0;
    double pendingRefundsVal = 0.0;
    double outstandingBalanceVal = 0.0;
    int cancelledCount = 0;
    double cancelledTotalVal = 0.0;
    double actualLossVal = 0.0;
    double cogsVal = 0.0;
    bool hasCost = false;

    for (final o in filtered) {
      totalOrderVal += o.netTotal;
      paymentsReceivedVal += o.paidAmount;
      refundsPaidVal += o.refundedAmount;

      if (!o.isCancelled || o.paymentStatus == PaymentStatus.refundPending) {
        pendingRefundsVal += o.pendingRefundAmount;
      }

      if (o.isCancelled) {
        cancelledCount += 1;
        cancelledTotalVal += o.netTotal;
        final approvedLosses = o.losses
            .where((l) => l.isApproved && !l.isReversed)
            .fold(0.0, (lSum, l) => lSum + l.amount);
        final legacyLoss = o.cancellation?.actualLoss ?? 0.0;
        actualLossVal += approvedLosses > 0 ? approvedLosses : legacyLoss;
      } else {
        outstandingBalanceVal += o.remainingAmount;
        if (o.status == OrderStatus.delivered ||
            o.status == OrderStatus.completed ||
            o.deliveryStatus == DeliveryStatus.delivered) {
          completedSalesVal += o.netTotal;
          completedOrdersCount += 1;
        }
        final cost = o.costPrice ?? 0.0;
        if (cost > 0) {
          hasCost = true;
          cogsVal += cost;
        }
      }
    }

    final netCashCollectedVal = (paymentsReceivedVal - refundsPaidVal).clamp(0.0, double.infinity);
    final double? grossProfitVal = hasCost ? (completedSalesVal - cogsVal) : null;

    return AppCard(
      padding: EdgeInsets.all(isMobile ? AppSpacing.md : AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.sm,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text(
                    'Financial Breakdown & Revenue Reconciliation',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.primaryText),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Explicit revenue recognition, collected advances, refunds, and actual cancellation losses (Asia/Kolkata)',
                    style: TextStyle(fontSize: 12, color: AppColors.secondaryText),
                  ),
                ],
              ),
              Wrap(
                spacing: AppSpacing.xs,
                children: ['All Time', 'Today', 'This Week', 'This Month'].map((filter) {
                  final isSelected = _dateFilter == filter;
                  return ChoiceChip(
                    label: Text(
                      filter,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                        color: isSelected ? Colors.black : AppColors.primaryText,
                      ),
                    ),
                    selected: isSelected,
                    selectedColor: AppColors.accent,
                    backgroundColor: AppColors.surfaceElevated,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    visualDensity: VisualDensity.compact,
                    onSelected: (val) {
                      if (val) setState(() => _dateFilter = filter);
                    },
                  );
                }).toList(),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          LayoutBuilder(
            builder: (context, constraints) {
              final double itemWidth = isMobile ? constraints.maxWidth : (constraints.maxWidth - 32) / 3;

              return Wrap(
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.md,
                children: [
                  _buildFinancialMetricCell(
                    title: 'A. ORDER VALUE',
                    value: RegionalFormatter.formatCurrency(totalOrderVal),
                    subtitle: 'Total gross value across all generated orders',
                    icon: Icons.receipt_long_rounded,
                    accentColor: const Color(0xFF06B6D4),
                    cardWidth: itemWidth,
                  ),
                  _buildFinancialMetricCell(
                    title: 'B. PAYMENTS RECEIVED',
                    value: RegionalFormatter.formatCurrency(paymentsReceivedVal),
                    subtitle: 'Actual customer payments & advances collected',
                    icon: Icons.payments_rounded,
                    accentColor: const Color(0xFF10B981),
                    cardWidth: itemWidth,
                  ),
                  _buildFinancialMetricCell(
                    title: 'C. REFUNDS PAID',
                    value: RegionalFormatter.formatCurrency(refundsPaidVal),
                    subtitle: 'Actual refunds processed & paid to customers',
                    icon: Icons.assignment_return_rounded,
                    accentColor: const Color(0xFFF43F5E),
                    cardWidth: itemWidth,
                  ),
                  _buildFinancialMetricCell(
                    title: 'D. NET CASH COLLECTED',
                    value: RegionalFormatter.formatCurrency(netCashCollectedVal),
                    subtitle: 'Payments Received − Refunds Paid',
                    icon: Icons.account_balance_rounded,
                    accentColor: const Color(0xFF3B82F6),
                    cardWidth: itemWidth,
                  ),
                  _buildFinancialMetricCell(
                    title: 'E. COMPLETED SALES',
                    value: RegionalFormatter.formatCurrency(completedSalesVal),
                    subtitle: '${RegionalFormatter.formatCount(completedOrdersCount)} Delivered orders (counted once)',
                    icon: Icons.task_alt_rounded,
                    accentColor: const Color(0xFF10B981),
                    cardWidth: itemWidth,
                  ),
                  _buildFinancialMetricCell(
                    title: 'F. OUTSTANDING BALANCE',
                    value: RegionalFormatter.formatCurrency(outstandingBalanceVal),
                    subtitle: 'Remaining customer dues on active orders',
                    icon: Icons.pending_actions_rounded,
                    accentColor: const Color(0xFFF59E0B),
                    cardWidth: itemWidth,
                  ),
                  _buildFinancialMetricCell(
                    title: 'G. CANCELLED ORDERS',
                    value: '${RegionalFormatter.formatCount(cancelledCount)} (${RegionalFormatter.formatCurrencyCompact(cancelledTotalVal)})',
                    subtitle: 'Excluded from completed sales & cash balances',
                    icon: Icons.cancel_outlined,
                    accentColor: AppColors.mutedText,
                    cardWidth: itemWidth,
                  ),
                  _buildFinancialMetricCell(
                    title: 'H. ACTUAL LOSS',
                    value: RegionalFormatter.formatCurrency(actualLossVal),
                    subtitle: 'Approved unrecoverable cancellation expenses',
                    icon: Icons.trending_down_rounded,
                    accentColor: const Color(0xFFEF4444),
                    cardWidth: itemWidth,
                  ),
                  _buildFinancialMetricCell(
                    title: 'I. REFUNDS PENDING',
                    value: RegionalFormatter.formatCurrency(pendingRefundsVal),
                    subtitle: pendingRefundsVal > 0 ? 'Pending payout (not deducted from cash)' : 'No pending refunds',
                    icon: Icons.hourglass_top_rounded,
                    accentColor: const Color(0xFFF59E0B),
                    cardWidth: itemWidth,
                    isWarning: pendingRefundsVal > 0,
                  ),
                  _buildFinancialMetricCell(
                    title: 'J. ESTIMATED PROFIT',
                    value: grossProfitVal != null ? RegionalFormatter.formatCurrency(grossProfitVal) : 'Cost data unavailable',
                    subtitle: grossProfitVal != null ? 'Completed sales minus product cost' : 'Requires recorded product cost prices',
                    icon: Icons.auto_graph_rounded,
                    accentColor: const Color(0xFF10B981),
                    cardWidth: itemWidth,
                    isWarning: grossProfitVal == null,
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildFinancialMetricCell({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
    required double cardWidth,
    bool isWarning = false,
  }) {
    return Container(
      width: cardWidth,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppSpacing.borderRadiusMd,
        border: Border.all(color: AppColors.border.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.mutedText, letterSpacing: 0.4),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.12),
                  borderRadius: AppSpacing.borderRadiusSm,
                ),
                child: Icon(icon, color: accentColor, size: 16),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontSize: isWarning ? 14 : 18,
                fontWeight: FontWeight.bold,
                color: isWarning ? AppColors.warning : AppColors.primaryText,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, color: AppColors.secondaryText),
          ),
        ],
      ),
    );
  }
}
