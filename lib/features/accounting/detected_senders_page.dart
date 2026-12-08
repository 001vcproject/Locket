import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/design_system/design_system.dart';import '../../core/utils/format.dart';
import '../accounting/accounting_models.dart';
import '../accounting/ledger_store.dart';
import '../sms/bank_detector.dart';
import '../sms/sms_models.dart';
import '../sms/sms_parser.dart';
import '../sms/sms_service.dart';

/// Detected bank senders: the special section where the owner confirms
/// a sender before the app monitors it (R-014). Flow: explain, request
/// permission, scan the inbox (most recent 500), show each candidate
/// sender as a card with Confirm and Ignore. Ignored senders are saved
/// and never shown again. On Confirm the account is created (or linked
/// when it already exists) and the sender becomes monitored (R-015).
/// On Windows, SMS is not available and a clear explanation is shown
/// instead of a fake empty state.
///
/// The permission, scanning, candidate and empty states are each given
/// their own designed layout, and Confirm and Ignore are visually
/// distinct and spaced apart so a confirm is never accidental
/// (R-052 section E).
class DetectedSendersPage extends StatefulWidget {
  const DetectedSendersPage({
    super.key,
    required this.locale,
    this.smsService,
    this.ledgerStore,
  });

  final String locale;

  /// Injectable for tests; defaults to the real service and store.
  final SmsService? smsService;
  final LedgerStore? ledgerStore;

  @override
  State<DetectedSendersPage> createState() => _DetectedSendersPageState();
}

enum _PageState { checking, needPermission, denied, scanning, ready, notAndroid }

class _DetectedSendersPageState extends State<DetectedSendersPage> {
  _PageState _state = _PageState.checking;
  List<DetectedSender> _candidates = [];
  // U-N5: search over bank name / sender.
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  List<SmsRecord> _inbox = [];
  bool _scanning = false;

  SmsService? _service;
  LedgerStore? _store;

  SmsService get _smsService => _service ??= widget.smsService ?? SmsService();

