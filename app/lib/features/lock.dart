import 'package:flutter/services.dart' show KeyDownEvent, LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

import '../core/money.dart';
import '../core/sample_settings.dart';
import '../core/secure_window.dart';
import '../core/theme.dart';
import '../ui/components.dart' show LocketFocusRing;
import 'shell.dart';

/// PIN lock placeholder (R-019). Any 4 digits open the shell for now;
/// real PIN storage, fingerprint, and attempt limits land with the
/// encrypted local database phase (R-044).
/// Maps a physical-keyboard key label to a PIN digit. Persian and
/// Arabic-Indic digits count too: on a Persian Windows keyboard the
/// digit row reports «۱»..«۹», and only Latin labels were accepted,
/// so keyboard entry silently did nothing (audit).
String? pinDigitForKeyLabel(String label) {
  const persian = '۰۱۲۳۴۵۶۷۸۹';
  const arabic = '٠١٢٣٤٥٦٧٨٩';
  if (label.length != 1) return null;
  if ('0123456789'.contains(label)) return label;
  final p = persian.indexOf(label);
  if (p >= 0) return '$p';
  final a = arabic.indexOf(label);
  if (a >= 0) return '$a';
  return null;
}

final _numpadDigits = {
  LogicalKeyboardKey.numpad0: '0',
  LogicalKeyboardKey.numpad1: '1',
  LogicalKeyboardKey.numpad2: '2',
  LogicalKeyboardKey.numpad3: '3',
  LogicalKeyboardKey.numpad4: '4',
  LogicalKeyboardKey.numpad5: '5',
  LogicalKeyboardKey.numpad6: '6',
  LogicalKeyboardKey.numpad7: '7',
  LogicalKeyboardKey.numpad8: '8',
  LogicalKeyboardKey.numpad9: '9',
};

/// Visible keyboard focus / hover on PIN keys (design system 7);
/// the default overlay was near-invisible (audit).
final _keyOverlay = WidgetStateProperty.resolveWith<Color?>(
  (states) => states.contains(WidgetState.focused)
      ? LocketColors.accent.withValues(alpha: 0.18)
      : states.contains(WidgetState.hovered)
      ? LocketColors.accent.withValues(alpha: 0.08)
      : null,
);

class PinLockPage extends StatefulWidget {
  const PinLockPage({super.key});

  @override
  State<PinLockPage> createState() => _PinLockPageState();
}

class _PinLockPageState extends State<PinLockPage> {
  String _pin = '';

  @override
  void initState() {
    super.initState();
    // No screenshots / recents preview of the PIN page
    // (design system 12, audit).
    SecureWindow.acquire();
  }

  @override
  void dispose() {
    SecureWindow.release();
    super.dispose();
  }

  void _press(String digit) {
    // Length follows the Settings choice (4 or 6, R-019); it was
    // hard-coded to 4, so choosing 6 changed nothing (audit).
    if (_pin.length >= samplePinLength.value) return;
    setState(() => _pin += digit);
    if (_pin.length == samplePinLength.value) {
      Navigator.of(
        context,
      ).pushReplacement(MaterialPageRoute(builder: (_) => const LocketShell()));
    }
  }

