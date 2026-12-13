import 'package:material_ui/material_ui.dart';
import '../../core/app_theme.dart';

/// Styled input field on the Cobalt Blue form surface with Coral focus glow,
/// optional password visibility eye button (>= 48x48dp), and high-contrast error pill.
class CobaltFormField extends StatefulWidget {
  const CobaltFormField({
    super.key,
    required this.label,
    required this.hint,
    required this.controller,
    required this.icon,
    this.focusNode,
    this.keyboardType,
    this.maxLength,
    this.obscureText = false,
    this.showEyeToggle = false,
    this.onToggleObscure,
    this.errorText,
    this.textInputAction = TextInputAction.next,
    this.onChanged,
    this.onSubmitted,
    this.autofillHints,
    this.enabled = true,
  });

  final String label;
  final String hint;
  final TextEditingController controller;
  final IconData icon;
  final FocusNode? focusNode;
  final TextInputType? keyboardType;
  final int? maxLength;
  final bool obscureText;
  final bool showEyeToggle;
  final VoidCallback? onToggleObscure;
  final String? errorText;
  final TextInputAction textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final Iterable<String>? autofillHints;
  final bool enabled;

  @override
  State<CobaltFormField> createState() => _CobaltFormFieldState();
}

class _CobaltFormFieldState extends State<CobaltFormField> {
  late FocusNode _internalFocusNode;
  bool _focused = false;

  FocusNode get _effectiveFocus => widget.focusNode ?? _internalFocusNode;

  @override
  void initState() {
    super.initState();
    _internalFocusNode = FocusNode();
    _effectiveFocus.addListener(_onFocusChange);
  }

  @override
  void didUpdateWidget(CobaltFormField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      (oldWidget.focusNode ?? _internalFocusNode).removeListener(_onFocusChange);
      _effectiveFocus.addListener(_onFocusChange);
    }
  }

  void _onFocusChange() {
    if (mounted) {
      setState(() => _focused = _effectiveFocus.hasFocus);
    }
  }

  @override
  void dispose() {
    _effectiveFocus.removeListener(_onFocusChange);
    _internalFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasError = widget.errorText != null && widget.errorText!.isNotEmpty;
    final borderColor = hasError
        ? AppColors.errorBorder
        : (_focused
            ? AppColors.coral
            : AppColors.warmIvory.withValues(alpha: 0.36));
    final fillColor = hasError
        ? AppColors.errorSolid.withValues(alpha: 0.28)
        : (_focused
            ? AppColors.warmIvory.withValues(alpha: 0.18)
            : AppColors.warmIvory.withValues(alpha: 0.11));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
            color: AppColors.warmIvory,
          ),
        ),
        const SizedBox(height: 6),
        AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          constraints: const BoxConstraints(minHeight: 52),
          decoration: BoxDecoration(
            color: fillColor,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: borderColor, width: 1.5),
            boxShadow: _focused
                ? [
                    BoxShadow(
                      color: AppColors.coral.withValues(alpha: 0.32),
                      blurRadius: 0,
                      spreadRadius: 3,
                    ),
                  ]
                : null,
          ),
          padding: const EdgeInsets.only(left: 13, right: 6),
          child: Row(
            children: [
              Icon(widget.icon, size: 19, color: AppColors.warmIvory),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: widget.controller,
                  focusNode: _effectiveFocus,
                  enabled: widget.enabled,
                  keyboardType: widget.keyboardType,
                  maxLength: widget.maxLength,
                  obscureText: widget.obscureText,
                  textInputAction: widget.textInputAction,
                  autofillHints: widget.autofillHints,
                  onChanged: widget.onChanged,
                  onSubmitted: widget.onSubmitted,
                  cursorColor: AppColors.coral,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                    color: AppColors.warmIvory,
                  ),
                  decoration: InputDecoration(
                    hintText: widget.hint,
                    hintStyle: TextStyle(
                      fontSize: 14,
                      color: AppColors.warmIvory.withValues(alpha: 0.68),
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    counterText: '',
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
              if (widget.showEyeToggle)
                Semantics(
                  button: true,
                  label: widget.obscureText ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                  child: IconButton(
                    onPressed: widget.onToggleObscure,
                    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                    icon: Icon(
                      widget.obscureText
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      color: AppColors.warmIvory,
                      size: 20,
                    ),
                    tooltip: widget.obscureText ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                  ),
                ),
            ],
          ),
        ),
        if (hasError) ...[
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.errorSurface,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  size: 16,
                  color: AppColors.errorText,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    widget.errorText!,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.errorText,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
