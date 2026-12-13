import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_strings.dart';
import '../../core/app_theme.dart';
import '../../core/formatters.dart';
import '../../models/service_item.dart';
import '../../providers/app_providers.dart';
import '../../shared/widgets/network_error_banner.dart';
import '../../shared/widgets/skeleton_box.dart';
import '../system/system_screen.dart';

class ServicesScreen extends ConsumerStatefulWidget {
  const ServicesScreen({super.key});

  @override
  ConsumerState<ServicesScreen> createState() => _ServicesScreenState();
}

class _ServicesScreenState extends ConsumerState<ServicesScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(servicesProvider.notifier).load());
  }

  void _pickService(ServiceItem item) {
    ref.read(bookingFlowProvider.notifier).selectService(item);
    ref.read(navTabProvider.notifier).setTab(1);
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Đã chọn dịch vụ: ${item.name}')),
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
    final state = ref.watch(servicesProvider);

    return Scaffold(
      backgroundColor: AppColors.warmIvory,
      appBar: AppBar(
        title: const Text(AppStrings.servicesTitle),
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
                : () => ref.read(servicesProvider.notifier).load(force: true),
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
              ref.read(servicesProvider.notifier).load(force: true),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              if (state.loading && state.items.isEmpty)
                const SkeletonCardList(count: 4, itemHeight: 146)
              else if (state.errorMessage != null && state.items.isEmpty)
                NetworkErrorBanner(
                  message: state.errorMessage!,
                  onRetry: () =>
                      ref.read(servicesProvider.notifier).load(force: true),
                  onOpenSystem: _openSystem,
                )
              else if (state.items.isEmpty)
                _EmptyServicesCard(
                  onReload: () =>
                      ref.read(servicesProvider.notifier).load(force: true),
                )
              else ...[
                if (state.errorMessage != null) ...[
                  NetworkErrorBanner(
                    message: state.errorMessage!,
                    onRetry: () =>
                        ref.read(servicesProvider.notifier).load(force: true),
                    onOpenSystem: _openSystem,
                  ),
                  const SizedBox(height: 12),
                ],
                const Text(
                  AppStrings.servicesGuide,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 12),
                for (final item in state.items) ...[
                  _ServiceCard(
                    item: item,
                    onTap: () => _pickService(item),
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

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({
    required this.item,
    required this.onTap,
  });

  final ServiceItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pillColors = _categoryStyle(item.category);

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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: pillColors.$1,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      item.category,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: pillColors.$2,
                      ),
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.schedule_rounded,
                        size: 14,
                        color: AppColors.textMuted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${item.durationMinutes} phút',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textMuted,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                item.name,
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.deepInk,
                ),
              ),
              if (item.description != null && item.description!.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  item.description!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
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
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        AppFormatters.formatVnd(item.price),
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w900,
                          color: AppColors.cobaltBlue,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    Container(
                      constraints: const BoxConstraints(
                        minHeight: 48,
                        minWidth: 88,
                      ),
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
                            'Chọn',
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
                              borderRadius: BorderRadius.all(
                                Radius.circular(6),
                              ),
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
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  (Color, Color) _categoryStyle(String category) {
    switch (category) {
      case 'Nam':
        return (const Color(0xFFE0F2FE), const Color(0xFF075985));
      case 'Nữ':
        return (const Color(0xFFFFE4E6), const Color(0xFF9F1239));
      default:
        return (AppColors.primarySoft, AppColors.deepInk);
    }
  }
}

class _EmptyServicesCard extends StatelessWidget {
  const _EmptyServicesCard({required this.onReload});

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
            Icons.content_cut_rounded,
            size: 42,
            color: AppColors.cobaltBlue,
          ),
          const SizedBox(height: 12),
          const Text(
            AppStrings.servicesEmptyTitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AppColors.deepInk,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            AppStrings.servicesEmptyBody,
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
