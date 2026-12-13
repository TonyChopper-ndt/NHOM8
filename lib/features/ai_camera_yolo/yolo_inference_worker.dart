import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

import 'yolo_models.dart';

const String kYoloModelAssetPath = 'assets/models/yolo_hairstyle_fp16.tflite';
const String kYoloLabelsAssetPath = 'assets/models/yolo_labels_vi.json';
const String kHairSegModelAssetPath = 'assets/models/hair_segmenter.tflite';

/// Kiểm tra nhanh mô hình YOLO thật bằng `tflite_flutter` (nạp, suy luận 1 tensor dummy, đóng ngay).
class YoloHealthProbeRunner {
  static Future<({bool ok, String detail, int ms})> check() async {
    final sw = Stopwatch()..start();
    try {
      final modelData = await rootBundle.load(kYoloModelAssetPath);
      final labelsStr = await rootBundle.loadString(kYoloLabelsAssetPath);
      final labelsConfig = YoloLabelsConfig.fromJsonString(labelsStr);
      if (labelsConfig.labels.isEmpty) {
        sw.stop();
        return (
          ok: false,
          detail: 'Tệp nhãn yolo_labels_vi.json rỗng hoặc sai cấu trúc.',
          ms: sw.elapsedMilliseconds,
        );
      }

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

          if (inShape.length != 4 || outShape.length < 2) {
            return (
              ok: false,
              detail:
                  'Shape tensor YOLO không hợp lệ ($inShape → $outShape).',
            );
          }

          final dummyInput = Uint8List(inputTensor.numBytes());
          interpreter.runInference([dummyInput]);
          final outView = interpreter.getOutputTensor(0).data;
          if (outView.isEmpty) {
            return (
              ok: false,
              detail: 'Tensor đầu ra YOLO rỗng sau khi chạy thử.',
            );
          }

          final modeTag = outShape.length == 3
              ? 'Detection $inShape → $outShape'
              : 'Classification $inShape → $outShape';
          return (
            ok: true,
            detail:
                'Đã nạp · yolo_hairstyle_fp16.tflite ($modeTag · ${labelsConfig.labels.length} nhãn VN)',
          );
        } catch (e) {
          return (
            ok: false,
            detail:
                'Lỗi nạp hoặc chạy thử yolo_hairstyle_fp16.tflite: $e',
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
        detail:
            'Thiếu hoặc lỗi đọc asset yolo_hairstyle_fp16.tflite / yolo_labels_vi.json: $e',
        ms: sw.elapsedMilliseconds,
      );
    }
  }
}

/// Dữ liệu plane copy gọn từ `CameraImage` để truyền zero-copy sang Worker Isolate.
class YoloPlaneTransfer {
  final TransferableTypedData bytes;
  final int bytesPerRow;
  final int? bytesPerPixel;

  const YoloPlaneTransfer({
    required this.bytes,
    required this.bytesPerRow,
    required this.bytesPerPixel,
  });
}

/// Worker Isolate bền vững giữ `Interpreter` YOLO suốt vòng đời màn hình Camera.
class YoloInferenceWorker {
  Isolate? _isolate;
  ReceivePort? _receivePort;
  SendPort? _workerSendPort;
  Completer<void>? _initCompleter;

  bool _isDisposed = false;
  bool _isReady = false;
  String? _initError;
  String _modelShapeSummary = '';
  double _threshold = 0.55;

  final Map<int, Completer<YoloInferenceResult>> _pending = {};
  int _nextRequestId = 1;

  // Đo FPS suy luận thực tế
  final List<int> _recentCompletionEpochsMs = [];

  bool get isReady => _isReady;
  String? get initError => _initError;
  String get modelShapeSummary => _modelShapeSummary;
  double get threshold => _threshold;

  Future<void> initialize() async {
    if (_isDisposed || _initCompleter != null) {
      return _initCompleter?.future ?? Future.value();
    }
    _initCompleter = Completer<void>();

    try {
      final modelData = await rootBundle.load(kYoloModelAssetPath);
      final labelsStr = await rootBundle.loadString(kYoloLabelsAssetPath);
      final labelsConfig = YoloLabelsConfig.fromJsonString(labelsStr);
      _threshold = labelsConfig.defaultThreshold;

      final bytes = modelData.buffer.asUint8List(
        modelData.offsetInBytes,
        modelData.lengthInBytes,
      );
      final transferableModel = TransferableTypedData.fromList([bytes]);

      TransferableTypedData? transferableSegModel;
      try {
        final segData = await rootBundle.load(kHairSegModelAssetPath);
        final segBytes = segData.buffer.asUint8List(
          segData.offsetInBytes,
          segData.lengthInBytes,
        );
        transferableSegModel = TransferableTypedData.fromList([segBytes]);
      } catch (_) {
        transferableSegModel = null;
      }

      _receivePort = ReceivePort();
      _receivePort!.listen(_onWorkerMessage);

      _isolate = await Isolate.spawn<_YoloWorkerBoot>(
        _yoloWorkerMain,
        _YoloWorkerBoot(
          replyPort: _receivePort!.sendPort,
          modelBytes: transferableModel,
          segModelBytes: transferableSegModel,
          labelsJson: labelsStr,
        ),
        debugName: 'YoloInferenceWorker',
      );

      await _initCompleter!.future;
    } catch (e) {
      _initError =
          'Không tải được tệp mô hình YOLO trên máy ($kYoloModelAssetPath): $e';
      if (!(_initCompleter?.isCompleted ?? true)) {
        _initCompleter!.complete();
      }
    }
  }

  void _onWorkerMessage(dynamic message) {
    if (message is _YoloWorkerReady) {
      _workerSendPort = message.sendPort;
      _isReady = message.ok;
      _initError = message.error;
      _modelShapeSummary = message.modelShapeSummary;
      if (!(_initCompleter?.isCompleted ?? true)) {
        _initCompleter!.complete();
      }
      return;
    }

    if (message is _YoloWorkerResponse) {
      final completer = _pending.remove(message.requestId);
      if (completer == null || completer.isCompleted) return;

      final nowMs = DateTime.now().millisecondsSinceEpoch;
      _recentCompletionEpochsMs.add(nowMs);
      if (_recentCompletionEpochsMs.length > 8) {
        _recentCompletionEpochsMs.removeAt(0);
      }

      double fps = 0.0;
      if (_recentCompletionEpochsMs.length >= 2) {
        final spanMs =
            _recentCompletionEpochsMs.last - _recentCompletionEpochsMs.first;
        if (spanMs > 0) {
          fps = ((_recentCompletionEpochsMs.length - 1) * 1000.0) / spanMs;
        }
      } else if (message.inferenceMs > 0) {
        fps = math.min(30.0, 1000.0 / math.max(message.inferenceMs, 16));
      }

      completer.complete(
        YoloInferenceResult(
          status: message.status,
          labelVi: message.labelVi,
          confidence: message.confidence,
          hintVi: message.hintVi,
          inferenceMs: message.inferenceMs,
          effectiveFps: fps,
          rawTopLabel: message.rawTopLabel,
          rawTopConfidence: message.rawTopConfidence,
          boundingBox: message.boundingBox,
          headGuideBox: message.headGuideBox,
          modelShapeSummary: _modelShapeSummary,
          isCocoPersonMode: message.isCocoPersonMode,
          hairAnalysisSummary: message.hairAnalysisSummary,
          hairstyleKey: message.hairstyleKey,
        ),
      );
    }
  }

  Future<YoloInferenceResult?> inferCameraFrame({
    required int width,
    required int height,
    required int formatRawGroup,
    required List<YoloPlaneTransfer> planes,
    required int sensorOrientation,
    required bool isFrontCamera,
  }) async {
    if (_isDisposed || !_isReady || _workerSendPort == null) return null;

    final reqId = _nextRequestId++;
    final completer = Completer<YoloInferenceResult>();
    _pending[reqId] = completer;

    _workerSendPort!.send(
      _YoloInferCameraMsg(
        requestId: reqId,
        width: width,
        height: height,
        formatRawGroup: formatRawGroup,
        planes: planes,
        sensorOrientation: sensorOrientation,
        isFrontCamera: isFrontCamera,
      ),
    );

    return completer.future;
  }

  /// Chạy suy luận YOLO thật trên ảnh PNG/JPG hoặc khung RGB giả lập (dùng cho Emulator Sample Mode).
  Future<YoloInferenceResult?> inferEncodedOrRgba({
    Uint8List? encodedImageBytes,
    Uint8List? rgbaBytes,
    int? width,
    int? height,
  }) async {
    if (_isDisposed || !_isReady || _workerSendPort == null) return null;

    final reqId = _nextRequestId++;
    final completer = Completer<YoloInferenceResult>();
    _pending[reqId] = completer;

    _workerSendPort!.send(
      _YoloInferStaticMsg(
        requestId: reqId,
        encodedImage: encodedImageBytes != null
            ? TransferableTypedData.fromList([encodedImageBytes])
            : null,
        rgbaImage: rgbaBytes != null
            ? TransferableTypedData.fromList([rgbaBytes])
            : null,
        width: width ?? 0,
        height: height ?? 0,
      ),
    );

    return completer.future;
  }

  void resetSmoothing() {
    if (_isDisposed || _workerSendPort == null) return;
    _recentCompletionEpochsMs.clear();
    _workerSendPort!.send(const _YoloResetMsg());
  }

