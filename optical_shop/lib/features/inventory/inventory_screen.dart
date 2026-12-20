import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/app_state_provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../widgets/app_card.dart';

class InventoryScreen extends ConsumerWidget {
  const InventoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appState = ref.watch(appStateProvider);
    final logs = appState.stockLogs;
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 768;

    return Padding(
      padding: EdgeInsets.all(isMobile ? AppSpacing.lg : AppSpacing.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Text('Inventory & Stock Logs', style: TextStyle(fontSize: isMobile ? 20 : 24, fontWeight: FontWeight.bold, color: AppColors.primaryText)),
          const SizedBox(height: AppSpacing.xs),
          Text('Stock movements and manual adjustments', style: TextStyle(color: AppColors.secondaryText, fontSize: isMobile ? 12 : 13)),
          const SizedBox(height: AppSpacing.lg),

          // Inventory Summary Cards
          if (isMobile) ...[
            _buildSummaryCard(
              title: 'LOW STOCK ALERT PRODUCTS',
              value: '${appState.lowStockFramesCount}',
              subtitle: 'Action required for re-order',
              color: AppColors.warning,
              icon: Icons.warning_amber_rounded,
            ),
            const SizedBox(height: AppSpacing.md),
            _buildSummaryCard(
              title: 'TOTAL FRAMES IN STOCK',
              value: '${appState.frames.fold<int>(0, (sum, f) => sum + f.stockQuantity)} Units',
              subtitle: '${appState.frames.length} Frame SKUs',
              color: AppColors.accent,
              icon: Icons.remove_red_eye_rounded,
            ),
            const SizedBox(height: AppSpacing.md),
            _buildSummaryCard(
              title: 'LENS SECTIONS',
              value: '${appState.lensSections.length} Sections',
              subtitle: 'Configured lens categories',
              color: AppColors.info,
              icon: Icons.table_chart_rounded,
            ),
          ] else
            Row(
              children: [
                Expanded(
                  child: _buildSummaryCard(
                    title: 'LOW STOCK ALERT PRODUCTS',
                    value: '${appState.lowStockFramesCount}',
                    subtitle: 'Action required for re-order',
                    color: AppColors.warning,
                    icon: Icons.warning_amber_rounded,
                  ),
                ),
                const SizedBox(width: AppSpacing.lg),
                Expanded(
                  child: _buildSummaryCard(
                    title: 'TOTAL FRAMES IN STOCK',
                    value: '${appState.frames.fold<int>(0, (sum, f) => sum + f.stockQuantity)} Units',
                    subtitle: '${appState.frames.length} Frame SKUs',
                    color: AppColors.accent,
                    icon: Icons.remove_red_eye_rounded,
                  ),
                ),
                const SizedBox(width: AppSpacing.lg),
                Expanded(
                  child: _buildSummaryCard(
                    title: 'DYNAMIC LENS BOXES',
                    value: '${appState.lensSections.length} Sections',
                    subtitle: 'Custom Excel Spreadsheets',
                    color: AppColors.info,
                    icon: Icons.table_chart_rounded,
                  ),
                ),
              ],
            ),
          const SizedBox(height: AppSpacing.xxl),

          // Audit Log Table Header
          const Text('Stock Movement Audit Logs', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.primaryText)),
          const SizedBox(height: AppSpacing.md),

          // Audit Log Table Card
          Expanded(
            child: AppCard(
              padding: EdgeInsets.all(isMobile ? AppSpacing.md : AppSpacing.lg),
              child: ListView.separated(
                itemCount: logs.length,
                separatorBuilder: (context, index) => const Divider(color: AppColors.border),
                itemBuilder: (context, index) {
                  final log = logs[index];
                  final isPositive = log.quantityChange > 0;

                  return ListTile(
                    contentPadding: EdgeInsets.symmetric(horizontal: isMobile ? AppSpacing.xs : AppSpacing.md),
                    leading: CircleAvatar(
                      radius: isMobile ? 16 : 20,
                      backgroundColor: isPositive ? AppColors.success.withValues(alpha: 0.15) : AppColors.danger.withValues(alpha: 0.15),
                      child: Icon(
                        isPositive ? Icons.add_rounded : Icons.remove_rounded,
                        color: isPositive ? AppColors.success : AppColors.danger,
                        size: isMobile ? 18 : 22,
                      ),
                    ),
                    title: Text(log.productName, style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.primaryText, fontSize: isMobile ? 13.5 : 15)),
                    subtitle: Text('Type: ${log.productType} • ${log.reason}', style: TextStyle(color: AppColors.secondaryText, fontSize: isMobile ? 11 : 12)),
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: isPositive ? AppColors.success.withValues(alpha: 0.15) : AppColors.danger.withValues(alpha: 0.15),
                            borderRadius: AppSpacing.borderRadiusSm,
                          ),
                          child: Text(
                            '${log.action} ${log.quantityChange > 0 ? "+${log.quantityChange}" : log.quantityChange}',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10.5, color: isPositive ? AppColors.success : AppColors.danger),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text('${log.previousStock} → ${log.newStock} Stock', style: const TextStyle(fontSize: 10.5, color: AppColors.mutedText)),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryCard({
    required String title,
    required String value,
    required String subtitle,
    required Color color,
    required IconData icon,
  }) {
    return AppCard(
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: AppSpacing.borderRadiusMd),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: AppSpacing.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.mutedText, letterSpacing: 0.5)),
                const SizedBox(height: 4),
                Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.primaryText)),
                Text(subtitle, style: TextStyle(fontSize: 11, color: color)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
