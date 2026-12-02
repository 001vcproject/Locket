import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/info_banner.dart';
import '../sms/sms_models.dart';
import '../sms/sms_parser.dart';
import '../sms/sms_service.dart';
import 'account_history_page.dart';
import 'bank_account_card.dart';
import 'cvv_store.dart';
import 'detected_senders_page.dart';
import 'ledger_store.dart';

/// Bank accounts list. Accounts are created only through SMS detection
/// (R-033); there is no manual "new account" button. The balance shown
/// on each card is the ledger sum for that account (R-032). Several
/// accounts are shown as a right-to-left swipe pager (R-030).
///
/// SMS monitoring: when this page opens on Android and permission is
/// granted, the inbox is re-scanned so SMS received while the app was
/// closed are picked up — this re-scan is the reliable path. Incoming
/// SMS listening is also started (best-effort) for monitored senders
/// only; each new SMS is processed through the ledger. Pulling down
/// re-scans the inbox again.
///
/// Layout (R-052 section D): the pager height follows the available
/// space instead of a hard-coded screen height, and on wide screens the
/// card stays at a readable maximum width, centred, so it is never
/// stretched across a desktop window.
class BankAccountsPage extends StatefulWidget {
  const BankAccountsPage({super.key, required this.locale, this.cvvStore});

  final String locale;

  /// Injectable so tests use an in-memory vault instead of the real
  /// secure-storage channel, which never answers in widget tests.
  final CvvStore? cvvStore;

  @override
  State<BankAccountsPage> createState() => _BankAccountsPageState();
}

