import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../foundation/interaction.dart';
import '../../foundation/theme.dart';
import '../../foundation/tokens.g.dart';
import '../action/action_extras.dart';
import '../action/buttons.dart';

/// Width of the focused or validated outline every input box shares (text field, select, code
/// boxes, search pill).
const double _activeBorder = WsSpace.s0;

/// Size of the 16px status glyph and spinner inside fields.
const double _smallGlyph = WsSpace.s400;

/// Size of icons inside input boxes and menus.
const double _fieldIcon = WsSpace.s500;

/// Minimum height of a single-line input box; multiline boxes start at twice that.
const double _fieldHeight = 48;

/// Minimum width and height of one code box.
const double _pinBoxWidth = 48;
const double _pinBoxHeight = 56;

/// Validation state of an input.
enum WsFieldStatus {
  /// No validation result yet.
  none,

  /// The value is invalid; the border and message turn `negative`.
  error,

  /// The value was accepted; the border and message turn `positive`.
  success,
}

/// Border of an input box: a 1px `border-input` outline at rest (3:1 on its ground, so the field
/// reads as a control without relying on its fill), `content-secondary` on hover, and a 2px
/// `border-selected`, `negative` or `positive` outline when focused or validated. Shared by every
/// text field, select, search field and code box so they all change state the same way.
Border _fieldBorder(WsColors c, {required bool focused, required bool hovered, WsFieldStatus status = WsFieldStatus.none}) {
  return switch (status) {
    WsFieldStatus.error => Border.all(color: c.negative, width: _activeBorder),
    WsFieldStatus.success => Border.all(color: c.positive, width: _activeBorder),
    WsFieldStatus.none when focused => Border.all(color: c.borderSelected, width: _activeBorder),
    WsFieldStatus.none => Border.all(color: hovered ? c.contentSecondary : c.borderInput),
  };
}

/// Padding inside an input box: [inset] on the sides (and [vertical] above and below). The
/// [_fieldBorder] is painted over the box instead of taking layout room, so content stays still
/// when the border changes width and an inline button's hit area can use the box's full height.
EdgeInsetsDirectional _fieldPadding({double inset = WsSpace.s300, double vertical = 0, bool flushEnd = false}) =>
    EdgeInsetsDirectional.fromSTEB(inset, vertical, flushEnd ? 0 : inset, vertical);

/// The input box itself: `background-tertiary` fill, `radius-200` corners and the shared border.
BoxDecoration _fieldDecoration(WsColors c, Border border) =>
    BoxDecoration(color: c.backgroundTertiary, borderRadius: BorderRadius.circular(WsRadius.r200), border: border);

/// The label shown above an input, a select or a group of code boxes. Hidden from assistive tech:
/// each control carries its label itself, so it is read once, with the control.
class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: WsSpace.s200),
        child: ExcludeSemantics(child: Text(text, style: WsType.labelMedium.copyWith(color: context.ws.contentPrimary))),
      );
}

/// The line under an input: a hint, or an error or success message led by its icon so the state
/// never depends on color alone, plus an optional end-aligned counter. Each control also carries
/// this line in its own hint (and the count in its length), so the line is hidden from assistive
/// tech, except that an error is also a live region and is announced when it appears.
class _FieldMessage extends StatelessWidget {
  const _FieldMessage({required this.status, this.message, this.trailing});

  final WsFieldStatus status;
  final String? message;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final color = switch (status) {
      WsFieldStatus.error => c.negative,
      WsFieldStatus.success => c.positive,
      WsFieldStatus.none => c.contentSecondary,
    };
    return Padding(
      padding: const EdgeInsets.only(top: WsSpace.s200),
      child: Semantics(
        container: status == WsFieldStatus.error,
        liveRegion: status == WsFieldStatus.error,
        excludeSemantics: status != WsFieldStatus.error,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (status != WsFieldStatus.none && message != null) ...[
              Icon(status == WsFieldStatus.error ? Icons.error_rounded : Icons.check_circle_rounded, size: _smallGlyph, color: color),
              const SizedBox(width: WsSpace.s100),
            ],
            Expanded(child: Text(message ?? '', style: WsType.paragraphXsmall.copyWith(color: color))),
            if (trailing != null) ...[
              const SizedBox(width: WsSpace.s200),
              ExcludeSemantics(
                child: Text(trailing!, style: WsType.paragraphXsmall.copyWith(color: c.contentSecondary, fontFeatures: const [FontFeature.tabularFigures()])),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The shared input frame: label above, box with rest/hover/focus/error/success border, message
/// below. Tracks hover itself so text fields and selects get the same hover border.
class _FieldFrame extends StatefulWidget {
  const _FieldFrame({
    required this.label,
    required this.box,
    required this.focused,
    required this.status,
    required this.enabled,
    this.message,
    this.trailingMessage,
    this.minHeight = _fieldHeight,
    this.alignTop = false,
    this.wrapBox,
  });

  final String? label;
  final List<Widget> box;
  final bool focused;
  final WsFieldStatus status;
  final bool enabled;
  final String? message;
  final String? trailingMessage;
  final double minHeight;
  final bool alignTop;

  /// Wraps the box alone, e.g. in the select's pressable.
  final Widget Function(Widget box)? wrapBox;

  @override
  State<_FieldFrame> createState() => _FieldFrameState();
}

class _FieldFrameState extends State<_FieldFrame> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final border = _fieldBorder(c, focused: widget.focused, hovered: _hovered && widget.enabled, status: widget.status);
    // A trailing inline button (clear, reveal) carries its own 12px inset inside its 44px hit
    // area, so the box drops its end padding to keep that icon 12px from the edge like the prefix.
    // The border is a foreground decoration, painted over the padding (see [_fieldPadding]).
    final flushEnd = widget.box.isNotEmpty && widget.box.last is _InlineIcon;
    final Widget box = MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: context.wsDuration(WsDuration.fast),
        curve: WsEasing.standard,
        constraints: BoxConstraints(minHeight: widget.minHeight),
        padding: _fieldPadding(vertical: widget.alignTop ? WsSpace.s300 : 0, flushEnd: flushEnd),
        decoration: BoxDecoration(color: c.backgroundTertiary, borderRadius: BorderRadius.circular(WsRadius.r200)),
        foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(WsRadius.r200), border: border),
        child: Row(crossAxisAlignment: widget.alignTop ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: widget.box),
      ),
    );
    return AnimatedOpacity(
      opacity: widget.enabled ? 1 : WsOpacity.disabled,
      duration: context.wsDuration(WsDuration.fast),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.label != null) _FieldLabel(widget.label!),
          widget.wrapBox?.call(box) ?? box,
          if (widget.message != null || widget.trailingMessage != null)
            _FieldMessage(status: widget.status, message: widget.message, trailing: widget.trailingMessage),
        ],
      ),
    );
  }
}

