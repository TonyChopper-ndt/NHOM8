import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/app_strings.dart';
import '../../core/app_theme.dart';
import '../../core/formatters.dart';
import '../../models/booking_models.dart';
import '../../models/slot_models.dart';
import '../../providers/app_providers.dart';
import '../../shared/widgets/coral_arrow_cta_button.dart';
import '../../shared/widgets/network_error_banner.dart';
import '../../shared/widgets/skeleton_box.dart';
import '../barbers/barbers_screen.dart';
import '../services/services_screen.dart';

class BookingScreen extends ConsumerStatefulWidget {
  const BookingScreen({super.key});

  @override
  ConsumerState<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends ConsumerState<BookingScreen> {
  final TextEditingController _notesCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(servicesProvider.notifier).load();
      ref.read(barbersProvider.notifier).load();
      final flow = ref.read(bookingFlowProvider);
      if (flow.notes.isNotEmpty && _notesCtrl.text != flow.notes) {
        _notesCtrl.text = flow.notes;
      }
      if (flow.isReadyToFetchSlots &&
          flow.slotsResponse == null &&
          !flow.loadingSlots) {
        ref.read(bookingFlowProvider.notifier).loadSlots();
      }
    });
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  List<_DayOption> _build15Days(String baseTodayIso) {
    final base = DateTime.parse('${baseTodayIso}T00:00:00');
    return List<_DayOption>.generate(15, (i) {
      final d = base.add(Duration(days: i));
      final top = i == 0
          ? 'Hôm nay'
          : (i == 1 ? 'Ngày mai' : AppFormatters.weekdayShortVi(d.weekday));
      final numLabel =
          '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
      return _DayOption(
        isoDate: AppFormatters.formatIsoDate(d),
        topLabel: top,
        dayMonthLabel: numLabel,
      );
    });
  }

  Future<void> _copyBookingCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppStrings.toastCopiedCode(code))),
    );
  }

  Future<void> _handleConfirmBooking() async {
    final flowNotifier = ref.read(bookingFlowProvider.notifier);
    flowNotifier.updateNotes(_notesCtrl.text);
    final result = await flowNotifier.submitBooking();
    if (!mounted) return;

    switch (result) {
      case BookingSubmitSuccess(:final booking):
        _notesCtrl.clear();
        await _showSuccessDialog(booking);
      case BookingSubmitNetworkLost():
        await _showUsbLostDialog();
      case BookingSubmitError(:final error):
        await _showBusinessErrorDialog(error.code, error.message);
    }
  }

  Future<void> _showSuccessDialog(BookingItem booking) async {
    final timeRange =
        AppFormatters.extractTimeRange(booking.startTime, booking.endTime);
    final displayDate =
        AppFormatters.formatDisplayDate(booking.bookingDateLocal);

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        contentPadding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: const BoxDecoration(
                  color: AppColors.successSurface,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_rounded,
                  color: AppColors.successSolid,
                  size: 30,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                AppStrings.bookingSuccessTitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                  color: AppColors.deepInk,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.warmIvory,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppColors.cobaltBlue.withValues(alpha: 0.16),
                  ),
                ),
                child: Column(
                  children: [
                    _SummaryDialogRow(
                      label: 'Mã lịch',
                      value: booking.bookingCode,
                      highlight: true,
                    ),
                    const SizedBox(height: 6),
                    _SummaryDialogRow(
                      label: 'Trạng thái',
                      value: booking.statusLabelVi,
                    ),
                    const SizedBox(height: 6),
                    _SummaryDialogRow(
                      label: 'Dịch vụ',
                      value: booking.serviceNameSnapshot,
                    ),
                    const SizedBox(height: 6),
                    _SummaryDialogRow(
                      label: 'Thợ cắt',
                      value: booking.barberName,
                    ),
                    const SizedBox(height: 6),
                    _SummaryDialogRow(
                      label: 'Thời gian',
                      value: '$timeRange · $displayDate',
                    ),
                    const SizedBox(height: 6),
                    _SummaryDialogRow(
                      label: 'Giá chốt',
                      value: AppFormatters.formatVnd(booking.priceSnapshot),
                      highlight: true,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: () => _copyBookingCode(booking.bookingCode),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 48),
                  backgroundColor: AppColors.cardIvory,
                  foregroundColor: AppColors.deepInk,
                  side: const BorderSide(
                    color: AppColors.borderStrong,
                    width: 1.5,
                  ),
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
              const SizedBox(height: 10),
              CoralArrowCtaButton(
                label: AppStrings.bookingSuccessViewHistory,
                onPressed: () {
                  Navigator.of(ctx).pop();
                  ref.read(myBookingsProvider.notifier).load(force: true);
                  ref.read(navTabProvider.notifier).setTab(2);
                },
              ),
              const SizedBox(height: 6),
              TextButton(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  ref.read(navTabProvider.notifier).setTab(0);
                },
                style: TextButton.styleFrom(
                  minimumSize: const Size(double.infinity, 48),
                  foregroundColor: AppColors.cobaltBlue,
                ),
                child: const Text(
                  AppStrings.bookingSuccessHome,
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showUsbLostDialog() async {
    var reconciling = false;
    String? inlineWarning;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            contentPadding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: const BoxDecoration(
                    color: AppColors.warningSurface,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.usb_off_rounded,
                    color: AppColors.warningSolid,
                    size: 26,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  AppStrings.bookingUsbLostTitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.deepInk,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  AppStrings.bookingUsbLostBody,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: AppColors.textSecondary,
                  ),
                ),
                if (inlineWarning != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.errorSurface,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      inlineWarning!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.errorText,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: reconciling
                      ? null
                      : () async {
                          setDialogState(() {
                            reconciling = true;
                            inlineWarning = null;
                          });
                          final res = await ref
                              .read(bookingFlowProvider.notifier)
                              .reconcileAfterDisconnect();
                          if (!ctx.mounted) return;
                          if (!res.connected) {
                            setDialogState(() {
                              reconciling = false;
                              inlineWarning =
                                  res.errorMessage ?? AppStrings.networkGeneric;
                            });
                            return;
                          }
                          Navigator.of(ctx).pop();
                          if (!mounted) return;
                          if (res.matchedBooking != null) {
                            _notesCtrl.clear();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(AppStrings.bookingReconcileFound),
                              ),
                            );
                            ref.read(navTabProvider.notifier).setTab(2);
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content:
                                    Text(AppStrings.bookingReconcileNotFound),
                              ),
                            );
                          }
                        },
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(double.infinity, 50),
                    backgroundColor: AppColors.cobaltBlue,
                    foregroundColor: AppColors.warmIvory,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: reconciling
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: AppColors.warmIvory,
                          ),
                        )
                      : const Text(
                          AppStrings.bookingReconcileBtn,
                          textAlign: TextAlign.center,
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: reconciling ? null : () => Navigator.of(ctx).pop(),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 48),
                    foregroundColor: AppColors.deepInk,
                    side: const BorderSide(color: AppColors.borderStrong),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    AppStrings.bookingCloseCheckBtn,
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _showBusinessErrorDialog(String code, String message) async {
    final canViewHistory = code == 'MAX_ACTIVE_BOOKINGS_REACHED' ||
        code == 'CUSTOMER_TIME_CONFLICT';
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'Không thể đặt khung giờ này',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        content: Text(
          message,
          style: const TextStyle(fontSize: 14, color: AppColors.textSecondary),
        ),
        actions: [
          if (canViewHistory)
            TextButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                ref.read(myBookingsProvider.notifier).load(force: true);
                ref.read(navTabProvider.notifier).setTab(2);
              },
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              child: const Text('Xem Lịch sử'),
            ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            style: FilledButton.styleFrom(
              minimumSize: const Size(88, 48),
              backgroundColor: AppColors.cobaltBlue,
              foregroundColor: AppColors.warmIvory,
            ),
            child: const Text(AppStrings.btnUnderstood),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<String>(
      bookingFlowProvider.select((s) => s.notes),
      (prev, next) {
        if (_notesCtrl.text != next) {
          _notesCtrl.text = next;
        }
      },
    );
    final servicesState = ref.watch(servicesProvider);
    final barbersState = ref.watch(barbersProvider);
    final flow = ref.watch(bookingFlowProvider);
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    final days15 = _build15Days(flow.baseTodayDate);

    final selectedService = flow.selectedService;
    final selectedBarber = flow.selectedBarber;
    final selectedSlot = flow.selectedSlot;

    return Scaffold(
      backgroundColor: AppColors.warmIvory,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text(AppStrings.bookingTitle),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(999),
              ),
              child: const Text(
                AppStrings.bookingFastBadge,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.deepInk,
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
          children: [
            // 4-step progress indicator
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: Container(
                height: 5,
                color: AppColors.cobaltBlue.withValues(alpha: 0.14),
                alignment: Alignment.centerLeft,
                child: AnimatedFractionallySizedBox(
                  duration: disableAnim
                      ? Duration.zero
                      : const Duration(milliseconds: 360),
                  widthFactor: flow.progressPercent / 100.0,
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [AppColors.cobaltBlue, AppColors.coral],
                      ),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),

            if (flow.pendingIdempotencyKey != null && !flow.submitting) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.warningSurface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.warningBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Bạn có một lượt đặt lịch chưa xác nhận kết nối với máy chủ.',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.warningText,
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _showUsbLostDialog,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        backgroundColor: AppColors.warmIvory,
                        foregroundColor: AppColors.deepInk,
                      ),
                      icon: const Icon(Icons.sync_rounded, size: 18),
                      label: const Text(AppStrings.bookingReconcileBtn),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],

            // STEP 1: SERVICE
            _StepHeader(
              title: AppStrings.bookingStep1,
              actionLabel: '${AppStrings.bookingSeeAll} ↗',
              onAction: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(builder: (_) => const ServicesScreen()),
              ),
            ),
            if (servicesState.loading && servicesState.items.isEmpty)
              const SkeletonBox(height: 74, borderRadius: 16)
            else if (servicesState.errorMessage != null &&
                servicesState.items.isEmpty)
              NetworkErrorBanner(
                message: servicesState.errorMessage!,
                onRetry: () =>
                    ref.read(servicesProvider.notifier).load(force: true),
                onOpenSystem: () =>
                    ref.read(navTabProvider.notifier).setTab(3),
              )
            else
              SizedBox(
                height: 82,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: servicesState.items.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (context, idx) {
                    final s = servicesState.items[idx];
                    final isSel = selectedService?.serviceId == s.serviceId;
                    return _MiniSelectCard(
                      selected: isSel,
                      width: 174,
                      title: isSel ? '✓ ${s.name}' : s.name,
                      subtitle:
                          '${AppFormatters.formatVnd(s.price)} · ${s.durationMinutes}p',
                      onTap: () => ref
                          .read(bookingFlowProvider.notifier)
                          .selectService(s),
                    );
                  },
                ),
              ),
            const SizedBox(height: 14),

            // STEP 2: BARBER
            _StepHeader(
              title: AppStrings.bookingStep2,
              actionLabel: '${AppStrings.bookingSeeAll} ↗',
              onAction: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(builder: (_) => const BarbersScreen()),
              ),
            ),
            if (barbersState.loading && barbersState.items.isEmpty)
              const SkeletonBox(height: 74, borderRadius: 16)
            else if (barbersState.errorMessage != null &&
                barbersState.items.isEmpty)
              NetworkErrorBanner(
                message: barbersState.errorMessage!,
                onRetry: () =>
                    ref.read(barbersProvider.notifier).load(force: true),
                onOpenSystem: () =>
                    ref.read(navTabProvider.notifier).setTab(3),
              )
            else
              SizedBox(
                height: 82,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: barbersState.items.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (context, idx) {
                    final b = barbersState.items[idx];
                    final isSel = selectedBarber?.barberId == b.barberId;
                    return _MiniSelectCard(
                      selected: isSel,
                      width: 162,
                      title: isSel ? '✓ ${b.fullName}' : b.fullName,
                      subtitle: '${b.level} · ★ ${b.rating.toStringAsFixed(1)}',
                      onTap: () => ref
                          .read(bookingFlowProvider.notifier)
                          .selectBarber(b),
                    );
                  },
                ),
              ),
            const SizedBox(height: 14),

            // STEP 3: DATE (15 DAYS UTC+7)
            const _StepHeader(title: AppStrings.bookingStep3),
            SizedBox(
              height: 68,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: days15.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, idx) {
                  final d = days15[idx];
                  final isSel = d.isoDate == flow.selectedDate;
                  return Material(
                    color: isSel ? AppColors.cobaltBlue : AppColors.cardIvory,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color: isSel
                            ? AppColors.cobaltBlue
                            : AppColors.cobaltBlue.withValues(alpha: 0.18),
                        width: 1.5,
                      ),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => ref
                          .read(bookingFlowProvider.notifier)
                          .selectDate(d.isoDate),
                      child: Container(
                        constraints: const BoxConstraints(
                          minWidth: 74,
                          minHeight: 62,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              d.topLabel,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: isSel
                                    ? AppColors.warmIvory.withValues(alpha: 0.9)
                                    : AppColors.textMuted,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              d.dayMonthLabel,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                                color: isSel
                                    ? AppColors.warmIvory
                                    : AppColors.deepInk,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            if (flow.autoAdvancedToTomorrow) ...[
              const SizedBox(height: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.infoSurface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.infoBorder),
                ),
                child: const Text(
                  AppStrings.bookingAutoTomorrowHint,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.infoText,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),

            // STEP 4: REAL TIME SLOTS FROM API (NEVER pre-selected)
            const _StepHeader(
              title: AppStrings.bookingStep4,
              trailingNote: '08:30 – 20:30',
            ),
            _buildSlotsSection(flow),
            const SizedBox(height: 14),

            // Optional note for barber
            TextField(
              controller: _notesCtrl,
              enabled: !flow.submitting,
              maxLength: 500,
              decoration: InputDecoration(
                labelText: 'Ghi chú cho thợ (tùy chọn)',
                hintText: 'Ví dụ: Tỉa gọn hai bên, giữ độ dài phần mái...',
                filled: true,
                fillColor: AppColors.cardIvory,
                counterText: '',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: const BorderSide(color: AppColors.borderStrong),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: BorderSide(
                    color: AppColors.cobaltBlue.withValues(alpha: 0.2),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Cobalt Summary Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.cobaltBlue,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.cobaltBlue.withValues(alpha: 0.24),
                    blurRadius: 22,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppStrings.bookingSummaryTitle,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.8,
                      color: AppColors.warmIvory.withValues(alpha: 0.9),
                    ),
                  ),
                  const SizedBox(height: 10),
                  _CobaltSummaryRow(
                    label: 'Dịch vụ',
                    value: selectedService != null
                        ? '${selectedService.name} (${selectedService.durationMinutes} phút)'
                        : 'Chưa chọn dịch vụ',
                  ),
                  const SizedBox(height: 6),
                  _CobaltSummaryRow(
                    label: 'Thợ phụ trách',
                    value: selectedBarber?.fullName ?? 'Chưa chọn thợ',
                  ),
                  const SizedBox(height: 6),
                  _CobaltSummaryRow(
                    label: 'Thời gian',
                    value: selectedSlot != null
                        ? '${AppFormatters.extractTimeRange(selectedSlot.startTime, selectedSlot.endTime)} · ${AppFormatters.formatDisplayDate(flow.selectedDate)}'
                        : 'Chưa chọn khung giờ',
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.only(top: 10),
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(
                          color: AppColors.warmIvory.withValues(alpha: 0.3),
                        ),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Giá tham khảo',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.warmIvory,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.warmIvory,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            selectedService != null
                                ? AppFormatters.formatVnd(selectedService.price)
                                : '—',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                              color: AppColors.cobaltBlue,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            CoralArrowCtaButton(
              label: flow.submitting
                  ? AppStrings.bookingSubmittingCta
                  : (flow.isReadyToSubmit
                      ? AppStrings.bookingConfirmCta
                      : AppStrings.bookingConfirmMissingCta),
              loading: flow.submitting,
              ready: flow.isReadyToSubmit,
              onPressed: flow.isReadyToSubmit ? _handleConfirmBooking : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSlotsSection(BookingFlowState flow) {
    if (!flow.isReadyToFetchSlots) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.cardIvory,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: AppColors.cobaltBlue.withValues(alpha: 0.16),
          ),
        ),
        child: const Text(
          AppStrings.bookingPickServiceBarberPrompt,
          style: TextStyle(
            fontSize: 13.5,
            color: AppColors.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }

    if (flow.loadingSlots) {
      return const Column(
        children: [
          Row(
            children: [
              Expanded(child: SkeletonBox(height: 54, borderRadius: 12)),
              SizedBox(width: 8),
              Expanded(child: SkeletonBox(height: 54, borderRadius: 12)),
              SizedBox(width: 8),
              Expanded(child: SkeletonBox(height: 54, borderRadius: 12)),
            ],
          ),
          SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: SkeletonBox(height: 54, borderRadius: 12)),
              SizedBox(width: 8),
              Expanded(child: SkeletonBox(height: 54, borderRadius: 12)),
              SizedBox(width: 8),
              Expanded(child: SkeletonBox(height: 54, borderRadius: 12)),
            ],
          ),
        ],
      );
    }

    if (flow.slotsError != null) {
      return NetworkErrorBanner(
        message: flow.slotsError!,
        onRetry: () => ref.read(bookingFlowProvider.notifier).loadSlots(),
        onOpenSystem: flow.slotsNetworkError
            ? () => ref.read(navTabProvider.notifier).setTab(3)
            : null,
      );
    }

    final res = flow.slotsResponse;
    if (res == null) {
      return const SizedBox.shrink();
    }

    if (!res.isWorkingDay || res.availableSlots.isEmpty) {
      final todayDt = DateTime.parse('${flow.baseTodayDate}T00:00:00');
      final tmrIso =
          AppFormatters.formatIsoDate(todayDt.add(const Duration(days: 1)));
      final canJumpTomorrow = flow.selectedDate != tmrIso;
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.warningSurface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.warningBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Thợ ${flow.selectedBarber?.fullName ?? ''} đã kín lịch ngày ${AppFormatters.formatDisplayDate(flow.selectedDate)}. Bạn hãy chọn ngày khác hoặc đổi thợ.',
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: AppColors.warningText,
              ),
            ),
            if (canJumpTomorrow) ...[
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: () =>
                    ref.read(bookingFlowProvider.notifier).selectDate(tmrIso),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  backgroundColor: AppColors.warmIvory,
                  foregroundColor: AppColors.deepInk,
                ),
                child: Text(
                  'Xem ngày mai (${AppFormatters.formatDisplayDate(tmrIso)})',
                ),
              ),
            ],
          ],
        ),
      );
    }

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: res.slots.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        mainAxisExtent: 58,
      ),
      itemBuilder: (context, idx) {
        final slot = res.slots[idx];
        final isSelected =
            flow.selectedSlot?.startTime == slot.startTime && slot.isAvailable;
        return _SlotTile(
          slot: slot,
          selected: isSelected,
          onTap: slot.isAvailable
              ? () => ref.read(bookingFlowProvider.notifier).selectSlot(slot)
              : null,
        );
      },
    );
  }
}

