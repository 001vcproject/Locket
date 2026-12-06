import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/design_system/design_system.dart';
import '../../core/utils/balance_visibility.dart';
import '../../core/utils/clipboard.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/edit_sheet.dart';
import '../daftarche/secret_vault.dart';
import '../sms/bank_detector.dart';
import 'accounting_models.dart';
import 'bank_card_gradients.dart';

export 'accounting_models.dart';
import 'cvv_store.dart';

/// Card UI for one bank account (R-111, D-143, D-146): a real card
/// ratio (1.586:1) with a subtle per-bank gradient ([bankCardGradientFor])
/// and the bank identity as a monogram tile plus name — real logo
/// artwork is deferred until the owner provides the assets (D-146).
///
/// The card number is masked by default ("•••• •••• •••• 1898") and
/// reveals on tap, hiding itself again after 5 seconds (D-143, which
/// supersedes the R-063 no-masking rule). A small copy button next to
/// the number still copies the original Latin value at any time, so
/// pasting a number for a payment never needs the reveal first.
///
/// Tapping the card flips it over: the back shows CVV2 (from the
/// secure vault, R-063), expiry, IBAN and the account number, each
/// with a copy button that copies the original Latin value (D-143:
/// account number on the flip, not the face). Tapping the back flips
/// it forward again.
///
/// The balance keeps the eye icon (R-122, one hide setting everywhere)
/// and the last-update time, with a small balance sparkline from the
/// account's recent stated balances when there are at least two
/// points. The refresh pill is gone from the face (R-124 Phase 2
/// decision, D-146): the page keeps the one refresh per screen, and
/// the last transaction, History and New transaction actions sit
/// below the card in the page. The gear still opens the details view
/// (which also edits the per-card low-balance threshold, D-143); the
/// bank name is not editable there and the balance is never editable
/// (R-031, R-032).
class BankAccountCard extends StatefulWidget {
  const BankAccountCard({
    super.key,
    required this.account,
    required this.locale,
    required this.onChanged,
    this.cvvStore,
    this.balanceHistory = const [],
  });

  final BankAccount account;
  final String locale;
  final ValueChanged<BankAccount> onChanged;

  /// Secure storage for the CVV2. Injectable so tests use an
  /// in-memory vault; production uses flutter_secure_storage.
  final CvvStore? cvvStore;

  /// The account's recent stated balances, oldest first, for the
  /// balance sparkline on the face. Empty (or a single point) hides
  /// the sparkline entirely — never a made-up trend.
  final List<int> balanceHistory;

  @override
  State<BankAccountCard> createState() => _BankAccountCardState();
}

