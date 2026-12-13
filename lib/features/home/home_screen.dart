import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/app_strings.dart';
import '../../core/app_theme.dart';
import '../../providers/app_providers.dart';
import '../../shared/widgets/coral_arrow_cta_button.dart';
import '../../shared/widgets/kinetic_logo.dart';
import '../../shared/widgets/sculptural_3d_art.dart';
import '../ai_camera_yolo/ai_camera_yolo_screen.dart';
import '../ai_hair_color/ai_hair_color_screen.dart';
import '../barbers/barbers_screen.dart';
import '../services/services_screen.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(servicesProvider.notifier).load();
      ref.read(barbersProvider.notifier).load();
      ref.read(myBookingsProvider.notifier).load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    final configState = ref.watch(configProvider);
    final bookingsState = ref.watch(myBookingsProvider);
    final servicesCount = ref.watch(servicesProvider).items.length;
    final barbersCount = ref.watch(barbersProvider).items.length;
    final userName = authState.user?.fullName ?? 'Khách hàng';
    final confirmedCount = bookingsState.confirmedCount;
    final demoMode =
        configState.config.demoMode && configState.demoPinUnlocked;

    return Scaffold(
      backgroundColor: AppColors.warmIvory,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            // Header: Kinetic logo + Greeting + Static Salon Info (NO top Motion/System corner buttons)
            const KineticLogo(small: true),
            const SizedBox(height: 6),
            Text(
              'Xin chào, $userName',
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.6,
                color: AppColors.deepInk,
              ),
            ),
            const SizedBox(height: 4),
            const Row(
              children: [
                Icon(
                  Icons.schedule_rounded,
                  size: 14,
                  color: AppColors.textMuted,
                ),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    AppStrings.salonFullAddress,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            if (authState.isOfflineSession) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.warningSurface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.warningBorder, width: 1.5),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          size: 18,
                          color: AppColors.warningText,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            AppStrings.homeOfflineBanner,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.warningText,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: () =>
                          ref.read(navTabProvider.notifier).setTab(3),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        backgroundColor: AppColors.warmIvory,
                        foregroundColor: AppColors.deepInk,
                      ),
                      child: const Text('Kiểm tra hệ thống'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],

            // Entryway 1: Cobalt Hero Booking Card with Interactive Compact 3D Sculpture
            Container(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
              decoration: BoxDecoration(
                color: AppColors.cobaltBlue,
                borderRadius: BorderRadius.circular(28),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.cobaltBlue.withValues(alpha: 0.25),
                    blurRadius: 28,
                    offset: const Offset(0, 14),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: 134,
                    child: Sculptural3DArt(
                      compact: true,
                      editionLabel: 'NHOM8 3D · KÉO XOAY',
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    AppStrings.homeBookingEyebrow,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.9,
                      color: AppColors.warmIvory,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    AppStrings.homeBookingTitle,
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.4,
                      color: AppColors.warmIvory,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    AppStrings.homeBookingSub,
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.warmIvory.withValues(alpha: 0.9),
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 14),
                  CoralArrowCtaButton(
                    label: AppStrings.homeBookingCta,
                    ready: true,
                    onPressed: () =>
                        ref.read(navTabProvider.notifier).setTab(1),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 2 Quick Cards: Dịch vụ & Chọn thợ
            Row(
              children: [
                Expanded(
                  child: _QuickTileCard(
                    icon: Icons.content_cut_rounded,
                    iconBg: AppColors.primarySoft,
                    iconFg: AppColors.cobaltBlue,
                    title: servicesCount > 0
                        ? '${AppStrings.homeServicesTitle} ($servicesCount)'
                        : AppStrings.homeServicesTitle,
                    subtitle: AppStrings.homeServicesSub,
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => const ServicesScreen(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _QuickTileCard(
                    icon: Icons.person_outline_rounded,
                    iconBg: AppColors.coralSoft,
                    iconFg: AppColors.coralTextOnLight,
                    title: barbersCount > 0
                        ? '${AppStrings.homeBarbersTitle} ($barbersCount)'
                        : AppStrings.homeBarbersTitle,
                    subtitle: AppStrings.homeBarbersSub,
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => const BarbersScreen(),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Booking History Shortcut
            Material(
              color: AppColors.cardIvory,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(
                  color: AppColors.cobaltBlue.withValues(alpha: 0.16),
                  width: 1.5,
                ),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => ref.read(navTabProvider.notifier).setTab(2),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.history_rounded,
                          color: AppColors.cobaltBlue,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              AppStrings.homeHistoryTitle,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.deepInk,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              confirmedCount > 0
                                  ? 'Bạn có $confirmedCount lịch hẹn sắp tới'
                                  : 'Bạn chưa có lịch hẹn sắp tới — Đặt lịch ngay!',
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        alignment: Alignment.center,
                        child: const Text(
                          '↗',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                            color: AppColors.cobaltBlue,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),

            // Entryway 2: Công cụ AI Tóc (Camera YOLO & Thử màu TFLite)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  AppStrings.homeAiSectionTitle,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.6,
                    color: AppColors.deepInk,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    AppStrings.homeAiSectionBadge,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.deepInk,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            Row(
              children: [
                Expanded(
                  child: _AiEntryCard(
                    icon: Icons.camera_alt_outlined,
                    iconBg: AppColors.primarySoft,
                    iconFg: AppColors.cobaltBlue,
                    title: AppStrings.homeYoloTitle,
                    subtitle: AppStrings.homeYoloSub,
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (camCtx) => AiCameraYoloScreen(
                          demoMode: demoMode,
                          onBookWithStyle: (styleNameVi) {
                            ref
                                .read(bookingFlowProvider.notifier)
                                .updateNotes('Kiểu tóc AI nhận diện: $styleNameVi');
                            Navigator.of(camCtx).pop();
                            ref.read(navTabProvider.notifier).setTab(1);
                          },
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _AiEntryCard(
                    icon: Icons.palette_outlined,
                    iconBg: AppColors.coralSoft,
                    iconFg: AppColors.coralTextOnLight,
                    title: AppStrings.homeTfliteTitle,
                    subtitle: AppStrings.homeTfliteSub,
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => AiHairColorScreen(demoMode: demoMode),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Privacy Guarantee Strip
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.successSurface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.successBorder),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.lock_outline_rounded,
                    size: 15,
                    color: AppColors.successText,
                  ),
                  SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      AppStrings.homePrivacyStrip,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.successText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickTileCard extends StatelessWidget {
  const _QuickTileCard({
    required this.icon,
    required this.iconBg,
    required this.iconFg,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color iconBg;
  final Color iconFg;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.cardIvory,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: AppColors.cobaltBlue.withValues(alpha: 0.16),
          width: 1.5,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 108),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: iconFg, size: 22),
              ),
              const SizedBox(height: 10),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.deepInk,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AiEntryCard extends StatelessWidget {
  const _AiEntryCard({
    required this.icon,
    required this.iconBg,
    required this.iconFg,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color iconBg;
  final Color iconFg;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.cardIvory, AppColors.primarySoft],
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: AppColors.cobaltBlue.withValues(alpha: 0.28),
            width: 1.5,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 120),
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: iconBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: iconFg, size: 22),
                ),
                const SizedBox(height: 10),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.deepInk,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
