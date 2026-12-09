# Animation Plan — a unique motion system for Locket (R-147)

Status: **Ocean Drift approved 2026-12-09 (D-165); Phase 1 in
progress** on branch `animations-phase1-tokens-shell`. Phases 2–5
are not implemented yet. The dashboard wave delay values
(0/70/140/210 ms) are applied in Phase 2, once R-145/R-146 land:
they are hardcoded in `dashboard_page.dart`, which is owned by
the parallel dashboard jobs, so Phase 1 ships the wave mechanism
(12 px rise, `locketWaveDelay` helper, spring curve) only.

Scope: **animations only.** No colour, layout, copy or behaviour
changes. The Ocean Blue palette (D-159) and the existing design
tokens stay exactly as they are. Two parallel dashboard jobs land
first and this plan builds on them, it does not redo them: R-145
(rates card vertical rows) and R-146 (bigger hero card + smooth
chart curve). The chart draw-in in Section 5 animates the smoothed
path R-146 produces; it does not re-smooth the curve.

---

## 1. Audit: what the app animates today

Read from the code at main `9d9fb91`. File:line citations are the
ground truth; anything not listed here does not animate.

| Area | What happens today | Where | Verdict |
|---|---|---|---|
| Motion tokens | `short` 150 ms, `medium` 250 ms, `long` 400 ms; `easeInOutCubic` standard, `easeOutCubic` enter, `easeInCubic` exit; reduced-motion collapse via `MediaQuery.disableAnimations` | `lib/core/design_system/motion.dart:22-62` | Sound base, but only three durations and three cubics — every animation in the app is one of two moves. |
| Page transitions | One shared builder: fade + rise 12 px (offset 0.03), 250 ms, same for pushes and tab switches, all platforms | `motion.dart:65-95`, wired in `lib/core/design_system/theme.dart:479-483` | Calm and consistent, but identical everywhere — no screen has its own entrance. |
| Screen entrance | Fade + rise 8 px, 250 ms, optional `Future.delayed` stagger | `motion.dart:97-190` (`LocketEntrance`) | Used at only **7 sites**: Dashboard (6: `lib/features/dashboard/dashboard_page.dart:608,692,800,965,1048,1153`) and the Authenticator list (`lib/features/authenticator/authenticator_page.dart:861-862`, stagger 60 ms/index, capped 180 ms). Every other screen appears instantly. |
| Dashboard hero balance | Counts up from the previous total, 400 ms | `motion.dart:193-270` (`LocketCountUp`), used at `dashboard_page.dart:887` | The only number animation in the app. Works, but 400 ms is short for a 10-digit total. |
| Press feedback | Shrinks to 96% while pressed, 150 ms | `motion.dart:273-330` (`LocketPressScale`) | Used at only **3 sites**: `lib/core/design_system/components/cards.dart:54`, `gradient_hero.dart:58`, `pin_keypad.dart:264`. Most tappables have only the Material ripple. |
| Bank card flip | Real 3D flip: `AnimationController` + `Matrix4.rotateY`, front/back faces | `lib/features/accounting/bank_account_card.dart:74,141-144,195-209` | The one genuinely custom animation in the app. Keep it; make the rest live up to it. |
| Wrong-PIN shake | One-shot shake, 400 ms, linear curve, on a new error text | `lib/core/design_system/components/pin_keypad.dart:71-100,215` | Works, but a linear shake feels mechanical, not like a "no". |
| Authenticator ring | `TweenAnimationBuilder` ring sweep, 200 ms | `lib/core/design_system/components/countdown_ring.dart:84-92` | Fine. But the page also calls `setState` on its whole tree every 200 ms while the tab is active (`motion.dart` header note R4-N2; `authenticator_page.dart:200`) — the tick is not scoped to the ring. |
| Bank page dots | `AnimatedContainer` 200 ms (width 8→24) + `animateToPage` 300 ms `easeInOut` | `lib/features/accounting/bank_accounts_page.dart:484-500` | The only `animateToPage` in the app. Good; nothing else scrolls smoothly. |
| Charts | Hand-painted `CustomPainter`s (donut, trend), fully static | `lib/features/dashboard/dashboard_charts.dart:200,310,387,399` | The trend line paints finished in one frame. With 1–2 snapshots it *is* a straight line — the "linear chart" the owner reported. (R-146 smooths the curve shape; this plan adds the draw-in.) |
| Tab switching | `IndexedStack`, instant cut | `lib/app_shell.dart:397` | Jarring: pushes fade, tabs cut. The most noticeable "bad animation" in daily use. |
| Dialogs | `showDialog<bool>` (4 sites: `lib/core/design_system/components/sheets.dart:38`, `dashboard_page.dart:403`, `lib/features/more/data_backup_page.dart:103,195`) — stock Material fade+scale | — | No `showGeneralDialog`, no custom `transitionBuilder`, no `PageRouteBuilder` anywhere in `lib/`. Every dialog looks like every other Flutter app. |
| Bottom sheets | `showModalBottomSheet`, 6 sites — stock slide-up | `lib/core/security/forgot_pin_sheet.dart`, `lib/core/widgets/edit_sheet.dart`, `lib/core/widgets/jalali_date_picker.dart`, `lib/features/accounting/manual_transaction_sheet.dart`, `lib/features/daftarche/notebook_sheets.dart`, +1 | Stock. No spring settle, no backdrop choreography. |
| Snackbars | `showLocketSnackBar`, 58 sites → `ScaffoldMessenger.showSnackBar` | `lib/core/design_system/components/banners.dart:107` | Stock slide-from-bottom. 58 call sites share one motion — and it is the default. |
| Theme switch | `ThemeMode` swap, instant | `lib/app_shell.dart:46-148` | Colours cut in one frame. No `AnimatedTheme` anywhere. |
| Balance hide | Eye toggle, instant `setState` | Dashboard hero (R-D14) | Digits snap to dots. |
| Overview expand/collapse | Instant `setState`, persisted flag | `dashboard_page.dart:114-190` (R-D6) | No `AnimatedSize`, no chevron rotation. The section snaps open/shut. |
| Lists (other than Authenticator) | No entrance, no insert/delete motion | History, Reminders, Notebook, Dues | Rows appear/disappear instantly. No `AnimatedList`, `AnimatedSize` or `ExpansionTile` anywhere in `lib/`. |
| Lock screen | No animation except the keypad shake | `lib/core/security/lock_screen.dart` | The first screen the owner sees every day is static. |
| QR scanner | No scan-line animation; a 350 ms mount delay only | `lib/features/authenticator/qr_scanner_page.dart:34` | A scanner with no scanning motion. |
| Sync page | No animation | `lib/features/sync/sync_page.dart` | Progress and success states cut. |
| Settings rows | No animation | `lib/features/more/settings_page.dart` | Toggles use the Material switch motion only. |

