import 'package:material_ui/material_ui.dart';
import '../../core/app_theme.dart';

/// Renders barber avatar from asset path when bundled, gracefully falling back
/// to a crisp illustrated monogram portrait so missing local files never crash.
class BarberAvatar extends StatelessWidget {
  const BarberAvatar({
    super.key,
    required this.fullName,
    this.avatarUrl,
    this.size = 64,
  });

  final String fullName;
  final String? avatarUrl;
  final double size;

  String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'T';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final path = avatarUrl?.trim();
    final hasAsset = path != null && path.startsWith('assets/');

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.subtleSand,
        border: Border.all(color: AppColors.cobaltBlue, width: 2.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: hasAsset
          ? Image.asset(
              path,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => _fallbackPortrait(),
            )
          : _fallbackPortrait(),
    );
  }

  Widget _fallbackPortrait() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primarySoft, AppColors.subtleSand],
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        _initials(fullName),
        style: TextStyle(
          fontSize: size * 0.34,
          fontWeight: FontWeight.w900,
          color: AppColors.cobaltBlue,
        ),
      ),
    );
  }
}
