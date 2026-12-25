/// Transaction categories + learning suggestions (step 5.7,
/// R-023/R-024/R-032).
///
/// The seed list is the owner-approved Accounting PRD Appendix B
/// (income / expense / neutral). A category answers "what kind of
/// money movement is this" and drives reports; the free-text
/// reason on the transaction is the owner's own explanation and
/// can link to a Notebook item later (phase 6).
///
/// Suggestions are proposals for owner confirmation, never
/// written silently (R-024): seed rules from SMS type, channel,
/// description and merchant propose first, and rules learned from
/// the owner's past choices override the seeds. Accepting or
/// picking a category teaches the engine the merchant/description
/// tokens of that transaction.
library;

import 'package:drift/drift.dart';

import '../../core/db/database.dart';
import 'sms_parser.dart';

enum CategoryKind { income, expense, neutral }

CategoryKind categoryKindOf(String value) => switch (value) {
  'income' => CategoryKind.income,
  'neutral' => CategoryKind.neutral,
  _ => CategoryKind.expense,
};

/// One approved Appendix B category. [slug] is the stable id
/// suffix; [name] is the Persian user-facing label.
class CategorySeed {
  const CategorySeed(this.slug, this.name, this.kind);
  final String slug;
  final String name;
  final CategoryKind kind;
  String get id => 'category:$slug';
}

const internalTransferCategoryId = 'category:internal-transfer';
const openingBalanceCategoryId = 'category:opening-balance';

/// Appendix B, in approved order.
const categorySeeds = <CategorySeed>[
  // Income.
  CategorySeed('salary', 'حقوق', CategoryKind.income),
  CategorySeed('pension', 'مستمری', CategoryKind.income),
  CategorySeed('dividend', 'سود سهام', CategoryKind.income),
  CategorySeed('bank-profit', 'سود بانکی', CategoryKind.income),
  CategorySeed('refund', 'بازگشت وجه', CategoryKind.income),
  CategorySeed('received-person', 'دریافت از شخص', CategoryKind.income),
  CategorySeed('loan-received', 'دریافت وام', CategoryKind.income),
  CategorySeed('other-income', 'سایر درآمدها', CategoryKind.income),
  // Expense.
  CategorySeed('daily-shopping', 'خرید روزانه و خواربار', CategoryKind.expense),
  CategorySeed('food', 'خوراک و رستوران', CategoryKind.expense),
  CategorySeed('transport', 'حمل‌ونقل و سوخت', CategoryKind.expense),
  CategorySeed('bills', 'قبوض و خدمات', CategoryKind.expense),
  CategorySeed('housing', 'مسکن و اجاره', CategoryKind.expense),
  CategorySeed('health', 'درمان و دارو', CategoryKind.expense),
  CategorySeed('clothing', 'پوشاک', CategoryKind.expense),
  CategorySeed('education', 'آموزش', CategoryKind.expense),
  CategorySeed('entertainment', 'سرگرمی و اشتراک‌ها', CategoryKind.expense),
  CategorySeed('installment', 'پرداخت قسط', CategoryKind.expense),
  CategorySeed('debt-repayment', 'بازپرداخت بدهی', CategoryKind.expense),
  CategorySeed('check-payment', 'پرداخت چک', CategoryKind.expense),
  CategorySeed('bank-fee', 'کارمزد بانکی', CategoryKind.expense),
  CategorySeed('tax-insurance', 'مالیات و بیمه', CategoryKind.expense),
  CategorySeed('gift-charity', 'هدیه و نیکوکاری', CategoryKind.expense),
  CategorySeed('transfer-person', 'انتقال به شخص', CategoryKind.expense),
  CategorySeed('online-purchase', 'خرید اینترنتی', CategoryKind.expense),
  CategorySeed('other-expense', 'سایر هزینه‌ها', CategoryKind.expense),
  // Neutral: excluded from income/expense totals.
  CategorySeed('internal-transfer', 'انتقال داخلی', CategoryKind.neutral),
  CategorySeed('opening-balance', 'موجودی آغازین', CategoryKind.neutral),
];

