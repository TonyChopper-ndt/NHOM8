import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart' show rootBundle;
import 'package:tflite_flutter/tflite_flutter.dart';

import 'hair_color_models.dart';

const String kHairSegmenterAssetPath = 'assets/models/hair_segmenter.tflite';
const int kMaxImageBytes = 10 * 1024 * 1024; // 10 MB
const int kMaxImageDimension = 1080; // Chống OOM ảnh 8000x6000
const double kMinHairAreaRatio = 0.02; // >= 2%

/// Smoke test thật cho `assets/models/hair_segmenter.tflite` bằng `tflite_flutter`.
class TfliteHealthProbeRunner {
  static Future<({bool ok, String detail, int ms})> check() async {
    final sw = Stopwatch()..start();
    try {
      final modelData = await rootBundle.load(kHairSegmenterAssetPath);
      final bytes = modelData.buffer.asUint8List(
        modelData.offsetInBytes,
        modelData.lengthInBytes,
      );
      final transferable = TransferableTypedData.fromList([bytes]);

      final probeResult = await Isolate.run(() {
        Interpreter? interpreter;
        InterpreterOptions? options;
        try {
          options = InterpreterOptions()..threads = 2;
          final rawBytes = transferable.materialize().asUint8List();
          interpreter = Interpreter.fromBuffer(rawBytes, options: options);

          final inputTensor = interpreter.getInputTensor(0);
          final outputTensor = interpreter.getOutputTensor(0);
          final inShape = inputTensor.shape;
          final outShape = outputTensor.shape;

          if (inShape.length != 4 ||
              inShape[3] < 3 ||
              outShape.length != 4 ||
              outShape[3] < 2) {
            return (
              ok: false,
              detail:
                  'Shape tensor hair_segmenter.tflite không hợp lệ ($inShape → $outShape).',
            );
          }

          // Chạy 1 tensor dummy đúng shape động (chuẩn [1, 512, 512, 4])
          final dummyBytes = Uint8List(inputTensor.numBytes());
          interpreter.runInference([dummyBytes]);
          final outView = interpreter.getOutputTensor(0).data;
          if (outView.isEmpty) {
            return (
              ok: false,
              detail: 'Tensor đầu ra hair_segmenter.tflite rỗng.',
            );
          }

          return (
            ok: true,
            detail:
                'Đã nạp · hair_segmenter.tflite ($inShape → $outShape)',
          );
        } catch (e) {
          return (
            ok: false,
            detail: 'Lỗi nạp hoặc chạy thử hair_segmenter.tflite: $e',
          );
        } finally {
          if (interpreter != null && !interpreter.isDeleted) {
            interpreter.close();
          }
          options?.delete();
        }
      });

      sw.stop();
      return (
        ok: probeResult.ok,
        detail: probeResult.detail,
        ms: sw.elapsedMilliseconds,
      );
    } catch (e) {
      sw.stop();
      return (
        ok: false,
        detail: 'Thiếu tệp hoặc lỗi đọc $kHairSegmenterAssetPath: $e',
        ms: sw.elapsedMilliseconds,
      );
    }
  }
}

/// Dữ liệu ảnh RGBA đã hạ mẫu <= 1080 px sẵn sàng truyền sang Isolate.
class DecodedPortraitImage {
  final int width;
  final int height;
  final Uint8List rgbaBytes;

  const DecodedPortraitImage({
    required this.width,
    required this.height,
    required this.rgbaBytes,
  });
}

/// Kiểm tra kích thước & magic bytes trước khi giải mã ảnh để tránh OOM/crash.
class ImageInputGuard {
  static ({HairColorErrorKind errorKind, String? messageVi}) validateRawBytes(
    Uint8List bytes,
  ) {
    if (bytes.isEmpty) {
      return (
        errorKind: HairColorErrorKind.invalidImage,
        messageVi: 'Tệp ảnh trống hoặc không đọc được dữ liệu.',
      );
    }
    if (bytes.length > kMaxImageBytes) {
      return (
        errorKind: HairColorErrorKind.fileTooLarge,
        messageVi:
            'Ảnh vượt quá dung lượng tối đa 10 MB. Vui lòng chọn ảnh nhẹ hơn hoặc dùng ảnh mẫu.',
      );
    }

    final isJpeg = bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF;
    final isPng = bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47;
    final isWebp = bytes.length >= 12 &&
        bytes[0] == 0x52 && // R
        bytes[1] == 0x49 && // I
        bytes[2] == 0x46 && // F
        bytes[3] == 0x46 && // F
        bytes[8] == 0x57 && // W
        bytes[9] == 0x45 && // E
        bytes[10] == 0x42 && // B
        bytes[11] == 0x50; // P

    if (!isJpeg && !isPng && !isWebp) {
      return (
        errorKind: HairColorErrorKind.invalidImage,
        messageVi:
            'Không đọc được tệp ảnh này (chỉ hỗ trợ JPG, PNG, WEBP hợp lệ). Vui lòng chọn ảnh khác.',
      );
    }

    return (errorKind: HairColorErrorKind.none, messageVi: null);
  }

