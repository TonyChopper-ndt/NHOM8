import '../core/ai_contracts.dart';
import '../core/api_client.dart';
import '../core/api_exception.dart';
import '../models/health_models.dart';

class SystemRepository {
  SystemRepository({
    required ApiClient apiClient,
    required AiHealthService aiHealthService,
  })  : _apiClient = apiClient,
        _aiHealthService = aiHealthService;

  final ApiClient _apiClient;
  final AiHealthService _aiHealthService;

  Future<SystemHealthSnapshot> checkAllComponents() async {
    final stopwatch = Stopwatch()..start();

    final Future<({HealthLightStatus api, HealthLightStatus sql, String? utc7, bool? demo})>
        backendFuture = _checkBackendHealth(stopwatch);

    final results = await Future.wait([
      backendFuture,
      _aiHealthService.checkYolo(),
      _aiHealthService.checkTflite(),
    ]);

    final backend = results[0]
        as ({HealthLightStatus api, HealthLightStatus sql, String? utc7, bool? demo});
    final yolo = results[1] as AiProbeResult;
    final tflite = results[2] as AiProbeResult;

    return SystemHealthSnapshot(
      api: backend.api,
      sqlServer: backend.sql,
      yolo: HealthLightStatus(
        keyName: 'yolo',
        title: 'Mô hình YOLO on-device',
        ok: yolo.ok,
        detail: yolo.detail,
        latencyMs: yolo.ms,
      ),
      tflite: HealthLightStatus(
        keyName: 'tflite',
        title: 'Mô hình TFLite tách tóc',
        ok: tflite.ok,
        detail: tflite.detail,
        latencyMs: tflite.ms,
      ),
      checkedAt: DateTime.now(),
      serverTimeUtc7: backend.utc7,
      serverDemoMode: backend.demo,
    );
  }

  Future<({HealthLightStatus api, HealthLightStatus sql, String? utc7, bool? demo})>
      _checkBackendHealth(Stopwatch totalSw) async {
    final sw = Stopwatch()..start();
    try {
      final res = await _apiClient.get<Map<String, dynamic>>('/api/v1/health');
      sw.stop();
      final health = HealthResponse.fromJson(res.data!);
      final apiMs = health.apiLatencyMs > 0 ? health.apiLatencyMs : sw.elapsedMilliseconds;

      return (
        api: HealthLightStatus(
          keyName: 'api',
          title: 'API cục bộ',
          ok: health.apiOk,
          detail: health.apiOk
              ? 'Hoạt động · $apiMs ms'
              : 'Dịch vụ API chưa sẵn sàng.',
          latencyMs: apiMs,
        ),
        sql: HealthLightStatus(
          keyName: 'sql',
          title: 'SQL Server & Dữ liệu mẫu',
          ok: health.sqlOk,
          detail: health.sqlMessage.isNotEmpty
              ? health.sqlMessage
              : (health.sqlOk
                  ? 'Kết nối SQL Server và dữ liệu mẫu sẵn sàng.'
                  : 'Khởi động lại dịch vụ SQL Server trên máy tính.'),
          latencyMs: health.sqlLatencyMs,
        ),
        utc7: health.serverTimeUtc7,
        demo: health.demoMode,
      );
    } on ApiException catch (e) {
      sw.stop();
      return (
        api: HealthLightStatus(
          keyName: 'api',
          title: 'API cục bộ',
          ok: false,
          detail: e.isNetworkError
              ? 'Chưa nối được máy chủ cục bộ. Hãy kiểm tra cáp USB hoặc khởi chạy API.'
              : e.message,
          latencyMs: sw.elapsedMilliseconds,
        ),
        sql: const HealthLightStatus(
          keyName: 'sql',
          title: 'SQL Server & Dữ liệu mẫu',
          ok: false,
          detail: 'Không kiểm tra được do API đang ngắt kết nối.',
          latencyMs: 0,
        ),
        utc7: null,
        demo: null,
      );
    }
  }

  Future<DemoResetResponse> resetDemoData({required String pin}) async {
    final res = await _apiClient.post<Map<String, dynamic>>(
      '/api/v1/demo/reset',
      headers: <String, dynamic>{'X-Demo-Pin': pin.trim()},
    );
    return DemoResetResponse.fromJson(res.data!);
  }
}