  LedgerStore get _ledgerStore =>
      _store ??= widget.ledgerStore ?? LedgerStore();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    if (!_smsService.supportsSms) {
      setState(() {
        _state = _PageState.notAndroid;
      });
      return;
    }
    final granted = await _smsService.isPermissionGranted;
    if (!mounted) {
      return;
    }
    if (granted) {
      await _scan();
    } else {
      setState(() {
        _state = _PageState.needPermission;
      });
    }
  }

  Future<void> _scan() async {
    if (_scanning) {
      return;
    }
    setState(() {
      _scanning = true;
      _state = _PageState.scanning;
    });
    final inbox = await _smsService.readInbox(limit: 500);
    final ignored = await _ledgerStore.loadIgnoredSenders();
    final monitored = await _ledgerStore.loadMonitoredSenders();
    final accounts = await _ledgerStore.loadAccounts();
    final candidates = <DetectedSender>[];
    for (final candidate in buildCandidates(inbox)) {
      if (ignored.contains(candidate.sender)) {
        continue;
      }
      if (!monitored.contains(candidate.sender)) {
        candidates.add(candidate);
        continue;
      }
      // Already monitored: show the sender again only when a NEW
      // clue is seen — a message for an account that does not exist
      // yet — so a second account for the same sender can be created.
      // Messages with no clue, or with a clue that already has an
      // account, do not re-open the candidate.
      var hasNewClue = false;
      for (final message in inbox) {
        if (message.sender != candidate.sender) {
          continue;
        }
        final clue = extractAccountClue(message.body);
        if (clue == null) {
          continue;
        }
        final known = accounts.any(
          (a) => a.bankName == candidate.bankName && a.accountClue == clue,
        );
        if (!known) {
          hasNewClue = true;
          break;
        }
      }
      if (hasNewClue) {
        candidates.add(candidate);
      }
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _inbox = inbox;
      _candidates = candidates;
      _scanning = false;
      _state = _PageState.ready;
    });
  }

  Future<void> _requestPermission() async {
    final granted = await _smsService.requestPermission();
    if (!mounted) {
      return;
    }
    if (granted) {
      await _scan();
    } else {
      setState(() {
        _state = _PageState.denied;
      });
    }
  }

  Future<void> _confirm(DetectedSender candidate) async {
    final group = _inbox
        .where((m) => m.sender == candidate.sender)
        .toList()
      ..sort((a, b) => b.dateMillis.compareTo(a.dateMillis));
    if (group.isEmpty) {
      return;
    }
    try {
      final accounts = await _ledgerStore.loadAccounts();
      bool hasAccount(String? clue) {
        return clue != null &&
            accounts.any(
              (a) =>
                  a.bankName == candidate.bankName &&
                  a.accountClue == clue,
            );
      }
      // The clue for this confirmation: the newest message whose
      // clue has no account yet (a second account for an
      // already-monitored sender). When every clue already has an
      // account, fall back to the newest clue: this is a link to the
      // existing account, not a new one.
      String? clue;
      for (final message in group) {
        final messageClue = extractAccountClue(message.body);
        if (messageClue != null && !hasAccount(messageClue)) {
          clue = messageClue;
          break;
        }
      }
      clue ??= () {
        for (final message in group) {
          final messageClue = extractAccountClue(message.body);
          if (messageClue != null) {
            return messageClue;
          }
        }
        return null;
      }();
      // Opening balance: the newest stated balance among this
      // account's own messages — the ones carrying the same clue —
      // taken from the message that states it (R-037). The clue and
      // the balance are never taken from two different accounts'
      // messages: a newer message for another account cannot lend
      // this account its balance.
      int? newestBalance;
      var balanceDateMillis = group.first.dateMillis;
      for (final message in group) {
        if (clue != null && extractAccountClue(message.body) != clue) {
          continue;
        }
        final balance = parseBalance(message.body);
        if (balance != null) {
          newestBalance = balance;
          balanceDateMillis = message.dateMillis;
          break;
        }
      }
      if (newestBalance == null) {
        // None of this account's messages states a balance: date the
        // opening from its newest message, not another account's.
        final own = group.where(
          (m) => clue == null || extractAccountClue(m.body) == clue,
        );
        if (own.isNotEmpty) {
          balanceDateMillis = own.first.dateMillis;
        }
      }
      final alreadyExists = await _ledgerStore.findAccountByBankAndClue(
        candidate.bankName,
        clue,
      );
      await _ledgerStore.createAccountFromSender(
        sender: candidate.sender,
        bankName: candidate.bankName,
        clue: clue,
        cardNumber: clue != null && clue.length == 16 ? clue : null,
        accountNumber: clue != null && clue.length != 16 ? clue : null,
        openingBalance: newestBalance ?? 0,
        smsDateMillis: balanceDateMillis,
      );
      final monitored = await _ledgerStore.loadMonitoredSenders();
      if (!monitored.contains(candidate.sender)) {
        monitored.add(candidate.sender);
        await _ledgerStore.saveMonitoredSenders(monitored);
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _candidates.removeWhere((c) => c.sender == candidate.sender);
      });
      showLocketSnackBar(
        context,
        AppStrings.t(
          alreadyExists != null ? 'accountLinked' : 'accountCreated',
          widget.locale,
        ),
      );
    } catch (_) {
      // A failed save (for example the opening document could not be
      // persisted) must not leave the sender silently unmonitored
      // while a half-created account exists: the error is shown and
      // the candidate stays, so confirming again retries — and the
      // retry backfills the missing opening document.
      if (!mounted) {
        return;
      }
      showLocketSnackBar(
        context,
        AppStrings.t('accountSaveFailed', widget.locale),
      );
    }
  }

  Future<void> _ignore(DetectedSender candidate) async {
    final ignored = await _ledgerStore.loadIgnoredSenders();
    if (!ignored.contains(candidate.sender)) {
      ignored.add(candidate.sender);
      await _ledgerStore.saveIgnoredSenders(ignored);
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _candidates.removeWhere((c) => c.sender == candidate.sender);
    });
    showLocketSnackBar(
      context,
      AppStrings.t('senderIgnored', widget.locale),
    );
  }

  /// Candidates matching the search query (bank name or sender),
  /// or all of them when the query is empty (U-N5).
  List<DetectedSender> _visibleCandidates() {
    if (_query.trim().isEmpty) {
      return _candidates;
    }
    final query = _query.trim().toLowerCase();
    return _candidates
        .where(
          (c) =>
              c.bankName.toLowerCase().contains(query) ||
              c.sender.toLowerCase().contains(query),
        )
        .toList();
  }

  String _formatDate(int dateMillis) {
    return formatDateTimeMillis(dateMillis, widget.locale);
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.t('detectedSenders', locale)),
        actions: [
          if (_state == _PageState.ready)
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: AppStrings.t('scanInbox', locale),
              onPressed: _scan,
            ),
        ],
      ),
      body: _buildBody(locale),
    );
  }

  Widget _buildBody(String locale) {
    switch (_state) {
      case _PageState.notAndroid:
        return Center(
          child: SingleChildScrollView(
            child: LocketEmptyState(
              icon: Icons.sms_failed,
              tone: LocketEmptyStateTone.neutral,
              title: AppStrings.t('smsNotAvailable', locale),
            ),
          ),
        );
      case _PageState.checking:
      case _PageState.scanning:
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: LocketSpacing.lg),
              Text(
                AppStrings.t('scanning', locale),
                style: LocketTypography.bodyMedium.copyWith(
                  color: LocketTheme.colorsOf(context).onSurfaceVariant,
                ),
              ),
            ],
          ),
        );
      case _PageState.needPermission:
      case _PageState.denied:
        final scheme = LocketTheme.colorsOf(context);
        return Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(LocketSpacing.xxl),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    // Bold (R-093): the permission moment is a
                    // accent tile, not a neutral grey circle.
                    color: scheme.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.sms_outlined,
                    size: 40,
                    color: scheme.primaryText,
                  ),
                ),
                const SizedBox(height: LocketSpacing.lg),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Text(
                    AppStrings.t('smsPermissionExplanation', locale),
                    style: LocketTypography.bodyMedium.copyWith(
                      color: scheme.onSurface,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                if (_state == _PageState.denied) ...[
                  const SizedBox(height: LocketSpacing.lg),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: LocketBanner(
                      severity: LocketSeverity.error,
                      message:
                          AppStrings.t('smsPermissionDenied', locale),
                    ),
                  ),
                ],
                const SizedBox(height: LocketSpacing.xl),
                LocketPrimaryButton(
                  label: AppStrings.t('allowSmsAccess', locale),
                  icon: Icons.sms,
                  onPressed: _requestPermission,
                ),
                if (_state == _PageState.denied) ...[
                  const SizedBox(height: LocketSpacing.sm),
                  LocketTextButton(
                    label: AppStrings.t('openSettings', locale),
                    onPressed: () => _smsService.openSettings(),
                  ),
                ],
              ],
            ),
          ),
        );
      case _PageState.ready:
        if (_candidates.isEmpty) {
          return Center(
            child: SingleChildScrollView(
              child: LocketEmptyState(
                icon: Icons.mark_email_read,
                title: AppStrings.t('noDetectedSenders', locale),
              ),
            ),
          );
        }
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: LocketLayout.maxContentWidth,
            ),
            child: ListView.builder(
              padding: const EdgeInsets.all(LocketSpacing.pagePadding),
              itemCount: _visibleCandidates().isEmpty
                  ? 3
                  : _visibleCandidates().length + 2,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Padding(
                    padding: const EdgeInsets.only(
                      bottom: LocketSpacing.cardGap,
                    ),
                    child: LocketBanner(
                      severity: LocketSeverity.info,
                      message:
                          AppStrings.t('smsPermissionExplanation', locale),
                    ),
                  );
                }
                if (index == 1) {
                  // U-N5: search over bank name / sender.
                  return Padding(
                    padding: const EdgeInsets.only(
                      bottom: LocketSpacing.cardGap,
                    ),
                    child: LocketSearchField(
                      controller: _searchController,
                      hint: AppStrings.t('search', locale),
                      locale: locale,
                      onChanged: (value) {
                        setState(() {
                          _query = value;
                        });
                      },
                      onClear: () {
                        setState(() {
                          _query = '';
                        });
                      },
                    ),
                  );
                }
                if (_visibleCandidates().isEmpty) {
                  return LocketEmptyState(
                    icon: Icons.search_off_outlined,
                    title: AppStrings.t('noResults', locale),
                  );
                }
                final candidate = _visibleCandidates()[index - 2];
                return Padding(
                  padding: const EdgeInsets.only(
                    bottom: LocketSpacing.cardGap,
                  ),
                  child: DetectedSenderCard(
                    candidate: candidate,
                    locale: locale,
                    dateText: _formatDate(candidate.sampleDateMillis),
                    onConfirm: () => _confirm(candidate),
                    onIgnore: () => _ignore(candidate),
                  ),
                );
              },
            ),
          ),
        );
    }
  }
}

