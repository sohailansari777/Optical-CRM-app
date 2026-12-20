import 'package:flutter/material.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_spacing.dart';

/// Standardized production-grade card widget for OptiManager application.
/// Ensures consistent padding, subtle borders, flexible text wrapping, and zero pixel overflows.
class AppCard extends StatelessWidget {
  final Widget? child;
  final String? title;
  final String? subtitle;
  final Widget? icon;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? backgroundColor;
  final Color? borderColor;
  final double? width;

  const AppCard({
    super.key,
    this.child,
    this.title,
    this.subtitle,
    this.icon,
    this.trailing,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    this.onTap,
    this.backgroundColor,
    this.borderColor,
    this.width,
  });

  @override
  Widget build(BuildContext context) {
    final contentChild = child;
    final headerIcon = icon;
    final headerTitle = title;
    final headerSubtitle = subtitle;
    final headerTrailing = trailing;

    Widget cardContent = Container(
      width: width,
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor ?? AppColors.surface,
        borderRadius: AppSpacing.borderRadiusMd,
        border: Border.all(
          color: borderColor ?? AppColors.border,
          width: 1,
        ),
      ),
      child: (headerTitle == null && headerIcon == null && headerTrailing == null)
          ? contentChild
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (headerIcon != null) ...[
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        decoration: BoxDecoration(
                          color: AppColors.background,
                          borderRadius: AppSpacing.borderRadiusSm,
                          border: Border.all(color: AppColors.border),
                        ),
                        child: IconTheme(
                          data: const IconThemeData(size: 18, color: AppColors.primaryText),
                          child: headerIcon,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                    ],
                    if (headerTitle != null)
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              headerTitle,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: AppColors.primaryText,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (headerSubtitle != null) ...[
                              const SizedBox(height: 2),
                              Text(
                                headerSubtitle,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.secondaryText,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ],
                        ),
                      ),
                    if (headerTrailing != null) ...[
                      const SizedBox(width: AppSpacing.sm),
                      headerTrailing,
                    ],
                  ],
                ),
                if (contentChild != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  contentChild,
                ],
              ],
            ),
    );

    if (onTap != null) {
      return InkWell(
        onTap: onTap,
        borderRadius: AppSpacing.borderRadiusMd,
        child: cardContent,
      );
    }

    return cardContent;
  }
}
