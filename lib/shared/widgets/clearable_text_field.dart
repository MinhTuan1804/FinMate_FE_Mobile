import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:finmate/core/theme/glass/glass_colors.dart';

/// Dùng thay cho [TextField]/[TextFormField] để ô nhập có nút "x" ở cuối: bấm một lần xóa hết chữ.
/// Chỉ hiện khi ô đang được chọn và có chữ; không hiện ở ô mật khẩu (đã có nút hiện/ẩn), ô nhiều dòng,
/// ô chỉ đọc/bị tắt, hoặc ô đã tự đặt `suffixIcon`/`suffix`.
mixin _ClearableState<T extends StatefulWidget> on State<T> {
  TextEditingController? _ownController;
  FocusNode? _ownFocus;

  TextEditingController? get givenController;
  FocusNode? get givenFocus;
  InputDecoration? get givenDecoration;
  ValueChanged<String>? get givenOnChanged;
  bool get clearAllowed;

  TextEditingController get controller => givenController ?? (_ownController ??= TextEditingController());
  FocusNode get focus => givenFocus ?? (_ownFocus ??= FocusNode());

  @override
  void dispose() {
    _ownController?.dispose();
    _ownFocus?.dispose();
    super.dispose();
  }

  void _clear() {
    controller.clear();
    givenOnChanged?.call('');
    focus.requestFocus();
  }

  /// Bọc phần dựng ô nhập: dựng lại khi chữ hoặc tiêu điểm đổi để nút "x" hiện/ẩn đúng lúc.
  Widget buildClearable(Widget Function(InputDecoration decoration) build) {
    final base = givenDecoration ?? const InputDecoration();
    if (!clearAllowed || base.suffixIcon != null || base.suffix != null) return build(base);
    return ListenableBuilder(
      listenable: Listenable.merge([controller, focus]),
      builder: (context, _) {
        final show = focus.hasFocus && controller.text.isNotEmpty;
        return build(base.copyWith(
          suffixIcon: show
              ? Semantics(
                  button: true,
                  label: 'Xóa nội dung',
                  // GestureDetector thay cho IconButton: bấm "x" không cướp tiêu điểm khỏi ô đang nhập.
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _clear,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      child: Icon(LucideIcons.x, size: 18, color: GlassColors.textMuted),
                    ),
                  ),
                )
              : null,
        ));
      },
    );
  }
}

