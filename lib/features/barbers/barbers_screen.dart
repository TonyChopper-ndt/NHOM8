import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_strings.dart';
import '../../core/app_theme.dart';
import '../../models/barber_item.dart';
import '../../providers/app_providers.dart';
import '../../shared/widgets/barber_avatar.dart';
import '../../shared/widgets/network_error_banner.dart';
import '../../shared/widgets/skeleton_box.dart';
import '../system/system_screen.dart';

class BarbersScreen extends ConsumerStatefulWidget {
  const BarbersScreen({super.key});

  @override
  ConsumerState<BarbersScreen> createState() => _BarbersScreenState();
}

class _BarbersScreenState extends ConsumerState<BarbersScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(barbersProvider.notifier).load());
  }

  void _pickBarber(BarberItem barber) {
    ref.read(bookingFlowProvider.notifier).selectBarber(barber);
    ref.read(navTabProvider.notifier).setTab(1);
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Đã chọn thợ: ${barber.fullName}')),
    );
  }

  void _openSystem() {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const SystemScreen(fromUnauthenticated: false),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(barbersProvider);

    return Scaffold(
      backgroundColor: AppColors.warmIvory,
      appBar: AppBar(
        title: const Text(AppStrings.barbersTitle),
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(),
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          tooltip: AppStrings.btnBack,
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        actions: [
          IconButton(
            onPressed: state.loading
                ? null
                : () => ref.read(barbersProvider.notifier).load(force: true),
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            tooltip: AppStrings.btnRefresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.cobaltBlue,
          onRefresh: () =>
              ref.read(barbersProvider.notifier).load(force: true),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              if (state.loading && state.items.isEmpty)
                const SkeletonCardList(count: 4, itemHeight: 152)
              else if (state.errorMessage != null && state.items.isEmpty)
                NetworkErrorBanner(
                  message: state.errorMessage!,
                  onRetry: () =>
                      ref.read(barbersProvider.notifier).load(force: true),
                  onOpenSystem: _openSystem,
                )
              else if (state.items.isEmpty)
                _EmptyBarbersCard(
                  onReload: () =>
                      ref.read(barbersProvider.notifier).load(force: true),
                )
              else ...[
                if (state.errorMessage != null) ...[
                  NetworkErrorBanner(
                    message: state.errorMessage!,
                    onRetry: () =>
                        ref.read(barbersProvider.notifier).load(force: true),
                    onOpenSystem: _openSystem,
                  ),
                  const SizedBox(height: 12),
                ],
                Text(
                  'Đội ngũ thợ tại tiệm (${state.items.length} thợ sẵn sàng)',
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 12),
                for (final barber in state.items) ...[
                  _BarberCard(
                    barber: barber,
                    onTap: () => _pickBarber(barber),
                  ),
                  const SizedBox(height: 12),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _BarberCard extends StatelessWidget {
  const _BarberCard({
    required this.barber,
    required this.onTap,
  });

  final BarberItem barber;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.cardIvory,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.lg),
        side: BorderSide(
          color: AppColors.cobaltBlue.withValues(alpha: 0.16),
          width: 1.5,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadii.lg),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  BarberAvatar(
                    fullName: barber.fullName,
                    avatarUrl: barber.avatarUrl,
                    size: 64,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          barber.fullName,
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.deepInk,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primarySoft,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                barber.level,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.deepInk,
                                ),
                              ),
                            ),
                            Text(
                              '★ ${barber.rating.toStringAsFixed(1)}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.coralTextOnLight,
                              ),
                            ),
                            Text(
                              '· ${barber.experienceYears} năm kinh nghiệm',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Chuyên: ${barber.specialty}',
                          style: const TextStyle(
                            fontSize: 13.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.only(top: 10),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: AppColors.cobaltBlue.withValues(alpha: 0.14),
                    ),
                  ),
                ),
                alignment: Alignment.centerRight,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.coral,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.coral.withValues(alpha: 0.25),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Chọn thợ',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppColors.deepInk,
                        ),
                      ),
                      SizedBox(width: 6),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: AppColors.warmIvory,
                          borderRadius: BorderRadius.all(Radius.circular(6)),
                        ),
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: Center(
                            child: Text(
                              '↗',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w900,
                                color: AppColors.cobaltBlue,
                                height: 1.0,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyBarbersCard extends StatelessWidget {
  const _EmptyBarbersCard({required this.onReload});

  final VoidCallback onReload;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.cardIvory,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        border: Border.all(
          color: AppColors.cobaltBlue.withValues(alpha: 0.16),
          width: 1.5,
        ),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.person_search_rounded,
            size: 42,
            color: AppColors.cobaltBlue,
          ),
          const SizedBox(height: 12),
          const Text(
            AppStrings.barbersEmptyTitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AppColors.deepInk,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            AppStrings.barbersEmptyBody,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13.5, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: onReload,
            style: FilledButton.styleFrom(
              minimumSize: const Size(120, 48),
              backgroundColor: AppColors.cobaltBlue,
              foregroundColor: AppColors.warmIvory,
            ),
            child: const Text('Tải lại'),
          ),
        ],
      ),
    );
  }
}
