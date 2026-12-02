/// The unified Design System for Locket (R-072, D-047).
///
/// One import gives every token and component the app may use:
/// colours, typography, spacing, icons, the theme builder, and the
/// reusable components. Screens import this file and nothing else
/// from the Design System.
///
/// Phase 1 (this file's scope): the system is built and tested but
/// not yet wired into `main.dart` — see D-048. Phase 2 wires
/// [LocketTheme] in and migrates the screens onto these components.
library;

export 'colors.dart';
export 'components/banners.dart';
export 'components/buttons.dart';
export 'components/cards.dart';
export 'components/chips.dart';
export 'components/countdown_ring.dart';
export 'components/empty_state.dart';
export 'components/inputs.dart';
export 'components/list_rows.dart';
export 'components/pin_keypad.dart';
export 'components/section_header.dart';
export 'components/sheets.dart';
export 'components/status_pill.dart';
export 'contrast.dart';
export 'icons.dart';
export 'spacing.dart';
export 'theme.dart';
export 'typography.dart';
