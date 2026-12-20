import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/app_state_provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/regional_formatter.dart';
import '../../widgets/app_card.dart';

class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appState = ref.watch(appStateProvider);

    final grossSales = appState.orders.fold<double>(0.0, (sum, o) => sum + o.grossSubtotal);
    final totalDiscounts = appState.orders.fold<double>(0.0, (sum, o) => sum + o.discount);
    final totalTax = appState.orders.fold<double>(0.0, (sum, o) => sum + o.taxAmount);
    final netRevenue = grossSales - totalDiscounts;

    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 768;

    // Aggregate Frame sales from real order items
    final brandSalesCount = <String, int>{};
    final brandSalesRevenue = <String, double>{};
    for (var o in appState.orders) {
      for (var item in o.items) {
        if (item.category == 'Frame') {
          final brandName = item.title.split(' ').first;
          brandSalesCount[brandName] = (brandSalesCount[brandName] ?? 0) + 1;
          brandSalesRevenue[brandName] = (brandSalesRevenue[brandName] ?? 0) + item.price;
        }
      }
    }

    // Aggregate Lens sales from real order items
    final lensSalesCount = <String, int>{};
    final lensSalesRevenue = <String, double>{};
    for (var o in appState.orders) {
      for (var item in o.items) {
        if (item.category == 'Lens') {
          lensSalesCount[item.title] = (lensSalesCount[item.title] ?? 0) + 1;
          lensSalesRevenue[item.title] = (lensSalesRevenue[item.title] ?? 0) + item.price;
        }
      }
    }

    Widget topBrandsCard = AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Top Selling Frame Brands', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.primaryText)),
          const Divider(color: AppColors.border),
          if (brandSalesCount.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
              child: Center(
                child: Text('No frame sales recorded yet', style: TextStyle(color: AppColors.secondaryText, fontSize: 13)),
              ),
            )
          else
            ...brandSalesCount.entries.take(4).map((entry) {
              final revenue = brandSalesRevenue[entry.key] ?? 0.0;
              return _buildTopItemTile(
                '${entry.key} Eyewear',
                '${entry.value} Sold',
                RegionalFormatter.formatCurrency(revenue),
              );
            }),
        ],
      ),
    );

    Widget topLensesCard = AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Top Performing Lens Types', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.primaryText)),
          const Divider(color: AppColors.border),
          if (lensSalesCount.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
              child: Center(
                child: Text('No lens sales recorded yet', style: TextStyle(color: AppColors.secondaryText, fontSize: 13)),
              ),
            )
          else
            ...lensSalesCount.entries.take(4).map((entry) {
              final revenue = lensSalesRevenue[entry.key] ?? 0.0;
              return _buildTopItemTile(
                entry.key,
                '${entry.value} Sold',
                RegionalFormatter.formatCurrency(revenue),
              );
            }),
        ],
      ),
    );

    return SingleChildScrollView(
      padding: EdgeInsets.all(isMobile ? AppSpacing.lg : AppSpacing.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Text('Reports', style: TextStyle(fontSize: isMobile ? 20 : 24, fontWeight: FontWeight.bold, color: AppColors.primaryText)),
          const SizedBox(height: AppSpacing.xs),
          Text('Sales, tax, and customer performance', style: TextStyle(color: AppColors.secondaryText, fontSize: isMobile ? 12 : 13)),
          const SizedBox(height: AppSpacing.lg),

          // Financial Revenue Breakdown Card
          AppCard(
            backgroundColor: AppColors.surface,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('FINANCIAL REVENUE BREAKDOWN', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.accent, letterSpacing: 0.5)),
                const SizedBox(height: AppSpacing.md),
                if (isMobile)
                  Wrap(
                    spacing: AppSpacing.lg,
                    runSpacing: AppSpacing.md,
                    children: [
                      _buildReportMetric('GROSS SALES', RegionalFormatter.formatCurrency(grossSales), AppColors.primaryText),
                      _buildReportMetric('TOTAL DISCOUNTS', RegionalFormatter.formatCurrency(totalDiscounts), AppColors.warning),
                      _buildReportMetric('NET REVENUE', RegionalFormatter.formatCurrency(netRevenue), AppColors.accent),
                      _buildReportMetric('GST TAX (18%)', RegionalFormatter.formatCurrency(totalTax), AppColors.info),
                    ],
                  )
                else
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildReportMetric('GROSS SALES', RegionalFormatter.formatCurrency(grossSales), AppColors.primaryText),
                      const Text('—', style: TextStyle(fontSize: 20, color: AppColors.secondaryText)),
                      _buildReportMetric('TOTAL DISCOUNTS', RegionalFormatter.formatCurrency(totalDiscounts), AppColors.warning),
                      const Text('=', style: TextStyle(fontSize: 20, color: AppColors.secondaryText)),
                      _buildReportMetric('NET REVENUE', RegionalFormatter.formatCurrency(netRevenue), AppColors.accent),
                      const Text('+', style: TextStyle(fontSize: 20, color: AppColors.secondaryText)),
                      _buildReportMetric('GST TAX (18%)', RegionalFormatter.formatCurrency(totalTax), AppColors.info),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xxl),

          // Product Performance & Customer Insights
          if (isMobile) ...[
            topBrandsCard,
            const SizedBox(height: AppSpacing.lg),
            topLensesCard,
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: topBrandsCard),
                const SizedBox(width: AppSpacing.xl),
                Expanded(child: topLensesCard),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildReportMetric(String title, String val, Color valColor) {
    return Column(
      children: [
        Text(title, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.mutedText)),
        const SizedBox(height: 4),
        Text(val, style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: valColor)),
      ],
    );
  }

  Widget _buildTopItemTile(String name, String count, String totalVal) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.primaryText, fontSize: 13)),
              Text(count, style: const TextStyle(fontSize: 11, color: AppColors.secondaryText)),
            ],
          ),
          Text(totalVal, style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.accent, fontSize: 13)),
        ],
      ),
    );
  }
}