  /// Giải mã & hạ mẫu ngay bằng codec hệ thống (`max <= 1080 px`) để chống OOM ảnh 8000×6000 px.
  static Future<DecodedPortraitImage?> decodeAndDownsample(
    Uint8List encodedBytes,
  ) async {
    ui.ImmutableBuffer? buffer;
    ui.ImageDescriptor? descriptor;
    ui.Codec? codec;
    ui.FrameInfo? frame;
    try {
      buffer = await ui.ImmutableBuffer.fromUint8List(encodedBytes);
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      final origW = descriptor.width;
      final origH = descriptor.height;
      if (origW <= 0 || origH <= 0) return null;

      int targetW = origW;
      int targetH = origH;
      final maxSide = math.max(origW, origH);
      if (maxSide > kMaxImageDimension) {
        final scale = kMaxImageDimension / maxSide;
        targetW = math.max(1, (origW * scale).round());
        targetH = math.max(1, (origH * scale).round());
      }

      codec = await descriptor.instantiateCodec(
        targetWidth: targetW,
        targetHeight: targetH,
      );
      frame = await codec.getNextFrame();
      final byteData = await frame.image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      if (byteData == null) return null;

      final rgba = Uint8List.fromList(
        byteData.buffer.asUint8List(
          byteData.offsetInBytes,
          byteData.lengthInBytes,
        ),
      );
      return DecodedPortraitImage(
        width: frame.image.width,
        height: frame.image.height,
        rgbaBytes: rgba,
      );
    } catch (_) {
      return null;
    } finally {
      frame?.image.dispose();
      codec?.dispose();
      descriptor?.dispose();
      buffer?.dispose();
    }
  }
}

/// Engine tách tóc TFLite (`hair_segmenter.tflite`) chạy trong Worker Isolate riêng + hủy theo `requestId`.
class HairColorEngine {
  Isolate? _isolate;
  ReceivePort? _receivePort;
  SendPort? _workerSendPort;
  Completer<void>? _initCompleter;

  bool _isDisposed = false;
  bool _isReady = false;
  String? _initError;
  String _modelShapeSummary = '';
  int _latestAllowedRequestId = 0;

  final Map<int, Completer<HairMaskResult>> _pendingMasks = {};

  bool get isReady => _isReady;
  String? get initError => _initError;
  String get modelShapeSummary => _modelShapeSummary;

  Future<void> initialize() async {
    if (_isDisposed || _initCompleter != null) {
      return _initCompleter?.future ?? Future.value();
    }
    _initCompleter = Completer<void>();

    try {
      final modelData = await rootBundle.load(kHairSegmenterAssetPath);
      final bytes = modelData.buffer.asUint8List(
        modelData.offsetInBytes,
        modelData.lengthInBytes,
      );
      final transferable = TransferableTypedData.fromList([bytes]);

      _receivePort = ReceivePort();
      _receivePort!.listen(_onWorkerMessage);

      _isolate = await Isolate.spawn<_HairWorkerBoot>(
        _hairWorkerMain,
        _HairWorkerBoot(
          replyPort: _receivePort!.sendPort,
          modelBytes: transferable,
        ),
        debugName: 'HairSegmenterWorker',
      );

      await _initCompleter!.future;
    } catch (e) {
      _initError =
          'Không tải được mô hình tách tóc trên máy ($kHairSegmenterAssetPath): $e';
      if (!(_initCompleter?.isCompleted ?? true)) {
        _initCompleter!.complete();
      }
    }
  }