  Future<void> dispose() async {
    if (_isDisposed) return;
    _isDisposed = true;
    for (final c in _pending.values) {
      if (!c.isCompleted) {
        c.complete(YoloInferenceResult.initial(modelShapeSummary: _modelShapeSummary));
      }
    }
    _pending.clear();

    try {
      _workerSendPort?.send(const _YoloDisposeMsg());
    } catch (_) {}
    _workerSendPort = null;
    _receivePort?.close();
    _receivePort = null;
    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
  }
}

// ===== Message types for Worker Isolate =====

class _YoloWorkerBoot {
  final SendPort replyPort;
  final TransferableTypedData modelBytes;
  final TransferableTypedData? segModelBytes;
  final String labelsJson;

  const _YoloWorkerBoot({
    required this.replyPort,
    required this.modelBytes,
    required this.segModelBytes,
    required this.labelsJson,
  });
}

class _YoloWorkerReady {
  final SendPort? sendPort;
  final bool ok;
  final String? error;
  final String modelShapeSummary;

  const _YoloWorkerReady({
    required this.sendPort,
    required this.ok,
    required this.error,
    required this.modelShapeSummary,
  });
}

class _YoloInferCameraMsg {
  final int requestId;
  final int width;
  final int height;
  final int formatRawGroup; // 0 = yuv420, 1 = nv21, 2 = bgra8888
  final List<YoloPlaneTransfer> planes;
  final int sensorOrientation;
  final bool isFrontCamera;

  const _YoloInferCameraMsg({
    required this.requestId,
    required this.width,
    required this.height,
    required this.formatRawGroup,
    required this.planes,
    required this.sensorOrientation,
    required this.isFrontCamera,
  });
}

class _YoloInferStaticMsg {
  final int requestId;
  final TransferableTypedData? encodedImage;
  final TransferableTypedData? rgbaImage;
  final int width;
  final int height;

  const _YoloInferStaticMsg({
    required this.requestId,
    required this.encodedImage,
    required this.rgbaImage,
    required this.width,
    required this.height,
  });
}

class _YoloResetMsg {
  const _YoloResetMsg();
}

class _YoloDisposeMsg {
  const _YoloDisposeMsg();
}

class _YoloWorkerResponse {
  final int requestId;
  final YoloStatus status;
  final String labelVi;
  final double confidence;
  final String hintVi;
  final int inferenceMs;
  final String rawTopLabel;
  final double rawTopConfidence;
  final YoloBoundingBox? boundingBox;
  final YoloBoundingBox? headGuideBox;
  final bool isCocoPersonMode;
  final String? hairAnalysisSummary;
  final String? hairstyleKey;

  const _YoloWorkerResponse({
    required this.requestId,
    required this.status,
    required this.labelVi,
    required this.confidence,
    required this.hintVi,
    required this.inferenceMs,
    required this.rawTopLabel,
    required this.rawTopConfidence,
    required this.boundingBox,
    required this.headGuideBox,
    required this.isCocoPersonMode,
    this.hairAnalysisSummary,
    this.hairstyleKey,
  });
}

class _FrameVote {
  final String key;
  final String labelVi;
  final double confidence;
  final YoloBoundingBox? box;
  final YoloBoundingBox? headGuideBox;
  final bool isCocoPersonMode;
  final String? hairAnalysisSummary;
  final String? hairstyleKey;

  const _FrameVote({
    required this.key,
    required this.labelVi,
    required this.confidence,
    required this.box,
    required this.headGuideBox,
    required this.isCocoPersonMode,
    this.hairAnalysisSummary,
    this.hairstyleKey,
  });
}

class _CandidateBox {
  final int classId;
  final double confidence;
  final double left;
  final double top;
  final double right;
  final double bottom;

