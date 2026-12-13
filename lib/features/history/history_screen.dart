import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/app_strings.dart';
import '../../core/app_theme.dart';
import '../../core/formatters.dart';
import '../../models/booking_models.dart';
import '../../providers/app_providers.dart';
import '../../shared/widgets/coral_arrow_cta_button.dart';
import '../../shared/widgets/network_error_banner.dart';
import '../../shared/widgets/skeleton_box.dart';
import '../../shared/widgets/status_badge.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(myBookingsProvider.notifier).load());
  }

  Future<void> _copyCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppStrings.toastCopiedCode(code))),
    );
  }

  void _openDetailSheet(BookingItem item) {
    final timeRange =
        AppFormatters.extractTimeRange(item.startTime, item.endTime);
    final displayDate =
        AppFormatters.formatDisplayDate(item.bookingDateLocal);
    final createdAt = AppFormatters.formatDisplayDateTimeUtc7(item.createdAtUtc);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.cobaltBlue.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            AppStrings.historyDetailTitle,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.bookingCode,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              color: AppColors.deepInk,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
                    BookingStatusBadge(
                      status: item.status,
                      customLabel: item.statusLabelVi,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.warmIvory,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: AppColors.cobaltBlue.withValues(alpha: 0.16),
                    ),
                  ),
                  child: Column(
                    children: [
                      _DetailRow(
                        label: 'Dịch vụ lúc đặt',
                        value: item.serviceNameSnapshot,
                      ),
                      const SizedBox(height: 8),
                      _DetailRow(
                        label: 'Thời lượng lúc đặt',
                        value: '${item.durationSnapshot} phút',
                      ),
                      const SizedBox(height: 8),
                      _DetailRow(
                        label: 'Giá lúc đặt',
                        value: AppFormatters.formatVnd(item.priceSnapshot),
                        highlight: true,
                      ),
                      const SizedBox(height: 8),
                      _DetailRow(
                        label: 'Thợ phụ trách',
                        value: item.barberName,
                      ),
                      const SizedBox(height: 8),
                      _DetailRow(
                        label: 'Khung giờ hẹn',
                        value: '$timeRange · $displayDate',
                      ),
                      const SizedBox(height: 8),
                      _DetailRow(
                        label: 'Ngày tạo đơn',
                        value: createdAt,
                      ),
                      if (item.notes != null && item.notes!.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        _DetailRow(
                          label: 'Ghi chú',
                          value: item.notes!,
                        ),
                      ],
                      if (item.cancelReason != null &&
                          item.cancelReason!.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        _DetailRow(
                          label: 'Lý do hủy',
                          value: item.cancelReason!,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.infoSurface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.infoBorder),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 18,
                        color: AppColors.infoText,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          AppStrings.historySnapshotNote,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.infoText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          _copyCode(item.bookingCode);
                        },
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(48, 50),
                          backgroundColor: AppColors.cobaltBlue,
                          foregroundColor: AppColors.warmIvory,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: const Icon(Icons.copy_rounded, size: 18),
                        label: const Text(
                          AppStrings.btnCopyCode,
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(84, 50),
                        foregroundColor: AppColors.deepInk,
                        side: const BorderSide(color: AppColors.borderStrong),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text(AppStrings.btnClose),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(myBookingsProvider);

    return Scaffold(
      backgroundColor: AppColors.warmIvory,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text(AppStrings.historyTitle),
        actions: [
          IconButton(
            onPressed: state.loading
                ? null
                : () => ref.read(myBookingsProvider.notifier).load(force: true),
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
              ref.read(myBookingsProvider.notifier).load(force: true),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              if (state.loading && state.items.isEmpty)
                const SkeletonCardList(count: 3, itemHeight: 158)
              else if (state.errorMessage != null && state.items.isEmpty)
                NetworkErrorBanner(
                  message: state.errorMessage!,
                  onRetry: () =>
                      ref.read(myBookingsProvider.notifier).load(force: true),
                  onOpenSystem: () =>
                      ref.read(navTabProvider.notifier).setTab(3),
                )
              else if (state.items.isEmpty)
                _EmptyHistoryCard(
                  onBookNow: () => ref.read(navTabProvider.notifier).setTab(1),
                )
              else ...[
                if (state.errorMessage != null) ...[
                  NetworkErrorBanner(
                    message: state.errorMessage!,
                    onRetry: () =>
                        ref.read(myBookingsProvider.notifier).load(force: true),
                    onOpenSystem: () =>
                        ref.read(navTabProvider.notifier).setTab(3),
                  ),
                  const SizedBox(height: 12),
                ],
                const Text(
                  AppStrings.historyPullHint,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 10),
                for (final item in state.items) ...[
                  _HistoryBookingCard(
                    item: item,
                    onTap: () => _openDetailSheet(item),
                    onCopyCode: () => _copyCode(item.bookingCode),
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

class _HistoryBookingCard extends StatelessWidget {
  const _HistoryBookingCard({
    required this.item,
    required this.onTap,
    required this.onCopyCode,
  });

  final BookingItem item;
  final VoidCallback onTap;
  final VoidCallback onCopyCode;

  @override
  Widget build(BuildContext context) {
    final timeRange =
        AppFormatters.extractTimeRange(item.startTime, item.endTime);
    final displayDate =
        AppFormatters.formatDisplayDate(item.bookingDateLocal);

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
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        item.bookingCode,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w900,
                          color: AppColors.deepInk,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: onCopyCode,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          backgroundColor: AppColors.warmIvory,
                          foregroundColor: AppColors.deepInk,
                          side: const BorderSide(color: AppColors.borderStrong),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        icon: const Icon(Icons.copy_rounded, size: 14),
                        label: const Text(
                          AppStrings.btnCopyShort,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  BookingStatusBadge(
                    status: item.status,
                    customLabel: item.statusLabelVi,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                item.serviceNameSnapshot,
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.deepInk,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Thợ: ${item.barberName}',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '$displayDate · $timeRange',
                style: const TextStyle(
                  fontSize: 13.5,
                  color: AppColors.textSecondary,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 10),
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
                    Text(
                      AppFormatters.formatVnd(item.priceSnapshot),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: AppColors.cobaltBlue,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    Flexible(
                      child: Text(
                        '${item.durationSnapshot} phút · Chốt lúc đặt',
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textMuted,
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
    );
  }
}

class _EmptyHistoryCard extends StatelessWidget {
  const _EmptyHistoryCard({required this.onBookNow});

  final VoidCallback onBookNow;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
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
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(
              Icons.calendar_month_rounded,
              size: 28,
              color: AppColors.cobaltBlue,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            AppStrings.historyEmptyTitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17.5,
              fontWeight: FontWeight.w800,
              color: AppColors.deepInk,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            AppStrings.historyEmptyBody,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13.5, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 18),
          CoralArrowCtaButton(
            label: AppStrings.homeBookingCta,
            onPressed: onBookNow,
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 13, color: AppColors.textMuted),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: highlight ? AppColors.cobaltBlue : AppColors.deepInk,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}