/// A text input with label, hint, validation states, prefix and suffix, a clear button, a
/// character counter, password reveal and a multiline variant.
///
/// Assistive tech reads one text field carrying the label, the prefix and suffix text, the hint
/// (or the error or success message) and the character count; a new error is also announced.
/// Enter submits a single-line field ([onSubmitted]) and starts a new line in a multiline one.
/// Escape is left to the enclosing route, so it still closes a dialog or sheet.
class WsTextField extends StatefulWidget {
  /// Creates a text field. The state shown follows [errorText], then [successText], then [hint].
  const WsTextField({
    super.key,
    this.controller,
    this.focusNode,
    this.label,
    this.placeholder,
    this.hint,
    this.errorText,
    this.successText,
    this.prefixIcon,
    this.prefixText,
    this.suffixIcon,
    this.suffixText,
    this.clearable = false,
    this.maxLength,
    this.obscure = false,
    this.multiline = false,
    this.enabled = true,
    this.readOnly = false,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.inputFormatters,
    this.onChanged,
    this.onSubmitted,
    this.tapTargetSize,
  })  : assert(maxLength == null || maxLength > 0, 'maxLength must be positive'),
        assert(tapTargetSize == null || tapTargetSize >= wsMinTapTarget, 'tapTargetSize must be at least 44');

  /// Text controller; one is created when omitted. The field never disposes a controller it was
  /// given.
  final TextEditingController? controller;

  /// Focus node; one is created when omitted. The field never disposes a node it was given.
  final FocusNode? focusNode;

  /// Label above the box: "Street address".
  final String? label;

  /// Example shown while empty: "123 Main St".
  final String? placeholder;

  /// Helper line under the box.
  final String? hint;

  /// Error message; shows the error state. Say what's wrong and how to fix it.
  final String? errorText;

  /// Success message; shows the success state, e.g. "Promo code applied".
  final String? successText;

  /// Leading icon, e.g. search or mail.
  final IconData? prefixIcon;

  /// Leading text, e.g. "$".
  final String? prefixText;

  /// Trailing icon.
  final IconData? suffixIcon;

  /// Trailing text, e.g. "USD".
  final String? suffixText;

  /// Shows a clear button while there is text.
  final bool clearable;

  /// Limits length and shows a counter.
  final int? maxLength;

  /// Hides the text and adds a show/hide toggle (passwords).
  final bool obscure;

  /// Grows to 3–6 lines for notes and messages.
  final bool multiline;

  /// False shows the disabled state.
  final bool enabled;

  /// Shows the value without allowing edits.
  final bool readOnly;

  /// Keyboard shown on phones, e.g. [TextInputType.emailAddress]. Multiline fields always use
  /// [TextInputType.multiline].
  final TextInputType? keyboardType;

  /// Action key on the phone keyboard, e.g. [TextInputAction.next] in a form.
  final TextInputAction? textInputAction;

  /// Autofill hints such as [AutofillHints.postalCode].
  final Iterable<String>? autofillHints;

  /// Extra formatters, applied before the [maxLength] limit.
  final List<TextInputFormatter>? inputFormatters;

  /// Called on every edit, and with an empty string when the clear button is used.
  final ValueChanged<String>? onChanged;

  /// Called when the customer submits from the keyboard.
  final ValueChanged<String>? onSubmitted;

  /// Minimum hit area of the clear and show/hide password buttons in each dimension, at least 44;
  /// the icons keep their size, centered, and the box keeps its height up to 48. Null keeps the
  /// default 44 by 44.
  final double? tapTargetSize;

  @override
  State<WsTextField> createState() => _WsTextFieldState();
}

class _WsTextFieldState extends State<WsTextField> {
  TextEditingController? _ownCtrl;
  FocusNode? _ownFocus;
  bool _reveal = false;

  TextEditingController get _ctrl => widget.controller ?? (_ownCtrl ??= TextEditingController());
  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(_changed);
    _focus.addListener(_changed);
  }

  @override
  void didUpdateWidget(WsTextField old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      (old.controller ?? _ownCtrl)?.removeListener(_changed);
      // Drop the controller this field created, whichever way ownership moves; when the caller lets
      // go of theirs, keep editing their last text in a new one of our own.
      _ownCtrl?.dispose();
      _ownCtrl = widget.controller == null ? TextEditingController.fromValue(old.controller!.value) : null;
      _ctrl.addListener(_changed);
    }
    if (old.focusNode != widget.focusNode) {
      (old.focusNode ?? _ownFocus)?.removeListener(_changed);
      // The caller now supplies the node, so the one this field created is no longer used.
      if (widget.focusNode != null) {
        _ownFocus?.dispose();
        _ownFocus = null;
      }
      _focus.addListener(_changed);
    }
    // A field that becomes a password field again starts hidden, never still revealed.
    if (old.obscure != widget.obscure) _reveal = false;
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _ctrl.removeListener(_changed);
    _focus.removeListener(_changed);
    _ownCtrl?.dispose();
    _ownFocus?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final status = widget.errorText != null
        ? WsFieldStatus.error
        : widget.successText != null
            ? WsFieldStatus.success
            : WsFieldStatus.none;
    final editable = widget.enabled && !widget.readOnly;
    final side = WsType.paragraphMedium.copyWith(color: c.contentSecondary);
    final message = widget.errorText ?? widget.successText ?? widget.hint;
    final length = _ctrl.text.characters.length;
    final spoken = [widget.label, widget.prefixText, widget.suffixText].whereType<String>().join(', ');
    // Only the text field is merged with its label, prefix and suffix text, message and count: the
    // clear and reveal buttons stay separate buttons instead of being folded into the field.
    return _FieldFrame(
      label: widget.label,
      focused: _focus.hasFocus,
      status: status,
      enabled: widget.enabled,
      alignTop: widget.multiline,
      minHeight: widget.multiline ? 2 * _fieldHeight : _fieldHeight,
      message: message,
      trailingMessage: widget.maxLength == null ? null : '$length/${widget.maxLength}',
      box: [
        if (widget.prefixIcon != null) ...[Icon(widget.prefixIcon, size: _fieldIcon, color: c.contentSecondary), const SizedBox(width: WsSpace.s200)],
        if (widget.prefixText != null) ...[ExcludeSemantics(child: Text(widget.prefixText!, style: side)), const SizedBox(width: WsSpace.s100)],
        Expanded(
          child: MergeSemantics(
            child: Semantics(
              label: spoken.isEmpty ? null : spoken,
              hint: message,
              maxValueLength: widget.maxLength,
              currentValueLength: widget.maxLength == null ? null : length,
              child: TextField(
                controller: _ctrl,
                focusNode: _focus,
                enabled: widget.enabled,
                readOnly: widget.readOnly,
                obscureText: widget.obscure && !_reveal,
                keyboardType: widget.multiline ? TextInputType.multiline : widget.keyboardType,
                textInputAction: widget.textInputAction,
                autofillHints: widget.autofillHints,
                minLines: widget.multiline ? 3 : 1,
                maxLines: widget.multiline ? 6 : 1,
                inputFormatters: [
                  ...?widget.inputFormatters,
                  if (widget.maxLength != null) LengthLimitingTextInputFormatter(widget.maxLength),
                ],
                onChanged: widget.onChanged,
                onSubmitted: widget.onSubmitted,
                style: WsType.paragraphMedium.copyWith(color: c.contentPrimary),
                cursorColor: c.contentPrimary,
                decoration: InputDecoration.collapsed(
                  hintText: widget.placeholder,
                  hintStyle: WsType.paragraphMedium.copyWith(color: c.contentTertiary),
                ),
              ),
            ),
          ),
        ),
        if (widget.clearable && editable && _ctrl.text.isNotEmpty)
          _InlineIcon(icon: Icons.cancel_rounded, label: 'Clear', tapTargetSize: widget.tapTargetSize, onPressed: () {
            _ctrl.clear();
            widget.onChanged?.call('');
            // The button goes away with the text, so focus returns to the field instead of the page.
            _focus.requestFocus();
          }),
        if (widget.obscure)
          _InlineIcon(
            icon: _reveal ? Icons.visibility_off_rounded : Icons.visibility_rounded,
            label: _reveal ? 'Hide password' : 'Show password',
            tapTargetSize: widget.tapTargetSize,
            onPressed: widget.enabled ? () => setState(() => _reveal = !_reveal) : null,
          ),
        if (widget.suffixText != null) ...[const SizedBox(width: WsSpace.s100), ExcludeSemantics(child: Text(widget.suffixText!, style: side))],
        if (widget.suffixIcon != null) ...[const SizedBox(width: WsSpace.s200), Icon(widget.suffixIcon, size: _fieldIcon, color: c.contentSecondary)],
      ],
    );
  }
}

