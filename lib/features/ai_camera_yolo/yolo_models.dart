import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Trạng thái suy luận nhận diện kiểu tóc / vùng đầu YOLO on-device.
enum YoloStatus {
  recognized,
  unknownLowConfidence,
  unknownOutOfLabel,
  unknownLowLight,
  unknownEmptyOrBlurry,
  modelUnavailable,
}

/// Một mục nhãn trong `assets/models/yolo_labels_vi.json`.
class YoloLabelEntry {
  final int index;
  final String key;
  final String viName;
  final bool isUnknownClass;

  const YoloLabelEntry({
    required this.index,
    required this.key,
    required this.viName,
    required this.isUnknownClass,
  });

  factory YoloLabelEntry.fromJson(Map<String, dynamic> json) {
    return YoloLabelEntry(
      index: (json['index'] as num).toInt(),
      key: (json['key'] ?? '').toString(),
      viName: (json['viName'] ?? 'Chưa xác định').toString(),
      isUnknownClass: json['isUnknownClass'] == true,
    );
  }
}

/// Cấu hình nhãn tải từ `assets/models/yolo_labels_vi.json`.
class YoloLabelsConfig {
  final String version;
  final String modelFile;
  final double defaultThreshold;
  final String modelStatus;
  final List<YoloLabelEntry> labels;

  const YoloLabelsConfig({
    required this.version,
    required this.modelFile,
    required this.defaultThreshold,
    required this.modelStatus,
    required this.labels,
  });

  factory YoloLabelsConfig.fromJsonString(String jsonStr) {
    final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
    final rawLabels = decoded['labels'] as List<dynamic>? ?? const [];
    final parsedLabels = rawLabels
        .whereType<Map<String, dynamic>>()
        .map(YoloLabelEntry.fromJson)
        .toList()
      ..sort((a, b) => a.index.compareTo(b.index));

    return YoloLabelsConfig(
      version: (decoded['version'] ?? '1.0').toString(),
      modelFile: (decoded['modelFile'] ?? 'assets/models/yolo_hairstyle_fp16.tflite')
          .toString(),
      defaultThreshold:
          (decoded['defaultThreshold'] as num?)?.toDouble() ?? 0.55,
      modelStatus: (decoded['modelStatus'] ?? '').toString(),
      labels: parsedLabels,
    );
  }

  YoloLabelEntry? findByIndex(int idx) {
    for (final entry in labels) {
      if (entry.index == idx) return entry;
    }
    return null;
  }
}

/// Khung bao chuẩn hóa trong khoảng [0.0, 1.0].
class YoloBoundingBox {
  final double left;
  final double top;
  final double right;
  final double bottom;
  final double confidence;
  final String labelVi;

  const YoloBoundingBox({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    required this.confidence,
    required this.labelVi,
  });

  double get width => math.max(0.0, right - left);
  double get height => math.max(0.0, bottom - top);
  double get area => width * height;
}

/// Kết quả suy luận hoàn chỉnh trả về UI.
class YoloInferenceResult {
  final YoloStatus status;
  final String labelVi;
  final double confidence;
  final String hintVi;
  final int inferenceMs;
  final double effectiveFps;
  final String rawTopLabel;
  final double rawTopConfidence;
  final YoloBoundingBox? boundingBox;
  final YoloBoundingBox? headGuideBox;
  final String modelShapeSummary;
  final bool isCocoPersonMode;
  final String? hairAnalysisSummary;
  final String? hairstyleKey;

  const YoloInferenceResult({
    required this.status,
    required this.labelVi,
    required this.confidence,
    required this.hintVi,
    required this.inferenceMs,
    required this.effectiveFps,
    required this.rawTopLabel,
    required this.rawTopConfidence,
    required this.boundingBox,
    required this.headGuideBox,
    required this.modelShapeSummary,
    required this.isCocoPersonMode,
    this.hairAnalysisSummary,
    this.hairstyleKey,
  });

  bool get isRecognized => status == YoloStatus.recognized;
  bool get hasHairstyleClassification =>
      isRecognized && hairstyleKey != null && hairstyleKey!.isNotEmpty;

