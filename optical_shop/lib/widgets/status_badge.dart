import 'package:flutter/material.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_spacing.dart';

class StatusBadge extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;

  const StatusBadge({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });

  factory StatusBadge.paid() {
    return const StatusBadge(
      label: 'PAID',
      color: AppColors.success,
      icon: Icons.check_circle_rounded,
    );
  }

  factory StatusBadge.partial() {
    return const StatusBadge(
      label: 'PARTIAL',
      color: AppColors.warning,
      icon: Icons.timelapse_rounded,
    );
  }

  factory StatusBadge.pending() {
    return const StatusBadge(
      label: 'PENDING',
      color: AppColors.danger,
      icon: Icons.error_rounded,
    );
  }

  factory StatusBadge.lowStock() {
    return const StatusBadge(
      label: 'LOW STOCK',
      color: AppColors.warning,
      icon: Icons.warning_amber_rounded,
    );
  }

  factory StatusBadge.outOfStock() {
    return const StatusBadge(
      label: 'OUT OF STOCK',
      color: AppColors.danger,
      icon: Icons.do_not_disturb_on_rounded,
    );
  }

  factory StatusBadge.inStock() {
    return const StatusBadge(
      label: 'IN STOCK',
      color: AppColors.success,
      icon: Icons.check_circle_outline_rounded,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm + 2,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: AppSpacing.borderRadiusSm,
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: AppSpacing.xs),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
