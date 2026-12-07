/// Data export (R-090, D-088) and import (R-119, Phase 4): a JSON copy
/// of the owner's data, built only when the owner explicitly asks for
/// it in More -> Settings -> Data & backup and handed to the platform
/// share sheet through [shareFile]. Nothing is uploaded anywhere and
/// no file is written into the repo.
///
/// Included: bank accounts, ledger documents (kind and description
/// carry the reason/source of each entry), other assets, dues
/// (R-119: the backup must reproduce the whole picture), Notebook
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
/// accident. Secrets travel only via the encrypted R-119 full backup
/// (full_backup.dart) or the R-091 Authenticator backup.
library;

import 'dart:convert';

import '../../core/storage/local_store.dart';
import '../accounting/accounting_models.dart';
import '../accounting/ledger_store.dart';
import '../authenticator/authenticator_models.dart';
import '../authenticator/authenticator_store.dart';
import '../daftarche/notebook_models.dart';
import '../daftarche/notebook_store.dart';
import '../reminders/dues.dart';

/// The pure export format: builds the JSON document from already
/// loaded models, with no storage or platform access, so tests can
/// verify the exact file contents (including that no secret value is
/// in it) without a device.
class DataExport {
  /// Format marker written into every export file, so a future
  /// importer (or the owner reading the file) can tell what it is.
  static const String format = 'locket-export';

  /// Format version. Bump only when the shape below changes in a way
  /// an importer must know about. v2 adds `dues` (R-119); v1 files
  /// (before Phase 4) still import — they simply carry no dues.
  static const int formatVersion = 2;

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
    List<Due> dues = const [],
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
      'dues': dues.map((d) => d.toJson()).toList(),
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
    List<Due> dues = const [],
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
          dues: dues,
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
    // R-119: the export reproduces the whole picture, dues included.
    final dues = await DuesStore(backend: _backend).load();
    return DataExport.buildBytes(
      accounts: accounts,
      documents: documents,
      otherAssets: otherAssets,
      notebookProfiles: profiles,
      notebookCredentials: credentials,
      notebookPresets: presets,
      authenticatorAccounts: authenticatorAccounts,
      dues: dues,
      exportedAt: exportedAt,
    );
  }

  Future<List<OtherAsset>> _loadOtherAssets() async {
    final list = await _backend.loadList(otherAssetsKey);
    return list.map(OtherAsset.fromJson).toList();
  }
}

/// Thrown when a file cannot be read as a Locket export: wrong
/// format marker, unknown version, broken JSON, or an entry whose
/// reader rejects it. Deliberately carries no detail — the owner
/// sees one message, and nothing was ever written.
class DataImportException implements Exception {
  const DataImportException();

  @override
  String toString() => 'DataImportException: not a readable Locket export';
}

/// The result of parsing an export file: the parsed rows per section
/// plus the counts the confirmation dialog shows (R-119: preview
/// counts, nothing written until confirmed). All parsing happens in
/// [DataImporter.parse], so [DataImporter.apply] is plain writes of
/// already-validated rows — a corrupt file can never write anything.
class DataImportPreview {
  const DataImportPreview({
    required this.formatVersion,
    required this.accounts,
    required this.documents,
    required this.otherAssets,
    required this.profiles,
    required this.credentials,
    required this.presets,
    required this.authenticatorAccounts,
    required this.dues,
  });

  /// The file's own version: 1 (pre-Phase 4, no dues) or 2.
  final int formatVersion;

  final List<BankAccount> accounts;
  final List<LedgerDocument> documents;
  final List<OtherAsset> otherAssets;
  final List<EmailProfile> profiles;
  final List<NotebookCredential> credentials;
  final List<CredentialPreset> presets;
  final List<AuthenticatorAccount> authenticatorAccounts;
  final List<Due> dues;

  int get secretsCount => 0;
}

/// Reads a Locket export file back in (R-119): merge by id — rows
/// with an id that already exists are replaced, new ids are added,
/// nothing is deleted. Structure only: the standard export holds no
/// secret values, so nothing here touches the vault.
class DataImporter {
  DataImporter({LedgerBackend? backend})
      : _backend = backend ?? JsonStore(),
        _ledgerStore = LedgerStore(backend: backend);

