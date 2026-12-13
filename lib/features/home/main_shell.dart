import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/app_strings.dart';
import '../../core/app_theme.dart';
import '../../providers/app_providers.dart';
import '../booking/booking_screen.dart';
import '../history/history_screen.dart';
import '../system/system_screen.dart';
import 'home_screen.dart';

class MainShell extends ConsumerWidget {
  const MainShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tabIndex = ref.watch(navTabProvider);

    return Scaffold(
      backgroundColor: AppColors.warmIvory,
      body: IndexedStack(
        index: tabIndex,
        children: [
          TickerMode(
            enabled: tabIndex == 0,
            child: const HomeScreen(),
          ),
          TickerMode(
            enabled: tabIndex == 1,
            child: const BookingScreen(),
          ),
          TickerMode(
            enabled: tabIndex == 2,
            child: const HistoryScreen(),
          ),
          TickerMode(
            enabled: tabIndex == 3,
            child: const SystemScreen(),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: AppColors.cardIvory,
          border: Border(
            top: BorderSide(
              color: AppColors.cobaltBlue.withValues(alpha: 0.14),
            ),
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.deepInk.withValues(alpha: 0.07),
              blurRadius: 18,
              offset: const Offset(0, -6),
            ),
          ],
        ),
        child: NavigationBar(
          selectedIndex: tabIndex,
          height: 68,
          backgroundColor: AppColors.cardIvory,
          surfaceTintColor: Colors.transparent,
          indicatorColor: AppColors.cobaltBlue,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          onDestinationSelected: (idx) {
            ref.read(navTabProvider.notifier).setTab(idx);
            if (idx == 2) {
              ref.read(myBookingsProvider.notifier).load(force: true);
            } else if (idx == 3) {
              ref.read(systemHealthProvider.notifier).checkAll();
            }
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined, color: AppColors.textMuted),
              selectedIcon: Icon(Icons.home_rounded, color: AppColors.warmIvory),
              label: AppStrings.tabHome,
            ),
            NavigationDestination(
              icon: Icon(
                Icons.calendar_month_outlined,
                color: AppColors.textMuted,
              ),
              selectedIcon: Icon(
                Icons.calendar_month_rounded,
                color: AppColors.warmIvory,
              ),
              label: AppStrings.tabBooking,
            ),
            NavigationDestination(
              icon: Icon(Icons.history_rounded, color: AppColors.textMuted),
              selectedIcon: Icon(
                Icons.history_rounded,
                color: AppColors.warmIvory,
              ),
              label: AppStrings.tabHistory,
            ),
            NavigationDestination(
              icon: Icon(Icons.settings_outlined, color: AppColors.textMuted),
              selectedIcon: Icon(
                Icons.settings_rounded,
                color: AppColors.warmIvory,
              ),
              label: AppStrings.tabSystem,
            ),
          ],
        ),
      ),
    );
  }
}
