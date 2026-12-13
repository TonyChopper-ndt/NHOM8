import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import 'yolo_inference_worker.dart';
import 'yolo_models.dart';

/// Smoke test thật cho mô hình YOLO (`assets/models/yolo_hairstyle_fp16.tflite`).
class YoloHealthProbe {
  static Future<({bool ok, String detail, int ms})> check() {
    return YoloHealthProbeRunner.check();
  }
}

enum _CameraAccessState {
  checking,
  needsPermission,
  denied,
  ready,
  hardwareUnavailable,
  sampleEmulatorMode,
}

enum _EmulatorSampleKind {
  womanLight('Mẫu 1 · Nữ (Tóc đen)', 'assets/images/sample_hair_1.png'),
  manDark('Mẫu 2 · Nam (Tóc đen)', 'assets/images/sample_hair_2.png'),
  blankWall('Tường trống (Test xóa nhãn)', null),
  lowLight('Thiếu sáng (Test xóa nhãn)', null);

  final String label;
  final String? assetPath;
  const _EmulatorSampleKind(this.label, this.assetPath);
}

/// Màn hình Nhận diện kiểu tóc / vùng đầu trực tiếp bằng Camera + YOLO + TFLite on-device.
class AiCameraYoloScreen extends StatefulWidget {
  final bool demoMode;
  final void Function(String styleNameVi)? onBookWithStyle;

  const AiCameraYoloScreen({
    super.key,
    this.demoMode = false,
    this.onBookWithStyle,
  });

  @override
  State<AiCameraYoloScreen> createState() => _AiCameraYoloScreenState();
}

