import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/design_system/design_system.dart';
import '../../core/utils/session_notice.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/sync/sync_reload_watcher.dart';
import '../../core/utils/balance_visibility.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/edit_sheet.dart';
import '../notifications/notification_service.dart' as notifications;
import '../sms/sms_models.dart';
import '../sms/sms_parser.dart';
import '../sms/sms_service.dart';
import 'account_history_page.dart';
import 'bank_account_card.dart';
import '../sms/bank_detector.dart';
import 'cvv_store.dart';
import 'detected_senders_page.dart';
import 'ledger_store.dart';
import 'manual_transaction_sheet.dart';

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
  const BankAccountsPage({
    super.key,
    required this.locale,
    this.cvvStore,
    this.syncController,
  });

  final String locale;

  /// Injectable so tests use an in-memory vault instead of the real
  /// secure-storage channel, which never answers in widget tests.
  final CvvStore? cvvStore;

  /// Present when the build has a sync configuration (R-102): the
  /// page re-reads the accounts whenever synchronization applies
  /// changes, instead of keeping the initState snapshot while the
  /// IndexedStack keeps it mounted.
  final SyncController? syncController;

  @override
  State<BankAccountsPage> createState() => _BankAccountsPageState();
}

class _BankAccountsPageState extends State<BankAccountsPage> {
  final LedgerStore _ledger = LedgerStore();
  final SmsService _sms = SmsService();
  List<BankAccount> _accounts = [];
  int _pageIndex = 0;
  // U-S10: the controller lets the dots jump to a page; it is created
  // once here and disposed with the page. viewportFraction < 1 shows
  // a peek of the next card (R-111: about 16 dp of the neighbour).
  late final PageController _pageController =
      PageController(viewportFraction: 0.92);
  bool _listeningStarted = false;
  bool _loading = true;
  bool _scanning = false;
  bool _permissionGranted = false;

  /// U-S13: the pager height measured from the cards themselves (the
  /// tallest one wins), one key per account id so a reorder never
  /// measures the wrong card. Null until the first post-frame measure.
  double? _measuredPagerHeight;
  final Map<String, GlobalKey> _cardKeys = {};

  /// The last transaction of the currently visible account. It
  /// reloads with the page and whenever the pager lands on another
  /// card; empty means "nothing to show", never a made-up value.
  LedgerDocument? _lastTransaction;

  void _onPageChanged(int index) {
    setState(() {
      _pageIndex = index;
    });
    _loadCardContext();
  }

  /// Loads the visible card's context data: the newest ledger
  /// document (the "last transaction" line under the card). Failures
  /// are silent: this is a decoration on top of the balance, not
  /// data the page depends on.
  Future<void> _loadCardContext() async {
    if (_accounts.isEmpty) {
      return;
    }
    final account = _accounts[_pageIndex.clamp(0, _accounts.length - 1)];
    try {
      final docs = await _ledger.documentsForAccount(account.id);
      if (!mounted) {
        return;
      }
      setState(() {
        _lastTransaction = docs.isEmpty ? null : docs.first;
      });
    } catch (_) {
      // Decorations only; the next reload retries.
    }
  }