/// A 20px icon button inside an input box (clear, show password) with a full 44px hit area, or
/// [tapTargetSize] when set.
class _InlineIcon extends StatelessWidget {
  const _InlineIcon({required this.icon, required this.label, required this.onPressed, this.tapTargetSize});

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final double? tapTargetSize;

  @override
  Widget build(BuildContext context) => WsPressable(
        onPressed: onPressed,
        semanticLabel: label,
        excludeSemantics: true,
        minSize: wsTapTargetSize(tapTargetSize),
        builder: (context, s) => Icon(icon, size: _fieldIcon, color: s.active ? context.ws.contentPrimary : context.ws.contentSecondary),
      );
}

/// A one-time-code input of 4 or 6 boxes. Supports paste and SMS autofill; focus follows the
/// next empty box.
class WsPinCode extends StatefulWidget {
  /// Creates a code input of [length] boxes.
  const WsPinCode({super.key, this.length = 6, this.onChanged, this.onCompleted, this.errorText, this.label, this.autofocus = false})
      : assert(length > 0, 'length must be positive');

  /// Number of digits.
  final int length;

  /// Called on every change.
  final ValueChanged<String>? onChanged;

  /// Called when every box is filled.
  final ValueChanged<String>? onCompleted;

  /// Error message: "That code didn't match. Try again or resend it."
  final String? errorText;

  /// Label above the boxes.
  final String? label;

  /// Focuses on first build.
  final bool autofocus;

  @override
  State<WsPinCode> createState() => _WsPinCodeState();
}

class _WsPinCodeState extends State<WsPinCode> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(_changed);
    _focus.addListener(_changed);
  }

  @override
  void didUpdateWidget(WsPinCode old) {
    super.didUpdateWidget(old);
    // Fewer boxes: drop the digits that no longer have one.
    if (widget.length > 0 && _ctrl.text.length > widget.length) {
      final code = _ctrl.text.substring(0, widget.length);
      _ctrl.value = TextEditingValue(text: code, selection: TextSelection.collapsed(offset: widget.length));
      // Report the shorter code once this frame is built, so the caller never holds the dropped digits.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _ctrl.text != code) return;
        widget.onChanged?.call(code);
      });
    }
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final text = _ctrl.text;
    final error = widget.errorText != null;
    final active = widget.length <= 0 ? 0 : text.length.clamp(0, widget.length - 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.label != null) _FieldLabel(widget.label!),
        Stack(
          children: [
            // The boxes only show the field's value, which the field itself reports. On a screen too
            // narrow for every box they scale down instead of overflowing.
            ExcludeSemantics(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  // Codes are digits, which read left to right in RTL text too.
                  textDirection: TextDirection.ltr,
                  children: [
                    for (var i = 0; i < widget.length; i++) ...[
                      // Six-digit codes split 3 + 3 so they are easier to read back.
                      if (i > 0) SizedBox(width: widget.length == 6 && i == 3 ? WsSpace.s400 : WsSpace.s200),
                      AnimatedContainer(
                        duration: context.wsDuration(WsDuration.fast),
                        curve: WsEasing.standard,
                        // A minimum, so a digit enlarged by text scaling grows its box instead of clipping.
                        constraints: const BoxConstraints(minWidth: _pinBoxWidth, minHeight: _pinBoxHeight),
                        alignment: Alignment.center,
                        decoration: _fieldDecoration(
                          c,
                          _fieldBorder(
                            c,
                            focused: _focus.hasFocus && i == active,
                            hovered: false,
                            status: error ? WsFieldStatus.error : WsFieldStatus.none,
                          ),
                        ),
                        child: Text(i < text.length ? text[i] : '', style: WsType.headingLarge.copyWith(color: c.contentPrimary)),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Positioned.fill(
              child: MergeSemantics(
                child: Semantics(
                  label: '${widget.label ?? 'Verification code'}, ${widget.length} digits',
                  hint: widget.errorText,
                  child: Opacity(
                    opacity: 0,
                    // Invisible, but still the field assistive tech reads and types into.
                    alwaysIncludeSemantics: true,
                    child: TextField(
                      controller: _ctrl,
                      focusNode: _focus,
                      autofocus: widget.autofocus,
                      keyboardType: TextInputType.number,
                      autofillHints: const [AutofillHints.oneTimeCode],
                      showCursor: false,
                      enableInteractiveSelection: true,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(widget.length)],
                      onChanged: (v) {
                        widget.onChanged?.call(v);
                        if (v.length == widget.length) widget.onCompleted?.call(v);
                      },
                      decoration: const InputDecoration.collapsed(hintText: null),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        // The message wraps under the boxes instead of running past them.
        if (error)
          SizedBox(
            width: widget.length * _pinBoxWidth + (widget.length - 1) * WsSpace.s200 + (widget.length == 6 ? WsSpace.s200 : 0),
            child: _FieldMessage(status: WsFieldStatus.error, message: widget.errorText),
          ),
      ],
    );
  }
}

/// One option of a [WsSelect].
@immutable
class WsSelectOption<T> {
  /// Creates an option.
  const WsSelectOption({required this.value, required this.label, this.enabled = true, this.icon});

  /// The value reported to [WsSelect.onChanged].
  final T value;

  /// Visible text: "California".
  final String label;

  /// False greys the option out, e.g. a size that is sold out.
  final bool enabled;

  /// Optional leading icon, also shown in the field once chosen.
  final IconData? icon;
}

/// The floating list shared by [WsSelect] and [WsMenu]: a `background-tertiary` panel with a
/// hairline border, `radius-300` corners and the `shadow-500` color, like the search suggestions.
MenuStyle _menuStyle(BuildContext context, {double? minWidth}) {
  final c = context.ws;
  return MenuStyle(
    backgroundColor: WidgetStatePropertyAll(c.backgroundTertiary),
    surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
    shadowColor: WidgetStatePropertyAll(context.wsShadows.s500.first.color),
    elevation: const WidgetStatePropertyAll(8),
    padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: WsSpace.s200)),
    shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(WsRadius.r300), side: BorderSide(color: c.borderOpaque))),
    minimumSize: minWidth == null ? null : WidgetStatePropertyAll(Size(minWidth, 0)),
  );
}

/// A menu row: `paragraph-medium`, 44px tall, with a `border-opaque` hover and focus fill (the same
/// as a highlighted search suggestion). The chosen option is marked with a check, never a tint.
ButtonStyle _menuItemStyle(BuildContext context, {bool destructive = false}) {
  final c = context.ws;
  final fg = destructive ? c.negative : c.contentPrimary;
  return ButtonStyle(
    foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? c.contentTertiary : fg),
    iconColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? c.contentTertiary : fg),
    backgroundColor: WidgetStateProperty.resolveWith(
      (s) => s.contains(WidgetState.disabled)
          ? Colors.transparent
          : (s.contains(WidgetState.hovered) || s.contains(WidgetState.focused) || s.contains(WidgetState.pressed) ? c.borderOpaque : Colors.transparent),
    ),
    overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    textStyle: const WidgetStatePropertyAll(WsType.paragraphMedium),
    minimumSize: const WidgetStatePropertyAll(Size(0, wsMinTapTarget)),
    padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: WsSpace.s400)),
    iconSize: const WidgetStatePropertyAll(_fieldIcon),
  );
}