  factory YoloInferenceResult.initial({
    String modelShapeSummary = '',
  }) {
    return YoloInferenceResult(
      status: YoloStatus.unknownLowConfidence,
      labelVi: 'Chưa xác định',
      confidence: 0.0,
      hintVi: 'Đưa khuôn mặt và mái tóc vào giữa khung, nơi đủ ánh sáng.',
      inferenceMs: 0,
      effectiveFps: 0.0,
      rawTopLabel: 'waiting',
      rawTopConfidence: 0.0,
      boundingBox: null,
      headGuideBox: null,
      modelShapeSummary: modelShapeSummary,
      isCocoPersonMode: false,
      hairAnalysisSummary: null,
      hairstyleKey: null,
    );
  }
}

/// Bảng màu chuẩn NHOM8 HAIR STUDIO (đồng bộ design-tokens.json).
abstract final class YoloStudioPalette {
  static const Color bgIvory = Color(0xFFFFF5E3);
  static const Color cardSurface = Color(0xFFFFFDF9);
  static const Color subtleSand = Color(0xFFF3E7CF);
  static const Color dividerCobalt = Color(0xFFD7DDF5);
  static const Color borderStrong = Color(0xFF6B78B4);
  static const Color cameraBg = Color(0xFF0E153A);

  static const Color ink = Color(0xFF17256F);
  static const Color textSecondary = Color(0xFF2D3D8E);
  static const Color textMuted = Color(0xFF44518F);

  static const Color cobalt = Color(0xFF263DDF);
  static const Color coral = Color(0xFFFF785B);
  static const Color primarySoft = Color(0xFFE8ECFF);
  static const Color coralSoft = Color(0xFFFFE8E2);

  static const Color successSolid = Color(0xFF15803D);
  static const Color successSurface = Color(0xFFDCFCE7);
  static const Color successText = Color(0xFF166534);
  static const Color successBorder = Color(0xFF86EFAC);

  static const Color warningSolid = Color(0xFFB45309);
  static const Color warningSurface = Color(0xFFFEF3C7);
  static const Color warningText = Color(0xFF7C2D12);
  static const Color warningBorder = Color(0xFFFCD34D);

  static const Color errorSolid = Color(0xFFB91C1C);
  static const Color errorSurface = Color(0xFFFEE2E2);
  static const Color errorText = Color(0xFF991B1B);
  static const Color errorBorder = Color(0xFFFCA5A5);
}

/// Vẽ khung dẫn căn mặt + tia quét + bounding box phát hiện đối tượng/vùng tóc.
class YoloOverlayPainter extends CustomPainter {
  final YoloInferenceResult? result;
  final double scanProgress;
  final bool showMotion;

