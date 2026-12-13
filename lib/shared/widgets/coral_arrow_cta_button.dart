import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../../core/app_theme.dart';

/// Signature Coral (#FF785B) CTA button with Deep Ink (#17256F) text,
/// Warm Ivory arrow box `↗` that rotates 45° on press, radial tap ripple,
/// ready glow halo, and loading/disabled lock.
class CoralArrowCtaButton extends StatefulWidget {
  const CoralArrowCtaButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.ready = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final bool ready;

  @override
  State<CoralArrowCtaButton> createState() => _CoralArrowCtaButtonState();
}

class _CoralArrowCtaButtonState extends State<CoralArrowCtaButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _rippleController;
  bool _pressed = false;
  Offset? _tapOffset;

  bool get _enabled => widget.onPressed != null && !widget.loading;

  @override
  void initState() {
    super.initState();
    _rippleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
  }

  @override
  void dispose() {
    _rippleController.dispose();
    super.dispose();
  }

  void _triggerTap(TapDownDetails details) {
    if (!_enabled) return;
    setState(() {
      _pressed = true;
      _tapOffset = details.localPosition;
    });
    if (!MediaQuery.disableAnimationsOf(context)) {
      _rippleController.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    final bgColor = _pressed && _enabled
        ? AppColors.coralPressed
        : (_enabled ? AppColors.coral : AppColors.coral.withValues(alpha: 0.65));

    return Semantics(
      button: true,
      enabled: _enabled,
      label: widget.label,
      child: AnimatedScale(
        scale: (_pressed && _enabled && !disableAnim) ? 0.96 : 1.0,
        duration: disableAnim ? Duration.zero : const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: _triggerTap,
          onTapUp: (_) {
            if (_pressed) setState(() => _pressed = false);
          },
          onTapCancel: () {
            if (_pressed) setState(() => _pressed = false);
          },
          onTap: _enabled ? widget.onPressed : null,
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 56),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(16),
              boxShadow: widget.ready && _enabled
                  ? [
                      BoxShadow(
                        color: AppColors.warmIvory.withValues(alpha: 0.40),
                        blurRadius: 0,
                        spreadRadius: 3,
                      ),
                      BoxShadow(
                        color: AppColors.coral.withValues(alpha: 0.34),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ]
                  : [
                      BoxShadow(
                        color: AppColors.deepInk.withValues(alpha: 0.14),
                        blurRadius: 14,
                        offset: const Offset(0, 6),
                      ),
                    ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(
                    child: IgnorePointer(
                      child: AnimatedBuilder(
                        animation: _rippleController,
                        builder: (context, _) {
                          if (!_rippleController.isAnimating || _tapOffset == null) {
                            return const SizedBox.shrink();
                          }
                          return CustomPaint(
                            painter: _RipplePainter(
                              center: _tapOffset!,
                              progress: _rippleController.value,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 7, 8, 7),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            widget.label,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.1,
                              color: AppColors.deepInk,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: AppColors.warmIvory,
                            borderRadius: BorderRadius.circular(11),
                          ),
                          alignment: Alignment.center,
                          child: widget.loading
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.4,
                                    color: AppColors.cobaltBlue,
                                  ),
                                )
                              : AnimatedRotation(
                                  turns: (_pressed && _enabled && !disableAnim)
                                      ? (math.pi / 4) / (2 * math.pi)
                                      : 0.0,
                                  duration: disableAnim
                                      ? Duration.zero
                                      : const Duration(milliseconds: 220),
                                  child: const Text(
                                    '↗',
                                    style: TextStyle(
                                      fontSize: 21,
                                      fontWeight: FontWeight.w900,
                                      color: AppColors.cobaltBlue,
                                      height: 1.0,
                                    ),
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RipplePainter extends CustomPainter {
  const _RipplePainter({
    required this.center,
    required this.progress,
  });

  final Offset center;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final maxR = math.sqrt(size.width * size.width + size.height * size.height);
    final radius = 8.0 + maxR * Curves.easeOut.transform(progress);
    final alpha = (1.0 - progress).clamp(0.0, 1.0) * 0.45;
    final paint = Paint()
      ..color = AppColors.warmIvory.withValues(alpha: alpha)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius, paint);
  }

  @override
  bool shouldRepaint(_RipplePainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.center != center;
}
