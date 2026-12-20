import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/app_state_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

/// Centralized, reusable shop branding and logo component.
///
/// Features:
/// - Single source of truth: reads from authenticated shop's MongoDB profile via `appStateProvider`.
/// - Automatic resolution of data URIs, local asset paths, backend relative uploads, and network URLs.
/// - Contain-style fit guaranteeing zero stretching or cropping.
/// - Transparency preservation for transparent PNG/WebP assets.
/// - Seamless fallback to a crisp OptiManager optical badge if no logo is configured or image fails to load.
/// - Instant cache invalidation via reactive state updates and optional `cacheKey`.
class ShopLogoView extends ConsumerWidget {
  final String? logoUrl;
  final String? shopName;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final bool preserveTransparency;
  final Widget? fallback;
  final bool showBorder;
  final Color? borderColor;
  final Color? backgroundColor;
  final String? cacheKey;

  const ShopLogoView({
    super.key,
    this.logoUrl,
    this.shopName,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.borderRadius,
    this.preserveTransparency = true,
    this.fallback,
    this.showBorder = false,
    this.borderColor,
    this.backgroundColor,
    this.cacheKey,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shop = ref.watch(appStateProvider).shopProfile;
    final activeUrl = (logoUrl != null && logoUrl!.trim().isNotEmpty)
        ? _resolveUrl(logoUrl!.trim(), shop.resolvedLogoUrl)
        : shop.resolvedLogoUrl;
    final activeName = (shopName != null && shopName!.trim().isNotEmpty)
        ? shopName!.trim()
        : shop.shopName;

    final radius = borderRadius ?? AppSpacing.borderRadiusMd;

    if (activeUrl.isEmpty) {
      return fallback ?? _buildFallback(context, activeName, radius);
    }

    Widget imageWidget;

    try {
      if (activeUrl.startsWith('data:image/')) {
        // Base64 data URI
        final commaIdx = activeUrl.indexOf(',');
        final base64Str = commaIdx != -1 ? activeUrl.substring(commaIdx + 1) : activeUrl;
        final bytes = base64Decode(base64Str);
        imageWidget = Image.memory(
          bytes,
          width: width,
          height: height,
          fit: fit,
          errorBuilder: (ctx, err, stack) => fallback ?? _buildFallback(context, activeName, radius),
        );
      } else if (activeUrl.startsWith('assets/')) {
        // Local flutter asset
        imageWidget = Image.asset(
          activeUrl,
          width: width,
          height: height,
          fit: fit,
          errorBuilder: (ctx, err, stack) => fallback ?? _buildFallback(context, activeName, radius),
        );
      } else {
        // Network URL (relative paths were resolved to http(s):// in resolvedLogoUrl)
        final uri = cacheKey != null && cacheKey!.isNotEmpty
            ? (activeUrl.contains('?') ? '$activeUrl&v=$cacheKey' : '$activeUrl?v=$cacheKey')
            : activeUrl;
        imageWidget = Image.network(
          uri,
          key: ValueKey(uri),
          width: width,
          height: height,
          fit: fit,
          errorBuilder: (ctx, err, stack) => fallback ?? _buildFallback(context, activeName, radius),
        );
      }
    } catch (_) {
      return fallback ?? _buildFallback(context, activeName, radius);
    }

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: backgroundColor ?? (preserveTransparency ? Colors.transparent : AppColors.surfaceElevated),
        borderRadius: radius,
        border: showBorder
            ? Border.all(color: borderColor ?? AppColors.border, width: 1)
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: imageWidget,
    );
  }

  String _resolveUrl(String customUrl, String fallbackShopUrl) {
    if (customUrl.startsWith('http://') ||
        customUrl.startsWith('https://') ||
        customUrl.startsWith('data:') ||
        customUrl.startsWith('assets/')) {
      return customUrl;
    }
    return fallbackShopUrl;
  }

  Widget _buildFallback(BuildContext context, String name, BorderRadius radius) {
    final initials = _getInitials(name);
    final effectiveWidth = width ?? 44.0;
    final effectiveHeight = height ?? 36.0;

    return Container(
      width: effectiveWidth,
      height: effectiveHeight,
      decoration: BoxDecoration(
        color: backgroundColor ?? AppColors.accentSoft,
        borderRadius: radius,
        border: showBorder
            ? Border.all(color: borderColor ?? AppColors.accent.withValues(alpha: 0.2), width: 1)
            : null,
      ),
      alignment: Alignment.center,
      child: initials.isNotEmpty
          ? Text(
              initials,
              style: TextStyle(
                color: AppColors.accent,
                fontWeight: FontWeight.bold,
                fontSize: (effectiveHeight * 0.4).clamp(10.0, 16.0),
              ),
            )
          : Icon(
              Icons.remove_red_eye_rounded,
              color: AppColors.accent,
              size: (effectiveHeight * 0.55).clamp(16.0, 24.0),
            ),
    );
  }

  String _getInitials(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'OM';
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return trimmed.substring(0, trimmed.length.clamp(1, 2)).toUpperCase();
  }
}
