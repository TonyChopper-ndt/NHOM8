import 'app_strings.dart';

/// Input validation rules strictly aligned with Backend API (`api.md`).
abstract final class AppValidators {
  static final RegExp _phoneRegex = RegExp(r'^0[35789][0-9]{8}$');

  static bool isValidPhone(String raw) {
    return _phoneRegex.hasMatch(raw.trim());
  }

  static String? validatePhone(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return AppStrings.errPhoneEmpty;
    }
    if (!_phoneRegex.hasMatch(trimmed)) {
      return AppStrings.errPhoneInvalid;
    }
    return null;
  }

  static bool isValidFullName(String raw) {
    final trimmed = raw.trim();
    return trimmed.length >= 2 && trimmed.length <= 60;
  }

  static String? validateFullName(String raw) {
    if (!isValidFullName(raw)) {
      return AppStrings.errFullNameInvalid;
    }
    return null;
  }

  /// Password is NEVER auto-trimmed; must be 6..50 chars with no leading/trailing spaces.
  static bool isValidPassword(String raw) {
    return raw.length >= 6 && raw.length <= 50 && raw == raw.trim();
  }

  static String? validatePassword(String raw) {
    if (raw.isEmpty) {
      return AppStrings.errPasswordEmpty;
    }
    if (!isValidPassword(raw)) {
      return AppStrings.errPasswordInvalid;
    }
    return null;
  }

  static String? validateConfirmPassword(String password, String confirm) {
    if (confirm != password || confirm.isEmpty) {
      return AppStrings.errConfirmMismatch;
    }
    return null;
  }
}