/// Predefined reason labels (R-023): short owner explanations
/// offered as chips next to the free-text reason field. Picking
/// one fills the reason; the owner can still type anything.
const predefinedReasons = <String>[
  'خرید روزانه',
  'پرداخت قبض',
  'پرداخت قسط',
  'کارمزد',
  'اجاره',
  'حقوق',
  'انتقال به شخص',
  'بازپرداخت بدهی',
];

/// Normalizes Persian text for token learning/search: Arabic
/// letter variants fold to Persian, ZWNJ and punctuation become
/// spaces, digits drop out (amounts/dates must not become
/// tokens), whitespace collapses.
String normalizeFa(String input) {
  var text = input
      .replaceAll('ي', 'ی')
      .replaceAll('ك', 'ک')
      .replaceAll('ة', 'ه')
      .replaceAll('ؤ', 'و')
      .replaceAll('إ', 'ا')
      .replaceAll('أ', 'ا')
      .replaceAll('\u200c', ' ')
      .replaceAll(RegExp(r'[0-9۰-۹٠-٩]'), ' ')
      .replaceAll(RegExp(r'[^\u0600-\u06FFa-zA-Z ]'), ' ')
      .toLowerCase();
  text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  return text;
}

/// Learnable tokens of a transaction: normalized words of the
/// merchant and description, at least two letters, capped so one
/// verbose description cannot flood the learning table.
List<String> learningTokens({String? merchant, String? description}) {
  final tokens = <String>{};
  for (final source in [merchant, description]) {
    if (source == null) continue;
    for (final word in normalizeFa(source).split(' ')) {
      if (word.length >= 2) tokens.add(word);
      if (tokens.length >= 8) return tokens.toList();
    }
  }
  return tokens.toList();
}

/// A category proposal with where it came from: 'learned' rules
/// override 'seed' rules (Appendix B).
class CategorySuggestion {
  const CategorySuggestion(this.categoryId, this.source, this.score);
  final String categoryId;
  final String source; // learned | seed
  final int score;
}

/// Keyword seed rules over normalized merchant/description text,
/// in priority order. Direction gates income vs expense kinds.
const _keywordSeeds = <(List<String>, String, CategoryKind)>[
  (['حقوق'], 'category:salary', CategoryKind.income),
  (['مستمری', 'بازنشستگی'], 'category:pension', CategoryKind.income),
  (
    ['سود سهام', 'سهام عدالت', 'عدالت'],
    'category:dividend',
    CategoryKind.income,
  ),
  (['سود بانکی', 'سود سپرده'], 'category:bank-profit', CategoryKind.income),
  (['قسط', 'اقساط'], 'category:installment', CategoryKind.expense),
  (['چک'], 'category:check-payment', CategoryKind.expense),
  (['اجاره'], 'category:housing', CategoryKind.expense),
  (
    ['قبض', 'موبایل', 'برق', 'آب و فاضلاب', 'گاز'],
    'category:bills',
    CategoryKind.expense,
  ),
  (['بیمه', 'مالیات'], 'category:tax-insurance', CategoryKind.expense),
  (['کارمزد'], 'category:bank-fee', CategoryKind.expense),
  (
    ['رستوران', 'کافه', 'فست فود', 'غذا'],
    'category:food',
    CategoryKind.expense,
  ),
  (
    ['اسنپ', 'تاکسی', 'بنزین', 'سوخت', 'پارکینگ'],
    'category:transport',
    CategoryKind.expense,
  ),
  (
    ['داروخانه', 'درمان', 'پزشک', 'بیمارستان'],
    'category:health',
    CategoryKind.expense,
  ),
  (
    ['فروشگاه', 'سوپرمارکت', 'هایپر'],
    'category:daily-shopping',
    CategoryKind.expense,
  ),
];

