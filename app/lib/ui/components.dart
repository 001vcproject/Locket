import 'dart:ui' show ImageFilter;

import 'package:flutter/services.dart' show HapticFeedback;

import 'package:material_ui/material_ui.dart';

import '../core/money.dart';
import '../core/settings.dart';
import '../core/theme.dart';
import 'motion.dart';

/// Shared UI components (step 3.3, R-050). Content is opaque,
/// chrome (tab bar, sheets) is glass. Light theme only, fa-IR RTL.

/// Ambient gradient mesh behind every screen (prototype, R-064):
/// peach glow top-left, periwinkle/indigo top-right, pale lavender
/// base. Without it the glass surfaces had nothing to refract and
/// the shell read as flat white cards on grey.
class AmbientBackground extends StatelessWidget {
  const AmbientBackground({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const RepaintBoundary(child: CustomPaint(painter: _AmbientPainter())),
      child,
    ],
  );
}

class _AmbientPainter extends CustomPainter {
  const _AmbientPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            LocketColors.meshBaseTop,
            LocketColors.meshBaseMid,
            LocketColors.meshBaseBottom,
          ],
        ).createShader(rect),
    );
    void glow(Offset center, double radius, Color color, double alpha) {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: alpha),
              color.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: center, radius: radius)),
      );
    }

    glow(
      Offset(size.width * 0.02, -size.height * 0.04),
      size.width * 0.95,
      LocketColors.meshPeach,
      0.20,
    );
    glow(
      Offset(size.width * 1.02, -size.height * 0.06),
      size.width * 1.05,
      LocketColors.meshPeriwinkle,
      0.17,
    );
    glow(
      Offset(size.width * 0.85, size.height * 0.42),
      size.width * 0.8,
      LocketColors.meshLavender,
      0.10,
    );
    glow(
      Offset(size.width * 0.05, size.height * 0.78),
      size.width * 0.75,
      LocketColors.meshMint,
      0.10,
    );
  }

  @override
  bool shouldRepaint(_AmbientPainter old) => false;
}

/// Tinted squircle icon chip (prototype): soft fill, saturated icon.
class LocketIconChip extends StatelessWidget {
  const LocketIconChip({
    super.key,
    required this.icon,
    this.color = LocketColors.accent,
    this.size = 42,
  });
  final IconData icon;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.13),
      borderRadius: BorderRadius.circular(size * 0.32),
    ),
    child: Icon(icon, size: size * 0.55, color: color),
  );
}

/// Regular glass surface: blur + white tint + hairline edge.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.radius = 28,
    this.borderRadius,
    this.tintAlpha = 0.66,
    this.blurSigma = 12,
  });

  final Widget child;
  final double radius;

  /// Overrides [radius] when corners differ (sheet: top corners only).
  final BorderRadius? borderRadius;
  final double tintAlpha;
  final double blurSigma;

  @override
  Widget build(BuildContext context) {
    final borderRadius = this.borderRadius ?? BorderRadius.circular(radius);
    // Reduce transparency (Settings, design system 11): glass
    // becomes opaque white with no backdrop blur. The toggle used
    // to change nothing (audit). System high contrast selects the
    // same solid tier (11.2); it was ignored (audit).
    final highContrast = MediaQuery.highContrastOf(context);
    return ValueListenableBuilder<bool>(
      valueListenable: reduceTransparencySetting,
      builder: (context, reduce, _) =>
          _surface(borderRadius, reduce || highContrast),
    );
  }

  Widget _surface(BorderRadius borderRadius, bool reduceTransparency) {
    final content = Container(
      decoration: BoxDecoration(
        color: LocketColors.onColor.withValues(
          alpha: reduceTransparency ? 1 : tintAlpha,
        ),
        borderRadius: borderRadius,
        border: Border.all(color: LocketColors.onColor.withValues(alpha: 0.75)),
      ),
      child: child,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: [
          BoxShadow(
            color: LocketColors.shadowInk.withValues(alpha: 0.10),
            offset: const Offset(0, 8),
            blurRadius: 24,
            blurStyle: BlurStyle.outer,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: reduceTransparency
            ? content
            : BackdropFilter(
                filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
                child: content,
              ),
      ),
    );
  }
}

