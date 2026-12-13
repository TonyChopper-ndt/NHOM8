import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/api_exception.dart';
import '../../core/app_config.dart';
import '../../core/app_strings.dart';
import '../../core/app_theme.dart';
import '../../core/formatters.dart';
import '../../models/health_models.dart';
import '../../providers/app_providers.dart';

class SystemScreen extends ConsumerStatefulWidget {
  const SystemScreen({
    super.key,
    this.fromUnauthenticated = false,
  });

  final bool fromUnauthenticated;

  @override
  ConsumerState<SystemScreen> createState() => _SystemScreenState();
}

class _SystemScreenState extends ConsumerState<SystemScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      final state = ref.read(systemHealthProvider);
      if (state.snapshot == null && !state.checking) {
        ref.read(systemHealthProvider.notifier).checkAll();
      }
    });
  }

  Future<void> _switchBaseUrl(String targetUrl) async {
    final current = ref.read(configProvider).config.apiBaseUrl;
    if (current == targetUrl) return;
    await ref.read(configProvider.notifier).switchBaseUrl(targetUrl);
    await ref.read(systemHealthProvider.notifier).checkAll();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Đã chuyển địa chỉ API sang $targetUrl')),
    );
  }

  Future<void> _handleDemoSwitchChanged(bool turnOn) async {
    await ref.read(configProvider.notifier).setDemoMode(turnOn);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          turnOn
              ? 'Đã bật lớp thông số trình diễn AI trên thiết bị.'
              : 'Đã tắt lớp thông số trình diễn AI trên thiết bị.',
        ),
      ),
    );
  }

  Future<void> _startTwoStepReset() async {
    final serverDemoMode = ref.read(systemHealthProvider).snapshot?.serverDemoMode;
    if (serverDemoMode != true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Máy chủ hiện đang tắt Chế độ trình diễn. Hãy bật trên máy chủ rồi bấm Kiểm tra lại.',
          ),
        ),
      );
      return;
    }

    // Step 1: default prominent button is Cancel ("Hủy")
    final continueStep2 = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: AppColors.warningSolid),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                AppStrings.systemResetStep1Title,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        content: const Text(
          AppStrings.systemResetStep1Body,
          style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(88, 48),
              foregroundColor: AppColors.deepInk,
            ),
            child: const Text(AppStrings.systemResetStep1Continue),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            style: FilledButton.styleFrom(
              minimumSize: const Size(88, 48),
              backgroundColor: AppColors.cobaltBlue,
              foregroundColor: AppColors.warmIvory,
            ),
            child: const Text(AppStrings.btnCancel),
          ),
        ],
      ),
    );

    if (continueStep2 != true || !mounted) return;

    // Step 2: Nhập mã PIN trình diễn và gửi trực tiếp lên máy chủ xác minh
    final enteredPin = await showDialog<String>(
      context: context,
      builder: (_) => const _ResetPinConfirmDialog(),
    );

    if (enteredPin == null || enteredPin.isEmpty || !mounted) return;

    try {
      final res = await ref
          .read(systemHealthProvider.notifier)
          .resetDemoData(enteredPin);
      if (!mounted) return;
      await ref.read(systemHealthProvider.notifier).checkAll();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res.message.isNotEmpty ? res.message : AppStrings.systemResetSuccess,
          ),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    }
  }

  Future<void> _confirmLogout() async {
    final user = ref.read(authProvider).user;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          AppStrings.systemLogoutTitle,
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        content: Text(
          user != null
              ? 'Bạn có chắc muốn đăng xuất khỏi tài khoản ${user.fullName} trên thiết bị này không?'
              : AppStrings.systemLogoutBody,
          style: const TextStyle(fontSize: 14, color: AppColors.textSecondary),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            style: OutlinedButton.styleFrom(minimumSize: const Size(76, 48)),
            child: const Text(AppStrings.btnCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              minimumSize: const Size(96, 48),
              backgroundColor: AppColors.cobaltBlue,
              foregroundColor: AppColors.warmIvory,
            ),
            child: const Text(AppStrings.systemLogoutBtn),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await ref.read(authProvider.notifier).logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final healthState = ref.watch(systemHealthProvider);
    final configState = ref.watch(configProvider);
    final authState = ref.watch(authProvider);
    final snap = healthState.snapshot;
    final showAccount =
        !widget.fromUnauthenticated && authState.isAuthenticated;

    String serverClockLabel = '—';
    if (snap?.serverTimeUtc7 != null && snap!.serverTimeUtc7!.isNotEmpty) {
      try {
        final dt = AppFormatters.toUtc7WallClock(snap.serverTimeUtc7!);
        serverClockLabel = '${AppFormatters.formatHHmm(dt)} (UTC+7)';
      } catch (_) {}
    }

    return Scaffold(
      backgroundColor: AppColors.warmIvory,
      appBar: AppBar(
        automaticallyImplyLeading: widget.fromUnauthenticated,
        leading: widget.fromUnauthenticated
            ? IconButton(
                onPressed: () => Navigator.of(context).pop(),
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                tooltip: AppStrings.btnBack,
                icon: const Icon(Icons.arrow_back_rounded),
              )
            : null,
        title: const Text(AppStrings.systemTitle),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                const Text(
                  AppStrings.systemFourLightsHeading,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.6,
                    color: AppColors.textMuted,
                  ),
                ),
                Text(
                  'Giờ máy chủ: $serverClockLabel',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textMuted,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // 4 Status Lights Card
            Container(
              decoration: BoxDecoration(
                color: AppColors.cardIvory,
                borderRadius: BorderRadius.circular(AppRadii.lg),
                border: Border.all(
                  color: AppColors.cobaltBlue.withValues(alpha: 0.16),
                  width: 1.5,
                ),
              ),
              child: snap == null && healthState.checking
                  ? const Padding(
                      padding: EdgeInsets.all(20),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.4,
                              color: AppColors.cobaltBlue,
                            ),
                          ),
                          SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Đang kiểm tra 4 thành phần hệ thống...',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppColors.deepInk,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  : Column(
                      children: [
                        for (var i = 0;
                            i < (snap?.allRows.length ?? 0);
                            i++) ...[
                          _HealthRow(row: snap!.allRows[i]),
                          if (i != snap.allRows.length - 1)
                            Divider(
                              height: 1,
                              color: AppColors.cobaltBlue.withValues(alpha: 0.12),
                            ),
                        ],
                      ],
                    ),
            ),
            const SizedBox(height: 12),

            OutlinedButton.icon(
              onPressed: healthState.checking
                  ? null
                  : () => ref.read(systemHealthProvider.notifier).checkAll(),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(double.infinity, 50),
                backgroundColor: AppColors.cardIvory,
                foregroundColor: AppColors.deepInk,
                side: const BorderSide(color: AppColors.borderStrong, width: 1.5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
              icon: healthState.checking
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: AppColors.cobaltBlue,
                      ),
                    )
                  : const Icon(Icons.refresh_rounded, size: 19),
              label: Text(
                healthState.checking
                    ? AppStrings.systemRecheckingBtn
                    : AppStrings.systemRecheckBtn,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(height: 20),

            // API Address Switcher (127.0.0.1 USB reverse vs 10.0.2.2 Emulator)
            const Text(
              AppStrings.systemApiUrlHeading,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.6,
                color: AppColors.textMuted,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.cardIvory,
                borderRadius: BorderRadius.circular(AppRadii.lg),
                border: Border.all(
                  color: AppColors.cobaltBlue.withValues(alpha: 0.16),
                  width: 1.5,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Đang kết nối: ${configState.config.apiBaseUrl}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppColors.deepInk,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _EndpointChip(
                          title: '127.0.0.1:5000',
                          subtitle: 'USB adb reverse',
                          selected: configState.config.isUsbReverseUrl,
                          onTap: () => _switchBaseUrl(AppConfig.usbReverseUrl),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _EndpointChip(
                          title: '10.0.2.2:5000',
                          subtitle: 'Máy ảo Emulator',
                          selected: configState.config.isEmulatorUrl,
                          onTap: () => _switchBaseUrl(AppConfig.emulatorUrl),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            if (showAccount) ...[
              const SizedBox(height: 20),
              const Text(
                AppStrings.systemDemoHeading,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.6,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.cardIvory,
                  borderRadius: BorderRadius.circular(AppRadii.lg),
                  border: Border.all(
                    color: AppColors.cobaltBlue.withValues(alpha: 0.16),
                    width: 1.5,
                  ),
                ),
                child: Row(
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppStrings.systemDemoSwitchTitle,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.deepInk,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            AppStrings.systemDemoSwitchSub,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Switch(
                      value: configState.config.demoMode,
                      activeThumbColor: AppColors.warmIvory,
                      activeTrackColor: AppColors.cobaltBlue,
                      onChanged: _handleDemoSwitchChanged,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              if (snap?.serverDemoMode == true)
                OutlinedButton.icon(
                  onPressed: healthState.resetting ? null : _startTwoStepReset,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 50),
                    backgroundColor: AppColors.errorSurface,
                    foregroundColor: AppColors.errorText,
                    side: const BorderSide(
                      color: AppColors.errorBorder,
                      width: 1.5,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                  ),
                  icon: healthState.resetting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: AppColors.errorText,
                          ),
                        )
                      : const Icon(Icons.restore_rounded, size: 20),
                  label: Text(
                    healthState.resetting
                        ? 'Đang khôi phục dữ liệu mẫu...'
                        : AppStrings.systemResetBtn,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: snap?.serverDemoMode == false
                        ? AppColors.warningSurface
                        : AppColors.cardIvory,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: snap?.serverDemoMode == false
                          ? AppColors.warningBorder
                          : AppColors.cobaltBlue.withValues(alpha: 0.16),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        snap?.serverDemoMode == false
                            ? Icons.lock_outline_rounded
                            : Icons.info_outline_rounded,
                        size: 18,
                        color: snap?.serverDemoMode == false
                            ? AppColors.warningSolid
                            : AppColors.textMuted,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          snap?.serverDemoMode == false
                              ? 'Chưa thể khôi phục dữ liệu mẫu vì máy chủ đang tắt Chế độ trình diễn (Demo:Enabled = false). Hãy bật trên máy chủ rồi bấm Kiểm tra lại.'
                              : 'Chưa xác nhận được trạng thái Chế độ trình diễn từ máy chủ. Hãy kết nối API và bấm Kiểm tra lại.',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: snap?.serverDemoMode == false
                                ? AppColors.warningText
                                : AppColors.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              const SizedBox(height: 20),
              const Text(
                AppStrings.systemAccountHeading,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.6,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.cardIvory,
                  borderRadius: BorderRadius.circular(AppRadii.lg),
                  border: Border.all(
                    color: AppColors.cobaltBlue.withValues(alpha: 0.16),
                    width: 1.5,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                authState.user!.fullName,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.deepInk,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${authState.user!.phone} · Khách hàng',
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: AppColors.textMuted,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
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
                            'JWT 7 ngày',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.deepInk,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    OutlinedButton.icon(
                      onPressed: _confirmLogout,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(double.infinity, 48),
                        backgroundColor: AppColors.warmIvory,
                        foregroundColor: AppColors.deepInk,
                        side: const BorderSide(
                          color: AppColors.borderStrong,
                          width: 1.5,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.logout_rounded, size: 19),
                      label: const Text(
                        AppStrings.systemLogoutBtn,
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ResetPinConfirmDialog extends StatefulWidget {
  const _ResetPinConfirmDialog();

  @override
  State<_ResetPinConfirmDialog> createState() => _ResetPinConfirmDialogState();
}

class _ResetPinConfirmDialogState extends State<_ResetPinConfirmDialog> {
  final TextEditingController _pinController = TextEditingController();
  String? _pinError;

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(
        AppStrings.systemResetStep2Title,
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: AppColors.errorText,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            AppStrings.systemResetStep2Body,
            style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _pinController,
            keyboardType: TextInputType.number,
            obscureText: true,
            maxLength: 16,
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'Mã PIN trình diễn máy chủ',
              hintText: 'Nhập mã PIN để xác nhận khôi phục',
              counterText: '',
              errorText: _pinError,
              filled: true,
              fillColor: AppColors.elevatedWhite,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ],
      ),
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(null),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(80, 48),
            foregroundColor: AppColors.deepInk,
          ),
          child: const Text(AppStrings.btnCancel),
        ),
        FilledButton(
          onPressed: () {
            final pin = _pinController.text.trim();
            if (pin.isEmpty) {
              setState(() {
                _pinError = 'Vui lòng nhập mã PIN trình diễn của máy chủ.';
              });
              return;
            }
            Navigator.of(context).pop(pin);
          },
          style: FilledButton.styleFrom(
            minimumSize: const Size(120, 48),
            backgroundColor: AppColors.errorSolid,
            foregroundColor: Colors.white,
          ),
          child: const Text(AppStrings.systemResetStep2Confirm),
        ),
      ],
    );
  }
}

class _HealthRow extends StatelessWidget {
  const _HealthRow({required this.row});

  final HealthLightStatus row;

  @override
  Widget build(BuildContext context) {
    final bg = row.ok ? AppColors.successSurface : AppColors.errorSurface;
    final fg = row.ok ? AppColors.successSolid : AppColors.errorSolid;
    final border = row.ok ? AppColors.successBorder : AppColors.errorBorder;
    final textCol = row.ok ? AppColors.successText : AppColors.errorText;

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 62),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: bg,
                shape: BoxShape.circle,
                border: Border.all(color: border, width: 1.5),
              ),
              child: Icon(
                row.ok ? Icons.check_rounded : Icons.close_rounded,
                size: 18,
                color: fg,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    row.title,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.deepInk,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    row.detail,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: textCol,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: border),
              ),
              child: Text(
                row.ok ? 'Xanh' : 'Đỏ',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: textCol,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EndpointChip extends StatelessWidget {
  const _EndpointChip({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.cobaltBlue : AppColors.warmIvory,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? AppColors.cobaltBlue : AppColors.borderStrong,
          width: 1.5,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 54),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: selected ? AppColors.warmIvory : AppColors.deepInk,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: selected
                      ? AppColors.warmIvory.withValues(alpha: 0.88)
                      : AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
