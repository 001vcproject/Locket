/// Data export (R-090, D-088): a JSON copy of the owner's data, built
/// only when the owner explicitly asks for it in More -> Settings and
/// handed to the platform share sheet through [shareFile]. Nothing is
/// uploaded anywhere and no file is written into the repo.
///
/// Included: bank accounts, ledger documents (kind and description
/// carry the reason/source of each entry), other assets, Notebook
/// structure (profile emails and descriptions, credential titles,
/// preset catalog), and Authenticator accounts (issuer, account name,
/// algorithm, digits, period).
///
/// Deliberately excluded: every secret value. The CVV2 is never part
/// of [BankAccount] — it lives only in the secure vault through
/// CvvStore (R-063) — and Notebook passwords, Credential values and
/// Authenticator secrets live only in the vault too, which this file
/// never reads. The export builder only ever sees the non-secret
/// structure models, so a secret cannot leak into the file even by
/// accident. Secrets travel only via the encrypted R-091 backup.
library;

import 'dart:convert';

import '../../core/storage/local_store.dart';
import '../accounting/accounting_models.dart';
import '../accounting/ledger_store.dart';
import '../authenticator/authenticator_models.dart';
import '../authenticator/authenticator_store.dart';
import '../daftarche/notebook_models.dart';
import '../daftarche/notebook_store.dart';

/// The pure export format: builds the JSON document from already
/// loaded models, with no storage or platform access, so tests can
/// verify the exact file contents (including that no secret value is
/// in it) without a device.
class DataExport {
  /// Format marker written into every export file, so a future
  /// importer (or the owner reading the file) can tell what it is.
  static const String format = 'locket-export';

  /// Format version. Bump only when the shape below changes in a way
  /// an importer must know about.
  static const int formatVersion = 1;

  /// The export file name for [date], e.g.
  /// `locket-export-20261204.json`. Latin digits only: the name is a
  /// file name, not displayed text, so it never localizes (R-064).
  static String fileNameFor(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return 'locket-export-$year$month$day.json';
  }

  /// Builds the export document from the owner's data. The models
  /// passed in hold no secret values by construction (see the file
  /// doc comment), so the document cannot contain one.
  static Map<String, dynamic> buildJson({
    required List<BankAccount> accounts,
    required List<LedgerDocument> documents,
    required List<OtherAsset> otherAssets,
    required List<EmailProfile> notebookProfiles,
    required List<NotebookCredential> notebookCredentials,
    required List<CredentialPreset> notebookPresets,
    required List<AuthenticatorAccount> authenticatorAccounts,
    DateTime? exportedAt,
  }) {
    return {
      'format': format,
      'formatVersion': formatVersion,
      'app': 'Locket',
      'exportedAt':
          (exportedAt ?? DateTime.now()).toIso8601String(),
      'bankAccounts': accounts.map((a) => a.toJson()).toList(),
      'ledgerDocuments': documents.map((d) => d.toJson()).toList(),
      'otherAssets': otherAssets.map((a) => a.toJson()).toList(),
      'notebook': {
        'profiles': notebookProfiles.map((p) => p.toJson()).toList(),
        'credentials':
            notebookCredentials.map((c) => c.toJson()).toList(),
        'presets': notebookPresets.map((p) => p.toJson()).toList(),
      },
      'authenticator': {
        'accounts':
            authenticatorAccounts.map((a) => a.toJson()).toList(),
      },
    };
  }

  /// The export document as UTF-8 JSON bytes, ready to hand to
  /// [shareFile].
  static List<int> buildBytes({
    required List<BankAccount> accounts,
    required List<LedgerDocument> documents,
    required List<OtherAsset> otherAssets,
    required List<EmailProfile> notebookProfiles,
    required List<NotebookCredential> notebookCredentials,
    required List<CredentialPreset> notebookPresets,
    required List<AuthenticatorAccount> authenticatorAccounts,
    DateTime? exportedAt,
  }) {
    return utf8.encode(
      jsonEncode(
        buildJson(
          accounts: accounts,
          documents: documents,
          otherAssets: otherAssets,
          notebookProfiles: notebookProfiles,
          notebookCredentials: notebookCredentials,
          notebookPresets: notebookPresets,
          authenticatorAccounts: authenticatorAccounts,
          exportedAt: exportedAt,
        ),
      ),
    );
  }
}

/// Loads the owner's data from the local stores and builds the export
/// file. Throws when any store read fails (corrupt data reads as an
/// exception, never as an empty list): the caller reports the failure
/// instead of exporting a partial file that looks complete.
class DataExporter {
  DataExporter({LedgerBackend? backend})
      : _backend = backend ?? JsonStore(),
        _ledgerStore = LedgerStore(backend: backend),
        _notebookStore = NotebookStore(backend: backend),
        _authenticatorStore = AuthenticatorStore(backend: backend);

  final LedgerBackend _backend;
  final LedgerStore _ledgerStore;
  final NotebookStore _notebookStore;
  final AuthenticatorStore _authenticatorStore;

  /// Storage key of the other-assets list (other_assets_page.dart).
  /// Other assets have no store class of their own; the list is read
  /// straight from the JSON store, like the page does.
  static const String otherAssetsKey = 'other_assets';

  Future<List<int>> build({DateTime? exportedAt}) async {
    final accounts = await _ledgerStore.loadAccounts();
    final documents = await _ledgerStore.loadDocuments();
    final otherAssets = await _loadOtherAssets();
    final profiles = await _notebookStore.loadProfiles();
    final credentials = await _notebookStore.loadCredentials();
    final presets = await _notebookStore.loadPresets();
    final authenticatorAccounts =
        await _authenticatorStore.loadAccounts();
    return DataExport.buildBytes(
      accounts: accounts,
      documents: documents,
      otherAssets: otherAssets,
      notebookProfiles: profiles,
      notebookCredentials: credentials,
      notebookPresets: presets,
      authenticatorAccounts: authenticatorAccounts,
      exportedAt: exportedAt,
    );
  }

  Future<List<OtherAsset>> _loadOtherAssets() async {
    final list = await _backend.loadList(otherAssetsKey);
    return list.map(OtherAsset.fromJson).toList();
  }
}