### Why it feels bad — the five root causes

1. **One move, everywhere.** Fade + rise 8–12 px, 250 ms, `easeOutCubic`
   is the whole vocabulary. The eye stops noticing it, so the app
   reads as static with occasional fades.
2. **Instant cuts next to fades.** Tabs (`IndexedStack`), theme,
   balance-hide, Overview collapse and list changes all snap, while
   pushes fade. The mix is what feels broken, not any single
   animation.
3. **Stock Material for all feedback.** Dialogs, sheets and
   snackbars are Flutter defaults. Nothing in the feedback layer
   says "Locket".
4. **Charts and numbers appear finished.** The trend line and the
   donut paint in one frame; the count-up is the only number that
   moves. A chart that appears whole feels like a picture, not a
   live view.
5. **Entrance is a metronome, not a wave.** The Dashboard staggers
   at 60/120/120/120/240 ms (`dashboard_page.dart:966,995,1007,1020,
   1049`) — four sections sharing the same 120 ms delay, so they
   land as a block, not a sequence.

---

## 2. Design principles (apply to every area below)

- **Motion is timing and shape only, never colour** (the D-052 /
  D-053 rule from `motion.dart`). The palette does not move.
- **One signature, everywhere.** Every new animation uses the
  Section 3 tokens. Nothing invents its own duration or curve —
  the `motion.dart` rule ("a new animation takes its timing from
  `LocketMotion`") stays, and the token set grows instead of being
  bypassed.
- **After the first frame, always** (R-143 / D-161). No animation
  may run, schedule a timer, or await anything before the first
  frame paints. Entrances start from a post-frame callback, never
  from `initState` alone, and never with a `Future.delayed` that
  can outlive the widget. The R-143 regression test
  (`test/startup_resilience_r143_test.dart`, `pumpUntilShell`)
  must keep passing unchanged.
- **Reduced motion collapses everything.** The existing
  `LocketMotion.reducedMotion` check stays the single gate: with
  it on, every animation renders its final state immediately and
  every stagger delay becomes zero. Springs become instant, not
  slower.
- **Rebuild only the animated subtree.** No animation may call
  `setState` on a whole page (the Authenticator 200 ms ticker is
  the known exception to fix, not a pattern to copy).
- **Settle fast.** No screen takes longer than ~900 ms from first
  paint to fully settled. Staggers are capped so a long list never
  takes seconds.

---

## 3. Signature style — "Ocean Drift" (recommended)

The Ocean Blue palette, translated into motion: calm, fluid,
water-like. Nothing bouncy, nothing snappy — things arrive like a
tide and settle with a barely-there overshoot, the way a wave
overshoots the sand by a centimetre and comes back.

- **The wave stagger.** Sections enter in one wave — hero first,
  then rates, then overview, then shortcuts — each 70 ms after the
  previous one, each rising 12 px. The delay grows down the page,
  so the eye follows the tide instead of seeing a block land.
- **The soft overshoot.** The signature curve is a gentle spring:
  elements arrive 2–3% past their resting place and settle back.
  It is the only "personality" in the system, and it is small
  enough to stay premium. Implemented as one `LocketSpring`
  curve (a `Curves.easeOutBack` with the overshoot damped to
  ~1.12×, or a `SpringSimulation` with stiffness ~300 /
  damping ~22 — the implementer measures both and picks the one
  that settles inside 350 ms).
- **The draw-in.** Lines and rings do not appear — they are
  drawn. The trend line sweeps left to right, the donut ring
  sweeps around, the sync checkmark draws itself. A drawn line
  reads as live data; a painted line reads as a picture.
- **The count.** Numbers never jump. Balances count, rates tick,
  codes roll. A number that changes always animates to its new
  value.

### New tokens (added to `LocketMotion`, `motion.dart`)

| Token | Value | Use |
|---|---|---|
| `micro` | 100 ms | Key presses, PIN dot pops, chevron nudges |
| `short` | 150 ms (exists) | Press feedback, toggles, dot fills |
| `medium` | 250 ms (exists) | Entrances, list items, tab cross-fade |
| `long` | 400 ms (exists) | Count-ups, sheet slides, chart sweeps |
| `slow` | 600 ms | Chart draw-in, hero settle |
| `spring` | damped `easeOutBack` (~1.12×) | The signature overshoot (entrances, dialogs, dots) |
| `drawIn` | `easeInOutCubic` | Chart line / ring sweeps |
| `standard` / `enter` / `exit` | unchanged | As today |

---

## 4. Alternative styles (if the owner does not want Ocean Drift)

- **A. Calm Fade (the safe one).** Everything is fade + scale
  0.98→1, 200–300 ms, `easeOutCubic`, no springs, no overshoot,
  stagger capped at 40 ms. Apple-like, quiet, premium — and the
  least distinctive. Pick this if any spring feels toy-like.
- **B. Playful Pop (the characterful one).** Springs everywhere
  (`easeOutBack` at full strength), cards pop in with a 2° tilt
  that straightens, PIN dots bounce, the balance does a small
  jump on change. The most memorable — and the most likely to
  feel unserious in a finance app. Pick this only if Locket
  should feel fun first and calm second.

---

## 5. Per-area specification

Every row is implementable without guessing: what moves, from →
to, duration, curve, delay. "Spring" is the Section 3 token.

### 5.1 App shell entrance (first paint → settled)

| Element | Animation | Duration / curve / delay |
|---|---|---|
| First frame | Paints with no animation at all (R-143). The shell and the hero skeleton are visible before any motion starts. | — |
| Hero panel | Fade 0→1 + rise 14 px, spring settle | 350 ms, `spring`, starts on the post-frame callback |
| Rates card | Fade + rise 12 px | 300 ms, `enter`, 70 ms after the hero |
| Overview section | Fade + rise 12 px | 300 ms, `enter`, 140 ms after the hero |
| Shortcut tiles | Fade + rise 12 px, staggered 50 ms per tile | 250 ms, `enter`, 210 ms + 50 ms × index |
| Bottom nav / rail | Fade 0→1 only (no rise — it is chrome, not content) | 250 ms, `enter`, 0 ms (with the hero) |

Total settle: under 800 ms. With reduced motion: everything is
already at its final state on the first frame.

### 5.2 Page transitions and tab switching

| Element | Animation | Duration / curve |
|---|---|---|
| Pushed page (all platforms) | Fade + rise 16 px + scale 0.98→1 (today: fade + rise 12 px only) | 300 ms, `enter` in / `exit` out |
| Popped page | Fade + sink 8 px (no scale) | 200 ms, `exit` |
| Tab switch (`IndexedStack`) | Cross-fade only — the outgoing page fades out while the incoming fades in, no slide (tabs are peers, not a stack) | 200 ms, `standard` |
| AppBar title on push | Fades with the page (no separate motion — the title is part of the page) | — |

### 5.3 Dashboard hero

| Element | Animation | Duration / curve |
|---|---|---|
| Total balance number | Count-up from the previous total, 500 ms (today 400 ms); on a balance change mid-session the count restarts from the old value, never from zero | 500 ms, `enter` |
| Balance hide/show (eye) | Digits cross-fade to ••• and back (`AnimatedSwitcher`) | 200 ms, `standard` |
| Hero chart (trend) | Draw-in: the smoothed R-146 path sweeps left → right with its gradient trail fading in behind it; the end dot pops in last | 700 ms, `drawIn`; end dot 150 ms `spring` at the end |
| Hero card press | Scale 0.97 while pressed, spring back | 120 ms down, 200 ms `spring` back |
| Overview expand/collapse | `AnimatedSize` 300 ms + chevron rotates 180° over 250 ms | 300 ms `standard`, chevron 250 ms `standard` |

### 5.4 Cards and lists

| Element | Animation | Duration / curve |
|---|---|---|
| Card entrance (bank cards, asset cards, rate rows) | Fade + rise 12 px, staggered 70 ms per card, capped at 350 ms total | 300 ms, `enter` |
| Card press | Scale 0.97 + the accent-blue ripple already in place | 120 ms down, 200 ms `spring` back |
| Bank card flip | Keep the existing 3D `rotateY` flip unchanged — it is the reference animation for the app | — |
| List item entrance | Fade + rise 8 px, stagger 50 ms per item, capped at 300 ms | 250 ms, `enter` |
| List insert / delete | `AnimatedList`: new row grows + fades in; deleted row fades + collapses to zero height | 250 ms, `standard` |
| Page dots (bank pager) | Keep the existing 200 ms width animation | — |

### 5.5 Charts (Dashboard)

| Element | Animation | Duration / curve |
|---|---|---|
| Trend line | Draw-in sweep (Section 5.3), replays only when the data changes, never on every rebuild | 700 ms, `drawIn` |
| Donut | Ring sweeps from 0° to its full arc; the centre total counts up with it | 600 ms, `drawIn` |
| Monthly bars | Grow from the baseline, staggered 40 ms per bar | 400 ms, `enter` |

### 5.6 Buttons and press states

| Element | Animation | Duration / curve |
|---|---|---|
| Primary button press | Scale 0.97 + the existing fill; no colour change | 120 ms down, 200 ms `spring` back |
| Icon button press | Scale 0.92 (smaller target, bigger feedback) | 100 ms, `micro` |
| Keypad key press | Scale 0.94 + dot fill (already `LocketPressScale`) | 100 ms, `micro` |
| Toggle switch | Keep the Material switch motion; the row around it scales 0.99 on press | 150 ms, `short` |

### 5.7 Dialogs, bottom sheets, snackbars

| Element | Animation | Duration / curve |
|---|---|---|
| Dialog in | Scale 0.94→1 + fade, spring settle | 240 ms, `spring` |
| Dialog out | Fade + scale →0.97 | 180 ms, `exit` |
| Bottom sheet in | Slide up from the bottom + spring settle; backdrop fades 0→0.5 | 320 ms, `spring` (sheet); 200 ms `standard` (backdrop) |
| Bottom sheet drag-to-dismiss | Follows the finger; on release, flings away if velocity is high, springs back if not | Velocity-driven, `spring` settle |
| Snackbar in | Slide up 16 px + fade | 250 ms, `enter` |
| Snackbar out | Fade + slide down 8 px | 200 ms, `exit` |
| Error snackbar | As above, plus a 2 px accent bar that wipes in left → right under the text | 200 ms, `standard` |

### 5.8 Lock screen and PIN

| Element | Animation | Duration / curve |
|---|---|---|
| Lock screen entrance | Flood panel fades in, then the PIN dots pop in one by one (50 ms apart) | Flood 300 ms `enter`; dots 150 ms `spring`, 50 ms stagger |
| PIN dot fill | Dot pops: scale 1→1.35→1 | 180 ms, `spring` |
| PIN dot clear (delete) | Dot shrinks to 0 and fades | 120 ms, `exit` |
| Wrong PIN | Shake becomes a spring wobble: two damped left-right cycles that decay, instead of the current linear shake | 450 ms, `spring` |
| Unlock success | Dots turn to checkmarks that draw in, then the shell cross-fades in | Check 300 ms `drawIn`; shell 250 ms `standard` |

### 5.9 Settings, Authenticator, Sync, QR

| Element | Animation | Duration / curve |
|---|---|---|
| Theme switch (light ↔ dark) | `AnimatedTheme`: colours cross-fade instead of cutting | 350 ms, `standard` |
| Settings row press | Scale 0.99 + chevron nudges 4 px right and back | 150 ms, `short` |
| Authenticator code rollover | Code cross-fades + slides up 4 px when the 30 s code changes (`AnimatedSwitcher`) | 200 ms, `standard` |
| Authenticator ticker | Scope the 200 ms `setState` to the ring widget only (fix the R4-N2 exception noted in `motion.dart`) | — (refactor, no visual change) |
| Sync progress | Ring sweeps (already animated); on success a checkmark draws in | Check 400 ms, `drawIn` |
| QR scanner | Scan line sweeps top → bottom, 1600 ms loop, pauses 200 ms at each end; corner brackets pulse once when a code is detected | 1600 ms linear loop; pulse 200 ms `spring` |

---

## 6. Guardrails

- **Startup (R-143 / D-161).** No new animation, timer, or
  `Future.delayed` may run before the first frame. Every entrance
  starts from a post-frame callback. `pumpUntilShell` in
  `test/startup_resilience_r143_test.dart` must pass unchanged; if
  a new entrance needs a settle pump, the test is extended, never
  weakened.
- **Reduced motion.** One gate (`LocketMotion.reducedMotion`):
  all durations become zero, all staggers become zero, springs
  become instant. Verified by a widget test that pumps with
  `MediaQuery.disableAnimations` on and asserts the final state
  in one frame.
- **Performance.** No animation rebuilds a whole page. The
  Authenticator ticker scoping (Section 5.9) is part of the work.
  Animations must hold 60 fps on the owner's phone; the chart
  draw-in repaints only the chart, never the hero around it.
- **Goldens.** The screenshot harness (`test/screenshots_test.dart`,
  113 renders) must be regenerated and inspected after every phase
  that changes a visible frame — entrance animations change the
  first settled frame, so renders are taken after `pumpAndSettle`,
  never mid-animation.
- **No new dependencies.** Everything is built on Flutter's own
  animation primitives (`AnimationController`, `Tween`,
  `CurvedAnimation`, `AnimatedSwitcher`, `AnimatedSize`,
  `AnimatedTheme`) plus one `LocketSpring` curve in `motion.dart`.

---

## 7. Implementation phases (in order)

1. **Phase 1 — Tokens + shell.** Extend `LocketMotion`
   (Section 3 tokens + `LocketSpring`), page transition
   (scale + 16 px rise), tab cross-fade, shell entrance wave.
   Verify: `flutter analyze` clean, motion widget tests,
   harness renders regenerated.
2. **Phase 2 — Dashboard.** Hero count-up 500 ms, balance-hide
   cross-fade, chart draw-in (after R-146 lands — the draw-in
   animates the smoothed path), donut + bars, Overview
   `AnimatedSize`, card/list stagger. Verify as Phase 1.
3. **Phase 3 — Feedback.** Dialogs, bottom sheets, snackbars,
   press states. One shared transition per surface, not one per
   call site. Verify as Phase 1.
4. **Phase 4 — Lock/PIN, settings, theme, Authenticator, sync,
   QR.** Section 5.8 + 5.9, including the ticker scoping fix.
   Verify as Phase 1.
5. **Phase 5 — Polish.** Reduced-motion audit on every new
   animation, 320 px + large-text checks, full suite green, all
   113 harness renders regenerated and inspected, before/after
   pairs in `docs/animations/`, device check by the owner.

Each phase is one branch, one review, one verification round
(`flutter analyze` + full `flutter test` + harness renders).
No phase merges or releases without the owner's approval and
green CI (R-049).

---

## 8. Decisions the owner needs to make

1. **Pick the style:** Ocean Drift (recommended, Section 3),
   Calm Fade (A) or Playful Pop (B).
2. **Confirm the phase order** (Section 7), or reorder it.
3. **Confirm the start:** implementation begins after R-145 and
   R-146 land (so the animations attach to the final dashboard
   layout), or in parallel on separate branches.

---

## Appendix — audit source map

- `lib/core/design_system/motion.dart` — all tokens, the page
  transition, `LocketEntrance`, `LocketCountUp`,
  `LocketPressScale`, `locketStaggerDelay`.
- `lib/core/design_system/theme.dart:479-483` — transition wiring.
- `lib/app_shell.dart:397` — `IndexedStack` tab switching.
- `lib/main.dart:134-192` — `startLocket`, first frame, deferred
  startup (the R-143 rule).
- `lib/features/dashboard/dashboard_page.dart:608,692,800,887,965,
  1048,1153` — the six entrance sites + the count-up.
- `lib/features/dashboard/dashboard_charts.dart:200,310,387,399` —
  static painters.
- `lib/features/accounting/bank_account_card.dart:74,195-209` —
  the 3D flip.
- `lib/core/design_system/components/pin_keypad.dart:71-100,215`
  — the wrong-PIN shake.
- `lib/core/design_system/components/countdown_ring.dart:84-92`
  — the ring sweep.
- `lib/core/design_system/components/banners.dart:107` — snackbar
  entry point (58 call sites).
- `test/startup_resilience_r143_test.dart:33-44` — `pumpUntilShell`
  and the entrance-motion settle pump.
