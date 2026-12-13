import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api_exception.dart';
import '../../core/app_strings.dart';
import '../../core/app_theme.dart';
import '../../core/validators.dart';
import '../../providers/app_providers.dart';
import '../../shared/widgets/cobalt_form_field.dart';
import '../../shared/widgets/coral_arrow_cta_button.dart';
import '../../shared/widgets/kinetic_logo.dart';
import '../../shared/widgets/network_error_banner.dart';
import '../../shared/widgets/sculptural_3d_art.dart';
import '../system/system_screen.dart';
import 'register_screen.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({
    super.key,
    this.initialPhone,
  });

  final String? initialPhone;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final Sculptural3DController _artController = Sculptural3DController();
  final TextEditingController _phoneCtrl = TextEditingController();
  final TextEditingController _passwordCtrl = TextEditingController();
  final FocusNode _phoneFocus = FocusNode();
  final FocusNode _passwordFocus = FocusNode();

  bool _obscurePassword = true;
  bool _loading = false;
  String? _phoneError;
  String? _passwordError;
  String? _apiError;
  bool _apiNetworkError = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialPhone != null && widget.initialPhone!.isNotEmpty) {
      _phoneCtrl.text = widget.initialPhone!;
    }
    _phoneFocus.addListener(() {
      if (_phoneFocus.hasFocus) {
        _artController.reactToFocus(targetRx: 0.1, deltaRy: 0.3);
      }
    });
    _passwordFocus.addListener(() {
      if (_passwordFocus.hasFocus) {
        _artController.reactToFocus(targetRx: 0.75, deltaRy: -0.3);
      }
    });
  }

  @override
  void dispose() {
    _artController.dispose();
    _phoneCtrl.dispose();
    _passwordCtrl.dispose();
    _phoneFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  double get _progressValue {
    final pOk = AppValidators.isValidPhone(_phoneCtrl.text);
    final pwOk = AppValidators.isValidPassword(_passwordCtrl.text);
    if (pOk && pwOk) return 1.0;
    if (pOk || pwOk) return 0.5;
    return 0.0;
  }

  bool get _formReady =>
      AppValidators.isValidPhone(_phoneCtrl.text) &&
      AppValidators.isValidPassword(_passwordCtrl.text);

  void _fillDemoAccount() {
    if (_loading) return;
    _phoneCtrl.text = '0912345678';
    _passwordCtrl.text = 'Salon@2026';
    setState(() {
      _phoneError = null;
      _passwordError = null;
      _apiError = null;
      _apiNetworkError = false;
    });
    _artController.reactQuickFill();
  }

  Future<void> _submit() async {
    if (_loading) return;
    ref.read(authProvider.notifier).clearBanner();

    final phoneErr = AppValidators.validatePhone(_phoneCtrl.text);
    final pwErr = AppValidators.validatePassword(_passwordCtrl.text);

    setState(() {
      _phoneError = phoneErr;
      _passwordError = pwErr;
      _apiError = null;
      _apiNetworkError = false;
    });

    if (phoneErr != null || pwErr != null) {
      return;
    }

    _artController.reactSubmitSpin();
    setState(() => _loading = true);

    try {
      final res = await ref.read(authRepositoryProvider).login(
            phone: _phoneCtrl.text,
            password: _passwordCtrl.text,
          );
      if (!mounted) return;
      ref.read(authProvider.notifier).completeAuth(res);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _apiError = e.message;
        _apiNetworkError = e.isNetworkError;
      });
    }
  }

  void _openForgotPasswordDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          AppStrings.forgotPassword,
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        content: const Text(
          AppStrings.forgotPwBody,
          style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              foregroundColor: AppColors.deepInk,
            ),
            child: const Text(AppStrings.btnUnderstood),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              _openRegister();
            },
            style: FilledButton.styleFrom(
              minimumSize: const Size(48, 48),
              backgroundColor: AppColors.cobaltBlue,
              foregroundColor: AppColors.warmIvory,
            ),
            child: const Text(AppStrings.registerNew),
          ),
        ],
      ),
    );
  }

  Future<void> _openRegister() async {
    final prefillPhone = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(builder: (_) => const RegisterScreen()),
    );
    if (prefillPhone != null && prefillPhone.isNotEmpty && mounted) {
      _phoneCtrl.text = prefillPhone;
      setState(() {
        _phoneError = null;
        _apiError = null;
      });
    }
  }

  void _openSystemDiagnostics() {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const SystemScreen(fromUnauthenticated: true),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authBanner = ref.watch(authProvider.select((s) => s.bannerMessage));
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    final progress = _progressValue;

    return Scaffold(
      backgroundColor: AppColors.cobaltBlue,
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Top Warm Ivory Sculptural 3D Hero (NO top corner Motion/System buttons)
                      SizedBox(
                        height: 274,
                        child: Sculptural3DArt(
                          controller: _artController,
                          editionLabel: 'SCULPTURE / 001',
                          showDragHint: true,
                          topOverlay: const Row(
                            children: [
                              KineticLogo(),
                            ],
                          ),
                          bottomLeftOverlay: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                AppStrings.heroTagline,
                                style: TextStyle(
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.3,
                                  color: AppColors.deepInk,
                                ),
                              ),
                              const SizedBox(height: 2),
                              RichText(
                                text: const TextSpan(
                                  style: TextStyle(
                                    fontSize: 31,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: -1.6,
                                    height: 0.98,
                                    color: AppColors.cobaltBlue,
                                  ),
                                  children: [
                                    TextSpan(text: '${AppStrings.heroHeadlineTop}\n'),
                                    TextSpan(
                                      text: AppStrings.heroHeadlineAccent,
                                      style: TextStyle(color: AppColors.coral),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // Cobalt Blue Form Zone
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppColors.cobaltBlue,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(30),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.deepInk.withValues(alpha: 0.18),
                                blurRadius: 28,
                                offset: const Offset(0, -10),
                              ),
                            ],
                          ),
                          padding: EdgeInsets.fromLTRB(
                            20,
                            20,
                            20,
                            18 + MediaQuery.paddingOf(context).bottom,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                AppStrings.loginHeading,
                                style: TextStyle(
                                  fontSize: 25,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.9,
                                  color: AppColors.warmIvory,
                                  height: 1.12,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                AppStrings.loginSub,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: AppColors.warmIvory.withValues(alpha: 0.88),
                                ),
                              ),
                              const SizedBox(height: 14),

                              if (authBanner != null) ...[
                                NetworkErrorBanner(message: authBanner),
                                const SizedBox(height: 12),
                              ],

                              if (_apiError != null) ...[
                                NetworkErrorBanner(
                                  message: _apiError!,
                                  onRetry: _apiNetworkError ? _submit : null,
                                  onOpenSystem: _apiNetworkError
                                      ? _openSystemDiagnostics
                                      : null,
                                ),
                                const SizedBox(height: 12),
                              ],

                              // Quick-fill demo account bar
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.deepInk.withValues(alpha: 0.34),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: AppColors.warmIvory.withValues(alpha: 0.42),
                                  ),
                                ),
                                child: Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    const Text(
                                      AppStrings.quickDemoLabel,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.warmIvory,
                                      ),
                                    ),
                                    OutlinedButton(
                                      onPressed: _loading ? null : _fillDemoAccount,
                                      style: OutlinedButton.styleFrom(
                                        minimumSize: const Size(48, 48),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 8,
                                        ),
                                        backgroundColor: AppColors.warmIvory
                                            .withValues(alpha: 0.14),
                                        foregroundColor: AppColors.warmIvory,
                                        side: BorderSide(
                                          color: AppColors.warmIvory
                                              .withValues(alpha: 0.62),
                                        ),
                                        shape: const StadiumBorder(),
                                      ),
                                      child: const Text(
                                        AppStrings.quickDemoBtn,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),

                              CobaltFormField(
                                label: AppStrings.phoneLabel,
                                hint: AppStrings.phoneHint,
                                controller: _phoneCtrl,
                                focusNode: _phoneFocus,
                                icon: Icons.phone_android_rounded,
                                keyboardType: TextInputType.phone,
                                maxLength: 10,
                                enabled: !_loading,
                                errorText: _phoneError,
                                autofillHints: const [AutofillHints.telephoneNumber],
                                onChanged: (_) => setState(() {
                                  _phoneError = null;
                                  _apiError = null;
                                }),
                              ),
                              const SizedBox(height: 12),

                              CobaltFormField(
                                label: AppStrings.passwordLabel,
                                hint: AppStrings.passwordHint,
                                controller: _passwordCtrl,
                                focusNode: _passwordFocus,
                                icon: Icons.lock_outline_rounded,
                                maxLength: 50,
                                obscureText: _obscurePassword,
                                showEyeToggle: true,
                                enabled: !_loading,
                                errorText: _passwordError,
                                textInputAction: TextInputAction.done,
                                autofillHints: const [AutofillHints.password],
                                onToggleObscure: () => setState(
                                  () => _obscurePassword = !_obscurePassword,
                                ),
                                onChanged: (_) => setState(() {
                                  _passwordError = null;
                                  _apiError = null;
                                }),
                                onSubmitted: (_) => _submit(),
                              ),

                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed:
                                      _loading ? null : _openForgotPasswordDialog,
                                  style: TextButton.styleFrom(
                                    minimumSize: const Size(48, 48),
                                    foregroundColor: AppColors.warmIvory,
                                  ),
                                  child: const Text(
                                    AppStrings.forgotPassword,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      decoration: TextDecoration.underline,
                                      decorationColor: AppColors.warmIvory,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),

                              CoralArrowCtaButton(
                                label: _loading
                                    ? AppStrings.loginLoadingBtn
                                    : AppStrings.loginBtn,
                                loading: _loading,
                                ready: _formReady,
                                onPressed: _submit,
                              ),
                              const SizedBox(height: 12),

                              Wrap(
                                alignment: WrapAlignment.center,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    AppStrings.noAccountYet,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      color:
                                          AppColors.warmIvory.withValues(alpha: 0.92),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: _loading ? null : _openRegister,
                                    style: TextButton.styleFrom(
                                      minimumSize: const Size(48, 48),
                                      foregroundColor: AppColors.warmIvory,
                                    ),
                                    child: const Text(
                                      AppStrings.registerNow,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800,
                                        decoration: TextDecoration.underline,
                                        decorationColor: AppColors.warmIvory,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const Spacer(),
                              const SizedBox(height: 8),

                              // Animated input progress bar
                              Semantics(
                                label:
                                    'Tiến độ nhập thông tin ${(progress * 100).round()} phần trăm',
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(999),
                                  child: Container(
                                    height: 4,
                                    color: AppColors.warmIvory.withValues(alpha: 0.22),
                                    alignment: Alignment.centerLeft,
                                    child: AnimatedFractionallySizedBox(
                                      duration: disableAnim
                                          ? Duration.zero
                                          : const Duration(milliseconds: 420),
                                      curve: Curves.easeOutCubic,
                                      widthFactor: progress,
                                      child: Container(
                                        decoration: BoxDecoration(
                                          color: AppColors.coral,
                                          borderRadius: BorderRadius.circular(999),
                                        ),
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
          },
        ),
      ),
    );
  }
}