  void _onWorkerMessage(dynamic message) {
    if (message is _HairWorkerReady) {
      _workerSendPort = message.sendPort;
      _isReady = message.ok;
      _initError = message.error;
      _modelShapeSummary = message.modelShapeSummary;
      if (!(_initCompleter?.isCompleted ?? true)) {
        _initCompleter!.complete();
      }
      return;
    }

    if (message is _HairSegmentResponse) {
      final completer = _pendingMasks.remove(message.requestId);
      if (completer == null || completer.isCompleted) return;

      if (message.requestId < _latestAllowedRequestId ||
          message.errorKind == HairColorErrorKind.cancelled) {
        completer.complete(
          HairMaskResult(
            requestId: message.requestId,
            width: 0,
            height: 0,
            originalRgba: Uint8List(0),
            softHairMask: Float32List(0),
            hairAreaRatio: 0.0,
            segmentMs: message.segmentMs,
            modelShapeSummary: _modelShapeSummary,
            errorKind: HairColorErrorKind.cancelled,
          ),
        );
        return;
      }

      if (message.errorKind != HairColorErrorKind.none) {
        completer.complete(
          HairMaskResult(
            requestId: message.requestId,
            width: message.width,
            height: message.height,
            originalRgba: message.originalRgba?.materialize().asUint8List() ??
                Uint8List(0),
            softHairMask: Float32List(0),
            hairAreaRatio: message.hairAreaRatio,
            segmentMs: message.segmentMs,
            modelShapeSummary: _modelShapeSummary,
            errorKind: message.errorKind,
            errorMessageVi: message.errorMessageVi,
          ),
        );
        return;
      }

      final origBytes = message.originalRgba!.materialize().asUint8List();
      final maskBytes = message.softMaskBytes!.materialize().asUint8List();
      final floatMask = Float32List(message.width * message.height);
      final maskBd = ByteData.sublistView(maskBytes);
      for (int i = 0; i < floatMask.length; i++) {
        floatMask[i] = maskBd.getFloat32(i * 4, Endian.little);
      }

      completer.complete(
        HairMaskResult(
          requestId: message.requestId,
          width: message.width,
          height: message.height,
          originalRgba: origBytes,
          softHairMask: floatMask,
          hairAreaRatio: message.hairAreaRatio,
          segmentMs: message.segmentMs,
          modelShapeSummary: _modelShapeSummary,
        ),
      );
    }
  }

  /// Hủy mọi tác vụ tách tóc có `requestId < latestRequestId` (khi người dùng đổi nhanh ảnh A→B).
  void cancelRequestsBefore(int latestRequestId) {
    if (latestRequestId > _latestAllowedRequestId) {
      _latestAllowedRequestId = latestRequestId;
    }
    final staleIds = _pendingMasks.keys
        .where((id) => id < _latestAllowedRequestId)
        .toList();
    for (final id in staleIds) {
      final c = _pendingMasks.remove(id);
      if (c != null && !c.isCompleted) {
        c.complete(
          HairMaskResult(
            requestId: id,
            width: 0,
            height: 0,
            originalRgba: Uint8List(0),
            softHairMask: Float32List(0),
            hairAreaRatio: 0.0,
            segmentMs: 0,
            modelShapeSummary: _modelShapeSummary,
            errorKind: HairColorErrorKind.cancelled,
          ),
        );
      }
    }
    _workerSendPort?.send(_HairCancelBeforeMsg(latestRequestId));
  }

  Future<HairMaskResult> segmentHair({
    required Uint8List rgbaBytes,
    required int width,
    required int height,
    required int requestId,
  }) async {
    if (_isDisposed) {
      return HairMaskResult(
        requestId: requestId,
        width: 0,
        height: 0,
        originalRgba: Uint8List(0),
        softHairMask: Float32List(0),
        hairAreaRatio: 0.0,
        segmentMs: 0,
        modelShapeSummary: _modelShapeSummary,
        errorKind: HairColorErrorKind.cancelled,
      );
    }

    if (!_isReady) {
      await initialize();
    }

    if (!_isReady || _workerSendPort == null) {
      return HairMaskResult(
        requestId: requestId,
        width: width,
        height: height,
        originalRgba: rgbaBytes,
        softHairMask: Float32List(0),
        hairAreaRatio: 0.0,
        segmentMs: 0,
        modelShapeSummary: _modelShapeSummary,
        errorKind: HairColorErrorKind.modelUnavailable,
        errorMessageVi: _initError ??
            'Không tải được mô hình tách tóc trên máy ($kHairSegmenterAssetPath).',
      );
    }

    if (requestId < _latestAllowedRequestId) {
      return HairMaskResult(
        requestId: requestId,
        width: 0,
        height: 0,
        originalRgba: Uint8List(0),
        softHairMask: Float32List(0),
        hairAreaRatio: 0.0,
        segmentMs: 0,
        modelShapeSummary: _modelShapeSummary,
        errorKind: HairColorErrorKind.cancelled,
      );
    }

    final completer = Completer<HairMaskResult>();
    _pendingMasks[requestId] = completer;

    _workerSendPort!.send(
      _HairSegmentMsg(
        requestId: requestId,
        width: width,
        height: height,
        rgbaBytes: TransferableTypedData.fromList([rgbaBytes]),
      ),
    );

    return completer.future;
  }

