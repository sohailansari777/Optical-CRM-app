import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../constants/app_constants.dart';
import '../../providers/app_state_provider.dart';
import 'shop_logo_view.dart';

/// Reusable OptiManager brand logo widget.
/// Renders an optical/eyeglasses icon tile alongside brand typography,
/// or custom shop logo & name when configured.
class AppLogo extends ConsumerWidget {
  final double iconSize;
  final bool showText;
  final bool centered;
  final String? shopLogoUrl;
  final String? shopName;
  final bool compact;

  const AppLogo({
    super.key,
    this.iconSize = 44.0,
    this.showText = true,
    this.centered = true,
    this.shopLogoUrl,
    this.shopName,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shopProfile = ref.watch(appStateProvider).shopProfile;

    final activeLogoUrl = (shopLogoUrl != null && shopLogoUrl!.trim().isNotEmpty)
        ? shopLogoUrl!.trim()
        : (shopProfile.hasCustomLogo ? shopProfile.resolvedLogoUrl : '');

    final activeShopName = (shopName != null && shopName!.trim().isNotEmpty)
        ? shopName!.trim()
        : (shopProfile.shopName.trim().isNotEmpty &&
                shopProfile.shopName.trim() != 'OptiManager Optical Store' &&
                shopProfile.shopName.trim() != 'Opti CRM Optical Store'
            ? shopProfile.shopName.trim()
            : null);

    final Widget logoBadge;
    if (activeLogoUrl.isNotEmpty) {
      logoBadge = ShopLogoView(
        logoUrl: activeLogoUrl,
        shopName: activeShopName ?? AppConstants.appName,
        width: compact ? iconSize * 1.6 : iconSize * 1.9,
        height: iconSize,
        fit: BoxFit.contain,
        preserveTransparency: true,
      );
    } else {
      logoBadge = Image.asset(
        AppConstants.defaultLogoAsset,
        width: compact ? iconSize * 1.8 : iconSize * 2.1,
        height: iconSize,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => Container(
          width: iconSize,
          height: iconSize,
          decoration: BoxDecoration(
            color: AppColors.primary,
            borderRadius: BorderRadius.circular(iconSize * 0.28),
          ),
          child: Center(
            child: Icon(
              Icons.remove_red_eye_rounded,
              color: AppColors.secondary,
              size: iconSize * 0.55,
            ),
          ),
        ),
      );
    }

    if (!showText) return logoBadge;

    final displayName = activeShopName ?? AppConstants.appName;
    final displayTagline = activeShopName != null
        ? 'Opti CRM • Vision Care'
        : AppConstants.appTagline;

    final logoContent = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment:
          centered ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        logoBadge,
        SizedBox(height: compact ? 8 : 12),
        Text(
          displayName,
          style: AppTextStyles.h1.copyWith(
            fontSize: compact ? 20 : (iconSize >= 58 ? 24 : 22),
            fontWeight: FontWeight.w800,
            color: AppColors.primary,
            letterSpacing: -0.4,
          ),
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 2),
        Text(
          displayTagline,
          style: AppTextStyles.bodySmall.copyWith(
            fontSize: compact ? 11 : 12,
            fontWeight: FontWeight.w500,
            color: AppColors.secondaryText,
          ),
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );

    return centered ? Center(child: logoContent) : logoContent;
  }
}
