import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show PlatformException, rootBundle;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'hair_color_engine.dart';
import 'hair_color_models.dart';

/// Kiểm tra thật mô hình tách tóc `hair_segmenter.tflite` bằng suy luận dummy trong Isolate.
class TfliteHealthProbe {
  static Future<({bool ok, String detail, int ms})> check() {
    return TfliteHealthProbeRunner.check();
  }
}

class AiHairColorScreen extends StatefulWidget {
  const AiHairColorScreen({super.key, this.demoMode = false});

  final bool demoMode;

  @override
  State<AiHairColorScreen> createState() => _AiHairColorScreenState();
}

class _AiHairColorScreenState extends State<AiHairColorScreen> {
  static const double _defaultIntensity = 0.75;
  static const String _disclaimerText =
      'Màu mô phỏng, thợ sẽ tư vấn khi xem tóc';

  final HairColorEngine _engine = HairColorEngine();
  final ImagePicker _picker = ImagePicker();

  int _activeImageRequestId = 0;
  int _activeBlendRequestId = 0;
  Timer? _blendDebounce;

  HairMaskResult? _maskResult;
  ui.Image? _originalImage;
  ui.Image? _dyedImage;

  HairDyePreset _selectedPreset = kHairDyePresets.first;
  double _intensity = _defaultIntensity;
  double _splitFraction = 0.5;

  bool _isSegmenting = false;
  bool _isBlending = false;
  String? _errorMessage;
  HairColorErrorKind _errorKind = HairColorErrorKind.none;
  String _sourceLabel = '';
  int? _activeSampleId;
  int _lastSegmentMs = 0;
  int _lastBlendMs = 0;

  @override
  void dispose() {
    _blendDebounce?.cancel();
    _originalImage?.dispose();
    _dyedImage?.dispose();
    unawaited(_engine.dispose());
    super.dispose();
  }

  Future<ui.Image> _decodeRgbaToUiImage(
    Uint8List rgba,
    int width,
    int height,
  ) {
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      rgba,
      width,
      height,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    return completer.future;
  }