  /// Pha màu trong background Isolate (`compute`) theo CIE LAB giữ sáng và chi tiết sợi tóc đen.
  Future<HairBlendResult> applyHairColor({
    required HairMaskResult maskResult,
    required HairDyePreset preset,
    required double intensity,
    required int requestId,
  }) async {
    final maskCopy = Float32List.fromList(maskResult.softHairMask);
    final maskTransfer = TransferableTypedData.fromList([
      maskCopy.buffer.asUint8List(),
    ]);
    final origTransfer = TransferableTypedData.fromList([
      Uint8List.fromList(maskResult.originalRgba),
    ]);

    return compute<_BlendJobInput, HairBlendResult>(
      _runBlendInIsolate,
      _BlendJobInput(
        requestId: requestId,
        width: maskResult.width,
        height: maskResult.height,
        originalRgba: origTransfer,
        softMaskBytes: maskTransfer,
        targetR: preset.r,
        targetG: preset.g,
        targetB: preset.b,
        liftFactor: preset.liftFactor,
        intensity: intensity.clamp(0.0, 1.0),
      ),
    );
  }

  Future<void> dispose() async {
    if (_isDisposed) return;
    _isDisposed = true;
    cancelRequestsBefore(0x7FFFFFFF);
    try {
      _workerSendPort?.send(const _HairDisposeMsg());
    } catch (_) {}
    _workerSendPort = null;
    _receivePort?.close();
    _receivePort = null;
    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
  }
}

// ===== Worker Isolate messages & entry point =====

class _HairWorkerBoot {
  final SendPort replyPort;
  final TransferableTypedData modelBytes;

  const _HairWorkerBoot({
    required this.replyPort,
    required this.modelBytes,
  });
}

class _HairWorkerReady {
  final SendPort? sendPort;
  final bool ok;
  final String? error;
  final String modelShapeSummary;

  const _HairWorkerReady({
    required this.sendPort,
    required this.ok,
    required this.error,
    required this.modelShapeSummary,
  });
}

class _HairCancelBeforeMsg {
  final int latestRequestId;
  const _HairCancelBeforeMsg(this.latestRequestId);
}

class _HairDisposeMsg {
  const _HairDisposeMsg();
}

class _HairSegmentMsg {
  final int requestId;
  final int width;
  final int height;
  final TransferableTypedData rgbaBytes;

  const _HairSegmentMsg({
    required this.requestId,
    required this.width,
    required this.height,
    required this.rgbaBytes,
  });
}

class _HairSegmentResponse {
  final int requestId;
  final int width;
  final int height;
  final TransferableTypedData? originalRgba;
  final TransferableTypedData? softMaskBytes;
  final double hairAreaRatio;
  final int segmentMs;
  final HairColorErrorKind errorKind;
  final String? errorMessageVi;

  const _HairSegmentResponse({
    required this.requestId,
    required this.width,
    required this.height,
    required this.originalRgba,
    required this.softMaskBytes,
    required this.hairAreaRatio,
    required this.segmentMs,
    required this.errorKind,
    this.errorMessageVi,
  });
}

