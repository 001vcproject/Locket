import 'package:flutter_test/flutter_test.dart';
import 'package:locket/features/accounting/accounting_models.dart';
import 'package:locket/features/accounting/ledger_store.dart';
import 'package:locket/features/daftarche/notebook_models.dart';
import 'package:locket/features/search/search.dart';

/// R-150: search over the owner's own data — ledger transactions,
/// bank accounts and Notebook entries. The search is a pure function
/// over in-memory lists so it is fast and unit-testable; the page
/// only loads the lists and renders the result.
void main() {
  List<LedgerDocument> documents() => [
        LedgerDocument(
          id: 'doc-1',
          accountId: 'acc-1',
          kind: 'transaction',
          amountToman: 500000,
          description: 'Bank SMS',
          createdAtMillis: 1000,
          smsDateMillis: 1000,
          reason: 'Groceries',
        ),
        LedgerDocument(
          id: 'doc-2',
          accountId: 'acc-1',
          kind: 'transaction',
          amountToman: -120000,
          description: 'Bank SMS',
          createdAtMillis: 2000,
          smsDateMillis: 2000,
          reason: '',
        ),
        LedgerDocument(
          id: 'doc-3',
          accountId: 'acc-2',
          kind: 'adjustment',
          amountToman: 999,
          description: 'Adjustment to stated bank balance',
          createdAtMillis: 3000,
        ),
        LedgerDocument(
          id: 'doc-4',
          accountId: 'acc-2',
          kind: 'transaction',
          amountToman: 2500000,
          description: 'Manual entry',
          createdAtMillis: 4000,
          reason: 'Salary',
        ),
      ];

  List<BankAccount> accounts() => [
        BankAccount(
          bankName: 'Blu',
          cardNumber: '6104331234567890',
          accountNumber: '1234567890',
          iban: 'IR123456789012345678901234',
          balanceToman: 1000000,
          id: 'acc-1',
        ),
        BankAccount(
          bankName: 'Tejarat',
          cardNumber: '5859831111222233',
          accountNumber: '0987654321',
          iban: 'IR098765432109876543210987',
          balanceToman: 2000000,
          id: 'acc-2',
        ),
      ];

  List<EmailProfile> profiles() => [
        EmailProfile(id: 'p-1', email: 'meelad@example.com'),
        EmailProfile(
          id: 'p-2',
          email: 'work@example.com',
          description: 'Work mail',
        ),
      ];

  List<NotebookCredential> credentials() => [
        NotebookCredential(id: 'c-1', profileId: 'p-1', title: 'WiFi password'),
        NotebookCredential(id: 'c-2', profileId: 'p-2', title: 'VPN login'),
      ];

  SearchResults run(String query) => searchAll(
        query: query,
        documents: documents(),
        accounts: accounts(),
        profiles: profiles(),
        credentials: credentials(),
      );

  test('empty query finds nothing', () {
    final results = run('   ');
    expect(results.isEmpty, isTrue);
    expect(results.totalCount, 0);
  });

  test('matches a transaction by its reason', () {
    final results = run('groceries');
    expect(results.transactions.map((d) => d.id), ['doc-1']);
    expect(results.accounts, isEmpty);
    expect(results.profiles, isEmpty);
    expect(results.credentials, isEmpty);
  });

  test('matching is case-insensitive', () {
    final results = run('SALARY');
    expect(results.transactions.map((d) => d.id), ['doc-4']);
  });

  test('matches a transaction by its amount in digits', () {
    final results = run('500000');
    expect(results.transactions.map((d) => d.id), ['doc-1']);
  });

  test('Persian digits in the query match Latin amounts', () {
    final results = run('۵۰۰۰۰۰');
    expect(results.transactions.map((d) => d.id), ['doc-1']);
  });

  test('transactions come back newest first', () {
    final results = run('bank sms');
    expect(
      results.transactions.map((d) => d.id),
      ['doc-2', 'doc-1'],
    );
  });

  test('adjustment documents are not transactions and never match', () {
    final results = run('adjustment');
    expect(results.transactions, isEmpty);
  });

  test('matches an account by bank name', () {
    final results = run('blu');
    expect(results.accounts.map((a) => a.id), ['acc-1']);
    expect(results.transactions, isEmpty);
  });

  test('matches an account by card number', () {
    final results = run('5859831111222233');
    expect(results.accounts.map((a) => a.id), ['acc-2']);
  });

  test('matches a notebook profile by email or description', () {
    expect(run('meelad@example.com').profiles.map((p) => p.id), ['p-1']);
    expect(run('work mail').profiles.map((p) => p.id), ['p-2']);
  });

  test('matches a credential by its title only', () {
    final results = run('wifi');
    expect(results.credentials.map((c) => c.id), ['c-1']);
    // The secret value itself is never in the model, so it can never
    // match: a query for a plausible secret finds nothing.
    expect(run('hunter2-secret-value').credentials, isEmpty);
  });

  test('totalCount sums every section', () {
    final results = run('example.com');
    expect(results.totalCount, 2);
    expect(results.profiles.length, 2);
  });
}
