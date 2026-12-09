import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/storage/local_store.dart';
import '../../core/design_system/design_system.dart';
import '../../core/utils/session_notice.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/sync/sync_reload_watcher.dart';
import '../../core/utils/balance_visibility.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/edit_sheet.dart';
import '../../core/widgets/page_header.dart';
import '../accounting/ledger_store.dart';
import '../accounting/net_worth_snapshots.dart';
import '../accounting/other_assets_page.dart';
import '../rates/daily_rates.dart';
import '../rates/price_provider.dart';
import '../reminders/dues.dart';
import '../reminders/reminders_page.dart';
import '../accounting/asset_valuation.dart' as valuation;
import '../accounting/manual_transaction_sheet.dart';
import '../sms/bank_detector.dart' show bankDisplayName;
import 'balance_check_banner.dart';
import 'dashboard_charts.dart';
import 'daily_rates_card.dart';
import 'pending_reason_banner.dart';

/// Re-exported so existing imports of the old bar-chart helpers
/// (tests, the harness) keep resolving after the donut moved here
/// (R-131, D-152).
export 'dashboard_charts.dart'
    show
        dashboardChartCategories,
        dashboardCategoryLabel,
        displayKindsLabel;

/// Dashboard overview: a prominent scoped total-balance panel, summary
/// cards, shortcut tiles, and a bar chart of the asset categories'
/// values in Toman. Every value comes from local data (starting at
/// 0); nothing is invented (R-021, R-022, R-052 section B).
///
/// Scope note (R-112, R-132): the total is bank balances plus every
/// valued asset — gold, coins, currency, crypto — converted at the
/// current rates, and the panel says so explicitly. The values
/// recompute reactively whenever the rates refresh (the shared
/// [RatesNotifier]); no manual refresh anywhere. Assets whose rate
/// is missing contribute nothing, never a number built from mixed
/// times.
class DashboardPage extends StatefulWidget {
  const DashboardPage({
    super.key,
    required this.locale,
    required this.onNavigate,
    this.ratesService,
    this.onOpenDetectedSenders,
    this.ledgerStore,
    this.syncController,
  });

  final String locale;
  final ValueChanged<int> onNavigate;

  /// Opens the detected-senders scan directly. When null, "Check SMS"
  /// falls back to the Accounting tab (the old behaviour).
  final VoidCallback? onOpenDetectedSenders;

  /// Injectable so tests use an in-memory ledger instead of the real
  /// store; production passes nothing and the banner reads the real
  /// ledger. Only the reason banner uses it — accounts and assets
  /// still load through the JSON store below.
  final LedgerStore? ledgerStore;

  /// Injectable so tests use a fake rates fetcher instead of the
  /// live TGJU endpoint; production passes nothing and the card
  /// creates the real service.
  final DailyRatesService? ratesService;

  /// Present when the build has a sync configuration (R-102): the
  /// page re-reads accounts, assets and pending reasons whenever
  /// synchronization applies changes, instead of keeping the initState
  /// snapshot while the IndexedStack keeps it mounted — the exact T3
  /// Windows case, where the dashboard kept showing "0 Other Assets"
  /// after the pull had already applied the asset.
  final SyncController? syncController;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  final JsonStore _store = JsonStore();
  List<OtherAsset> _assets = [];
  List<BankAccount> _accounts = [];
  List<Due> _upcomingDues = [];

  /// The net-worth history for the hero's trend sparkline (R-131).
  /// Local-only, best effort: a read failure just hides the line.
  List<NetWorthSnapshot> _snapshots = [];

  /// The full dues list (R-131): the 7-day card shows the window,
  /// and the "balance after obligations" line sums the month's
  /// remaining payables over the whole list.
  List<Due> _allDues = [];
  bool _refreshing = false;

  /// True only until the first load finishes (R-125): the hero
  /// value and the summary values are skeleton bars until then,
  /// instead of flashing zeros. Later loads (pull-to-refresh, sync)
  /// keep the old values on screen, so this never turns true again.
  bool _loading = true;

  /// R-142 (R-D6): whether the Overview section (summary cards +
  /// donut) is expanded. It starts collapsed — the hero, rates and
  /// obligations are the first paint — and the choice is persisted
  /// in SharedPreferences under `dashboard_overview_expanded`
  /// ('1'/'0', through JsonStore, the BalanceVisibility pattern),
  /// local-only, never synced.
  bool _overviewExpanded = false;

  /// R-148: whether the Overview fold content is mounted. It mounts
  /// on expand (so the height animation has content to reveal) and
  /// unmounts when the collapse finishes (onEnd), so a settled
  /// collapsed fold keeps the summary values and the donut out of
  /// the widget tree.
  bool _overviewContentMounted = false;

  /// The latest rates, shared with the Other Assets page (R-132).
  /// The hero total and the chart recompute reactively when the
  /// rates refresh — the page never fetches on its own.
  DailyRates? get _rates => RatesNotifier.latest.value;

  void _onRatesChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  /// The rates card's refresh signal (R-124): the Dashboard keeps
  /// one refresh per page, and the card refetches whenever this
  /// value changes.
  final ValueNotifier<int> _ratesRefreshSignal = ValueNotifier<int>(0);

  /// Newly detected SMS transactions still waiting for a reason
  /// (R-088). Only the first is shown; handling it reveals the
  /// next, so the Dashboard never stacks banners.
  List<LedgerDocument> _pendingDocs = [];

  /// Bank-stated balances held for the owner's decision (R-116).
  /// Only the first is shown, and it is shown ahead of the reason
  /// banner: a wrong balance affects every number on the page, so
  /// it is decided first.
  List<PendingBalanceCheck> _pendingBalanceChecks = [];

