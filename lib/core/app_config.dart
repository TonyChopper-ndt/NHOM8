import 'package:shared_preferences/shared_preferences.dart';

/// Centralized runtime configuration persisted in SharedPreferences.
class AppConfig {
  static const String usbReverseUrl = 'http://127.0.0.1:5000';
  static const String emulatorUrl = 'http://10.0.2.2:5000';

  static const String envDefaultBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: usbReverseUrl,
  );

  static const Duration connectTimeout = Duration(seconds: 3);
  static const Duration receiveTimeout = Duration(seconds: 7);
  static const Duration sendTimeout = Duration(seconds: 5);
  static const Duration totalDeadline = Duration(seconds: 10);

  static const String _keyBaseUrl = 'nhom8_api_base_url';
  static const String _keyDemoMode = 'nhom8_demo_mode';

  final String apiBaseUrl;
  final bool demoMode;

  const AppConfig({
    required this.apiBaseUrl,
    required this.demoMode,
  });

  factory AppConfig.defaults() {
    return const AppConfig(
      apiBaseUrl: envDefaultBaseUrl,
      demoMode: false,
    );
  }

  bool get isEmulatorUrl => apiBaseUrl == emulatorUrl;
  bool get isUsbReverseUrl => apiBaseUrl == usbReverseUrl;

  AppConfig copyWith({
    String? apiBaseUrl,
    bool? demoMode,
  }) {
    return AppConfig(
      apiBaseUrl: apiBaseUrl ?? this.apiBaseUrl,
      demoMode: demoMode ?? this.demoMode,
    );
  }

  static Future<AppConfig> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedUrl = prefs.getString(_keyBaseUrl);
      final savedDemo = prefs.getBool(_keyDemoMode) ?? false;
      final effectiveUrl = (savedUrl == usbReverseUrl || savedUrl == emulatorUrl)
          ? savedUrl!
          : envDefaultBaseUrl;
      return AppConfig(apiBaseUrl: effectiveUrl, demoMode: savedDemo);
    } catch (_) {
      return AppConfig.defaults();
    }
  }

  static Future<void> saveBaseUrl(String url) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyBaseUrl, url);
    } catch (_) {}
  }

  static Future<void> saveDemoMode(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyDemoMode, enabled);
    } catch (_) {}
  }
}