class _AiCameraYoloScreenState extends State<AiCameraYoloScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  final YoloInferenceWorker _worker = YoloInferenceWorker();
  late final AnimationController _scanController;

  late bool _demoMode;
  _CameraAccessState _accessState = _CameraAccessState.checking;
  String? _errorMessage;

  List<CameraDescription> _cameras = const [];
  int _selectedCameraIdx = 0;
  CameraController? _cameraController;

  bool _isInferring = false;
  bool _isSwitchingCamera = false;
  bool _isDisposed = false;
  bool _isDialogOpen = false;
  int _lastSentEpochMs = 0;

  YoloInferenceResult _result = YoloInferenceResult.initial();

  // Dữ liệu phục vụ Chế độ ảnh mẫu (Emulator)
  _EmulatorSampleKind _selectedSample = _EmulatorSampleKind.womanLight;
  Uint8List? _sampleEncodedBytes;
  ui.Image? _syntheticSampleImage;
  bool _isRunningSample = false;

  @override
  void initState() {
    super.initState();
    _demoMode = widget.demoMode;
    WidgetsBinding.instance.addObserver(this);

    _scanController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat(reverse: true);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _bootstrap();
    });
  }

  @override
  void didUpdateWidget(covariant AiCameraYoloScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.demoMode != widget.demoMode) {
      setState(() => _demoMode = widget.demoMode);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_isDisposed) return;
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      unawaited(_releaseCameraOnly());
    } else if (state == AppLifecycleState.resumed &&
        _accessState != _CameraAccessState.sampleEmulatorMode) {
      unawaited(_resumeCameraIfPermitted());
    }
  }

  Future<void> _bootstrap() async {
    await _worker.initialize();
    if (!mounted || _isDisposed) return;

    if (!_worker.isReady) {
      setState(() {
        _errorMessage = _worker.initError ??
            'Không tải được tệp mô hình YOLO trên máy (yolo_hairstyle_fp16.tflite).';
        _result = YoloInferenceResult(
          status: YoloStatus.modelUnavailable,
          labelVi: 'Chưa xác định',
          confidence: 0.0,
          hintVi: _errorMessage!,
          inferenceMs: 0,
          effectiveFps: 0.0,
          rawTopLabel: 'model_unavailable',
          rawTopConfidence: 0.0,
          boundingBox: null,
          headGuideBox: null,
          modelShapeSummary: _worker.modelShapeSummary,
          isCocoPersonMode: false,
        );
      });
    } else {
      setState(() {
        _result = YoloInferenceResult.initial(
          modelShapeSummary: _worker.modelShapeSummary,
        );
      });
    }

    await _checkPermissionAndStartCamera(askRationaleIfNeeded: true);
  }

  Future<void> _resumeCameraIfPermitted() async {
    try {
      final status = await Permission.camera.status;
      if (!mounted || _isDisposed) return;
      if (status.isGranted && _cameraController == null) {
        await _initCameraHardware();
      }
    } catch (_) {}
  }

  Future<void> _checkPermissionAndStartCamera({
    required bool askRationaleIfNeeded,
  }) async {
    try {
      var status = await Permission.camera.status;
      if (!mounted || _isDisposed) return;

      if (status.isGranted) {
        await _initCameraHardware();
        return;
      }

      if (status.isPermanentlyDenied || status.isRestricted) {
        setState(() {
          _accessState = _CameraAccessState.denied;
          _errorMessage =
              'Ứng dụng chưa có quyền Camera. Hãy mở Cài đặt thiết bị để cấp quyền, hoặc thử Chế độ ảnh mẫu (Emulator).';
        });
        return;
      }

      if (askRationaleIfNeeded) {
        final allowRequest = await _showPermissionRationaleDialog();
        if (!mounted || _isDisposed) return;
        if (!allowRequest) {
          setState(() {
            _accessState = _CameraAccessState.needsPermission;
            _errorMessage =
                'Bạn đã hoãn cấp quyền Camera. Ứng dụng chỉ xử lý trực tiếp trên máy (0 byte ảnh gửi đi).';
          });
          return;
        }
      }

      status = await Permission.camera.request();
      if (!mounted || _isDisposed) return;

      if (status.isGranted) {
        await _initCameraHardware();
      } else {
        setState(() {
          _accessState = _CameraAccessState.denied;
          _errorMessage =
              'Bạn đã từ chối quyền Camera. Bạn có thể mở Cài đặt hoặc dùng Chế độ ảnh mẫu (Emulator) để kiểm tra YOLO.';
        });
      }
    } catch (e) {
      if (!mounted || _isDisposed) return;
      setState(() {
        _accessState = _CameraAccessState.hardwareUnavailable;
        _errorMessage = 'Không kiểm tra được quyền Camera trên thiết bị này: $e';
      });
    }
  }

  Future<bool> _showPermissionRationaleDialog() async {
    if (_isDialogOpen || !mounted) return false;
    _isDialogOpen = true;
    try {
      final res = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          backgroundColor: YoloStudioPalette.cardSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          title: const Text(
            'Cho phép dùng Camera?',
            style: TextStyle(
              color: YoloStudioPalette.ink,
              fontWeight: FontWeight.w800,
              fontSize: 19,
            ),
          ),
          content: const Text(
            'Ứng dụng cần quyền Camera để nhận diện trực tiếp trên điện thoại bằng mô hình YOLO. Hình ảnh chỉ xử lý tạm trên máy, 0 byte ảnh được lưu hay gửi ra ngoài.',
            style: TextStyle(
              color: YoloStudioPalette.textSecondary,
              fontSize: 14.5,
              height: 1.45,
            ),
          ),
          actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          actions: [
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(88, 48),
                foregroundColor: YoloStudioPalette.textMuted,
              ),
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text(
                'Để sau',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(112, 48),
                backgroundColor: YoloStudioPalette.coral,
                foregroundColor: YoloStudioPalette.ink,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text(
                'Tiếp tục',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      );
      return res ?? false;
    } finally {
      _isDialogOpen = false;
    }
  }

  Future<void> _initCameraHardware({int? preferredIdx}) async {
    setState(() {
      _accessState = _CameraAccessState.checking;
      _errorMessage = null;
    });

    try {
      await _releaseCameraOnly();
      if (!mounted || _isDisposed) return;

      _cameras = await availableCameras();
      if (!mounted || _isDisposed) return;

      if (_cameras.isEmpty) {
        setState(() {
          _accessState = _CameraAccessState.hardwareUnavailable;
          _errorMessage =
              'Thiết bị hoặc Emulator hiện không có camera khả dụng. Hãy bật Chế độ ảnh mẫu (Emulator) để chạy suy luận YOLO thật.';
        });
        return;
      }

      if (preferredIdx != null &&
          preferredIdx >= 0 &&
          preferredIdx < _cameras.length) {
        _selectedCameraIdx = preferredIdx;
      } else {
        final frontIdx = _cameras.indexWhere(
          (c) => c.lensDirection == CameraLensDirection.front,
        );
        _selectedCameraIdx = frontIdx >= 0 ? frontIdx : 0;
      }

      final desc = _cameras[_selectedCameraIdx];
      final controller = CameraController(
        desc,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: Platform.isIOS
            ? ImageFormatGroup.bgra8888
            : ImageFormatGroup.yuv420,
      );

      await controller.initialize();
      if (!mounted || _isDisposed) {
        await controller.dispose();
        return;
      }

      _cameraController = controller;
      _worker.resetSmoothing();

      await controller.startImageStream(_onCameraImage);
      if (!mounted || _isDisposed) return;

      setState(() {
        _accessState = _CameraAccessState.ready;
      });
    } catch (e) {
      await _releaseCameraOnly();
      if (!mounted || _isDisposed) return;
      setState(() {
        _accessState = _CameraAccessState.hardwareUnavailable;
        _errorMessage =
            'Không mở được camera thiết bị ($e). Bạn có thể đóng app khác đang dùng camera hoặc chuyển sang Chế độ ảnh mẫu (Emulator).';
      });
    }
  }

  Future<void> _releaseCameraOnly() async {
    final controller = _cameraController;
    _cameraController = null;
    _isInferring = false;
    if (controller == null) return;
    try {
      if (controller.value.isStreamingImages) {
        await controller.stopImageStream();
      }
    } catch (_) {}
    try {
      await controller.dispose();
    } catch (_) {}
  }

  void _onCameraImage(CameraImage image) {
    if (_isDisposed ||
        !mounted ||
        _accessState != _CameraAccessState.ready ||
        _isSwitchingCamera ||
        !_worker.isReady) {
      return;
    }

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (_isInferring || (nowMs - _lastSentEpochMs) < 130) {
      return;
    }

    _isInferring = true;
    _lastSentEpochMs = nowMs;

    final int formatGroup;
    if (image.format.group == ImageFormatGroup.bgra8888) {
      formatGroup = 2;
    } else if (image.format.group == ImageFormatGroup.nv21) {
      formatGroup = 1;
    } else {
      formatGroup = 0;
    }

    final planes = image.planes.map((p) {
      final copied = Uint8List.fromList(p.bytes);
      return YoloPlaneTransfer(
        bytes: TransferableTypedData.fromList([copied]),
        bytesPerRow: p.bytesPerRow,
        bytesPerPixel: p.bytesPerPixel,
      );
    }).toList(growable: false);

    final desc = _cameras[_selectedCameraIdx];
    final isFront = desc.lensDirection == CameraLensDirection.front;

    _worker
        .inferCameraFrame(
      width: image.width,
      height: image.height,
      formatRawGroup: formatGroup,
      planes: planes,
      sensorOrientation: desc.sensorOrientation,
      isFrontCamera: isFront,
    )
        .then((res) {
      _isInferring = false;
      if (!mounted ||
          _isDisposed ||
          _accessState != _CameraAccessState.ready ||
          res == null) {
        return;
      }
      setState(() => _result = res);
    }).catchError((_) {
      _isInferring = false;
    });
  }

  Future<void> _switchCamera() async {
    if (_isSwitchingCamera || _accessState == _CameraAccessState.sampleEmulatorMode) {
      return;
    }
    if (_cameras.length < 2) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Thiết bị hiện chỉ có 1 camera khả dụng.'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    setState(() => _isSwitchingCamera = true);
    try {
      final currentDir = _cameras[_selectedCameraIdx].lensDirection;
      final targetDir = currentDir == CameraLensDirection.front
          ? CameraLensDirection.back
          : CameraLensDirection.front;
      var nextIdx = _cameras.indexWhere((c) => c.lensDirection == targetDir);
      if (nextIdx < 0) {
        nextIdx = (_selectedCameraIdx + 1) % _cameras.length;
      }

      // Xóa nhãn cũ khi đổi ống kính
      _result = YoloInferenceResult.initial(
        modelShapeSummary: _worker.modelShapeSummary,
      );
      await _initCameraHardware(preferredIdx: nextIdx);
    } finally {
      if (mounted && !_isDisposed) {
        setState(() => _isSwitchingCamera = false);
      }
    }
  }

  Future<void> _enterEmulatorSampleMode() async {
    await _releaseCameraOnly();
    if (!mounted || _isDisposed) return;
    setState(() {
      _accessState = _CameraAccessState.sampleEmulatorMode;
      _errorMessage = null;
      _result = YoloInferenceResult.initial(
        modelShapeSummary: _worker.modelShapeSummary,
      );
    });
    await _runEmulatorSample(_selectedSample);
  }

  Future<void> _exitEmulatorSampleMode() async {
    _disposeSyntheticImage();
    setState(() {
      _sampleEncodedBytes = null;
      _result = YoloInferenceResult.initial(
        modelShapeSummary: _worker.modelShapeSummary,
      );
    });
    await _checkPermissionAndStartCamera(askRationaleIfNeeded: true);
  }

  Future<void> _runEmulatorSample(_EmulatorSampleKind sample) async {
    if (_isRunningSample || _isDisposed) return;
    setState(() {
      _selectedSample = sample;
      _isRunningSample = true;
    });

    try {
      if (!_worker.isReady) {
        await _worker.initialize();
      }
      if (!_worker.isReady) {
        if (!mounted || _isDisposed) return;
        setState(() {
          _result = YoloInferenceResult(
            status: YoloStatus.modelUnavailable,
            labelVi: 'Chưa xác định',
            confidence: 0.0,
            hintVi: _worker.initError ?? 'Thiếu tệp mô hình YOLO trên máy.',
            inferenceMs: 0,
            effectiveFps: 0.0,
            rawTopLabel: 'model_unavailable',
            rawTopConfidence: 0.0,
            boundingBox: null,
            headGuideBox: null,
            modelShapeSummary: _worker.modelShapeSummary,
            isCocoPersonMode: false,
          );
        });
        return;
      }

      if (sample.assetPath != null) {
        final data = await rootBundle.load(sample.assetPath!);
        final bytes = data.buffer.asUint8List(
          data.offsetInBytes,
          data.lengthInBytes,
        );
        _disposeSyntheticImage();
        if (mounted && !_isDisposed) {
          setState(() => _sampleEncodedBytes = bytes);
        }
        final res = await _worker.inferEncodedOrRgba(encodedImageBytes: bytes);
        if (!mounted || _isDisposed || res == null) return;
        setState(() => _result = res);
      } else {
        // Tạo khung hình thử thật (tường trống hoặc thiếu sáng) và đưa qua chính Worker YOLO TFLite
        const w = 320;
        const h = 320;
        final rgba = Uint8List(w * h * 4);
        final isDark = sample == _EmulatorSampleKind.lowLight;
        final r = isDark ? 16 : 216;
        final g = isDark ? 18 : 211;
        final b = isDark ? 26 : 200;
        for (int i = 0; i < rgba.length; i += 4) {
          rgba[i] = r;
          rgba[i + 1] = g;
          rgba[i + 2] = b;
          rgba[i + 3] = 255;
        }

        final uiImg = await _buildUiImageFromRgba(rgba, w, h);
        if (!mounted || _isDisposed) {
          uiImg.dispose();
          return;
        }
        _disposeSyntheticImage();
        setState(() {
          _sampleEncodedBytes = null;
          _syntheticSampleImage = uiImg;
        });

        final res = await _worker.inferEncodedOrRgba(
          rgbaBytes: rgba,
          width: w,
          height: h,
        );
        if (!mounted || _isDisposed || res == null) return;
        setState(() => _result = res);
      }
    } catch (e) {
      if (!mounted || _isDisposed) return;
      setState(() {
        _result = YoloInferenceResult(
          status: YoloStatus.unknownEmptyOrBlurry,
          labelVi: 'Chưa xác định',
          confidence: 0.0,
          hintVi: 'Không đọc được ảnh mẫu: $e',
          inferenceMs: 0,
          effectiveFps: 0.0,
          rawTopLabel: 'sample_error',
          rawTopConfidence: 0.0,
          boundingBox: null,
          headGuideBox: null,
          modelShapeSummary: _worker.modelShapeSummary,
          isCocoPersonMode: false,
        );
      });
    } finally {
      if (mounted && !_isDisposed) {
        setState(() => _isRunningSample = false);
      }
    }
  }

  Future<ui.Image> _buildUiImageFromRgba(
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

  void _disposeSyntheticImage() {
    _syntheticSampleImage?.dispose();
    _syntheticSampleImage = null;
  }

  @override
  void dispose() {
    _isDisposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _scanController.dispose();
    _disposeSyntheticImage();
    unawaited(_releaseCameraOnly());
    unawaited(_worker.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    return Scaffold(
      backgroundColor: YoloStudioPalette.bgIvory,
      appBar: AppBar(
        backgroundColor: YoloStudioPalette.bgIvory,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: Semantics(
          label: 'Quay lại',
          button: true,
          child: IconButton(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(Icons.arrow_back, color: YoloStudioPalette.ink),
            tooltip: 'Quay lại',
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ),
        title: const Text(
          'Nhận diện kiểu tóc',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: YoloStudioPalette.ink,
            fontWeight: FontWeight.w800,
            fontSize: 18,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Semantics(
              label: 'Bật hoặc tắt thông số trình diễn YOLO',
              toggled: _demoMode,
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => setState(() => _demoMode = !_demoMode),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _demoMode
                        ? YoloStudioPalette.cobalt
                        : YoloStudioPalette.cardSurface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: _demoMode
                          ? YoloStudioPalette.cobalt
                          : YoloStudioPalette.borderStrong,
                      width: 1.5,
                    ),
                  ),
                  child: Text(
                    _demoMode ? 'Demo: Bật' : 'Demo: Tắt',
                    style: TextStyle(
                      color: _demoMode
                          ? YoloStudioPalette.bgIvory
                          : YoloStudioPalette.ink,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildCameraViewport(disableAnimations),
              const SizedBox(height: 14),
              if (_accessState == _CameraAccessState.sampleEmulatorMode) ...[
                _buildEmulatorSampleControls(),
                const SizedBox(height: 14),
              ],
              _buildResultCard(),
              const SizedBox(height: 12),
              _buildActionControls(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCameraViewport(bool disableAnimations) {
    return AspectRatio(
      aspectRatio: 3 / 4,
      child: Container(
        decoration: BoxDecoration(
          color: YoloStudioPalette.cameraBg,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: YoloStudioPalette.cobalt.withValues(alpha: 0.35),
            width: 2,
          ),
          boxShadow: [
            BoxShadow(
              color: YoloStudioPalette.ink.withValues(alpha: 0.16),
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            _buildViewportContent(),
            if (_accessState == _CameraAccessState.ready ||
                _accessState == _CameraAccessState.sampleEmulatorMode)
              AnimatedBuilder(
                animation: _scanController,
                builder: (context, _) {
                  return CustomPaint(
                    painter: YoloOverlayPainter(
                      result: _result,
                      scanProgress: _scanController.value,
                      showMotion: !disableAnimations,
                    ),
                  );
                },
              ),
            if (_demoMode)
              Positioned(
                top: 12,
                left: 12,
                right: 12,
                child: _buildDemoTelemetryPill(),
              ),
            Positioned(
              left: 12,
              right: 12,
              bottom: 12,
              child: Center(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: YoloStudioPalette.cameraBg.withValues(alpha: 0.84),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: YoloStudioPalette.bgIvory.withValues(alpha: 0.25),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.lock_outline,
                        size: 14,
                        color: YoloStudioPalette.bgIvory,
                      ),
                      SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Xử lý trực tiếp trên máy · 0 byte gửi đi',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: YoloStudioPalette.bgIvory,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildViewportContent() {
    switch (_accessState) {
      case _CameraAccessState.ready:
        final controller = _cameraController;
        if (controller == null || !controller.value.isInitialized) {
          return _buildLoadingView('Đang khởi động camera trên máy...');
        }
        final previewSize = controller.value.previewSize;
        if (previewSize == null) {
          return CameraPreview(controller);
        }
        // Android previewSize trả theo hướng ngang; quy đổi sang tỉ lệ dọc
        final portraitRatio = previewSize.height / previewSize.width;
        return FittedBox(
          fit: BoxFit.cover,
          clipBehavior: Clip.hardEdge,
          child: SizedBox(
            width: 300,
            height: 300 / portraitRatio,
            child: CameraPreview(controller),
          ),
        );

      case _CameraAccessState.sampleEmulatorMode:
        if (_sampleEncodedBytes != null) {
          return Image.memory(
            _sampleEncodedBytes!,
            fit: BoxFit.cover,
            gaplessPlayback: true,
          );
        }
        if (_syntheticSampleImage != null) {
          return RawImage(
            image: _syntheticSampleImage,
            fit: BoxFit.cover,
          );
        }
        return _buildLoadingView('Đang chạy suy luận YOLO trên ảnh mẫu...');

      case _CameraAccessState.checking:
        return _buildLoadingView('Đang khởi động camera và tải mô hình AI...');

      case _CameraAccessState.needsPermission:
      case _CameraAccessState.denied:
      case _CameraAccessState.hardwareUnavailable:
        return _buildUnavailableView();
    }
  }

  Widget _buildLoadingView(String text) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(
              color: YoloStudioPalette.coral,
            ),
            const SizedBox(height: 16),
            Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: YoloStudioPalette.bgIvory,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUnavailableView() {
    final isDenied = _accessState == _CameraAccessState.denied;
    final isNeedsPerm = _accessState == _CameraAccessState.needsPermission;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                color: YoloStudioPalette.coral.withValues(alpha: 0.18),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isDenied || isNeedsPerm
                    ? Icons.no_photography_outlined
                    : Icons.videocam_off_outlined,
                color: YoloStudioPalette.coral,
                size: 30,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              isDenied || isNeedsPerm
                  ? 'Chưa có quyền truy cập Camera'
                  : 'Camera chưa sẵn sàng',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: YoloStudioPalette.bgIvory,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _errorMessage ??
                  'Ứng dụng cần quyền Camera để nhận diện trực tiếp trên máy.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: YoloStudioPalette.bgIvory.withValues(alpha: 0.88),
                fontSize: 13.5,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                if (isDenied)
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(140, 48),
                      backgroundColor: YoloStudioPalette.coral,
                      foregroundColor: YoloStudioPalette.ink,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () => openAppSettings(),
                    icon: const Icon(Icons.settings, size: 18),
                    label: const Text(
                      'Mở Cài đặt',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                if (isNeedsPerm)
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(150, 48),
                      backgroundColor: YoloStudioPalette.coral,
                      foregroundColor: YoloStudioPalette.ink,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () => _checkPermissionAndStartCamera(
                      askRationaleIfNeeded: false,
                    ),
                    icon: const Icon(Icons.camera_alt_outlined, size: 18),
                    label: const Text(
                      'Cấp quyền Camera',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                if (!isDenied && !isNeedsPerm)
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(120, 48),
                      backgroundColor: YoloStudioPalette.coral,
                      foregroundColor: YoloStudioPalette.ink,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () => _initCameraHardware(),
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text(
                      'Thử lại',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(120, 48),
                    foregroundColor: YoloStudioPalette.bgIvory,
                    side: BorderSide(
                      color: YoloStudioPalette.bgIvory.withValues(alpha: 0.6),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.arrow_back, size: 18),
                  label: const Text(
                    'Quay lại',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDemoTelemetryPill() {
    final confPct = (_result.rawTopConfidence * 100).round();
    final fpsText = _result.effectiveFps > 0
        ? _result.effectiveFps.toStringAsFixed(1)
        : '—';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: YoloStudioPalette.cameraBg.withValues(alpha: 0.86),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: YoloStudioPalette.coral.withValues(alpha: 0.7),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'YOLOv8n TFLite · $fpsText FPS · ${_result.inferenceMs} ms · 0 byte gửi đi',
            style: const TextStyle(
              color: YoloStudioPalette.bgIvory,
              fontSize: 12,
              fontWeight: FontWeight.w800,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'raw: ${_result.rawTopLabel} ($confPct%) · ${_result.modelShapeSummary}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: YoloStudioPalette.bgIvory.withValues(alpha: 0.85),
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmulatorSampleControls() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: YoloStudioPalette.cardSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: YoloStudioPalette.dividerCobalt, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.science_outlined,
                size: 18,
                color: YoloStudioPalette.cobalt,
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Chế độ ảnh mẫu (Emulator — chạy YOLO TFLite thật)',
                  style: TextStyle(
                    color: YoloStudioPalette.ink,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (_isRunningSample)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _EmulatorSampleKind.values.map((sample) {
              final selected = sample == _selectedSample;
              return ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: ChoiceChip(
                  label: Text(
                    sample.label,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: selected
                          ? YoloStudioPalette.bgIvory
                          : YoloStudioPalette.ink,
                    ),
                  ),
                  selected: selected,
                  selectedColor: YoloStudioPalette.cobalt,
                  backgroundColor: YoloStudioPalette.subtleSand,
                  side: BorderSide(
                    color: selected
                        ? YoloStudioPalette.cobalt
                        : YoloStudioPalette.borderStrong,
                  ),
                  showCheckmark: false,
                  onSelected: _isRunningSample
                      ? null
                      : (_) => _runEmulatorSample(sample),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildResultCard() {
    final recognized = _result.isRecognized;
    final isModelErr = _result.status == YoloStatus.modelUnavailable;
    final pct = (_result.confidence * 100).round();

    final Color bgColor;
    final Color borderColor;
    final Color tagColor;
    if (isModelErr) {
      bgColor = YoloStudioPalette.errorSurface;
      borderColor = YoloStudioPalette.errorBorder;
      tagColor = YoloStudioPalette.errorText;
    } else if (recognized) {
      bgColor = YoloStudioPalette.successSurface;
      borderColor = YoloStudioPalette.successBorder;
      tagColor = YoloStudioPalette.successText;
    } else {
      bgColor = YoloStudioPalette.warningSurface;
      borderColor = YoloStudioPalette.warningBorder;
      tagColor = YoloStudioPalette.warningText;
    }

    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: borderColor, width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'KẾT QUẢ NHẬN DIỆN TRỰC TIẾP',
                  style: TextStyle(
                    color: tagColor,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.6,
                  ),
                ),
                const Spacer(),
                if (_result.inferenceMs > 0)
                  Text(
                    '${_result.inferenceMs} ms',
                    style: TextStyle(
                      color: tagColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (recognized) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      _result.labelVi,
                      style: const TextStyle(
                        color: YoloStudioPalette.ink,
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: YoloStudioPalette.successSolid,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$pct%',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: _result.confidence.clamp(0.0, 1.0),
                  minHeight: 8,
                  backgroundColor: Colors.white.withValues(alpha: 0.8),
                  color: YoloStudioPalette.successSolid,
                ),
              ),
              if (_result.hairAnalysisSummary != null &&
                  _result.hairAnalysisSummary!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.88),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: YoloStudioPalette.successBorder,
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.auto_awesome_outlined,
                        size: 16,
                        color: YoloStudioPalette.cobalt,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _result.hairAnalysisSummary!,
                          style: const TextStyle(
                            color: YoloStudioPalette.ink,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                _result.hintVi,
                style: const TextStyle(
                  color: YoloStudioPalette.textSecondary,
                  fontSize: 12.5,
                  height: 1.4,
                ),
              ),
              if (_result.hasHairstyleClassification &&
                  widget.onBookWithStyle != null) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      backgroundColor: YoloStudioPalette.cobalt,
                      foregroundColor: YoloStudioPalette.bgIvory,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () => widget.onBookWithStyle!(_result.labelVi),
                    icon: const Icon(Icons.calendar_today_outlined, size: 18),
                    label: Text(
                      'Đặt lịch kiểu ${_result.labelVi}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
              ],
            ] else ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isModelErr ? 'Không tải được mô hình AI' : 'Chưa xác định',
                      style: TextStyle(
                        color: tagColor,
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: borderColor),
                    ),
                    child: Text(
                      isModelErr ? 'Lỗi mô hình' : 'Đã xóa nhãn cũ',
                      style: TextStyle(
                        color: tagColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                _result.hintVi,
                style: const TextStyle(
                  color: YoloStudioPalette.textSecondary,
                  fontSize: 13.5,
                  height: 1.45,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildActionControls() {
    final isSampleMode = _accessState == _CameraAccessState.sampleEmulatorMode;
    final activeCamLabel = (_cameras.isNotEmpty &&
            _selectedCameraIdx < _cameras.length &&
            _cameras[_selectedCameraIdx].lensDirection ==
                CameraLensDirection.front)
        ? 'Trước'
        : 'Sau';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!isSampleMode && _accessState == _CameraAccessState.ready)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                backgroundColor: YoloStudioPalette.cardSurface,
                foregroundColor: YoloStudioPalette.ink,
                side: const BorderSide(
                  color: YoloStudioPalette.borderStrong,
                  width: 1.5,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              onPressed: _isSwitchingCamera ? null : _switchCamera,
              icon: _isSwitchingCamera
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.cameraswitch_outlined),
              label: Text(
                'Đổi camera (Đang dùng: $activeCamLabel)',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14.5,
                ),
              ),
            ),
          ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            backgroundColor: isSampleMode
                ? YoloStudioPalette.cobalt
                : YoloStudioPalette.coral,
            foregroundColor: isSampleMode
                ? YoloStudioPalette.bgIvory
                : YoloStudioPalette.ink,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          onPressed: isSampleMode
              ? _exitEmulatorSampleMode
              : _enterEmulatorSampleMode,
          icon: Icon(
            isSampleMode
                ? Icons.videocam_outlined
                : Icons.photo_library_outlined,
          ),
          label: Text(
            isSampleMode
                ? 'Quay lại Camera trực tiếp'
                : 'Chế độ ảnh mẫu (Emulator)',
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 15,
            ),
          ),
        ),
      ],
    );
  }
}