  const _CandidateBox({
    required this.classId,
    required this.confidence,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  double get area => math.max(0.0, right - left) * math.max(0.0, bottom - top);
}

// ===== Worker Isolate entry point =====

void _yoloWorkerMain(_YoloWorkerBoot boot) {
  final cmdPort = ReceivePort();
  Interpreter? interpreter;
  InterpreterOptions? options;
  Interpreter? segInterpreter;
  InterpreterOptions? segOptions;

  try {
    final labelsConfig = YoloLabelsConfig.fromJsonString(boot.labelsJson);
    final rawModelBytes = boot.modelBytes.materialize().asUint8List();

    options = InterpreterOptions()..threads = 2;
    interpreter = Interpreter.fromBuffer(rawModelBytes, options: options);

    int segInH = 256;
    int segInW = 256;
    int segOutH = 256;
    int segOutW = 256;
    int segOutC = 6;
    Float32List? segInputFloat;

    if (boot.segModelBytes != null) {
      try {
        final rawSegBytes = boot.segModelBytes!.materialize().asUint8List();
        segOptions = InterpreterOptions()..threads = 2;
        segInterpreter = Interpreter.fromBuffer(rawSegBytes, options: segOptions);
        final segInShape = segInterpreter.getInputTensor(0).shape;
        final segOutShape = segInterpreter.getOutputTensor(0).shape;
        if (segInShape.length == 4 && segOutShape.length == 4) {
          segInH = segInShape[1];
          segInW = segInShape[2];
          segOutH = segOutShape[1];
          segOutW = segOutShape[2];
          segOutC = segOutShape[3];
          segInputFloat = Float32List(segInH * segInW * 3);
        } else {
          segInterpreter.close();
          segInterpreter = null;
        }
      } catch (_) {
        if (segInterpreter != null && !segInterpreter.isDeleted) {
          segInterpreter.close();
        }
        segInterpreter = null;
        segOptions?.delete();
        segOptions = null;
      }
    }

    final inTensor = interpreter.getInputTensor(0);
    final outTensor = interpreter.getOutputTensor(0);
    final inShape = inTensor.shape;
    final outShape = outTensor.shape;
    final inType = inTensor.type;
    final outType = outTensor.type;

    final isNchw = inShape.length == 4 && inShape[1] == 3 && inShape[3] != 3;
    final inH = isNchw ? inShape[2] : inShape[1];
    final inW = isNchw ? inShape[3] : inShape[2];
    final inC = isNchw ? inShape[1] : inShape[3];
    final summary = segInterpreter != null
        ? '$inShape → $outShape + HairSeg[${segInW}x$segInH]'
        : '$inShape → $outShape';

    // Pre-allocate input buffer tái sử dụng giữa các frame
    final inputFloat = Float32List(inH * inW * inC);
    final inputUint8 = Uint8List(inH * inW * inC);
    final lumaGrid = Float32List(inH * inW);

    final List<_FrameVote> ringBuffer = [];

    boot.replyPort.send(
      _YoloWorkerReady(
        sendPort: cmdPort.sendPort,
        ok: true,
        error: null,
        modelShapeSummary: summary,
      ),
    );

    cmdPort.listen((msg) {
      final activeInterpreter = interpreter;
      if (msg is _YoloDisposeMsg) {
        if (activeInterpreter != null && !activeInterpreter.isDeleted) {
          activeInterpreter.close();
        }
        if (segInterpreter != null && !segInterpreter.isDeleted) {
          segInterpreter.close();
        }
        options?.delete();
        segOptions?.delete();
        cmdPort.close();
        Isolate.exit();
      }

      if (msg is _YoloResetMsg) {
        ringBuffer.clear();
        return;
      }

      if (msg is _YoloInferCameraMsg) {
        if (activeInterpreter == null) return;
        final sw = Stopwatch()..start();
        final precheck = _prepareCameraInputAndPrecheck(
          msg: msg,
          inW: inW,
          inH: inH,
          inC: inC,
          isNchw: isNchw,
          inType: inType,
          inScale: inTensor.params.scale,
          inZeroPoint: inTensor.params.zeroPoint,
          inputFloat: inputFloat,
          inputUint8: inputUint8,
          lumaGrid: lumaGrid,
        );

        if (precheck != null) {
          ringBuffer.clear();
          sw.stop();
          boot.replyPort.send(
            _YoloWorkerResponse(
              requestId: msg.requestId,
              status: precheck.status,
              labelVi: 'Chưa xác định',
              confidence: 0.0,
              hintVi: precheck.hintVi,
              inferenceMs: sw.elapsedMilliseconds,
              rawTopLabel: precheck.rawTag,
              rawTopConfidence: 0.0,
              boundingBox: null,
              headGuideBox: null,
              isCocoPersonMode: outShape.length == 3,
            ),
          );
          return;
        }

        var res = _runAndDecode(
          interpreter: activeInterpreter,
          outShape: outShape,
          outType: outType,
          outScale: outTensor.params.scale,
          outZeroPoint: outTensor.params.zeroPoint,
          inW: inW,
          inH: inH,
          inputBytes: inType == TensorType.float32
              ? inputFloat.buffer.asUint8List()
              : inputUint8,
          labelsConfig: labelsConfig,
        );

        if (res.status == YoloStatus.recognized &&
            res.isCocoPersonMode &&
            res.boundingBox != null &&
            segInterpreter != null &&
            segInputFloat != null &&
            inType == TensorType.float32) {
          res = _refineHairstyleWithTflite(
            yoloRes: res,
            srcFloat: inputFloat,
            srcW: inW,
            srcH: inH,
            srcC: inC,
            isSrcNchw: isNchw,
            segInterpreter: segInterpreter,
            segInputFloat: segInputFloat,
            segInW: segInW,
            segInH: segInH,
            segOutW: segOutW,
            segOutH: segOutH,
            segOutC: segOutC,
          );
        }
        sw.stop();

        final smoothed = _applyTemporalSmoothing(
          raw: res,
          ringBuffer: ringBuffer,
        );

        boot.replyPort.send(
          _YoloWorkerResponse(
            requestId: msg.requestId,
            status: smoothed.status,
            labelVi: smoothed.labelVi,
            confidence: smoothed.confidence,
            hintVi: smoothed.hintVi,
            inferenceMs: sw.elapsedMilliseconds,
            rawTopLabel: smoothed.rawTopLabel,
            rawTopConfidence: smoothed.rawTopConfidence,
            boundingBox: smoothed.boundingBox,
            headGuideBox: smoothed.headGuideBox,
            isCocoPersonMode: smoothed.isCocoPersonMode,
            hairAnalysisSummary: smoothed.hairAnalysisSummary,
            hairstyleKey: smoothed.hairstyleKey,
          ),
        );
        return;
      }

      if (msg is _YoloInferStaticMsg) {
        if (activeInterpreter == null) return;
        final sw = Stopwatch()..start();
        final precheck = _prepareStaticInputAndPrecheck(
          msg: msg,
          inW: inW,
          inH: inH,
          inC: inC,
          isNchw: isNchw,
          inType: inType,
          inScale: inTensor.params.scale,
          inZeroPoint: inTensor.params.zeroPoint,
          inputFloat: inputFloat,
          inputUint8: inputUint8,
          lumaGrid: lumaGrid,
        );

        if (precheck != null) {
          sw.stop();
          boot.replyPort.send(
            _YoloWorkerResponse(
              requestId: msg.requestId,
              status: precheck.status,
              labelVi: 'Chưa xác định',
              confidence: 0.0,
              hintVi: precheck.hintVi,
              inferenceMs: sw.elapsedMilliseconds,
              rawTopLabel: precheck.rawTag,
              rawTopConfidence: 0.0,
              boundingBox: null,
              headGuideBox: null,
              isCocoPersonMode: outShape.length == 3,
            ),
          );
          return;
        }

        var res = _runAndDecode(
          interpreter: activeInterpreter,
          outShape: outShape,
          outType: outType,
          outScale: outTensor.params.scale,
          outZeroPoint: outTensor.params.zeroPoint,
          inW: inW,
          inH: inH,
          inputBytes: inType == TensorType.float32
              ? inputFloat.buffer.asUint8List()
              : inputUint8,
          labelsConfig: labelsConfig,
        );

        if (res.status == YoloStatus.recognized &&
            res.isCocoPersonMode &&
            res.boundingBox != null &&
            segInterpreter != null &&
            segInputFloat != null &&
            inType == TensorType.float32) {
          res = _refineHairstyleWithTflite(
            yoloRes: res,
            srcFloat: inputFloat,
            srcW: inW,
            srcH: inH,
            srcC: inC,
            isSrcNchw: isNchw,
            segInterpreter: segInterpreter,
            segInputFloat: segInputFloat,
            segInW: segInW,
            segInH: segInH,
            segOutW: segOutW,
            segOutH: segOutH,
            segOutC: segOutC,
          );
        }
        sw.stop();

        boot.replyPort.send(
          _YoloWorkerResponse(
            requestId: msg.requestId,
            status: res.status,
            labelVi: res.labelVi,
            confidence: res.confidence,
            hintVi: res.hintVi,
            inferenceMs: sw.elapsedMilliseconds,
            rawTopLabel: res.rawTopLabel,
            rawTopConfidence: res.rawTopConfidence,
            boundingBox: res.boundingBox,
            headGuideBox: res.headGuideBox,
            isCocoPersonMode: res.isCocoPersonMode,
            hairAnalysisSummary: res.hairAnalysisSummary,
            hairstyleKey: res.hairstyleKey,
          ),
        );
      }
    });
  } catch (e) {
    if (interpreter != null && !interpreter.isDeleted) {
      interpreter.close();
    }
    if (segInterpreter != null && !segInterpreter.isDeleted) {
      segInterpreter.close();
    }
    options?.delete();
    segOptions?.delete();
    boot.replyPort.send(
      _YoloWorkerReady(
        sendPort: null,
        ok: false,
        error: 'Không khởi tạo được bộ suy luận YOLO on-device: $e',
        modelShapeSummary: '',
      ),
    );
    cmdPort.close();
  }
}

class _PrecheckFail {
  final YoloStatus status;
  final String hintVi;
  final String rawTag;

  const _PrecheckFail({
    required this.status,
    required this.hintVi,
    required this.rawTag,
  });
}

_PrecheckFail? _prepareCameraInputAndPrecheck({
  required _YoloInferCameraMsg msg,
  required int inW,
  required int inH,
  required int inC,
  required bool isNchw,
  required TensorType inType,
  required double inScale,
  required int inZeroPoint,
  required Float32List inputFloat,
  required Uint8List inputUint8,
  required Float32List lumaGrid,
}) {
  final srcW = msg.width;
  final srcH = msg.height;
  if (srcW <= 0 || srcH <= 0 || msg.planes.isEmpty) {
    return const _PrecheckFail(
      status: YoloStatus.unknownEmptyOrBlurry,
      hintVi: 'Chưa nhận được dữ liệu hình ảnh từ camera.',
      rawTag: 'empty_frame',
    );
  }

  final p0 = msg.planes[0].bytes.materialize().asUint8List();
  final yRowStride = msg.planes[0].bytesPerRow;

  final Uint8List? p1 =
      msg.planes.length > 1 ? msg.planes[1].bytes.materialize().asUint8List() : null;
  final int uRowStride = msg.planes.length > 1 ? msg.planes[1].bytesPerRow : 0;
  final int uPixelStride =
      msg.planes.length > 1 ? (msg.planes[1].bytesPerPixel ?? 1) : 1;

  final Uint8List? p2 =
      msg.planes.length > 2 ? msg.planes[2].bytes.materialize().asUint8List() : null;
  final int vRowStride = msg.planes.length > 2 ? msg.planes[2].bytesPerRow : 0;
  final int vPixelStride =
      msg.planes.length > 2 ? (msg.planes[2].bytesPerPixel ?? 1) : 1;

  final rot = ((msg.sensorOrientation % 360) + 360) % 360;
  final planeSize = inW * inH;
  final invW = inW > 1 ? 1.0 / (inW - 1) : 1.0;
  final invH = inH > 1 ? 1.0 / (inH - 1) : 1.0;

  for (int dy = 0; dy < inH; dy++) {
    final vNorm = dy * invH;
    final rowOffset = dy * inW;
    for (int dx = 0; dx < inW; dx++) {
      double uNorm = dx * invW;
      if (msg.isFrontCamera) {
        uNorm = 1.0 - uNorm;
      }

      double sxNorm;
      double syNorm;
      if (rot == 90) {
        sxNorm = vNorm;
        syNorm = 1.0 - uNorm;
      } else if (rot == 180) {
        sxNorm = 1.0 - uNorm;
        syNorm = 1.0 - vNorm;
      } else if (rot == 270) {
        sxNorm = 1.0 - vNorm;
        syNorm = uNorm;
      } else {
        sxNorm = uNorm;
        syNorm = vNorm;
      }

      final sx = (sxNorm * (srcW - 1)).round().clamp(0, srcW - 1);
      final sy = (syNorm * (srcH - 1)).round().clamp(0, srcH - 1);

      int r;
      int g;
      int b;

      if (msg.formatRawGroup == 2 && msg.planes.length == 1) {
        // BGRA8888 (iOS)
        final offset = sy * yRowStride + sx * 4;
        b = offset < p0.length ? p0[offset] : 0;
        g = offset + 1 < p0.length ? p0[offset + 1] : 0;
        r = offset + 2 < p0.length ? p0[offset + 2] : 0;
      } else if (p1 != null && p2 != null) {
        // YUV_420_888 (3 planes)
        final yIdx = sy * yRowStride + sx;
        final uvx = sx >> 1;
        final uvy = sy >> 1;
        final uIdx = uvy * uRowStride + uvx * uPixelStride;
        final vIdx = uvy * vRowStride + uvx * vPixelStride;

        final yVal = yIdx < p0.length ? p0[yIdx] : 0;
        final uVal = (uIdx < p1.length ? p1[uIdx] : 128) - 128;
        final vVal = (vIdx < p2.length ? p2[vIdx] : 128) - 128;

        r = (yVal + ((359 * vVal) >> 8)).clamp(0, 255);
        g = (yVal - ((88 * uVal + 183 * vVal) >> 8)).clamp(0, 255);
        b = (yVal + ((454 * uVal) >> 8)).clamp(0, 255);
      } else if (p1 != null) {
        // NV21 (2 planes: Y, VU interleaved)
        final yIdx = sy * yRowStride + sx;
        final uvx = sx >> 1;
        final uvy = sy >> 1;
        final vuIdx = uvy * uRowStride + uvx * 2;
        final yVal = yIdx < p0.length ? p0[yIdx] : 0;
        final vVal = (vuIdx < p1.length ? p1[vuIdx] : 128) - 128;
        final uVal = (vuIdx + 1 < p1.length ? p1[vuIdx + 1] : 128) - 128;

        r = (yVal + ((359 * vVal) >> 8)).clamp(0, 255);
        g = (yVal - ((88 * uVal + 183 * vVal) >> 8)).clamp(0, 255);
        b = (yVal + ((454 * uVal) >> 8)).clamp(0, 255);
      } else {
        final yIdx = sy * yRowStride + sx;
        final yVal = yIdx < p0.length ? p0[yIdx] : 0;
        r = yVal;
        g = yVal;
        b = yVal;
      }

      lumaGrid[rowOffset + dx] = 0.299 * r + 0.587 * g + 0.114 * b;
      _writeTensorPixel(
        idx: rowOffset + dx,
        planeSize: planeSize,
        inC: inC,
        isNchw: isNchw,
        inType: inType,
        inScale: inScale,
        inZeroPoint: inZeroPoint,
        r: r,
        g: g,
        b: b,
        inputFloat: inputFloat,
        inputUint8: inputUint8,
      );
    }
  }

  return _evaluateRoiQuality(lumaGrid, inW, inH);
}

_PrecheckFail? _prepareStaticInputAndPrecheck({
  required _YoloInferStaticMsg msg,
  required int inW,
  required int inH,
  required int inC,
  required bool isNchw,
  required TensorType inType,
  required double inScale,
  required int inZeroPoint,
  required Float32List inputFloat,
  required Uint8List inputUint8,
  required Float32List lumaGrid,
}) {
  late final Uint8List rgba;
  late final int srcW;
  late final int srcH;

  if (msg.encodedImage != null) {
    final encoded = msg.encodedImage!.materialize().asUint8List();
    final decoded = img.decodeImage(encoded);
    if (decoded == null) {
      return const _PrecheckFail(
        status: YoloStatus.unknownEmptyOrBlurry,
        hintVi: 'Không giải mã được ảnh mẫu để suy luận.',
        rawTag: 'decode_failed',
      );
    }
    final resized = (decoded.width == inW && decoded.height == inH)
        ? decoded
        : img.copyResize(
            decoded,
            width: inW,
            height: inH,
            interpolation: img.Interpolation.linear,
          );
    srcW = resized.width;
    srcH = resized.height;
    final planeSize = inW * inH;
    for (int y = 0; y < inH; y++) {
      final rowOffset = y * inW;
      for (int x = 0; x < inW; x++) {
        final px = resized.getPixel(x, y);
        final r = px.r.toInt().clamp(0, 255);
        final g = px.g.toInt().clamp(0, 255);
        final b = px.b.toInt().clamp(0, 255);
        lumaGrid[rowOffset + x] = 0.299 * r + 0.587 * g + 0.114 * b;
        _writeTensorPixel(
          idx: rowOffset + x,
          planeSize: planeSize,
          inC: inC,
          isNchw: isNchw,
          inType: inType,
          inScale: inScale,
          inZeroPoint: inZeroPoint,
          r: r,
          g: g,
          b: b,
          inputFloat: inputFloat,
          inputUint8: inputUint8,
        );
      }
    }
    return _evaluateRoiQuality(lumaGrid, srcW, srcH);
  }

  if (msg.rgbaImage != null && msg.width > 0 && msg.height > 0) {
    rgba = msg.rgbaImage!.materialize().asUint8List();
    srcW = msg.width;
    srcH = msg.height;
    final planeSize = inW * inH;
    final invW = inW > 1 ? (srcW - 1) / (inW - 1) : 0.0;
    final invH = inH > 1 ? (srcH - 1) / (inH - 1) : 0.0;
    for (int y = 0; y < inH; y++) {
      final sy = (y * invH).round().clamp(0, srcH - 1);
      final rowOffset = y * inW;
      for (int x = 0; x < inW; x++) {
        final sx = (x * invW).round().clamp(0, srcW - 1);
        final pIdx = (sy * srcW + sx) * 4;
        final r = pIdx < rgba.length ? rgba[pIdx] : 0;
        final g = pIdx + 1 < rgba.length ? rgba[pIdx + 1] : 0;
        final b = pIdx + 2 < rgba.length ? rgba[pIdx + 2] : 0;
        lumaGrid[rowOffset + x] = 0.299 * r + 0.587 * g + 0.114 * b;
        _writeTensorPixel(
          idx: rowOffset + x,
          planeSize: planeSize,
          inC: inC,
          isNchw: isNchw,
          inType: inType,
          inScale: inScale,
          inZeroPoint: inZeroPoint,
          r: r,
          g: g,
          b: b,
          inputFloat: inputFloat,
          inputUint8: inputUint8,
        );
      }
    }
    return _evaluateRoiQuality(lumaGrid, inW, inH);
  }

  return const _PrecheckFail(
    status: YoloStatus.unknownEmptyOrBlurry,
    hintVi: 'Không có ảnh đầu vào hợp lệ.',
    rawTag: 'empty_static',
  );
}

void _writeTensorPixel({
  required int idx,
  required int planeSize,
  required int inC,
  required bool isNchw,
  required TensorType inType,
  required double inScale,
  required int inZeroPoint,
  required int r,
  required int g,
  required int b,
  required Float32List inputFloat,
  required Uint8List inputUint8,
}) {
  if (inType == TensorType.float32) {
    final rf = r / 255.0;
    final gf = g / 255.0;
    final bf = b / 255.0;
    if (isNchw) {
      inputFloat[idx] = rf;
      inputFloat[planeSize + idx] = gf;
      inputFloat[planeSize * 2 + idx] = bf;
    } else {
      final base = idx * inC;
      inputFloat[base] = rf;
      inputFloat[base + 1] = gf;
      inputFloat[base + 2] = bf;
    }
  } else if (inType == TensorType.uint8) {
    if (isNchw) {
      inputUint8[idx] = r;
      inputUint8[planeSize + idx] = g;
      inputUint8[planeSize * 2 + idx] = b;
    } else {
      final base = idx * inC;
      inputUint8[base] = r;
      inputUint8[base + 1] = g;
      inputUint8[base + 2] = b;
    }
  } else if (inType == TensorType.int8) {
    final safeScale = inScale == 0 ? (1.0 / 255.0) : inScale;
    final rq = ((r / 255.0) / safeScale + inZeroPoint).round().clamp(-128, 127);
    final gq = ((g / 255.0) / safeScale + inZeroPoint).round().clamp(-128, 127);
    final bq = ((b / 255.0) / safeScale + inZeroPoint).round().clamp(-128, 127);
    if (isNchw) {
      inputUint8[idx] = rq & 0xFF;
      inputUint8[planeSize + idx] = gq & 0xFF;
      inputUint8[planeSize * 2 + idx] = bq & 0xFF;
    } else {
      final base = idx * inC;
      inputUint8[base] = rq & 0xFF;
      inputUint8[base + 1] = gq & 0xFF;
      inputUint8[base + 2] = bq & 0xFF;
    }
  }
}

/// Kiểm tra độ sáng (meanLuma) và độ tương phản / nét (stdLuma + Laplacian variance) trên ROI 60% trung tâm.
_PrecheckFail? _evaluateRoiQuality(Float32List lumaGrid, int w, int h) {
  final x0 = (w * 0.20).round().clamp(1, w - 2);
  final x1 = (w * 0.80).round().clamp(x0 + 2, w - 1);
  final y0 = (h * 0.20).round().clamp(1, h - 2);
  final y1 = (h * 0.80).round().clamp(y0 + 2, h - 1);

  final step = math.max(1, math.min(w, h) ~/ 96);
  double sum = 0.0;
  double sumSq = 0.0;
  double lapSum = 0.0;
  double lapSq = 0.0;
  int count = 0;

  for (int y = y0; y < y1; y += step) {
    final row = y * w;
    for (int x = x0; x < x1; x += step) {
      final c = lumaGrid[row + x];
      sum += c;
      sumSq += c * c;

      final lap = 4.0 * c -
          lumaGrid[row + x - 1] -
          lumaGrid[row + x + 1] -
          lumaGrid[(y - 1) * w + x] -
          lumaGrid[(y + 1) * w + x];
      lapSum += lap;
      lapSq += lap * lap;
      count++;
    }
  }

  if (count == 0) {
    return const _PrecheckFail(
      status: YoloStatus.unknownEmptyOrBlurry,
      hintVi: 'Khung hình không hợp lệ, vui lòng giữ tóc rõ trong khung.',
      rawTag: 'empty_roi',
    );
  }

  final mean = sum / count;
  final variance = math.max(0.0, (sumSq / count) - mean * mean);
  final stdLuma = math.sqrt(variance);

  final lapMean = lapSum / count;
  final lapVar = math.max(0.0, (lapSq / count) - lapMean * lapMean);

  if (mean < 38.0) {
    return _PrecheckFail(
      status: YoloStatus.unknownLowLight,
      hintVi:
          'Ánh sáng yếu (độ sáng ${mean.round()}/255), vui lòng hướng về nơi đủ sáng và giữ tóc rõ trong khung.',
      rawTag: 'low_light(luma=${mean.round()})',
    );
  }

  if (stdLuma < 11.0 || lapVar < 45.0) {
    return _PrecheckFail(
      status: YoloStatus.unknownEmptyOrBlurry,
      hintVi:
          'Khung hình quá mờ hoặc nền trống, hãy đưa khuôn mặt và mái tóc rõ nét vào giữa khung.',
      rawTag: 'blank_or_blur(std=${stdLuma.toStringAsFixed(1)})',
    );
  }

  return null;
}

class _RawDecodeResult {
  final YoloStatus status;
  final String labelVi;
  final double confidence;
  final String hintVi;
  final String rawTopLabel;
  final double rawTopConfidence;
  final YoloBoundingBox? boundingBox;
  final YoloBoundingBox? headGuideBox;
  final bool isCocoPersonMode;
  final String? hairAnalysisSummary;
  final String? hairstyleKey;

  const _RawDecodeResult({
    required this.status,
    required this.labelVi,
    required this.confidence,
    required this.hintVi,
    required this.rawTopLabel,
    required this.rawTopConfidence,
    required this.boundingBox,
    required this.headGuideBox,
    required this.isCocoPersonMode,
    this.hairAnalysisSummary,
    this.hairstyleKey,
  });
}

_RawDecodeResult _runAndDecode({
  required Interpreter interpreter,
  required List<int> outShape,
  required TensorType outType,
  required double outScale,
  required int outZeroPoint,
  required int inW,
  required int inH,
  required Uint8List inputBytes,
  required YoloLabelsConfig labelsConfig,
}) {
  interpreter.runInference([inputBytes]);
  final outRaw = interpreter.getOutputTensor(0).data;

  // Trích xuất giá trị float nhanh theo đúng kiểu tensor
  final numOut = outShape.fold<int>(1, (acc, e) => acc * e);
  final Float32List scores;
  if (outType == TensorType.float32) {
    if (outRaw.offsetInBytes % 4 == 0) {
      scores = Float32List.view(outRaw.buffer, outRaw.offsetInBytes, numOut);
    } else {
      final bd = ByteData.sublistView(outRaw);
      scores = Float32List(numOut);
      for (int i = 0; i < numOut; i++) {
        scores[i] = bd.getFloat32(i * 4, Endian.little);
      }
    }
  } else if (outType == TensorType.uint8) {
    final s = outScale == 0 ? 1.0 : outScale;
    scores = Float32List(numOut);
    for (int i = 0; i < numOut; i++) {
      scores[i] = (outRaw[i] - outZeroPoint) * s;
    }
  } else if (outType == TensorType.int8) {
    final s = outScale == 0 ? 1.0 : outScale;
    final bd = ByteData.sublistView(outRaw);
    scores = Float32List(numOut);
    for (int i = 0; i < numOut; i++) {
      scores[i] = (bd.getInt8(i) - outZeroPoint) * s;
    }
  } else {
    final bd = ByteData.sublistView(outRaw);
    scores = Float32List(numOut);
    for (int i = 0; i < math.min(numOut, outRaw.length ~/ 2); i++) {
      scores[i] = _float16ToDouble(bd.getUint16(i * 2, Endian.little));
    }
  }

  final threshold = labelsConfig.defaultThreshold;

  // Nhánh 1: YOLOv8 Detection [1, 84, 5376] hoặc [1, 4+C, N] hoặc [1, N, 4+C]
  if (outShape.length == 3) {
    return _decodeDetectionOutput(
      scores: scores,
      outShape: outShape,
      inW: inW,
      inH: inH,
      threshold: threshold,
      labelsConfig: labelsConfig,
    );
  }

  // Nhánh 2: Classification [1, N] (ví dụ mô hình 9 lớp kiểu tóc VN)
  return _decodeClassificationOutput(
    scores: scores,
    numClasses: outShape.last,
    threshold: threshold,
    labelsConfig: labelsConfig,
  );
}

_RawDecodeResult _decodeDetectionOutput({
  required Float32List scores,
  required List<int> outShape,
  required int inW,
  required int inH,
  required double threshold,
  required YoloLabelsConfig labelsConfig,
}) {
  final d1 = outShape[1];
  final d2 = outShape[2];
  final channelFirst = d1 < d2; // [1, 84, 5376] -> channelFirst = true
  final channels = channelFirst ? d1 : d2;
  final anchors = channelFirst ? d2 : d1;
  final numClasses = math.max(1, channels - 4);
  final isCoco80 = numClasses == 80;

  double readVal(int c, int a) {
    return channelFirst ? scores[c * anchors + a] : scores[a * channels + c];
  }

  double normProb(double v) {
    if (v >= 0.0 && v <= 1.0) return v;
    return 1.0 / (1.0 + math.exp(-v.clamp(-20.0, 20.0)));
  }

  // Xác định xem tọa độ box đang chuẩn hóa [0..1] hay pixel [0..inW]
  double maxCoordProbe = 0.0;
  for (int a = 0; a < math.min(anchors, 32); a++) {
    for (int c = 0; c < 4; c++) {
      final v = readVal(c, a).abs();
      if (v > maxCoordProbe) maxCoordProbe = v;
    }
  }
  final isNormalizedCoords = maxCoordProbe <= 2.0;

  final List<_CandidateBox> candidates = [];
  double bestRawPersonOrAny = 0.0;
  int bestRawClassIdx = 0;

  for (int a = 0; a < anchors; a++) {
    if (isCoco80) {
      // Trọng số YOLOv8n COCO-80: class 0 = person
      final personConf = normProb(readVal(4, a));
      if (personConf > bestRawPersonOrAny) {
        bestRawPersonOrAny = personConf;
        bestRawClassIdx = 0;
      }
      if (personConf < threshold) continue;

      final cxRaw = readVal(0, a);
      final cyRaw = readVal(1, a);
      final wRaw = readVal(2, a);
      final hRaw = readVal(3, a);

      final cx = isNormalizedCoords ? cxRaw : cxRaw / inW;
      final cy = isNormalizedCoords ? cyRaw : cyRaw / inH;
      final bw = isNormalizedCoords ? wRaw : wRaw / inW;
      final bh = isNormalizedCoords ? hRaw : hRaw / inH;

      final left = (cx - bw * 0.5).clamp(0.0, 1.0);
      final top = (cy - bh * 0.5).clamp(0.0, 1.0);
      final right = (cx + bw * 0.5).clamp(0.0, 1.0);
      final bottom = (cy + bh * 0.5).clamp(0.0, 1.0);

      if (right - left >= 0.06 && bottom - top >= 0.08) {
        candidates.add(
          _CandidateBox(
            classId: 0,
            confidence: personConf,
            left: left,
            top: top,
            right: right,
            bottom: bottom,
          ),
        );
      }
    } else {
      int bestCls = 0;
      double bestScore = -1.0;
      for (int c = 0; c < numClasses; c++) {
        final sc = normProb(readVal(4 + c, a));
        if (sc > bestScore) {
          bestScore = sc;
          bestCls = c;
        }
      }
      if (bestScore > bestRawPersonOrAny) {
        bestRawPersonOrAny = bestScore;
        bestRawClassIdx = bestCls;
      }
      if (bestScore < threshold) continue;

      final cxRaw = readVal(0, a);
      final cyRaw = readVal(1, a);
      final wRaw = readVal(2, a);
      final hRaw = readVal(3, a);

      final cx = isNormalizedCoords ? cxRaw : cxRaw / inW;
      final cy = isNormalizedCoords ? cyRaw : cyRaw / inH;
      final bw = isNormalizedCoords ? wRaw : wRaw / inW;
      final bh = isNormalizedCoords ? hRaw : hRaw / inH;

      final left = (cx - bw * 0.5).clamp(0.0, 1.0);
      final top = (cy - bh * 0.5).clamp(0.0, 1.0);
      final right = (cx + bw * 0.5).clamp(0.0, 1.0);
      final bottom = (cy + bh * 0.5).clamp(0.0, 1.0);

      if (right - left >= 0.06 && bottom - top >= 0.08) {
        candidates.add(
          _CandidateBox(
            classId: bestCls,
            confidence: bestScore,
            left: left,
            top: top,
            right: right,
            bottom: bottom,
          ),
        );
      }
    }
  }

  if (candidates.isEmpty) {
    final rawName = isCoco80
        ? 'person'
        : (labelsConfig.findByIndex(bestRawClassIdx)?.key ??
            'class_$bestRawClassIdx');
    return _RawDecodeResult(
      status: YoloStatus.unknownLowConfidence,
      labelVi: 'Chưa xác định',
      confidence: bestRawPersonOrAny,
      hintVi:
          'Chưa thấy rõ người / mái tóc (độ tin cậy < ${(threshold * 100).round()}%). Hãy giữ tóc rõ trong khung và đủ sáng.',
      rawTopLabel: rawName,
      rawTopConfidence: bestRawPersonOrAny,
      boundingBox: null,
      headGuideBox: null,
      isCocoPersonMode: isCoco80,
    );
  }

  // NMS IoU = 0.45
  final kept = _nonMaxSuppression(candidates, iouThreshold: 0.45);
  // Ưu tiên box lớn gần tâm khung hình & độ tin cậy cao
  kept.sort((a, b) {
    final cxA = (a.left + a.right) * 0.5;
    final cyA = (a.top + a.bottom) * 0.5;
    final distA = (cxA - 0.5).abs() + (cyA - 0.5).abs();
    final scoreA = a.confidence * (0.7 + 0.3 * math.min(1.0, a.area * 2.5)) -
        distA * 0.15;

    final cxB = (b.left + b.right) * 0.5;
    final cyB = (b.top + b.bottom) * 0.5;
    final distB = (cxB - 0.5).abs() + (cyB - 0.5).abs();
    final scoreB = b.confidence * (0.7 + 0.3 * math.min(1.0, b.area * 2.5)) -
        distB * 0.15;
    return scoreB.compareTo(scoreA);
  });

  final best = kept.first;

  if (isCoco80) {
    final boxW = best.right - best.left;
    final boxH = best.bottom - best.top;
    // Khung vùng đầu/tóc ước lượng phía trên đối tượng person
    final headBox = YoloBoundingBox(
      left: (best.left + boxW * 0.12).clamp(0.0, 1.0),
      top: best.top,
      right: (best.right - boxW * 0.12).clamp(0.0, 1.0),
      bottom: (best.top + boxH * 0.44).clamp(0.0, 1.0),
      confidence: best.confidence,
      labelVi: 'Vùng đầu / tóc',
    );
    const label = 'Phát hiện người / Vùng tóc';
    return _RawDecodeResult(
      status: YoloStatus.recognized,
      labelVi: label,
      confidence: best.confidence,
      hintVi:
          'Đã định vị vùng đầu/tóc (COCO person · trọng số hiện tại phát hiện đối tượng người, chờ fine-tune 9 kiểu tóc VN).',
      rawTopLabel: 'person',
      rawTopConfidence: best.confidence,
      boundingBox: YoloBoundingBox(
        left: best.left,
        top: best.top,
        right: best.right,
        bottom: best.bottom,
        confidence: best.confidence,
        labelVi: label,
      ),
      headGuideBox: headBox,
      isCocoPersonMode: true,
    );
  }

  final entry = labelsConfig.findByIndex(best.classId);
  if (entry == null || entry.isUnknownClass) {
    return _RawDecodeResult(
      status: YoloStatus.unknownOutOfLabel,
      labelVi: 'Chưa xác định',
      confidence: best.confidence,
      hintVi:
          'Kiểu tóc nằm ngoài bộ nhãn mẫu hoặc bị che khuất. Hãy đưa tóc rõ vào khung.',
      rawTopLabel: entry?.key ?? 'other_unknown',
      rawTopConfidence: best.confidence,
      boundingBox: null,
      headGuideBox: null,
      isCocoPersonMode: false,
    );
  }

  return _RawDecodeResult(
    status: YoloStatus.recognized,
    labelVi: entry.viName,
    confidence: best.confidence,
    hintVi: 'Nhận diện kiểu tóc trực tiếp trên máy (0 byte gửi đi).',
    rawTopLabel: entry.key,
    rawTopConfidence: best.confidence,
    boundingBox: YoloBoundingBox(
      left: best.left,
      top: best.top,
      right: best.right,
      bottom: best.bottom,
      confidence: best.confidence,
      labelVi: entry.viName,
    ),
    headGuideBox: null,
    isCocoPersonMode: false,
  );
}

_RawDecodeResult _decodeClassificationOutput({
  required Float32List scores,
  required int numClasses,
  required double threshold,
  required YoloLabelsConfig labelsConfig,
}) {
  if (numClasses <= 0) {
    return const _RawDecodeResult(
      status: YoloStatus.unknownLowConfidence,
      labelVi: 'Chưa xác định',
      confidence: 0.0,
      hintVi: 'Chưa nhận diện được kiểu tóc, hãy giữ tóc rõ trong khung.',
      rawTopLabel: 'empty_classes',
      rawTopConfidence: 0.0,
      boundingBox: null,
      headGuideBox: null,
      isCocoPersonMode: false,
    );
  }

  final probs = Float32List(numClasses);
  double sum = 0.0;
  bool alreadyNormalized = true;
  for (int i = 0; i < numClasses; i++) {
    final v = scores[i];
    if (v < 0.0 || v > 1.0) alreadyNormalized = false;
    sum += v;
  }

  if (alreadyNormalized && (sum - 1.0).abs() < 1e-2) {
    for (int i = 0; i < numClasses; i++) {
      probs[i] = scores[i];
    }
  } else {
    double maxLogit = scores[0];
    for (int i = 1; i < numClasses; i++) {
      if (scores[i] > maxLogit) maxLogit = scores[i];
    }
    double expSum = 0.0;
    for (int i = 0; i < numClasses; i++) {
      final e = math.exp((scores[i] - maxLogit).clamp(-30.0, 30.0));
      probs[i] = e;
      expSum += e;
    }
    if (expSum > 0) {
      for (int i = 0; i < numClasses; i++) {
        probs[i] /= expSum;
      }
    }
  }

  int top1Idx = 0;
  double top1 = probs[0];
  double top2 = 0.0;
  for (int i = 1; i < numClasses; i++) {
    final p = probs[i];
    if (p > top1) {
      top2 = top1;
      top1 = p;
      top1Idx = i;
    } else if (p > top2) {
      top2 = p;
    }
  }

  double entropy = 0.0;
  for (int i = 0; i < numClasses; i++) {
    final p = probs[i];
    if (p > 1e-7) {
      entropy -= p * math.log(p);
    }
  }
  final maxEntropy = numClasses > 1 ? math.log(numClasses) : 1.0;
  final normEntropy = entropy / maxEntropy;

  final entry = labelsConfig.findByIndex(top1Idx);
  final rawKey = entry?.key ?? 'class_$top1Idx';

  if (top1 < threshold) {
    return _RawDecodeResult(
      status: YoloStatus.unknownLowConfidence,
      labelVi: 'Chưa xác định',
      confidence: top1,
      hintVi:
          'Độ tin cậy dưới ${(threshold * 100).round()}%. Vui lòng giữ tóc rõ trong khung, đủ ánh sáng và bỏ mũ.',
      rawTopLabel: rawKey,
      rawTopConfidence: top1,
      boundingBox: null,
      headGuideBox: null,
      isCocoPersonMode: false,
    );
  }

  if (entry == null ||
      entry.isUnknownClass ||
      (numClasses >= 2 && (top1 - top2) < 0.15) ||
      normEntropy > 0.78) {
    return _RawDecodeResult(
      status: YoloStatus.unknownOutOfLabel,
      labelVi: 'Chưa xác định',
      confidence: top1,
      hintVi:
          'Kiểu tóc chưa rõ hoặc nằm ngoài bộ nhãn 8 kiểu tóc mẫu. Hãy thử điều chỉnh góc mặt.',
      rawTopLabel: rawKey,
      rawTopConfidence: top1,
      boundingBox: null,
      headGuideBox: null,
      isCocoPersonMode: false,
    );
  }

  return _RawDecodeResult(
    status: YoloStatus.recognized,
    labelVi: entry.viName,
    confidence: top1,
    hintVi: 'Nhận diện trực tiếp trên máy (0 byte ảnh gửi đi).',
    rawTopLabel: entry.key,
    rawTopConfidence: top1,
    boundingBox: YoloBoundingBox(
      left: 0.18,
      top: 0.12,
      right: 0.82,
      bottom: 0.84,
      confidence: top1,
      labelVi: entry.viName,
    ),
    headGuideBox: null,
    isCocoPersonMode: false,
  );
}

List<_CandidateBox> _nonMaxSuppression(
  List<_CandidateBox> boxes, {
  required double iouThreshold,
}) {
  final sorted = List<_CandidateBox>.from(boxes)
    ..sort((a, b) => b.confidence.compareTo(a.confidence));
  final List<_CandidateBox> kept = [];

  for (final cand in sorted) {
    bool suppressed = false;
    for (final k in kept) {
      if (_computeIoU(cand, k) > iouThreshold) {
        suppressed = true;
        break;
      }
    }
    if (!suppressed) {
      kept.add(cand);
      if (kept.length >= 10) break;
    }
  }
  return kept;
}

double _computeIoU(_CandidateBox a, _CandidateBox b) {
  final interLeft = math.max(a.left, b.left);
  final interTop = math.max(a.top, b.top);
  final interRight = math.min(a.right, b.right);
  final interBottom = math.min(a.bottom, b.bottom);

  final interW = math.max(0.0, interRight - interLeft);
  final interH = math.max(0.0, interBottom - interTop);
  final interArea = interW * interH;
  if (interArea <= 0.0) return 0.0;

  final unionArea = a.area + b.area - interArea;
  return unionArea > 0.0 ? interArea / unionArea : 0.0;
}

_RawDecodeResult _applyTemporalSmoothing({
  required _RawDecodeResult raw,
  required List<_FrameVote> ringBuffer,
}) {
  if (raw.status != YoloStatus.recognized) {
    ringBuffer.clear();
    return raw;
  }

  ringBuffer.add(
    _FrameVote(
      key: raw.rawTopLabel,
      labelVi: raw.labelVi,
      confidence: raw.confidence,
      box: raw.boundingBox,
      headGuideBox: raw.headGuideBox,
      isCocoPersonMode: raw.isCocoPersonMode,
      hairAnalysisSummary: raw.hairAnalysisSummary,
      hairstyleKey: raw.hairstyleKey,
    ),
  );
  if (ringBuffer.length > 5) {
    ringBuffer.removeAt(0);
  }

  // Đếm đa số trong cửa sổ trượt 3-5 frame (frame đầu tiên hiển thị ngay nếu chỉ có 1 frame)
  final Map<String, List<_FrameVote>> grouped = {};
  for (final v in ringBuffer) {
    grouped.putIfAbsent(v.key, () => []).add(v);
  }

  String bestKey = raw.rawTopLabel;
  List<_FrameVote> bestVotes = grouped[raw.rawTopLabel]!;
  for (final entry in grouped.entries) {
    if (entry.value.length > bestVotes.length) {
      bestKey = entry.key;
      bestVotes = entry.value;
    }
  }

  final avgConf =
      bestVotes.fold<double>(0.0, (s, v) => s + v.confidence) / bestVotes.length;

  final minMajority = ringBuffer.length >= 3 ? 2 : 1;
  if (bestVotes.length < minMajority || avgConf < 0.55) {
    return _RawDecodeResult(
      status: YoloStatus.unknownLowConfidence,
      labelVi: 'Chưa xác định',
      confidence: avgConf,
      hintVi: 'Đưa khuôn mặt và mái tóc vào giữa khung, nơi đủ ánh sáng.',
      rawTopLabel: bestKey,
      rawTopConfidence: avgConf,
      boundingBox: null,
      headGuideBox: null,
      isCocoPersonMode: raw.isCocoPersonMode,
    );
  }

  final latestVote = bestVotes.last;
  return _RawDecodeResult(
    status: YoloStatus.recognized,
    labelVi: latestVote.labelVi,
    confidence: avgConf,
    hintVi: raw.hintVi,
    rawTopLabel: bestKey,
    rawTopConfidence: avgConf,
    boundingBox: latestVote.box != null
        ? YoloBoundingBox(
            left: latestVote.box!.left,
            top: latestVote.box!.top,
            right: latestVote.box!.right,
            bottom: latestVote.box!.bottom,
            confidence: avgConf,
            labelVi: latestVote.labelVi,
          )
        : null,
    headGuideBox: latestVote.headGuideBox,
    isCocoPersonMode: latestVote.isCocoPersonMode,
    hairAnalysisSummary: latestVote.hairAnalysisSummary,
    hairstyleKey: latestVote.hairstyleKey,
  );
}

/// Bước 2: Dùng TFLite Selfie Multiclass (`hair_segmenter.tflite`) tách mask tóc (class 1)
/// và mask khuôn mặt (class 3) ngay trong vùng đầu YOLO vừa phát hiện, đo tỷ lệ hình học thật
/// để phân loại kiểu tóc cụ thể theo bộ nhãn tiếng Việt của NHOM8 HAIR STUDIO.
_RawDecodeResult _refineHairstyleWithTflite({
  required _RawDecodeResult yoloRes,
  required Float32List srcFloat,
  required int srcW,
  required int srcH,
  required int srcC,
  required bool isSrcNchw,
  required Interpreter segInterpreter,
  required Float32List segInputFloat,
  required int segInW,
  required int segInH,
  required int segOutW,
  required int segOutH,
  required int segOutC,
}) {
  final box = yoloRes.boundingBox!;
  final boxW = math.max(0.05, box.right - box.left);
  final boxH = math.max(0.05, box.bottom - box.top);

  // Mở rộng nhẹ quanh vùng đầu/vai trên của bounding box YOLO để giữ trọn mái & đuôi tóc
  final cropLeft = (box.left - boxW * 0.08).clamp(0.0, 0.95);
  final cropTop = (box.top - boxH * 0.08).clamp(0.0, 0.95);
  final cropRight = (box.right + boxW * 0.08).clamp(cropLeft + 0.05, 1.0);
  final cropBottom = (box.top + boxH * 0.78).clamp(cropTop + 0.05, 1.0);

  final srcPlane = srcW * srcH;
  final cropSpanW = cropRight - cropLeft;
  final cropSpanH = cropBottom - cropTop;
  final invSegW = segInW > 1 ? 1.0 / (segInW - 1) : 1.0;
  final invSegH = segInH > 1 ? 1.0 / (segInH - 1) : 1.0;

  for (int dy = 0; dy < segInH; dy++) {
    final syNorm = cropTop + (dy * invSegH) * cropSpanH;
    final sy = (syNorm * (srcH - 1)).round().clamp(0, srcH - 1);
    final dstRow = dy * segInW;
    final srcRow = sy * srcW;

    for (int dx = 0; dx < segInW; dx++) {
      final sxNorm = cropLeft + (dx * invSegW) * cropSpanW;
      final sx = (sxNorm * (srcW - 1)).round().clamp(0, srcW - 1);
      final dstBase = (dstRow + dx) * 3;
      final srcIdx = srcRow + sx;

      if (isSrcNchw) {
        segInputFloat[dstBase] = srcFloat[srcIdx];
        segInputFloat[dstBase + 1] = srcFloat[srcPlane + srcIdx];
        segInputFloat[dstBase + 2] = srcFloat[srcPlane * 2 + srcIdx];
      } else {
        final sBase = srcIdx * srcC;
        segInputFloat[dstBase] = srcFloat[sBase];
        segInputFloat[dstBase + 1] = srcFloat[sBase + 1];
        segInputFloat[dstBase + 2] = srcFloat[sBase + 2];
      }
    }
  }

  segInterpreter.runInference([segInputFloat.buffer.asUint8List()]);
  final outRaw = segInterpreter.getOutputTensor(0).data;
  final totalOutPixels = segOutH * segOutW;
  final Float32List outFloats;
  if (outRaw.offsetInBytes % 4 == 0) {
    outFloats = Float32List.view(
      outRaw.buffer,
      outRaw.offsetInBytes,
      totalOutPixels * segOutC,
    );
  } else {
    final bd = ByteData.sublistView(outRaw);
    outFloats = Float32List(totalOutPixels * segOutC);
    for (int i = 0; i < outFloats.length; i++) {
      outFloats[i] = bd.getFloat32(i * 4, Endian.little);
    }
  }

  // Trích mask nhị phân tóc (class 1) và khuôn mặt (class 3)
  final hairMask = Uint8List(totalOutPixels);
  final faceMask = Uint8List(totalOutPixels);

  int hairCount = 0;
  int faceCount = 0;
  int hairMinX = segOutW, hairMaxX = -1, hairMinY = segOutH, hairMaxY = -1;
  int faceMinX = segOutW, faceMaxX = -1, faceMinY = segOutH, faceMaxY = -1;
  double hairProbSum = 0.0;

  for (int y = 0; y < segOutH; y++) {
    final rowOff = y * segOutW;
    for (int x = 0; x < segOutW; x++) {
      final i = rowOff + x;
      final base = i * segOutC;

      double maxVal = outFloats[base];
      int bestClass = 0;
      double sumAll = 0.0;
      bool allProb = true;
      for (int c = 0; c < segOutC; c++) {
        final v = outFloats[base + c];
        if (v < -1e-3 || v > 1.0 + 1e-3) allProb = false;
        sumAll += v;
        if (v > maxVal) {
          maxVal = v;
          bestClass = c;
        }
      }

      double pHair;
      double pFace;
      if (allProb && (sumAll - 1.0).abs() < 1e-2) {
        pHair = segOutC > 1 ? outFloats[base + 1].clamp(0.0, 1.0) : 0.0;
        pFace = segOutC > 3 ? outFloats[base + 3].clamp(0.0, 1.0) : 0.0;
      } else {
        double expSum = 0.0;
        double expHair = 0.0;
        double expFace = 0.0;
        for (int c = 0; c < segOutC; c++) {
          final e = math.exp((outFloats[base + c] - maxVal).clamp(-30.0, 30.0));
          expSum += e;
          if (c == 1) expHair = e;
          if (c == 3) expFace = e;
        }
        pHair = expSum > 0 ? expHair / expSum : 0.0;
        pFace = expSum > 0 ? expFace / expSum : 0.0;
      }

      if (bestClass == 1 || pHair >= 0.46) {
        hairMask[i] = 1;
        hairCount++;
        hairProbSum += pHair;
        if (x < hairMinX) hairMinX = x;
        if (x > hairMaxX) hairMaxX = x;
        if (y < hairMinY) hairMinY = y;
        if (y > hairMaxY) hairMaxY = y;
      } else if (segOutC > 3 && (bestClass == 3 || pFace >= 0.45)) {
        faceMask[i] = 1;
        faceCount++;
        if (x < faceMinX) faceMinX = x;
        if (x > faceMaxX) faceMaxX = x;
        if (y < faceMinY) faceMinY = y;
        if (y > faceMaxY) faceMaxY = y;
      }
    }
  }

  // Nếu không đủ pixel tóc hoặc khuôn mặt rõ ràng, giữ kết quả YOLO định vị gốc
  if (hairCount < (totalOutPixels * 0.012) || faceCount < (totalOutPixels * 0.015)) {
    return yoloRes;
  }

  final faceW = math.max(1.0, (faceMaxX - faceMinX + 1).toDouble());
  final faceH = math.max(1.0, (faceMaxY - faceMinY + 1).toDouble());
  final faceCenterX = (faceMinX + faceMaxX) * 0.5;
  final hairW = math.max(1.0, (hairMaxX - hairMinX + 1).toDouble());

  // 1. Tỷ lệ độ phồng phần đỉnh tóc phía trên trán
  final topVolumeRatio = ((faceMinY - hairMinY) / faceH).clamp(0.0, 1.5);
  // 2. Tỷ lệ độ dài tóc buông qua cằm
  final lowerHangRatio = ((hairMaxY - faceMaxY) / faceH).clamp(-0.5, 2.0);
  // 3. Độ rộng tổng mái tóc so với bề ngang khuôn mặt
  final sideWidthRatio = (hairW / faceW).clamp(0.5, 3.0);
  // 4. Tỷ lệ diện tích tóc / diện tích mặt
  final hairAreaToFace = hairCount / faceCount;

  // 5. Đo độ sát 2 bên mai (vùng ngang tai) và độ lệch ngôi (asymmetry) ở phần mái/đỉnh
  int templeTotal = 0;
  int templeHair = 0;
  int leftCrownHair = 0;
  int rightCrownHair = 0;
  int lowerHairPixels = 0;
  double lowerWidthSum = 0.0;
  double lowerWidthSqSum = 0.0;
  int lowerRowCount = 0;

  final templeY0 = (faceMinY + faceH * 0.16).round().clamp(0, segOutH - 1);
  final templeY1 = (faceMinY + faceH * 0.68).round().clamp(templeY0, segOutH - 1);
  final sideBandW = math.max(4, (faceW * 0.22).round());
  final leftBandX0 = (faceMinX - sideBandW).clamp(0, segOutW - 1);
  final leftBandX1 = (faceMinX + (faceW * 0.06).round()).clamp(leftBandX0, segOutW - 1);
  final rightBandX0 = (faceMaxX - (faceW * 0.06).round()).clamp(0, segOutW - 1);
  final rightBandX1 = (faceMaxX + sideBandW).clamp(rightBandX0, segOutW - 1);

  final crownY1 = (faceMinY + faceH * 0.22).round().clamp(0, segOutH - 1);
  final chinY = faceMaxY.clamp(0, segOutH - 1);

  for (int y = hairMinY; y <= hairMaxY; y++) {
    final rowOff = y * segOutW;
    int rowMinX = segOutW;
    int rowMaxX = -1;

    for (int x = hairMinX; x <= hairMaxX; x++) {
      if (hairMask[rowOff + x] == 0) continue;
      if (x < rowMinX) rowMinX = x;
      if (x > rowMaxX) rowMaxX = x;

      if (y <= crownY1) {
        if (x < faceCenterX) {
          leftCrownHair++;
        } else {
          rightCrownHair++;
        }
      }
      if (y >= chinY) {
        lowerHairPixels++;
      }
    }

    if (y >= templeY0 && y <= templeY1) {
      for (int x = leftBandX0; x <= leftBandX1; x++) {
        templeTotal++;
        if (hairMask[rowOff + x] == 1) templeHair++;
      }
      for (int x = rightBandX0; x <= rightBandX1; x++) {
        templeTotal++;
        if (hairMask[rowOff + x] == 1) templeHair++;
      }
    }

    if (y >= templeY1 && rowMaxX >= rowMinX) {
      final rw = (rowMaxX - rowMinX + 1) / faceW;
      lowerWidthSum += rw;
      lowerWidthSqSum += rw * rw;
      lowerRowCount++;
    }
  }

  final templeDensity = templeTotal > 0 ? (templeHair / templeTotal) : 0.0;
  final crownTotal = leftCrownHair + rightCrownHair;
  final crownAsymmetry = crownTotal > 20
      ? ((leftCrownHair - rightCrownHair).abs() / crownTotal)
      : 0.0;
  final lowerHangDensity = lowerHairPixels / math.max(1, hairCount);

  double lowerContourStd = 0.0;
  if (lowerRowCount >= 6) {
    final meanW = lowerWidthSum / lowerRowCount;
    final varW = math.max(0.0, (lowerWidthSqSum / lowerRowCount) - meanW * meanW);
    lowerContourStd = math.sqrt(varW);
  }

  // Phân loại kiểu tóc dựa trên hình học thật của mask tóc & khuôn mặt
  final String styleKey;
  final String styleVi;
  final String lengthDesc;
  final String sideDesc;
  final String topDesc;

  if (lowerHangRatio > 0.28 || (hairAreaToFace > 1.75 && lowerHangDensity > 0.18)) {
    lengthDesc = 'Tóc dài qua vai';
    sideDesc = 'Ôm khung mặt';
    topDesc = lowerContourStd >= 0.16 ? 'Đuôi uốn sóng' : 'Tỉa tầng mềm';
    if (lowerContourStd >= 0.16 && sideWidthRatio >= 1.38) {
      styleKey = 'toc_xoan_song';
      styleVi = 'Tóc xoăn sóng';
    } else {
      styleKey = 'layer_nu';
      styleVi = 'Tóc Layer nữ';
    }
  } else if (lowerHangRatio > 0.04 || (hairAreaToFace > 1.15 && lowerHangDensity > 0.08)) {
    lengthDesc = 'Độ dài trung bình';
    if (templeDensity < 0.26 && sideWidthRatio < 1.32) {
      styleKey = 'mullet';
      styleVi = 'Mullet';
      sideDesc = '2 bên gọn gàng';
      topDesc = 'Gáy dài cá tính';
    } else if (sideWidthRatio >= 1.24 || templeDensity >= 0.36) {
      styleKey = 'bob_nu';
      styleVi = 'Tóc Bob ngắn';
      sideDesc = 'Ôm gọn ngang cằm';
      topDesc = 'Độ phồng tự nhiên';
    } else {
      styleKey = 'layer_nam';
      styleVi = 'Layer nam';
      sideDesc = '2 bên tỉa mỏng';
      topDesc = 'Mái tầng tự nhiên';
    }
  } else {
    lengthDesc = 'Tóc ngắn';
    if (crownAsymmetry >= 0.14 && templeDensity >= 0.16) {
      styleKey = 'side_part';
      styleVi = 'Side Part (Rẽ ngôi)';
      sideDesc = templeDensity < 0.26 ? '2 bên cắt gọn' : '2 bên tự nhiên';
      topDesc = 'Chia ngôi rõ';
    } else if (templeDensity < 0.25 || sideWidthRatio < 1.16) {
      sideDesc = '2 bên cắt sát (Fade)';
      if (topVolumeRatio >= 0.28) {
        styleKey = 'undercut';
        styleVi = 'Undercut';
        topDesc = 'Đỉnh tóc vuốt phồng';
      } else {
        styleKey = 'mohican';
        styleVi = 'Mohican';
        topDesc = 'Đỉnh gọn hiện đại';
      }
    } else {
      styleKey = 'layer_nam';
      styleVi = 'Layer nam';
      sideDesc = '2 bên phủ nhẹ';
      topDesc = topVolumeRatio >= 0.26 ? 'Đỉnh có độ phồng' : 'Mái tỉa tự nhiên';
    }
  }

  final avgHairProb = (hairProbSum / hairCount).clamp(0.50, 0.99);
  final combinedConf = (yoloRes.confidence * 0.65 + avgHairProb * 0.35).clamp(0.58, 0.96);

  // Quy đổi khung tóc+mặt thực tế từ TFLite về hệ tọa độ [0..1]
  final combMinX = math.min(hairMinX, faceMinX);
  final combMaxX = math.max(hairMaxX, faceMaxX);
  final combMinY = math.min(hairMinY, faceMinY);
  final combMaxY = math.max(hairMaxY, faceMaxY);

  final refinedHeadBox = YoloBoundingBox(
    left: (cropLeft + (combMinX / segOutW) * cropSpanW).clamp(0.0, 1.0),
    top: (cropTop + (combMinY / segOutH) * cropSpanH).clamp(0.0, 1.0),
    right: (cropLeft + ((combMaxX + 1) / segOutW) * cropSpanW).clamp(0.0, 1.0),
    bottom: (cropTop + ((combMaxY + 1) / segOutH) * cropSpanH).clamp(0.0, 1.0),
    confidence: combinedConf,
    labelVi: styleVi,
  );

  final analysisSummary = '$sideDesc · $topDesc · $lengthDesc';
  return _RawDecodeResult(
    status: YoloStatus.recognized,
    labelVi: styleVi,
    confidence: combinedConf,
    hintVi: 'Phân tích trực tiếp trên máy bằng YOLO định vị đầu + TFLite phân vùng tóc & mặt.',
    rawTopLabel: 'yolo+seg:$styleKey',
    rawTopConfidence: combinedConf,
    boundingBox: YoloBoundingBox(
      left: box.left,
      top: box.top,
      right: box.right,
      bottom: box.bottom,
      confidence: combinedConf,
      labelVi: styleVi,
    ),
    headGuideBox: refinedHeadBox,
    isCocoPersonMode: true,
    hairAnalysisSummary: analysisSummary,
    hairstyleKey: styleKey,
  );
}

double _float16ToDouble(int value) {
  final sign = (value & 0x8000) << 16;
  var exponent = (value & 0x7C00) >> 10;
  var mantissa = (value & 0x03FF) << 13;

  if (exponent == 0) {
    if (mantissa == 0) return 0.0;
    while ((mantissa & 0x00800000) == 0) {
      mantissa <<= 1;
      exponent -= 1;
    }
    exponent += 1;
  } else if (exponent == 31) {
    return mantissa == 0 ? 0.0 : 0.0;
  }

  exponent = exponent - 15 + 127;
  final bd = ByteData(4)..setUint32(0, sign | (exponent << 23) | mantissa);
  return bd.getFloat32(0);
}
