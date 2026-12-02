/// Chips of the Design System (R-072).
///
/// Small selectable labels (counts, filters, kinds). Unselected chips
/// sit on the neutral container tone; a selected chip uses the primary
/// container in the default case, or the module container when a
/// module is given. Selection is always shown by the chip fill and
/// the label weight, never by colour alone.
library;

import 'package:material_ui/material_ui.dart';

import '../colors.dart';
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
    this.module,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool>? onSelected;
  final IconData? icon;
  final LocketModule? module;

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    final Color selectedBackground;
    final Color selectedForeground;
    if (module == null) {
      selectedBackground = colors.primaryContainer;
      selectedForeground = colors.onPrimaryContainer;
    } else {
      final moduleColors = colors.module(module!);
      selectedBackground = moduleColors.container;
      selectedForeground = moduleColors.onContainer;
    }
    return ChoiceChip(
      label: Text(
        label,
        style: LocketTypography.labelMedium.copyWith(
          color: selected ? selectedForeground : colors.onSurfaceVariant,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
        ),
      ),
      avatar: icon == null
          ? null
          : Icon(
              icon,
              size: 16,
              color:
                  selected ? selectedForeground : colors.onSurfaceVariant,
            ),
      selected: selected,
      onSelected: onSelected,
      backgroundColor: colors.surfaceContainerHigh,
      selectedColor: selectedBackground,
      side: BorderSide.none,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LocketRadii.small),
      ),
      showCheckmark: false,
    );
  }
}
