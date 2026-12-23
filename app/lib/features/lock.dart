import 'package:material_ui/material_ui.dart';

import '../core/money.dart';
import '../core/theme.dart';
import 'shell.dart';

/// PIN lock placeholder (R-019). Any 4 digits open the shell for now;
/// real PIN storage, fingerprint, and attempt limits land with the
/// encrypted local database phase (R-044).
class PinLockPage extends StatefulWidget {
  const PinLockPage({super.key});

  @override
  State<PinLockPage> createState() => _PinLockPageState();
}

class _PinLockPageState extends State<PinLockPage> {
  String _pin = '';

  void _press(String digit) {
    if (_pin.length >= 4) return;
    setState(() => _pin += digit);
    if (_pin.length == 4) {
      Navigator.of(
        context,
      ).pushReplacement(MaterialPageRoute(builder: (_) => const LocketShell()));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.lock_outline,
              size: 48,
              color: LocketColors.accent,
            ),
            const SizedBox(height: LocketSpace.x4),
            const Text(
              'رمز ورود را وارد کنید',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: LocketSpace.x5),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < 4; i++)
                  Container(
                    width: 14,
                    height: 14,
                    margin: const EdgeInsets.symmetric(horizontal: 8),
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
              ],
            ),
            const SizedBox(height: LocketSpace.x6),
            // Keypad keeps phone order (1-2-3) left-to-right in RTL.
            for (final row in [
              ['3', '2', '1'],
              ['6', '5', '4'],
              ['9', '8', '7'],
              ['', '0', 'back'],
            ])
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final key in row)
                    SizedBox(
                      width: 84,
                      height: 72,
                      child: key.isEmpty
                          ? const SizedBox.shrink()
                          : TextButton(
                              onPressed: () => key == 'back'
                                  ? setState(
                                      () => _pin = _pin.isEmpty
                                          ? _pin
                                          : _pin.substring(0, _pin.length - 1),
                                    )
                                  : _press(key),
                              child: key == 'back'
                                  ? const Icon(Icons.backspace_outlined)
                                  : Text(
                                      toPersianDigits(key),
                                      style: const TextStyle(fontSize: 26),
                                    ),
                            ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
