import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/app_strings.dart';
import '../../core/app_theme.dart';

/// Controls rotation, lighting, and material palette of [Sculptural3DArt].
class Sculptural3DController extends ChangeNotifier {
  double rx = 0.36;
  double ry = -0.42;
  double tx = 0.36;
  double ty = -0.42;
  double lightX = -0.5;
  double lightY = 0.8;
  int materialIndex = 0;
  bool dragging = false;

  static const List<String> materialNames = <String>[
    '01 / FLOW',
    '02 / SCULPT',
    '03 / WAVE',
  ];

  String get currentMaterialName => materialNames[materialIndex];

  void rotate90() {
    ty += math.pi / 2;
    notifyListeners();
  }

  void cycleMaterial() {
    materialIndex = (materialIndex + 1) % 3;
    ty += 0.5;
    notifyListeners();
  }

  void reactToFocus({required double targetRx, required double deltaRy}) {
    tx = targetRx.clamp(-2.8, 2.8);
    ty += deltaRy;
    notifyListeners();
  }

  void reactQuickFill() {
    ty += 0.8;
    notifyListeners();
  }

  void reactSubmitSpin() {
    ty += math.pi * 2;
    notifyListeners();
  }

  void startDrag(Offset localPos, Size size) {
    dragging = true;
    _updateLightFromPos(localPos, size);
    notifyListeners();
  }

  void updateDrag(Offset delta, Offset localPos, Size size) {
    ty += delta.dx * 0.018;
    tx = (tx + delta.dy * 0.012).clamp(-2.8, 2.8);
    _updateLightFromPos(localPos, size);
    notifyListeners();
  }

  void endDrag() {
    dragging = false;
    lightX = -0.5;
    lightY = 0.8;
    notifyListeners();
  }

  void _updateLightFromPos(Offset pos, Size size) {
    final halfW = size.width <= 0 ? 1.0 : size.width / 2;
    final halfH = size.height <= 0 ? 1.0 : size.height / 2;
    lightX = ((pos.dx - halfW) / halfW).clamp(-1.4, 1.4);
    lightY = (-(pos.dy - halfH) / halfH).clamp(-1.4, 1.4);
  }
}

class _Vec3 {
  const _Vec3(this.x, this.y, this.z);
  final double x;
  final double y;
  final double z;

  _Vec3 operator +(_Vec3 o) => _Vec3(x + o.x, y + o.y, z + o.z);
  _Vec3 operator -(_Vec3 o) => _Vec3(x - o.x, y - o.y, z - o.z);
  _Vec3 operator *(double s) => _Vec3(x * s, y * s, z * s);

  double dot(_Vec3 o) => x * o.x + y * o.y + z * o.z;

  _Vec3 cross(_Vec3 o) => _Vec3(
        y * o.z - z * o.y,
        z * o.x - x * o.z,
        x * o.y - y * o.x,
      );

  _Vec3 normalized() {
    final len = math.sqrt(x * x + y * y + z * z);
    if (len == 0) return const _Vec3(0, 0, 1);
    return _Vec3(x / len, y / len, z / len);
  }
}

class _MeshVertex {
  const _MeshVertex(this.pos, this.normal);
  final _Vec3 pos;
  final _Vec3 normal;
}

class _MeshQuad {
  const _MeshQuad({
    required this.v0,
    required this.v1,
    required this.v2,
    required this.v3,
    required this.normal,
    required this.colorBand,
  });

  final _Vec3 v0;
  final _Vec3 v1;
  final _Vec3 v2;
  final _Vec3 v3;
  final _Vec3 normal;
  final int colorBand;
}

class _ProjectedQuad {
  double x0 = 0, y0 = 0, x1 = 0, y1 = 0, x2 = 0, y2 = 0, x3 = 0, y3 = 0;
  double depth = 0;
  int argb = 0xFF263DDF;
}

