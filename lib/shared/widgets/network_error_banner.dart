import 'package:material_ui/material_ui.dart';
import '../../core/app_strings.dart';
import '../../core/app_theme.dart';

class NetworkErrorBanner extends StatelessWidget {
  const NetworkErrorBanner({
    super.key,
    required this.message,
    this.onRetry,
    this.onOpenSystem,
    this.onCobaltSurface = false,
  });

  final String message;
  final VoidCallback? onRetry;
  final VoidCallback? onOpenSystem;
  final bool onCobaltSurface;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.errorSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.errorBorder, width: 1.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(
              Icons.warning_amber_rounded,
              color: AppColors.errorText,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.errorText,
                  ),
                ),
                if (onRetry != null || onOpenSystem != null) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (onRetry != null)
                        _MiniActionButton(
                          icon: Icons.refresh_rounded,
                          label: AppStrings.btnRetry,
                          onTap: onRetry!,
                        ),
                      if (onOpenSystem != null)
                        _MiniActionButton(
                          icon: Icons.settings_outlined,
                          label: AppStrings.btnCheckSystem,
                          onTap: onOpenSystem!,
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniActionButton extends StatelessWidget {
  const _MiniActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        backgroundColor: AppColors.warmIvory,
        foregroundColor: AppColors.deepInk,
        side: const BorderSide(color: AppColors.borderStrong, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      ),
      icon: Icon(icon, size: 16),
      label: Text(
        label,
        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
      ),
    );
  }
}