/// Picks one option from a list that opens below the field, such as a country or a state.
/// Full keyboard support: arrows move, Enter chooses, Escape closes.
class WsSelect<T> extends StatefulWidget {
  /// Creates a select; [onChanged] null shows the disabled state.
  const WsSelect({super.key, required this.options, required this.value, required this.onChanged, this.label, this.placeholder = 'Select', this.hint, this.errorText});

  /// The options, in display order.
  final List<WsSelectOption<T>> options;

  /// The selected value, or null to show the placeholder.
  final T? value;

  /// Called with the chosen value. Null disables.
  final ValueChanged<T>? onChanged;

  /// Label above the field: "State".
  final String? label;

  /// Shown until a value is chosen: "Choose a state".
  final String placeholder;

  /// Helper line under the field.
  final String? hint;

  /// Error under the field; shows the error border: "Choose a size to add this to your bag".
  final String? errorText;

  @override
  State<WsSelect<T>> createState() => _WsSelectState<T>();
}

class _WsSelectState<T> extends State<WsSelect<T>> {
  final _menu = MenuController();
  bool _open = false;

  @override
  void didUpdateWidget(WsSelect<T> old) {
    super.didUpdateWidget(old);
    // Disabled while open: close the list after this frame (closing hides an overlay, which may not
    // be marked dirty mid-build), so no option stays reachable.
    if (widget.onChanged == null && old.onChanged != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.onChanged == null && _menu.isOpen) _menu.close();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    WsSelectOption<T>? current;
    for (final o in widget.options) {
      if (o.value == widget.value) current = o;
    }
    return LayoutBuilder(builder: (context, box) {
      return MenuAnchor(
        controller: _menu,
        style: _menuStyle(context, minWidth: box.maxWidth.isFinite ? box.maxWidth : null),
        // The anchor also closes its menu while it is disposed, after this state may be gone.
        onOpen: () {
          if (mounted) setState(() => _open = true);
        },
        onClose: () {
          if (mounted) setState(() => _open = false);
        },
        menuChildren: [
          for (final o in widget.options)
            MenuItemButton(
              style: _menuItemStyle(context),
              leadingIcon: o.icon == null ? null : Icon(o.icon, size: _fieldIcon),
              trailingIcon: o.value == widget.value ? Icon(Icons.check_rounded, size: _fieldIcon, color: c.contentPrimary) : null,
              onPressed: o.enabled && widget.onChanged != null ? () => widget.onChanged!(o.value) : null,
              child: Text(o.label),
            ),
        ],
        builder: (context, controller, _) => _FieldFrame(
          label: widget.label,
          focused: _open,
          status: widget.errorText != null ? WsFieldStatus.error : WsFieldStatus.none,
          enabled: widget.onChanged != null,
          message: widget.errorText ?? widget.hint,
          // Only the box is the control, so the focus ring hugs it and not the label or message.
          wrapBox: (box) => WsPressable(
            onPressed: widget.onChanged == null ? null : () => controller.isOpen ? controller.close() : controller.open(),
            semanticLabel: [widget.label, current?.label ?? widget.placeholder].whereType<String>().join(', '),
            tooltip: widget.errorText ?? widget.hint,
            expanded: _open,
            borderRadius: BorderRadius.circular(WsRadius.r200),
            excludeSemantics: true,
            builder: (context, s) => box,
          ),
          box: [
            if (current?.icon != null) ...[Icon(current!.icon, size: _fieldIcon, color: c.contentPrimary), const SizedBox(width: WsSpace.s200)],
            Expanded(
              child: Text(
                current?.label ?? widget.placeholder,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: WsType.paragraphMedium.copyWith(color: current == null ? c.contentTertiary : c.contentPrimary),
              ),
            ),
            const SizedBox(width: WsSpace.s200),
            AnimatedRotation(
              turns: _open ? 0.5 : 0,
              duration: context.wsDuration(WsDuration.fast),
              curve: WsEasing.standard,
              child: Icon(Icons.expand_more_rounded, size: _fieldIcon, color: c.contentSecondary),
            ),
          ],
        ),
      );
    });
  }
}

