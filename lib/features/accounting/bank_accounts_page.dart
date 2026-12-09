import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/design_system/design_system.dart';
import '../../core/utils/session_notice.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/sync/sync_reload_watcher.dart';
import '../../core/utils/format.dart';
import '../notifications/notification_service.dart' as notifications;
import '../sms/sms_models.dart';
import '../sms/sms_parser.dart' hide toLatinDigits;
import '../sms/sms_service.dart';
import '../dashboard/pending_reason_banner.dart';
import 'bank_account_card.dart';
import '../sms/bank_detector.dart';
import 'cvv_store.dart';
import 'detected_senders_page.dart';
import 'ledger_store.dart';
import 'spending_report_page.dart';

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
    this.smsService,
    this.syncController,
  });

  final String locale;

  /// Injectable so tests use an in-memory vault instead of the real
  /// secure-storage channel, which never answers in widget tests.
  final CvvStore? cvvStore;

  /// Injectable so tests can force the Android SMS behaviour
  /// (SmsService.forAndroidOverride) on the host, where SMS reading
  /// does not exist.
  final SmsService? smsService;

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
  late final SmsService _sms = widget.smsService ?? SmsService();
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

  /// All transaction documents across all accounts, newest first
  /// (R-149): the unified list under the card pager. Only kind ==
  /// 'transaction' documents appear — no opening or adjustment rows.
  /// Reloads with the page, on pull-to-refresh, when an SMS lands,
  /// and after a reason is saved or a manual transaction is added.
  List<LedgerDocument> _transactions = [];

  void _onPageChanged(int index) {
    setState(() {
      _pageIndex = index;
    });
  }

  /// Loads the unified transaction list: every 'transaction'
  /// document in the ledger, newest first by its transaction date
  /// (the SMS date when one exists, else the creation time). A
  /// failure is silent: the page still shows the cards, and the
  /// next reload retries.
  Future<void> _loadTransactions() async {
    try {
      final docs = await _ledger.loadDocuments();
      final txs =
          docs.where((d) => d.kind == 'transaction').toList();
      txs.sort((a, b) {
        final aTime = a.smsDateMillis ?? a.createdAtMillis;
        final bTime = b.smsDateMillis ?? b.createdAtMillis;
        return bTime.compareTo(aTime);
      });
      if (!mounted) {
        return;
      }
      setState(() {
        _transactions = txs;
      });
    } catch (_) {
      // The list stays as it was; the cards are the page's core.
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
      await _loadTransactions();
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
      await _loadTransactions();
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
    // R-144: correct stale stored balances (for example 10x
    // Rial/Toman values written before the R-133 parser fix) from
    // each account's newest balance SMS, re-parsed with the current
    // parser. The apply pass above skips already-processed SMS, so it
    // can never correct them.
    await _reconcileBalances(inbox);
  }

  /// Reconciles every account's stored balance to its newest
  /// balance-stating SMS (R-144).
  ///
  /// Runs after the normal apply pass in a re-scan. For each account
  /// it takes the newest inbox SMS that states a balance, re-parses
  /// it with the current parser, and corrects the stored balance to
  /// the bank's latest statement through the ledger's bank-wins
  /// reconciliation — no transaction is re-booked. One message that
  /// cannot be reconciled must not abort the rest.
  Future<void> _reconcileBalances(List<SmsRecord> inbox) async {
    final monitored = await _ledger.loadMonitoredSenders();
    if (monitored.isEmpty) {
      return;
    }
    final accounts = await _ledger.loadAccounts();
    if (accounts.isEmpty) {
      return;
    }
    // Newest first: the first balance SMS found per account is the
    // newest one, and only that one is reconciled.
    final sorted = List<SmsRecord>.from(inbox)
      ..sort((a, b) => b.dateMillis.compareTo(a.dateMillis));
    final seen = <String>{};
    for (final message in sorted) {
      if (!monitored.contains(message.sender)) {
        continue;
      }
      if (isOtpOrAd(message.body)) {
        continue;
      }
      final balance = parseBalance(message.body);
      if (balance == null) {
        continue;
      }
      final account = await _ledger.findAccountForSms(
        sender: message.sender,
        body: message.body,
      );
      if (account == null || seen.contains(account.id)) {
        continue;
      }
      seen.add(account.id);
      try {
        await _ledger.reconcileBalanceToStated(
          account: account,
          sender: message.sender,
          body: message.body,
          smsDateMillis: message.dateMillis,
          statedBalance: balance,
        );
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
      await _loadTransactions();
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

  /// Compact bank + account label for one transaction row (R-149):
  /// the bank display name and the last four digits of the card (or
  /// the account number when there is no card), so a row in the
  /// unified list always says which account the money moved on.
  /// Empty when the account is gone or has no identity at all.
  String _accountLabel(BankAccount? account) {
    if (account == null) {
      return '';
    }
    final locale = widget.locale;
    final name = bankDisplayName(account.bankName, locale);
    final number = account.cardNumber.isNotEmpty
        ? account.cardNumber
        : account.accountNumber;
    final digits = toLatinDigits(number).replaceAll(RegExp(r'\D'), '');
    final last4 = digits.isEmpty
        ? ''
        : digits.length <= 4
            ? digits
            : digits.substring(digits.length - 4);
    final masked =
        last4.isEmpty ? '' : '•••• ${toLocalizedDigits(last4, locale)}';
    if (name.isEmpty) {
      return masked;
    }
    if (masked.isEmpty) {
      return name;
    }
    return '$name • $masked';
  }

  /// Opens the reason sheet for one transaction (R-149, R-088/R-118):
  /// the same sheet the Dashboard banner uses, with the top-five
  /// reason chips and the own-transfer chip. Saving writes the
  /// reason through the ledger (which bumps the document's
  /// last-modified time so the reasoned copy wins the sync merge)
  /// and clears the transaction from the pending-reason list, so
  /// its banner never reappears. A dismissed sheet changes nothing.
  Future<void> _openReasonSheet(LedgerDocument doc) async {
    final topReasons = await _ledger.mostUsedReasons();
    if (!mounted) {
      return;
    }
    final result = await showTransactionReasonSheet(
      context: context,
      locale: widget.locale,
      initialReason: doc.reason,
      topReasons: topReasons,
      initialOwnTransfer: doc.isOwnTransfer,
    );
    if (result == null || !mounted) {
      return;
    }
    final reason = result.reason.trim();
    // Only write when something changed: saving the same reason
    // again would bump updatedAtMillis for no reason (C-S01).
    if (reason == doc.reason &&
        result.isOwnTransfer == doc.isOwnTransfer) {
      return;
    }
    final saved = await _ledger.setDocumentReason(
      doc.id,
      reason,
      isOwnTransfer: result.isOwnTransfer,
    );
    if (!saved) {
      return;
    }
    // A reasoned transaction is handled: its Dashboard banner must
    // never reappear. An empty save leaves it pending.
    if (reason.isNotEmpty || result.isOwnTransfer) {
      await _ledger.removePendingReason(doc.id);
    }
    await _loadTransactions();
  }

  /// Signed amount for one transaction row, as in the history page:
  /// an explicit sign character plus the full Toman formatting, so
  /// direction never depends on colour alone. Bold, colour-blocked
  /// green for money in and red for money out.
  Widget _amountText(int amount, LocketColorScheme colors) {
    final color = amount < 0 ? colors.error.color : colors.success.color;
    final sign = amount < 0 ? '−' : '+';
    final digits = formatToman(amount.abs(), widget.locale);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Text(
        '$sign$digits',
        style: LocketTypography.balanceSmall.copyWith(color: color),
        maxLines: 1,
      ),
    );
  }

  /// One transaction row (R-149, Blu model adapted to Locket): the
  /// Design System list row with a direction icon, the description
  /// as the title, the date as the subtitle, and the bank + account
  /// plus the reason as the detail lines. A transaction with a
  /// recorded reason shows it small under the title; one with no
  /// reason shows a 'waiting for reason' line there instead, and
  /// tapping the row opens the reason sheet. The waiting line lives
  /// in the detail (not a pill under the amount): the trailing
  /// amount slot is only 92–110 px, and the pill overflowed it by
  /// 167 px. The amount carries an explicit +/- sign, so direction
  /// never depends on colour alone; a manual entry keeps its
  /// 'manual' marker under the amount, as in the history page.
  Widget _transactionRow(
    LedgerDocument doc,
    Map<String, BankAccount> accountsById,
  ) {
    final locale = widget.locale;
    final scheme = LocketTheme.colorsOf(context);
    final incoming = doc.amountToman >= 0;
    final description = doc.description.trim();
    final title = description.isEmpty
        ? AppStrings.t('transaction', locale)
        : description;
    final detailLines = <String>[];
    final accountLabel = _accountLabel(accountsById[doc.accountId]);
    if (accountLabel.isNotEmpty) {
      detailLines.add(accountLabel);
    }
    final reason = doc.reason.trim();
    if (reason.isNotEmpty) {
      detailLines.add('${AppStrings.t('reason', locale)}: $reason');
    } else if (!doc.isOwnTransfer) {
      // No reason yet, and not already explained as an own
      // transfer (R-118): the row waits for one. Tapping the row
      // opens the reason sheet.
      detailLines.add(AppStrings.t('waitingForReason', locale));
    }
    final subtitleDetail =
        detailLines.isEmpty ? null : detailLines.join('\n');
    return LayoutBuilder(
      builder: (context, constraints) {
        // Same narrow-width guard as the history page (U-N02): at
        // 320 px the amount slot drops to 92 px so the text column
        // keeps room for the title and the date.
        final amountMaxWidth = constraints.maxWidth < 340 ? 92.0 : 110.0;
        return Padding(
          padding: const EdgeInsets.only(bottom: LocketSpacing.cardGap),
          child: LocketCard(
            padding: EdgeInsets.zero,
            child: LocketListRow(
              icon: incoming ? Icons.arrow_downward : Icons.arrow_upward,
              title: title,
              subtitle: formatDateTimeMillis(
                doc.smsDateMillis ?? doc.createdAtMillis,
                locale,
              ),
              subtitleDetail: subtitleDetail,
              trailing: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: amountMaxWidth),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerEnd,
                      child: _amountText(doc.amountToman, scheme),
                    ),
                    if (doc.source == 'manual') ...[
                      const SizedBox(height: LocketSpacing.hairline),
                      Text(
                        AppStrings.t('manual', locale),
                        style: LocketTypography.caption.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              onTap: () => _openReasonSheet(doc),
            ),
          ),
        );
      },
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
              // R-142 (R-D7): text only, no button — the scan lives
              // on the Dashboard now, and the message names its
              // "Check SMS" tile. The permission banner below keeps
              // its action: it is the flow that grants the
              // permission.
              message: _sms.supportsSms
                  ? AppStrings.t('bankAccountsSmsNote', locale)
                  : AppStrings.t('smsNotAvailable', locale),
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
    final accountsById = {for (final a in _accounts) a.id: a};
    // R-149: the page is a lazy list — the header (banners, pager,
    // actions, section title) first, then the unified transaction
    // list, then the footer notes — so a long history never builds
    // all its rows at once.
    final header = <Widget>[
      // R-142 (R-D7): no scan button and no refresh button here
      // any more — the scan lives on the Dashboard ("Check SMS"
      // hero button + tile), and pull-to-refresh is the page's
      // one refresh. The progress bar below stays: it is
      // feedback while a scan runs, not an affordance.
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
      // R-149: the monthly report lives here now (moved from the
      // Accounting tab, R-087): the report reads the ledger across
      // all accounts, and this page is where the transactions are.
      // It is the page's one primary action, so it takes the filled
      // accent button. The View history and Record transaction
      // buttons are gone: the unified list below IS the history,
      // and the owner does not want a record-transaction button
      // on this page.
      LocketPrimaryButton(
        label: AppStrings.t('monthlyReport', locale),
        icon: Icons.bar_chart_outlined,
        expanded: true,
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => SpendingReportPage(locale: locale),
            ),
          );
        },
      ),
      const SizedBox(height: LocketSpacing.lg),
      LocketSectionHeader(
        title: AppStrings.t('transactions', locale),
      ),
      const SizedBox(height: LocketSpacing.sm),
    ];
    final footer = <Widget>[
      const SizedBox(height: LocketSpacing.md),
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
    ];
    // One empty-state item when there is no transaction yet, so the
    // list section never reads as a missing list.
    final rowCount = _transactions.isEmpty ? 1 : _transactions.length;
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(LocketSpacing.pagePadding),
        itemCount: header.length + rowCount + footer.length,
        itemBuilder: (context, index) {
          if (index < header.length) {
            return header[index];
          }
          final rowIndex = index - header.length;
          if (rowIndex < rowCount) {
            if (_transactions.isEmpty) {
              return Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: LocketSpacing.lg,
                ),
                child: LocketEmptyState(
                  icon: Icons.receipt_long,
                  tone: LocketEmptyStateTone.neutral,
                  title: AppStrings.t('noHistory', locale),
                ),
              );
            }
            return _transactionRow(
              _transactions[rowIndex],
              accountsById,
            );
          }
          return footer[index - header.length - rowCount];
        },
      ),
    );
  }
}
