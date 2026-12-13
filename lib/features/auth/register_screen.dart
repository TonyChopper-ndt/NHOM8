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

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final Sculptural3DController _artController = Sculptural3DController();
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _phoneCtrl = TextEditingController();
  final TextEditingController _passwordCtrl = TextEditingController();
  final TextEditingController _confirmCtrl = TextEditingController();

  final FocusNode _nameFocus = FocusNode();
  final FocusNode _phoneFocus = FocusNode();
  final FocusNode _passwordFocus = FocusNode();
  final FocusNode _confirmFocus = FocusNode();

  bool _obscurePassword = true;
  bool _loading = false;
  String? _nameError;
  String? _phoneError;
  String? _passwordError;
  String? _confirmError;
  String? _apiError;
  bool _duplicatePhone = false;
  bool _apiNetworkError = false;

  @override
  void initState() {
    super.initState();
    _bindFocusTilt(_nameFocus, 0.15);
    _bindFocusTilt(_phoneFocus, 0.35);
    _bindFocusTilt(_passwordFocus, 0.55);
    _bindFocusTilt(_confirmFocus, 0.75);
  }

  void _bindFocusTilt(FocusNode node, double targetRx) {
    node.addListener(() {
      if (node.hasFocus) {
        _artController.reactToFocus(targetRx: targetRx, deltaRy: 0.25);
      }
    });
  }

  @override
  void dispose() {
    _artController.dispose();
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    _nameFocus.dispose();
    _phoneFocus.dispose();
    _passwordFocus.dispose();
    _confirmFocus.dispose();
    super.dispose();
  }

  double get _progressValue {
    var done = 0;
    if (AppValidators.isValidFullName(_nameCtrl.text)) done++;
    if (AppValidators.isValidPhone(_phoneCtrl.text)) done++;
    if (AppValidators.isValidPassword(_passwordCtrl.text)) done++;
    if (AppValidators.validateConfirmPassword(
          _passwordCtrl.text,
          _confirmCtrl.text,
        ) ==
        null) {
      done++;
    }
    return done * 0.25;
  }

  Future<void> _submit() async {
    if (_loading) return;

    final nameErr = AppValidators.validateFullName(_nameCtrl.text);
    final phoneErr = AppValidators.validatePhone(_phoneCtrl.text);
    final pwErr = AppValidators.validatePassword(_passwordCtrl.text);
    final cfErr = AppValidators.validateConfirmPassword(
      _passwordCtrl.text,
      _confirmCtrl.text,
    );

    setState(() {
      _nameError = nameErr;
      _phoneError = phoneErr;
      _passwordError = pwErr;
      _confirmError = cfErr;
      _apiError = null;
      _duplicatePhone = false;
      _apiNetworkError = false;
    });

    if (nameErr != null || phoneErr != null || pwErr != null || cfErr != null) {
      return;
    }

    _artController.reactSubmitSpin();
    setState(() => _loading = true);

    try {
      final res = await ref.read(authRepositoryProvider).register(
            fullName: _nameCtrl.text,
            phone: _phoneCtrl.text,
            password: _passwordCtrl.text,
          );
      if (!mounted) return;
      ref.read(authProvider.notifier).completeAuth(res);
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _apiError = e.message;
        _duplicatePhone = e.statusCode == 409 || e.code == 'PHONE_ALREADY_EXISTS';
        _apiNetworkError = e.isNetworkError;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Compact Warm Ivory 3D Hero (NO Motion/System top corner buttons)
                    SizedBox(
                      height: 212,
                      child: Sculptural3DArt(
                        controller: _artController,
                        editionLabel: 'SCULPTURE / 002',
                        topOverlay: Row(
                          children: [
                            IconButton(
                              onPressed: () => Navigator.of(context).pop(),
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                              tooltip: 'Quay lại Đăng nhập',
                              icon: const Icon(
                                Icons.arrow_back_rounded,
                                color: AppColors.deepInk,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const KineticLogo(compact: true),
                          ],
                        ),
                        bottomLeftOverlay: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              AppStrings.regHeroTagline,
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
                                  fontSize: 27,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -1.4,
                                  height: 0.98,
                                  color: AppColors.cobaltBlue,
                                ),
                                children: [
                                  TextSpan(text: '${AppStrings.regHeroTop}\n'),
                                  TextSpan(
                                    text: AppStrings.regHeroAccent,
                                    style: TextStyle(color: AppColors.coral),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // Cobalt Form Zone
                    Container(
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
                        20 + MediaQuery.paddingOf(context).bottom,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            AppStrings.regTitle,
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.7,
                              color: AppColors.warmIvory,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            AppStrings.regSub,
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.warmIvory.withValues(alpha: 0.9),
                            ),
                          ),
                          const SizedBox(height: 14),

                          if (_apiError != null) ...[
                            if (_duplicatePhone)
                              Container(
                                padding: const EdgeInsets.all(13),
                                decoration: BoxDecoration(
                                  color: AppColors.errorSurface,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: AppColors.errorBorder,
                                    width: 1.5,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _apiError!,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.errorText,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    OutlinedButton(
                                      onPressed: () => Navigator.of(context)
                                          .pop(_phoneCtrl.text.trim()),
                                      style: OutlinedButton.styleFrom(
                                        minimumSize: const Size(48, 48),
                                        backgroundColor: AppColors.warmIvory,
                                        foregroundColor: AppColors.deepInk,
                                        side: const BorderSide(
                                          color: AppColors.borderStrong,
                                        ),
                                      ),
                                      child: Text(
                                        'Đăng nhập bằng số ${_phoneCtrl.text.trim()}',
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            else
                              NetworkErrorBanner(
                                message: _apiError!,
                                onRetry: _apiNetworkError ? _submit : null,
                                onOpenSystem: _apiNetworkError
                                    ? () => Navigator.of(context).push<void>(
                                          MaterialPageRoute<void>(
                                            builder: (_) => const SystemScreen(
                                              fromUnauthenticated: true,
                                            ),
                                          ),
                                        )
                                    : null,
                              ),
                            const SizedBox(height: 12),
                          ],

                          CobaltFormField(
                            label: AppStrings.fullNameLabel,
                            hint: AppStrings.fullNameHint,
                            controller: _nameCtrl,
                            focusNode: _nameFocus,
                            icon: Icons.person_outline_rounded,
                            maxLength: 60,
                            enabled: !_loading,
                            errorText: _nameError,
                            onChanged: (_) => setState(() {
                              _nameError = null;
                              _apiError = null;
                            }),
                          ),
                          const SizedBox(height: 12),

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
                            onChanged: (_) => setState(() {
                              _phoneError = null;
                              _apiError = null;
                              _duplicatePhone = false;
                            }),
                          ),
                          const SizedBox(height: 12),

                          CobaltFormField(
                            label: AppStrings.regPasswordLabel,
                            hint: AppStrings.passwordHint,
                            controller: _passwordCtrl,
                            focusNode: _passwordFocus,
                            icon: Icons.lock_outline_rounded,
                            maxLength: 50,
                            obscureText: _obscurePassword,
                            showEyeToggle: true,
                            enabled: !_loading,
                            errorText: _passwordError,
                            onToggleObscure: () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                            onChanged: (_) => setState(() {
                              _passwordError = null;
                              _apiError = null;
                            }),
                          ),
                          const SizedBox(height: 12),

                          CobaltFormField(
                            label: AppStrings.confirmPasswordLabel,
                            hint: AppStrings.confirmPasswordHint,
                            controller: _confirmCtrl,
                            focusNode: _confirmFocus,
                            icon: Icons.check_circle_outline_rounded,
                            maxLength: 50,
                            obscureText: _obscurePassword,
                            showEyeToggle: true,
                            enabled: !_loading,
                            errorText: _confirmError,
                            textInputAction: TextInputAction.done,
                            onToggleObscure: () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                            onChanged: (_) => setState(() {
                              _confirmError = null;
                              _apiError = null;
                            }),
                            onSubmitted: (_) => _submit(),
                          ),
                          const SizedBox(height: 10),

                          Text(
                            AppStrings.regPrivacyNote,
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.warmIvory.withValues(alpha: 0.84),
                            ),
                          ),
                          const SizedBox(height: 14),

                          CoralArrowCtaButton(
                            label: _loading
                                ? AppStrings.regLoadingBtn
                                : AppStrings.regBtn,
                            loading: _loading,
                            ready: progress >= 0.99,
                            onPressed: _submit,
                          ),
                          const SizedBox(height: 10),

                          Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                AppStrings.alreadyHaveAccount,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  color: AppColors.warmIvory.withValues(alpha: 0.92),
                                ),
                              ),
                              TextButton(
                                onPressed: _loading
                                    ? null
                                    : () => Navigator.of(context).pop(),
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(48, 48),
                                  foregroundColor: AppColors.warmIvory,
                                ),
                                child: const Text(
                                  AppStrings.loginNow,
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
                          const SizedBox(height: 10),

                          ClipRRect(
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
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
