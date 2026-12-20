import 'package:flutter/material.dart';
import '../../../core/widgets/app_logo.dart' as core;

/// Reusable OptiManager/Shop brand logo component.
/// Displays the custom shop logo & shop name when configured, or OptiManager defaults.
class AppLogo extends StatelessWidget {
  final CrossAxisAlignment alignment;
  final bool compact;
  final double? iconSize;

  const AppLogo({
    super.key,
    this.alignment = CrossAxisAlignment.start,
    this.compact = false,
    this.iconSize,
  });

  @override
  Widget build(BuildContext context) {
    return core.AppLogo(
      iconSize: iconSize ?? (compact ? 54.0 : 64.0),
      centered: alignment == CrossAxisAlignment.center,
      compact: compact,
    );
  }
}