/// Explicit 2dp focus ring (design system 7/10/12). The Material
/// button focus overlay did not paint in the audit screenshots
/// (Tab frames were pixel-identical to rest), so keyboard focus
/// gets a ring that cannot silently disappear. It watches
/// descendant focus without adding a Tab stop of its own.
class LocketFocusRing extends StatefulWidget {
  const LocketFocusRing({
    super.key,
    required this.child,
    this.radius = LocketRadius.md,
  });
  final Widget child;
  final double radius;
  @override
  State<LocketFocusRing> createState() => _LocketFocusRingState();
}

class _LocketFocusRingState extends State<LocketFocusRing> {
  bool _focused = false;
  @override
  Widget build(BuildContext context) {
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (value) => setState(() => _focused = value),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.radius),
          border: Border.all(
            color: _focused ? LocketColors.accent : Colors.transparent,
            width: 2,
          ),
        ),
        child: widget.child,
      ),
    );
  }
}

class LocketTabItem {
  const LocketTabItem(this.icon, this.selectedIcon, this.label);
  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

/// Floating glass tab bar, height 64, 12 from edges (design system §7).
class LocketTabBar extends StatelessWidget {
  const LocketTabBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    this.badges = const [],
  });

  final List<LocketTabItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  /// Attention counts per item (step 10.2: phones had no tab
  /// badges at all, desktop side nav did).
  final List<int> badges;

  @override
  Widget build(BuildContext context) {
    // Wide windows: the bar caps at the 720 content column instead
    // of stretching edge to edge (design system section 10, audit).
    final inset = ((MediaQuery.sizeOf(context).width - 720) / 2).clamp(
      0.0,
      double.infinity,
    );
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(12 + inset, 0, 12 + inset, 12),
        child: GlassSurface(
          radius: LocketRadius.full,
          child: SizedBox(
            height: 66,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final slot = constraints.maxWidth / items.length;
                return Stack(
                  children: [
                    // Step 10.2b: one pill glides between tabs with
                    // the iOS spring instead of each tab fading its
                    // own background in place.
                    AnimatedPositionedDirectional(
                      duration: motionDuration(
                        context,
                        const Duration(milliseconds: 380),
                      ),
                      curve: LocketMotion.spring,
                      start: slot * selectedIndex + 6,
                      width: slot - 12,
                      top: 6,
                      bottom: 6,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [LocketColors.onColor, Color(0xFFEEF3FF)],
                          ),
                          border: Border.all(
                            color: LocketColors.accent.withValues(alpha: 0.12),
                          ),
                          borderRadius: BorderRadius.circular(
                            LocketRadius.full,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: LocketColors.accent.withValues(
                                alpha: 0.20,
                              ),
                              offset: const Offset(0, 4),
                              blurRadius: 12,
                              spreadRadius: -4,
                            ),
                          ],
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (var i = 0; i < items.length; i++)
                          Expanded(
                            // Merged so the label is announced once, not twice
                            // (explicit label plus child text, audit).
                            child: MergeSemantics(
                              child: Semantics(
                                button: true,
                                selected: i == selectedIndex,
                                label: i < badges.length && badges[i] > 0
                                    ? '${items[i].label}، '
                                          '${toPersianDigits('${badges[i]}')} مورد نیازمند توجه'
                                    : null,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(
                                    LocketRadius.full,
                                  ),
                                  focusColor: LocketColors.accent.withValues(
                                    alpha: 0.18,
                                  ),
                                  hoverColor: LocketColors.accent.withValues(
                                    alpha: 0.08,
                                  ),
                                  onTap: () {
                                    if (i != selectedIndex) {
                                      HapticFeedback.selectionClick();
                                    }
                                    onSelected(i);
                                  },
                                  child: LocketFocusRing(
                                    radius: LocketRadius.full,
                                    // Pill glides/fades between tabs instead of
                                    // snapping (R-068 animation audit).
                                    child: Container(
                                      margin: const EdgeInsets.all(6),
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Stack(
                                            clipBehavior: Clip.none,
                                            children: [
                                              AnimatedScale(
                                                scale: i == selectedIndex
                                                    ? 1.12
                                                    : 1,
                                                duration: motionDuration(
                                                  context,
                                                  const Duration(
                                                    milliseconds: 320,
                                                  ),
                                                ),
                                                curve: LocketMotion.pop,
                                                child: Icon(
                                                  i == selectedIndex
                                                      ? items[i].selectedIcon
                                                      : items[i].icon,
                                                  size: 24,
                                                  color: i == selectedIndex
                                                      ? LocketColors.accent
                                                      : LocketColors
                                                            .textSecondary,
                                                ),
                                              ),
                                              if (i < badges.length &&
                                                  badges[i] > 0)
                                                PositionedDirectional(
                                                  end: -10,
                                                  top: -4,
                                                  child: ExcludeSemantics(
                                                    child: Container(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 5,
                                                            vertical: 1,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color:
                                                            LocketColors.danger,
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              LocketRadius.full,
                                                            ),
                                                      ),
                                                      child: Text(
                                                        toPersianDigits(
                                                          '${badges[i]}',
                                                        ),
                                                        style: const TextStyle(
                                                          fontSize: 10,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color: LocketColors
                                                              .onColor,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                          // Tab labels cap at 1.3x text scale and use
                                          // the tabLabel line height (design system
                                          // sections 4.1 and 12); the natural
                                          // Vazirmatn line box overflowed the
                                          // 64-high bar even at 100% (audit).
                                          MediaQuery.withClampedTextScaling(
                                            maxScaleFactor: 1.3,
                                            // Scale down instead of clipping the
                                            // word mid-letter in a narrow bar at
                                            // large text (320dp, audit).
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(
                                                items[i].label,
                                                maxLines: 1,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  height: 1.55,
                                                  fontWeight: FontWeight.w600,
                                                  color: i == selectedIndex
                                                      ? LocketColors.accent
                                                      : LocketColors
                                                            .textSecondary,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Desktop side navigation (step 9.2, design system section 10):
/// 600-1023 a slim rail, 1024+ a labelled sidebar at the start
/// edge (right in RTL). Regular tint, no BackdropFilter: nothing
/// scrolls behind it. Hover, focus ring and click cursor come
/// from InkWell; targets stay 48+.
class LocketSideNav extends StatelessWidget {
  const LocketSideNav({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    required this.expanded,
    this.badges = const [],
  });

  final List<LocketTabItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  /// True: 264 sidebar with labels. False: 80 rail, icon + label.
  final bool expanded;

  /// Attention counts per item (phase-9 audit: desktop chrome
  /// showed no badges, so due reminders/pending senders were
  /// invisible outside Home/More).
  final List<int> badges;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: expanded ? 264 : 80,
      decoration: BoxDecoration(
        color: LocketColors.onColor.withValues(alpha: 0.55),
        border: BorderDirectional(
          end: BorderSide(color: LocketColors.onColor.withValues(alpha: 0.7)),
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: expanded ? 16 : 8,
            vertical: 20,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (expanded) ...[
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'Locket',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: LocketColors.accent,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
              ],
              for (var i = 0; i < items.length; i++) ...[
                MergeSemantics(
                  child: Semantics(
                    button: true,
                    selected: i == selectedIndex,
                    label: i < badges.length && badges[i] > 0
                        ? '${items[i].label}، '
                              '${toPersianDigits('${badges[i]}')} مورد نیازمند توجه'
                        : null,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(LocketRadius.md),
                      focusColor: LocketColors.accent.withValues(alpha: 0.18),
                      hoverColor: LocketColors.accent.withValues(alpha: 0.08),
                      onTap: () => onSelected(i),
                      child: LocketFocusRing(
                        radius: LocketRadius.md,
                        child: AnimatedContainer(
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 200),
                          curve: Curves.easeOutCubic,
                          constraints: const BoxConstraints(minHeight: 52),
                          padding: EdgeInsets.symmetric(
                            horizontal: expanded ? 14 : 4,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: i == selectedIndex
                                ? LocketColors.accentSoft
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(
                              LocketRadius.md,
                            ),
                          ),
                          child: expanded
                              ? Row(
                                  children: [
                                    Icon(
                                      i == selectedIndex
                                          ? items[i].selectedIcon
                                          : items[i].icon,
                                      size: 24,
                                      color: i == selectedIndex
                                          ? LocketColors.accent
                                          : LocketColors.textSecondary,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        items[i].label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: i == selectedIndex
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          color: i == selectedIndex
                                              ? LocketColors.accent
                                              : LocketColors.textPrimary,
                                        ),
                                      ),
                                    ),
                                    if (i < badges.length && badges[i] > 0)
                                      ExcludeSemantics(
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: LocketColors.danger,
                                            borderRadius: BorderRadius.circular(
                                              LocketRadius.full,
                                            ),
                                          ),
                                          child: Text(
                                            toPersianDigits('${badges[i]}'),
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: LocketColors.onColor,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                )
                              : Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      i == selectedIndex
                                          ? items[i].selectedIcon
                                          : items[i].icon,
                                      size: 24,
                                      color: i == selectedIndex
                                          ? LocketColors.accent
                                          : LocketColors.textSecondary,
                                    ),
                                    const SizedBox(height: 2),
                                    MediaQuery.withClampedTextScaling(
                                      maxScaleFactor: 1.3,
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          items[i].label,
                                          maxLines: 1,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: i == selectedIndex
                                                ? LocketColors.accent
                                                : LocketColors.textSecondary,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
              ],
              const Spacer(),
              if (expanded)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'Ctrl+1…5 · Ctrl+F · Ctrl+N · Ctrl+L',
                    style: TextStyle(
                      fontSize: 11,
                      color: LocketColors.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opaque content card, radius lg, hairline separator border.
class LocketCard extends StatelessWidget {
  const LocketCard({super.key, required this.child, this.onTap, this.padding});

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    // R-088 prototype: content cards are pure white elevated;
    // glass is only for navigation/floating chrome.
    final content = Padding(
      padding: padding ?? const EdgeInsets.all(LocketSpace.x4),
      child: child,
    );
    final card = LocketFocusRing(
      radius: LocketRadius.lg,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(LocketRadius.lg),
          boxShadow: [
            BoxShadow(
              color: LocketColors.shadowInk.withValues(alpha: 0.03),
              offset: const Offset(0, 1),
              blurRadius: 2,
            ),
            BoxShadow(
              color: LocketColors.shadowInk.withValues(alpha: 0.09),
              offset: const Offset(0, 8),
              blurRadius: 24,
              spreadRadius: -10,
            ),
          ],
        ),
        child: Material(
          color: LocketColors.surface,
          borderRadius: BorderRadius.circular(LocketRadius.lg),
          child: InkWell(
            borderRadius: BorderRadius.circular(LocketRadius.lg),
            focusColor: LocketColors.accent.withValues(alpha: 0.16),
            hoverColor: LocketColors.accent.withValues(alpha: 0.08),
            onTap: onTap,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(LocketRadius.lg),
                border: Border.all(color: LocketColors.separator),
              ),
              child: content,
            ),
          ),
        ),
      ),
    );
    if (onTap == null) return card;
    // A tappable card is a button for assistive tech, not just a
    // tap action on plain text (audit). Step 10.2b: iOS press dip.
    return Semantics(button: true, child: LocketPressScale(child: card));
  }
}

enum LocketButtonKind { primary, secondary, destructive }

/// 52-high button; loading shows a spinner and blocks taps.
class LocketButton extends StatelessWidget {
  const LocketButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.kind = LocketButtonKind.primary,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final LocketButtonKind kind;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final (bg, fg) = switch (kind) {
      LocketButtonKind.primary => (LocketColors.accent, LocketColors.onColor),
      LocketButtonKind.secondary => (
        LocketColors.sunken,
        LocketColors.textPrimary,
      ),
      LocketButtonKind.destructive => (
        LocketColors.danger,
        LocketColors.onColor,
      ),
    };
    // 52 is a minimum height, never fixed: at 200% text a long label
    // was clipped mid-phrase inside the fixed height (design system
    // section 12, audit). The label wraps and the button grows.
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: LocketPressScale(
        enabled: enabled,
        scale: 0.98,
        child: LocketFocusRing(
          child: FilledButton(
            onPressed: enabled ? onPressed : null,
            style:
                FilledButton.styleFrom(
                  backgroundColor: bg,
                  foregroundColor: fg,
                  disabledBackgroundColor: loading ? bg : LocketColors.sunken,
                  disabledForegroundColor: LocketColors.textSecondary,
                  minimumSize: const Size(0, 52),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(LocketRadius.md),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    fontFamily: 'Vazirmatn',
                  ),
                ).copyWith(
                  // Visible keyboard focus / hover (design system 7);
                  // the default overlay was near-invisible (audit).
                  overlayColor: WidgetStateProperty.resolveWith((states) {
                    final tint = kind == LocketButtonKind.secondary
                        ? LocketColors.accent
                        : LocketColors.onColor;
                    if (states.contains(WidgetState.focused)) {
                      return tint.withValues(alpha: 0.24);
                    }
                    if (states.contains(WidgetState.pressed)) {
                      return tint.withValues(alpha: 0.16);
                    }
                    if (states.contains(WidgetState.hovered)) {
                      return tint.withValues(alpha: 0.10);
                    }
                    return null;
                  }),
                ),
            child: loading
                ? Semantics(
                    label: '$label، در حال انجام',
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: fg,
                      ),
                    ),
                  )
                : Text(label, textAlign: TextAlign.center),
          ),
        ),
      ),
    );
  }
}

/// Sheet chrome close affordance (step 10.2): keyboard and
/// screen-reader users get a labelled way out instead of
/// having to know Esc/back/swipe.
class _SheetCloseRow extends StatelessWidget {
  const _SheetCloseRow({this.grabber = false});
  final bool grabber;
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const SizedBox(width: 48),
        Expanded(
          child: grabber
              ? Center(
                  child: Container(
                    width: 36,
                    height: 5,
                    decoration: BoxDecoration(
                      color: LocketColors.sheetHandle,
                      borderRadius: BorderRadius.circular(LocketRadius.full),
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
        IconButton(
          tooltip: 'بستن',
          icon: const Icon(Icons.close, size: 22),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ],
    );
  }
}

/// Prominent-glass bottom sheet with grabber (design system §7).
Future<T?> showLocketSheet<T>(BuildContext context, {required Widget child}) {
  // Desktop (step 9.2, design system section 10): sheets become
  // centred dialogs capped at 560 instead of a bottom sheet
  // floating in a wide window.
  if (MediaQuery.sizeOf(context).width >= 1024) {
    // Step 10.2b: iOS alert pop instead of the Material fade.
    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'بستن',
      barrierColor: LocketColors.shadowInk.withValues(alpha: 0.32),
      transitionDuration: motionDuration(
        context,
        const Duration(milliseconds: 300),
      ),
      transitionBuilder: locketDialogTransition,
      pageBuilder: (context, _, _) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: GlassSurface(
            radius: 28,
            tintAlpha: 0.95,
            blurSigma: 16,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
              child: Material(
                type: MaterialType.transparency,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _SheetCloseRow(),
                      LocketEntrance(child: child),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    // Wide windows: sheet caps at 560 centred (design system
    // section 10); the Material default let it reach ~670 (audit).
    constraints: const BoxConstraints(maxWidth: 560),
    backgroundColor: Colors.transparent,
    barrierColor: LocketColors.shadowInk.withValues(alpha: 0.32),
    isScrollControlled: true,
    // Step 10.2b: sheet rises and settles with the iOS spring.
    sheetAnimationStyle: AnimationStyle(
      duration: motionDuration(context, const Duration(milliseconds: 420)),
      reverseDuration: motionDuration(
        context,
        const Duration(milliseconds: 300),
      ),
      curve: LocketMotion.spring,
      reverseCurve: Curves.easeInCubic,
    ),
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      // Full-width sheet with top corners only (design system section
      // 7); without the width the sheet shrink-wrapped its content
      // into a floating pill (audit).
      child: SizedBox(
        width: double.infinity,
        child: GlassSurface(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(36)),
          tintAlpha: 0.92,
          blurSigma: 16,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: Material(
                type: MaterialType.transparency,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * 0.9,
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const _SheetCloseRow(grabber: true),
                        const SizedBox(height: LocketSpace.x2),
                        LocketEntrance(child: child),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class LocketEmptyState extends StatelessWidget {
  const LocketEmptyState({
    super.key,
    required this.icon,
    required this.message,
    this.hint,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String message;

  /// Next-step guidance under the message (beta audit: empty
  /// states were a lone card over a huge blank area).
  final String? hint;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(LocketSpace.x6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 32, color: LocketColors.textSecondary),
          const SizedBox(height: LocketSpace.x3),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: LocketColors.textPrimary,
              fontWeight: FontWeight.w600,
              height: 1.7,
            ),
          ),
          if (hint != null) ...[
            const SizedBox(height: LocketSpace.x2),
            Text(
              hint!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: LocketColors.textSecondary,
                height: 1.8,
              ),
            ),
          ],
          if (actionLabel != null) ...[
            const SizedBox(height: LocketSpace.x4),
            // Full-width action like every other primary button; it
            // shrink-wrapped to its label (audit).
            SizedBox(
              width: double.infinity,
              child: LocketButton(label: actionLabel!, onPressed: onAction),
            ),
          ],
        ],
      ),
    );
  }
}

class LocketErrorState extends StatelessWidget {
  const LocketErrorState({super.key, required this.onRetry, this.message});

  final VoidCallback onRetry;
  final String? message;

  @override
  Widget build(BuildContext context) {
    return LocketEmptyState(
      icon: Icons.error_outline,
      message: message ?? 'داده‌ها خوانده نشد.',
      actionLabel: 'دوباره تلاش کنید',
      onAction: onRetry,
    );
  }
}

/// Simple skeleton block for loading rows.
class LocketSkeleton extends StatefulWidget {
  const LocketSkeleton({super.key, this.height = 64});

  final double height;

  @override
  State<LocketSkeleton> createState() => _LocketSkeletonState();
}

class _LocketSkeletonState extends State<LocketSkeleton>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Shimmer unless the owner/system asked for reduced motion;
    // a static grey block read as a broken card (R-068 audit).
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'در حال بارگذاری',
      liveRegion: true,
      child: ExcludeSemantics(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => Container(
            height: widget.height,
            decoration: BoxDecoration(
              color: Color.lerp(
                LocketColors.separator,
                LocketColors.sunken,
                Curves.easeInOut.transform(_controller.value),
              ),
              borderRadius: BorderRadius.circular(LocketRadius.lg),
            ),
          ),
        ),
      ),
    );
  }
}

/// Caps a pushed page (app bar included) at the 720 content column
/// on wide windows (design system section 10). Settings/Gallery
/// capped only their body, so the back arrow and title sat at the
/// far window edge, away from the content (audit).
class LocketWideCap extends StatelessWidget {
  const LocketWideCap({super.key, required this.child});
  final Widget child;
  @override
  // Canvas behind the column too: without it the area outside
  // 720 showed the route's white background against the canvas
  // column (audit screenshot).
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720),
      child: child,
    ),
  );
}

/// Amount with a smaller تومان unit, like the prototype (R-067:
/// the unit was the same size as the number everywhere).
class TomanText extends StatelessWidget {
  const TomanText(
    this.rial, {
    super.key,
    this.style,
    this.hidden = false,
    this.showPlus = false,
  });
  final int rial;
  final TextStyle? style;
  final bool hidden;
  final bool showPlus;
  @override
  Widget build(BuildContext context) {
    final base = style ?? const TextStyle(fontWeight: FontWeight.w700);
    final unitSize = (base.fontSize ?? 14) * 0.58;
    // Step 10.2b: balances count to their new value with the
    // spring instead of snapping; hidden amounts never animate
    // (nothing to count, and no value leaks through motion).
    if (!hidden && !MediaQuery.disableAnimationsOf(context)) {
      return TweenAnimationBuilder<int>(
        tween: IntTween(end: rial),
        duration: LocketMotion.slow,
        curve: LocketMotion.spring,
        builder: (context, value, _) =>
            _tomanText(base, unitSize, value, showPlus),
      );
    }
    final text = _tomanText(base, unitSize, rial, showPlus, hidden: hidden);
    if (!hidden) return text;
    // Hidden amounts announce as words, not bullets (10.2).
    return Semantics(
      label: 'مبلغ پنهان است',
      child: ExcludeSemantics(child: text),
    );
  }

  Widget _tomanText(
    TextStyle base,
    double unitSize,
    int value,
    bool showPlus, {
    bool hidden = false,
  }) => Text.rich(
    TextSpan(
      style: base,
      children: [
        TextSpan(
          text: hidden ? '••••••' : formatToman(value, showPlus: showPlus),
        ),
        TextSpan(
          text: ' تومان',
          style: TextStyle(
            fontSize: unitSize,
            fontWeight: FontWeight.w600,
            // Step 10.2: 0.75 alpha measured <4.5:1 for the
            // small unit text on white; keep it readable.
            color: base.color?.withValues(alpha: 0.92),
          ),
        ),
      ],
    ),
    maxLines: 1,
  );
}
