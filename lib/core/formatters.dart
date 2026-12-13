import 'dart:math';

/// Formatters and UTC+7 / UUID helpers for NHOM8 HAIR STUDIO.
abstract final class AppFormatters {
  static final Random _secureRandom = Random.secure();

  /// Formats integer VND amount with dot thousand separators, e.g. `120.000 đ`.
  static String formatVnd(int amount) {
    final abs = amount.abs().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < abs.length; i++) {
      final remaining = abs.length - i;
      buffer.write(abs[i]);
      if (remaining > 1 && remaining % 3 == 1) {
        buffer.write('.');
      }
    }
    return amount < 0 ? '-${buffer.toString()} đ' : '${buffer.toString()} đ';
  }

  /// Parses an ISO-8601 string preserving its literal wall-clock time when it has `+07:00`,
  /// or converting `Z`/UTC strings to UTC+7 (`Asia/Ho_Chi_Minh`).
  static DateTime toUtc7WallClock(String iso) {
    final trimmed = iso.trim();
    if (trimmed.endsWith('+07:00')) {
      // Parse the date/time portion literally so local device timezone never shifts UTC+7.
      final core = trimmed.substring(0, trimmed.length - 6);
      return DateTime.parse(core);
    }
    final parsed = DateTime.parse(trimmed).toUtc();
    return parsed.add(const Duration(hours: 7));
  }

  /// Current date/time in UTC+7 wall-clock representation.
  static DateTime nowUtc7() {
    return DateTime.now().toUtc().add(const Duration(hours: 7));
  }

  /// Formats `YYYY-MM-DD` date string or `DateTime` to `dd/MM/yyyy`.
  static String formatDisplayDate(String isoDate) {
    final parts = isoDate.split('-');
    if (parts.length == 3) {
      return '${parts[2].padLeft(2, '0')}/${parts[1].padLeft(2, '0')}/${parts[0]}';
    }
    return isoDate;
  }

  static String formatIsoDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String formatHHmm(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  static String formatDisplayDateTimeUtc7(String iso) {
    try {
      final dt = toUtc7WallClock(iso);
      final d = dt.day.toString().padLeft(2, '0');
      final m = dt.month.toString().padLeft(2, '0');
      return '$d/$m/${dt.year} ${formatHHmm(dt)}';
    } catch (_) {
      return iso;
    }
  }

  static String extractTimeRange(String startIso, String endIso) {
    try {
      final s = toUtc7WallClock(startIso);
      final e = toUtc7WallClock(endIso);
      return '${formatHHmm(s)} – ${formatHHmm(e)}';
    } catch (_) {
      return '';
    }
  }

  /// Generates a cryptographically random UUID v4 for `Idempotency-Key`.
  static String newUuidV4() {
    final bytes = List<int>.generate(16, (_) => _secureRandom.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    String hex(int b) => b.toRadixString(16).padLeft(2, '0');
    final b = bytes.map(hex).toList();
    return '${b[0]}${b[1]}${b[2]}${b[3]}-'
        '${b[4]}${b[5]}-'
        '${b[6]}${b[7]}-'
        '${b[8]}${b[9]}-'
        '${b[10]}${b[11]}${b[12]}${b[13]}${b[14]}${b[15]}';
  }

  static String weekdayShortVi(int weekday) {
    switch (weekday) {
      case DateTime.monday:
        return 'T2';
      case DateTime.tuesday:
        return 'T3';
      case DateTime.wednesday:
        return 'T4';
      case DateTime.thursday:
        return 'T5';
      case DateTime.friday:
        return 'T6';
      case DateTime.saturday:
        return 'T7';
      case DateTime.sunday:
      default:
        return 'CN';
    }
  }
}