/// An entry in a [WsMenu]: an action, a divider, or a submenu.
@immutable
class WsMenuItem {
  /// Creates an action item, or a submenu when [children] is set.
  const WsMenuItem({required this.label, this.icon, this.onPressed, this.destructive = false, this.shortcut, this.children}) : divider = false;

  /// A separator line between groups of items.
  const WsMenuItem.divider()
      : label = '',
        icon = null,
        onPressed = null,
        destructive = false,
        shortcut = null,
        children = null,
        divider = true;

  /// What the item does: "Copy tracking number".
  final String label;

  /// Optional leading icon (20px).
  final IconData? icon;

  /// Null disables the item.
  final VoidCallback? onPressed;

  /// `negative` text for actions that remove or cancel.
  final bool destructive;

  /// Hint shown at the end, e.g. "⌘C".
  final String? shortcut;

  /// Makes this item open a submenu.
  final List<WsMenuItem>? children;

  /// True for the separator created by [WsMenuItem.divider].
  final bool divider;
}

/// A list of actions anchored to a trigger, such as an order's "More" button.
class WsMenu extends StatelessWidget {
  /// Creates a menu whose trigger comes from [builder].
  const WsMenu({super.key, required this.items, required this.builder});

  /// The entries, top to bottom.
  final List<WsMenuItem> items;

  /// Builds the trigger. Call `controller.open()` / `close()`.
  final Widget Function(BuildContext context, MenuController controller) builder;