void _hairWorkerMain(_HairWorkerBoot boot) {
  final cmdPort = ReceivePort();
  Interpreter? interpreter;
  InterpreterOptions? options;

  try {
    final modelBytes = boot.modelBytes.materialize().asUint8List();
    options = InterpreterOptions()..threads = 2;
    interpreter = Interpreter.fromBuffer(modelBytes, options: options);

    final inTensor = interpreter.getInputTensor(0);
    final outTensor = interpreter.getOutputTensor(0);
    final inShape = inTensor.shape;
    final outShape = outTensor.shape;

    // Đọc động kích thước [1, H, W, C] (mặc định [1, 512, 512, 4] → [1, 512, 512, 2])
    final inH = inShape[1];
    final inW = inShape[2];
    final inC = inShape[3];
    final outH = outShape[1];
    final outW = outShape[2];
    final outC = outShape[3];

    final summary = '$inShape → $outShape';
    final inputFloat = Float32List(inH * inW * inC);
    final lumaGuide = Float32List(outH * outW);
    final rawHairProb = Float32List(outH * outW);
    final filteredMask = Float32List(outH * outW);

    int latestAllowedId = 0;

    boot.replyPort.send(
      _HairWorkerReady(
        sendPort: cmdPort.sendPort,
        ok: true,
        error: null,
        modelShapeSummary: summary,
      ),
    );

    cmdPort.listen((msg) async {
      final activeInterpreter = interpreter;
      if (msg is _HairDisposeMsg) {
        if (activeInterpreter != null && !activeInterpreter.isDeleted) {
          activeInterpreter.close();
        }
        options?.delete();
        cmdPort.close();
        Isolate.exit();
      }

      if (msg is _HairCancelBeforeMsg) {
        if (msg.latestRequestId > latestAllowedId) {
          latestAllowedId = msg.latestRequestId;
        }
        return;
      }

      if (msg is _HairSegmentMsg) {
        if (activeInterpreter == null) return;
        final sw = Stopwatch()..start();

        // Điểm chặn 1: trước tiền xử lý
        if (msg.requestId < latestAllowedId) {
          boot.replyPort.send(
            _HairSegmentResponse(
              requestId: msg.requestId,
              width: 0,
              height: 0,
              originalRgba: null,
              softMaskBytes: null,
              hairAreaRatio: 0.0,
              segmentMs: 0,
              errorKind: HairColorErrorKind.cancelled,
            ),
          );
          return;
        }

        final srcW = msg.width;
        final srcH = msg.height;
        final rgba = msg.rgbaBytes.materialize().asUint8List();

        // Resize bilinear sang [1, inH, inW, inC], kênh thứ 4 (prior mask) = 0.0
        final scaleX = srcW > 1 && inW > 1 ? (srcW - 1) / (inW - 1) : 0.0;
        final scaleY = srcH > 1 && inH > 1 ? (srcH - 1) / (inH - 1) : 0.0;

        for (int dy = 0; dy < inH; dy++) {
          final fy = dy * scaleY;
          final y0 = fy.floor().clamp(0, srcH - 1);
          final y1 = (y0 + 1).clamp(0, srcH - 1);
          final wy = fy - y0;

          for (int dx = 0; dx < inW; dx++) {
            final fx = dx * scaleX;
            final x0 = fx.floor().clamp(0, srcW - 1);
            final x1 = (x0 + 1).clamp(0, srcW - 1);
            final wx = fx - x0;

            final i00 = (y0 * srcW + x0) * 4;
            final i10 = (y0 * srcW + x1) * 4;
            final i01 = (y1 * srcW + x0) * 4;
            final i11 = (y1 * srcW + x1) * 4;

            final w00 = (1.0 - wx) * (1.0 - wy);
            final w10 = wx * (1.0 - wy);
            final w01 = (1.0 - wx) * wy;
            final w11 = wx * wy;

            final r = (rgba[i00] * w00 +
                    rgba[i10] * w10 +
                    rgba[i01] * w01 +
                    rgba[i11] * w11) /
                255.0;
            final g = (rgba[i00 + 1] * w00 +
                    rgba[i10 + 1] * w10 +
                    rgba[i01 + 1] * w01 +
                    rgba[i11 + 1] * w11) /
                255.0;
            final b = (rgba[i00 + 2] * w00 +
                    rgba[i10 + 2] * w10 +
                    rgba[i01 + 2] * w01 +
                    rgba[i11 + 2] * w11) /
                255.0;

            final base = (dy * inW + dx) * inC;
            inputFloat[base] = r;
            inputFloat[base + 1] = g;
            inputFloat[base + 2] = b;
            if (inC >= 4) {
              inputFloat[base + 3] = 0.0;
            }
            if (inW == outW && inH == outH) {
              lumaGuide[dy * outW + dx] = 0.299 * r + 0.587 * g + 0.114 * b;
            }
          }
        }

        if (inW != outW || inH != outH) {
          final lScaleX = srcW > 1 && outW > 1 ? (srcW - 1) / (outW - 1) : 0.0;
          final lScaleY = srcH > 1 && outH > 1 ? (srcH - 1) / (outH - 1) : 0.0;
          for (int y = 0; y < outH; y++) {
            final sy = (y * lScaleY).round().clamp(0, srcH - 1);
            for (int x = 0; x < outW; x++) {
              final sx = (x * lScaleX).round().clamp(0, srcW - 1);
              final idx = (sy * srcW + sx) * 4;
              lumaGuide[y * outW + x] =
                  (0.299 * rgba[idx] +
                          0.587 * rgba[idx + 1] +
                          0.114 * rgba[idx + 2]) /
                      255.0;
            }
          }
        }

        // Nhường microtask để nhận tín hiệu hủy nếu người dùng vừa đổi ảnh B
        await Future<void>.delayed(Duration.zero);

        // Điểm chặn 2: trước khi chạy suy luận TFLite
        if (msg.requestId < latestAllowedId) {
          boot.replyPort.send(
            _HairSegmentResponse(
              requestId: msg.requestId,
              width: 0,
              height: 0,
              originalRgba: null,
              softMaskBytes: null,
              hairAreaRatio: 0.0,
              segmentMs: 0,
              errorKind: HairColorErrorKind.cancelled,
            ),
          );
          return;
        }

        activeInterpreter.runInference([inputFloat.buffer.asUint8List()]);
        final outView = activeInterpreter.getOutputTensor(0).data;

        final totalOutPixels = outH * outW;
        final Float32List outFloats;
        if (outView.offsetInBytes % 4 == 0) {
          outFloats = Float32List.view(
            outView.buffer,
            outView.offsetInBytes,
            totalOutPixels * outC,
          );
        } else {
          final bd = ByteData.sublistView(outView);
          outFloats = Float32List(totalOutPixels * outC);
          for (int i = 0; i < outFloats.length; i++) {
            outFloats[i] = bd.getFloat32(i * 4, Endian.little);
          }
        }

        int hairPixelCount = 0;
        for (int i = 0; i < totalOutPixels; i++) {
          final base = i * outC;
          // Hỗ trợ cả mô hình 2 kênh (background, hair) lẫn 6 kênh Selfie Multiclass
          // (0: background, 1: hair, 2: body-skin, 3: face-skin, 4: clothes, 5: others)
          double sumAll = 0.0;
          bool allProb = true;
          double maxVal = outFloats[base];
          int bestClass = 0;
          for (int c = 0; c < outC; c++) {
            final v = outFloats[base + c];
            if (v < -1e-3 || v > 1.0 + 1e-3) allProb = false;
            sumAll += v;
            if (v > maxVal) {
              maxVal = v;
              bestClass = c;
            }
          }

          final double pHair;
          if (allProb && (sumAll - 1.0).abs() < 1e-2) {
            pHair = outFloats[base + 1].clamp(0.0, 1.0);
          } else {
            double expSum = 0.0;
            double expHair = 0.0;
            for (int c = 0; c < outC; c++) {
              final e = math.exp((outFloats[base + c] - maxVal).clamp(-30.0, 30.0));
              expSum += e;
              if (c == 1) expHair = e;
            }
            pHair = expSum > 0 ? (expHair / expSum) : 0.0;
          }

          // Nếu là mô hình đa lớp (outC > 2), chỉ giữ pixel có lớp thắng là tóc (c=1)
          // hoặc xác suất tóc đủ cao để chống lem sang da mặt / áo
          final double effectiveHair =
              (outC > 2 && bestClass != 1 && pHair < 0.45) ? 0.0 : pHair;

          if (effectiveHair >= 0.50) {
            hairPixelCount++;
          }
          // Soft-alpha bằng smoothstep(0.35, 0.75, effectiveHair) chống lem trán/má/áo/nền
          rawHairProb[i] = _smoothstep(0.35, 0.75, effectiveHair);
        }

        final hairRatio = hairPixelCount / totalOutPixels;
        if (hairRatio < kMinHairAreaRatio) {
          sw.stop();
          boot.replyPort.send(
            _HairSegmentResponse(
              requestId: msg.requestId,
              width: srcW,
              height: srcH,
              originalRgba: TransferableTypedData.fromList([rgba]),
              softMaskBytes: null,
              hairAreaRatio: hairRatio,
              segmentMs: sw.elapsedMilliseconds,
              errorKind: HairColorErrorKind.noHairDetected,
              errorMessageVi:
                  'Không nhận diện được vùng tóc rõ ràng (vùng tóc < 2%). Hãy chọn ảnh chân dung thấy rõ mái tóc hoặc dùng ảnh mẫu.',
            ),
          );
          return;
        }

        // Lọc bilateral 3x3 bám theo độ chênh luma để viền tóc ôm sát ranh giới tự nhiên
        for (int y = 0; y < outH; y++) {
          for (int x = 0; x < outW; x++) {
            final idx = y * outW + x;
            final centerMask = rawHairProb[idx];
            if (x == 0 || y == 0 || x == outW - 1 || y == outH - 1) {
              filteredMask[idx] = centerMask;
              continue;
            }
            // Giữ nhanh 100% nền hoặc vùng ruột tóc thuần nhất
            if (centerMask <= 0.001 || centerMask >= 0.999) {
              final n1 = rawHairProb[idx - 1];
              final n2 = rawHairProb[idx + 1];
              final n3 = rawHairProb[idx - outW];
              final n4 = rawHairProb[idx + outW];
              if (n1 == centerMask &&
                  n2 == centerMask &&
                  n3 == centerMask &&
                  n4 == centerMask) {
                filteredMask[idx] = centerMask;
                continue;
              }
            }

            final centerLuma = lumaGuide[idx];
            double wSum = 0.0;
            double vSum = 0.0;
            for (int ky = -1; ky <= 1; ky++) {
              final row = (y + ky) * outW;
              for (int kx = -1; kx <= 1; kx++) {
                final nIdx = row + x + kx;
                final dl = (lumaGuide[nIdx] - centerLuma).abs();
                final spatial = (kx == 0 && ky == 0)
                    ? 1.0
                    : (kx == 0 || ky == 0)
                        ? 0.75
                        : 0.5;
                final rangeW = math.exp(-(dl * dl) / 0.015);
                final w = spatial * rangeW;
                wSum += w;
                vSum += rawHairProb[nIdx] * w;
              }
            }
            filteredMask[idx] = wSum > 0 ? (vSum / wSum).clamp(0.0, 1.0) : centerMask;
          }
        }

        await Future<void>.delayed(Duration.zero);

        // Điểm chặn 3: trước khi phóng mask về kích thước ảnh gốc & trả kết quả
        if (msg.requestId < latestAllowedId) {
          boot.replyPort.send(
            _HairSegmentResponse(
              requestId: msg.requestId,
              width: 0,
              height: 0,
              originalRgba: null,
              softMaskBytes: null,
              hairAreaRatio: 0.0,
              segmentMs: 0,
              errorKind: HairColorErrorKind.cancelled,
            ),
          );
          return;
        }

        // Phóng bilinear softMask từ (outW, outH) -> (srcW, srcH)
        final upsampledMask = Float32List(srcW * srcH);
        final uScaleX = srcW > 1 && outW > 1 ? (outW - 1) / (srcW - 1) : 0.0;
        final uScaleY = srcH > 1 && outH > 1 ? (outH - 1) / (srcH - 1) : 0.0;
        for (int y = 0; y < srcH; y++) {
          final fy = y * uScaleY;
          final y0 = fy.floor().clamp(0, outH - 1);
          final y1 = (y0 + 1).clamp(0, outH - 1);
          final wy = fy - y0;
          final rowOffset = y * srcW;

          for (int x = 0; x < srcW; x++) {
            final fx = x * uScaleX;
            final x0 = fx.floor().clamp(0, outW - 1);
            final x1 = (x0 + 1).clamp(0, outW - 1);
            final wx = fx - x0;

            final m00 = filteredMask[y0 * outW + x0];
            final m10 = filteredMask[y0 * outW + x1];
            final m01 = filteredMask[y1 * outW + x0];
            final m11 = filteredMask[y1 * outW + x1];

            final top = m00 + (m10 - m00) * wx;
            final bot = m01 + (m11 - m01) * wx;
            upsampledMask[rowOffset + x] = (top + (bot - top) * wy).clamp(0.0, 1.0);
          }
        }

        sw.stop();
        boot.replyPort.send(
          _HairSegmentResponse(
            requestId: msg.requestId,
            width: srcW,
            height: srcH,
            originalRgba: TransferableTypedData.fromList([rgba]),
            softMaskBytes: TransferableTypedData.fromList([
              upsampledMask.buffer.asUint8List(),
            ]),
            hairAreaRatio: hairRatio,
            segmentMs: sw.elapsedMilliseconds,
            errorKind: HairColorErrorKind.none,
          ),
        );
      }
    });
  } catch (e) {
    if (interpreter != null && !interpreter.isDeleted) {
      interpreter.close();
    }
    options?.delete();
    boot.replyPort.send(
      _HairWorkerReady(
        sendPort: null,
        ok: false,
        error: 'Không khởi tạo được mô hình tách tóc trên máy: $e',
        modelShapeSummary: '',
      ),
    );
    cmdPort.close();
  }
}