class _BankAccountsPageState extends State<BankAccountsPage> {
  final LedgerStore _ledger = LedgerStore();
  final SmsService _sms = SmsService();
  List<BankAccount> _accounts = [];
  int _pageIndex = 0;
  bool _listeningStarted = false;
  bool _loading = true;
  bool _scanning = false;
  bool _permissionGranted = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final accounts = await _ledger.loadAccounts();
    if (mounted) {
      setState(() {
        _accounts = accounts;
        if (_pageIndex >= _accounts.length) {
          _pageIndex = 0;
        }
      });
    }
    await _rescanAndListen();
    final refreshed = await _ledger.loadAccounts();
    if (mounted) {
      setState(() {
        _accounts = refreshed;
        _loading = false;
      });
    }
  }

  /// Pull-to-refresh: re-scans the inbox and reloads the accounts.
  Future<void> _refresh() async {
    if (_scanning) {
      return;
    }
    setState(() {
      _scanning = true;
    });
    try {
      await _rescanAndListen();
      final refreshed = await _ledger.loadAccounts();
      if (mounted) {
        setState(() {
          _accounts = refreshed;
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppStrings.t('scanFailed', widget.locale)),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _scanning = false;
        });
      }
    }
  }

  /// Re-scans the inbox for monitored senders and starts incoming-SMS
  /// listening. Runs only on Android with permission granted.
  Future<void> _rescanAndListen() async {
    if (!_sms.supportsSms) {
      return;
    }
    final granted = await _sms.isPermissionGranted;
    if (mounted) {
      setState(() {
        _permissionGranted = granted;
      });
    }
    if (!granted) {
      return;
    }
    if (!_listeningStarted) {
      _listeningStarted = true;
      _sms.startListening(onMessage: _onIncomingSms);
    }
    final monitored = await _ledger.loadMonitoredSenders();
    if (monitored.isEmpty) {
      return;
    }
    final inbox = await _sms.readInbox(limit: 500);
    // Oldest first, so documents are recorded in chronological order.
    inbox.sort((a, b) => a.dateMillis.compareTo(b.dateMillis));
    for (final message in inbox) {
      if (!monitored.contains(message.sender)) {
        continue;
      }
      await _applyMessage(message);
    }
  }

  /// Handles one incoming SMS from a monitored sender, in the
  /// foreground. OTP/ad messages are ignored by the ledger.
  void _onIncomingSms(SmsRecord message) {
    _applyMessage(message).then((changed) async {
      if (changed && mounted) {
        final accounts = await _ledger.loadAccounts();
        if (mounted) {
          setState(() {
            _accounts = accounts;
          });
        }
      }
    });
  }

  /// Applies one SMS to its account through the ledger. Returns true
  /// when the account balance may have changed. The SMS is routed by
  /// its account clue (R-036), so one sender with two accounts no
  /// longer sends every message to the first account; applications
  /// are serialised inside the ledger store, so a live SMS racing a
  /// re-scan cannot lose a transaction.
  Future<bool> _applyMessage(SmsRecord message) async {
    final monitored = await _ledger.loadMonitoredSenders();
    if (!monitored.contains(message.sender)) {
      return false;
    }
    final account = await _ledger.findAccountForSms(
      sender: message.sender,
      body: message.body,
    );
    if (account == null) {
      return false;
    }
    if (isOtpOrAd(message.body)) {
      return false;
    }
    final transaction = parseTransaction(message.body);
    final balance = parseBalance(message.body);
    if (transaction == null && balance == null) {
      return false;
    }
    final before = account.balanceToman;
    final updated = await _ledger.applyBankSms(
      account: account,
      sender: message.sender,
      body: message.body,
      smsDateMillis: message.dateMillis,
      parsedAmount: transaction?.amount,
      statedBalance: balance,
    );
    return updated.balanceToman != before;
  }

  Future<void> _updateAccount(int index, BankAccount updated) async {
    // A details edit is a real modification for synchronization
    // last-write-wins, so it is stamped here, once, on the edited row.
    final stamped =
        updated.copyWith(updatedAtMillis: DateTime.now().millisecondsSinceEpoch);
    setState(() {
      _accounts[index] = stamped;
    });
    await _ledger.saveAccounts(_accounts);
  }

  void _openDetectedSenders() {
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => DetectedSendersPage(locale: widget.locale),
          ),
        )
        .then((_) => _load());
  }

  void _openHistory(BankAccount account) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            AccountHistoryPage(account: account, locale: widget.locale),
      ),
    );
  }

  Widget _pagerDots() {
    final scheme = Theme.of(context).colorScheme;
    final locale = widget.locale;
    final pageLabel =
        '${formatNumber(_pageIndex + 1, locale)}'
        ' / ${formatNumber(_accounts.length, locale)}';
    // One dot per account overflows a narrow phone once there are
    // ~10+ accounts, so only a window of dots around the current page
    // is shown; the n / N label still shows the full count.
    const maxVisibleDots = 7;
    final total = _accounts.length;
    final visibleCount =
        total <= maxVisibleDots ? total : maxVisibleDots;
    var start = _pageIndex - visibleCount ~/ 2;
    if (start < 0) {
      start = 0;
    }
    if (start + visibleCount > total) {
      start = total - visibleCount;
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        ...List.generate(visibleCount, (offset) {
          final index = start + offset;
          final active = index == _pageIndex;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: active ? 24 : 8,
            height: 8,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadii.full),
              color: active ? scheme.primary : scheme.outline,
            ),
          );
        }),
        const SizedBox(width: AppSpacing.md),
        Text(
          pageLabel,
          style: AppTypography.labelMedium.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_accounts.isEmpty) {
      return RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: AppSpacing.xxxl),
            EmptyState(
              icon: Icons.account_balance,
              title: AppStrings.t('noBankAccounts', locale),
              message: _sms.supportsSms
                  ? AppStrings.t('bankAccountsSmsNote', locale)
                  : AppStrings.t('smsNotAvailable', locale),
              actionLabel: _sms.supportsSms
                  ? AppStrings.t('checkSms', locale)
                  : null,
              onAction: _sms.supportsSms ? _openDetectedSenders : null,
            ),
          ],
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        // The pager height follows the available space so the card is
        // never clipped on small phones, landscape or large text, and
        // never floats in excessive empty space on tall screens.
        final pagerHeight = (constraints.maxHeight * 0.58)
            .clamp(340.0, 560.0);
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(AppSpacing.pagePadding),
            children: [
              Row(
                children: [
                  FilledButton.icon(
                    onPressed: _openDetectedSenders,
                    icon: const Icon(Icons.sms),
                    label: Text(AppStrings.t('checkSms', locale)),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  IconButton.outlined(
                    icon: _scanning
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                            ),
                          )
                        : const Icon(Icons.refresh),
                    tooltip: AppStrings.t('refresh', locale),
                    onPressed: _scanning ? null : _refresh,
                  ),
                ],
              ),
              if (_scanning) ...[
                const SizedBox(height: AppSpacing.md),
                const LinearProgressIndicator(),
              ],
              if (_sms.supportsSms && !_permissionGranted) ...[
                const SizedBox(height: AppSpacing.md),
                InfoBanner(
                  severity: BannerSeverity.warning,
                  message: AppStrings.t('smsPermissionNeeded', locale),
                  actionLabel: AppStrings.t('grantPermission', locale),
                  onAction: _openDetectedSenders,
                ),
              ],
              if (!_sms.supportsSms) ...[
                const SizedBox(height: AppSpacing.md),
                InfoBanner(
                  severity: BannerSeverity.info,
                  message: AppStrings.t('smsUnavailableNote', locale),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppLayout.maxPagerCardWidth,
                  ),
                  child: SizedBox(
                    height: pagerHeight,
                    child: PageView.builder(
                      reverse: true,
                      itemCount: _accounts.length,
                      onPageChanged: (index) {
                        setState(() {
                          _pageIndex = index;
                        });
                      },
                      itemBuilder: (context, index) {
                        return Align(
                          // Centre the card inside the pager box so a
                          // short card never leaves all the empty
                          // space at the bottom.
                          alignment: Alignment.center,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.xs,
                            ),
                            child: SingleChildScrollView(
                              child: BankAccountCard(
                                account: _accounts[index],
                                locale: locale,
                                cvvStore: widget.cvvStore,
                                onChanged: (updated) =>
                                    _updateAccount(index, updated),
                                onViewHistory: () =>
                                    _openHistory(_accounts[index]),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              if (_accounts.length > 1) _pagerDots(),
              const SizedBox(height: AppSpacing.sm),
              Text(
                AppStrings.t('smsRescanNote', locale),
                style: AppTypography.caption.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        );
      },
    );
  }
}