  final LedgerBackend _backend;
  final LedgerStore _ledgerStore;

  /// Parses export file bytes into a [DataImportPreview]. Accepts
  /// formatVersion 1 and 2; anything else, a wrong format marker,
  /// broken JSON, or an entry that fails its model's parse throws
  /// [DataImportException] before anything could be written.
  DataImportPreview parse(List<int> bytes) {
    final Map<String, dynamic> doc;
    try {
      final Object decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic>) {
        throw const DataImportException();
      }
      doc = decoded;
    } on DataImportException {
      rethrow;
    } catch (_) {
      throw const DataImportException();
    }
    if (doc['format'] != DataExport.format) {
      throw const DataImportException();
    }
    final version = doc['formatVersion'];
    if (version is! int || version < 1 || version > DataExport.formatVersion) {
      throw const DataImportException();
    }
    List<Map<String, dynamic>> section(String key) {
      final Object? raw = doc[key];
      if (raw == null) {
        return const [];
      }
      if (raw is! List) {
        throw const DataImportException();
      }
      return raw
          .map((entry) => Map<String, dynamic>.from(entry as Map))
          .toList();
    }

    final accounts = _parseList(
      section('bankAccounts'),
      BankAccount.fromJson,
    );
    final documents = _parseList(
      section('ledgerDocuments'),
      LedgerDocument.fromJson,
    );
    final otherAssets = _parseList(
      section('otherAssets'),
      OtherAsset.fromJson,
    );
    final notebook = doc['notebook'];
    final profiles = notebook is Map<String, dynamic>
        ? _parseList(
            sectionOf(notebook, 'profiles'),
            EmailProfile.fromJson,
          )
        : <EmailProfile>[];
    final credentials = notebook is Map<String, dynamic>
        ? _parseList(
            sectionOf(notebook, 'credentials'),
            NotebookCredential.fromJson,
          )
        : <NotebookCredential>[];
    final presets = notebook is Map<String, dynamic>
        ? _parseList(
            sectionOf(notebook, 'presets'),
            CredentialPreset.fromJson,
          )
        : <CredentialPreset>[];
    final authenticator = doc['authenticator'];
    final authenticatorAccounts = authenticator is Map<String, dynamic>
        ? _parseList(
            sectionOf(authenticator, 'accounts'),
            AuthenticatorAccount.fromJson,
          )
        : <AuthenticatorAccount>[];
    final dues = version >= 2
        ? _parseList(section('dues'), Due.fromJson)
        : <Due>[];
    return DataImportPreview(
      formatVersion: version,
      accounts: accounts,
      documents: documents,
      otherAssets: otherAssets,
      profiles: profiles,
      credentials: credentials,
      presets: presets,
      authenticatorAccounts: authenticatorAccounts,
      dues: dues,
    );
  }

  static List<Map<String, dynamic>> sectionOf(Map<String, dynamic> host, String key) {
    final raw = host[key];
    if (raw == null) {
      return const [];
    }
    if (raw is! List) {
      throw const DataImportException();
    }
    return raw
        .map((entry) => Map<String, dynamic>.from(entry as Map))
        .toList();
  }

  /// Applies a preview: every section merges by id (existing ids are
  /// replaced, new ids are added, nothing is deleted). Secrets are
  /// never touched — the standard export carries none. Each section
  /// saves through the same store paths the app itself uses, so the
  /// sync engine picks the imported rows up like any local edit.
  Future<void> apply(DataImportPreview preview) async {
    // Bank accounts (merge by id).
    final accounts = await _ledgerStore.loadAccounts();
    await _ledgerStore.saveAccounts(
      _mergedById(accounts, preview.accounts, (a) => a.id),
    );
    // Ledger documents (merge by id).
    final documents = await _ledgerStore.loadDocuments();
    await _ledgerStore.saveDocuments(
      _mergedById(documents, preview.documents, (d) => d.id),
    );
    // Other assets (raw list, same key the pages use).
    final assets = await _backend.loadList(DataExporter.otherAssetsKey);
    await _backend.saveList(DataExporter.otherAssetsKey,
        _mergedRawById(assets, _rowsOf(preview.otherAssets)));
    // Notebook structure (merge by id; structure only).
    final profiles = await _backend.loadList(NotebookStore.profilesKey);
    await _backend.saveList(NotebookStore.profilesKey,
        _mergedRawById(profiles, _rowsOf(preview.profiles)));
    final credentials =
        await _backend.loadList(NotebookStore.credentialsKey);
    await _backend.saveList(NotebookStore.credentialsKey,
        _mergedRawById(credentials, _rowsOf(preview.credentials)));
    final presetsRaw = await _backend.loadList(NotebookStore.presetsKey);
    await _backend.saveList(NotebookStore.presetsKey,
        _mergedRawById(presetsRaw, _rowsOf(preview.presets)));
    // Authenticator structure (merge by id; secrets untouched).
    final authAccounts =
        await _backend.loadList(AuthenticatorStore.accountsKey);
    await _backend.saveList(AuthenticatorStore.accountsKey,
        _mergedRawById(authAccounts, _rowsOf(preview.authenticatorAccounts)));
    // Dues (merge by id, through the store's own load/save so the
    // C-01 fail-closed parsing and the storage shape stay in one
    // place).
    final duesStore = DuesStore(backend: _backend);
    final existingDues = await duesStore.load();
    final mergedDues = _mergedById(
      existingDues,
      preview.dues,
      (d) => d.id,
    );
    if (!await duesStore.save(mergedDues)) {
      throw const DataImportException();
    }
  }

  /// Serializes parsed rows back to their storage form. The parse
  /// step already validated every row, so these toJson calls never
  /// throw.
  static List<Map<String, dynamic>> _rowsOf<T>(
    List<T> rows,
  ) {
    return rows.map((row) {
      switch (row) {
        case final BankAccount v:
          return v.toJson();
        case final LedgerDocument v:
          return v.toJson();
        case final OtherAsset v:
          return v.toJson();
        case final EmailProfile v:
          return v.toJson();
        case final NotebookCredential v:
          return v.toJson();
        case final CredentialPreset v:
          return v.toJson();
        case final AuthenticatorAccount v:
          return v.toJson();
        case final Due v:
          return v.toJson();
        default:
          throw const DataImportException();
      }
    }).toList();
  }

  /// Parses one section through its model, failing the whole import
  /// on any bad entry (all-or-nothing) and on an empty id (R3-C01:
  /// an empty id is corruption, never a mergeable row).
  static List<T> _parseList<T>(
    List<Map<String, dynamic>> raw,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    final out = <T>[];
    for (final entry in raw) {
      late final T parsed;
      try {
        parsed = fromJson(entry);
      } catch (_) {
        throw const DataImportException();
      }
      final id = (entry['id'] as String?) ?? '';
      if (id.isEmpty) {
        throw const DataImportException();
      }
      out.add(parsed);
    }
    return out;
  }

  /// Merges two parsed lists by id: rows of [incoming] replace the
  /// row with the same id or are appended; every [existing] row the
  /// incoming list does not mention stays.
  static List<T> _mergedById<T>(
    List<T> existing,
    List<T> incoming,
    String Function(T) idOf,
  ) {
    final byId = <String, T>{
      for (final row in existing)
        if (idOf(row).isNotEmpty) idOf(row): row,
    };
    for (final row in incoming) {
      if (idOf(row).isEmpty) {
        continue;
      }
      byId[idOf(row)] = row;
    }
    return byId.values.toList();
  }

  static List<Map<String, dynamic>> _mergedRawById(
    List<Map<String, dynamic>> existing,
    List<Map<String, dynamic>> incoming,
  ) {
    final byId = <String, Map<String, dynamic>>{
      for (final row in existing)
        if ((row['id'] as String?)?.isNotEmpty == true)
          row['id'] as String: row,
    };
    for (final row in incoming) {
      final id = row['id'] as String?;
      if (id == null || id.isEmpty) {
        continue;
      }
      byId[id] = row;
    }
    return byId.values.toList();
  }
}
