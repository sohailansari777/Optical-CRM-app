import 'package:flutter/material.dart';

/// Centralized spacing system for OptiCare application.
/// Uses standard spacing grid scale across authentication screens and components.
class AppSpacing {
  // Grid spacing scale
  static const double xs = 4.0;
  static const double sm = 8.0;
  static const double md = 12.0;
  static const double lg = 16.0;
  static const double xl = 24.0;
  static const double xxl = 32.0;
  static const double huge = 40.0;

  // Standardized Padding EdgeInsets
  static const EdgeInsets paddingXs = EdgeInsets.all(xs);
  static const EdgeInsets paddingSm = EdgeInsets.all(sm);
  static const EdgeInsets paddingMd = EdgeInsets.all(md);
  static const EdgeInsets paddingLg = EdgeInsets.all(lg);
  static const EdgeInsets paddingXl = EdgeInsets.all(xl);

  static const EdgeInsets screenPaddingMobile = EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0);
  static const EdgeInsets screenPaddingTablet = EdgeInsets.symmetric(horizontal: 32.0, vertical: 24.0);

  // Border Radii
  static const double radiusSm = 6.0;
  static const double radiusMd = 10.0;
  static const double radiusLg = 14.0;
  static const double radiusInput = 12.0;
  static const double radiusButton = 12.0;
  static const double radiusCard = 14.0;

  static const BorderRadius borderRadiusSm = BorderRadius.all(Radius.circular(radiusSm));
  static const BorderRadius borderRadiusMd = BorderRadius.all(Radius.circular(radiusMd));
  static const BorderRadius borderRadiusLg = BorderRadius.all(Radius.circular(radiusLg));
  static const BorderRadius borderRadiusInput = BorderRadius.all(Radius.circular(radiusInput));
  static const BorderRadius borderRadiusButton = BorderRadius.all(Radius.circular(radiusButton));
  static const BorderRadius borderRadiusCard = BorderRadius.all(Radius.circular(radiusCard));
}
