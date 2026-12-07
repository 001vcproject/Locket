/// Text inputs of the Design System (R-075, D-052).
///
/// One input style for every form in the app: a plain surface with
/// a hairline border at rest, 12 px corners, a 1.5 px accent border
/// when focused, a 2 px error border on error. The label, hint,
/// helper and error text all come from the Design System typography.
/// Direction and digit handling stay with the caller and the central
/// formatter (R-055, R-064); this widget never formats values
/// itself.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_strings.dart';
import '../theme.dart';
import '../typography.dart';

class LocketTextField extends StatelessWidget {
  const LocketTextField({
    super.key,
    this.controller,
    this.label,
    this.hint,
    this.helper,
    this.errorText,
    this.keyboardType,
    this.textInputAction,
    this.obscureText = false,
    this.enabled = true,
    this.autofocus = false,
    this.maxLines = 1,
    this.prefixIcon,
    this.suffixIcon,
    this.validator,
    this.onChanged,
    this.onSubmitted,
    this.textDirection,
    this.autofillHints,
    this.autocorrect = true,
    this.enableSuggestions = true,
    this.textCapitalization = TextCapitalization.none,
    this.maxLength,
    this.helperMaxLines,
    this.inputFormatters,
    this.readOnly = false,
    this.onTap,
    this.buildCounter,
  });

  final TextEditingController? controller;
  final String? label;
  final String? hint;
  final String? helper;
  final String? errorText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final bool obscureText;
  final bool enabled;
  final bool autofocus;
  final int maxLines;
  final Widget? prefixIcon;
  final Widget? suffixIcon;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextDirection? textDirection;
  final Iterable<String>? autofillHints;
  final bool autocorrect;
  final bool enableSuggestions;
  final TextCapitalization textCapitalization;
  final int? maxLength;
  final int? helperMaxLines;
  final List<TextInputFormatter>? inputFormatters;
  final bool readOnly;
  final GestureTapCallback? onTap;
  final InputCounterWidgetBuilder? buildCounter;

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      obscureText: obscureText,
      enabled: enabled,
      autofocus: autofocus,
      maxLines: maxLines,
      validator: validator,
      onChanged: onChanged,
      onFieldSubmitted: onSubmitted,
      textDirection: textDirection,
      autofillHints: autofillHints,
      autocorrect: autocorrect,
      enableSuggestions: enableSuggestions,
      textCapitalization: textCapitalization,
      maxLength: maxLength,
      onTap: onTap,
      readOnly: readOnly,
      inputFormatters: inputFormatters,
      buildCounter: buildCounter,
      style: LocketTypography.bodyMedium.copyWith(
        color: colors.onSurface,
      ),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: helper,
        helperMaxLines: helperMaxLines,
        errorText: errorText,
        prefixIcon: prefixIcon,
        suffixIcon: suffixIcon,
      ),
    );
  }
}

/// The search field used at the top of list pages: a filled input
/// with a search prefix icon and a clear suffix button while text is
/// present. The caller owns the controller and the filtering.
///
/// L-7 (UI/UX audit 2026-12-07, D-157): the clear button shows ONLY
/// when the field actually has text — a clear button with nothing to
/// clear was noise and invited a tap that did nothing. The field
/// listens to the controller, so the button appears and disappears
/// with the text no matter who changes it (typing, onClear, or a
/// programmatic reset).
class LocketSearchField extends StatefulWidget {
  const LocketSearchField({
    super.key,
    required this.controller,
    required this.hint,
    this.onChanged,
    this.onClear,
    this.locale = 'en',
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onClear;

  /// App locale, for the localized clear tooltip (U-S8).
  final String locale;

  @override
  State<LocketSearchField> createState() => _LocketSearchFieldState();
}

class _LocketSearchFieldState extends State<LocketSearchField> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(covariant LocketSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    final hasText = widget.controller.text.isNotEmpty;
    return LocketTextField(
      controller: widget.controller,
      hint: widget.hint,
      onChanged: widget.onChanged,
      prefixIcon: Icon(
        Icons.search,
        color: colors.onSurfaceVariant,
      ),
      suffixIcon: (widget.onClear == null || !hasText)
          ? null
          : IconButton(
              icon: const Icon(Icons.clear),
              tooltip: AppStrings.t('clearSearch', widget.locale),
              onPressed: widget.onClear,
            ),
    );
  }
}
