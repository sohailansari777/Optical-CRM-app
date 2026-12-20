import 'package:flutter/material.dart';

/// Centralized color system for OptiCare Optical Shop Management Application.
/// Premium business app aesthetic with deep navy, teal accents, and clean cool-gray background.
class AppColors {
  // Primary Brand Palette
  static const Color primary = Color(0xFF0F1E36);        // Deep Navy
  static const Color primaryDark = Color(0xFF0A1424);    // Very Dark Navy
  static const Color accent = Color(0xFF008BA3);         // Optical Cyan / Teal Accent
  static const Color accentHover = Color(0xFF00758A);    // Darker Teal Accent
  static const Color accentLight = Color(0xFFE0F4F7);    // Soft Cyan Tint
  static const Color accentSoft = Color(0xFFEFFBFC);     // Lightest Cyan Tint
  static const Color accentDark = Color(0xFF006B7D);     // Deep Accent Tint
  static const Color secondary = Color(0xFF008BA3);

  // Backgrounds & Surfaces
  static const Color background = Color(0xFFF8FAFC);     // Very Subtle Cool Gray Background
  static const Color surface = Color(0xFFFFFFFF);        // Clean White Surface
  static const Color surfaceElevated = Color(0xFFFFFFFF);// Elevated White Surface
  static const Color surfaceInput = Color(0xFFFFFFFF);
  static const Color cardBg = Color(0xFFF1F5F9);         // Soft Cool Gray for Requirement Box
  static const Color heroShapeBg = Color(0xFFE2E8F0);    // Light Cool Blue-Gray Circle Background

  // Typography Colors
  static const Color textNavy = Color(0xFF0F1E36);       // Dark Navy Typography
  static const Color textPrimary = Color(0xFF0F1E36);    // Dark Navy Main Text
  static const Color primaryText = Color(0xFF0F1E36);    // Alias for existing widgets
  static const Color textSecondary = Color(0xFF64748B);  // Muted Slate Gray Subtitles
  static const Color secondaryText = Color(0xFF64748B);  // Alias for existing widgets
  static const Color mutedText = Color(0xFF94A3B8);      // Light Muted Gray
  static const Color textInverted = Color(0xFFFFFFFF);   // White Text

  // Inputs & Controls
  static const Color inputBackground = Color(0xFFFFFFFF); // White Input Background
  static const Color inputBorder = Color(0xFFE2E8F0);     // Thin Light Gray Border
  static const Color inputBorderFocused = Color(0xFF008BA3);// Cyan Focused Border
  static const Color border = Color(0xFFE2E8F0);          // Alias for existing widgets
  static const Color borderFocused = Color(0xFF008BA3);   // Alias for existing widgets
  static const Color iconColor = Color(0xFF475569);       // Dark Slate Icon Tint

  // Buttons & Controls
  static const Color buttonNavy = Color(0xFF0F1E36);     // Dark Navy Button Background
  static const Color buttonDisabled = Color(0xFFCBD5E1); // Muted Disabled Button
  static const Color socialButtonBorder = Color(0xFFE2E8F0); // Light Border for Social Auth Buttons

  // Status & Feedback Colors
  static const Color success = Color(0xFF10B981);        // Soft Green
  static const Color successBg = Color(0xFFECFDF5);
  static const Color warning = Color(0xFFF59E0B);
  static const Color warningBg = Color(0xFFFFFBEB);
  static const Color error = Color(0xFFEF4444);          // Soft Red
  static const Color danger = Color(0xFFEF4444);         // Alias for existing widgets
  static const Color errorBg = Color(0xFFFEF2F2);
  static const Color info = Color(0xFF0284C7);
  static const Color infoBg = Color(0xFFF0F9FF);

  // Decorative Shapes
  static const Color circleDecoration = Color(0xFFEAF2F6);// Soft curved shape behind glasses
}