  LedgerStore get _ledger => widget.ledgerStore ?? LedgerStore();

  /// Re-reads the page data when synchronization applies changes
  /// (R-102).
  late final SyncReloadWatcher _syncWatcher = SyncReloadWatcher(
    widget.syncController,
    _onSyncDataChanged,
  );

  void _onSyncDataChanged() {
    _load();
  }

  @override
  void initState() {
    super.initState();
    _syncWatcher.start();
    RatesNotifier.latest.addListener(_onRatesChanged);
    // Seed the shared rates from the device cache once per app run
    // (R-132): the hero prices itself from the cache even before
    // the rates card's first fetch completes.
    unawaited(RatesNotifier.ensureSeeded());
    _load();
    _loadOverviewExpanded();
  }

  /// R-142 (R-D6): restores the persisted Overview state. The
  /// default is collapsed, so a missing key leaves the section
  /// folded.
  Future<void> _loadOverviewExpanded() async {
    final expanded = await JsonStore().loadString(
      'dashboard_overview_expanded',
    ) ==
        '1';
    if (mounted) {
      setState(() {
        _overviewExpanded = expanded;
        // R-148: a restored expanded state mounts its content so
        // the fold opens with the height animation on load.
        _overviewContentMounted = expanded;
      });
    }
  }

  /// R-142 (R-D6): flips the Overview section and persists the
  /// choice. The write is best-effort (the BalanceVisibility
  /// pattern): a failed preference write must not break the toggle.
  Future<void> _toggleOverview() async {
    final next = !_overviewExpanded;
    setState(() {
      _overviewExpanded = next;
      // R-148: mount immediately on either toggle, so the height
      // animation always has content to reveal or clip; the
      // collapse unmounts it again in onEnd.
      _overviewContentMounted = true;
    });
    try {
      await JsonStore().saveString(
        'dashboard_overview_expanded',
        next ? '1' : '0',
      );
    } catch (_) {
      // Best-effort; the in-memory state is already correct.
    }
  }

  @override
  void dispose() {
    _syncWatcher.stop();
    RatesNotifier.latest.removeListener(_onRatesChanged);
    _ratesRefreshSignal.dispose();
    super.dispose();
  }

  /// A manual refresh (U-N2): the same reload the pull gesture
  /// does, with the button showing a spinner while it runs so the
  /// tap has visible feedback. It also fires the rates signal, so
  /// the rates card refetches on the same tap (R-124) — the page
  /// has one refresh, not two.
  Future<void> _refresh() async {
    if (_refreshing) {
      return;
    }
    setState(() {
      _refreshing = true;
    });
    await _load();
    _ratesRefreshSignal.value++;
    if (mounted) {
      setState(() {
        _refreshing = false;
      });
    }
  }

