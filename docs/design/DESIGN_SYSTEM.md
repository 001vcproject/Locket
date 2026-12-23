# Locket Design System

Version 1.0, 2026-12-23. Light theme only. fa-IR, right to left. Android first, Windows second.
Tokens live in `tokens.dart`. Where this text and the code disagree, the code wins for values.

**Verification status.** Contrast ratios and spring figures were computed. Repository dates and licenses were read from shallow clones. No Flutter SDK was available: `tokens.dart` and the snippets here are **not compiled**, and no effect was tested on a device. Frame-time targets are targets, not measurements.

Units: dp = Flutter logical pixel. "Start" = right and "end" = left in this RTL app.

---

## 0. References and building blocks

Dates are the last commit on the default branch.

| Repository | License, last commit | Locket takes | Locket does not take |
|---|---|---|---|
| [sdegenaar/liquid_glass_widgets](https://github.com/sdegenaar/liquid_glass_widgets) | MIT, 2026-12-23 | Study only: quality tiers, tab bar behaviour | The dependency and its shaders: large surface, fast-moving, its own look |
| [whynotmake-it/flutter_liquid_glass](https://github.com/whynotmake-it/flutter_liquid_glass) | Apache-2.0, 2026-11-27 | Study only: how rim light reads | `liquid_glass_renderer` (1.0.0-dev.3): needs Impeller and Flutter GPU, no Windows |
| [flutter/packages](https://github.com/flutter/packages): `material_ui`, `cupertino_ui` | BSD-style, 2026-12-23 | `material_ui` for ThemeData; `cupertino_ui` for scroll physics and text selection | Stock Material look; stock Cupertino bars |
| [forus-labs/forui](https://github.com/forus-labs/forui) | MIT, 2026-12-20 | Study only: minimal component states | The kit: second theming system |
| [notDmDrl/pull_down_button](https://github.com/notDmDrl/pull_down_button) | MIT, 2026-05-20 | Study only: iOS pull-down menu anatomy | The dependency (still 1.0.0-beta.0) |
| [fujidaiti/smooth_sheets](https://github.com/fujidaiti/smooth_sheets) 1.4.0 | MIT, 2026-12-15 | **Dependency**: detents, drag and scroll handoff | Its default visuals |
| [whynotmake-it/rivership](https://github.com/whynotmake-it/rivership): `motor`, `heroine` | MIT, 2026-12-19 | Study only: spring and hero patterns | Dependencies: SDK springs suffice; `heroine` is 1.0.0-dev |
| [gskinner/flutter_animate](https://github.com/gskinner/flutter_animate) | BSD-3, **2024-11-25** | Nothing | Stale for two years, duration and curve based |
| [Iteo/theme_tailor](https://github.com/Iteo/theme_tailor) | MIT, 2026-11-03 | Nothing yet; candidate if themes multiply | Code generation for one theme |
| [btwld/mix](https://github.com/btwld/mix) | BSD-3, 2026-11-24 | Nothing | A second styling language |
| [phosphor-icons/flutter](https://github.com/phosphor-icons/flutter) | MIT, 2026-01-06 | **Font files** Regular and Fill | The Dart package: it subclasses `IconData`, [final since Flutter 3.44](https://docs.flutter.dev/release/breaking-changes/icondata-class-marked-final), and mirrors every glyph in RTL |
| [lucide-icons/lucide](https://github.com/lucide-icons/lucide) | ISC, 2026-12-22 | Nothing; fallback set | No fill variants for the selected tab |
| [FatulM/shamsi_date](https://github.com/FatulM/shamsi_date) 2.0.0 | BSD-3, 2026-07-16 | **Dependency**: Jalali conversion and month lengths | Its UI strings; digits are converted by Locket |
| [rastikerdar/vazirmatn](https://github.com/rastikerdar/vazirmatn) | OFL 1.1, 2023-05-01 | **Bundled** 400, 500, 700 | Other weights. Old commit date, but a finished font |
| [JetBrains/JetBrainsMono](https://github.com/JetBrains/JetBrainsMono) | OFL 1.1, 2025-01-31 | **Bundled** Regular, secrets only | Any prose use |
| [ali2000hos/persian-writing](https://github.com/ali2000hos/persian-writing) | MIT, 2026-12-22 | Writing and RTL rules (§9) | Document-format tooling |

Token system: Flutter's own `ThemeExtension` plus Dart constants. Number formatting: written here (§9.4), no dependency.

---

## 1. Design principles

1. **Content is opaque, chrome is glass.**
   Do: a floating glass tab bar over a white transaction list. Don't: glass transaction rows.
2. **One primary action per screen.**
   Do: one filled button «ثبت دسته» on transaction detail. Don't: filled «ذخیره» beside filled «حذف».
3. **Numbers are the interface.**
   Do: tabular digits, unit always shown, sign plus icon plus colour. Don't: green or red as the only clue.
4. **Motion explains where things came from.**
   Do: the account card grows into the account header. Don't: decorative bouncing on load.
5. **Secrets stay quiet.**
   Do: masked by default, reveal for 20 s. Don't: show a password because the screen opened.

---

## 2. Colour

One accent. Module identity comes from icons and titles, not colour.

| Token | Hex | Use | on surface | on canvas |
|---|---|---|---|---|
| `bgCanvas` | #F4F5F7 | screen background | | |
| `bgSurface` | #FFFFFF | cards, lists, fields | | |
| `bgSunken` | #ECEEF2 | segmented track, secondary button, skeleton | | |
| `bgScrim` | #0B1526 at 32% | behind sheets and dialogs | | |
| `textPrimary` | #14161A | titles, values, expense amounts | 18.11 | 16.60 |
| `textSecondary` | #474D57 | supporting text | 8.51 | 7.80 |
| `textTertiary` | #5F6672 | timestamps, hints; opaque surfaces only | 5.78 | 5.30 |
| `textDisabled` | #9AA0AB | disabled only (WCAG exempt) | 2.63 | 2.41 |
| `accent` | #1F5FD6 | primary fill, links, focus ring | 5.73 | 5.25 |
| `accentPressed` | #184BAA | pressed primary | 8.00 | 7.33 |
| `accentStrong` | #0E3A91 | accent text and icons on glass | 10.33 | 9.47 |
| `accentSoft` | #E8EFFD | selected chip, tab indicator | | |
| `positive` / `positiveSoft` | #0C6B41 / #E3F4EC | income, success | 6.57 | 6.03 |
| `danger` / `dangerSoft` | #B3261E / #FCEBEA | errors, destructive | 6.54 | 5.99 |
| `dangerStrong` | #8C1D18 | danger text on glass | 9.11 | 8.36 |
| `warning` / `warningSoft` | #855000 / #FFF2D9 | discrepancy, due soon | 6.68 | 6.12 |
| `separator` | #E3E5EA | decorative dividers | | |
| `borderControl` | #7A818E | field and toggle borders (3:1 needed) | 3.92 | 3.59 |

White text: on `accent` 5.73, on `accentPressed` 8.00, on `danger` 6.54. Every text token above also passes 4.5:1 on each `*Soft` fill (lowest is `tertiary` on `bgSunken`, 4.98).

Rules: expenses are `textPrimary` with «−»; income is `positive` with «+»; `danger` is never used for an ordinary expense.

---

## 3. Glass material

### 3.1 Levels

| Property | subtle | regular | prominent |
|---|---|---|---|
| Blur sigma (x = y) | 12 | 20 | 28 |
| White tint alpha | 0.72 | 0.80 | 0.92 |
| Saturation of backdrop | 1.4 | 1.6 | 1.2 |
| Outer edge, 1 dp, #14161A | 6% | 8% | 10% |
| Rim highlight, white, top / 45% / bottom | 70 / 10 / 35% | 90 / 15 / 45% | 100 / 20 / 50% |
| Shadow #0B1526 (alpha, y, blur) | 6%, 4, 12 | 10%, 8, 24 | 16%, 16, 48 |
| Where | app bar after scroll; pinned date header | tab bar, floating toolbar, glass button, floating search, Windows sidebar (no blur) | bottom sheet, dialog, toast, menu |
| Allowed content | `textPrimary`, `accentStrong`, `dangerStrong` | the same plus `textSecondary` | all text tokens |

Never glass: list rows, cards, chips, text fields, PIN keys, charts, anything inside a scrolling list, glass on glass.

### 3.2 Contrast over the worst backdrop

Computed with pure black behind the tint, which is darker than any real content.

| Level | Resulting fill | primary | secondary | accentStrong |
|---|---|---|---|---|
| subtle | #B8B8B8 | 9.09 | 4.27 (**not allowed**) | 5.19 |
| regular | #CCCCCC | 11.28 | 5.30 | 6.43 |
| prominent | #EBEBEB | 15.14 | 7.11 | 8.63 |
| solid fallback (0.97) | #F7F7F7 | 16.96 | 7.97 | 9.67 |

`accent` falls to 2.87 on subtle and 3.57 on regular, so use `accentStrong` there. `borderControl` fails 3:1 on subtle and regular: no outlined controls on those levels.

### 3.3 Flutter recipe

Layer order: outer shadow → superellipse clip → `BackdropFilter` (blur, then saturation) → white tint → content → rim and edge painted on top.

The shadow uses `BlurStyle.outer`. A normal `BoxShadow` also paints under the translucent fill and turns the glass grey.

```dart
class GlassSurface extends StatelessWidget {
  const GlassSurface({super.key, required this.spec, required this.radius,
      required this.tier, required this.child});
  final GlassSpec spec;
  final double radius;
  final GlassTier tier;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).extension<LocketColors>()!;
    final r = BorderRadius.circular(radius);
    Widget body = CustomPaint(
      foregroundPainter: _RimPainter(spec, r, c),
      child: ColoredBox(
        color: c.glassTint.withValues(alpha: spec.tintFor(tier)),
        child: child,
      ),
    );
    final filter = spec.filterFor(tier);
    if (filter != null) {
      body = BackdropFilter.grouped(filter: filter, child: body);
    }
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: RoundedSuperellipseBorder(borderRadius: r),
        shadows: [BoxShadow(
          color: c.shadow.withValues(alpha: spec.shadowAlpha),
          offset: Offset(0, spec.shadowY),
          blurRadius: spec.shadowBlur,
          blurStyle: BlurStyle.outer,
        )],
      ),
      child: ClipRSuperellipse(borderRadius: r, child: body),
    );
  }
}

class _RimPainter extends CustomPainter {
  _RimPainter(this.spec, this.radius, this.c);
  final GlassSpec spec;
  final BorderRadius radius;
  final LocketColors c;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = c.glassEdge.withValues(alpha: spec.edgeAlpha);
    canvas.drawRSuperellipse(radius.toRSuperellipse(rect.deflate(0.5)), edge);
    Color w(double a) => c.glassHighlight.withValues(alpha: a);
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: const [0, 0.45, 1],
        colors: [w(spec.highlightTop), w(spec.highlightMid), w(spec.highlightBottom)],
      ).createShader(rect);
    canvas.drawRSuperellipse(radius.toRSuperellipse(rect.deflate(1.5)), rim);
  }

  @override
  bool shouldRepaint(_RimPainter old) => old.spec != spec || old.radius != radius;
}
```

Implementation rules:

- Wrap each screen in one `BackdropGroup` so non-overlapping bars share a backdrop read. A surface that overlaps another glass surface must use a plain `BackdropFilter`.
- Never put a `BackdropFilter` under `Opacity` or `FadeTransition`; the blur then samples the wrong layer. Fade glass by animating tint alpha, and fade only its content with opacity.
- Do not animate sigma. Superellipse shapes may render as ordinary rounded rectangles on some backends; that is acceptable.

**Not achievable within these constraints:** true lensing and refraction, and droplet merging. They need fragment shaders that are not dependable across weak Android GPUs and Windows. The closest alternative is what is specified: blur, saturation and a directional rim.

---

## 4. Type, space, shape, depth

### 4.1 Type scale

Vazirmatn. Its natural line box is 1.56 × size, so no style goes below 1.45. Letter spacing is 0 everywhere. No italic, no synthetic bold.

| Style | Size | Weight | Height | Digits | Role |
|---|---|---|---|---|---|
| display / amountHero | 32 | 700 | 1.45 | tabular | total balance |
| titleLarge | 24 | 700 | 1.50 | | screen title |
| title | 18 | 700 | 1.55 | | card and section title, dialog |
| bodyLarge | 16 | 400 | 1.75 | | note body, row title |
| body | 15 | 400 | 1.70 | | default |
| button | 16 | 500 | 1.55 | | buttons |
| label | 14 | 500 | 1.60 | | chips, field labels |
| caption | 12 | 400 | 1.65 | | timestamps; minimum size |
| tabLabel | 12 | 500 | 1.55 | | tab bar |
| amount | 16 | 700 | 1.55 | tabular | row amounts |
| totp | 28 | 500 | 1.50 | tabular | TOTP codes |
| pinDigit | 28 | 400 | 1.50 | tabular | PIN pad |
| secret | 16 | 400 | 1.60 | mono | passwords, tokens |

`FontFeature.tabularFigures()` covers Persian digits in Vazirmatn (checked in the font: all ten `.tnum` glyphs share one width). Without it they differ widely, so amounts jitter.

### 4.2 Spacing (4 pt grid)

4, 8, 12, 16, 20, 24, 32, 40, 48, 64. Screen side padding 16 (24 at width ≥ 600). Card padding 16. Between cards 12. Between sections 24. The single off-grid value is `pinDot` 14.

### 4.3 Radius

xs 8, sm 12, md 16, lg 22, xl 28, sheet 36 (top corners), full (capsule). Nested radius = outer radius − padding, minimum 8.

### 4.4 Elevation

| Level | y, blur, alpha (#0B1526) | Use |
|---|---|---|
| e0 | none | list rows, grouped lists |
| e1 | 1, 2, 4% | cards on canvas |
| e2 | 4, 12, 6% | segmented thumb, dragged row |
| e3 | 8, 24, 10% | opaque fallback for regular glass |
| e4 | 16, 48, 16% | opaque sheet, dialog |

---

## 5. Iconography

- Phosphor Regular, 24 dp (20 inline, 32 in empty states). Selected tab uses Fill. Touch area 48.
- Icons never stand alone for destructive or unfamiliar actions; add a label. Every icon-only button has a Persian `Semantics` label and a Windows tooltip.
- All glyphs are declared in `LocketIcons`. Add new ones there, with the codepoint taken from the Phosphor font.

| Mirrors in RTL | Does not mirror |
|---|---|
| back, disclosure chevron, send, sign out, checklist, backspace | home, lock, search, clock, refresh, check, copy, eye, fingerprint, money in/out arrows, logos, digits |

Back points right. Disclosure points left. In a Jalali month picker "previous" points right and "next" points left. Countdown rings run clockwise. Progress bars fill from right to left.

---

## 6. Motion

### 6.1 Springs (mass 1)

| Token | Stiffness | Damping | ζ | Settles | Overshoot | Used for |
|---|---|---|---|---|---|---|
| press | 600 | 40 | 0.82 | 291 ms | 1.2% | press down and release |
| selection | 420 | 34 | 0.83 | 344 ms | 0.9% | tab indicator, segmented thumb, toggle |
| page | 340 | 36 | 0.98 | 378 ms | 0% | routes, matched geometry |
| sheet | 380 | 36 | 0.92 | 304 ms | 0% | sheet detents |
| pop | 500 | 34 | 0.76 | 322 ms | 2.5% | dialog, toast, menu |
| list | 300 | 34 | 0.98 | 409 ms | 0% | insert, remove, reorder |
| number | 200 | 28 | 0.99 | 512 ms | 0% | rolling balances |

Opacity and colour use curves, never springs: 120 ms or 200 ms `easeOutCubic`; exits `easeInCubic`.

**Interruption.** Press, toggle, sheet and swipe use `controller.animateWith(SpringSimulation(spring, controller.value, target, velocity))`, so a new gesture keeps the current velocity. Use `AnimationController.unbounded` so overshoot is not clamped. Route transitions sample a spring as a curve (`SpringCurve`): they reverse cleanly but do not carry velocity.

### 6.2 Behaviours

| Interaction | Specification | Reduced motion |
|---|---|---|
| Press | scale 0.97 (0.94 for icon buttons, chips, keys), overlay 8%. Glass buttons also self-blur, `ImageFiltered` sigma 0.6 on the label only | overlay only |
| Push / pop | new page slides from the end (left) side; old page shifts 25% toward start. 380 / 320 ms | 120 ms cross-fade |
| Matched geometry | `Hero` with `createRectTween`: account card → account header; row amount → detail amount; note card → editor | cross-fade, no flight |
| Sheet | detents 50% and 92%; follows the finger; past the top, `rubberBandOffset` (0.55). Dismiss if dragged down > 33% of its height or velocity > 700 dp/s | appears with 120 ms fade; drag still works |
| Dialog | scale 0.92 → 1 with `pop`; scrim 200 ms | 120 ms fade |
| List insert | height and fade with `list`; first load staggers 30 ms for at most 8 rows, translating 8 dp. Never re-stagger on scroll | instant insert with 120 ms fade |
| List remove | row slides toward the end side, then collapses | fade |
| Balance change | per-digit vertical roll with `number`, up if higher, down if lower. Not on first load | 120 ms cross-fade |
| TOTP ring | linear sweep computed from wall-clock time: `period - (epochSeconds % period)`. Last 5 s: `danger`, one 1.04 pulse per second | steps once per second, no pulse |
| TOTP rollover | digits rise 8 dp and fade in, 20 ms apart | 120 ms cross-fade |
| Wrong PIN | dots shake 8 dp, two cycles, 320 ms | dots turn `danger`, message shown |
| Skeleton | opacity 0.6 ↔ 1, 900 ms | static |

Reduced motion = `MediaQuery.disableAnimations`, or `accessibleNavigation`, or the in-app setting «کاهش حرکت» (needed on Windows).

Haptics (Android): `selectionClick` on segmented and picker, `lightImpact` on toggle and copy, `heavyImpact` on wrong PIN.

---

## 7. Components

Common rules. Pressed: §6.2. Disabled: `textDisabled` content, `bgSunken` fill, no shadow, not focusable. Focus (keyboard): 2 dp ring, 2 dp outside the shape; `focusRing` on opaque surfaces, `accentStrong` on glass (`accent` is only 2.87:1 on subtle). Hover: `hoverOverlay`. "n/a" means the state cannot occur.

| Component | Default anatomy | Pressed | Disabled | Loading | Error | Empty |
|---|---|---|---|---|---|---|
| **Glass tab bar** | regular glass capsule, height 64, 12 from edges and above the gesture inset. Four items: «خانه»، «حساب‌ها»، «دفترچه»، «گاوصندوق». Selected: Fill icon, `accentStrong`, `accentSoft` capsule that slides | icon 0.94 | n/a | n/a | badge dot, `danger` 8 dp, plus semantics count | n/a |
| **App bar** | 56; transparent at top, subtle glass once content scrolls under. Title at start; back at start edge | icon 0.94 | action greyed | 2 dp progress line under bar | n/a | n/a |
| **Primary button** | 52, radius md, `accent` fill, white text | `accentPressed`, 0.97 | common | 20 dp spinner replaces label, width held, taps ignored | n/a; error goes in text above | n/a |
| **Secondary button** | `bgSunken` fill, `textPrimary` | overlay, 0.97 | common | same spinner | n/a | n/a |
| **Glass button** | regular glass capsule, min 52, icon plus label, floating only | 0.97, label blur 0.6 | label greyed | spinner | n/a | n/a |
| **Destructive button** | `danger` fill, white; label names the object («حذف یادداشت») | `dangerStrong`, 0.97 | common | spinner | n/a | n/a |
| **Text field** | min 56, radius sm, white, 1 dp `borderControl`, label above | 2 dp `focusRing` | `separator` border | trailing spinner | `danger` border, message under, icon | placeholder in `textTertiary` |
| **Secret field (LTR)** | as above; `TextDirection.ltr`, `secret` style, label stays RTL; reveal and copy buttons at the field's left; `obscureText`, no autocorrect, no suggestions | same | same | same | same | «رمزی ثبت نشده است» |
| **Transaction row** | min 64. Start: 40 dp direction icon in soft circle. Middle: title, then «بانک · ساعت». End: amount and «تومان» | `pressOverlay`, no scale | dimmed | skeleton of same height | `warning` dot «نیازمند بررسی» | screen empty state |
| **Note row** | title (1 line), preview (2 lines), date; checklist shows «۲ از ۵» | overlay | n/a | skeleton | «ذخیره نشد» caption | untitled: «بدون عنوان» |
| **Vault row** | 40 dp monogram (no remote favicons), name, username LTR, trailing copy 48 dp | overlay | n/a | skeleton | «خواندن ممکن نشد» | no username: «بدون نام کاربری» |
| **Reminder row** | 48 dp check circle, title, due date; overdue in `danger` with icon | overlay | done: strikethrough, `textTertiary` | skeleton | `warning` if not scheduled | n/a |
| **Account card** | white, radius lg, e1: bank name, masked number LTR «•••• ۱۲۳۴», balance, last update | 0.97 | inactive: greyed | skeleton balance | `warning` chip «مغایرت» | «هنوز پیامکی دریافت نشده است» |
| **Installment card** | title, amount, due date, 6 dp bar, «۵ از ۱۲ قسط» | 0.97 | settled: `positiveSoft` «تسویه شد» | skeleton | overdue `dangerSoft` | n/a |
| **Category chip** (دسته) | 36 visual, 48 hit, capsule, icon plus label; selected `accentSoft` with check | 0.94 | common | n/a | group shows «دسته را انتخاب کنید» | dashed «افزودن دسته» |
| **Reason chip** (بابت) | same without icon; multiline allowed | 0.94 | common | n/a | n/a | «بدون بابت» |
| **Bottom sheet** | prominent glass, 36 top radius, grabber 36×5 `borderControl`. At 92% it becomes opaque white and blur is removed | grabber darkens | n/a | centred spinner | inline banner | inline empty state |
| **Dialog** | prominent glass, radius xl, max 320, title as question, buttons stacked, safe action last | per button | per button | confirm spins | inline text | n/a |
| **PIN pad** | 3×4 opaque keys 72 dp, gap 16, forced LTR, digits ۱۲۳ on top row, biometric bottom-left, backspace bottom-right; dots fill left to right | 0.94, `bgSunken` | lockout: greyed with countdown | dots pulse while verifying | shake, «رمز نادرست است» | empty dots outlined |
| **Fingerprint prompt** | Locket card with icon and «برای ورود اثر انگشت خود را بزنید», then the **system** dialog | card button 0.97 | not enrolled: hidden | waiting state | «اثر انگشت شناخته نشد» and «ورود با رمز» | n/a |
| **Search field** | capsule 48, search icon at start, clear at end; floating = regular glass, inline = `bgSunken` | 2 dp ring | n/a | spinner at end | «جست‌وجو انجام نشد» | «نتیجه‌ای پیدا نشد» |
| **Segmented control** | `bgSunken` track 48, white thumb e2, 2–3 segments | thumb 0.97 | common | n/a | n/a | n/a |
| **Toggle** | 52×32 visual, 48 hit; track `borderControl` when off and `accent` when on, white thumb; thumb moves to the end side (left) when on | thumb widens 4 | 40% | thumb spinner | snaps back with toast | n/a |
| **Progress / countdown ring** | 32 or 56, stroke 3, track `separator` | n/a | grey | indeterminate | `danger` full ring | hidden |
| **Toast** | prominent glass capsule, above tab bar, 4 s (8 s with action), one at a time, `liveRegion` | action 0.97 | n/a | spinner variant | `dangerStrong` icon and text, stays until closed | n/a |
| **Empty state** | 32 icon, one line, one action | button states | n/a | replaced by skeleton | retry variant: «داده‌ها خوانده نشد. دوباره تلاش کنید.» | itself |
| **Discrepancy banner** | `warningSoft`, radius md, icon, text, «بررسی»; opaque, inline, not dismissible while open | overlay | n/a | «در حال بررسی…» | n/a | removed at zero |

Fingerprint note: the system biometric sheet cannot be restyled (use `local_auth`). On Windows it is Windows Hello.

---

## 8. Screens

Each list reads top to bottom. All amounts are sample data. Today in the samples is چهارشنبه ۲ دی ۱۴۰۵.

### 8.1 Home
- **Layout:** app bar «خانه», settings at end; total «موجودی کل» and «۴۸٬۲۵۰٬۰۰۰ تومان»; discrepancy banner «۲ مغایرت در انتظار بررسی است»; «یادآور‌های پیش رو» (3 rows); «تراکنش‌های اخیر» (5 rows).
- **Glass:** tab bar, app bar. **Primary:** «بررسی» while discrepancies exist, else none. **Key motion:** total rolls when a new SMS lands.

### 8.2 Accounting home
- **Layout:** title «حساب‌ها»; total; account cards in a vertical list («بانک ملت»، «۳۱٬۴۰۰٬۰۰۰ تومان»، «آخرین به‌روزرسانی: امروز، ۱۲:۴۰»); rows «گزارش ماهانه» and «قسط‌ها و چک‌ها».
- **Glass:** bars. **Primary:** glass button «ثبت تراکنش». **Key motion:** card → account header.

### 8.3 Transaction list
- **Layout:** large title; segmented «همه / برداشت / واریز»; filter chips; pinned opaque date headers «امروز، ۲ دی»; rows («خرید از فروشگاه»، «−۴۵۰٬۰۰۰ تومان»).
- **Glass:** floating search above tab bar; app bar. Rows and headers are opaque. **Primary:** search. **Key motion:** new row inserts with `list`.

### 8.4 Transaction detail and reason picker
- **Layout:** amount hero «−۱٬۲۵۰٬۰۰۰ تومان»; details card («حساب»، «تاریخ و ساعت»، «مانده پس از تراکنش»، «متن پیامک»); «دسته» chips «خوراک»، «حمل‌ونقل»، «خانه»; «بابت» field «مثلاً خرید هفتگی»; link «وصل‌کردن به قسط یا چک».
- **Picker:** sheet «انتخاب بابت» with search and reason chips «اجاره»، «قبض برق»، «هدیه».
- **Glass:** app bar, sheet. **Primary:** «ثبت دسته». **Key motion:** chosen chip flies into the details card.

### 8.5 Discrepancy review
- **Layout:** «۱ از ۲»; card comparing «مانده‌ی محاسبه‌شده» and «مانده‌ی پیامک», then «اختلاف: ۲۰۰٬۰۰۰ تومان»; likely cause «احتمالاً یک پیامک دریافت نشده است.»; secondary «نادیده گرفتن».
- **Glass:** floating action toolbar. **Primary:** «ثبت تراکنش جاافتاده». **Key motion:** resolved card leaves toward the end, next rises.

### 8.6 Monthly report
- **Layout:** month switcher «آذر ۱۴۰۵»; two figures «واریز» and «برداشت»; horizontal bars per category, one hue (`accent`), growing from the right, each labelled with name, amount and «۳۲٪».
- **Glass:** app bar only. **Primary:** month switch. **Key motion:** bars resize with `number` when the month changes.
- **Error/empty:** «برای این ماه تراکنشی ثبت نشده است.»

### 8.7 Notebook home
- **Layout:** title «دفترچه»; segmented «یادداشت‌ها / یادآور‌ها / بدهی‌ها»; pinned notes; other notes.
- **Glass:** bars, floating search. **Primary:** glass button «یادداشت تازه». **Key motion:** button → editor.

### 8.8 Note editor
- **Layout:** title field «عنوان»; body «بنویسید…»; checklist items («تمدید بیمه‌ی خودرو»). Each paragraph takes its direction from its first strong letter.
- **Glass:** toolbar above keyboard (checklist, reminder, pin). **Primary:** none; autosave with «ذخیره شد». **Key motion:** checked item slides to the bottom.

### 8.9 Reminders list
- **Layout:** groups «دیرشده»، «این هفته»، «بعدتر»; row «تولد مادر»، «۱۲ دی».
- **Glass:** bars. **Primary:** «یادآور تازه». **Key motion:** check fills, then row collapses with «واگرد» toast.

### 8.10 Installment detail
- **Layout:** «وام خرید خودرو»; bar «۵ از ۱۲ قسط»; «مانده: ۴۲٬۰۰۰٬۰۰۰ تومان»; schedule «قسط ششم، ۱۵ دی، ۶٬۰۰۰٬۰۰۰ تومان»; linked transactions.
- **Glass:** app bar. **Primary:** «ثبت پرداخت». **Key motion:** bar extends and the paid row ticks.

### 8.11 Vault home
- **Layout:** locked behind PIN; title «گاوصندوق»; rows «ورود‌ها»، «رمز‌های یک‌بارمصرف»، «توکن‌های سرویس»; recent items.
- **Glass:** bars, search. **Primary:** «افزودن مورد». **Key motion:** content fades in from 0.98 scale after unlock.

### 8.12 Vault item detail
- **Layout:** monogram and name «ایمیل کاری»; fields «نام کاربری» (LTR), «گذرواژه» (masked, «نمایش»، «کپی»), «نشانی وب‌گاه» (LTR), «یادداشت».
- **Glass:** app bar, toast. **Primary:** «کپی گذرواژه». **Key motion:** bullets resolve to characters, 20 ms apart; re-mask after 20 s.
- Copy toast: «کپی شد. تا ۳۰ ثانیه‌ی دیگر پاک می‌شود.»

### 8.13 TOTP list
- **Layout:** rows: service name, `123 456` in `totp` style (LTR, 12 dp gap between halves), 32 dp ring, seconds «۱۸».
- **Glass:** bars, search. **Primary:** tap row to copy. **Key motion:** ring and rollover.

### 8.14 PIN entry
- **Layout:** lock icon; «رمز قفل را وارد کنید»; dots; PIN pad.
- **Glass:** none. **Primary:** digits (auto-submit). **Key motion:** shake on error, unlock cross-fade on success.

### 8.15 Settings
- **Layout:** groups «امنیت» («ورود با اثر انگشت»، «قفل خودکار»), «نمایش» («کاهش حرکت»، «کاهش شفافیت»), «داده‌ها» («پشتیبان‌گیری»، «خواندن پیامک‌های بانک»), «درباره» (version, licenses).
- **Glass:** app bar. **Primary:** none. **Key motion:** toggle spring.

---

## 9. RTL and Persian rules (from persian-writing)

Read for this spec: `SKILL.md`, `orthography.md`, `localization.md`, `locale.md`, `fonts.md`. **Not read:** `html-css.md` (its app UI section) and `iran-forms.md`, and the repository's linter was not run; an automated safety check in the authoring session blocked that step. Field rules for card and phone numbers below come from the other files and should be checked against `iran-forms.md`.

### 9.1 Writing
- Persian «ی» and «ک»; half-space in «می‌شود»، «حساب‌ها»، «یک‌بارمصرف»; ezafe after silent «ه» written «ه‌ی» everywhere.
- Persian punctuation «، ؛ ؟ «»», no dashes, at most one «لطفاً» per screen, no exclamation on errors.
- Address the user as «شما»; formal but human. Buttons name the result: «ذخیره»، «حذف یادداشت», never «بله».
- Errors say what failed and what to do. A noun after a number stays singular: «۵ تراکنش».

### 9.2 Layout
Use only `EdgeInsetsDirectional`, `AlignmentDirectional`, `PositionedDirectional`, `BorderRadiusDirectional`, `TextAlign.start/end`. Set `locale: Locale('fa', 'IR')` and add `flutter_localizations`. Lint for `EdgeInsets.only(left` and `Alignment.centerLeft`. Where this document says left or right it describes what appears on screen; code uses logical APIs, except inside forced-LTR widgets (PIN pad, secret fields).

### 9.3 Direction of values

| Value | Direction | Digits shown | Copied as |
|---|---|---|---|
| Amounts, dates, counts | isolated in RTL text | Persian | Latin |
| Card, phone, sheba, account | LTR | Persian, one block | Latin, no spaces |
| Password, token, username, URL | LTR | as stored | as stored |
| TOTP code | LTR | Latin | Latin, no space |
| Input in numeric fields | LTR | accept Persian, Arabic-Indic or Latin | stored Latin |

Examples from screens: «مانده پس از تراکنش: ⁦−۲۰۰٬۰۰۰⁩ تومان»؛ «کاربر ⁨{username}⁩ افزوده شد»؛ «کارت ⁦۶۰۳۷ ۹۹۷۵ ۱۲۳۴ ۵۶۷۸⁩».

In code, wrap with U+2066…U+2069 (LTR isolate) or U+2068…U+2069 (first-strong, for unknown user text). Without an isolate, a minus sign moves to the wrong side of the number. Strip isolates before copying or searching. Vazirmatn has no glyph for these characters; they are invisible controls, so confirm on device that no box appears.

### 9.4 Money and dates
Iranian bank SMS amounts are normally in rial. Store integer rial; display integer toman only, never decimals and never rial in the UI. Conversion truncates the final rial digit (owner decision, R-031): 1,234 rial displays as 123 toman. Totals are computed from exact rial and converted once (R-045).

```dart
String faDigits(String s) => s.replaceAllMapped(RegExp('[0-9]'),
    (m) => String.fromCharCode(0x06F0 + int.parse(m[0]!)));

/// 12500005 rial -> ⁦+۱٬۲۵۰٬۰۰۰⁩ toman (final rial digit truncated,
/// no decimals; unit is added by the widget)
String formatToman(int rial, {bool showPlus = false}) {
  final toman = rial.abs() ~/ 10;
  final whole = toman.toString().replaceAll(
      RegExp(r'(?<=\d)(?=(\d{3})+$)'), '\u066C');
  final sign = rial < 0 ? '\u2212' : (showPlus && rial > 0 ? '+' : '');
  return '\u2066$sign${faDigits(whole)}\u2069';
}
```

Each parser must record the unit of its SMS source; do not assume it.

Dates: store UTC; convert to `Asia/Tehran` (+03:30, no daylight saving); format with `shamsi_date`. Long «۲ دی ۱۴۰۵», numeric «۱۴۰۵/۱۰/۰۲», never hyphens. Week starts شنبه. Do not hard-code holidays.

---

## 10. Windows and wide layouts

| Width | Navigation | Content |
|---|---|---|
| < 600 | floating tab bar | one column |
| 600–1023 | glass rail 80 at start (right) | one column, max 720 |
| 1024–1439 | glass sidebar 264 at start | list pane 360–440 + detail |
| ≥ 1440 | sidebar 264 | list + detail, detail content max 720, centred |

- Sidebar and rail use regular tint, edge and rim but **no BackdropFilter**: nothing scrolls behind them.
- Sheets become centred dialogs, max width 560. Floating actions move to the pane's toolbar.
- Hover: `hoverOverlay`, 120 ms; row actions appear on hover **and** on focus. Cursor `click` on targets.
- Focus: 2 dp ring. Tab order: sidebar, list, detail. Up and Down move in lists (follow the visual order), Enter opens, Esc closes or goes back.
- Arrow Left and Right follow the screen: in RTL, Left moves to the next item.
- Shortcuts: Ctrl+F search, Ctrl+N new item, Ctrl+L lock vault, Ctrl+1…4 modules.
- Minimum window 400×640. Scrollbars visible, at the left edge. Touch and click targets stay 48.

---

## 11. Performance and fallback

### 11.1 Budget
- At most **3** active `BackdropFilter`s on Android, **4** on Windows.
- With a sheet or dialog open, bars behind it switch to `solid`; at most 2 active.
- Blurred area ≤ 25% of the screen, except a sheet at its 50% detent.
- Blur is forbidden inside scrollables, list items, grids, `AnimatedList`, and over video or camera.
- Target on a 4 GB mid-range Android phone: p90 raster time ≤ 12 ms at 60 Hz. Measure in profile mode on a real device before release.
- Put a `RepaintBoundary` around TOTP rings and rolling numbers.

### 11.2 Tiers

| Tier | Effect | Selected when |
|---|---|---|
| full | table in §3.1 | default |
| reduced | sigma 12, tint ≥ 0.90, no saturation, max 2 layers | Android API 29–30, or p90 raster > 14 ms over 120 frames |
| solid | no filter, tint 0.97, e3 shadow | «کاهش شفافیت», `highContrast`, low-RAM device, API < 29, or still slow in reduced |

Measure with `SchedulerBinding.instance.addTimingsCallback`, only on frames where glass is visible. Step down only; persist the result; reset after an app update. API level and low-RAM flag need `device_info_plus` or a platform channel. These thresholds are starting values to tune on devices.

---

## 12. Accessibility

| Check | Pass criterion |
|---|---|
| Text contrast | ≥ 4.5:1 (≥ 3:1 for 24 sp regular or 18.7 sp bold and larger) on every surface, including glass over black |
| Non-text contrast | control borders, focus ring, meaningful icons ≥ 3:1 |
| Touch targets | ≥ 48×48 dp, ≥ 8 dp apart or merged |
| Colour independence | income, expense, error, overdue readable in greyscale |
| Text scale 100–200% | no clipped or overlapping text; all actions reachable |
| Screen reader | TalkBack and Narrator read every control with a Persian label; amounts read with unit; secrets never announced while masked |
| Motion | every row of §6.2 has its reduced variant working |
| Keyboard | every action reachable on Windows; focus always visible; no traps |
| Timing | toasts with actions 8 s; TOTP shows remaining seconds as text |

**Reflow at large text.** When `textScaler.scale(16) / 16 ≥ 1.3`: the amount moves below the row title; paired buttons stack; segmented controls become a vertical list; heights are minimums, never fixed. Ring and icon sizes stay. PIN digits cap at 1.3 (keys grow no further). Tab labels cap at 1.3; long-press shows the label at full scale, and the screen title repeats it at full scale.

**Security behaviours that need platform code** (not design tokens, flagged so they are not forgotten): block screenshots and recents preview on vault and PIN screens (Android `FLAG_SECURE`); mark copied secrets sensitive (Android 13+) and clear after 30 s; exclude them from Windows clipboard history. Each needs a plugin or platform channel.

---

## 13. Decisions, trade-offs and conflicts

| Conflict | Choice | Why |
|---|---|---|
| Liquid Glass is very clear; AA text needs a dense fill | tints 0.72–0.92 | readability wins; the look is frostier than iOS |
| Refraction and lensing vs weak GPUs and Windows | blur, saturation, rim only | shaders are not dependable on every target |
| Glass everywhere vs minimalism | navigation and floating controls only | owner asked for accent, not texture |
| Content under glass vs performance | ≤ 3 filters, sheets opaque at 92%, automatic step-down | frame rate over effect |
| Specular edges vs calm data screens | rim only on the three glass levels | data cards stay flat |
| Persian numerals in UI vs codes that must be typed elsewhere | TOTP, passwords, tokens Latin; all else Persian | a code is data, not prose |
| RTL app vs LTR secrets and PIN pad | those widgets forced LTR, labels stay RTL | matches phone keypads and how secrets are written |
| Vazirmatn as the font vs telling l, I, 1, O, 0 apart | JetBrains Mono for passwords and tokens only | a misread password is a real failure |
| 200% text vs a floating four-item tab bar | labels cap at 1.3 with long-press preview | a **partial** exception to 200%; dropping the cap needs a taller two-row bar |
| Interruptible springs vs Flutter route animations | true simulations for gestures, sampled curve for routes | routes stay simple; velocity is lost there |
| Android predictive back vs custom iOS-style transition | custom transition; predictive back preview not supported in v1 | one motion language; revisit |
| iOS feel vs system biometric UI | system dialog, preceded by Locket card | cannot be restyled, and should not be faked |
| iPhone density on desktop vs 48 dp targets | keep 48 | one system, also covers touch laptops |
| «Never left/right» vs PIN pad and LTR fields | physical order only inside forced-LTR widgets | the content itself is LTR |
| Light only vs future dark | semantic names, `ThemeExtension` | dark = one new instance plus glass alphas moved into it |
