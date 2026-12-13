import 'package:material_ui/material_ui.dart';
import '../../core/app_theme.dart';
import '../../models/booking_models.dart';

class BookingStatusBadge extends StatelessWidget {
  const BookingStatusBadge({
    super.key,
    required this.status,
    this.customLabel,
  });

  final BookingStatus status;
  final String? customLabel;

  @override
  Widget build(BuildContext context) {
    final style = _styleFor(status);
    final label = (customLabel != null && customLabel!.isNotEmpty)
        ? customLabel!
        : status.labelVi;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: style.bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: style.border, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(style.icon, size: 13.5, color: style.fg),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: style.fg,
            ),
          ),
        ],
      ),
    );
  }

  _StatusStyle _styleFor(BookingStatus status) {
    switch (status) {
      case BookingStatus.confirmed:
        return const _StatusStyle(
          bg: AppColors.primarySoft,
          fg: AppColors.deepInk,
          border: Color(0xFF93A5FA),
          icon: Icons.circle,
        );
      case BookingStatus.checkedIn:
        return const _StatusStyle(
          bg: AppColors.infoSurface,
          fg: AppColors.infoText,
          border: AppColors.infoBorder,
          icon: Icons.location_on_rounded,
        );
      case BookingStatus.inProgress:
        return const _StatusStyle(
          bg: AppColors.warningSurface,
          fg: AppColors.warningText,
          border: AppColors.warningBorder,
          icon: Icons.content_cut_rounded,
        );
      case BookingStatus.completed:
        return const _StatusStyle(
          bg: AppColors.successSurface,
          fg: AppColors.successText,
          border: AppColors.successBorder,
          icon: Icons.check_circle_rounded,
        );
      case BookingStatus.cancelled:
        return const _StatusStyle(
          bg: AppColors.errorSurface,
          fg: AppColors.errorText,
          border: AppColors.errorBorder,
          icon: Icons.cancel_rounded,
        );
      case BookingStatus.noShow:
        return const _StatusStyle(
          bg: AppColors.neutralSurface,
          fg: AppColors.neutralText,
          border: AppColors.neutralBorder,
          icon: Icons.error_outline_rounded,
        );
    }
  }
}

class _StatusStyle {
  const _StatusStyle({
    required this.bg,
    required this.fg,
    required this.border,
    required this.icon,
  });

  final Color bg;
  final Color fg;
  final Color border;
  final IconData icon;
}
