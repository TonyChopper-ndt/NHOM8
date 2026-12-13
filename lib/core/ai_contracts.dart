import 'dart:ui';

/// Shared health probe record matching GV-036 (`YoloHealthProbe` / `TfliteHealthProbe`).
typedef AiProbeResult = ({bool ok, String detail, int ms});

/// Abstract contract for probing on-device AI engines without coupling UI to TFLite internals.
abstract interface class AiHealthService {
  Future<AiProbeResult> checkYolo();
  Future<AiProbeResult> checkTflite();
}

/// Canonical asset paths for on-device AI models bundled in `assets/models/`.
abstract final class AiAssetPaths {
  static const String yoloModel = 'assets/models/yolo_hairstyle_fp16.tflite';
  static const String yoloLabels = 'assets/models/yolo_labels_vi.json';
  static const String hairSegmenterModel = 'assets/models/hair_segmenter.tflite';
}

/// Fixed 10 hair dye palette swatch from `design-tokens.json`.
class HairDyeOption {
  const HairDyeOption({
    required this.id,
    required this.name,
    required this.color,
  });

  final String id;
  final String name;
  final Color color;
}

const List<HairDyeOption> kDefaultHairDyePalette = [
  HairDyeOption(id: 'nau-hat-de', name: 'Nâu hạt dẻ', color: Color(0xFF6D4C3D)),
  HairDyeOption(id: 'nau-tay', name: 'Nâu tây', color: Color(0xFF8A6240)),
  HairDyeOption(id: 'nau-khoi', name: 'Nâu khói', color: Color(0xFF6B6661)),
  HairDyeOption(id: 'nau-mat-ong', name: 'Nâu mật ong', color: Color(0xFFA87232)),
  HairDyeOption(id: 'do-ruou-vang', name: 'Đỏ rượu vang', color: Color(0xFF7A1F2B)),
  HairDyeOption(id: 'do-cherry', name: 'Đỏ cherry', color: Color(0xFF9E2A3B)),
  HairDyeOption(id: 'xanh-den-khoi', name: 'Xanh đen khói', color: Color(0xFF243E5C)),
  HairDyeOption(id: 'reu-khoi', name: 'Rêu khói', color: Color(0xFF3E5641)),
  HairDyeOption(id: 'tim-khoi', name: 'Tím khói', color: Color(0xFF6D4C7D)),
  HairDyeOption(id: 'xam-bach-kim', name: 'Xám bạch kim', color: Color(0xFF8C9099)),
];
