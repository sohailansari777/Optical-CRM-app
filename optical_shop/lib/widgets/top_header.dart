import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/app_state_provider.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_spacing.dart';
import '../app/router.dart';
import '../features/auth/presentation/auth_controller.dart';
import 'global_search_modal.dart';
import '../core/widgets/shop_logo_view.dart';

class TopHeader extends ConsumerWidget {
  final bool isMobile;
  final VoidCallback? onOpenDrawer;
  final VoidCallback onOpenNewSale;

  const TopHeader({
    super.key,
    this.isMobile = false,
    this.onOpenDrawer,
    required this.onOpenNewSale,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appState = ref.watch(appStateProvider);
    final user = appState.currentUser;
    final lowStockCount = appState.lowStockFramesCount;

    return Container(
      height: 64,
      padding: EdgeInsets.symmetric(horizontal: isMobile ? AppSpacing.sm : AppSpacing.xxl),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          // Mobile Drawer Toggle Button & Shop Logo
          if (isMobile) ...[
            IconButton(
              icon: const Icon(Icons.menu_rounded, color: AppColors.primaryText),
              visualDensity: VisualDensity.compact,
              onPressed: onOpenDrawer,
            ),
            const SizedBox(width: 2),
            const ShopLogoView(width: 32, height: 26, fit: BoxFit.contain),
            const Spacer(),
            IconButton(
              icon: const Icon(Icons.search_rounded, color: AppColors.secondaryText, size: 22),
              tooltip: 'Search',
              visualDensity: VisualDensity.compact,
              onPressed: () {
                showDialog(
                  context: context,
                  builder: (context) => const GlobalSearchModal(),
                );
              },
            ),
          ] else ...[
            // Desktop Search Box Trigger
            Expanded(
              child: InkWell(
                onTap: () {
                  showDialog(
                    context: context,
                    builder: (context) => const GlobalSearchModal(),
                  );
                },
                borderRadius: AppSpacing.borderRadiusMd,
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: AppSpacing.borderRadiusMd,
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.search_rounded, color: AppColors.secondaryText, size: 18),
                      const SizedBox(width: AppSpacing.sm),
                      const Expanded(
                        child: Text(
                          'Search customer name, phone, invoice, frame SKU, or lens...',
                          style: TextStyle(color: AppColors.secondaryText, fontSize: 13),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: AppSpacing.borderRadiusSm,
                          border: Border.all(color: AppColors.border),
                        ),
                        child: const Text(
                          'Ctrl + K',
                          style: TextStyle(fontSize: 10, color: AppColors.secondaryText),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
          ],

          // Authenticated Role Badge (Owner / Manager / Staff)
          if (!isMobile) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: AppSpacing.borderRadiusMd,
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.verified_user_outlined, size: 15, color: AppColors.accent),
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    user.roleDisplayName,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primaryText,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.md),
          ],

          // Low Stock Notifications Icon
          Stack(
            children: [
              IconButton(
                icon: const Icon(Icons.notifications_none_rounded, color: AppColors.secondaryText),
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Low Stock Alert: $lowStockCount products require re-ordering.')),
                  );
                },
              ),
              if (lowStockCount > 0)
                Positioned(
                  right: 8,
                  top: 8,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: AppColors.warning,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '$lowStockCount',
                      style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: AppSpacing.sm),

          // Quick POS Sale Button
          ElevatedButton.icon(
            onPressed: onOpenNewSale,
            icon: const Icon(Icons.add_shopping_cart_rounded, size: 16, color: Colors.white),
            label: Text(isMobile ? 'POS' : 'New Sale (POS)'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: Colors.white,
              padding: EdgeInsets.symmetric(horizontal: isMobile ? AppSpacing.md : AppSpacing.lg, vertical: AppSpacing.sm + 2),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),

          // Logout Action Button
          IconButton(
            icon: const Icon(Icons.logout_rounded, size: 20, color: AppColors.secondaryText),
            tooltip: 'Log Out',
            onPressed: () => _confirmLogout(context, ref),
          ),
        ],
      ),
    );
  }

  void _confirmLogout(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Log Out', style: TextStyle(color: AppColors.primaryText, fontWeight: FontWeight.bold)),
        content: const Text(
          'Are you sure you want to log out of Opti CRM? Your session will be ended securely.',
          style: TextStyle(color: AppColors.secondaryText),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: Colors.white),
            onPressed: () async {
              Navigator.pop(ctx);
              await ref.read(authControllerProvider.notifier).logout();
              if (context.mounted) {
                Navigator.pushNamedAndRemoveUntil(context, AppRoutes.login, (route) => false);
              }
            },
            child: const Text('Log Out'),
          ),
        ],
      ),
    );
  }
}
