/// Search over the owner's own data (R-150).
///
/// A pure function over in-memory lists, so it is fast and
/// unit-testable; the search page only loads the lists and renders
/// the result. Three sections, in this order: ledger transactions,
/// bank accounts, Notebook entries. Notebook credentials match on
/// their title only — the secret value is never in the model, so it
/// can never match (and must never be searched).
library;

import '../accounting/accounting_models.dart';
import '../accounting/ledger_store.dart';
import '../daftarche/notebook_models.dart';
import '../sms/sms_parser.dart';

/// One search result, grouped by section. Transactions are newest
/// first; accounts, profiles and credentials keep their stored order.
class SearchResults {
  const SearchResults({
    this.transactions = const [],
    this.accounts = const [],
    this.profiles = const [],
    this.credentials = const [],
  });

  final List<LedgerDocument> transactions;
  final List<BankAccount> accounts;
  final List<EmailProfile> profiles;
  final List<NotebookCredential> credentials;

  bool get isEmpty => totalCount == 0;

  int get totalCount =>
      transactions.length +
      accounts.length +
      profiles.length +
      credentials.length;
}

/// Normalizes a query or a field for matching: trimmed, lowercased,
/// Persian/Arabic digits converted to Latin, so a Persian-digit query
/// finds a Latin-digit amount and vice versa.
String _normalize(String value) => toLatinDigits(value.trim().toLowerCase());

bool _matches(String field, String query) =>
    _normalize(field).contains(query);

/// Searches the owner's data for [query]. An empty query finds
/// nothing (the page shows its empty state instead of the whole
/// database). A digit-only query also matches a transaction by its
/// exact amount — a partial amount is ambiguous ('500000' sits
/// inside '2500000'), so amounts match exactly, while text matches
/// by substring.
SearchResults searchAll({
  required String query,
  required List<LedgerDocument> documents,
  required List<BankAccount> accounts,
  required List<EmailProfile> profiles,
  required List<NotebookCredential> credentials,
}) {
  final normalized = _normalize(query);
  if (normalized.isEmpty) {
    return const SearchResults();
  }
  final isDigits = RegExp(r'^[0-9]+$').hasMatch(normalized);
  final transactions = documents.where((document) {
    // Only real transactions: balance adjustments are corrections,
    // not things the owner searches for.
    if (document.kind != 'transaction') {
      return false;
    }
    if (_matches(document.description, normalized) ||
        _matches(document.reason, normalized)) {
      return true;
    }
    return isDigits &&
        document.amountToman.abs().toString() == normalized;
  }).toList()
    ..sort(
      (a, b) => (b.smsDateMillis ?? b.createdAtMillis)
          .compareTo(a.smsDateMillis ?? a.createdAtMillis),
    );
  final matchedAccounts = accounts
      .where(
        (account) =>
            _matches(account.bankName, normalized) ||
            _matches(account.cardNumber, normalized) ||
            _matches(account.accountNumber, normalized) ||
            _matches(account.iban, normalized),
      )
      .toList();
  final matchedProfiles = profiles
      .where(
        (profile) =>
            _matches(profile.email, normalized) ||
            _matches(profile.description, normalized),
      )
      .toList();
  final matchedCredentials = credentials
      .where((credential) => _matches(credential.title, normalized))
      .toList();
  return SearchResults(
    transactions: transactions,
    accounts: matchedAccounts,
    profiles: matchedProfiles,
    credentials: matchedCredentials,
  );
}
