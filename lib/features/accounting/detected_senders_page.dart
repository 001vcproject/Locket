import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/utils/format.dart';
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
        return _centered(
          Icons.sms_failed,
          AppStrings.t('smsNotAvailable', locale),
        );
      case _PageState.checking:
      case _PageState.scanning:
        return _centered(
          null,
          AppStrings.t('scanning', locale),
          showProgress: true,
        );
      case _PageState.needPermission:
      case _PageState.denied:
        return Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.sms, size: 48),
              const SizedBox(height: 16),
              Text(
                AppStrings.t('smsPermissionExplanation', locale),
                style: Theme.of(context).textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              if (_state == _PageState.denied)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    AppStrings.t('smsPermissionDenied', locale),
                    style: Theme.of(context).textTheme.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                ),
              FilledButton(
                onPressed: _requestPermission,
                child: Text(AppStrings.t('allowSmsAccess', locale)),
              ),
              if (_state == _PageState.denied) ...[
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => _smsService.openSettings(),
                  child: Text(AppStrings.t('openSettings', locale)),
                ),
              ],
            ],
          ),
        );
      case _PageState.ready:
        if (_candidates.isEmpty) {
          return _centered(
            Icons.mark_email_read,
            AppStrings.t('noDetectedSenders', locale),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: _candidates.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  AppStrings.t('smsPermissionExplanation', locale),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              );
            }
            final candidate = _candidates[index - 1];
            return DetectedSenderCard(
              candidate: candidate,
              locale: locale,
              dateText: _formatDate(candidate.sampleDateMillis),
              onConfirm: () => _confirm(candidate),
              onIgnore: () => _ignore(candidate),
            );
          },
        );
    }
  }

  Widget _centered(IconData? icon, String text, {bool showProgress = false}) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (showProgress)
            const CircularProgressIndicator()
          else if (icon != null)
            Icon(icon, size: 48),
          const SizedBox(height: 16),
          Text(
            text,
            style: Theme.of(context).textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

/// Card for one candidate sender: bank name, sender, a truncated sample
/// SMS, date, message count, and Confirm / Ignore buttons. Kept as a
/// separate widget so it can be tested in isolation with a fake list.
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              candidate.bankName,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              '${AppStrings.t('sender', locale)}: ${candidate.sender}',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
            Text(
              candidate.sampleBody,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(dateText, style: Theme.of(context).textTheme.bodySmall),
                Text(
                  '${AppStrings.t('messages', locale)}: '
                  '${locale == 'fa' ? toPersianDigits(candidate.messageCount.toString()) : candidate.messageCount}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: onIgnore,
                  child: Text(AppStrings.t('ignore', locale)),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: onConfirm,
                  child: Text(AppStrings.t('confirm', locale)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
