import '../core/ai_contracts.dart';
import '../features/ai_camera_yolo/ai_camera_yolo_screen.dart';
import '../features/ai_hair_color/ai_hair_color_screen.dart';

/// Bridges the shared `AiHealthService` interface to the AI Engineer probes (`GV-036`).
class DefaultAiHealthService implements AiHealthService {
  const DefaultAiHealthService();

  @override
  Future<AiProbeResult> checkYolo() => YoloHealthProbe.check();

  @override
  Future<AiProbeResult> checkTflite() => TfliteHealthProbe.check();
}
