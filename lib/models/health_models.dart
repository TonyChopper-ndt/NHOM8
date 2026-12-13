class HealthLightStatus {
  const HealthLightStatus({
    required this.keyName,
    required this.title,
    required this.ok,
    required this.detail,
    required this.latencyMs,
  });

  final String keyName;
  final String title;
  final bool ok;
  final String detail;
  final int latencyMs;
}

class HealthResponse {
  const HealthResponse({
    required this.overallStatus,
    required this.apiOk,
    required this.apiLatencyMs,
    required this.apiVersion,
    required this.sqlOk,
    required this.sqlLatencyMs,
    required this.seedDataReady,
    required this.sqlMessage,
    required this.demoMode,
    required this.serverTimeUtc,
    required this.serverTimeUtc7,
  });

  final String overallStatus;
  final bool apiOk;
  final int apiLatencyMs;
  final String apiVersion;
  final bool sqlOk;
  final int sqlLatencyMs;
  final bool seedDataReady;
  final String sqlMessage;
  final bool demoMode;
  final String serverTimeUtc;
  final String serverTimeUtc7;

  factory HealthResponse.fromJson(Map<String, dynamic> json) {
    final api = (json['api'] as Map<String, dynamic>?) ?? const <String, dynamic>{};
    final sql = (json['sqlServer'] as Map<String, dynamic>?) ?? const <String, dynamic>{};
    return HealthResponse(
      overallStatus: (json['overallStatus'] as String?) ?? 'degraded',
      apiOk: (api['ok'] as bool?) ?? false,
      apiLatencyMs: (api['latencyMs'] as num?)?.toInt() ?? 0,
      apiVersion: (api['version'] as String?) ?? '',
      sqlOk: (sql['ok'] as bool?) ?? false,
      sqlLatencyMs: (sql['latencyMs'] as num?)?.toInt() ?? 0,
      seedDataReady: (sql['seedDataReady'] as bool?) ?? false,
      sqlMessage: (sql['message'] as String?) ?? '',
      demoMode: (json['demoMode'] as bool?) ?? false,
      serverTimeUtc: (json['serverTimeUtc'] as String?) ?? '',
      serverTimeUtc7: (json['serverTimeUtc7'] as String?) ?? '',
    );
  }
}

class SystemHealthSnapshot {
  const SystemHealthSnapshot({
    required this.api,
    required this.sqlServer,
    required this.yolo,
    required this.tflite,
    required this.checkedAt,
    this.serverTimeUtc7,
    this.serverDemoMode,
  });

  final HealthLightStatus api;
  final HealthLightStatus sqlServer;
  final HealthLightStatus yolo;
  final HealthLightStatus tflite;
  final DateTime checkedAt;
  final String? serverTimeUtc7;
  final bool? serverDemoMode;

  bool get allGreen => api.ok && sqlServer.ok && yolo.ok && tflite.ok;

  List<HealthLightStatus> get allRows => [api, sqlServer, yolo, tflite];
}

class DemoResetResponse {
  const DemoResetResponse({
    required this.reset,
    required this.durationMs,
    required this.message,
    required this.serverTimeUtc7,
  });

  final bool reset;
  final int durationMs;
  final String message;
  final String serverTimeUtc7;

  factory DemoResetResponse.fromJson(Map<String, dynamic> json) {
    return DemoResetResponse(
      reset: (json['reset'] as bool?) ?? false,
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
      message: (json['message'] as String?) ?? 'Đã khôi phục dữ liệu mẫu.',
      serverTimeUtc7: (json['serverTimeUtc7'] as String?) ?? '',
    );
  }
}
