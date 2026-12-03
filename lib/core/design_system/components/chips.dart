/// Chips of the Design System (R-075, D-052).
///
/// Small selectable labels (counts, filters, kinds). Unselected chips
/// sit on the neutral container tone; a selected chip sits one layer
/// higher with surface text and a hairline border. Selection is
/// shown by the fill and the label weight, never by colour alone —
/// there is no accent-coloured selected state.
library;

import 'package:material_ui/material_ui.dart';

import '../spacing.dart';
import '../theme.dart';
import '../typography.dart';

class LocketChip extends StatelessWidget {
  const LocketChip({
    super.key,
    required this.label,
    this.selected = false,
    this.onSelected,
    this.icon,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool>? onSelected;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    return ChoiceChip(
      label: Text(
        label,
        style: LocketTypography.labelMedium.copyWith(
          color: selected ? colors.onSurface : colors.onSurfaceVariant,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
        ),
      ),
      avatar: icon == null
          ? null
          : Icon(
              icon,
              size: 16,
              color: selected
                  ? colors.onSurface
                  : colors.onSurfaceVariant,
            ),
      selected: selected,
      onSelected: onSelected,
      backgroundColor: colors.surfaceContainerHigh,
      selectedColor: colors.surfaceContainerHighest,
      side: BorderSide(
        color: selected
            ? colors.outlineVariant
            : Colors.transparent,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LocketRadii.small),
      ),
      showCheckmark: false,
    );
  }
}
