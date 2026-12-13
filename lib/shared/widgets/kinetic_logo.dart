import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../../core/app_strings.dart';
import '../../core/app_theme.dart';

/// NHOM8 ✳ / HAIR STUDIO kinetic brand mark with gently spinning Coral asterisk.
/// Automatically stops spinning when `MediaQuery.disableAnimationsOf(context)` is true.
class KineticLogo extends StatefulWidget {
  const KineticLogo({
    super.key,
    this.compact = false,
    this.small = false,
  });

  final bool compact;
  final bool small;

  @override
  State<KineticLogo> createState() => _KineticLogoState();
}

class _KineticLogoState extends State<KineticLogo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final tickerEnabled = TickerMode.of(context);
    if (disableAnimations || !tickerEnabled) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mainSize = widget.small ? 17.0 : (widget.compact ? 19.0 : 22.0);

    if (widget.small) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            AppStrings.brandMain,
            style: TextStyle(
              fontSize: mainSize,
              fontWeight: FontWeight.w900,
              letterSpacing: -1.1,
              height: 1.0,
              color: AppColors.cobaltBlue,
            ),
          ),
          _SpinningAsterisk(controller: _controller, size: mainSize),
          const SizedBox(width: 6),
          const Text(
            AppStrings.brandSub,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.4,
              color: AppColors.textMuted,
            ),
          ),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              AppStrings.brandMain,
              style: TextStyle(
                fontSize: mainSize,
                fontWeight: FontWeight.w900,
                letterSpacing: -1.4,
                height: 1.0,
                color: AppColors.cobaltBlue,
              ),
            ),
            _SpinningAsterisk(controller: _controller, size: mainSize),
          ],
        ),
        const SizedBox(height: 3),
        const Text(
          AppStrings.brandSub,
          style: TextStyle(
            fontSize: 8.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.8,
            color: AppColors.deepInk,
            height: 1.0,
          ),
        ),
      ],
    );
  }
}

class _SpinningAsterisk extends StatelessWidget {
  const _SpinningAsterisk({
    required this.controller,
    required this.size,
  });

  final AnimationController controller;
  final double size;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        return Transform.rotate(
          angle: controller.value * 2 * math.pi,
          child: child,
        );
      },
      child: Text(
        '✳',
        style: TextStyle(
          fontSize: size,
          fontWeight: FontWeight.w900,
          height: 1.0,
          color: AppColors.coral,
        ),
      ),
    );
  }
}