  const YoloOverlayPainter({
    required this.result,
    required this.scanProgress,
    required this.showMotion,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // 1. 4 góc reticle định hướng giữa khung
    final reticlePaint = Paint()
      ..color = (result?.isRecognized == true)
          ? YoloStudioPalette.coral
          : YoloStudioPalette.coral.withValues(alpha: 0.78)
      ..strokeWidth = 3.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final padX = size.width * 0.16;
    final padY = size.height * 0.13;
    final cornerLen = math.min(size.width, size.height) * 0.085;
    final left = padX;
    final top = padY;
    final right = size.width - padX;
    final bottom = size.height - padY;

    // Top-left
    canvas.drawPath(
      Path()
        ..moveTo(left, top + cornerLen)
        ..lineTo(left, top + 8)
        ..quadraticBezierTo(left, top, left + 8, top)
        ..lineTo(left + cornerLen, top),
      reticlePaint,
    );
    // Top-right
    canvas.drawPath(
      Path()
        ..moveTo(right - cornerLen, top)
        ..lineTo(right - 8, top)
        ..quadraticBezierTo(right, top, right, top + 8)
        ..lineTo(right, top + cornerLen),
      reticlePaint,
    );
    // Bottom-left
    canvas.drawPath(
      Path()
        ..moveTo(left, bottom - cornerLen)
        ..lineTo(left, bottom - 8)
        ..quadraticBezierTo(left, bottom, left + 8, bottom)
        ..lineTo(left + cornerLen, bottom),
      reticlePaint,
    );
    // Bottom-right
    canvas.drawPath(
      Path()
        ..moveTo(right - cornerLen, bottom)
        ..lineTo(right - 8, bottom)
        ..quadraticBezierTo(right, bottom, right, bottom - 8)
        ..lineTo(right, bottom - cornerLen),
      reticlePaint,
    );

    // 2. Tia quét ngang mượt
    if (showMotion) {
      final scanY = top + (bottom - top) * scanProgress;
      final scanRect = Rect.fromLTWH(left + 8, scanY - 1.5, (right - left) - 16, 3);
      final scanPaint = Paint()
        ..shader = LinearGradient(
          colors: [
            YoloStudioPalette.coral.withValues(alpha: 0.0),
            YoloStudioPalette.coral.withValues(alpha: 0.85),
            YoloStudioPalette.coral.withValues(alpha: 0.0),
          ],
        ).createShader(scanRect);
      canvas.drawRect(scanRect, scanPaint);
    }

    // 3. Bounding box thực tế từ model YOLO (khi đạt ngưỡng >= 0.55)
    final res = result;
    if (res == null || !res.isRecognized || res.boundingBox == null) {
      return;
    }

    final box = res.boundingBox!;
    final boxRect = Rect.fromLTRB(
      (box.left * size.width).clamp(4.0, size.width - 4.0),
      (box.top * size.height).clamp(4.0, size.height - 4.0),
      (box.right * size.width).clamp(4.0, size.width - 4.0),
      (box.bottom * size.height).clamp(4.0, size.height - 4.0),
    );

    final boxFill = Paint()
      ..color = YoloStudioPalette.cobalt.withValues(alpha: 0.12)
      ..style = PaintingStyle.fill;
    final boxBorder = Paint()
      ..color = YoloStudioPalette.cobalt
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;

    final rrect = RRect.fromRectAndRadius(boxRect, const Radius.circular(12));
    canvas.drawRRect(rrect, boxFill);
    canvas.drawRRect(rrect, boxBorder);

    // Vùng đầu/tóc nổi bật bên trong bounding box
    if (res.headGuideBox != null) {
      final hb = res.headGuideBox!;
      final headRect = Rect.fromLTRB(
        (hb.left * size.width).clamp(4.0, size.width - 4.0),
        (hb.top * size.height).clamp(4.0, size.height - 4.0),
        (hb.right * size.width).clamp(4.0, size.width - 4.0),
        (hb.bottom * size.height).clamp(4.0, size.height - 4.0),
      );
      final headPaint = Paint()
        ..color = YoloStudioPalette.coral
        ..strokeWidth = 2.0
        ..style = PaintingStyle.stroke;
      canvas.drawRRect(
        RRect.fromRectAndRadius(headRect, const Radius.circular(10)),
        headPaint,
      );
    }

    // Nhãn gắn trên bounding box
    final pct = (box.confidence * 100).round();
    final textPainter = TextPainter(
      text: TextSpan(
        text: '${box.labelVi} · $pct%',
        style: const TextStyle(
          color: YoloStudioPalette.bgIvory,
          fontSize: 12,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout(maxWidth: size.width - 24);

    final badgeTop = math.max(8.0, boxRect.top - textPainter.height - 12);
    final badgeLeft = boxRect.left
        .clamp(8.0, math.max(8.0, size.width - textPainter.width - 20))
        .toDouble();
    final badgeRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        badgeLeft,
        badgeTop,
        textPainter.width + 16,
        textPainter.height + 8,
      ),
      const Radius.circular(999),
    );
    canvas.drawRRect(
      badgeRect,
      Paint()..color = YoloStudioPalette.cobalt,
    );
    textPainter.paint(canvas, Offset(badgeLeft + 8, badgeTop + 4));
  }

  @override
  bool shouldRepaint(covariant YoloOverlayPainter oldDelegate) {
    return oldDelegate.result != result ||
        oldDelegate.scanProgress != scanProgress ||
        oldDelegate.showMotion != showMotion;
  }
}