double _smoothstep(double edge0, double edge1, double x) {
  final t = ((x - edge0) / (edge1 - edge0)).clamp(0.0, 1.0);
  return t * t * (3.0 - 2.0 * t);
}

// ===== CIE LAB Color Blending in Background Isolate =====

class _BlendJobInput {
  final int requestId;
  final int width;
  final int height;
  final TransferableTypedData originalRgba;
  final TransferableTypedData softMaskBytes;
  final int targetR;
  final int targetG;
  final int targetB;
  final double liftFactor;
  final double intensity;

  const _BlendJobInput({
    required this.requestId,
    required this.width,
    required this.height,
    required this.originalRgba,
    required this.softMaskBytes,
    required this.targetR,
    required this.targetG,
    required this.targetB,
    required this.liftFactor,
    required this.intensity,
  });
}

final Float64List _srgbToLinearLut = _buildSrgbToLinearLut();
final Uint8List _linearToSrgbLut = _buildLinearToSrgbLut();

Float64List _buildSrgbToLinearLut() {
  final lut = Float64List(256);
  for (int i = 0; i < 256; i++) {
    final c = i / 255.0;
    lut[i] = c <= 0.04045 ? (c / 12.92) : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  }
  return lut;
}

Uint8List _buildLinearToSrgbLut() {
  final lut = Uint8List(4096);
  for (int i = 0; i < 4096; i++) {
    final c = i / 4095.0;
    final srgb = c <= 0.0031308
        ? (12.92 * c)
        : (1.055 * math.pow(c, 1.0 / 2.4) - 0.055);
    lut[i] = (srgb * 255.0).round().clamp(0, 255);
  }
  return lut;
}