  Future<void> _pickFromDevice(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 1440,
        maxHeight: 1440,
        imageQuality: 92,
      );
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      await _processImageBytes(
        bytes,
        label: source == ImageSource.camera ? 'Ảnh chụp trực tiếp' : 'Ảnh thư viện',
        sampleId: null,
      );
    } on PlatformException catch (e) {
      if (!mounted) return;
      final isCamera = source == ImageSource.camera;
      setState(() {
        _errorKind = HairColorErrorKind.invalidImage;
        _errorMessage = isCamera
            ? 'Không mở được camera (${e.message ?? 'chưa cấp quyền'}). Bạn có thể chọn ảnh từ thư viện hoặc dùng ảnh mẫu.'
            : 'Không truy cập được thư viện ảnh (${e.message ?? 'chưa cấp quyền'}). Bạn có thể thử ảnh mẫu ngay bên dưới.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorKind = HairColorErrorKind.invalidImage;
        _errorMessage =
            'Không thể đọc ảnh vừa chọn. Vui lòng thử ảnh khác hoặc chọn ảnh mẫu.';
      });
    }
  }

  Future<void> _loadSampleAsset(HairSampleAsset sample) async {
    try {
      final data = await rootBundle.load(sample.assetPath);
      if (!mounted) return;
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      await _processImageBytes(
        bytes,
        label: sample.label,
        sampleId: sample.id,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorKind = HairColorErrorKind.invalidImage;
        _errorMessage = 'Không tải được ${sample.label}. Vui lòng thử lại.';
      });
    }
  }

  Future<void> _processImageBytes(
    Uint8List rawBytes, {
    required String label,
    required int? sampleId,
  }) async {
    final reqId = ++_activeImageRequestId;
    ++_activeBlendRequestId;
    _blendDebounce?.cancel();
    _engine.cancelRequestsBefore(reqId);

    final validation = ImageInputGuard.validateRawBytes(rawBytes);
    if (validation.errorKind != HairColorErrorKind.none) {
      if (!mounted || reqId != _activeImageRequestId) return;
      _clearDisplayedImages();
      setState(() {
        _maskResult = null;
        _isSegmenting = false;
        _isBlending = false;
        _errorKind = validation.errorKind;
        _errorMessage = validation.messageVi;
        _sourceLabel = label;
        _activeSampleId = sampleId;
      });
      return;
    }

    setState(() {
      _isSegmenting = true;
      _isBlending = false;
      _errorKind = HairColorErrorKind.none;
      _errorMessage = null;
      _sourceLabel = label;
      _activeSampleId = sampleId;
      _maskResult = null;
      _dyedImage?.dispose();
      _dyedImage = null;
    });

    final decoded = await ImageInputGuard.decodeAndDownsample(rawBytes);
    if (!mounted || reqId != _activeImageRequestId) return;

    if (decoded == null) {
      _clearDisplayedImages();
      setState(() {
        _isSegmenting = false;
        _errorKind = HairColorErrorKind.invalidImage;
        _errorMessage =
            'Tệp ảnh bị hỏng hoặc định dạng không hợp lệ. Vui lòng chọn ảnh chân dung khác.';
      });
      return;
    }

    ui.Image? origUi;
    try {
      origUi = await _decodeRgbaToUiImage(
        decoded.rgbaBytes,
        decoded.width,
        decoded.height,
      );
    } catch (_) {
      if (!mounted || reqId != _activeImageRequestId) return;
      setState(() {
        _isSegmenting = false;
        _errorKind = HairColorErrorKind.invalidImage;
        _errorMessage = 'Không giải mã được khung ảnh để hiển thị.';
      });
      return;
    }

    if (!mounted || reqId != _activeImageRequestId) {
      origUi.dispose();
      return;
    }

    _originalImage?.dispose();
    setState(() {
      _originalImage = origUi;
    });

    final mask = await _engine.segmentHair(
      rgbaBytes: decoded.rgbaBytes,
      width: decoded.width,
      height: decoded.height,
      requestId: reqId,
    );

    if (!mounted ||
        reqId != _activeImageRequestId ||
        mask.errorKind == HairColorErrorKind.cancelled) {
      return;
    }

    if (!mask.isOk) {
      setState(() {
        _isSegmenting = false;
        _maskResult = null;
        _lastSegmentMs = mask.segmentMs;
        _errorKind = mask.errorKind;
        _errorMessage = mask.errorMessageVi ??
            'Không nhận diện được vùng tóc rõ ràng. Vui lòng chọn ảnh khác hoặc dùng ảnh mẫu.';
      });
      return;
    }

    setState(() {
      _isSegmenting = false;
      _maskResult = mask;
      _lastSegmentMs = mask.segmentMs;
      _errorKind = HairColorErrorKind.none;
      _errorMessage = null;
    });

    _scheduleBlend(immediate: true);
  }

  void _clearDisplayedImages() {
    _originalImage?.dispose();
    _originalImage = null;
    _dyedImage?.dispose();
    _dyedImage = null;
  }

  void _selectPreset(HairDyePreset preset) {
    if (_selectedPreset.id == preset.id && _dyedImage != null) return;
    setState(() {
      _selectedPreset = preset;
    });
    _scheduleBlend(immediate: true);
  }

  void _onIntensityChanged(double value) {
    setState(() {
      _intensity = value.clamp(0.0, 1.0);
    });
    _scheduleBlend(immediate: false);
  }

  void _resetIntensityToDefault() {
    setState(() {
      _intensity = _defaultIntensity;
    });
    _scheduleBlend(immediate: true);
  }

  void _scheduleBlend({required bool immediate}) {
    _blendDebounce?.cancel();
    if (_maskResult == null || !_maskResult!.isOk) return;
    if (immediate) {
      unawaited(_executeBlend());
    } else {
      _blendDebounce = Timer(const Duration(milliseconds: 65), () {
        if (mounted) {
          unawaited(_executeBlend());
        }
      });
    }
  }

  Future<void> _executeBlend() async {
    final mask = _maskResult;
    if (mask == null || !mask.isOk) return;

    final imgReqId = _activeImageRequestId;
    final blendId = ++_activeBlendRequestId;

    setState(() {
      _isBlending = true;
    });

    try {
      final result = await _engine.applyHairColor(
        maskResult: mask,
        preset: _selectedPreset,
        intensity: _intensity,
        requestId: blendId,
      );

      if (!mounted ||
          imgReqId != _activeImageRequestId ||
          blendId != _activeBlendRequestId) {
        return;
      }

      final dyedUi = await _decodeRgbaToUiImage(
        result.dyedRgba,
        result.width,
        result.height,
      );

      if (!mounted ||
          imgReqId != _activeImageRequestId ||
          blendId != _activeBlendRequestId) {
        dyedUi.dispose();
        return;
      }

      _dyedImage?.dispose();
      setState(() {
        _dyedImage = dyedUi;
        _isBlending = false;
        _lastBlendMs = result.blendMs;
      });
    } catch (_) {
      if (!mounted ||
          imgReqId != _activeImageRequestId ||
          blendId != _activeBlendRequestId) {
        return;
      }
      setState(() {
        _isBlending = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final intensityPercent = (_intensity * 100).round();
    final hasDyedResult = _originalImage != null && _dyedImage != null;

    return Scaffold(
      backgroundColor: HairColorPalette.bgIvory,
      appBar: AppBar(
        backgroundColor: HairColorPalette.bgIvory,
        foregroundColor: HairColorPalette.ink,
        elevation: 0,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Thử màu nhuộm tóc',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: HairColorPalette.ink,
              ),
            ),
            Text(
              'NHOM8 HAIR STUDIO · TFLite trên máy',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: HairColorPalette.textMuted,
              ),
            ),
          ],
        ),
        actions: [
          if (widget.demoMode && _maskResult != null)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: HairColorPalette.primarySoft,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: HairColorPalette.cobalt.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    'Tách ${_lastSegmentMs}ms · Pha ${_lastBlendMs}ms',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: HairColorPalette.ink,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            // 1. Before / After Interactive Preview
            _buildPreviewCard(hasDyedResult: hasDyedResult),
            const SizedBox(height: 12),

            // 2. Error / Warning Feedback Banner (if any)
            if (_errorMessage != null) ...[
              _buildErrorBanner(),
              const SizedBox(height: 12),
            ],

            // 3. Image Source Picker (Gallery, Camera, 2 Sample Assets)
            _buildSourceSelector(),
            const SizedBox(height: 16),

            // 4. 10 Hair Dye Presets
            _buildColorPaletteCard(),
            const SizedBox(height: 14),

            // 5. Intensity Slider 0-100% + "Về 75%"
            _buildIntensityCard(intensityPercent: intensityPercent),
            const SizedBox(height: 14),

            // 6. Mandatory Disclaimer Banner
            _buildDisclaimerBanner(),
          ],
        ),
      ),
    );
  }

  Widget _buildPreviewCard({required bool hasDyedResult}) {
    return Container(
      height: 340,
      decoration: BoxDecoration(
        color: HairColorPalette.darkOverlay,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: HairColorPalette.cobalt.withValues(alpha: 0.28),
          width: 1.5,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: _originalImage == null
          ? _buildEmptyPreview()
          : Stack(
              fit: StackFit.expand,
              children: [
                if (hasDyedResult)
                  _BeforeAfterInteractiveView(
                    beforeImage: _originalImage!,
                    afterImage: _dyedImage!,
                    splitFraction: _splitFraction,
                    presetName: _selectedPreset.name,
                    onSplitChanged: (val) {
                      setState(() => _splitFraction = val);
                    },
                  )
                else
                  RawImage(
                    image: _originalImage,
                    fit: BoxFit.contain,
                  ),

                if (_isSegmenting)
                  Container(
                    color: HairColorPalette.darkOverlay.withValues(alpha: 0.62),
                    child: const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(
                            color: HairColorPalette.coral,
                            strokeWidth: 3,
                          ),
                          SizedBox(height: 12),
                          Text(
                            'Đang tách vùng tóc bằng TFLite...',
                            style: TextStyle(
                              color: HairColorPalette.bgIvory,
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                if (_isBlending && !_isSegmenting)
                  Positioned(
                    top: 12,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: HairColorPalette.darkOverlay
                              .withValues(alpha: 0.78),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 13,
                              height: 13,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: HairColorPalette.coral,
                              ),
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Đang pha màu...',
                              style: TextStyle(
                                color: HairColorPalette.bgIvory,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                if (_sourceLabel.isNotEmpty)
                  Positioned(
                    bottom: 10,
                    left: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: HairColorPalette.darkOverlay
                            .withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        _sourceLabel,
                        style: const TextStyle(
                          color: HairColorPalette.bgIvory,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _buildEmptyPreview() {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: HairColorPalette.cobalt.withValues(alpha: 0.25),
              shape: BoxShape.circle,
              border: Border.all(
                color: HairColorPalette.coral.withValues(alpha: 0.7),
                width: 1.5,
              ),
            ),
            child: const Icon(
              Icons.color_lens_rounded,
              color: HairColorPalette.coral,
              size: 32,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Chọn ảnh để thử 10 màu nhuộm tóc',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: HairColorPalette.bgIvory,
              fontSize: 16.5,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Chụp chân dung, chọn từ thư viện hoặc thử nhanh bằng 2 ảnh mẫu có sẵn. Kéo thanh Trước / Sau để so sánh trực quan.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: HairColorPalette.bgIvory.withValues(alpha: 0.8),
              fontSize: 13,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => _loadSampleAsset(kHairSampleAssets.first),
            style: FilledButton.styleFrom(
              backgroundColor: HairColorPalette.coral,
              foregroundColor: HairColorPalette.ink,
              minimumSize: const Size(200, 46),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: const Icon(Icons.auto_awesome_rounded, size: 19),
            label: const Text(
              'Thử ngay Ảnh mẫu 1',
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorBanner() {
    final isWarning = _errorKind == HairColorErrorKind.noHairDetected;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isWarning
            ? HairColorPalette.warningSurface
            : HairColorPalette.errorSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isWarning
              ? HairColorPalette.warningBorder
              : HairColorPalette.errorBorder,
          width: 1.4,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isWarning
                ? Icons.warning_amber_rounded
                : Icons.error_outline_rounded,
            color: isWarning
                ? HairColorPalette.warningSolid
                : HairColorPalette.errorText,
            size: 22,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _errorMessage!,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: isWarning
                    ? HairColorPalette.warningText
                    : HairColorPalette.errorText,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSourceSelector() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: HairColorPalette.cardSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: HairColorPalette.dividerCobalt,
          width: 1.4,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'CHỌN ẢNH THỬ MÀU',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.6,
              color: HairColorPalette.textMuted,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => _pickFromDevice(ImageSource.gallery),
                  style: FilledButton.styleFrom(
                    backgroundColor: HairColorPalette.cobalt,
                    foregroundColor: HairColorPalette.bgIvory,
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.photo_library_rounded, size: 19),
                  label: const Text(
                    'Thư viện',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pickFromDevice(ImageSource.camera),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: HairColorPalette.bgIvory,
                    foregroundColor: HairColorPalette.ink,
                    minimumSize: const Size(0, 48),
                    side: const BorderSide(
                      color: HairColorPalette.borderStrong,
                      width: 1.5,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.photo_camera_rounded, size: 19),
                  label: const Text(
                    'Chụp ảnh',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (int i = 0; i < kHairSampleAssets.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: _SampleAssetChip(
                    sample: kHairSampleAssets[i],
                    selected: _activeSampleId == kHairSampleAssets[i].id,
                    onTap: () => _loadSampleAsset(kHairSampleAssets[i]),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildColorPaletteCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: HairColorPalette.cardSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: HairColorPalette.dividerCobalt,
          width: 1.4,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'BẢNG 10 MÀU NHUỘM',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.6,
                    color: HairColorPalette.textMuted,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: HairColorPalette.primarySoft,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: _selectedPreset.color,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 1.2),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _selectedPreset.name,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: HairColorPalette.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 10,
            children: [
              for (final preset in kHairDyePresets)
                _DyeSwatchTile(
                  preset: preset,
                  selected: preset.id == _selectedPreset.id,
                  onTap: () => _selectPreset(preset),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildIntensityCard({required int intensityPercent}) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      decoration: BoxDecoration(
        color: HairColorPalette.cardSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: HairColorPalette.dividerCobalt,
          width: 1.4,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'CƯỜNG ĐỘ NHUỘM',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.6,
                    color: HairColorPalette.textMuted,
                  ),
                ),
              ),
              Text(
                '$intensityPercent%',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: HairColorPalette.cobalt,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                onPressed: _resetIntensityToDefault,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(74, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  backgroundColor: HairColorPalette.bgIvory,
                  foregroundColor: HairColorPalette.ink,
                  side: const BorderSide(
                    color: HairColorPalette.borderStrong,
                    width: 1.2,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Text(
                  'Về 75%',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: HairColorPalette.cobalt,
              inactiveTrackColor: HairColorPalette.dividerCobalt,
              thumbColor: HairColorPalette.coral,
              overlayColor: HairColorPalette.coral.withValues(alpha: 0.2),
            ),
            child: Slider(
              value: _intensity,
              min: 0.0,
              max: 1.0,
              divisions: 100,
              label: '$intensityPercent%',
              onChanged: _onIntensityChanged,
              onChangeEnd: (_) => _scheduleBlend(immediate: true),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDisclaimerBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: HairColorPalette.subtleSand,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: HairColorPalette.cobalt.withValues(alpha: 0.2),
        ),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: 19,
            color: HairColorPalette.ink,
          ),
          SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _disclaimerText,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: HairColorPalette.ink,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Xử lý trực tiếp trên điện thoại · 0 byte ảnh gửi đi',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: HairColorPalette.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BeforeAfterInteractiveView extends StatelessWidget {
  const _BeforeAfterInteractiveView({
    required this.beforeImage,
    required this.afterImage,
    required this.splitFraction,
    required this.presetName,
    required this.onSplitChanged,
  });

  final ui.Image beforeImage;
  final ui.Image afterImage;
  final double splitFraction;
  final String presetName;
  final ValueChanged<double> onSplitChanged;

  void _updateFromLocalDx(double dx, double width) {
    if (width <= 0) return;
    onSplitChanged((dx / width).clamp(0.05, 0.95));
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final dividerX = width * splitFraction;

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (details) =>
              _updateFromLocalDx(details.localPosition.dx, width),
          onHorizontalDragUpdate: (details) =>
              _updateFromLocalDx(details.localPosition.dx, width),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Layer dưới: Ảnh Sau khi nhuộm
              RawImage(
                image: afterImage,
                fit: BoxFit.contain,
              ),

              // Layer trên (cắt trái -> dividerX): Ảnh Trước gốc
              ClipRect(
                clipper: _HorizontalSplitClipper(splitFraction),
                child: RawImage(
                  image: beforeImage,
                  fit: BoxFit.contain,
                ),
              ),

              // Đường chia dọc + nút kéo Trước / Sau
              Positioned(
                left: (dividerX - 1.5).clamp(0.0, width - 3.0),
                top: 0,
                bottom: 0,
                child: Container(
                  width: 3,
                  color: HairColorPalette.bgIvory,
                ),
              ),
              Positioned(
                left: (dividerX - 20).clamp(4.0, width - 44.0),
                top: (constraints.maxHeight / 2) - 20,
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: HairColorPalette.coral,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: HairColorPalette.bgIvory,
                      width: 2.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.35),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.compare_arrows_rounded,
                    color: HairColorPalette.ink,
                    size: 22,
                  ),
                ),
              ),

              // Nhãn Trước (trái) & Sau (phải)
              Positioned(
                top: 12,
                left: 12,
                child: _PreviewBadge(label: 'Trước'),
              ),
              Positioned(
                top: 12,
                right: 12,
                child: _PreviewBadge(
                  label: 'Sau · $presetName',
                  accent: true,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _HorizontalSplitClipper extends CustomClipper<Rect> {
  const _HorizontalSplitClipper(this.fraction);

  final double fraction;

  @override
  Rect getClip(Size size) {
    return Rect.fromLTRB(0, 0, size.width * fraction, size.height);
  }

  @override
  bool shouldReclip(_HorizontalSplitClipper oldClipper) {
    return oldClipper.fraction != fraction;
  }
}

class _PreviewBadge extends StatelessWidget {
  const _PreviewBadge({
    required this.label,
    this.accent = false,
  });

  final String label;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: accent
            ? HairColorPalette.cobalt.withValues(alpha: 0.92)
            : HairColorPalette.darkOverlay.withValues(alpha: 0.74),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: accent
              ? HairColorPalette.coral.withValues(alpha: 0.8)
              : HairColorPalette.bgIvory.withValues(alpha: 0.25),
        ),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: HairColorPalette.bgIvory,
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _SampleAssetChip extends StatelessWidget {
  const _SampleAssetChip({
    required this.sample,
    required this.selected,
    required this.onTap,
  });

  final HairSampleAsset sample;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? HairColorPalette.primarySoft : HairColorPalette.bgIvory,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected
              ? HairColorPalette.cobalt
              : HairColorPalette.dividerCobalt,
          width: selected ? 1.8 : 1.2,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: Row(
            children: [
              Icon(
                Icons.face_retouching_natural_rounded,
                size: 16,
                color: selected
                    ? HairColorPalette.cobalt
                    : HairColorPalette.textMuted,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  sample.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: selected
                        ? HairColorPalette.cobalt
                        : HairColorPalette.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DyeSwatchTile extends StatelessWidget {
  const _DyeSwatchTile({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  final HairDyePreset preset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? HairColorPalette.primarySoft : HairColorPalette.bgIvory,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected
              ? HairColorPalette.cobalt
              : HairColorPalette.dividerCobalt,
          width: selected ? 2.0 : 1.2,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: preset.color,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? HairColorPalette.coral : Colors.white,
                    width: selected ? 2.2 : 1.5,
                  ),
                ),
                child: selected
                    ? const Icon(
                        Icons.check_rounded,
                        size: 13,
                        color: Colors.white,
                      )
                    : null,
              ),
              const SizedBox(width: 7),
              Text(
                preset.name,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
                  color: selected
                      ? HairColorPalette.cobalt
                      : HairColorPalette.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