  void _backspace() {
    if (_pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    // Physical keyboard entry (Windows; design system section 12):
    // digits and Backspace work without touching the pad. The pad
    // alone left keyboard users with no way in (audit).
    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        final digit =
            _numpadDigits[event.logicalKey] ??
            pinDigitForKeyLabel(event.logicalKey.keyLabel);
        if (digit != null) {
          _press(digit);
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.backspace ||
            event.logicalKey == LogicalKeyboardKey.delete) {
          _backspace();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Scaffold(
        body: SafeArea(
          // Centered when it fits, scrollable when it does not: in
          // landscape height the fixed column overflowed by 94dp
          // (audit).
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Compact on short screens (320x568 at 200% text):
              // the taller prototype header pushed the keypad
              // below the fold (R-064).
              final compact = constraints.maxHeight < 680;
              final iconSize = compact ? 54.0 : 78.0;
              final keyCell = compact ? 68.0 : 84.0;
              final keySize = compact ? 58.0 : 72.0;
              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // Solid accent lock squircle, neutral shadow (R-065).
                      Container(
                        width: iconSize,
                        height: iconSize,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(iconSize * 0.34),
                          color: LocketColors.accent,
                          boxShadow: [
                            BoxShadow(
                              color: LocketColors.shadowInk.withValues(
                                alpha: 0.18,
                              ),
                              offset: const Offset(0, 10),
                              blurRadius: 22,
                              spreadRadius: -6,
                            ),
                          ],
                        ),
                        child: Icon(
                          Icons.lock_outline,
                          size: iconSize * 0.46,
                          color: LocketColors.onColor,
                        ),
                      ),
                      SizedBox(height: compact ? 12 : LocketSpace.x5),
                      const Text(
                        'رمز ورود را وارد کنید',
                        style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: LocketSpace.x2),
                      const Text(
                        'برای ورود به لاکت',
                        style: TextStyle(color: LocketColors.textSecondary),
                      ),
                      const SizedBox(height: LocketSpace.x5),
                      // Dots fill left to right and the keypad keeps phone order
                      // (1-2-3 top row, backspace bottom-right, fingerprint slot
                      // bottom-left) even in RTL: design system section 7 and the
                      // prototype. The audit found backspace bottom-left and
                      // dots filling right to left.
                      // PIN digits cap at 1.3x text scale (design system 12).
                      MediaQuery.withClampedTextScaling(
                        maxScaleFactor: 1.3,
                        child: Directionality(
                          textDirection: TextDirection.ltr,
                          child: Column(
                            children: [
                              // Screen readers hear how many digits are
                              // in, never which ones (design system 12).
                              Semantics(
                                liveRegion: true,
                                label:
                                    '${toPersianDigits('${_pin.length}')} رقم '
                                    'از ${toPersianDigits('${samplePinLength.value}')} '
                                    'رقم وارد شده',
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    for (
                                      var i = 0;
                                      i < samplePinLength.value;
                                      i++
                                    )
                                      AnimatedScale(
                                        scale: i < _pin.length ? 1.25 : 1,
                                        duration: const Duration(
                                          milliseconds: 180,
                                        ),
                                        curve: Curves.easeOutBack,
                                        child: Container(
                                          width: 14,
                                          height: 14,
                                          margin: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                          ),
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: i < _pin.length
                                                ? LocketColors.accent
                                                : LocketColors.sunken,
                                            border: Border.all(
                                              color: LocketColors.textSecondary,
                                              width: 1.2,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              SizedBox(height: compact ? 16 : LocketSpace.x6),
                              for (final row in [
                                ['1', '2', '3'],
                                ['4', '5', '6'],
                                ['7', '8', '9'],
                                ['', '0', 'back'],
                              ])
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    for (final key in row)
                                      SizedBox(
                                        width: keyCell,
                                        height: keyCell,
                                        child: key.isEmpty
                                            ? const SizedBox.shrink()
                                            : Center(
                                                child: LocketFocusRing(
                                                  radius: LocketRadius.full,
                                                  child: key == 'back'
                                                      ? IconButton(
                                                          tooltip: 'پاک کردن',
                                                          // Disabled (dimmed) until a
                                                          // digit exists (audit).
                                                          onPressed:
                                                              _pin.isEmpty
                                                              ? null
                                                              : _backspace,
                                                          icon: const Icon(
                                                            Icons
                                                                .backspace_outlined,
                                                          ),
                                                          style: IconButton.styleFrom(
                                                            fixedSize:
                                                                const Size(
                                                                  72,
                                                                  72,
                                                                ),
                                                            backgroundColor:
                                                                LocketColors
                                                                    .onColor
                                                                    .withValues(
                                                                      alpha:
                                                                          0.8,
                                                                    ),
                                                            foregroundColor:
                                                                LocketColors
                                                                    .textPrimary,
                                                            disabledBackgroundColor:
                                                                LocketColors
                                                                    .surface,
                                                            // textDisabled, not the
                                                            // separator colour: the
                                                            // disabled backspace was
                                                            // almost invisible (audit).
                                                            disabledForegroundColor:
                                                                LocketColors
                                                                    .textDisabled,
                                                          ).copyWith(overlayColor: _keyOverlay),
                                                        )
                                                      : TextButton(
                                                          onPressed: () =>
                                                              _press(key),
                                                          style:
                                                              TextButton.styleFrom(
                                                                fixedSize: Size(
                                                                  keySize,
                                                                  keySize,
                                                                ),
                                                                backgroundColor:
                                                                    LocketColors
                                                                        .onColor
                                                                        .withValues(
                                                                          alpha:
                                                                              0.8,
                                                                        ),
                                                                foregroundColor:
                                                                    LocketColors
                                                                        .textPrimary,
                                                                shape:
                                                                    const CircleBorder(),
                                                              ).copyWith(
                                                                overlayColor:
                                                                    _keyOverlay,
                                                              ),
                                                          child: Text(
                                                            toPersianDigits(
                                                              key,
                                                            ),
                                                            style:
                                                                const TextStyle(
                                                                  fontSize: 28,
                                                                ),
                                                          ),
                                                        ),
                                                ),
                                              ),
                                      ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