class ClearableTextField extends StatefulWidget {
  const ClearableTextField({
    super.key,
    this.controller,
    this.focusNode,
    this.decoration,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.style,
    this.textAlign = TextAlign.start,
    this.autofocus = false,
    this.readOnly = false,
    this.obscureText = false,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.onChanged,
    this.onSubmitted,
    this.onEditingComplete,
    this.onTap,
    this.enabled,
    this.inputFormatters,
    this.autofillHints,
    this.autocorrect = true,
    this.enableSuggestions = true,
    this.cursorColor,
    this.scrollPadding = const EdgeInsets.all(20),
    this.onTapOutside,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final InputDecoration? decoration;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final TextStyle? style;
  final TextAlign textAlign;
  final bool autofocus;
  final bool readOnly;
  final bool obscureText;
  final int? maxLines;
  final int? minLines;
  final int? maxLength;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onEditingComplete;
  final GestureTapCallback? onTap;
  final bool? enabled;
  final List<TextInputFormatter>? inputFormatters;
  final Iterable<String>? autofillHints;
  final bool autocorrect;
  final bool enableSuggestions;
  final Color? cursorColor;
  final EdgeInsets scrollPadding;
  final TapRegionCallback? onTapOutside;

  @override
  State<ClearableTextField> createState() => _ClearableTextFieldState();
}

class _ClearableTextFieldState extends State<ClearableTextField> with _ClearableState<ClearableTextField> {
  @override
  TextEditingController? get givenController => widget.controller;
  @override
  FocusNode? get givenFocus => widget.focusNode;
  @override
  InputDecoration? get givenDecoration => widget.decoration;
  @override
  ValueChanged<String>? get givenOnChanged => widget.onChanged;
  @override
  bool get clearAllowed => !widget.obscureText && !widget.readOnly && widget.enabled != false && widget.maxLines == 1;

  @override
  Widget build(BuildContext context) => buildClearable((decoration) => TextField(
        controller: controller,
        focusNode: focus,
        decoration: decoration,
        keyboardType: widget.keyboardType,
        textInputAction: widget.textInputAction,
        textCapitalization: widget.textCapitalization,
        style: widget.style,
        textAlign: widget.textAlign,
        autofocus: widget.autofocus,
        readOnly: widget.readOnly,
        obscureText: widget.obscureText,
        maxLines: widget.maxLines,
        minLines: widget.minLines,
        maxLength: widget.maxLength,
        onChanged: widget.onChanged,
        onSubmitted: widget.onSubmitted,
        onEditingComplete: widget.onEditingComplete,
        onTap: widget.onTap,
        enabled: widget.enabled,
        inputFormatters: widget.inputFormatters,
        autofillHints: widget.autofillHints,
        autocorrect: widget.autocorrect,
        enableSuggestions: widget.enableSuggestions,
        cursorColor: widget.cursorColor,
        scrollPadding: widget.scrollPadding,
        onTapOutside: widget.onTapOutside,
      ));
}

class ClearableTextFormField extends StatefulWidget {
  const ClearableTextFormField({
    super.key,
    this.controller,
    this.initialValue,
    this.focusNode,
    this.decoration,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.style,
    this.textAlign = TextAlign.start,
    this.autofocus = false,
    this.readOnly = false,
    this.obscureText = false,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.onChanged,
    this.onFieldSubmitted,
    this.onEditingComplete,
    this.onTap,
    this.enabled,
    this.inputFormatters,
    this.validator,
    this.autovalidateMode,
    this.autofillHints,
    this.onSaved,
  });

  final TextEditingController? controller;
  final String? initialValue;
  final FocusNode? focusNode;
  final InputDecoration? decoration;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final TextStyle? style;
  final TextAlign textAlign;
  final bool autofocus;
  final bool readOnly;
  final bool obscureText;
  final int? maxLines;
  final int? minLines;
  final int? maxLength;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onFieldSubmitted;
  final VoidCallback? onEditingComplete;
  final GestureTapCallback? onTap;
  final bool? enabled;
  final List<TextInputFormatter>? inputFormatters;
  final FormFieldValidator<String>? validator;
  final AutovalidateMode? autovalidateMode;
  final Iterable<String>? autofillHints;
  final FormFieldSetter<String>? onSaved;

  @override
  State<ClearableTextFormField> createState() => _ClearableTextFormFieldState();
}

class _ClearableTextFormFieldState extends State<ClearableTextFormField> with _ClearableState<ClearableTextFormField> {
  @override
  TextEditingController? get givenController => widget.controller;
  @override
  FocusNode? get givenFocus => widget.focusNode;
  @override
  InputDecoration? get givenDecoration => widget.decoration;
  @override
  ValueChanged<String>? get givenOnChanged => widget.onChanged;
  @override
  bool get clearAllowed => !widget.obscureText && !widget.readOnly && widget.enabled != false && widget.maxLines == 1;

  @override
  void initState() {
    super.initState();
    // Không có controller riêng: ô cần controller để xóa được, nên bê giá trị ban đầu sang controller tự tạo.
    if (widget.controller == null && widget.initialValue != null) controller.text = widget.initialValue!;
  }

  @override
  Widget build(BuildContext context) => buildClearable((decoration) => TextFormField(
        controller: controller,
        focusNode: focus,
        decoration: decoration,
        keyboardType: widget.keyboardType,
        textInputAction: widget.textInputAction,
        textCapitalization: widget.textCapitalization,
        style: widget.style,
        textAlign: widget.textAlign,
        autofocus: widget.autofocus,
        readOnly: widget.readOnly,
        obscureText: widget.obscureText,
        maxLines: widget.maxLines,
        minLines: widget.minLines,
        maxLength: widget.maxLength,
        onChanged: widget.onChanged,
        onFieldSubmitted: widget.onFieldSubmitted,
        onEditingComplete: widget.onEditingComplete,
        onTap: widget.onTap,
        enabled: widget.enabled,
        inputFormatters: widget.inputFormatters,
        validator: widget.validator,
        autovalidateMode: widget.autovalidateMode,
        autofillHints: widget.autofillHints,
        onSaved: widget.onSaved,
      ));
}
