import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';

/// Một màu nhuộm trong bảng 10 màu cố định từ `design-tokens.json`.
class HairDyePreset {
  final String id;
  final String name;
  final String hex;
  final Color color;
  final int r;
  final int g;
  final int b;
  final double liftFactor;

  const HairDyePreset({
    required this.id,
    required this.name,
    required this.hex,
    required this.color,
    required this.r,
    required this.g,
    required this.b,
    required this.liftFactor,
  });
}

/// Đúng 10 màu nhuộm cố định đồng bộ 100% theo `design-tokens.json`.
const List<HairDyePreset> kHairDyePresets = [
  HairDyePreset(
    id: 'nau-hat-de',
    name: 'Nâu hạt dẻ',
    hex: '#6D4C3D',
    color: Color(0xFF6D4C3D),
    r: 109,
    g: 76,
    b: 61,
    liftFactor: 0.50,
  ),
  HairDyePreset(
    id: 'nau-tay',
    name: 'Nâu tây',
    hex: '#8A6240',
    color: Color(0xFF8A6240),
    r: 138,
    g: 98,
    b: 64,
    liftFactor: 0.55,
  ),
  HairDyePreset(
    id: 'nau-khoi',
    name: 'Nâu khói',
    hex: '#6B6661',
    color: Color(0xFF6B6661),
    r: 107,
    g: 102,
    b: 97,
    liftFactor: 0.62,
  ),
  HairDyePreset(
    id: 'nau-mat-ong',
    name: 'Nâu mật ong',
    hex: '#A87232',
    color: Color(0xFFA87232),
    r: 168,
    g: 114,
    b: 50,
    liftFactor: 0.65,
  ),
  HairDyePreset(
    id: 'do-ruou-vang',
    name: 'Đỏ rượu vang',
    hex: '#7A1F2B',
    color: Color(0xFF7A1F2B),
    r: 122,
    g: 31,
    b: 43,
    liftFactor: 0.55,
  ),
  HairDyePreset(
    id: 'do-cherry',
    name: 'Đỏ cherry',
    hex: '#9E2A3B',
    color: Color(0xFF9E2A3B),
    r: 158,
    g: 42,
    b: 59,
    liftFactor: 0.60,
  ),
  HairDyePreset(
    id: 'xanh-den-khoi',
    name: 'Xanh đen khói',
    hex: '#243E5C',
    color: Color(0xFF243E5C),
    r: 36,
    g: 62,
    b: 92,
    liftFactor: 0.35,
  ),
  HairDyePreset(
    id: 'reu-khoi',
    name: 'Rêu khói',
    hex: '#3E5641',
    color: Color(0xFF3E5641),
    r: 62,
    g: 86,
    b: 65,
    liftFactor: 0.58,
  ),
  HairDyePreset(
    id: 'tim-khoi',
    name: 'Tím khói',
    hex: '#6D4C7D',
    color: Color(0xFF6D4C7D),
    r: 109,
    g: 76,
    b: 125,
    liftFactor: 0.62,
  ),
  HairDyePreset(
    id: 'xam-bach-kim',
    name: 'Xám bạch kim',
    hex: '#8C9099',
    color: Color(0xFF8C9099),
    r: 140,
    g: 144,
    b: 153,
    liftFactor: 0.78,
  ),
];

/// Ảnh mẫu PNG có sẵn trong `assets/images/` để demo ngay không cần chụp.
class HairSampleAsset {
  final int id;
  final String label;
  final String assetPath;

  const HairSampleAsset({
    required this.id,
    required this.label,
    required this.assetPath,
  });
}

const List<HairSampleAsset> kHairSampleAssets = [
  HairSampleAsset(
    id: 0,
    label: 'Ảnh mẫu 1 · Nền sáng',
    assetPath: 'assets/images/sample_hair_1.png',
  ),
  HairSampleAsset(
    id: 1,
    label: 'Ảnh mẫu 2 · Nền tối',
    assetPath: 'assets/images/sample_hair_2.png',
  ),
];

enum HairColorErrorKind {
  none,
  fileTooLarge,
  invalidImage,
  noHairDetected,
  modelUnavailable,
  cancelled,
}

/// Kết quả tách mặt nạ vùng tóc cache theo ảnh đang xem.
class HairMaskResult {
  final int requestId;
  final int width;
  final int height;
  final Uint8List originalRgba;
  final Float32List softHairMask;
  final double hairAreaRatio;
  final int segmentMs;
  final String modelShapeSummary;
  final HairColorErrorKind errorKind;
  final String? errorMessageVi;

  const HairMaskResult({
    required this.requestId,
    required this.width,
    required this.height,
    required this.originalRgba,
    required this.softHairMask,
    required this.hairAreaRatio,
    required this.segmentMs,
    required this.modelShapeSummary,
    this.errorKind = HairColorErrorKind.none,
    this.errorMessageVi,
  });

  bool get isOk => errorKind == HairColorErrorKind.none;
}

/// Kết quả pha màu CIE LAB trong Isolate nền.
class HairBlendResult {
  final int requestId;
  final int width;
  final int height;
  final Uint8List dyedRgba;
  final int blendMs;

  const HairBlendResult({
    required this.requestId,
    required this.width,
    required this.height,
    required this.dyedRgba,
    required this.blendMs,
  });
}

/// Bảng màu NHOM8 HAIR STUDIO (`design-tokens.json`).
abstract final class HairColorPalette {
  static const Color bgIvory = Color(0xFFFFF5E3);
  static const Color cardSurface = Color(0xFFFFFDF9);
  static const Color subtleSand = Color(0xFFF3E7CF);
  static const Color dividerCobalt = Color(0xFFD7DDF5);
  static const Color borderStrong = Color(0xFF6B78B4);
  static const Color darkOverlay = Color(0xFF0E153A);

  static const Color ink = Color(0xFF17256F);
  static const Color textSecondary = Color(0xFF2D3D8E);
  static const Color textMuted = Color(0xFF44518F);

  static const Color cobalt = Color(0xFF263DDF);
  static const Color coral = Color(0xFFFF785B);
  static const Color primarySoft = Color(0xFFE8ECFF);

  static const Color warningSolid = Color(0xFFB45309);
  static const Color warningSurface = Color(0xFFFEF3C7);
  static const Color warningText = Color(0xFF7C2D12);
  static const Color warningBorder = Color(0xFFFCD34D);

  static const Color errorSurface = Color(0xFFFEE2E2);
  static const Color errorText = Color(0xFF991B1B);
  static const Color errorBorder = Color(0xFFFCA5A5);
}