class _BankAccountCardState extends State<BankAccountCard>
    with SingleTickerProviderStateMixin {
  late final CvvStore _cvvStore = widget.cvvStore ?? CvvStore();
  String? _cvv2;
  bool _cvvLoaded = false;

  /// The flip animation: 0 = front, 1 = back. Driven by the shared
  /// card motion token.
  late final AnimationController _flip = AnimationController(
    vsync: this,
    duration: LocketMotion.medium,
  );

  /// True while the card number is revealed; hides itself after
  /// [revealTimeout] (D-143).
  bool _revealed = false;
  Timer? _revealTimer;
  static const Duration revealTimeout = Duration(seconds: 5);

  @override
  void initState() {
    super.initState();
    _loadCvv2();
  }

  @override
  void didUpdateWidget(BankAccountCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.account != widget.account) {
      _loadCvv2();
    }
  }

  @override
  void dispose() {
    _revealTimer?.cancel();
    _flip.dispose();
    super.dispose();
  }

  Future<void> _loadCvv2() async {
    final cvv2 = await _cvvStore.read(widget.account.id);
    if (!mounted) {
      return;
    }
    setState(() {
      _cvv2 = cvv2;
      _cvvLoaded = true;
    });
  }

  void _revealNumber() {
    _revealTimer?.cancel();
    setState(() {
      _revealed = true;
    });
    _revealTimer = Timer(revealTimeout, () {
      if (mounted) {
        setState(() {
          _revealed = false;
        });
      }
    });
  }

  void _hideNumber() {
    _revealTimer?.cancel();
    if (mounted && _revealed) {
      setState(() {
        _revealed = false;
      });
    }
  }

  void _toggleFlip() {
    if (_flip.status == AnimationStatus.completed) {
      _flip.reverse();
    } else {
      _flip.forward();
    }
  }

  Future<void> _copyValue(String latinText) async {
    await ClipboardHelper.copyAndClear(latinText);
    if (!mounted) {
      return;
    }
    showLocketSnackBar(context, AppStrings.t('copied', widget.locale));
  }

  /// The last-update date/time of the balance: the newest SMS that
  /// was actually applied to this account, falling back to the last
  /// account modification when no SMS has been applied yet. Null
  /// when neither exists — the face then shows no time at all, never
  /// a made-up one.
  String? _lastUpdateText() {
    final millis = widget.account.lastSmsDateMillis ??
        (widget.account.updatedAtMillis > 0
            ? widget.account.updatedAtMillis
            : null);
    if (millis == null) {
      return null;
    }
    return formatDateTimeMillis(millis, widget.locale);
  }

  Future<void> _openDetailsDialog() async {
    final updated = await showEditSheet<BankAccount>(
      context: context,
      builder: (_) => _BankAccountDetailsDialog(
        account: widget.account,
        locale: widget.locale,
        initialCvv2: _cvv2 ?? '',
        cvvLoaded: _cvvLoaded,
        cvvStore: _cvvStore,
      ),
    );
    if (updated != null) {
      widget.onChanged(updated);
      // The CVV2 was saved to the vault by the dialog; reload it so
      // the back face shows the new value next time it flips.
      await _loadCvv2();
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final account = widget.account;
    final gradient = bankCardGradientFor(account.bankName);
    // Every text on the gradient face is white ([onPrimary]): white on
    // every brand colour is pinned at 4.5:1 or better by
    // bank_card_gradients_test.dart, in both themes.
    return AspectRatio(
      // The real bank-card ratio (R-111): width / height = 1.586.
      aspectRatio: 1.586,
      child: AnimatedBuilder(
        animation: _flip,
        builder: (context, child) {
          final angle = _flip.value * math.pi;
          final showFront = angle < math.pi / 2;
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.001)
              ..rotateY(angle),
            child: showFront
                ? _buildFront(gradient, locale, account)
                : Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()..rotateY(math.pi),
                    child: _buildBack(gradient, locale, account),
                  ),
          );
        },
      ),
    );
  }

  Widget _monogram(Color onGradient, Color accent, String displayName) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: onGradient,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Text(
        bankAvatarInitial(displayName),
        style: LocketTypography.labelLarge.copyWith(
          color: accent,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  /// A 32 px square icon button: the 1.586 ratio leaves no room for
  /// the default 48 px touch targets on a 320 px card, and the
  /// compact targets sit inside a 40 px+ spacing around them.
  Widget _compactButton({
    required IconData icon,
    required String tooltip,
    required Color color,
    required VoidCallback? onPressed,
  }) {
    return SizedBox(
      width: 32,
      height: 32,
      child: IconButton(
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        icon: Icon(icon, size: 18, color: color),
        tooltip: tooltip,
        onPressed: onPressed,
      ),
    );
  }

  /// The card front (R-111): bank identity, the masked number as the
  /// hero line, the balance with its eye, update time and sparkline.
  /// Tapping the face (outside the controls) flips the card.
  Widget _buildFront(
    BankCardGradient gradient,
    String locale,
    BankAccount account,
  ) {
    final scheme = LocketTheme.colorsOf(context);
    final onGradient = scheme.onPrimary;
    final displayName = bankDisplayName(account.bankName, locale);
    return _CardFace(
      gradient: gradient,
      onTap: _toggleFlip,
      flipTooltip: AppStrings.t('flipCard', locale),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _monogram(onGradient, scheme.primary, displayName),
              const SizedBox(width: LocketSpacing.sm),
              Expanded(
                child: Text(
                  displayName,
                  style: LocketTypography.cardTitle.copyWith(
                    color: onGradient,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              _compactButton(
                icon: Icons.settings_outlined,
                tooltip: AppStrings.t('accountDetails', locale),
                color: onGradient,
                onPressed: _openDetailsDialog,
              ),
            ],
          ),
          const Spacer(),
          // The card number, masked by default (D-143): tap the
          // number itself to reveal it for 5 seconds. The copy
          // button always copies the original Latin value. An empty
          // number shows the not-registered placeholder (R-029).
          Row(
            children: [
              Expanded(
                child: account.cardNumber.isEmpty
                    ? Text(
                        '··· ${AppStrings.t('notRegistered', locale)}',
                        style: LocketTypography.headlineSmall.copyWith(
                          color: onGradient,
                        ),
                        // One line, ellipsized: a wrapped placeholder
                        // would overflow the 1.586 face height.
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      )
                    : InkWell(
                        onTap: _revealed ? _hideNumber : _revealNumber,
                        borderRadius:
                            BorderRadius.circular(LocketRadii.small),
                        child: Directionality(
                          textDirection: TextDirection.ltr,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              _revealed
                                  ? groupCardNumber(
                                      account.cardNumber, locale)
                                  : maskNumber(account.cardNumber, locale),
                              style: LocketTypography.headlineSmall.copyWith(
                                color: onGradient,
                              ),
                              maxLines: 1,
                            ),
                          ),
                        ),
                      ),
              ),
              const SizedBox(width: LocketSpacing.xs),
              if (account.cardNumber.isNotEmpty)
                _compactButton(
                  icon: _revealed
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  tooltip: AppStrings.t(
                    _revealed ? 'hideCardNumber' : 'showCardNumber',
                    locale,
                  ),
                  color: onGradient,
                  onPressed: _revealed ? _hideNumber : _revealNumber,
                ),
              _compactButton(
                icon: Icons.copy_outlined,
                tooltip: AppStrings.t('copy', locale),
                color: onGradient,
                onPressed: account.cardNumber.isEmpty
                    ? null
                    : () => _copyValue(
                        groupCardNumber(account.cardNumber),
                      ),
              ),
            ],
          ),
          const SizedBox(height: LocketSpacing.sm),
          // Balance (display only) with the eye and the update time
          // inline on the label row, so the 1.586 ratio always fits:
          // the value hero (scaled down by FittedBox) shares its row
          // with the sparkline.
          Row(
            children: [
              Text(
                AppStrings.t('balance', locale),
                style: LocketTypography.overlineLabel.copyWith(
                  color: onGradient,
                ),
              ),
              const SizedBox(width: LocketSpacing.xs),
              ValueListenableBuilder<bool>(
                valueListenable: BalanceVisibility.hidden,
                builder: (context, hidden, child) {
                  return _compactButton(
                    icon: hidden
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    tooltip: AppStrings.t(
                      hidden ? 'showBalances' : 'hideBalances',
                      locale,
                    ),
                    color: onGradient,
                    onPressed: () {
                      BalanceVisibility.setHidden(!hidden);
                    },
                  );
                },
              ),
              const Spacer(),
              if (_lastUpdateText() != null)
                Text(
                  _lastUpdateText()!,
                  style: LocketTypography.caption.copyWith(
                    color: onGradient,
                  ),
                ),
            ],
          ),
          const SizedBox(height: LocketSpacing.xs),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: ValueListenableBuilder<bool>(
                    valueListenable: BalanceVisibility.hidden,
                    builder: (context, hidden, child) {
                      return Text(
                        hidden
                            ? BalanceVisibility.maskedText
                            : formatToman(account.balanceToman, locale),
                        style: LocketTypography.balanceLarge.copyWith(
                          color: onGradient,
                        ),
                        maxLines: 1,
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(width: LocketSpacing.md),
              BalanceSparkline(
                points: widget.balanceHistory,
                color: onGradient,
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// The card back (D-143): CVV2, expiry, IBAN and account number,
  /// each with a copy button. Missing values show the "not
  /// registered" placeholder — never a made-up value. Tapping the
  /// face flips it back to the front.
  Widget _buildBack(
    BankCardGradient gradient,
    String locale,
    BankAccount account,
  ) {
    final scheme = LocketTheme.colorsOf(context);
    final onGradient = scheme.onPrimary;
    final displayName = bankDisplayName(account.bankName, locale);
    return _CardFace(
      gradient: gradient,
      onTap: _toggleFlip,
      flipTooltip: AppStrings.t('flipCard', locale),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _monogram(onGradient, scheme.primary, displayName),
              const SizedBox(width: LocketSpacing.sm),
              Expanded(
                child: Text(
                  displayName,
                  style: LocketTypography.cardTitle.copyWith(
                    color: onGradient,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              _compactButton(
                icon: Icons.flip_outlined,
                tooltip: AppStrings.t('flipCard', locale),
                color: onGradient,
                onPressed: _toggleFlip,
              ),
            ],
          ),
          const Spacer(),
          _backRow(
            AppStrings.t('cvv2', locale),
            _cvvLoaded
                ? (_cvv2 == null || _cvv2!.isEmpty
                    ? null
                    : toLocalizedDigits(_cvv2!, locale))
                : null,
            _cvv2 ?? '',
            Icons.lock_outlined,
            onGradient,
            loading: !_cvvLoaded,
          ),
          _backRow(
            AppStrings.t('expiry', locale),
            account.expiry.isEmpty
                ? null
                : toLocalizedDigits(account.expiry, locale),
            account.expiry,
            Icons.date_range_outlined,
            onGradient,
          ),
          _backRow(
            AppStrings.t('iban', locale),
            account.iban.isEmpty ? null : groupIban(account.iban, locale),
            account.iban.isEmpty ? '' : groupIban(account.iban),
            Icons.tag,
            onGradient,
          ),
          _backRow(
            AppStrings.t('accountNumber', locale),
            account.accountNumber.isEmpty
                ? null
                : groupCardNumber(account.accountNumber, locale),
            account.accountNumber.isEmpty
                ? ''
                : groupCardNumber(account.accountNumber),
            Icons.account_balance_outlined,
            onGradient,
          ),
        ],
      ),
    );
  }

  /// One compact row on the card back: label on one side, value on
  /// the other (LTR digits, grouped), copy button copying the Latin
  /// value. An empty value shows the "not registered" placeholder.
  Widget _backRow(
    String label,
    String? display,
    String copyText,
    IconData icon,
    Color onGradient, {
    bool loading = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: LocketSpacing.xs),
      child: Row(
        children: [
          Icon(icon, size: 16, color: onGradient),
          const SizedBox(width: LocketSpacing.sm),
          Text(
            label,
            style: LocketTypography.bodySmall.copyWith(
              color: onGradient,
            ),
          ),
          const SizedBox(width: LocketSpacing.md),
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: loading
                  ? SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: onGradient,
                      ),
                    )
                  : display == null
                      ? Text(
                          '··· ${AppStrings.t('notRegistered', widget.locale)}',
                          style: LocketTypography.bodySmall.copyWith(
                            color: onGradient,
                          ),
                        )
                      : Directionality(
                          textDirection: TextDirection.ltr,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerEnd,
                            child: Text(
                              display,
                              style: LocketTypography.numberText.copyWith(
                                color: onGradient,
                              ),
                            ),
                          ),
                        ),
            ),
          ),
          if (!loading && display != null)
            SizedBox(
              width: 28,
              height: 28,
              child: IconButton(
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                icon: Icon(Icons.copy_outlined, size: 15, color: onGradient),
                tooltip: AppStrings.t('copy', widget.locale),
                onPressed: () => _copyValue(copyText),
              ),
            ),
        ],
      ),
    );
  }
}

