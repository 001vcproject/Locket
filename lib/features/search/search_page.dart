/// Search over the owner's own data (R-150).
///
/// Opened from the header search button. One field filters the
/// ledger transactions, the bank accounts and the Notebook entries
/// (see [searchAll] for the matching rules); results are grouped by
/// section, newest transaction first. Tapping a transaction or an
/// account opens that account's history; tapping a Notebook entry
/// opens the Notebook. Notebook credentials match on their title
/// only — the secret value is never searched and never shown here.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/design_system/design_system.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/page_header.dart';
import '../accounting/account_history_page.dart';
import '../accounting/accounting_models.dart';
import '../accounting/ledger_store.dart';
import '../daftarche/daftarche_page.dart';
import '../daftarche/notebook_models.dart';
import '../daftarche/notebook_store.dart';
import 'search.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({
    super.key,
    required this.locale,
    this.ledgerStore,
    this.notebookStore,
  });

  final String locale;

  /// Injectable for tests; defaults to the real stores.
  final LedgerStore? ledgerStore;
  final NotebookStore? notebookStore;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _searchController = TextEditingController();
  late final LedgerStore _ledger = widget.ledgerStore ?? LedgerStore();
  late final NotebookStore _notebook =
      widget.notebookStore ?? NotebookStore();
  List<LedgerDocument> _documents = [];
  List<BankAccount> _accounts = [];
  List<EmailProfile> _profiles = [];
  List<NotebookCredential> _credentials = [];
  String _query = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Loads every searchable list. A source that fails to load reads
  /// as empty for this page — the data pages themselves surface
  /// store errors, and search must never crash on a bad list.
  Future<void> _load() async {
    final results = await Future.wait([
      _ledger.loadDocuments().catchError((_) => <LedgerDocument>[]),
      _ledger.loadAccounts().catchError((_) => <BankAccount>[]),
      _notebook.loadProfiles().catchError((_) => <EmailProfile>[]),
      _notebook.loadCredentials().catchError((_) => <NotebookCredential>[]),
    ]);
    if (!mounted) {
      return;
    }
    setState(() {
      _documents = results[0] as List<LedgerDocument>;
      _accounts = results[1] as List<BankAccount>;
      _profiles = results[2] as List<EmailProfile>;
      _credentials = results[3] as List<NotebookCredential>;
      _loading = false;
    });
  }

  Map<String, BankAccount> get _accountsById {
    return {for (final account in _accounts) account.id: account};
  }

  Map<String, EmailProfile> get _profilesById {
    return {for (final profile in _profiles) profile.id: profile};
  }

  void _openAccountHistory(BankAccount account) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AccountHistoryPage(
          account: account,
          locale: widget.locale,
          ledgerStore: _ledger,
        ),
      ),
    );
  }

  void _openNotebook() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DaftarchePage(
          locale: widget.locale,
          store: _notebook,
        ),
      ),
    );
  }

  /// Signed amount: an explicit sign plus the full Toman formatting,
  /// so direction never depends on colour alone (same form as the
  /// account history rows).
  Widget _amountText(int amount, LocketColorScheme colors) {
    final color = amount < 0 ? colors.error.color : colors.success.color;
    final sign = amount < 0 ? '−' : '+';
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Text(
        '$sign${formatToman(amount.abs(), widget.locale)}',
        style: LocketTypography.balanceSmall.copyWith(color: color),
        maxLines: 1,
      ),
    );
  }

  Widget _transactionRow(LedgerDocument document) {
    final locale = widget.locale;
    final account = _accountsById[document.accountId];
    final dateMillis =
        document.smsDateMillis ?? document.createdAtMillis;
    // The reason is what the owner remembers; the generic 'Bank SMS'
    // description is the fallback title.
    final title =
        document.reason.isNotEmpty ? document.reason : document.description;
    final subtitle = [
      formatDateTimeMillis(dateMillis, locale),
      if (account != null) account.bankName,
    ].join(' • ');
    return ListTile(
      leading: const Icon(Icons.receipt_long_outlined),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: _amountText(
        document.amountToman,
        LocketTheme.colorsOf(context),
      ),
      onTap: account == null ? null : () => _openAccountHistory(account),
    );
  }

  Widget _accountRow(BankAccount account) {
    final digitsOnly =
        account.cardNumber.replaceAll(RegExp(r'\D'), '');
    final last4 = digitsOnly.length >= 4
        ? digitsOnly.substring(digitsOnly.length - 4)
        : digitsOnly;
    return ListTile(
      leading: CircleAvatar(
        backgroundColor:
            LocketTheme.colorsOf(context).surfaceContainerHigh,
        foregroundColor: LocketTheme.colorsOf(context).onSurfaceVariant,
        child: Text(bankAvatarInitial(account.bankName)),
      ),
      title: Text(account.bankName),
      subtitle: Text('•••• $last4'),
      onTap: () => _openAccountHistory(account),
    );
  }

  Widget _profileRow(EmailProfile profile) {
    return ListTile(
      leading: const Icon(Icons.person_outlined),
      title: Text(profile.email),
      subtitle: profile.description.isEmpty
          ? null
          : Text(
              profile.description,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
      onTap: _openNotebook,
    );
  }

  Widget _credentialRow(NotebookCredential credential) {
    final profile = _profilesById[credential.profileId];
    return ListTile(
      leading: const Icon(Icons.key_outlined),
      title: Text(credential.title),
      subtitle: profile == null ? null : Text(profile.email),
      onTap: _openNotebook,
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final results = searchAll(
      query: _query,
      documents: _documents,
      accounts: _accounts,
      profiles: _profiles,
      credentials: _credentials,
    );
    return Scaffold(
      // R-142: the bare AppBar restores the system back affordance
      // on this pushed page (same form as the Settings tab, R-086
      // F-26); the PageHeader below stays the title.
      appBar: AppBar(),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: LocketLayout.maxContentWidth,
          ),
          child: Padding(
            padding: EdgeInsets.all(
              LocketLayout.pagePaddingFor(
                MediaQuery.of(context).size.width,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PageHeader(
                  title: AppStrings.t('search', locale),
                  subtitle: AppStrings.t('searchHint', locale),
                ),
                const SizedBox(height: LocketSpacing.md),
                LocketSearchField(
                  controller: _searchController,
                  hint: AppStrings.t('searchHint', locale),
                  locale: locale,
                  onChanged: (value) {
                    setState(() {
                      _query = value;
                    });
                  },
                  onClear: () {
                    _searchController.clear();
                    setState(() {
                      _query = '';
                    });
                  },
                ),
                const SizedBox(height: LocketSpacing.md),
                Expanded(
                  child: _loading
                      ? const LocketSkeletonList()
                      : _query.trim().isEmpty
                          ? Center(
                              child: SingleChildScrollView(
                                child: LocketEmptyState(
                                  icon: Icons.search,
                                  tone: LocketEmptyStateTone.neutral,
                                  title: AppStrings.t('search', locale),
                                  message:
                                      AppStrings.t('searchHint', locale),
                                ),
                              ),
                            )
                          : results.isEmpty
                              ? Center(
                                  child: SingleChildScrollView(
                                    child: LocketEmptyState(
                                      icon: Icons.search_off,
                                      tone: LocketEmptyStateTone.neutral,
                                      title: AppStrings.t(
                                        'noResults',
                                        locale,
                                      ),
                                    ),
                                  ),
                                )
                              : ListView(
                                  children: [
                                    if (results.transactions.isNotEmpty) ...[
                                      LocketSectionHeader(
                                        title: AppStrings.t(
                                          'transactions',
                                          locale,
                                        ),
                                      ),
                                      ...results.transactions.map(
                                        _transactionRow,
                                      ),
                                    ],
                                    if (results.accounts.isNotEmpty) ...[
                                      LocketSectionHeader(
                                        title: AppStrings.t(
                                          'bankAccounts',
                                          locale,
                                        ),
                                      ),
                                      ...results.accounts.map(_accountRow),
                                    ],
                                    if (results.profiles.isNotEmpty ||
                                        results.credentials.isNotEmpty) ...[
                                      LocketSectionHeader(
                                        title: AppStrings.t(
                                          'daftarche',
                                          locale,
                                        ),
                                      ),
                                      ...results.profiles.map(_profileRow),
                                      ...results.credentials.map(
                                        _credentialRow,
                                      ),
                                    ],
                                  ],
                                ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
