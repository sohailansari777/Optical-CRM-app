import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/app_state_provider.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_spacing.dart';
import '../app/router.dart';
import '../features/auth/presentation/auth_controller.dart';
import '../core/constants/app_constants.dart';
import '../core/widgets/shop_logo_view.dart';

class SidebarNavItem {
  final String key;
  final String title;
  final IconData icon;

  const SidebarNavItem({required this.key, required this.title, required this.icon});
}

class AppSidebar extends ConsumerWidget {
  final String activeKey;
  final ValueChanged<String> onSelectKey;

  const AppSidebar({
    super.key,
    required this.activeKey,
    required this.onSelectKey,
  });

  static const List<SidebarNavItem> items = [
    SidebarNavItem(key: 'dashboard', title: 'Dashboard', icon: Icons.dashboard_rounded),
    SidebarNavItem(key: 'customers', title: 'Customers', icon: Icons.people_alt_rounded),
    SidebarNavItem(key: 'sales', title: 'Sales & Orders', icon: Icons.point_of_sale_rounded),
    SidebarNavItem(key: 'frames', title: 'Frames Inventory', icon: Icons.remove_red_eye_rounded),
    SidebarNavItem(key: 'lenses', title: 'Lens Spreadsheet', icon: Icons.table_chart_rounded),
    SidebarNavItem(key: 'inventory', title: 'Stock & Logs', icon: Icons.inventory_2_rounded),
    SidebarNavItem(key: 'invoices', title: 'Invoices & PDF', icon: Icons.receipt_long_rounded),
    SidebarNavItem(key: 'marketing', title: 'WhatsApp Marketing', icon: Icons.campaign_rounded),
    SidebarNavItem(key: 'reports', title: 'Revenue Reports', icon: Icons.bar_chart_rounded),
    SidebarNavItem(key: 'ai_assistant', title: 'AI Assistant', icon: Icons.auto_awesome_rounded),
    SidebarNavItem(key: 'staff', title: 'Staff Roles', icon: Icons.badge_rounded),
    SidebarNavItem(key: 'settings', title: 'Shop Settings', icon: Icons.settings_rounded),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appState = ref.watch(appStateProvider);
    final user = appState.currentUser;
    final shop = appState.shopProfile;

    return Container(
      width: 250,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(right: BorderSide(color: AppColors.border, width: 1)),
      ),
      child: Column(
        children: [
          // Branding Header
          Container(
            padding: const EdgeInsets.all(AppSpacing.xl),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: AppColors.border)),
            ),
            child: Row(
              children: [
                ShopLogoView(
                  width: 52,
                  height: 32,
                  fit: BoxFit.contain,
                  preserveTransparency: true,
                  fallback: Image.asset(
                    AppConstants.defaultLogoAsset,
                    width: 52,
                    height: 32,
                    fit: BoxFit.contain,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        shop.shopName,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.primaryText),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const Text(
                        'Opti CRM',
                        style: TextStyle(fontSize: 11, color: AppColors.secondaryText),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // Navigation Menu Sections
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              children: [
                const Padding(
                  padding: EdgeInsets.only(left: AppSpacing.sm, top: AppSpacing.xs, bottom: AppSpacing.sm),
                  child: Text(
                    'MAIN FEATURES',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      color: AppColors.accent,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                ...items.where((i) => ['dashboard', 'customers', 'sales', 'frames', 'lenses'].contains(i.key)).map((item) {
                  return _buildNavItem(context, user, item);
                }),
                const Padding(
                  padding: EdgeInsets.only(left: AppSpacing.sm, top: AppSpacing.lg, bottom: AppSpacing.sm),
                  child: Text(
                    'MANAGEMENT & REPORTS',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      color: AppColors.mutedText,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                ...items.where((i) => !['dashboard', 'customers', 'sales', 'frames', 'lenses'].contains(i.key)).map((item) {
                  return _buildNavItem(context, user, item);
                }),
              ],
            ),
          ),

          // User Profile & Role Footer
          Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: AppColors.accentSoft,
                  child: Text(
                    user.name.trim().isNotEmpty
                        ? user.name.trim().substring(0, 1).toUpperCase()
                        : (user.email.trim().isNotEmpty ? user.email.trim().substring(0, 1).toUpperCase() : 'U'),
                    style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.accent, fontSize: 12),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm + 2),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user.name.trim().isNotEmpty
                            ? user.name
                            : (user.email.trim().isNotEmpty ? user.email : 'Account'),
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: AppColors.primaryText),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        'Role: ${user.roleDisplayName}',
                        style: const TextStyle(fontSize: 11, color: AppColors.secondaryText),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.logout_rounded, size: 18, color: AppColors.secondaryText),
                  tooltip: 'Log Out',
                  onPressed: () => _confirmLogout(context, ref),
                ),
              ],
            ),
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
          'Are you sure you want to log out of Opti CRM? Your session tokens will be securely cleared.',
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

  Widget _buildNavItem(BuildContext context, dynamic user, SidebarNavItem item) {
    final isAllowed = user.canAccess(item.key);
    final isSelected = activeKey == item.key;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: InkWell(
        onTap: isAllowed ? () => onSelectKey(item.key) : null,
        borderRadius: AppSpacing.borderRadiusMd,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm + 2),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.accentSoft : Colors.transparent,
            borderRadius: AppSpacing.borderRadiusMd,
            border: isSelected ? Border.all(color: AppColors.accent.withValues(alpha: 0.3)) : null,
          ),
          child: Row(
            children: [
              Icon(
                item.icon,
                size: 18,
                color: !isAllowed
                    ? AppColors.mutedText
                    : isSelected
                        ? AppColors.accent
                        : AppColors.secondaryText,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  item.title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                    color: !isAllowed
                        ? AppColors.mutedText
                        : isSelected
                            ? AppColors.primaryText
                            : AppColors.secondaryText,
                  ),
                ),
              ),
              if (!isAllowed)
                const Icon(Icons.lock_outline_rounded, size: 14, color: AppColors.mutedText),
            ],
          ),
        ),
      ),
    );
  }
}