/// One gradient face of the card: the flood, the rounded corners, the
/// flip-on-tap gesture and the shared padding. The ripple paints on
/// the same Ink as the flood (U-S4).
class _CardFace extends StatelessWidget {
  const _CardFace({
    required this.gradient,
    required this.child,
    required this.onTap,
    required this.flipTooltip,
  });

  final BankCardGradient gradient;
  final Widget child;
  final VoidCallback onTap;
  final String flipTooltip;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          gradient: gradient.decoration,
          borderRadius: BorderRadius.circular(LocketRadii.large),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(LocketRadii.large),
          child: Tooltip(
            message: flipTooltip,
            child: Padding(
              // Vertical padding is tighter than the horizontal one:
              // the 1.586 ratio gives a 320 px phone only ~176 px of
              // card height, and every row must fit inside it.
              padding: const EdgeInsets.fromLTRB(
                LocketSpacing.lg,
                LocketSpacing.md,
                LocketSpacing.lg,
                LocketSpacing.md,
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// The balance sparkline on the card face (R-111): a small
/// CustomPainter polyline over the account's recent stated balances.
/// Fewer than two points means no trend yet — nothing is painted,
/// never a made-up line.
class BalanceSparkline extends StatelessWidget {
  const BalanceSparkline({
    super.key,
    required this.points,
    required this.color,
    this.width = 84,
    this.height = 40,
  });

  final List<int> points;
  final Color color;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (points.length < 2) {
      return const SizedBox.shrink();
    }
    return SizedBox(
      width: width,
      height: height,
      child: CustomPaint(
        painter: _SparklinePainter(points: points, color: color),
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  _SparklinePainter({required this.points, required this.color});

  final List<int> points;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) {
      return;
    }
    var min = points.first.toDouble();
    var max = min;
    for (final p in points) {
      if (p < min) {
        min = p.toDouble();
      }
      if (p > max) {
        max = p.toDouble();
      }
    }
    final span = max - min;
    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final x = size.width * i / (points.length - 1);
      final y = span <= 0
          ? size.height / 2
          : size.height - 2 - (points[i] - min) / span * (size.height - 4);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    final paint = Paint()
      ..color = color.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) {
    return oldDelegate.points != points || oldDelegate.color != color;
  }
}

/// The details view for one bank account, opened from the gear icon.
/// It first shows CVV2, expiry date and IBAN as read-only rows, each
/// with a copy button (copied as Latin digits, R-063/R-064), and
/// below them the edit form: card number, account number, IBAN, CVV2
/// and expiry are editable, the bank name is shown but not editable,
/// and the balance is deliberately not editable here: it is the
/// ledger sum (R-032). The per-card low-balance threshold (D-143) is
/// editable too; empty means the default applies. The CVV2 is
/// written to the secure vault on save, never to the JSON store. It
/// owns its text controllers and disposes them when the dialog
/// itself is disposed, so they are never used after disposal while
/// the dialog pops away.
class _BankAccountDetailsDialog extends StatefulWidget {
  const _BankAccountDetailsDialog({
    required this.account,
    required this.locale,
    required this.initialCvv2,
    required this.cvvLoaded,
    required this.cvvStore,
  });

  final BankAccount account;
  final String locale;
  final String initialCvv2;

  /// True once the CVV2 vault read has finished. While false the
  /// CVV2 row shows a spinner instead of the "not registered"
  /// placeholder, so a slow vault never looks like a missing value.
  final bool cvvLoaded;
  final CvvStore cvvStore;

  @override
  State<_BankAccountDetailsDialog> createState() =>
      _BankAccountDetailsDialogState();
}

class _BankAccountDetailsDialogState
    extends State<_BankAccountDetailsDialog> {
  late final TextEditingController _bankNameController =
      TextEditingController(
        text: bankDisplayName(widget.account.bankName, widget.locale),
      );
  late final TextEditingController _cardController =
      TextEditingController(text: widget.account.cardNumber);
  late final TextEditingController _accountController =
      TextEditingController(text: widget.account.accountNumber);
  late final TextEditingController _ibanController =
      TextEditingController(text: widget.account.iban);
  late final TextEditingController _cvv2Controller =
      TextEditingController(text: widget.initialCvv2);
  late final TextEditingController _expiryController =
      TextEditingController(text: widget.account.expiry);
  late final TextEditingController _thresholdController =
      TextEditingController(
        text: widget.account.lowBalanceThresholdToman == null
            ? ''
            : toLocalizedDigits(
                widget.account.lowBalanceThresholdToman!.toString(),
                widget.locale,
              ),
      );
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  String? _saveError;

  @override
  void dispose() {
    _bankNameController.dispose();
    _cardController.dispose();
    _accountController.dispose();
    _ibanController.dispose();
    _cvv2Controller.dispose();
    _expiryController.dispose();
    _thresholdController.dispose();
    super.dispose();
  }

  Future<void> _copyValue(String latinText) async {
    await ClipboardHelper.copyAndClear(latinText);
    if (!mounted) {
      return;
    }
    showLocketSnackBar(context, AppStrings.t('copied', widget.locale));
  }

  Widget _missingValue() {
    return Text(
      '··· ${AppStrings.t('notRegistered', widget.locale)}',
      style: LocketTypography.bodyMedium.copyWith(
        color: LocketTheme.colorsOf(context).onSurfaceVariant,
      ),
    );
  }

  /// A read-only row in the details view: a small icon, the label on
  /// one side, the value on the other, and a copy button. The whole
  /// row is tappable and copies the value. Numbers follow the locale
  /// (R-060, R-064): Persian digits in Persian mode, Latin digits in
  /// English mode. [copyText] is always the original Latin value.
  /// Numbers are always laid out left to right, even in Persian, so
  /// digit groups never flip (R-052 section 3).
  Widget _detailRow(
    String label,
    String? displayValue,
    String copyText, {
    required IconData icon,
    bool loading = false,
  }) {
    final locale = widget.locale;
    final scheme = LocketTheme.colorsOf(context);
    final valueWidget = loading
        ? const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : displayValue == null
            ? _missingValue()
            : Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  displayValue,
                  style: LocketTypography.numberText,
                  textAlign: TextAlign.end,
                ),
              );
    final canCopy = !loading && displayValue != null;
    return InkWell(
      onTap: canCopy ? () => _copyValue(copyText) : null,
      borderRadius: BorderRadius.circular(LocketRadii.small),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: LocketSpacing.xs),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 18,
              // Bold (R-093): the hidden-value rows carry the cobalt
              // accent icon; the label stays neutral variant text.
              // primaryText clears 4.5:1 on the sheet surface in
              // both themes.
              color: scheme.primaryText,
            ),
            const SizedBox(width: LocketSpacing.sm),
            Text(
              label,
              style: LocketTypography.bodyMedium.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: LocketSpacing.md),
            // Expanded bounds the value to the remaining width, so long
            // numbers and long "not registered" placeholders can never
            // overflow the row; text wraps instead.
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: valueWidget,
              ),
            ),
            if (canCopy)
              IconButton(
                icon: const Icon(Icons.copy_outlined, size: 18),
                tooltip: AppStrings.t('copy', locale),
                onPressed: () => _copyValue(copyText),
              ),
          ],
        ),
      ),
    );
  }

  /// Formats the expiry input as MM/YY while the owner types digits.
  /// Only the number keyboard is shown, so the slash is inserted here
  /// instead of typed.
  void _onExpiryChanged(String text) {
    final digits = toLatinDigits(text).replaceAll(RegExp(r'\D'), '');
    final trimmed = digits.length > 4 ? digits.substring(0, 4) : digits;
    final formatted = trimmed.length > 2
        ? '${trimmed.substring(0, 2)}/${trimmed.substring(2)}'
        : trimmed;
    if (formatted != _expiryController.text) {
      _expiryController.value = TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
    }
  }

  Future<void> _save() async {
    // Identifiers are stored in Latin digits only; Persian digits
    // typed in the fields normalize here (R-055, R-064). Field
    // validation already ran through the sheet's form; this guard
    // only keeps a direct call safe.
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    final iban = toLatinDigits(_ibanController.text.trim());
    final cvv2 = toLatinDigits(_cvv2Controller.text.trim());
    final expiry = toLatinDigits(_expiryController.text.trim());
    setState(() {
      _saveError = null;
    });
    // The CVV2 goes to the secure vault before the sheet closes, so
    // a vault failure keeps the sheet open instead of silently
    // losing the secret.
    try {
      await widget.cvvStore.write(widget.account.id, cvv2);
    } on SecretStorageException {
      if (!mounted) {
        return;
      }
      setState(() {
        _saveError = AppStrings.t('secretSaveFailed', widget.locale);
      });
      return;
    } on ArgumentError {
      if (!mounted) {
        return;
      }
      setState(() {
        _saveError = AppStrings.t('invalidCvv2', widget.locale);
      });
      return;
    }
    if (!mounted) {
      return;
    }
    // The low-balance threshold (D-143): empty clears the per-card
    // value back to the default; a number stores it.
    final thresholdText = _thresholdController.text.trim();
    final threshold = thresholdText.isEmpty
        ? null
        : parseLocalizedNumber(thresholdText)?.round();
    Navigator.of(context).pop(
      widget.account.copyWith(
        cardNumber: toLatinDigits(_cardController.text.trim()),
        accountNumber: toLatinDigits(_accountController.text.trim()),
        iban: iban,
        expiry: expiry,
        lowBalanceThresholdToman: threshold,
        clearLowBalanceThreshold: threshold == null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    // U-S15: the details view is the shared EditBottomSheet, not a raw
    // AlertDialog, so it matches every other form in the app. The
    // hidden values (CVV2, expiry, IBAN) are read-only rows at the
    // top, each with a copy button; the edit fields follow below.
    // There is no eye icon anywhere (R-085): the CVV2 is shown in
    // full in its row above, so the field needs no reveal toggle.
    return EditBottomSheet(
      title: AppStrings.t('accountDetails', locale),
      formKey: _formKey,
      locale: locale,
      onSave: _save,
      fields: [
        _detailRow(
          AppStrings.t('cvv2', locale),
          widget.initialCvv2.isEmpty
              ? null
              : toLocalizedDigits(widget.initialCvv2, locale),
          widget.initialCvv2,
          icon: Icons.lock_outlined,
          loading: !widget.cvvLoaded,
        ),
        _detailRow(
          AppStrings.t('expiry', locale),
          widget.account.expiry.isEmpty
              ? null
              : toLocalizedDigits(widget.account.expiry, locale),
          widget.account.expiry,
          icon: Icons.date_range_outlined,
        ),
        _ibanRow(
          AppStrings.t('iban', locale),
          widget.account.iban,
        ),
        const Divider(),
        // The bank name is shown for context but cannot be changed
        // here (R-063): the account came from SMS detection and
        // its bank is part of its identity.
        LocketTextField(
          controller: _bankNameController,
          enabled: false,
          label: AppStrings.t('bankName', locale),
        ),
        LocketTextField(
          controller: _cardController,
          keyboardType: TextInputType.number,
          textDirection: TextDirection.ltr,
          label: AppStrings.t('cardNumber', locale),
        ),
        LocketTextField(
          controller: _accountController,
          keyboardType: TextInputType.number,
          textDirection: TextDirection.ltr,
          label: AppStrings.t('accountNumber', locale),
        ),
        LocketTextField(
          controller: _ibanController,
          textDirection: TextDirection.ltr,
          textCapitalization: TextCapitalization.characters,
          label: AppStrings.t('iban', locale),
          validator: (value) {
            final iban = toLatinDigits((value ?? '').trim());
            if (iban.isNotEmpty && !isValidIban(iban)) {
              return AppStrings.t('invalidIban', locale);
            }
            return null;
          },
        ),
        LocketTextField(
          controller: _cvv2Controller,
          keyboardType: TextInputType.number,
          textDirection: TextDirection.ltr,
          label: AppStrings.t('cvv2', locale),
          validator: (value) {
            final cvv2 = toLatinDigits((value ?? '').trim());
            if (cvv2.isNotEmpty && !RegExp(r'^\d{3,4}$').hasMatch(cvv2)) {
              return AppStrings.t('invalidCvv2', locale);
            }
            return null;
          },
        ),
        LocketTextField(
          controller: _expiryController,
          keyboardType: TextInputType.number,
          textDirection: TextDirection.ltr,
          onChanged: _onExpiryChanged,
          label: AppStrings.t('expiry', locale),
          hint: 'MM/YY',
          validator: (value) {
            final expiry = toLatinDigits((value ?? '').trim());
            if (expiry.isNotEmpty && !isValidExpiry(expiry)) {
              return AppStrings.t('invalidExpiry', locale);
            }
            return null;
          },
        ),
        // The per-card low-balance threshold (R-111, D-143): the
        // low-balance alert (Phase 3 notifications) fires under it;
        // empty means the 1,000,000 Toman default applies.
        LocketTextField(
          controller: _thresholdController,
          keyboardType: const TextInputType.numberWithOptions(),
          label: AppStrings.t('lowBalanceThreshold', locale),
          hint: formatNumber(defaultLowBalanceThresholdToman, locale),
          validator: (value) {
            final text = (value ?? '').trim();
            if (text.isEmpty) {
              return null;
            }
            final threshold = parseLocalizedNumber(text);
            if (threshold == null || threshold < 0) {
              return AppStrings.t('invalidAmount', locale);
            }
            return null;
          },
        ),
        if (_saveError != null)
          Text(
            _saveError!,
            style: LocketTypography.bodyMedium.copyWith(
              color: LocketTheme.colorsOf(context).error.color,
            ),
          ),
      ],
    );
  }

  /// A grouped-number row (IBAN): the value is grouped in fours for
  /// display and copied grouped in Latin digits, exactly as the
  /// English display shows it.
  Widget _ibanRow(String label, String value) {
    final locale = widget.locale;
    final display = value.isEmpty ? null : groupIban(value, locale);
    final copyText = value.isEmpty ? '' : groupIban(value);
    return _detailRow(label, display, copyText, icon: Icons.tag);
  }
}