  List<Widget> _build(BuildContext context, List<WsMenuItem> list) {
    final c = context.ws;
    return [
      for (final i in list)
        if (i.divider)
          Padding(padding: const EdgeInsets.symmetric(vertical: WsSpace.s100), child: Divider(height: 1, color: c.borderOpaque))
        else if (i.children != null)
          SubmenuButton(
            style: _menuItemStyle(context),
            menuStyle: _menuStyle(context),
            leadingIcon: i.icon == null ? null : Icon(i.icon, size: _fieldIcon),
            menuChildren: _build(context, i.children!),
            child: Text(i.label),
          )
        else
          MenuItemButton(
            style: _menuItemStyle(context, destructive: i.destructive),
            leadingIcon: i.icon == null ? null : Icon(i.icon, size: _fieldIcon),
            trailingIcon: i.shortcut == null ? null : Text(i.shortcut!, style: WsType.paragraphSmall.copyWith(color: c.contentSecondary)),
            onPressed: i.onPressed,
            child: Text(i.label),
          ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return MenuAnchor(
      style: _menuStyle(context, minWidth: 220),
      menuChildren: _build(context, items),
      builder: (context, controller, _) => builder(context, controller),
    );
  }
}

/// A row in the search suggestions list: a query, a recent search, or a product.
///
/// A product row ([thumbnail] or [swatch] set) shows a 48px picture with the name over its
/// [detail] line ("Women · $58"). Query and recent rows show their icon in a 40px circle in the
/// same column, so every row's text lines up.
@immutable
class WsSearchSuggestion {
  /// Creates a suggestion row.
  const WsSearchSuggestion({required this.label, this.category, this.icon, this.recent = false, this.thumbnail, this.swatch, this.detail});

  /// The query this row searches for, or the product name: "Running shoes".
  final String label;

  /// Where it lives: "Men's shoes". Shown at the end of query rows.
  final String? category;

  /// Leading icon of a query row; defaults to search (or history for [recent] rows).
  final IconData? icon;

  /// Recent searches show a clock icon and can be cleared.
  final bool recent;

  /// Product picture, usually an `Image.network` with `fit: BoxFit.cover`. The [swatch] shows
  /// through while it loads or if it fails.
  final Widget? thumbnail;

  /// The product's design color, shown in the picture's place until (or instead of) [thumbnail].
  final Color? swatch;

  /// Second line of a product row, category then price: "Women · $58".
  final String? detail;

  /// Whether this row shows a product picture.
  bool get isProduct => thumbnail != null || swatch != null;

  /// What assistive tech reads: "Linen wrap dress, Women, $58".
  String get spokenLabel => [label, category, detail?.replaceAll(' · ', ', ')].whereType<String>().join(', ');
}

/// The suggestions panel used by [WsSearchField]; also usable on a full search screen. A
/// `background-primary` card with `radius-400`, a `border-opaque` hairline and `shadow-500`.
/// Given a bounded height it scrolls, keeping the [highlighted] row in view.
class WsSearchSuggestions extends StatefulWidget {
  /// Creates a suggestions panel.
  const WsSearchSuggestions({super.key, required this.items, required this.onSelected, this.highlighted = -1, this.loading = false, this.onClearRecent, this.query = ''});

  /// The rows, best match first.
  final List<WsSearchSuggestion> items;

  /// Called with the row the customer picks.
  final ValueChanged<WsSearchSuggestion> onSelected;

  /// Index highlighted by the keyboard; -1 for none.
  final int highlighted;

  /// Shows a loading row while results are fetched.
  final bool loading;

  /// Shows "Clear" beside the recent searches heading.
  final VoidCallback? onClearRecent;

  /// Bolds the matching part of each label.
  final String query;

  @override
  State<WsSearchSuggestions> createState() => _WsSearchSuggestionsState();
}

class _WsSearchSuggestionsState extends State<WsSearchSuggestions> {
  final _rows = <int, GlobalKey>{};

  GlobalKey _keyFor(int i) => _rows.putIfAbsent(i, GlobalKey.new);

  @override
  void didUpdateWidget(WsSearchSuggestions old) {
    super.didUpdateWidget(old);
    _rows.removeWhere((i, _) => i >= widget.items.length);
    final i = widget.highlighted;
    if (i != old.highlighted && i >= 0 && i < widget.items.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final row = _rows[i]?.currentContext;
        if (!mounted || row == null) return;
        // Scroll only as far as needed, from the side the highlight is moving toward.
        final down = i > old.highlighted;
        Scrollable.ensureVisible(
          row,
          duration: context.wsDuration(WsDuration.fast),
          curve: WsEasing.standard,
          alignmentPolicy: down ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd : ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final w = widget;
    final showingRecent = w.items.isNotEmpty && w.items.every((i) => i.recent);
    final header = [
      if (showingRecent)
        Padding(
          padding: const EdgeInsetsDirectional.only(start: WsSpace.s200),
          child: Row(children: [
            const Expanded(child: WsCaption('Recent searches')),
            if (w.onClearRecent != null) WsLink(label: 'Clear', semanticLabel: 'Clear recent searches', onPressed: w.onClearRecent, style: WsType.labelSmall),
          ]),
        ),
      if (w.loading)
        Semantics(
          liveRegion: true,
          child: Padding(
            padding: const EdgeInsets.all(WsSpace.s200),
            child: Row(children: [
              const SizedBox(width: 48, child: Center(child: _SearchSpinner())),
              const SizedBox(width: WsSpace.s300),
              Text('Searching', style: WsType.paragraphSmall.copyWith(color: c.contentSecondary)),
            ]),
          ),
        ),
    ];
    final rows = [for (var i = 0; i < w.items.length; i++) KeyedSubtree(key: _keyFor(i), child: _row(context, w.items[i], i == w.highlighted))];
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.backgroundPrimary,
        borderRadius: BorderRadius.circular(WsRadius.r400),
        border: Border.all(color: c.borderOpaque),
        boxShadow: context.wsShadows.s500,
      ),
      child: LayoutBuilder(builder: (context, box) {
        // Unbounded (inline on a page): a plain column. Bounded (under a field): the rows scroll.
        if (!box.hasBoundedHeight) {
          return Padding(
            padding: const EdgeInsets.all(WsSpace.s200),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [...header, ...rows]),
          );
        }
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (header.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(WsSpace.s200, WsSpace.s200, WsSpace.s200, 0), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: header)),
          Flexible(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(WsSpace.s200, header.isEmpty ? WsSpace.s200 : 0, WsSpace.s200, WsSpace.s200),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
            ),
          ),
        ]);
      }),
    );
  }

  Widget _row(BuildContext context, WsSearchSuggestion item, bool highlighted) {
    final c = context.ws;
    final radius = BorderRadius.circular(WsRadius.r300);
    return WsPressable(
      onPressed: () => widget.onSelected(item),
      semanticLabel: item.spokenLabel,
      selected: highlighted ? true : null,
      excludeSemantics: true,
      borderRadius: radius,
      // Rows highlight like list rows: background-tertiary on hover, press and keyboard highlight.
      builder: (context, s) => AnimatedContainer(
        duration: context.wsDuration(WsDuration.fast),
        curve: WsEasing.standard,
        padding: const EdgeInsets.all(WsSpace.s200),
        decoration: BoxDecoration(color: s.active || highlighted ? c.backgroundTertiary : Colors.transparent, borderRadius: radius),
        // A long category takes at most a third of the row and is cut, so it never overflows the label.
        child: LayoutBuilder(builder: (context, box) => Row(children: [
          // One 48px leading column for pictures and icons alike.
          SizedBox(
            width: 48,
            height: item.isProduct ? 48 : 40,
            child: item.isProduct
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(WsRadius.r200),
                    child: Stack(fit: StackFit.expand, children: [
                      ColoredBox(color: item.swatch ?? c.backgroundTertiary),
                      ?item.thumbnail,
                    ]),
                  )
                : Center(
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(color: c.backgroundSecondary, shape: BoxShape.circle),
                      child: Icon(item.recent ? Icons.history_rounded : (item.icon ?? Icons.search_rounded), size: 20, color: c.contentPrimary),
                    ),
                  ),
          ),
          const SizedBox(width: WsSpace.s300),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              _highlight(item.label, widget.query, c),
              if (item.detail != null)
                Text(item.detail!, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.paragraphSmall.copyWith(color: c.contentSecondary)),
            ]),
          ),
          if (item.category != null) ...[
            const SizedBox(width: WsSpace.s200),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: box.maxWidth / 3),
              child: Text(item.category!, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.paragraphXsmall.copyWith(color: c.contentSecondary)),
            ),
          ],
        ])),
      ),
    );
  }

  Widget _highlight(String label, String q, WsColors c) {
    final base = WsType.paragraphMedium.copyWith(color: c.contentPrimary);
    final at = q.isEmpty ? -1 : label.toLowerCase().indexOf(q.toLowerCase());
    // Lower-casing can change a string's length ("İ"), so a match that runs past the label is skipped.
    if (at < 0 || at + q.length > label.length) return Text(label, style: base, maxLines: 1, overflow: TextOverflow.ellipsis);
    // The typed part is set SemiBold so the eye jumps to how each suggestion continues.
    return Text.rich(
      TextSpan(style: base, children: [
        TextSpan(text: label.substring(0, at)),
        TextSpan(text: label.substring(at, at + q.length), style: base.copyWith(fontWeight: FontWeight.w600, fontVariations: const [FontVariation('wght', 600)])),
        TextSpan(text: label.substring(at + q.length)),
      ]),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

// The 16px spinner used while suggestions load, in the field and in the panel.
class _SearchSpinner extends StatelessWidget {
  const _SearchSpinner();

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: _smallGlyph,
        // Held still under reduced motion, like the button spinner.
        child: CircularProgressIndicator(strokeWidth: _activeBorder, color: context.ws.contentSecondary, value: context.wsReduceMotion ? 0.75 : null),
      );
}

/// Search across the whole catalog with recent searches, live suggestions and a loading state:
/// a 48px `background-secondary` pill with a leading search icon and a round clear button.
///
/// A controlled component: the panel under the field shows whatever [recent], [suggestions] and
/// [loading] currently say, so results that arrive after a debounce appear without another
/// keystroke. It shows while the field has focus and there is something to show. Up and Down
/// move the highlight, Enter picks the highlighted row (or searches the text when none is),
/// Escape and a tap outside close it.
class WsSearchField extends StatefulWidget {
  /// Creates a catalog search field.
  const WsSearchField({
    super.key,
    this.controller,
    this.focusNode,
    this.placeholder = 'Search Wall Street',
    this.recent = const [],
    this.suggestions = const [],
    this.loading = false,
    this.onChanged,
    this.onSubmitted,
    this.onSuggestionSelected,
    this.onClearRecent,
    this.autofocus = false,
    this.tapTargetSize,
  }) : assert(tapTargetSize == null || tapTargetSize >= wsMinTapTarget, 'tapTargetSize must be at least 44');

  /// Text controller; one is created when omitted. The field never disposes a controller it was
  /// given.
  final TextEditingController? controller;

  /// Focus node; one is created when omitted. The field never disposes a node it was given.
  final FocusNode? focusNode;

  /// Shown while empty: "Search Wall Street".
  final String placeholder;

  /// Shown while the field is empty and focused.
  final List<String> recent;

  /// Matches for the current text, supplied by the caller: queries and products. Shown as soon as
  /// they change, while the field has text.
  final List<WsSearchSuggestion> suggestions;

  /// Shows a spinner in the field (and a "Searching" row while there are no suggestions yet).
  final bool loading;

  /// Called on every edit, and with an empty string when cleared.
  final ValueChanged<String>? onChanged;

  /// Called when the customer searches from the keyboard without a highlighted row.
  final ValueChanged<String>? onSubmitted;

  /// Called when a suggestion or recent search is picked; the field takes its label.
  final ValueChanged<WsSearchSuggestion>? onSuggestionSelected;

  /// Shows "Clear" over the recent searches.
  final VoidCallback? onClearRecent;

  /// Focuses the field on first build, e.g. in a [WsSearchHeader].
  final bool autofocus;

  /// Minimum hit area of the clear button in each dimension, at least 44; the button keeps its
  /// size, centered, and the pill keeps its height up to 48. Null keeps the default 44 by 44.
  final double? tapTargetSize;

  @override
  State<WsSearchField> createState() => _WsSearchFieldState();
}

class _MoveHighlightIntent extends Intent {
  const _MoveHighlightIntent(this.delta);

  final int delta;
}

// A callback action that only claims its key while [enabled] says so, so arrows and Escape fall
// through to the text field when the panel is closed.
class _PanelAction<T extends Intent> extends CallbackAction<T> {
  _PanelAction({required this.enabled, required super.onInvoke});

  final bool Function() enabled;

  @override
  bool isEnabled(T intent) => enabled();
}

// Width of the search pill's focus border, the same as every other focused input.
const double _searchBorder = _activeBorder;

class _WsSearchFieldState extends State<WsSearchField> {
  TextEditingController? _ownCtrl;
  FocusNode? _ownFocus;
  final _portal = OverlayPortalController();
  final _link = LayerLink();
  final _fieldKey = GlobalKey();
  bool _hovered = false;
  bool _dismissed = false;
  int _highlight = -1;

  TextEditingController get _ctrl => widget.controller ?? (_ownCtrl ??= TextEditingController());
  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());

  List<WsSearchSuggestion> get _options =>
      _ctrl.text.isEmpty ? [for (final r in widget.recent) WsSearchSuggestion(label: r, recent: true)] : widget.suggestions;

  bool get _panelVisible => _focus.hasFocus && !_dismissed && (_options.isNotEmpty || (widget.loading && _ctrl.text.isNotEmpty));

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(_onText);
    _focus.addListener(_onFocus);
    _portal.show();
  }

  @override
  void didUpdateWidget(WsSearchField old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      (old.controller ?? _ownCtrl)?.removeListener(_onText);
      // Drop the controller this field created, whichever way ownership moves; when the caller lets
      // go of theirs, keep editing their last text in a new one of our own.
      _ownCtrl?.dispose();
      _ownCtrl = widget.controller == null ? TextEditingController.fromValue(old.controller!.value) : null;
      _ctrl.addListener(_onText);
    }
    if (old.focusNode != widget.focusNode) {
      (old.focusNode ?? _ownFocus)?.removeListener(_onFocus);
      // The caller now supplies the node, so the one this field created is no longer used.
      if (widget.focusNode != null) {
        _ownFocus?.dispose();
        _ownFocus = null;
      }
      _focus.addListener(_onFocus);
    }
    // New suggestions from the caller: keep the highlight only if it still points at a row.
    if (_highlight >= _options.length) _highlight = -1;
  }

  @override
  void dispose() {
    _ctrl.removeListener(_onText);
    _focus.removeListener(_onFocus);
    _ownCtrl?.dispose();
    _ownFocus?.dispose();
    super.dispose();
  }

  void _onText() => _reset();

  void _onFocus() => _reset();

  void _reset() {
    if (!mounted) return;
    setState(() {
      _dismissed = false;
      _highlight = -1;
    });
  }

  void _move(int delta) {
    final n = _options.length;
    if (n == 0) return;
    setState(() => _highlight = _highlight < 0 ? (delta > 0 ? 0 : n - 1) : (_highlight + delta) % n);
  }

  void _select(WsSearchSuggestion s) {
    _ctrl.value = TextEditingValue(text: s.label, selection: TextSelection.collapsed(offset: s.label.length));
    setState(() => _dismissed = true);
    widget.onSuggestionSelected?.call(s);
  }

  void _submit(String text) {
    final options = _options;
    if (_panelVisible && _highlight >= 0 && _highlight < options.length) {
      _select(options[_highlight]);
      return;
    }
    setState(() => _dismissed = true);
    widget.onSubmitted?.call(text);
  }

  // The panel: as wide as the field, below it, never taller than the room left on screen.
  Widget _panel(BuildContext context, double width) {
    if (!_panelVisible) return const SizedBox.shrink();
    final field = _fieldKey.currentContext?.findRenderObject() as RenderBox?;
    var maxHeight = 480.0;
    if (field != null && field.hasSize) {
      final bottom = field.localToGlobal(Offset(0, field.size.height)).dy;
      // The on-screen keyboard covers the bottom of the screen, so the panel stops above it. Read where
      // the field sits, since the overlay's own media query may not report the keyboard.
      final visible = MediaQuery.sizeOf(this.context).height - MediaQuery.viewInsetsOf(this.context).bottom;
      maxHeight = (visible - bottom - WsSpace.s200 - WsSpace.s400).clamp(120.0, 480.0);
    }
    final options = _options;
    return CompositedTransformFollower(
      link: _link,
      targetAnchor: Alignment.bottomLeft,
      offset: const Offset(0, WsSpace.s200),
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: width,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            // Part of the text field's tap region, so picking a row never counts as a tap outside.
            child: TextFieldTapRegion(
              child: Material(
                type: MaterialType.transparency,
                child: WsSearchSuggestions(
                  items: options,
                  onSelected: _select,
                  highlighted: _highlight,
                  // The field's own spinner reports loading once rows are showing.
                  loading: widget.loading && options.isEmpty,
                  onClearRecent: widget.onClearRecent,
                  query: _ctrl.text,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final focused = _focus.hasFocus;
    final clear = _ctrl.text.isNotEmpty;
    return LayoutBuilder(builder: (context, box) {
      return OverlayPortal(
        controller: _portal,
        overlayChildBuilder: (context) => _panel(context, box.maxWidth),
        child: CompositedTransformTarget(
          link: _link,
          // A borderless pill at rest; hover deepens the fill and focus adds the 2px
          // border-selected outline every focused input shows.
          child: MouseRegion(
            onEnter: (_) => setState(() => _hovered = true),
            onExit: (_) => setState(() => _hovered = false),
            child: AnimatedContainer(
              key: _fieldKey,
              duration: context.wsDuration(WsDuration.fast),
              curve: WsEasing.standard,
              // A minimum, so text enlarged by text scaling grows the pill instead of clipping.
              constraints: const BoxConstraints(minHeight: _fieldHeight),
              // The border is painted over the padding, which adds its width, so the clear button's hit
              // area can use the pill's full height.
              padding: EdgeInsetsDirectional.only(start: WsSpace.s400 + _searchBorder, end: (clear || widget.loading ? WsSpace.s100 : WsSpace.s400) + _searchBorder),
              decoration: BoxDecoration(
                color: _hovered && !focused ? c.backgroundTertiary : c.backgroundSecondary,
                borderRadius: BorderRadius.circular(WsRadius.pill),
              ),
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(WsRadius.pill),
                border: Border.all(color: focused ? c.borderSelected : c.borderSelected.withValues(alpha: 0), width: _searchBorder),
              ),
              // The whole pill (icon and clear button too) counts as the text field for tap-outside.
              child: TextFieldTapRegion(
                child: Row(children: [
                  Icon(Icons.search_rounded, size: _fieldIcon, color: c.contentSecondary),
                  const SizedBox(width: WsSpace.s200),
                  Expanded(
                    child: Shortcuts(
                      shortcuts: const {
                        SingleActivator(LogicalKeyboardKey.arrowDown): _MoveHighlightIntent(1),
                        SingleActivator(LogicalKeyboardKey.arrowUp): _MoveHighlightIntent(-1),
                        SingleActivator(LogicalKeyboardKey.escape): DismissIntent(),
                      },
                      child: Actions(
                        actions: {
                          _MoveHighlightIntent: _PanelAction<_MoveHighlightIntent>(enabled: () => _panelVisible, onInvoke: (i) => _move(i.delta)),
                          DismissIntent: _PanelAction<DismissIntent>(enabled: () => _panelVisible, onInvoke: (_) => setState(() => _dismissed = true)),
                        },
                        child: Semantics(
                          label: 'Search',
                          expanded: _panelVisible,
                          child: TextField(
                            controller: _ctrl,
                            focusNode: _focus,
                            autofocus: widget.autofocus,
                            textInputAction: TextInputAction.search,
                            onChanged: widget.onChanged,
                            onSubmitted: _submit,
                            onTapOutside: (_) => _focus.unfocus(),
                            style: WsType.paragraphMedium.copyWith(color: c.contentPrimary),
                            cursorColor: c.contentPrimary,
                            decoration: InputDecoration.collapsed(hintText: widget.placeholder, hintStyle: WsType.paragraphMedium.copyWith(color: c.contentTertiary)),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (widget.loading) const Padding(padding: EdgeInsets.symmetric(horizontal: WsSpace.s200), child: _SearchSpinner()),
                  if (clear)
                    WsIconButton(
                      icon: Icons.close_rounded,
                      semanticLabel: 'Clear search',
                      kind: WsIconButtonKind.tertiary,
                      size: WsButtonSize.xsmall,
                      tapTargetSize: widget.tapTargetSize,
                      onPressed: () {
                        _ctrl.clear();
                        widget.onChanged?.call('');
                        // The button goes away with the text, so focus returns to the field instead of the page.
                        _focus.requestFocus();
                      },
                    ),
                ]),
              ),
            ),
          ),
        ),
      );
    });
  }
}

/// The active search header: the search pill (focused on open) with one round way out, either a
/// back button before it ([onBack]) or a close button after it ([onClose]), never both, with the same metrics, padding and type as the sheet header (`WsSheetHeader`), and an
/// optional hairline under it once results scroll.
class WsSearchHeader extends StatelessWidget {
  /// Creates a search header; the field takes the remaining width.
  const WsSearchHeader({
    super.key,
    this.onClose,
    this.onBack,
    this.divider = false,
    this.controller,
    this.focusNode,
    this.placeholder = 'Search Wall Street',
    this.recent = const [],
    this.suggestions = const [],
    this.loading = false,
    this.onChanged,
    this.onSubmitted,
    this.onSuggestionSelected,
    this.onClearRecent,
    this.autofocus = true,
    this.tapTargetSize,
  })  : assert(onBack != null || onClose != null, 'WsSearchHeader needs a way out: onBack or onClose'),
        assert(tapTargetSize == null || tapTargetSize >= wsMinTapTarget, 'tapTargetSize must be at least 44');

  /// Closes search from a round close button ("Close search") at the end. Ignored when [onBack]
  /// is set, since the back button is then the way out.
  final VoidCallback? onClose;

  /// Exits search from a round back button ("Back") at the start; replaces the close button.
  final VoidCallback? onBack;

  /// Shows a `border-opaque` hairline under the header, e.g. once results scroll.
  final bool divider;

  /// See [WsSearchField.controller].
  final TextEditingController? controller;

  /// See [WsSearchField.focusNode].
  final FocusNode? focusNode;

  /// See [WsSearchField.placeholder].
  final String placeholder;

  /// See [WsSearchField.recent].
  final List<String> recent;

  /// See [WsSearchField.suggestions].
  final List<WsSearchSuggestion> suggestions;

  /// See [WsSearchField.loading].
  final bool loading;

  /// See [WsSearchField.onChanged].
  final ValueChanged<String>? onChanged;

  /// See [WsSearchField.onSubmitted].
  final ValueChanged<String>? onSubmitted;

  /// See [WsSearchField.onSuggestionSelected].
  final ValueChanged<WsSearchSuggestion>? onSuggestionSelected;

  /// See [WsSearchField.onClearRecent].
  final VoidCallback? onClearRecent;

  /// Focuses the field when the header opens.
  final bool autofocus;

  /// Minimum hit area of the back, close and clear buttons in each dimension, at least 44; the
  /// buttons keep their size, centered. Null keeps the default 44 by 44.
  final double? tapTargetSize;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Padding(
        padding: const EdgeInsets.all(WsSpace.s300),
        child: Row(children: [
          if (onBack != null) ...[
            WsIconButton(icon: Icons.arrow_back_rounded, semanticLabel: 'Back', onPressed: onBack, size: WsButtonSize.small, tapTargetSize: tapTargetSize),
            const SizedBox(width: WsSpace.s100),
          ],
          Expanded(
            child: WsSearchField(
              controller: controller,
              focusNode: focusNode,
              placeholder: placeholder,
              recent: recent,
              suggestions: suggestions,
              loading: loading,
              onChanged: onChanged,
              onSubmitted: onSubmitted,
              onSuggestionSelected: onSuggestionSelected,
              onClearRecent: onClearRecent,
              autofocus: autofocus,
              tapTargetSize: tapTargetSize,
            ),
          ),
          // The field's own clear button shows while there is text, so a second X never sits next to
          // it when back is the way out.
          if (onBack == null) ...[
            const SizedBox(width: WsSpace.s100),
            WsIconButton(icon: Icons.close_rounded, semanticLabel: 'Close search', onPressed: onClose, size: WsButtonSize.small, tapTargetSize: tapTargetSize),
          ],
        ]),
      ),
      AnimatedContainer(duration: context.wsDuration(WsDuration.fast), curve: WsEasing.standard, height: 1, color: divider ? c.borderOpaque : c.borderOpaque.withValues(alpha: 0)),
    ]);
  }
}