/// Card for one candidate sender: bank identity, the sender address
/// laid out LTR, a quoted sample SMS, date and message count, and the
/// Confirm / Ignore actions. Kept as a separate widget so it can be
/// tested in isolation with a fake list.
class DetectedSenderCard extends StatefulWidget {
  const DetectedSenderCard({
    super.key,
    required this.candidate,
    required this.locale,
    required this.dateText,
    required this.onConfirm,
    required this.onIgnore,
  });

  final DetectedSender candidate;
  final String locale;
  final String dateText;
  final VoidCallback onConfirm;
  final VoidCallback onIgnore;

  @override
  State<DetectedSenderCard> createState() => _DetectedSenderCardState();
}

class _DetectedSenderCardState extends State<DetectedSenderCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final candidate = widget.candidate;
    final locale = widget.locale;
    final scheme = LocketTheme.colorsOf(context);
    // U-S20: the bank avatar initial comes from the shared helper
    // (a Persian "بانک ..." name gives the bank's own letter, not
    // "ب" for every bank).
    final initial = bankAvatarInitial(candidate.bankName);
    return LocketCard(
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    // Bold (R-093): the bank avatar tile is the
                    // accent container with an accent initial.
                    color: scheme.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    initial,
                    style: LocketTypography.avatarInitial.copyWith(
                      color: scheme.primaryText,
                    ),
                  ),
                ),
                const SizedBox(width: LocketSpacing.md),
                Expanded(
                  child: Text(
                    candidate.bankName,
                    style: LocketTypography.cardTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                // R-142: the message-count badge is not selectable,
                // so it is a plain ChoiceChip inlined here (the
                // shared LocketChip had no other use) with the same
                // colours and shape as before.
                ChoiceChip(
                  label: Text(
                    '${formatNumber(candidate.messageCount, locale)} '
                    '${AppStrings.t('messages', locale)}',
                    style: LocketTypography.labelMedium.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  selected: false,
                  onSelected: null,
                  backgroundColor: scheme.surfaceContainerHigh,
                  selectedColor: scheme.surfaceContainerHighest,
                  side: BorderSide(color: Colors.transparent),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(LocketRadii.small),
                  ),
                  showCheckmark: false,
                ),
              ],
            ),
            const SizedBox(height: LocketSpacing.md),
            Row(
              children: [
                Text(
                  '${AppStrings.t('sender', locale)}:',
                  style: LocketTypography.bodyMedium.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: LocketSpacing.sm),
                Flexible(
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      candidate.sender,
                      style: LocketTypography.numberText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: LocketSpacing.md),
            // The sample message in a quoted container so it reads as
            // message content, not page copy.
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(LocketSpacing.md),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(
                  alpha: 0.55,
                ),
                borderRadius: BorderRadius.circular(LocketRadii.medium),
                border: Border.all(
                  color: scheme.borderSubtle,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppStrings.t('sampleMessage', locale),
                    style: LocketTypography.overlineLabel.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: LocketSpacing.xs),
                  Text(
                    candidate.sampleBody,
                    maxLines: _expanded ? null : 3,
                    overflow:
                        _expanded ? null : TextOverflow.ellipsis,
                    style: LocketTypography.bodyMedium,
                  ),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: LocketTextButton(
                      label: AppStrings.t(
                        _expanded ? 'showLess' : 'showMore',
                        locale,
                      ),
                      onPressed: () {
                        setState(() {
                          _expanded = !_expanded;
                        });
                      },
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: LocketSpacing.md),
            Row(
              children: [
                Icon(
                  Icons.schedule,
                  size: 16,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: LocketSpacing.xs),
                Flexible(
                  child: Text(
                    widget.dateText,
                    style: LocketTypography.caption.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const Spacer(),
                // Ignore stays quiet and far from Confirm, so the
                // destructive-in-spirit action is never tapped by
                // accident (R-052 section E).
                LocketTextButton(
                  label: AppStrings.t('ignore', locale),
                  onPressed: widget.onIgnore,
                ),
                const SizedBox(width: LocketSpacing.md),
                LocketPrimaryButton(
                  label: AppStrings.t('confirm', locale),
                  icon: Icons.check,
                  onPressed: widget.onConfirm,
                ),
              ],
            ),
          ],
        ),
    );
  }
}