double _labF(double t) {
  const double delta3 = 6.0 / 29.0 * 6.0 / 29.0 * 6.0 / 29.0; // 0.00885645
  if (t > delta3) {
    return math.pow(t, 1.0 / 3.0).toDouble();
  }
  return 7.787037 * t + 16.0 / 116.0;
}

double _labInvF(double t) {
  const double delta = 6.0 / 29.0;
  if (t > delta) {
    return t * t * t;
  }
  return 3.0 * delta * delta * (t - 4.0 / 29.0);
}

({double l, double a, double b}) _rgbToLab(int r, int g, int b) {
  final lr = _srgbToLinearLut[r.clamp(0, 255)];
  final lg = _srgbToLinearLut[g.clamp(0, 255)];
  final lb = _srgbToLinearLut[b.clamp(0, 255)];

  // sRGB D65 -> XYZ (normalized to D65 white Xn=0.95047, Yn=1.0, Zn=1.08883)
  final x = (0.4124564 * lr + 0.3575761 * lg + 0.1804375 * lb) / 0.95047;
  final y = 0.2126729 * lr + 0.7151522 * lg + 0.0721750 * lb;
  final z = (0.0193339 * lr + 0.1191920 * lg + 0.9503041 * lb) / 1.08883;

  final fx = _labF(x);
  final fy = _labF(y);
  final fz = _labF(z);

  return (
    l: 116.0 * fy - 16.0,
    a: 500.0 * (fx - fy),
    b: 200.0 * (fy - fz),
  );
}