/// Pure suggestion engine: learned token weights first, then the
/// Appendix B seed rules (SMS type/channel/description/merchant).
/// Returns null when nothing matches; the transaction simply
/// stays uncategorized until the owner picks.
CategorySuggestion? suggestCategory({
  required BankTransaction tx,
  required List<CategoryLearning> learnings,

  /// Kinds of owner-added categories (seeds are known here), so a
  /// learned expense-only custom category is never suggested for
  /// a credit, or the reverse (phase-5 audit).
  Map<String, CategoryKind> categoryKinds = const {},
}) {
  final isCredit = tx.direction == TxDirection.credit.name;
  final tokens = learningTokens(
    merchant: tx.merchant,
    description: tx.description,
  ).toSet();

  // Learned: sum weights of matching tokens per category. A
  // category of the wrong direction kind never wins.
  final kindById = {
    for (final s in categorySeeds) s.id: s.kind,
    ...categoryKinds,
  };
  final scores = <String, int>{};
  for (final row in learnings) {
    if (!tokens.contains(row.token)) continue;
    final kind = kindById[row.categoryId];
    if (kind == CategoryKind.income && !isCredit) continue;
    if (kind == CategoryKind.expense && isCredit) continue;
    scores[row.categoryId] = (scores[row.categoryId] ?? 0) + row.weight;
  }
  if (scores.isNotEmpty) {
    final best = scores.entries.reduce((a, b) => b.value > a.value ? b : a);
    return CategorySuggestion(best.key, 'learned', best.value);
  }

  // Strong SMS type hints beat merchant keywords: an internet
  // purchase from a merchant whose name contains اینترنت must not
  // be suggested as bills (phase-5 audit). Weaker hints (generic
  // purchase/transfer) still lose to merchant keywords below.
  final strongHint = switch (tx.typeHint) {
    'salary' => 'category:salary',
    'pension' => 'category:pension',
    'dividend' => 'category:dividend',
    'fee' => 'category:bank-fee',
    'internetPurchase' => 'category:online-purchase',
    _ => null,
  };
  if (strongHint != null) {
    return CategorySuggestion(strongHint, 'seed', 1);
  }

  // Keyword seeds over merchant + description.
  final text = normalizeFa('${tx.merchant ?? ''} ${tx.description ?? ''}');
  for (final (keywords, categoryId, kind) in _keywordSeeds) {
    if (kind == CategoryKind.income && !isCredit) continue;
    if (kind == CategoryKind.expense && isCredit) continue;
    if (keywords.any(text.contains)) {
      return CategorySuggestion(categoryId, 'seed', 1);
    }
  }

  // Appendix B: a merchant named by the OTP message (step 5.9,
  // R-030) means an internet purchase, unless a learned rule or
  // merchant keyword above already said otherwise.
  if (!isCredit && tx.merchantSource == 'otp') {
    return const CategorySuggestion('category:online-purchase', 'seed', 1);
  }

  // Seed rules from the SMS type hint.
  final byHint = switch (tx.typeHint) {
    'salary' => 'category:salary',
    'pension' => 'category:pension',
    'dividend' => 'category:dividend',
    'fee' => 'category:bank-fee',
    'internetPurchase' => 'category:online-purchase',
    'purchase' => 'category:daily-shopping',
    'transfer' when !isCredit => 'category:transfer-person',
    'transfer' => 'category:received-person',
    _ => null,
  };
  if (byHint != null) return CategorySuggestion(byHint, 'seed', 1);

  // Seed rules from channel text (POS / Shetab / internet).
  final channel = normalizeFa(tx.channel ?? '');
  if (channel.contains('اینترنت') || channel.contains('internet')) {
    return const CategorySuggestion('category:online-purchase', 'seed', 1);
  }
  if (!isCredit &&
      (channel.contains('پایانه') ||
          channel.contains('pos') ||
          channel.contains('فروشگاهی'))) {
    return const CategorySuggestion('category:daily-shopping', 'seed', 1);
  }
  if (channel.contains('شتاب') || channel.contains('کارت به کارت')) {
    return CategorySuggestion(
      isCredit ? 'category:received-person' : 'category:transfer-person',
      'seed',
      1,
    );
  }
  return null;
}

/// Category storage: seeding, owner add/rename/hide (R-032) and
/// the learning table behind [suggestCategory].
class CategoryService {
  CategoryService(this._db);

  final LocketDatabase _db;