class _DayOption {
  const _DayOption({
    required this.isoDate,
    required this.topLabel,
    required this.dayMonthLabel,
  });

  final String isoDate;
  final String topLabel;
  final String dayMonthLabel;
}

class _StepHeader extends StatelessWidget {
  const _StepHeader({
    required this.title,
    this.actionLabel,
    this.onAction,
    this.trailingNote,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? trailingNote;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: AppColors.deepInk,
              ),
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 48),
                foregroundColor: AppColors.cobaltBlue,
              ),
              child: Text(
                actionLabel!,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            )
          else if (trailingNote != null)
            Text(
              trailingNote!,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.textMuted,
              ),
            ),
        ],
      ),
    );
  }
}

class _MiniSelectCard extends StatelessWidget {
  const _MiniSelectCard({
    required this.selected,
    required this.width,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final bool selected;
  final double width;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.cobaltBlue : AppColors.cardIvory,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: selected
              ? AppColors.cobaltBlue
              : AppColors.cobaltBlue.withValues(alpha: 0.18),
          width: 1.5,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          width: width,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                  color: selected ? AppColors.warmIvory : AppColors.deepInk,
                ),
              ),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: selected
                      ? AppColors.warmIvory.withValues(alpha: 0.88)
                      : AppColors.textMuted,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SlotTile extends StatelessWidget {
  const _SlotTile({
    required this.slot,
    required this.selected,
    this.onTap,
  });

  final SlotItem slot;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final available = slot.isAvailable;
    final bg = selected
        ? AppColors.cobaltBlue
        : (available ? AppColors.cardIvory : AppColors.subtleSand);
    final borderColor = selected
        ? AppColors.coral
        : (available
            ? AppColors.borderStrong
            : AppColors.cobaltBlue.withValues(alpha: 0.14));
    final fg = selected
        ? AppColors.warmIvory
        : (available ? AppColors.deepInk : AppColors.textDisabled);

    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: borderColor, width: selected ? 2 : 1.5),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                selected ? '✓ ${slot.label}' : slot.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: fg,
                  decoration: available ? null : TextDecoration.lineThrough,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (!available && slot.statusHintVi.isNotEmpty)
                Text(
                  '(${slot.statusHintVi})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CobaltSummaryRow extends StatelessWidget {
  const _CobaltSummaryRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: AppColors.warmIvory.withValues(alpha: 0.85),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: AppColors.warmIvory,
            ),
          ),
        ),
      ],
    );
  }
}

class _SummaryDialogRow extends StatelessWidget {
  const _SummaryDialogRow({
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
        const SizedBox(width: 10),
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
