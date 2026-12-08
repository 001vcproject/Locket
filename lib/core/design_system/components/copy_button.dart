/// A copy button that confirms with a transient checkmark (R-142,
/// R-D1).
///
/// Tapping copies, flips the icon to a check for ~1.5 s, then flips
/// back. No snackbar: the icon swap on the control itself is the
/// confirmation, so a copy never interrupts the screen with a
/// floating message. The timer is cancelled on dispose, so it can
/// never fire after the button is gone.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

class LocketCopyButton extends StatefulWidget {
  const LocketCopyButton({
    super.key,
    required this.onCopy,
    this.icon = Icons.copy_outlined,
    this.iconSize,
    this.color,
    this.tooltip,
    this.style,
    this.padding,
    this.visualDensity,
    this.enabled = true,
  });

  /// Copies and returns true when something was copied (the button
  /// then shows the check); false when nothing was copied — for
  /// example the value is unavailable, in which case the caller shows
  /// the error and the button stays a copy icon.
  final Future<bool> Function() onCopy;

  /// The copy icon. The check icon is fixed: the swap is the point.
  final IconData icon;

  final double? iconSize;
  final Color? color;
  final String? tooltip;
  final ButtonStyle? style;
  final EdgeInsetsGeometry? padding;
  final VisualDensity? visualDensity;

  /// False renders the button disabled (a copy with nothing behind
  /// it must not look tappable).
  final bool enabled;

  @override
  State<LocketCopyButton> createState() => _LocketCopyButtonState();
}

class _LocketCopyButtonState extends State<LocketCopyButton> {
  bool _copied = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    final copied = await widget.onCopy();
    if (!mounted || !copied) {
      return;
    }
    setState(() {
      _copied = true;
    });
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) {
        setState(() {
          _copied = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      style: widget.style,
      padding: widget.padding,
      visualDensity: widget.visualDensity,
      icon: Icon(
        _copied ? Icons.check : widget.icon,
        size: widget.iconSize,
        color: widget.color,
      ),
      tooltip: widget.tooltip,
      onPressed: widget.enabled ? _copy : null,
    );
  }
}
