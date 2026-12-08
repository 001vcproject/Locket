/// The unified Design System for Locket (R-093, D-091).
///
/// One import gives every token and component the app may use:
/// colours, typography, spacing, icons, the theme builder, and the
/// reusable components. Screens import this file and nothing else
/// from the Design System.
///
/// Phase 2 (R-072): the system is wired into `main.dart` and every
/// screen is built on these components (D-048 is superseded).
library;

export 'colors.dart';
export 'components/banners.dart';
export 'components/buttons.dart';
export 'components/cards.dart';
export 'components/copy_button.dart';
export 'components/countdown_ring.dart';
export 'components/empty_state.dart';
export 'components/gradient_hero.dart';
export 'components/inputs.dart';
export 'components/list_rows.dart';
export 'components/pin_keypad.dart';
export 'components/section_header.dart';
export 'components/sheets.dart';
export 'components/skeleton.dart';
export 'components/status_pill.dart';
export 'contrast.dart';
export 'icons.dart';
export 'motion.dart';
export 'spacing.dart';
export 'theme.dart';
export 'typography.dart';
