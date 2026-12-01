import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/info_banner.dart';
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
  List<SmsRecord> _inbox = [];
  bool _scanning = false;

  SmsService? _service;
  LedgerStore? _store;

  SmsService get _smsService => _service ??= widget.smsService ?? SmsService();

  LedgerStore get _ledgerStore =>
      _store ??= widget.ledgerStore ?? LedgerStore();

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
    final candidates = buildCandidates(inbox)
        .where((c) => !ignored.contains(c.sender))
        .where((c) => !monitored.contains(c.sender))
        .toList();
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
    // Opening balance: the newest stated balance across this sender's
    // messages (R-037). Older transactions are never recorded.
    int? newestBalance;
    for (final message in group) {
      newestBalance = parseBalance(message.body);
      if (newestBalance != null) {
        break;
      }
    }
    String? clue;
    for (final message in group) {
      clue = extractAccountClue(message.body);
      if (clue != null) {
        break;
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
      smsDateMillis: group.first.dateMillis,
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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          AppStrings.t(
            alreadyExists != null ? 'accountLinked' : 'accountCreated',
            widget.locale,
          ),
        ),
      ),
    );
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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(AppStrings.t('senderIgnored', widget.locale)),
      ),
    );
  }

  String _formatDate(int dateMillis) {
    final date = DateTime.fromMillisecondsSinceEpoch(
      dateMillis,
    ).toLocal();
    final text = '${date.year}/${date.month.toString().padLeft(2, '0')}/'
        '${date.day.toString().padLeft(2, '0')} '
        '${date.hour.toString().padLeft(2, '0')}:'
        '${date.minute.toString().padLeft(2, '0')}';
    return widget.locale == 'fa' ? toPersianDigits(text) : text;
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
            child: EmptyState(
              icon: Icons.sms_failed,
              tone: EmptyStateTone.neutral,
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
              const SizedBox(height: AppSpacing.lg),
              Text(
                AppStrings.t('scanning', locale),
                style: AppTypography.bodyMedium.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        );
      case _PageState.needPermission:
      case _PageState.denied:
        final scheme = Theme.of(context).colorScheme;
        return Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xxl),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.sms_outlined,
                    size: 40,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Text(
                    AppStrings.t('smsPermissionExplanation', locale),
                    style: AppTypography.bodyMedium.copyWith(
                      color: scheme.onSurfaceVariant,
                      height: 1.5,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                if (_state == _PageState.denied) ...[
                  const SizedBox(height: AppSpacing.lg),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: InfoBanner(
                      severity: BannerSeverity.error,
                      message:
                          AppStrings.t('smsPermissionDenied', locale),
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.xl),
                FilledButton.icon(
                  onPressed: _requestPermission,
                  icon: const Icon(Icons.sms, size: 18),
                  label: Text(
                    AppStrings.t('allowSmsAccess', locale),
                  ),
                ),
                if (_state == _PageState.denied) ...[
                  const SizedBox(height: AppSpacing.sm),
                  TextButton(
                    onPressed: () => _smsService.openSettings(),
                    child: Text(
                      AppStrings.t('openSettings', locale),
                    ),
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
              child: EmptyState(
                icon: Icons.mark_email_read,
                title: AppStrings.t('noDetectedSenders', locale),
              ),
            ),
          );
        }
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppLayout.maxContentWidth,
            ),
            child: ListView.builder(
              padding: const EdgeInsets.all(AppSpacing.pagePadding),
              itemCount: _candidates.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Padding(
                    padding: const EdgeInsets.only(
                      bottom: AppSpacing.cardGap,
                    ),
                    child: InfoBanner(
                      severity: BannerSeverity.info,
                      message:
                          AppStrings.t('smsPermissionExplanation', locale),
                    ),
                  );
                }
                final candidate = _candidates[index - 1];
                return Padding(
                  padding: const EdgeInsets.only(
                    bottom: AppSpacing.cardGap,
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
class DetectedSenderCard extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final initial = candidate.bankName.isNotEmpty
        ? candidate.bankName.characters.first
        : '?';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.cardPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    initial,
                    style: AppTypography.titleMedium.copyWith(
                      color: scheme.onPrimaryContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    candidate.bankName,
                    style: AppTypography.cardTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Chip(
                  label: Text(
                    '${locale == 'fa'
                        ? toPersianDigits(
                            candidate.messageCount.toString(),
                          )
                        : candidate.messageCount} '
                    '${AppStrings.t('messages', locale)}',
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Text(
                  '${AppStrings.t('sender', locale)}:',
                  style: AppTypography.bodyMedium.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Flexible(
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      candidate.sender,
                      style: AppTypography.numberText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            // The sample message in a quoted container so it reads as
            // message content, not page copy.
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(
                  alpha: 0.55,
                ),
                borderRadius: BorderRadius.circular(AppRadii.medium),
                border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.55),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppStrings.t('sampleMessage', locale),
                    style: AppTypography.caption.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      candidate.sampleBody,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Icon(
                  Icons.schedule,
                  size: 16,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: AppSpacing.xs),
                Flexible(
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      dateText,
                      style: AppTypography.caption.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                // Ignore stays quiet and far from Confirm, so the
                // destructive-in-spirit action is never tapped by
                // accident (R-052 section E).
                TextButton(
                  onPressed: onIgnore,
                  child: Text(AppStrings.t('ignore', locale)),
                ),
                const SizedBox(width: AppSpacing.md),
                FilledButton.icon(
                  onPressed: onConfirm,
                  icon: const Icon(Icons.check, size: 18),
                  label: Text(AppStrings.t('confirm', locale)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
