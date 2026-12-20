import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

/// Centralized Regional Formatter for Indian Optical Shops
/// Standard: en_IN locale, INR currency symbol (₹), Lakhs & Crores grouping, Asia/Kolkata timezone.
class RegionalFormatter {
  static bool _isLocaleInitialized = false;

  /// Ensures that localized date formatting for en_IN is loaded.
  static Future<void> ensureInitialized() async {
    if (!_isLocaleInitialized) {
      await initializeDateFormatting('en_IN', null);
      _isLocaleInitialized = true;
    }
  }

  // NumberFormat with Indian digit grouping (e.g. ₹1,25,000.00)
  static final NumberFormat _inrWithDecimals = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );

  static final NumberFormat _inrCompact = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 0,
  );

  static final NumberFormat _inInteger = NumberFormat.decimalPattern('en_IN');

  static final DateFormat _indianDate = DateFormat('dd MMM yyyy', 'en_IN');
  static final DateFormat _indianDateTime = DateFormat('dd MMM yyyy, hh:mm a', 'en_IN');
  static final DateFormat _indianShortDate = DateFormat('dd/MM/yyyy', 'en_IN');

  static String _formatFixedTrimmed(double value, int maxDecimals) {
    final fixed = value.toStringAsFixed(maxDecimals);
    if (!fixed.contains('.')) return fixed;
    return fixed.replaceFirst(RegExp(r'\.?0+$'), '');
  }

  /// Formats integer counts with Indian comma grouping (e.g. 10000 -> "10,000").
  static String formatCount(int count) {
    return _inInteger.format(count);
  }

  /// Formats large counts concisely for chart axes and tight badges (K / L / Cr).
  static String formatCompactCount(num count) {
    final abs = count.abs().toDouble();
    final sign = count < 0 ? '-' : '';
    if (abs >= 10000000) {
      return '$sign${_formatFixedTrimmed(abs / 10000000, abs >= 100000000 ? 1 : 2)}Cr';
    }
    if (abs >= 100000) {
      return '$sign${_formatFixedTrimmed(abs / 100000, abs >= 1000000 ? 1 : 2)}L';
    }
    if (abs >= 1000) {
      return '$sign${_formatFixedTrimmed(abs / 1000, abs >= 100000 ? 0 : 1)}K';
    }
    return '$sign${abs.round()}';
  }

  /// Formats large currency amounts concisely for chart Y-axis ticks & compact KPI headers:
  ///   0 -> "₹0", 15000 -> "₹15K", 3200000 -> "₹32L", 20500000 -> "₹2.05Cr".
  static String formatCompactAxisCurrency(num amount, {String customSymbol = '₹'}) {
    final sym = (customSymbol.isEmpty || customSymbol == 'INR') ? '₹' : customSymbol;
    if (amount == 0) return '${sym}0';
    return '$sym${formatCompactCount(amount)}';
  }

  /// Computes a clean 4-interval upper bound and step (`maxY`, `interval`) so
  /// chart Y-axis ticks stay evenly spaced and never collide at the top edge.
  static ({double maxY, double interval}) computeNiceAxisScale(double rawMax) {
    if (rawMax <= 0) return (maxY: 4.0, interval: 1.0);
    final rawStep = rawMax / 4.0;
    var magnitude = 1.0;
    while (rawStep / magnitude >= 10.0) {
      magnitude *= 10.0;
    }
    while (rawStep / magnitude < 1.0) {
      magnitude /= 10.0;
    }
    final residual = rawStep / magnitude;
    final double niceResidual;
    if (residual <= 1.0) {
      niceResidual = 1.0;
    } else if (residual <= 2.0) {
      niceResidual = 2.0;
    } else if (residual <= 2.5) {
      niceResidual = 2.5;
    } else if (residual <= 5.0) {
      niceResidual = 5.0;
    } else {
      niceResidual = 10.0;
    }
    final step = niceResidual * magnitude;
    var maxY = step * 4.0;
    if (maxY <= rawMax) {
      maxY = step * 5.0;
    }
    return (maxY: maxY, interval: step);
  }

  /// Formats amount with ₹ symbol and 2 decimal places using Indian numbering:
  /// Examples:
  ///   1500    -> "₹1,500.00"
  ///   25000   -> "₹25,000.00"
  ///   125000  -> "₹1,25,000.00"
  static String formatCurrency(num amount, {String? customSymbol}) {
    if (customSymbol != null && customSymbol != '₹' && customSymbol != 'INR') {
      final customFmt = NumberFormat.currency(
        locale: 'en_IN',
        symbol: customSymbol,
        decimalDigits: 2,
      );
      return customFmt.format(amount);
    }
    return _inrWithDecimals.format(amount);
  }

  /// Formats currency without decimals when clean integers are desired:
  /// Examples:
  ///   1500    -> "₹1,500"
  ///   125000  -> "₹1,25,000"
  static String formatCurrencyCompact(num amount, {String? customSymbol}) {
    if (customSymbol != null && customSymbol != '₹' && customSymbol != 'INR') {
      final customFmt = NumberFormat.currency(
        locale: 'en_IN',
        symbol: customSymbol,
        decimalDigits: 0,
      );
      return customFmt.format(amount);
    }
    return _inrCompact.format(amount);
  }

  /// Formats standard Indian date: "14 Oct 2026"
  static String formatDate(DateTime date) {
    try {
      return _indianDate.format(date);
    } catch (_) {
      return DateFormat('dd MMM yyyy').format(date);
    }
  }

  /// Formats date and time: "14 Oct 2026, 07:15 AM"
  static String formatDateTime(DateTime date) {
    try {
      return _indianDateTime.format(date);
    } catch (_) {
      return DateFormat('dd MMM yyyy, hh:mm a').format(date);
    }
  }

  /// Formats short slash date: "14/10/2026"
  static String formatShortDate(DateTime date) {
    try {
      return _indianShortDate.format(date);
    } catch (_) {
      return DateFormat('dd/MM/yyyy').format(date);
    }
  }
}