class _TorusKnotMesh {
  _TorusKnotMesh(this.quads)
      : projected = List<_ProjectedQuad>.generate(
          quads.length,
          (_) => _ProjectedQuad(),
        );

  final List<_MeshQuad> quads;
  final List<_ProjectedQuad> projected;

  static final _TorusKnotMesh full = _build(104, 22);
  static final _TorusKnotMesh compact = _build(72, 16);

  static _Vec3 _center(double t) {
    final r = 1.28 + 0.48 * math.cos(3 * t);
    return _Vec3(r * math.cos(2 * t), r * math.sin(2 * t), 0.48 * math.sin(3 * t));
  }

  static _MeshVertex _vertex(double t, double a) {
    final c = _center(t);
    final tangent = (_center(t + 0.001) - _center(t - 0.001)).normalized();
    final u = tangent.cross(const _Vec3(0, 0, 1)).normalized();
    final v = tangent.cross(u).normalized();
    final angle = a + 1.5 * t;
    final rad = 0.29 + 0.055 * math.sin(3 * t);
    final ca = math.cos(angle);
    final sa = math.sin(angle);
    final pos = c + u * (rad * ca) + v * (rad * 0.85 * sa);
    final normal = (u * ca + v * (sa / 0.85)).normalized();
    return _MeshVertex(pos, normal);
  }

  static _TorusKnotMesh _build(int n, int m) {
    const tau = math.pi * 2;
    final rings = List<List<_MeshVertex>>.generate(
      n,
      (i) => List<_MeshVertex>.generate(
        m,
        (j) => _vertex(i * tau / n, j * tau / m),
      ),
    );
    final band1End = (m * 13 / 22).round();
    final band2End = (m * 19 / 22).round();
    final halfM = m ~/ 2;
    final quads = <_MeshQuad>[];

    for (var i = 0; i < n; i++) {
      final k = (i + 1) % n;
      final shift = k == 0 ? halfM : 0;
      for (var j = 0; j < m; j++) {
        final l = (j + 1) % m;
        final a = rings[i][j];
        final b = rings[k][(j + shift) % m];
        final c = rings[k][(l + shift) % m];
        final d = rings[i][l];
        final avgNormal = (a.normal + b.normal + c.normal + d.normal).normalized();
        final colorBand = j < band1End ? 0 : (j < band2End ? 1 : 2);
        quads.add(
          _MeshQuad(
            v0: a.pos,
            v1: b.pos,
            v2: c.pos,
            v3: d.pos,
            normal: avgNormal,
            colorBand: colorBand,
          ),
        );
      }
    }
    return _TorusKnotMesh(quads);
  }
}

/// Interactive 3D Torus Knot (2,3) rendered via Flutter CustomPainter with perspective,
/// Painter's depth sorting, Blinn-Phong diffuse/specular/rim lighting, elliptical shadow,
/// drag rotation, ↻ 90° & ◐ palette buttons, and automatic `disableAnimations` respect.
class Sculptural3DArt extends StatefulWidget {
  const Sculptural3DArt({
    super.key,
    this.compact = false,
    this.controller,
    this.editionLabel = 'SCULPTURE / 001',
    this.topOverlay,
    this.bottomLeftOverlay,
    this.showDragHint = false,
    this.borderRadius,
  });

  final bool compact;
  final Sculptural3DController? controller;
  final String editionLabel;
  final Widget? topOverlay;
  final Widget? bottomLeftOverlay;
  final bool showDragHint;
  final BorderRadius? borderRadius;

  @override
  State<Sculptural3DArt> createState() => _Sculptural3DArtState();
}