HairBlendResult _runBlendInIsolate(_BlendJobInput job) {
  final sw = Stopwatch()..start();
  final orig = job.originalRgba.materialize().asUint8List();
  final maskBytes = job.softMaskBytes.materialize().asUint8List();
  final totalPixels = job.width * job.height;
  final outRgba = Uint8List.fromList(orig);

  if (job.intensity <= 0.005) {
    sw.stop();
    return HairBlendResult(
      requestId: job.requestId,
      width: job.width,
      height: job.height,
      dyedRgba: outRgba,
      blendMs: sw.elapsedMilliseconds,
    );
  }

  final maskBd = ByteData.sublistView(maskBytes);
  final targetLab = _rgbToLab(job.targetR, job.targetG, job.targetB);
  final lt = targetLab.l;
  final at = targetLab.a;
  final bt = targetLab.b;

  for (int i = 0; i < totalPixels; i++) {
    final mAlpha = maskBd.getFloat32(i * 4, Endian.little);
    if (mAlpha <= 0.01) continue;

    final pIdx = i * 4;
    final r0 = orig[pIdx];
    final g0 = orig[pIdx + 1];
    final b0 = orig[pIdx + 2];

    final lab0 = _rgbToLab(r0, g0, b0);
    final l0 = lab0.l;
    final alpha = (mAlpha * job.intensity).clamp(0.0, 1.0);

    // Nâng sáng thích ứng cho tóc đen châu Á + bảo toàn ánh bóng sợi tóc
    final baseLift = lt > l0
        ? job.liftFactor * (lt - l0)
        : 0.25 * (lt - l0);
    final fiberPreserve =
        1.0 - 0.35 * ((l0 - 35.0) / 45.0).clamp(0.0, 1.0);

    final lOut = (l0 + alpha * baseLift * fiberPreserve).clamp(4.0, 96.0);
    final aOut = lab0.a + alpha * (at - lab0.a);
    final bOut = lab0.b + alpha * (bt - lab0.b);

    // CIE LAB -> XYZ (D65) -> linear RGB -> sRGB LUT
    final fy = (lOut + 16.0) / 116.0;
    final fx = aOut / 500.0 + fy;
    final fz = fy - bOut / 200.0;

    final x = 0.95047 * _labInvF(fx);
    final y = _labInvF(fy);
    final z = 1.08883 * _labInvF(fz);

    final lr = (3.2404542 * x - 1.5371385 * y - 0.4985314 * z).clamp(0.0, 1.0);
    final lg = (-0.9692660 * x + 1.8760108 * y + 0.0415560 * z).clamp(0.0, 1.0);
    final lb = (0.0556434 * x - 0.2040259 * y + 1.0572252 * z).clamp(0.0, 1.0);

    outRgba[pIdx] = _linearToSrgbLut[(lr * 4095.0).round().clamp(0, 4095)];
    outRgba[pIdx + 1] = _linearToSrgbLut[(lg * 4095.0).round().clamp(0, 4095)];
    outRgba[pIdx + 2] = _linearToSrgbLut[(lb * 4095.0).round().clamp(0, 4095)];
  }

  sw.stop();
  return HairBlendResult(
    requestId: job.requestId,
    width: job.width,
    height: job.height,
    dyedRgba: outRgba,
    blendMs: sw.elapsedMilliseconds,
  );
}