  /// Inserts any missing Appendix B categories. Idempotent and
  /// rename/hide-safe: existing rows are never overwritten, so an
  /// owner's renamed or hidden category stays that way.
  Future<void> ensureSeeded() async {
    // Fixed past stamp (step 8.4): a fresh second device seeds
    // the same deterministic ids, and its untouched defaults must
    // never outrank the owner's renamed/hidden categories in
    // sync conflict resolution.
    // Step 10.2: seed only what is missing. all() is called
    // several times per transaction-list load; the old code ran
    // a 29-row write batch (fsync) on every read.
    final existing = await _db
        .customSelect('SELECT id FROM tx_categories;')
        .get();
    final have = {for (final r in existing) r.read<String>('id')};
    if (categorySeeds.every((seed) => have.contains(seed.id))) return;
    final now = DateTime.utc(2020);
    await _db.batch((batch) {
      for (var i = 0; i < categorySeeds.length; i++) {
        final seed = categorySeeds[i];
        if (have.contains(seed.id)) continue;
        batch.insert(
          _db.txCategories,
          TxCategoriesCompanion.insert(
            id: seed.id,
            createdAt: now,
            updatedAt: now,
            name: seed.name,
            kind: seed.kind.name,
            sortOrder: Value(i),
            isSystem: const Value(true),
          ),
          mode: InsertMode.insertOrIgnore,
        );
      }
    });
  }

  Future<List<TxCategory>> all({bool includeHidden = false}) async {
    await ensureSeeded();
    final rows =
        await (_db.select(_db.txCategories)
              ..where(
                (t) =>
                    t.deletedAt.isNull() &
                    (includeHidden
                        ? const Constant(true)
                        : t.hidden.equals(false)),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
            .get();
    return rows;
  }

  Future<TxCategory?> byId(String id) => (_db.select(
    _db.txCategories,
  )..where((t) => t.id.equals(id))).getSingleOrNull();

  /// Owner-added category (R-032). Returns the new row id.
  Future<String> add(String name, CategoryKind kind) async {
    await ensureSeeded();
    final now = DateTime.now().toUtc();
    final id =
        'category:custom-${now.microsecondsSinceEpoch.toRadixString(36)}';
    final existing = await all(includeHidden: true);
    await _db
        .into(_db.txCategories)
        .insert(
          TxCategoriesCompanion.insert(
            id: id,
            createdAt: now,
            updatedAt: now,
            name: name.trim(),
            kind: kind.name,
            sortOrder: Value(existing.length),
          ),
        );
    return id;
  }

  Future<void> rename(String id, String name) async {
    if (name.trim().isEmpty) return;
    await (_db.update(_db.txCategories)..where((t) => t.id.equals(id))).write(
      TxCategoriesCompanion(
        name: Value(name.trim()),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  /// Hiding keeps history: transactions keep the category, it
  /// only leaves the picker (R-032).
  Future<void> setHidden(String id, bool hidden) async {
    await (_db.update(_db.txCategories)..where((t) => t.id.equals(id))).write(
      TxCategoriesCompanion(
        hidden: Value(hidden),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  Future<List<CategoryLearning>> learnings() => (_db.select(
    _db.categoryLearnings,
  )..where((t) => t.deletedAt.isNull())).get();

  /// Teaches the engine: every token of [tx] gains weight for
  /// [categoryId]. Called when the owner picks or accepts a
  /// category (R-024); never for silent/system marking.
  Future<void> teach(BankTransaction tx, String categoryId) async {
    final tokens = learningTokens(
      merchant: tx.merchant,
      description: tx.description,
    );
    if (tokens.isEmpty) return;
    final now = DateTime.now().toUtc();
    for (final token in tokens) {
      final existing =
          await (_db.select(_db.categoryLearnings)..where(
                (t) => t.token.equals(token) & t.categoryId.equals(categoryId),
              ))
              .getSingleOrNull();
      if (existing == null) {
        await _db
            .into(_db.categoryLearnings)
            .insert(
              CategoryLearningsCompanion.insert(
                id: 'learn:$token:$categoryId',
                createdAt: now,
                updatedAt: now,
                token: token,
                categoryId: categoryId,
                lastUsedAt: now,
              ),
            );
      } else {
        await (_db.update(
          _db.categoryLearnings,
        )..where((t) => t.id.equals(existing.id))).write(
          CategoryLearningsCompanion(
            weight: Value(existing.weight + 1),
            lastUsedAt: Value(now),
            updatedAt: Value(now),
          ),
        );
      }
    }
  }
}