class _Sculptural3DArtState extends State<Sculptural3DArt>
    with SingleTickerProviderStateMixin {
  Sculptural3DController? _ownedController;
  late final Ticker _ticker;
  Duration _lastFrameTime = Duration.zero;
  int _paintTick = 0;
  bool _disableAnimations = false;
  bool _tickerEnabled = true;

  Sculptural3DController get _ctrl => widget.controller ?? _ownedController!;

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) {
      _ownedController = Sculptural3DController();
    }
    _ctrl.addListener(_onControllerEvent);
    _ticker = createTicker(_onTick);
  }

  @override
  void didUpdateWidget(Sculptural3DArt oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      (oldWidget.controller ?? _ownedController)?.removeListener(_onControllerEvent);
      if (widget.controller != null) {
        _ownedController?.dispose();
        _ownedController = null;
      } else {
        _ownedController ??= Sculptural3DController();
      }
      _ctrl.addListener(_onControllerEvent);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _disableAnimations = MediaQuery.disableAnimationsOf(context);
    _tickerEnabled = TickerMode.of(context);
    _syncTickerState();
  }

  void _onControllerEvent() {
    if (_disableAnimations) {
      _ctrl.rx = _ctrl.tx;
      _ctrl.ry = _ctrl.ty;
    }
    if (mounted) {
      setState(() {
        _paintTick++;
      });
    }
    _syncTickerState();
  }

  void _syncTickerState() {
    if (_disableAnimations || !_tickerEnabled) {
      if (_ticker.isActive) {
        _ticker.stop();
      }
      if (_disableAnimations) {
        _ctrl.rx = _ctrl.tx;
        _ctrl.ry = _ctrl.ty;
      }
      return;
    }
    if (!_ticker.isActive) {
      _lastFrameTime = Duration.zero;
      _ticker.start();
    }
  }

  void _onTick(Duration elapsed) {
    if (_disableAnimations || !_tickerEnabled) {
      _ticker.stop();
      return;
    }
    if (_lastFrameTime != Duration.zero &&
        (elapsed - _lastFrameTime).inMilliseconds < 32) {
      return;
    }
    _lastFrameTime = elapsed;

    if (!_ctrl.dragging) {
      _ctrl.ty += 0.013;
    }
    _ctrl.rx += (_ctrl.tx - _ctrl.rx) * 0.12;
    _ctrl.ry += (_ctrl.ty - _ctrl.ry) * 0.12;

    if (mounted) {
      setState(() {
        _paintTick++;
      });
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _ctrl.removeListener(_onControllerEvent);
    _ownedController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final radius = widget.borderRadius ?? BorderRadius.zero;

    return ClipRRect(
      borderRadius: radius,
      child: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0.32, -0.20),
            radius: 1.05,
            colors: [
              AppColors.heroGradientStart,
              AppColors.warmIvory,
              AppColors.subtleSand,
            ],
            stops: [0.0, 0.67, 1.0],
          ),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = Size(constraints.maxWidth, constraints.maxHeight);
            return Stack(
              children: [
                // Subtle editorial outline word FORM.
                Positioned(
                  left: widget.compact ? -4 : -8,
                  top: widget.compact ? 14 : 48,
                  child: IgnorePointer(
                    child: Text(
                      'FORM.',
                      style: TextStyle(
                        fontSize: widget.compact ? 72 : 96,
                        height: 1.0,
                        fontWeight: FontWeight.w900,
                        letterSpacing: widget.compact ? -6 : -8,
                        foreground: Paint()
                          ..style = PaintingStyle.stroke
                          ..strokeWidth = 1.2
                          ..color = AppColors.cobaltBlue.withValues(alpha: 0.16),
                      ),
                    ),
                  ),
                ),

                // Vertical sculpture label or compact stage tag
                if (widget.compact)
                  Positioned(
                    left: 12,
                    top: 10,
                    child: IgnorePointer(
                      child: Text(
                        widget.editionLabel,
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.2,
                          color: AppColors.deepInk,
                        ),
                      ),
                    ),
                  )
                else
                  Positioned(
                    left: 10,
                    top: 60,
                    child: IgnorePointer(
                      child: RotatedBox(
                        quarterTurns: 3,
                        child: Text(
                          widget.editionLabel,
                          style: const TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.5,
                            color: AppColors.deepInk,
                          ),
                        ),
                      ),
                    ),
                  ),

                // Real-time 3D Torus Knot canvas + touch drag
                Positioned.fill(
                  child: Semantics(
                    label:
                        'Tác phẩm điêu khắc 3D tương tác. Kéo để xoay khối 3D.',
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onPanStart: (details) =>
                          _ctrl.startDrag(details.localPosition, size),
                      onPanUpdate: (details) => _ctrl.updateDrag(
                        details.delta,
                        details.localPosition,
                        size,
                      ),
                      onPanEnd: (_) => _ctrl.endDrag(),
                      onPanCancel: _ctrl.endDrag,
                      child: CustomPaint(
                        painter: _TorusKnotPainter(
                          rx: _ctrl.rx,
                          ry: _ctrl.ry,
                          lightX: _ctrl.lightX,
                          lightY: _ctrl.lightY,
                          materialIndex: _ctrl.materialIndex,
                          compact: widget.compact,
                          paintTick: _paintTick,
                        ),
                      ),
                    ),
                  ),
                ),

                if (widget.topOverlay != null)
                  Positioned(
                    top: 10,
                    left: 14,
                    right: 14,
                    child: widget.topOverlay!,
                  ),

                if (widget.bottomLeftOverlay != null)
                  Positioned(
                    left: 16,
                    bottom: 12,
                    child: IgnorePointer(child: widget.bottomLeftOverlay!),
                  ),

                if (widget.compact)
                  Positioned(
                    left: 12,
                    bottom: 10,
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.warmIvory.withValues(alpha: 0.88),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: AppColors.cobaltBlue.withValues(alpha: 0.2),
                          ),
                        ),
                        child: Text(
                          _ctrl.currentMaterialName,
                          style: const TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.7,
                            color: AppColors.cobaltBlue,
                          ),
                        ),
                      ),
                    ),
                  ),

                if (widget.showDragHint && !widget.compact)
                  Positioned(
                    right: 16,
                    bottom: 14,
                    child: IgnorePointer(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            AppStrings.drag3dHint,
                            style: TextStyle(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                              color: AppColors.deepInk,
                            ),
                          ),
                          const Text(
                            '↔',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: AppColors.deepInk,
                              height: 1.1,
                            ),
                          ),
                          Text(
                            _ctrl.currentMaterialName,
                            style: const TextStyle(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                              color: AppColors.cobaltBlue,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                // ↻ Rotate 90° & ◐ Switch material buttons (>= 48x48dp)
                Positioned(
                  right: widget.compact ? 8 : 12,
                  bottom: widget.compact ? 8 : (widget.showDragHint ? 56 : 12),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _ArtControlCircleButton(
                        symbol: '↻',
                        tooltip: 'Xoay 90 độ',
                        onPressed: _ctrl.rotate90,
                      ),
                      const SizedBox(width: 6),
                      _ArtControlCircleButton(
                        symbol: '◐',
                        tooltip: 'Đổi phối màu 3D',
                        onPressed: _ctrl.cycleMaterial,
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ArtControlCircleButton extends StatefulWidget {
  const _ArtControlCircleButton({
    required this.symbol,
    required this.tooltip,
    required this.onPressed,
  });

  final String symbol;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  State<_ArtControlCircleButton> createState() =>
      _ArtControlCircleButtonState();
}

class _ArtControlCircleButtonState extends State<_ArtControlCircleButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      label: widget.tooltip,
      child: Tooltip(
        message: widget.tooltip,
        child: GestureDetector(
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onPressed,
          child: AnimatedScale(
            scale: (_pressed && !disableAnim) ? 0.86 : 1.0,
            duration:
                disableAnim ? Duration.zero : const Duration(milliseconds: 140),
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _pressed
                    ? AppColors.coral
                    : AppColors.warmIvory.withValues(alpha: 0.94),
                border: Border.all(
                  color: AppColors.cobaltBlue.withValues(alpha: 0.36),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.cobaltBlue.withValues(alpha: 0.14),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: Text(
                widget.symbol,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: _pressed ? AppColors.deepInk : AppColors.cobaltBlue,
                  height: 1.0,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TorusKnotPainter extends CustomPainter {
  _TorusKnotPainter({
    required this.rx,
    required this.ry,
    required this.lightX,
    required this.lightY,
    required this.materialIndex,
    required this.compact,
    required this.paintTick,
  });

  final double rx;
  final double ry;
  final double lightX;
  final double lightY;
  final int materialIndex;
  final bool compact;
  final int paintTick;

  static const List<List<List<int>>> _palettes = [
    [
      [37, 57, 220],
      [255, 116, 91],
      [255, 245, 227],
    ],
    [
      [255, 116, 91],
      [255, 245, 227],
      [37, 57, 220],
    ],
    [
      [255, 245, 227],
      [37, 57, 220],
      [255, 116, 91],
    ],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final cx = compact ? size.width * 0.56 : size.width * 0.61;
    final cy = compact ? size.height * 0.47 : size.height * 0.45;
    final sc = compact
        ? math.min(size.width * 0.20, size.height * 0.24)
        : math.min(size.width * 0.22, size.height * 0.215);

    // 1. Soft elliptical floor shadow under sculpture
    final shadowCy = size.height * 0.89;
    final shadowPaint = Paint()
      ..shader = ui.Gradient.radial(
        Offset(cx + 6, shadowCy),
        sc * 1.9,
        const [
          Color.fromRGBO(38, 61, 223, 0.18),
          Color.fromRGBO(38, 61, 223, 0.0),
        ],
      );
    canvas.save();
    canvas.translate(cx + 6, shadowCy);
    canvas.scale(1.0, 0.12);
    canvas.translate(-(cx + 6), -shadowCy);
    canvas.drawRect(
      Rect.fromLTWH(cx - sc * 2, shadowCy - sc * 2, sc * 4, sc * 4),
      shadowPaint,
    );
    canvas.restore();

    // 2. Transform mesh, compute Blinn-Phong + rim lighting, project & depth sort
    final mesh = compact ? _TorusKnotMesh.compact : _TorusKnotMesh.full;
    final quads = mesh.quads;
    final projected = mesh.projected;
    final pal = _palettes[materialIndex % _palettes.length];

    final a = math.cos(rx);
    final b = math.sin(rx);
    final c = math.cos(ry);
    final d = math.sin(ry);

    final lVec = _Vec3(lightX, lightY, 1.3).normalized();
    final hVec = (lVec + const _Vec3(0, 0, 1)).normalized();

    for (var i = 0; i < quads.length; i++) {
      final q = quads[i];
      final pq = projected[i];

      // Rotate vertices
      final x0r = q.v0.x * c + q.v0.z * d;
      final z0t = -q.v0.x * d + q.v0.z * c;
      final y0r = q.v0.y * a - z0t * b;
      final z0r = q.v0.y * b + z0t * a;

      final x1r = q.v1.x * c + q.v1.z * d;
      final z1t = -q.v1.x * d + q.v1.z * c;
      final y1r = q.v1.y * a - z1t * b;
      final z1r = q.v1.y * b + z1t * a;

      final x2r = q.v2.x * c + q.v2.z * d;
      final z2t = -q.v2.x * d + q.v2.z * c;
      final y2r = q.v2.y * a - z2t * b;
      final z2r = q.v2.y * b + z2t * a;

      final x3r = q.v3.x * c + q.v3.z * d;
      final z3t = -q.v3.x * d + q.v3.z * c;
      final y3r = q.v3.y * a - z3t * b;
      final z3r = q.v3.y * b + z3t * a;

      // Rotate normal
      final nx = q.normal.x * c + q.normal.z * d;
      final nzt = -q.normal.x * d + q.normal.z * c;
      final ny = q.normal.y * a - nzt * b;
      final nz = q.normal.y * b + nzt * a;

      pq.depth = (z0r + z1r + z2r + z3r) * 0.25;

      // Perspective projection
      final f0 = 6.0 / (6.0 - z0r);
      final f1 = 6.0 / (6.0 - z1r);
      final f2 = 6.0 / (6.0 - z2r);
      final f3 = 6.0 / (6.0 - z3r);

      pq.x0 = cx + x0r * sc * f0;
      pq.y0 = cy - y0r * sc * f0;
      pq.x1 = cx + x1r * sc * f1;
      pq.y1 = cy - y1r * sc * f1;
      pq.x2 = cx + x2r * sc * f2;
      pq.y2 = cy - y2r * sc * f2;
      pq.x3 = cx + x3r * sc * f3;
      pq.y3 = cy - y3r * sc * f3;

      // Blinn-Phong diffuse + specular + rim
      final ndl = nx * lVec.x + ny * lVec.y + nz * lVec.z;
      final diffuse = ndl > 0 ? ndl : 0.0;
      final ndh = nx * hVec.x + ny * hVec.y + nz * hVec.z;
      final glossBase = ndh > 0 ? ndh : 0.0;
      final gloss = math.pow(glossBase, 22).toDouble();
      final rimBase = 1.0 - nz.abs();
      final rim = rimBase * rimBase * 0.10;

      final baseCol = pal[q.colorBand];
      final k = 0.44 + 0.72 * diffuse;
      final spec = 255.0 * (gloss * 0.72 + rim);

      final r = (baseCol[0] * k + spec).round().clamp(0, 255);
      final g = (baseCol[1] * k + spec).round().clamp(0, 255);
      final bl = (baseCol[2] * k + spec).round().clamp(0, 255);

      pq.argb = (0xFF << 24) | (r << 16) | (g << 8) | bl;
    }

    // Painter's depth sorting (back-to-front)
    projected.sort((p1, p2) => p1.depth.compareTo(p2.depth));

    // Render all quads in one batched GPU drawVertices call
    final count = projected.length;
    final positions = Float32List(count * 12);
    final colors = Int32List(count * 6);

    for (var i = 0; i < count; i++) {
      final pq = projected[i];
      final pIdx = i * 12;
      final cIdx = i * 6;

      // Triangle 1: v0 -> v1 -> v2
      positions[pIdx + 0] = pq.x0;
      positions[pIdx + 1] = pq.y0;
      positions[pIdx + 2] = pq.x1;
      positions[pIdx + 3] = pq.y1;
      positions[pIdx + 4] = pq.x2;
      positions[pIdx + 5] = pq.y2;

      // Triangle 2: v0 -> v2 -> v3
      positions[pIdx + 6] = pq.x0;
      positions[pIdx + 7] = pq.y0;
      positions[pIdx + 8] = pq.x2;
      positions[pIdx + 9] = pq.y2;
      positions[pIdx + 10] = pq.x3;
      positions[pIdx + 11] = pq.y3;

      final col = pq.argb;
      colors[cIdx + 0] = col;
      colors[cIdx + 1] = col;
      colors[cIdx + 2] = col;
      colors[cIdx + 3] = col;
      colors[cIdx + 4] = col;
      colors[cIdx + 5] = col;
    }

    final vertices = ui.Vertices.raw(
      ui.VertexMode.triangles,
      positions,
      colors: colors,
    );
    final paint = Paint()..isAntiAlias = true;
    canvas.drawVertices(vertices, ui.BlendMode.dst, paint);
    vertices.dispose();
  }

  @override
  bool shouldRepaint(_TorusKnotPainter oldDelegate) =>
      oldDelegate.paintTick != paintTick ||
      oldDelegate.rx != rx ||
      oldDelegate.ry != ry ||
      oldDelegate.lightX != lightX ||
      oldDelegate.lightY != lightY ||
      oldDelegate.materialIndex != materialIndex ||
      oldDelegate.compact != compact;
}