  Future<void> _load() async {
    // C-01: a corrupt stored list throws instead of reading as
    // empty; show the failure instead of silently showing zeros.
    try {
      final assets = await _store.loadList('other_assets');
      final accounts = await _store.loadList('bank_accounts');
      // The 7-day obligations window (R-115 step B / R-131). A dues
      // read failure never blocks the rest of the page: the card
      // hides instead.
      try {
        _allDues = await DuesStore().load();
        _upcomingDues = duesWithinDays(_allDues, 7);
      } catch (_) {
        _allDues = [];
        _upcomingDues = [];
      }
      final pending = await _ledger.pendingReasonDocuments();
      final balanceChecks = await _ledger.pendingBalanceChecks();
      // The hero trend (R-131): a snapshot read failure hides the
      // sparkline, never the page.
      try {
        _snapshots = await NetWorthSnapshotStore().load();
      } catch (_) {
        _snapshots = [];
      }
      final parsedAccounts =
          accounts.map(BankAccount.fromJson).toList();
      // An account with an empty id is corruption (R3-C01, same
      // fail-closed rule as LedgerStore.loadAccounts): this page
      // reads the raw list, so it checks here instead of relying on
      // the store. Assets are not checked here: their ids are unused
      // for the totals, and the owning page heals a missing id.
      if (parsedAccounts.any((a) => a.id.isEmpty)) {
        throw CorruptStoreException('bank_accounts');
      }
      if (mounted) {
        setState(() {
          _assets = assets.map(OtherAsset.fromJson).toList();
          _accounts = parsedAccounts;
          _pendingDocs = pending;
          _pendingBalanceChecks = balanceChecks;
          _loading = false;
        });
      }
      // The app-open snapshot fallback (R-132): after the first
      // successful load, when today has no entry yet.
      await _recordSnapshot();
    } catch (_) {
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

  /// Reloads only the pending banner lists after one banner was
  /// handled, so the next pending banner appears (or none, when the
  /// lists are empty) without reloading the whole page.
  Future<void> _loadPending() async {
    try {
      final pending = await _ledger.pendingReasonDocuments();
      final balanceChecks = await _ledger.pendingBalanceChecks();
      if (mounted) {
        setState(() {
          _pendingDocs = pending;
          _pendingBalanceChecks = balanceChecks;
        });
      }
    } catch (_) {
      // The banner lists failed to load; the rest of the Dashboard
      // already shows, so there is nothing to report — the next
      // page load retries.
    }
  }

  String _accountNameFor(String accountId) {
    for (final account in _accounts) {
      if (account.id == accountId) {
        return account.bankName;
      }
    }
    return '';
  }

  /// "Add reason" on the banner: opens the reason sheet for the
  /// transaction (with the owner's most-used reasons as chips and
  /// the Own-transfer chip, R-118), saves the typed reason and the
  /// own-transfer flag, then removes the document from the pending
  /// list so its banner never reappears. Dismissing the sheet (null)
  /// leaves everything untouched.
  Future<void> _handleAddReason(LedgerDocument doc) async {
    List<String> topReasons = const [];
    try {
      topReasons = await _ledger.mostUsedReasons();
    } catch (_) {
      // The chips are optional: a ledger read failure leaves the
      // sheet with free text only.
    }
    if (!mounted) {
      return;
    }
    final result = await showTransactionReasonSheet(
      context: context,
      locale: widget.locale,
      initialReason: doc.reason,
      topReasons: topReasons,
    );
    if (result == null || !mounted) {
      return;
    }
    final saved = await _ledger.setDocumentReason(
      doc.id,
      result.reason,
      isOwnTransfer: result.isOwnTransfer,
    );
    if (!mounted) {
      return;
    }
    if (!saved) {
      showLocketSnackBar(
        context,
        AppStrings.t('saveFailed', widget.locale),
      );
      return;
    }
    await _ledger.removePendingReason(doc.id);
    await _loadPending();
  }

  /// "No reason" on the banner: records the transaction with no
  /// reason (the reason stays empty) and removes it from the
  /// pending list, so its banner never reappears.
  Future<void> _handleNoReason(LedgerDocument doc) async {
    await _ledger.removePendingReason(doc.id);
    await _loadPending();
  }

  /// "Accept" on the balance banner (R-116): writes the adjustment
  /// the SMS would have written, so the balance becomes the stated
  /// balance. The whole page reloads afterwards: the hero total and
  /// the account list must show the new balance at once.
  Future<void> _handleAcceptBalanceCheck(
    PendingBalanceCheck check,
  ) async {
    // H-1 (D-157): when the stated balance is about ten times the
    // previous one (or a tenth of it), accepting asks once more. The
    // R-104 campaign-SMS failure wrote a 2 Toman balance, so a 10x
    // jump is exactly the wrong-write this second look must catch.
    // "Accept" itself is already demoted to an outlined button in the
    // banner, so the confirm dialog repeats the amounts in plain
    // words and the confirm Accept stays an outlined button too —
    // never the filled primary.
    if (check.previousBalanceToman > 0) {
      final ratio = check.statedBalanceToman / check.previousBalanceToman;
      if (ratio >= 10 || ratio <= 0.1) {
        final locale = widget.locale;
        final name = bankDisplayName(
          _accountNameFor(check.accountId),
          locale,
        );
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            icon: Icon(
              Icons.warning_amber_outlined,
              size: 28,
              color: LocketTheme.colorsOf(context).warning.color,
            ),
            title: Text(
              AppStrings.t('acceptBalanceConfirmTitle', locale),
            ),
            content: Text(
              AppStrings.t('acceptBalanceConfirmBody', locale)
                  .replaceAll('{account}', name)
                  .replaceAll(
                    '{stated}',
                    formatToman(check.statedBalanceToman, locale),
                  )
                  .replaceAll(
                    '{previous}',
                    formatToman(check.previousBalanceToman, locale),
                  )
                  .replaceAll(
                    '{times}',
                    _orderOfMagnitudeLabel(ratio, locale),
                  ),
            ),
            actions: [
              LocketTextButton(
                label: AppStrings.t('cancel', locale),
                onPressed: () => Navigator.of(dialogContext).pop(false),
              ),
              LocketSecondaryButton(
                label: AppStrings.t('accept', locale),
                onPressed: () => Navigator.of(dialogContext).pop(true),
              ),
            ],
          ),
        );
        if (confirmed != true) {
          return;
        }
      }
    }
    final accepted = await _ledger.acceptPendingBalanceCheck(check.id);
    if (!mounted) {
      return;
    }
    if (!accepted) {
      showLocketSnackBar(
        context,
        AppStrings.t('saveFailed', widget.locale),
      );
      return;
    }
    await _load();
    if (mounted) {
      showLocketSnackBar(
        context,
        AppStrings.t('balanceUpdated', widget.locale),
      );
    }
  }

  /// "Ignore" on the balance banner (R-116): drops the stated
  /// balance, so no adjustment is written and the balance stays as
  /// it was. Silent like "No reason": the banner just goes away.
  Future<void> _handleIgnoreBalanceCheck(
    PendingBalanceCheck check,
  ) async {
    await _ledger.ignorePendingBalanceCheck(check.id);
    await _loadPending();
  }

  /// The rough size of the jump between the stated and the previous
  /// balance, in locale digits (H-1, D-157): 12.3 -> "12", 10 -> "10",
  /// 0.07 -> the locale's "less than 0.1" wording (the
  /// `timesLessThanOne` string). One decimal below ten, whole numbers
  /// above, and a words-not-number floor for a collapse of more than
  /// a decade — the dialog body already shows both amounts in full.
  String _orderOfMagnitudeLabel(double ratio, String locale) {
    if (ratio < 0.1) {
      return AppStrings.t('timesLessThanOne', locale);
    }
    if (ratio >= 10) {
      return formatNumber(ratio.round(), locale);
    }
    return formatDecimal(ratio, locale, maxDecimals: 1);
  }

  /// Bank balances plus every valued asset, in Toman (R-112/R-132).
  /// This is the only combined figure on the page and the hero panel
  /// states that scope. Assets whose rate is missing contribute
  /// nothing, never a number built from mixed times.
  int get _totalBalance {
    return valuation.portfolioTotalToman(
      bankTotalToman: _bankTotal,
      assets: _assets,
      rates: _rates,
    );
  }

  int get _bankTotal {
    return _accounts.fold<int>(0, (sum, a) => sum + a.balanceToman);
  }