  /// Measures the rendered cards after each frame and resizes the
  /// pager to the tallest one. setState runs only when the height
  /// actually changed, so the measure/settle loop ends.
  ///
  /// The cards are measured by intrinsic height, not by their laid-out
  /// size: the card's Column stretches to fill the pager box, so its
  /// size is the box height, not the content height. The intrinsic
  /// height is the content height at the card's width.
  void _measurePagerHeight() {
    var tallest = 0.0;
    for (final key in _cardKeys.values) {
      final renderBox = key.currentContext?.findRenderObject() as RenderBox?;
      if (renderBox == null || !renderBox.hasSize) {
        continue;
      }
      final height = renderBox.getMaxIntrinsicHeight(renderBox.size.width);
      if (height > tallest) {
        tallest = height;
      }
    }
    if (tallest <= 0) {
      return;
    }
    // The intrinsic height under-reports the laid-out height (a
    // wrapping child lays out taller than its intrinsic height; the
    // gap grows with the content — 7 px on a full card, 17 px on a
    // card with empty numbers). Without a margin the card overflows
    // the pager by that much. The slack is invisible — the card
    // stays centred in the pager.
    tallest = tallest * 1.03 + 8;
    if (_measuredPagerHeight == null ||
        (tallest - _measuredPagerHeight!).abs() > 1) {
      setState(() {
        _measuredPagerHeight = tallest;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _syncWatcher.start();
    _load();
  }

  @override
  void dispose() {
    _syncWatcher.stop();
    _pageController.dispose();
    super.dispose();
  }

  /// Re-reads the accounts when synchronization applies data (R-102).
  late final SyncReloadWatcher _syncWatcher = SyncReloadWatcher(
    widget.syncController,
    _onSyncDataChanged,
  );

  void _onSyncDataChanged() {
    _load();
  }

  Future<void> _load() async {
    try {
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
      await _loadCardContext();
    } catch (_) {
      // C-01: corrupt stored data throws; never show an empty list
      // as if the owner had no accounts.
      if (mounted) {
        setState(() {
          _loading = false;
        });
        SessionNotice.showOnce(
          context,
          'syncErrorLocalRead',
          AppStrings.t('syncErrorLocalRead', widget.locale),
        );
      }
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
      await _loadCardContext();
    } catch (_) {
      if (mounted) {
        showLocketSnackBar(context, AppStrings.t('scanFailed', widget.locale));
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
      // R4-S3: one message that cannot be applied (a corrupt ledger
      // throws) must not abort the scan for the rest of the inbox.
      try {
        await _applyMessage(message);
      } catch (_) {
        continue;
      }
    }
  }

  /// Handles one incoming SMS from a monitored sender, in the
  /// foreground. OTP/ad messages are ignored by the ledger.
  /// R4-S3: this is a fire-and-forget listener, so a failure (a
  /// corrupt ledger throws inside the apply) must be caught here —
  /// an unhandled async error used to escape from this path.
  Future<void> _onIncomingSms(SmsRecord message) async {
    bool changed;
    try {
      changed = await _applyMessage(message);
    } catch (_) {
      return;
    }
    if (!changed || !mounted) {
      return;
    }
    try {
      final accounts = await _ledger.loadAccounts();
      if (mounted) {
        setState(() {
          _accounts = accounts;
        });
      }
    } catch (_) {
      // The balance reload failed; the SMS itself was already
      // applied (or safely skipped), so there is nothing to show.
    }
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
    // R-128: a new transaction raises the notification (generic
    // text, amounts hidden on the lock screen, R-113). Fire-and-
    // forget: a notification failure never blocks the SMS apply.
    if (transaction != null && transaction.amount != 0) {
      unawaited(
        notifications.notifyTransaction(
          bankName: bankDisplayName(account.bankName, widget.locale),
          moneyIn: transaction.amount > 0,
          locale: widget.locale,
        ),
      );
    }
    return updated.balanceToman != before;
  }

  Future<void> _updateAccount(int index, BankAccount updated) async {
    // A details edit is a real modification for synchronization
    // last-write-wins, so it is stamped here, once, on the edited row.
    final stamped = updated.copyWith(
      updatedAtMillis: DateTime.now().millisecondsSinceEpoch,
    );
    setState(() {
      _accounts[index] = stamped;
    });
    // R-102 stale-list guard: the edit lands through the ledger's
    // single-row update, which re-reads the stored list and replaces
    // by id — an account that synchronization applied after this page
    // loaded survives the save instead of being wiped by this page's
    // older in-memory list (the wipe used to become a tombstone on
    // the next sync). The page then reloads the merged stored truth.
    await _ledger.updateAccount(stamped);
    if (!mounted) {
      return;
    }
    try {
      final refreshed = await _ledger.loadAccounts();
      if (mounted) {
        setState(() {
          _accounts = refreshed;
          if (_pageIndex >= _accounts.length) {
            _pageIndex = 0;
          }
        });
      }
    } catch (_) {
      // The edit itself was saved; only the reload failed.
    }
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

  /// Manual transaction entry (R-089). The sheet opens on the
  /// account currently visible in the pager; saving reloads the
  /// accounts so the card shows the new balance at once.
  Future<void> _openManualTransaction() async {
    if (_accounts.isEmpty) {
      return;
    }
    final updated = await showEditSheet<BankAccount>(
      context: context,
      builder: (_) => ManualTransactionSheet(
        accounts: _accounts,
        initialAccount: _accounts[_pageIndex.clamp(0, _accounts.length - 1)],
        locale: widget.locale,
      ),
    );
    if (updated == null) {
      return;
    }
    final refreshed = await _ledger.loadAccounts();
    if (!mounted) {
      return;
    }
    // R-142: no "saved" snackbar — the sheet closed and the list
    // reloaded, which is the confirmation.
    setState(() {
      _accounts = refreshed;
    });
  }

  Widget _pagerDots() {
    final scheme = LocketTheme.colorsOf(context);
    final locale = widget.locale;
    final pageLabel =
        '${formatNumber(_pageIndex + 1, locale)}'
        ' / ${formatNumber(_accounts.length, locale)}';
    // One dot per account overflows a narrow phone once there are
    // ~10+ accounts, so only a window of dots around the current page
    // is shown; the n / N label still shows the full count.
    const maxVisibleDots = 7;
    final total = _accounts.length;
    final visibleCount = total <= maxVisibleDots ? total : maxVisibleDots;
    var start = _pageIndex - visibleCount ~/ 2;
    if (start < 0) {
      start = 0;
    }
    if (start + visibleCount > total) {
      start = total - visibleCount;
    }
    // U-S10: the dots follow the page direction (RTL in Persian,
    // LTR in English) and each dot jumps to its page.
    return Directionality(
      textDirection: isFaLocale(locale) ? TextDirection.rtl : TextDirection.ltr,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ...List.generate(visibleCount, (offset) {
            final index = start + offset;
            final active = index == _pageIndex;
            return GestureDetector(
              onTap: () => _pageController.animateToPage(
                index,
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeInOut,
              ),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: active ? 24 : 8,
                height: 8,
                margin: const EdgeInsets.symmetric(horizontal: LocketSpacing.xs),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(LocketRadii.full),
                  // D-156: the active page dot is the accent — the
                  // active page is a selected state.
                  color: active ? scheme.primaryText : scheme.outline,
                ),
              ),
            );
          }),
          const SizedBox(width: LocketSpacing.md),
          Text(
            pageLabel,
            style: LocketTypography.labelMedium.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  /// The last transaction of the visible account, under the card
  /// (R-111): a quiet one-line card with the description, the signed
  /// amount and the date. Hidden entirely when the account has no
  /// transactions — never a made-up row. The amount hides with the
  /// same balance-hide eye as every other amount (R-122).
  Widget _lastTransactionCard() {
    final locale = widget.locale;
    final scheme = LocketTheme.colorsOf(context);
    final doc = _lastTransaction;
    if (doc == null) {
      return const SizedBox.shrink();
    }
    final incoming = doc.kind == 'deposit';
    final amountText =
        '${incoming ? '+' : '-'}${formatNumber(doc.amountToman, locale)}';
    return LocketCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppStrings.t('lastTransaction', locale),
            style: LocketTypography.labelMedium.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: LocketSpacing.xs),
          Row(
            children: [
              Expanded(
                child: Text(
                  doc.description.isEmpty
                      ? AppStrings.t('transaction', locale)
                      : doc.description,
                  style: LocketTypography.bodyMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: LocketSpacing.sm),
              ValueListenableBuilder<bool>(
                valueListenable: BalanceVisibility.hidden,
                builder: (context, hidden, child) {
                  return Text(
                    hidden
                        ? BalanceVisibility.maskedText
                        : toLocalizedDigits(amountText, locale),
                    style: LocketTypography.numberText.copyWith(
                      color:
                          incoming ? scheme.success.color : scheme.error.color,
                    ),
                  );
                },
              ),
              const SizedBox(width: LocketSpacing.sm),
              Text(
                formatDateTimeMillis(
                  doc.smsDateMillis ?? doc.createdAtMillis,
                  locale,
                ),
                style: LocketTypography.caption.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    if (_loading) {
      // U-N3: skeleton rows in place of a bare spinner.
      return const Padding(
        padding: EdgeInsets.all(LocketSpacing.pagePadding),
        child: LocketSkeletonList(),
      );
    }
    if (_accounts.isEmpty) {
      return RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: LocketSpacing.xxxl),
            LocketEmptyState(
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
    // U-S13: the pager is exactly as tall as its tallest card,
    // measured after layout, so the outer list scrolls instead of
    // a scroll view nested inside the pager. The first frame uses
    // a deliberately tall box (2000 px): a short estimate would
    // clip the card on that frame, and a clipped card measures
    // as the box height, so the pager could never grow to fit
    // it. One frame later the post-frame measure below shrinks
    // the pager to the card's true height.
    final pagerHeight = _measuredPagerHeight ?? 2000.0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _measurePagerHeight();
      }
    });
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(LocketSpacing.pagePadding),
        children: [
          Row(
            children: [
              // Expanded: the Persian label ("بررسی پیامک‌ها") is
              // wider than "Check SMS"; at 320 px the button plus
              // the refresh icon overflowed the row by 18 px.
              // M-3 (D-157): outlined, not the filled primary — the
              // Accounting page's "Monthly report" is that screen's
              // ONE primary action, and two stacked filled buttons
              // competed. The filled primary lives on the Bank page's
              // own empty state action and the Dashboard quick action;
              // on the Dashboard hero this same action is the
              // documented on-hero variant (on-hero outlined ink).
              Expanded(
                child: LocketSecondaryButton(
                  label: AppStrings.t('checkSms', locale),
                  icon: Icons.sms,
                  onPressed: _openDetectedSenders,
                ),
              ),
              const SizedBox(width: LocketSpacing.sm),
              IconButton.outlined(
                icon: _scanning
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh),
                tooltip: AppStrings.t('refresh', locale),
                onPressed: _scanning ? null : _refresh,
              ),
            ],
          ),
          if (_scanning) ...[
            const SizedBox(height: LocketSpacing.md),
            const LinearProgressIndicator(),
          ],
          if (_sms.supportsSms && !_permissionGranted) ...[
            const SizedBox(height: LocketSpacing.md),
            LocketBanner(
              severity: LocketSeverity.warning,
              message: AppStrings.t('smsPermissionNeeded', locale),
              actionLabel: AppStrings.t('grantPermission', locale),
              onAction: _openDetectedSenders,
            ),
          ],
          if (!_sms.supportsSms) ...[
            const SizedBox(height: LocketSpacing.md),
            LocketBanner(
              severity: LocketSeverity.info,
              message: AppStrings.t('smsUnavailableNote', locale),
            ),
          ],
          const SizedBox(height: LocketSpacing.md),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: LocketLayout.maxPagerCardWidth,
              ),
              child: SizedBox(
                height: pagerHeight,
                child: PageView.builder(
                  controller: _pageController,
                  // U-S10: reversed only in Persian. In English
                  // it was reversed too, so the dots disagreed
                  // with the page position.
                  reverse: isFaLocale(locale),
                  itemCount: _accounts.length,
                  onPageChanged: _onPageChanged,
                  itemBuilder: (context, index) {
                    final account = _accounts[index];
                    return Align(
                      // Centre the card inside the pager box so a
                      // short card never leaves all the empty
                      // space at the bottom.
                      alignment: Alignment.center,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: LocketSpacing.xs,
                        ),
                        child: BankAccountCard(
                          key: _cardKeys.putIfAbsent(
                            account.id,
                            () => GlobalKey(),
                          ),
                          account: account,
                          locale: locale,
                          cvvStore: widget.cvvStore,
                          onChanged: (updated) =>
                              _updateAccount(index, updated),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: LocketSpacing.sm),
          if (_accounts.length > 1) _pagerDots(),
          const SizedBox(height: LocketSpacing.sm),
          // R-111 (D-143): under the card — the last transaction and
          // the History / New transaction actions for the visible
          // account. The refresh pill is gone from the card face
          // (R-124): the page keeps the one refresh per screen.
          _lastTransactionCard(),
          const SizedBox(height: LocketSpacing.sm),
          Row(
            children: [
              Expanded(
                child: LocketSecondaryButton(
                  label: AppStrings.t('viewHistory', locale),
                  icon: Icons.history,
                  onPressed: () => _openHistory(
                    _accounts[_pageIndex.clamp(0, _accounts.length - 1)],
                  ),
                ),
              ),
              const SizedBox(width: LocketSpacing.sm),
              Expanded(
                child: LocketSecondaryButton(
                  label: AppStrings.t('addTransaction', locale),
                  icon: Icons.add,
                  onPressed: _openManualTransaction,
                ),
              ),
            ],
          ),
          const SizedBox(height: LocketSpacing.sm),
          Text(
            AppStrings.t('smsRescanNote', locale),
            style: LocketTypography.caption.copyWith(
              color: LocketTheme.colorsOf(context).onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: LocketSpacing.xs),
          // L-9 (UI/UX audit 2026-12-07, D-157): the audit could not
          // find any add-account entry point — correctly, because
          // accounts arrive ONLY through SMS sender confirmation
          // (R-033). The populated page now says so, so the space
          // under the card is not read as a missing button.
          Text(
            AppStrings.t('bankNoManualAdd', locale),
            style: LocketTypography.caption.copyWith(
              color: LocketTheme.colorsOf(context).textMuted,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
