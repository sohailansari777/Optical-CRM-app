import 'package:intl/intl.dart';

/// Timezone and calendar boundary helper for Asia/Kolkata (IST = UTC+05:30)
/// Guarantees exact calculations for:
/// - Today's sales (00:00 to 23:59:59.999 IST)
/// - This week's sales (Monday 00:00 to Sunday 23:59:59.999 IST)
/// - This month's sales (1st of month to end of month IST)
/// - Historical period filters (Day, Week, Month, Year)
class KolkataTime {
  static const Duration istOffset = Duration(hours: 5, minutes: 30);
  static const int _istOffsetUs = 5 * 3600000000 + 30 * 60000000;
  static const int _weekDurationMs = 7 * Duration.millisecondsPerDay;

  static final DateFormat _dayMonthFmt = DateFormat('dd MMM');
  static final DateFormat _dayMonthYearShortFmt = DateFormat('dd MMM yyyy');
  static final DateFormat _monthYearFmt = DateFormat('MMMM yyyy');
  static final DateFormat _dayMonthYearLongFmt = DateFormat('dd MMMM yyyy');
  static final DateFormat _yearFmt = DateFormat('yyyy');

  /// Converts any [DateTime] (local or UTC) into its representation in Asia/Kolkata timezone.
  static DateTime toKolkata(DateTime dt) {
    final utcUs = dt.isUtc
        ? dt.microsecondsSinceEpoch
        : dt.toUtc().microsecondsSinceEpoch;
    return DateTime.fromMicrosecondsSinceEpoch(utcUs + _istOffsetUs, isUtc: true);
  }

  /// Current timestamp in Asia/Kolkata.
  static DateTime now() {
    return toKolkata(DateTime.now());
  }

  /// Compares if [dt] falls on the exact same calendar day as [reference] in Asia/Kolkata.
  static bool isSameDay(DateTime dt, DateTime reference) {
    final k1 = toKolkata(dt);
    final k2 = toKolkata(reference);
    return k1.year == k2.year && k1.month == k2.month && k1.day == k2.day;
  }

  /// Checks if [dt] is today in Asia/Kolkata.
  static bool isToday(DateTime dt, [DateTime? relativeTo]) {
    final ref = relativeTo ?? DateTime.now();
    return isSameDay(dt, ref);
  }

  /// Returns the UTC start of the week (Monday 00:00:00.000 in IST wall-clock) for [dt].
  static DateTime _weekStartUtc(DateTime dt) {
    final k = toKolkata(dt);
    return DateTime.utc(k.year, k.month, k.day)
        .subtract(Duration(days: k.weekday - 1));
  }

  /// Returns the start of the week (Monday 00:00:00.000) for [dt] in Asia/Kolkata.
  static DateTime startOfWeek(DateTime dt) {
    final mon = _weekStartUtc(dt);
    return DateTime(mon.year, mon.month, mon.day);
  }

  /// Returns the end of the week (Sunday 23:59:59.999) for [dt] in Asia/Kolkata.
  static DateTime endOfWeek(DateTime dt) {
    final mon = _weekStartUtc(dt);
    final sun = mon.add(const Duration(days: 6));
    return DateTime(sun.year, sun.month, sun.day, 23, 59, 59, 999);
  }

  /// Checks if [target] falls within the same Monday-to-Sunday week as [reference] in Asia/Kolkata.
  static bool isSameWeek(DateTime target, DateTime reference) {
    final startMs = _weekStartUtc(reference).millisecondsSinceEpoch;
    final endMs = startMs + _weekDurationMs;
    final targetMs = toKolkata(target).millisecondsSinceEpoch;
    return targetMs >= startMs && targetMs < endMs;
  }

  /// Checks if [dt] is in the current week (Monday through Sunday) in Asia/Kolkata.
  static bool isThisWeek(DateTime dt, [DateTime? relativeTo]) {
    final ref = relativeTo ?? DateTime.now();
    return isSameWeek(dt, ref);
  }

  /// Checks if [dt] falls in the same month and year as [reference] in Asia/Kolkata.
  static bool isSameMonth(DateTime dt, DateTime reference) {
    final k1 = toKolkata(dt);
    final k2 = toKolkata(reference);
    return k1.year == k2.year && k1.month == k2.month;
  }

  /// Checks if [dt] is in the current month in Asia/Kolkata.
  static bool isThisMonth(DateTime dt, [DateTime? relativeTo]) {
    final ref = relativeTo ?? DateTime.now();
    return isSameMonth(dt, ref);
  }

  /// Checks if [dt] falls in the same year as [reference] in Asia/Kolkata.
  static bool isSameYear(DateTime dt, DateTime reference) {
    final k1 = toKolkata(dt);
    final k2 = toKolkata(reference);
    return k1.year == k2.year;
  }

  /// Checks if [dt] is in the current year in Asia/Kolkata.
  static bool isThisYear(DateTime dt, [DateTime? relativeTo]) {
    final ref = relativeTo ?? DateTime.now();
    return isSameYear(dt, ref);
  }

  /// Returns the ISO-8601 week number (1..53) for [dt] in Asia/Kolkata.
  static int getIsoWeekNumber(DateTime dt) {
    final k = toKolkata(dt);
    // Find Thursday of the current week (ISO week belongs to the year of its Thursday)
    final thursday = DateTime.utc(k.year, k.month, k.day).add(Duration(days: 4 - k.weekday));
    final yearStart = DateTime.utc(thursday.year, 1, 1);
    final dayOfYear = thursday.difference(yearStart).inDays + 1;
    return ((dayOfYear - 1) / 7).floor() + 1;
  }

  /// Formats human-readable Monday-Sunday range string:
  /// e.g. "Week 43, 2026 (19 Oct – 25 Oct 2026)"
  static String formatWeekRange(DateTime dt) {
    final mon = _weekStartUtc(dt);
    final sun = mon.add(const Duration(days: 6));
    final weekNum = getIsoWeekNumber(dt);
    final monStr = _dayMonthFmt.format(mon);
    final sunStr = _dayMonthYearShortFmt.format(sun);
    return 'Week $weekNum, ${mon.year} ($monStr – $sunStr)';
  }

  /// Formats human-readable month string: e.g. "October 2026"
  static String formatMonth(DateTime dt) {
    return _monthYearFmt.format(toKolkata(dt));
  }

  /// Formats human-readable day string: e.g. "20 October 2026"
  static String formatDay(DateTime dt) {
    return _dayMonthYearLongFmt.format(toKolkata(dt));
  }

  /// Formats human-readable year string: e.g. "2026"
  static String formatYear(DateTime dt) {
    return _yearFmt.format(toKolkata(dt));
  }
}