  /// The assets' values per category, all in Toman (R-132). The old
  /// mixed-unit totals (Toman + dollars + grams + units added
  /// together) are gone: every category is converted at the current
  /// rates first, and an asset with no rate contributes nothing.
  Map<String, int> get _categoryTotals {
    return valuation.assetCategoryTotalsToman(_assets, _rates);
  }

  /// Writes today's net-worth snapshot when the day has none yet
  /// (R-132, the app-open fallback; the nightly job comes in Phase
  /// 3). Snapshots are local-only and never synchronized. A failure
  /// is silent: the chart loses a day, nothing else.
  Future<void> _recordSnapshot() async {
    try {
      final store = NetWorthSnapshotStore();
      final now = DateTime.now().millisecondsSinceEpoch;
      if (!await store.needsSnapshotFor(now)) {
        return;
      }
      final assetsTotal = _categoryTotals.values
          .fold<int>(0, (sum, value) => sum + value);
      await store.record(
        totalToman: _bankTotal + assetsTotal,
        banksToman: _bankTotal,
        assetsToman: assetsTotal,
        nowMillis: now,
      );
    } catch (_) {
      // A lost snapshot is a lost chart day, never a crash.
    }
  }

  /// R-142 (R-D6): the Overview fold header — the section title
  /// with a chevron, tappable. The merged semantics node carries
  /// the button flag and the expanded state, so a screen reader
  /// announces whether the section is open. The title keeps the
  /// sectionTitle style the other Dashboard sections use.
  Widget _overviewHeader(String locale) {
    final colors = LocketTheme.colorsOf(context);
    return MergeSemantics(
      child: Semantics(
        button: true,
        expanded: _overviewExpanded,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: _toggleOverview,
            borderRadius: BorderRadius.circular(LocketRadii.medium),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                vertical: LocketSpacing.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      AppStrings.t('overview', locale),
                      style: LocketTypography.sectionTitle.copyWith(
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                  // R-148: one down chevron that rotates smoothly
                  // instead of swapping icons: half a turn (180 deg)
                  // points it up when expanded, so the direction is
                  // always correct in both states. The timing is the
                  // motion token; reduced motion jumps to the end.
                  AnimatedRotation(
                    turns: _overviewExpanded ? 0.5 : 0.0,
                    duration: LocketMotion.durationFor(
                      context,
                      LocketMotion.medium,
                    ),
                    curve: LocketMotion.standard,
                    child: Icon(
                      Icons.keyboard_arrow_down,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Summary card for one group: label, main value, supporting line.
  /// Bold (R-093): the value is a large heavy numeral and the icon
  /// sits in an accent tile, so the card reads as a number first.
  /// When [maskedValue] is given, the value slot listens to the
  /// balance-hide setting (R-122) and shows the mask instead of the
  /// amount while balances are hidden. While [loading] is true the
  /// value slot is a skeleton bar (R-125), so the card never
  /// flashes a zero before the first load finishes.
  Widget _summaryCard({
    required IconData icon,
    required String label,
    required String value,
    // L-11 (UI/UX audit 2026-12-07, D-157): optional — the Assets
    // Count card passes null, because its old subtitle was a wrapping
    // unit list ("Toman · USD · gram · unit") that read as metadata,
    // not information; the per-asset rows already carry the units.
    String? support,
    String? maskedValue,
    bool loading = false,
    Duration delay = Duration.zero,
  }) {
    final colors = LocketTheme.colorsOf(context);
    return LocketEntrance(
      delay: delay,
      child: LocketCard(
      // R-146: the summary cards carry the subtle card gradient.
      gradient: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(LocketRadii.medium),
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 22, color: colors.primaryText),
              ),
              const SizedBox(width: LocketSpacing.md),
              Expanded(
                child: Text(
                  label,
                  style: LocketTypography.bodyMedium.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          // L-1 (D-157): the gap above the value is one step larger
          // than before, so a label that wraps to two lines at 1.3x
          // text scale does not crowd the numeral — the card grows
          // taller instead of squeezing it. FittedBox: a long value
          // scales down instead of overflowing the narrow card.
          const SizedBox(height: LocketSpacing.lg),
          if (loading)
            const LocketSkeleton(width: 120, height: 28)
          else
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: maskedValue == null
                  ? Text(
                      value,
                      style: LocketTypography.balanceMedium,
                      maxLines: 1,
                    )
                  : ValueListenableBuilder<bool>(
                      valueListenable: BalanceVisibility.hidden,
                      builder: (context, hidden, child) {
                        return Text(
                          hidden ? maskedValue : value,
                          style: LocketTypography.balanceMedium,
                          maxLines: 1,
                        );
                      },
                    ),
            ),
          const SizedBox(height: LocketSpacing.xs),
          if (support != null)
            Text(
              support,
              style: LocketTypography.caption.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
        ],
      ),
      ),
    );
  }

  /// Shortcut tile: icon, label, chevron. Shortcuts stay secondary to
  /// the financial information above (R-052 section B). The icon
  /// tile is accent (R-093), the same tile as the summary cards, so
  /// the action row reads as part of the page instead of a neutral
  /// list; the destination is recognisable by its icon and label.
  Widget _shortcutTile(
    String label,
    IconData icon,
    VoidCallback onTap, {
    Duration delay = Duration.zero,
  }) {
    final colors = LocketTheme.colorsOf(context);
    return LocketEntrance(
      delay: delay,
      child: LocketCard(
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(LocketRadii.medium),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 22, color: colors.primaryText),
          ),
          const SizedBox(width: LocketSpacing.md),
          Expanded(child: Text(label, style: LocketTypography.cardTitle)),
          Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
        ],
      ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final scheme = LocketTheme.colorsOf(context);
    final totals = _categoryTotals;
    final hasChartData = totals.values.any((value) => value > 0);
    final width = MediaQuery.of(context).size.width;
    final pagePadding = LocketLayout.pagePaddingFor(width);
    return RefreshIndicator(
      onRefresh: _refresh,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: LocketLayout.maxContentWidth,
          ),
          child: // R-140 (UI/UX audit 2026-12-07 phase 3): a
              // SingleChildScrollView + Column, not a ListView. The
              // dashboard's children are a FIXED, short set (header,
              // banners, hero, rates, dues, overview, quick actions,
              // tiles, donut) — never data rows — so lazy slivers buy
              // nothing, and their extent ESTIMATION is a real
              // hazard: with the resting scroll position just past
              // the build boundary, the summary-cards row was built
              // one frame and estimated the next, maxScrollExtent
              // flipped between two values (a 41 px gap between the
              // row's real height and the estimate), and the
              // ballistic chase never settled. A non-lazy column has
              // an exact extent on every frame; the physics,
              // padding, pull-to-refresh and layout below are
              // unchanged.
              SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(pagePadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
              PageHeader(
                title: AppStrings.t('dashboard', locale),
                subtitle: AppStrings.t('dashboardSubtitle', locale),
              ),
              // R-116: the balance banner for the oldest held
              // balance check, ahead of the reason banner: a wrong
              // balance affects every number on the page, so it is
              // decided first. Handling it reveals the next banner.
              // R-088: the reason banner for the oldest newly
              // detected SMS transaction still waiting for a
              // reason, at the top of the Dashboard. Handling it
              // (add a reason, or no reason) reveals the next one.
              if (_pendingBalanceChecks.isNotEmpty) ...[
                const SizedBox(height: LocketSpacing.xl),
                BalanceCheckBanner(
                  check: _pendingBalanceChecks.first,
                  accountName: _accountNameFor(
                    _pendingBalanceChecks.first.accountId,
                  ),
                  locale: locale,
                  onAccept: () => _handleAcceptBalanceCheck(
                    _pendingBalanceChecks.first,
                  ),
                  onIgnore: () => _handleIgnoreBalanceCheck(
                    _pendingBalanceChecks.first,
                  ),
                ),
              ] else if (_pendingDocs.isNotEmpty) ...[
                const SizedBox(height: LocketSpacing.xl),
                TransactionReasonBanner(
                  document: _pendingDocs.first,
                  accountName: _accountNameFor(_pendingDocs.first.accountId),
                  locale: locale,
                  onAddReason: () => _handleAddReason(_pendingDocs.first),
                  onNoReason: () => _handleNoReason(_pendingDocs.first),
                ),
              ],
              const SizedBox(height: LocketSpacing.xl),
              // Bold hero (R-093, R-139, D-154): the total balance is
              // the billboard — a solid accent flood with the
              // huge w800 balance in the on-hero ink, the counts as
              // pills, and the actions in the on-hero ink. The hero
              // is information, not a banner: no progress bar, no
              // decorative pill (U-N10). The on-hero pair is white
              // on the deep navy hero fill: 17.31:1 in both themes.
              // Round 3 (D-073): the page settles in one calm wave —
              // hero first, then rates, overview, shortcuts, chart.
              LocketEntrance(
                child: // M-8 (UI/UX audit 2026-12-07, D-157): the light
                    // hero stays the deep navy flood — D-159 mandates
                    // it. R-146 reverses the M-8 tightening at the
                    // owner's request (the hero felt small): the
                    // padding grows, the figure grows, and the chart
                    // grows, while the fill stays the deep navy
                    // gradient (D-159, R-146).
                    LocketGradientHero(
                  padding: const EdgeInsets.fromLTRB(
                    LocketSpacing.xxl,
                    LocketSpacing.xxl,
                    LocketSpacing.xxl,
                    LocketSpacing.xxl,
                  ),
                  child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.account_balance_wallet,
                          size: 20,
                          color: scheme.onHero,
                        ),
                        const SizedBox(width: LocketSpacing.sm),
                        Expanded(
                          child: Text(
                            AppStrings.t('totalBalance', locale),
                            style: LocketTypography.overlineLabel.copyWith(
                              color: scheme.onHero,
                            ),
                          ),
                        ),
                        // R-122: hide the amounts. The eye sits next
                        // to the label; the setting is local-only and
                        // persisted, and the same toggle hides the
                        // bank total and the card balances.
                        ValueListenableBuilder<bool>(
                          valueListenable: BalanceVisibility.hidden,
                          builder: (context, hidden, child) {
                            return IconButton(
                              icon: Icon(
                                hidden
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                                color: scheme.onHero,
                              ),
                              tooltip: AppStrings.t(
                                hidden ? 'showBalances' : 'hideBalances',
                                locale,
                              ),
                              onPressed: () {
                                BalanceVisibility.setHidden(!hidden);
                              },
                            );
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: LocketSpacing.sm),
                    // R-125: a skeleton bar until the first load
                    // finishes, so the hero never flashes a zero.
                    if (_loading)
                      const LocketSkeleton(width: 220, height: 56)
                    else
                      // R-122: the hidden balance is three dots in
                      // the same hero style, so the layout does not
                      // jump when the eye is tapped.
                      ValueListenableBuilder<bool>(
                        valueListenable: BalanceVisibility.hidden,
                        builder: (context, hidden, child) {
                          if (hidden) {
                            return Text(
                              BalanceVisibility.maskedText,
                              style: LocketTypography.balanceHero.copyWith(
                                color: scheme.onHero,
                              ),
                            );
                          }
                          // Round 3 (D-073): the hero balance counts
                          // up from zero on first load and from the
                          // previous total whenever it changes,
                          // instead of jumping.
                          return FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: LocketCountUp(
                              value: _totalBalance.toDouble(),
                              format: (animated) =>
                                  formatToman(animated.round(), locale),
                              style: LocketTypography.balanceHero.copyWith(
                                color: scheme.onHero,
                              ),
                            ),
                          );
                        },
                      ),
                    const SizedBox(height: LocketSpacing.sm),
                    Text(
                      AppStrings.t('totalBalanceScopeValued', locale),
                      style: LocketTypography.bodyMedium.copyWith(
                        // U-M02: solid on-hero ink, not a faded tint —
                        // the faded scope line failed the text bar in
                        // dark mode once; solid `--on-accent` on the
                        // accent flood is 6.24:1 (light) / 7.91:1
                        // (dark).
                        color: scheme.onHero,
                      ),
                    ),
                    // R-131: the net-worth trend, a smooth on-hero
                    // curve from the daily snapshots (R-146). Invisible
                    // under two points (one day has no trend).
                    if (!_loading && _snapshots.length >= 2) ...[
                      const SizedBox(height: LocketSpacing.md),
                      NetWorthSparkline(snapshots: _snapshots),
                    ],
                    const SizedBox(height: LocketSpacing.lg),
                    // Wrap, not Row: the pills must never overflow on
                    // narrow phones or large text scales.
                    Wrap(
                      spacing: LocketSpacing.sm,
                      runSpacing: LocketSpacing.sm,
                      children: [
                        _heroChip(
                          AppStrings.t('bankAccounts', locale),
                          formatNumber(_accounts.length, locale),
                        ),
                        _heroChip(
                          AppStrings.t('otherAssets', locale),
                          formatNumber(_assets.length, locale),
                        ),
                      ],
                    ),
                    const SizedBox(height: LocketSpacing.lg),
                    // R-142 (R-D7): the hero refresh button is gone —
                    // pull-to-refresh is the page's one refresh, and
                    // the rates refetch on the same signal (R-124).
                    // M-3 (D-157): this is the documented ON-HERO
                    // variant of "Check SMS", not a second primary —
                    // the flood is dark in light mode and deep in
                    // dark mode, so the on-surface filled primary
                    // would be invisible or loud here. Outlined
                    // on-hero ink is the one consistent treatment
                    // for this action on the hero; the on-surface
                    // treatment is the quick action tile below.
                    LocketSecondaryButton(
                      label: AppStrings.t('checkSms', locale),
                      icon: Icons.sms_outlined,
                      foregroundColor: scheme.onHero,
                      borderColor: scheme.onHero,
                      // U-S30: "Check SMS" goes to the scan
                      // itself, not to the Accounting tab.
                      onPressed:
                          widget.onOpenDetectedSenders ??
                          () => widget.onNavigate(1),
                    ),
                  ],
                ),
                ),
              ),
              const SizedBox(height: LocketSpacing.sectionGap),
              // Daily market rates (R-065): fetched from TGJU when the
              // Dashboard opens and on manual refresh; the card handles
              // its own loading, cache and error states.
              LocketEntrance(
                delay: const Duration(milliseconds: 60),
                child: DailyRatesCard(
                  locale: locale,
                  service: widget.ratesService,
                  refreshSignal: _ratesRefreshSignal,
                ),
              ),
              // R-115 step B / R-131: the 7-day obligations card,
              // between the rates and the overview.
              if (_upcomingDues.isNotEmpty) ...[
                const SizedBox(height: LocketSpacing.sectionGap),
                _upcomingDuesCard(locale, scheme),
              ],
              const SizedBox(height: LocketSpacing.sectionGap),
              // R-142 (R-D6): the Overview section is one collapsible
              // fold — the summary cards and the donut live inside
              // it, so the first paint is the hero, the rates and the
              // obligations. The header is the toggle (Q1: starts
              // collapsed); the choice persists.
              // R-148: the fold is a smooth accordion, not an instant
              // show/hide — the height animates (TweenAnimationBuilder
              // drives an Align heightFactor, clipped from the top)
              // and the header chevron rotates with it. The content
              // mounts on expand and unmounts when the collapse
              // finishes (onEnd), so both directions clip
              // progressively while a settled collapsed fold keeps
              // the summary values and the donut out of the widget
              // tree — the R-142 first paint shows the total only
              // in the hero, and the entrance replays on expand.
              _overviewHeader(locale),
              TweenAnimationBuilder<double>(
                key: const ValueKey('overviewFold'),
                tween: Tween<double>(end: _overviewExpanded ? 1.0 : 0.0),
                duration: LocketMotion.durationFor(
                  context,
                  LocketMotion.medium,
                ),
                curve: LocketMotion.standard,
                builder: (context, factor, child) {
                  return ClipRect(
                    child: Align(
                      alignment: Alignment.topCenter,
                      heightFactor: factor,
                      child: child,
                    ),
                  );
                },
                onEnd: () {
                  // R-148: once the collapse finishes, unmount
                  // the content so a settled collapsed fold keeps
                  // the summary values and the donut out of the
                  // widget tree (the R-142 first paint shows the
                  // total only in the hero). Expanding mounts it
                  // again first, so the entrance replays as before.
                  if (!_overviewExpanded &&
                      _overviewContentMounted &&
                      mounted) {
                    setState(() {
                      _overviewContentMounted = false;
                    });
                  }
                },
                child: ExcludeSemantics(
                  excluding: !_overviewExpanded,
                  child: Column(
                    children: _overviewContentMounted
                        ? [
                            const SizedBox(height: LocketSpacing.md),
                            // Below ~360px the two cards would each be under 140px
                            // wide, so they stack full-width instead of sitting
                            // side by side. IntrinsicHeight keeps the side-by-side
                            // cards equal in height; the unbounded ListView height
                            // itself is never imposed on them.
                            if (width < 360) ...[
                              _summaryCard(
                                delay: const Duration(milliseconds: 120),
                                icon: Icons.account_balance,
                                label: AppStrings.t('bankTotal', locale),
                                value: formatToman(_bankTotal, locale),
                                support:
                                    '${formatNumber(_accounts.length, locale)} '
                                    '${AppStrings.t('bankAccounts', locale)}',
                                maskedValue: BalanceVisibility.maskedText,
                                loading: _loading,
                              ),
                              const SizedBox(height: LocketSpacing.cardGap),
                              _summaryCard(
                                delay: const Duration(milliseconds: 120),
                                icon: Icons.pie_chart,
                                label: AppStrings.t('assetsCount', locale),
                                value: formatNumber(_assets.length, locale),
                                loading: _loading,
                              ),
                            ] else
                              IntrinsicHeight(
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Expanded(
                                      child: _summaryCard(
                                delay: const Duration(milliseconds: 120),
                                        icon: Icons.account_balance,
                                        label: AppStrings.t('bankTotal', locale),
                                        value: formatToman(_bankTotal, locale),
                                        support:
                                            '${formatNumber(_accounts.length, locale)} '
                                            '${AppStrings.t('bankAccounts', locale)}',
                                        maskedValue: BalanceVisibility.maskedText,
                                        loading: _loading,
                                      ),
                                    ),
                                    const SizedBox(width: LocketSpacing.cardGap),
                                    Expanded(
                                      child: _summaryCard(
                                delay: const Duration(milliseconds: 120),
                                        icon: Icons.pie_chart,
                                        label: AppStrings.t('assetsCount', locale),
                                        value: formatNumber(_assets.length, locale),
                                        loading: _loading,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            // R-142 (R-D6): the donut lives inside the Overview
                            // fold now — moved, not rewritten — under the summary
                            // cards it summarises.
                            const SizedBox(height: LocketSpacing.cardGap),
                            LocketEntrance(
                              delay: const Duration(milliseconds: 240),
                              child: LocketCard(
                              // R-146: the Overview donut card carries
                              // the subtle card gradient.
                              gradient: true,
                              child: hasChartData
                                  ? Column(
                                      children: [
                                        // R-131: the breakdown is a donut — bank
                                        // plus the five valued categories, all in
                                        // Toman. U-S24: the painted slices are
                                        // invisible to screen readers; the
                                        // semantics label reads each slice with
                                        // its value instead.
                                        CategoryDonutChart(
                                          segments: donutSegments(
                                            bankToman: _bankTotal,
                                            categoryTotals: totals,
                                            colors: donutSliceColors(scheme),
                                          ),
                                          totalToman: _totalBalance,
                                          locale: locale,
                                        ),
                                        const SizedBox(height: LocketSpacing.md),
                                        Text(
                                          AppStrings.t('chartTomanNote', locale),
                                          style: LocketTypography.caption.copyWith(
                                            color: scheme.onSurfaceVariant,
                                          ),
                                          textAlign: TextAlign.center,
                                        ),
                                      ],
                                    )
                                  : LocketEmptyState(
                                      icon: Icons.bar_chart,
                                      title: AppStrings.t('charts', locale),
                                      message: AppStrings.t('chartEmpty', locale),
                                      actionLabel: AppStrings.t('accounting', locale),
                                      onAction: () => widget.onNavigate(1),
                                    ),
                              ),
                            ),
                          ]
                        : const <Widget>[],
                  ),
                ),
              ),
              const SizedBox(height: LocketSpacing.sectionGap),
              // R-131: quick actions — the three actions the spec
              // names, one tap each. The Notebook and the monthly
              // report keep their tiles below: same section, one
              // calm list, no lost entry point.
              LocketSectionHeader(
                title: AppStrings.t('quickActions', locale),
              ),
              const SizedBox(height: LocketSpacing.md),
              _shortcutTile(
                AppStrings.t('newTransaction', locale),
                Icons.add_card,
                _openManualTransactionSheet,
                delay: const Duration(milliseconds: 180),
              ),
              const SizedBox(height: LocketSpacing.cardGap),
              _shortcutTile(
                AppStrings.t('newReminder', locale),
                Icons.alarm_add_outlined,
                _openNewReminderSheet,
                delay: const Duration(milliseconds: 180),
              ),
              const SizedBox(height: LocketSpacing.cardGap),
              _shortcutTile(
                AppStrings.t('checkSms', locale),
                Icons.sms_outlined,
                widget.onOpenDetectedSenders ??
                    () => widget.onNavigate(1),
                delay: const Duration(milliseconds: 180),
              ),
              const SizedBox(height: LocketSpacing.sectionGap),
            ],
            ),
          ),
        ),
      ),
    );
  }

  /// The upcoming-obligations card (R-115 step B / R-131): the
  /// pending dues of the next 7 days with direction colouring, the
  /// pay/receive totals for the window, and the "balance after this
  /// month's obligations" line — the current total minus what is
  /// still owed before the month ends (Jalali month in Persian,
  /// Gregorian in English, D-143(2)). The full list lives on the
  /// Reminders tab.
  Widget _upcomingDuesCard(String locale, LocketColorScheme scheme) {
    // The window totals: what must go out and what should come in
    // over the next 7 days.
    final pay = _upcomingDues
        .where((d) => d.direction == 'pay')
        .fold<int>(0, (sum, d) => sum + d.remainingToman);
    final receive = _upcomingDues
        .where((d) => d.direction == 'receive')
        .fold<int>(0, (sum, d) => sum + d.remainingToman);
    // R-131: the current total minus this month's remaining
    // payables. The month follows the locale calendar.
    final nowMillis = DateTime.now().millisecondsSinceEpoch;
    final monthPayables = monthRemainingPayablesToman(
      _allDues,
      nowMillis,
      locale,
    );
    final after = _totalBalance - monthPayables;
    return LocketEntrance(
      delay: const Duration(milliseconds: 90),
      child: LocketCard(
        // R-146: the upcoming-dues card carries the subtle card
        // gradient.
        gradient: true,
        onTap: () => widget.onNavigate(2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius:
                        BorderRadius.circular(LocketRadii.medium),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.event_note_outlined,
                    size: 22,
                    color: scheme.primaryText,
                  ),
                ),
                const SizedBox(width: LocketSpacing.md),
                Expanded(
                  child: Text(
                    AppStrings.t('upcomingDues', locale),
                    style: LocketTypography.cardTitle,
                  ),
                ),
              ],
            ),
            const SizedBox(height: LocketSpacing.sm),
            // The window totals (R-131): pay in the error colour,
            // receive in the success colour — the same pairing the
            // rows below use, so the card reads in one pass.
            Row(
              children: [
                Text(
                  '${AppStrings.t('duesPayTotal', locale)}: ',
                  style: LocketTypography.labelLarge.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  formatNumber(pay, locale),
                  style: LocketTypography.numberText.copyWith(
                    color: scheme.error.color,
                  ),
                ),
                const SizedBox(width: LocketSpacing.lg),
                Text(
                  '${AppStrings.t('duesReceiveTotal', locale)}: ',
                  style: LocketTypography.labelLarge.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  formatNumber(receive, locale),
                  style: LocketTypography.numberText.copyWith(
                    color: scheme.success.color,
                  ),
                ),
              ],
            ),
            const SizedBox(height: LocketSpacing.sm),
            for (final due in _upcomingDues.take(3))
              Padding(
                padding:
                    const EdgeInsets.only(bottom: LocketSpacing.xs),
                child: Row(
                  children: [
                    Icon(
                      due.direction == 'pay'
                          ? Icons.arrow_upward
                          : Icons.arrow_downward,
                      size: 14,
                      color: due.direction == 'pay'
                          ? scheme.error.color
                          : scheme.success.color,
                    ),
                    const SizedBox(width: LocketSpacing.xs),
                    Expanded(
                      child: Text(
                        due.title,
                        style: LocketTypography.bodyMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      formatNumber(due.remainingToman, locale),
                      style: LocketTypography.numberText.copyWith(
                        color: due.direction == 'pay'
                            ? scheme.error.color
                            : scheme.success.color,
                      ),
                    ),
                  ],
                ),
              ),
            if (_upcomingDues.length > 3)
              Text(
                AppStrings.t('reportTransactions', locale).replaceFirst(
                  '{count}',
                  formatNumber(_upcomingDues.length, locale),
                ),
                style: LocketTypography.caption.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            const SizedBox(height: LocketSpacing.sm),
            // R-131: the balance after this month's obligations. The
            // hidden-balance mask applies here like everywhere else.
            ValueListenableBuilder<bool>(
              valueListenable: BalanceVisibility.hidden,
              builder: (context, hidden, child) {
                final valueText = hidden
                    ? BalanceVisibility.maskedText
                    : formatToman(after, locale);
                return Text(
                  AppStrings.t('balanceAfterObligations', locale)
                      .replaceFirst('{value}', valueText),
                  style: LocketTypography.bodyMedium.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  /// R-131 quick action "New transaction": the manual-entry sheet
  /// (R-089) over the loaded accounts. Without accounts there is
  /// nothing to book on — accounts come only from SMS detection
  /// (R-033) — so instead of a dead-end snackbar, R-142 (R-D7)
  /// routes to the Check SMS flow, the same target the "Check SMS"
  /// tile uses: the owner lands where an account can be created.
  Future<void> _openManualTransactionSheet() async {
    if (_accounts.isEmpty) {
      (widget.onOpenDetectedSenders ?? () => widget.onNavigate(1))();
      return;
    }
    await showEditSheet<BankAccount>(
      context: context,
      builder: (_) => ManualTransactionSheet(
        accounts: _accounts,
        initialAccount: _accounts.first,
        locale: widget.locale,
      ),
    );
    // The sheet may have moved a balance: reload so the hero and
    // the summary cards show it.
    await _load();
  }

  /// R-131 quick action "New reminder": the same add sheet the
  /// Reminders tab uses (one save logic, R-128 reminders included).
  Future<void> _openNewReminderSheet() async {
    try {
      final saved = await saveDueFromSheet(
        context: context,
        locale: widget.locale,
      );
      if (!saved || !mounted) {
        return;
      }
      // R-142: no "saved" snackbar — the sheet closed and the list
      // reloaded, which is the confirmation.
      await _load();
    } catch (_) {
      if (mounted) {
        showLocketSnackBar(
          context,
          AppStrings.t('saveFailed', widget.locale),
        );
      }
    }
  }

  /// Pill on the navy hero: the count and the label in the on-hero
  /// ink on the hero chip fill (U-M02), so the pill reads on the
  /// flood in either theme. Both floods lighten under a translucent
  /// white chip (white text on the composite is 11.35:1 in both
  /// themes). The fill is a scheme token, so the contrast test pins
  /// the exact composite each theme paints.
  Widget _heroChip(String label, String count) {
    final scheme = LocketTheme.colorsOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: LocketSpacing.md,
        vertical: LocketSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: scheme.heroChipFill,
        borderRadius: BorderRadius.circular(LocketRadii.full),
      ),
      child: Text(
        '$count $label',
        style: LocketTypography.labelMedium.copyWith(
          color: scheme.onHero,
        ),
      ),
    );
  }
}

