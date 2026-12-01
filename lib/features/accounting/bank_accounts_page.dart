import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../sms/sms_models.dart';
import '../sms/sms_parser.dart';
import '../sms/sms_service.dart';
import 'account_history_page.dart';
import 'bank_account_card.dart';
import 'detected_senders_page.dart';
import 'ledger_store.dart';

/// Bank accounts list. Accounts are created only through SMS detection
/// (R-033); there is no manual "new account" button. The balance shown
/// on each card is the ledger sum for that account (R-032). Several
/// accounts are shown as a right-to-left swipe pager.
///
/// SMS monitoring: when this page opens on Android and permission is
/// granted, the inbox is re-scanned so SMS received while the app was
/// closed are picked up — this re-scan is the reliable path. Incoming
/// SMS listening is also started (best-effort) for monitored senders
/// only; each new SMS is processed through the ledger.
class BankAccountsPage extends StatefulWidget {
  const BankAccountsPage({super.key, required this.locale});

  final String locale;

  @override
  State<BankAccountsPage> createState() => _BankAccountsPageState();
}

class _BankAccountsPageState extends State<BankAccountsPage> {
  final LedgerStore _ledger = LedgerStore();
  final SmsService _sms = SmsService();
  List<BankAccount> _accounts = [];
  int _pageIndex = 0;
  bool _listeningStarted = false;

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
      });
    }
  }

  /// Re-scans the inbox for monitored senders and starts incoming-SMS
  /// listening. Runs only on Android with permission granted.
  Future<void> _rescanAndListen() async {
    if (!_sms.supportsSms) {
      return;
    }
    if (!await _sms.isPermissionGranted) {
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
  /// when the account balance may have changed.
  Future<bool> _applyMessage(SmsRecord message) async {
    final monitored = await _ledger.loadMonitoredSenders();
    if (!monitored.contains(message.sender)) {
      return false;
    }
    final account = await _ledger.findAccountBySender(message.sender);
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
    setState(() {
      _accounts[index] = updated;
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

  Widget _checkSmsButton() {
    return FilledButton.icon(
      onPressed: _openDetectedSenders,
      icon: const Icon(Icons.sms),
      label: Text(AppStrings.t('checkSms', widget.locale)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    if (_accounts.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.account_balance, size: 48),
            const SizedBox(height: 16),
            Text(
              AppStrings.t('noBankAccounts', locale),
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              AppStrings.t('bankAccountsSmsNote', locale),
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            _checkSmsButton(),
          ],
        ),
      );
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _checkSmsButton(),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  AppStrings.t('smsRescanNote', locale),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: PageView.builder(
            reverse: true,
            itemCount: _accounts.length,
            onPageChanged: (index) {
              setState(() {
                _pageIndex = index;
              });
            },
            itemBuilder: (context, index) {
              return Padding(
                padding: const EdgeInsets.all(16),
                child: BankAccountCard(
                  account: _accounts[index],
                  locale: locale,
                  onChanged: (updated) => _updateAccount(index, updated),
                  onViewHistory: () => _openHistory(_accounts[index]),
                ),
              );
            },
          ),
        ),
        if (_accounts.length > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(_accounts.length, (index) {
                return Container(
                  width: 8,
                  height: 8,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: index == _pageIndex
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.outline,
                  ),
                );
              }),
            ),
          ),
      ],
    );
  }
}
