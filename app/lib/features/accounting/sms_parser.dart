/// Bank SMS parser spike (step 5.1, R-049).
///
/// Pure Dart, no I/O. Parses the sanitized templates recorded in
/// `docs/specs/accounting.prd.md` Appendix A (Blu, Melli, Tejarat,
/// Sepah, Refah, Mellat/Dima) plus a conservative generic fallback.
///
/// Privacy rules baked into the types (R-030, R-047):
/// - Only a masked account/card tail (last 4 digits) is ever kept;
///   a full account number found in the body is reduced immediately.
/// - There is no field that could hold an OTP code. OTP messages are
///   classified and only merchant + amount are extracted (R-030).
/// - Amounts are exact integer Rial (R-029, R-031).
///
/// The parser never throws: unknown or malformed input returns
/// [SmsKind.unparsed] (or [SmsKind.nonTransaction]) with reasons.
library;

/// Banks with observed templates (Appendix A). Extensible: add a
/// value here plus a [BankSenderPattern] and brand keywords.
// ignore_for_file: constant_identifier_names
// (BankId names match bank registry ids, e.g. eghtesad_novin.)
enum BankId {
  blu,
  melli,
  tejarat,
  sepah,
  refah,
  mellat,
  dima,
  saderat,
  parsian,
  pasargad,
  saman,
  eghtesad_novin,
  karafarin,
  sina,
  shahr,
  ayandeh,
  dey,
  gardeshgari,
  iranzamin,
  sarmayeh,
  maskan,
  keshavarzi,
  sanat_madan,
  tosee_saderat,
  post,
  mehr_iran,
  resalat,
  tosee_taavon,
  khavarmianeh,
  bankino,
  wepod,
  unknown,
}

enum SmsKind {
  /// A money movement with direction and amount.
  transaction,

  /// Dynamic-password purchase message. Merchant/amount only; the
  /// code is discarded and has nowhere to live in [ParsedSms].
  otp,

  /// Login notice, welcome, promotion, balance-only notice, etc.
  nonTransaction,

  /// Could not be understood; goes to the review queue (R-021).
  unparsed,
}

enum TxDirection { credit, debit }

/// Category seed hints from the SMS type/channel/description
/// (Appendix B suggestion rules). A hint, never a final category.
enum TxTypeHint {
  purchase,
  internetPurchase,
  transfer,
  fee,
  salary,
  pension,
  dividend,
  deposit,
  withdrawal,
  unknown,
}

enum ParseConfidence { high, medium, low }

/// In-text Jalali date/time. [year] is null for year-less stamps
/// (Melli/Sepah/Refah); the SMS arrival time stays authoritative
/// and fills the year later (Appendix A.7).
class SmsDateTime {
  const SmsDateTime({
    this.year,
    required this.month,
    required this.day,
    this.hour,
    this.minute,
  });

  final int? year;
  final int month;
  final int day;
  final int? hour;
  final int? minute;

  @override
  String toString() =>
      'SmsDateTime(${year ?? '????'}/$month/$day $hour:$minute)';
}

/// Result of parsing one SMS. All money fields are exact Rial.
class ParsedSms {
  const ParsedSms({
    required this.kind,
    required this.bank,
    required this.confidence,
    this.direction,
    this.amountRial,
    this.balanceRial,
    this.feeRial,
    this.accountTail,
    this.occurredAt,
    this.typeHint = TxTypeHint.unknown,
    this.channel,
    this.merchant,
    this.description,
    this.issues = const [],
    this.bankLikeScore = 0,
  });

  final SmsKind kind;
  final BankId bank;
  final ParseConfidence confidence;
  final TxDirection? direction;

  /// Absolute amount in Rial (sign lives in [direction]).
  final int? amountRial;

  /// Resulting balance in Rial, when the SMS carries one.
  final int? balanceRial;

  /// Separately labeled fee line, when present. Fees bundled into
  /// [amountRial] cannot be split reliably (Appendix A.7).
  final int? feeRial;

  /// Last 4 digits of the account/card, never the full number.
  final String? accountTail;

  final SmsDateTime? occurredAt;
  final TxTypeHint typeHint;

  /// Channel text when present (e.g. POS, Shetab, internet).
  final String? channel;

  /// Merchant name from an OTP message (R-030) or purchase text.
  final String? merchant;

  /// Free-text description line (e.g. salary month), when present.
  final String? description;

  /// Non-fatal notes: inferred bank, missing balance, sign conflict,
  /// or the reasons an [SmsKind.unparsed] result was rejected.
  final List<String> issues;

  /// Heuristic 0..100: how bank-shaped the message is (R-081),
  /// independent of whether the bank itself was identified.
  final int bankLikeScore;

  bool get isBankLike => bankLikeScore >= 45;

  bool get isTransaction => kind == SmsKind.transaction;

  /// Signed amount in Rial: credit positive, debit negative.
  int? get signedAmountRial {
    final amount = amountRial;
    if (amount == null || direction == null) return null;
    return direction == TxDirection.credit ? amount : -amount;
  }

  @override
  String toString() =>
      'ParsedSms($kind, $bank, $direction, amount=$amountRial, '
      'balance=$balanceRial, tail=$accountTail, at=$occurredAt, '
      'hint=$typeHint, issues=$issues)';
}

/// Sender-ID aliases per bank. Sender approval (step 5.3) will own
/// the user-confirmed mapping; this registry only seeds guesses.
/// One bank can appear under several sender identities (Mellat and
/// its Dima digital branch, Appendix A.6).
class BankSenderPattern {
  const BankSenderPattern(this.bank, this.aliases);

  final BankId bank;

  /// Lowercase substrings matched against the normalized sender ID.
  final List<String> aliases;
}

const bankSenderRegistry = <BankSenderPattern>[
  BankSenderPattern(BankId.blu, ['blu', 'بلوبانک', 'بلو بانک']),
  BankSenderPattern(BankId.melli, ['melli', 'bmi', 'بانک ملی', 'ملی']),
  BankSenderPattern(BankId.tejarat, ['tejarat', 'تجارت']),
  BankSenderPattern(BankId.sepah, [
    'sepah',
    'سپه',
    'ansar',
    'انصار',
    'ghavamin',
    'قوامین',
  ]),
  BankSenderPattern(BankId.refah, ['refah', 'رفاه']),
  BankSenderPattern(BankId.mellat, ['mellat', 'ملت']),
  BankSenderPattern(BankId.dima, ['dima', 'دیما']),
  BankSenderPattern(BankId.saderat, ['saderat', 'صادرات']),
  BankSenderPattern(BankId.parsian, ['parsian', 'پارسیان']),
  BankSenderPattern(BankId.pasargad, ['pasargad', 'پاسارگاد']),
  BankSenderPattern(BankId.saman, ['saman', 'سامان']),
  BankSenderPattern(BankId.eghtesad_novin, [
    'eghtesad',
    'اقتصاد نوین',
    'اقتصادنوین',
  ]),
  BankSenderPattern(BankId.karafarin, ['karafarin', 'کارآفرین', 'کارافرین']),
  BankSenderPattern(BankId.sina, ['sina', 'سینا']),
  BankSenderPattern(BankId.shahr, ['shahr', 'بانک شهر']),
  BankSenderPattern(BankId.ayandeh, ['ayandeh', 'آینده', 'اینده']),
  BankSenderPattern(BankId.dey, ['bankdey', 'بانک دی']),
  BankSenderPattern(BankId.gardeshgari, ['gardeshgari', 'گردشگری']),
  BankSenderPattern(BankId.iranzamin, [
    'iranzamin',
    'ایران زمین',
    'ایران زمین',
  ]),
  BankSenderPattern(BankId.sarmayeh, ['sarmayeh', 'سرمایه']),
  BankSenderPattern(BankId.maskan, ['maskan', 'مسکن']),
  BankSenderPattern(BankId.keshavarzi, ['keshavarzi', 'کشاورزی']),
  BankSenderPattern(BankId.sanat_madan, ['sanat', 'صنعت و معدن']),
  BankSenderPattern(BankId.tosee_saderat, ['توسعه صادرات']),
  BankSenderPattern(BankId.post, ['postbank', 'پست بانک', 'پست بانک']),
  BankSenderPattern(BankId.mehr_iran, ['mehr', 'مهر ایران']),
  BankSenderPattern(BankId.resalat, ['resalat', 'رسالت']),
  BankSenderPattern(BankId.tosee_taavon, ['توسعه تعاون']),
  BankSenderPattern(BankId.khavarmianeh, ['khavarmianeh', 'خاورمیانه']),
  BankSenderPattern(BankId.bankino, ['bankino', 'بانکینو']),
  BankSenderPattern(BankId.wepod, ['wepod', 'ویپاد']),
];

/// Brand keywords in the message body (normalized Persian).
const _brandKeywords = <BankId, List<String>>{
  BankId.blu: ['بلوبانک', 'بلو بانک', 'blubank'],
  BankId.melli: ['بانک ملی', 'ملی ایران'],
  BankId.tejarat: ['بانک تجارت'],
  BankId.sepah: ['بانک سپه', 'بانک انصار', 'بانک قوامین'],
  BankId.refah: ['بانک رفاه'],
  BankId.mellat: ['بانک ملت'],
  BankId.dima: ['دیما', 'بانک دیجیتال ملت'],
  BankId.saderat: ['بانک صادرات'],
  BankId.parsian: ['بانک پارسیان'],
  BankId.pasargad: ['بانک پاسارگاد'],
  BankId.saman: ['بانک سامان'],
  BankId.eghtesad_novin: ['اقتصاد نوین', 'اقتصادنوین'],
  BankId.karafarin: ['بانک کارآفرین', 'کارافرین'],
  BankId.sina: ['بانک سینا'],
  BankId.shahr: ['بانک شهر'],
  BankId.ayandeh: ['بانک آینده', 'بانک اینده'],
  BankId.dey: ['بانک دی'],
  BankId.gardeshgari: ['بانک گردشگری'],
  BankId.iranzamin: ['ایران زمین', 'ایران زمین'],
  BankId.sarmayeh: ['بانک سرمایه'],
  BankId.maskan: ['بانک مسکن'],
  BankId.keshavarzi: ['بانک کشاورزی'],
  BankId.sanat_madan: ['صنعت و معدن'],
  BankId.tosee_saderat: ['توسعه صادرات'],
  BankId.post: ['پست بانک', 'پست بانک'],
  BankId.mehr_iran: ['مهر ایران'],
  BankId.resalat: ['بانک رسالت', 'قرض الحسنه رسالت'],
  BankId.tosee_taavon: ['توسعه تعاون'],
  BankId.khavarmianeh: ['بانک خاورمیانه'],
  BankId.bankino: ['بانکینو'],
  BankId.wepod: ['ویپاد'],
};

/// Card BIN (first 6 digits) -> bank, public Iranian card ranges.
/// Only used when a full card number appears in the body; the
/// number itself is reduced to its tail immediately (R-047).
const _cardBins = <String, BankId>{
  '603799': BankId.melli,
  '610433': BankId.mellat,
  '991975': BankId.mellat,
  '627353': BankId.tejarat,
  '585983': BankId.tejarat,
  '589210': BankId.sepah,
  '627381': BankId.sepah,
  '639599': BankId.sepah,
  '589463': BankId.refah,
  '603769': BankId.saderat,
  '622106': BankId.parsian,
  '639194': BankId.parsian,
  '627884': BankId.parsian,
  '502229': BankId.pasargad,
  '639347': BankId.pasargad,
  '621986': BankId.saman,
  '627412': BankId.eghtesad_novin,
  '502806': BankId.shahr,
  '504706': BankId.shahr,
  '636214': BankId.ayandeh,
  '502938': BankId.dey,
  '505416': BankId.gardeshgari,
  '505785': BankId.iranzamin,
  '639607': BankId.sarmayeh,
  '628023': BankId.maskan,
  '603770': BankId.keshavarzi,
  '639217': BankId.keshavarzi,
  '627961': BankId.sanat_madan,
  '627648': BankId.tosee_saderat,
  '627760': BankId.post,
  '606373': BankId.mehr_iran,
  '504172': BankId.resalat,
  '502908': BankId.tosee_taavon,
  '585947': BankId.khavarmianeh,
  '627488': BankId.karafarin,
  '639346': BankId.sina,
};

/// Normalizes digits (Persian/Arabic-Indic to Latin), Arabic letter
/// variants to Persian, and assorted separators, so templates match
/// regardless of the sender's encoding choices (Appendix A.7).
String normalizeSmsText(String input) {
  final buffer = StringBuffer();
  for (final rune in input.runes) {
    switch (rune) {
      case >= 0x06F0 && <= 0x06F9: // Persian digits ۰-۹
        buffer.writeCharCode(0x30 + rune - 0x06F0);
      case >= 0x0660 && <= 0x0669: // Arabic-Indic digits ٠-٩
        buffer.writeCharCode(0x30 + rune - 0x0660);
      case 0x064A: // ي -> ی
        buffer.writeCharCode(0x06CC);
      case 0x0643: // ك -> ک
        buffer.writeCharCode(0x06A9);
      case 0x0629: // ة -> ه
        buffer.writeCharCode(0x0647);
      case 0x066C: // ٬ thousands separator -> ,
        buffer.write(',');
      case 0x2212: // minus sign -> hyphen
        buffer.write('-');
      case 0x00A0: // nbsp
      case 0x0649: // ى -> ی
        buffer.writeCharCode(0x06CC);
      case 0x0624:
        buffer.writeCharCode(0x0648);
      default:
        buffer.writeCharCode(rune);
    }
  }
  return buffer.toString();
}

/// Identifies the bank from the sender ID first (authoritative),
/// then from a brand line in the body. Returns [BankId.unknown]
/// when neither matches; Mellat bodies carry no brand (A.6), so
/// structure-based inference happens in [parseBankSms].
BankId identifyBank({String? sender, String? body}) {
  if (sender != null && sender.trim().isNotEmpty) {
    final normalizedSender = normalizeSmsText(sender).toLowerCase();
    for (final pattern in bankSenderRegistry) {
      if (pattern.aliases.any(normalizedSender.contains)) {
        return pattern.bank;
      }
    }
  }
  if (body != null) {
    final normalizedBody = normalizeSmsText(body).replaceAll('\u200c', ' ');
    // Card BIN identifies the bank even with sender removed.
    for (final m in RegExp(
      r'[0-9][0-9 \-]{14,}[0-9]',
    ).allMatches(normalizedBody)) {
      final digits = m.group(0)!.replaceAll(RegExp(r'[^0-9]'), '');
      if (digits.length == 16 &&
          _cardBins.containsKey(digits.substring(0, 6))) {
        return _cardBins[digits.substring(0, 6)]!;
      }
    }
    // Blu bodies start with the standalone brand word on its own
    // line (R-084). Bare substring matching would also hit
    // unrelated words (بلوغ), so require a whole-token match.
    if (RegExp(
      r'(^|[\s/])بلو(?=$|[\s/:：])',
      multiLine: true,
    ).hasMatch(normalizedBody)) {
      return BankId.blu;
    }
    // Brand mentions are scored, not first-match (R-085, learned
    // from Paradise-flutter's audited detector, MIT): a transfer
    // naming the DESTINATION bank («انتقال به بانک ملی» inside a
    // Tejarat SMS) must not steal the message from the sending
    // bank's header/signature. Counterparty mentions score low;
    // a mention on the first line (header) scores high.
    BankId? best;
    var bestScore = 0;
    var bestOffset = normalizedBody.length + 1;
    final firstLineEnd = normalizedBody.indexOf('\n');
    for (final entry in _brandKeywords.entries) {
      for (final keyword in entry.value) {
        var from = 0;
        while (true) {
          final at = normalizedBody.indexOf(keyword, from);
          if (at < 0) break;
          from = at + keyword.length;
          var score = 50 + keyword.length;
          if (firstLineEnd < 0 || at < firstLineEnd) score += 40;
          final windowStart = at - 40 < 0 ? 0 : at - 40;
          final window = normalizedBody.substring(windowStart, at);
          const counterparty = [
            'مقصد',
            'مبدا',
            'مبدأ',
            'گیرنده',
            'فرستنده',
            'به حساب',
            'از حساب',
            'به کارت',
            'از کارت',
            'انتقال به',
            'واریز به',
            'حواله به',
          ];
          if (counterparty.any(window.contains)) score = 10;
          if (score > bestScore || (score == bestScore && at < bestOffset)) {
            bestScore = score;
            bestOffset = at;
            best = entry.key;
          }
        }
      }
    }
    if (best != null && bestScore > 10) return best;
    // Mellat's old bare format names no bank at all (R-085):
    // «حساب <digits>» / «برداشت|واریز <number>» / «مانده <number>»
    // with no «بانک» anywhere; labels may glue onto the digits.
    // Runs last, so it never overrides a named bank.
    if (_isMellatBareFormat(normalizedBody)) return BankId.mellat;
    if (best != null) return best;
  }
  return BankId.unknown;
}

bool _isMellatBareFormat(String body) {
  if (body.contains('بانک')) return false;
  final lines = body
      .split(RegExp(r'[\n\r]+'))
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toList();
  if (lines.length < 3) return false;
  final hasAccountLine = RegExp(r'^حساب[:：]?[\s\u200C]*[0-9]{7,13}$')
      .hasMatch(lines[0]);
  final hasAmountLine = RegExp(
    r'^(برداشت|واریز)[:：]?[\s\u200C]*[0-9][0-9,، ]*$',
  ).hasMatch(lines[1]);
  final hasBalanceLine = lines.any(
    (line) => RegExp(r'^مانده[:：]?[\s\u200C]*[0-9][0-9,، ]*$').hasMatch(line),
  );
  return hasAccountLine && hasAmountLine && hasBalanceLine;
}

// Money token: space-grouped thousands («1 234 567», groups of
// exactly three so a following date/count never merges in),
// comma/dot/Arabic separators, optional decimal fraction
// («100.5 تومان» is 100.5, not 1005 — R-085).
final _numberPattern = RegExp(
  r'[+-]?[0-9]{1,3}(?: [0-9]{3})+(?:[٫.][0-9]{1,2})?'
  r'|[+-]?[0-9][0-9,،\.٫]*',
);
// Whole-word balance keyword: «موجودیت» (a campaign word) is not
// «موجودی», so a Persian letter right after the keyword rejects
// the match (R-085). Sign may lead or trail (overdraft).
final _balancePattern = RegExp(
  r'(?:موجودی(?:\s*(?:فعلی|نهایی|کارت|حساب(?:\s*شما)?|قابل\s*برداشت|پس\s*از\s*تراکنش))?|مانده(?:\s*(?:حساب|نهایی|قابل\s*برداشت))?|باقی\s*مانده)(?![\u0600-\u06FF])\s*[:：]?\s*([+-]?[0-9](?:[0-9,،\.٫]| (?=[0-9]{3}(?![0-9])))*[0-9]|[+-]?[0-9])\s*(-)?\s*(ریال|تومان|تومن)?',
);
final _accountPattern = RegExp(
  r'(?:حساب|کارت|شماره\s*حساب|شماره\s*کارت)\s*(?:به\s*شماره)?\s*[:：]?\s*([0-9*][0-9*\s\-]{2,}[0-9*])',
);
final _feePattern = RegExp(
  r'کارمزد\s*[:：]?\s*([0-9](?:[0-9,،\.٫]| (?=[0-9]{3}(?![0-9])))*[0-9]|[0-9])\s*(ریال|تومان|تومن)?',
);
final _channelPattern = RegExp(r'(?:از طریق|درگاه|کانال)\s*[:：]?\s*(.+)');

/// Converts a money token to exact Rial. A trailing decimal
/// fraction (1-2 digits after '.'/'٫') converts exactly: 0.5
/// Toman is 5 Rial; a sub-Rial fraction rounds to the nearest
/// Rial. A 3-digit group after '.' is a thousand separator.
int? _toRial(String digits, String? unit) {
  var text = digits.trim().replaceAll(' ', '');
  var negative = false;
  if (text.startsWith('-')) {
    negative = true;
    text = text.substring(1);
  } else if (text.startsWith('+')) {
    text = text.substring(1);
  }
  var fraction = '';
  final decimal = RegExp(r'[٫.]([0-9]{1,2})$').firstMatch(text);
  if (decimal != null) {
    fraction = decimal.group(1)!;
    text = text.substring(0, decimal.start);
  }
  final value = int.tryParse(
    text.replaceAll(',', '').replaceAll('،', '').replaceAll('.', ''),
  );
  if (value == null) return null;
  final toman = unit == 'تومان' || unit == 'تومن';
  var result = toman ? value * 10 : value;
  if (fraction.isNotEmpty) {
    final scale = fraction.length == 1 ? 10 : 100;
    final fractionValue = int.parse(fraction);
    result += toman
        ? (fractionValue * 20 + scale) ~/ (scale * 2)
        : (fractionValue * 2 >= scale ? 1 : 0);
  }
  return negative ? -result : result;
}

/// Digit count of a money token's integer part.
int _digitCount(String token) => token.replaceAll(RegExp(r'[^0-9]'), '').length;

/// Plausible money (R-085): more than 12 digits is a card/account
/// number, never money; fewer than 4 digits needs a unit word
/// right after it (a bare count like «2 برابر» is not an amount).
bool _isPlausibleMoney(String token, String? unitAfter) {
  final digits = _digitCount(token);
  if (digits > 12) return false;
  return digits >= 4 || unitAfter != null;
}

/// Unit word immediately after a token within [line], if any.
/// Per-number unit beats a unit elsewhere on the line, so a Toman
/// fee line never flips a bare Rial balance tenfold (R-085).
String? _unitAfter(String line, int tokenEnd) {
  final end = tokenEnd + 12 < line.length ? tokenEnd + 12 : line.length;
  final after = line.substring(tokenEnd, end);
  final rialAt = after.indexOf('ریال');
  final tomanAt = after.indexOf('تومان');
  final tomenAt = after.indexOf('تومن');
  final toman = tomanAt < 0
      ? tomenAt
      : (tomenAt < 0 ? tomanAt : (tomanAt < tomenAt ? tomanAt : tomenAt));
  if (rialAt < 0) return toman < 0 ? null : 'تومان';
  if (toman < 0) return 'ریال';
  return rialAt < toman ? 'ریال' : 'تومان';
}

/// True when a token is an identifier or date fragment, not
/// money (R-085): right after حساب/کارت/شماره/پیگیری/مرجع/شناسه
/// with only spaces/colons between, or flanked by '/'/':' with
/// digits (1405/10/03, 14:32).
bool _isIdentifierToken(String line, RegExpMatch token) {
  if (token.start > 0 && token.end < line.length) {
    final before = line[token.start - 1];
    final after = line[token.end];
    if ((before == '/' || before == ':') &&
        token.start >= 2 &&
        RegExp(r'[0-9]').hasMatch(line[token.start - 2])) {
      return true;
    }
    if ((after == '/' || after == ':') &&
        token.end + 1 < line.length &&
        RegExp(r'[0-9]').hasMatch(line[token.end + 1])) {
      return true;
    }
  }
  final from = token.start - 16 < 0 ? 0 : token.start - 16;
  final window = line.substring(from, token.start);
  for (final word in const [
    'حساب',
    'کارت',
    'شماره',
    'پیگیری',
    'مرجع',
    'شناسه',
  ]) {
    final at = window.lastIndexOf(word);
    if (at >= 0) {
      final gap = window.substring(at + word.length);
      if (RegExp(r'^\s*$').hasMatch(gap)) return true;
      // «حساب: 1234567890» names the account, but «برداشت از
      // حساب: 200,000 تومان» states the amount after the colon:
      // a colon gap only marks an identifier when the token is a
      // bare long digit run with no thousand separator.
      if (RegExp(r'^[\s:：]*$').hasMatch(gap) &&
          !token.group(0)!.contains(',') &&
          _digitCount(token.group(0)!) >= 7) {
        return true;
      }
    }
  }
  return false;
}

String? _tailOf(String raw) {
  final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.length < 4) return null;
  return digits.substring(digits.length - 4);
}

bool _validDate(int? year, int month, int day, int? hour, int? minute) {
  if (month < 1 || month > 12 || day < 1 || day > 31) return false;
  if (year != null && (year < 1300 || year > 1500)) return false;
  if (hour != null && (hour < 0 || hour > 23)) return false;
  if (minute != null && (minute < 0 || minute > 59)) return false;
  return true;
}

/// Extracts the in-text Jalali date/time across the observed stamp
/// shapes: full `YYYY/MM/DD` (+ separate time line, Blu/Tejarat),
/// `YY/MM/DD-HH:MM` (Mellat), `Y/MM/DD-HH:MM` (Refah), and year-less
/// `MM/DD-HH:MM`, `M/DD-HH:MM`, `MMDD-HH:MM` (Refah/Sepah/Melli).
SmsDateTime? _parseDateTime(String text) {
  // Full date, slash or dot separated.
  var match = RegExp(r'\b(1[34][0-9]{2})[/.]([0-9]{1,2})[/.]([0-9]{1,2})\b')
      .firstMatch(text);
  if (match != null) {
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    final time = RegExp(r'\b([0-9]{1,2})[:.]([0-9]{2})\b')
        .firstMatch(text.replaceFirst(match.group(0)!, ' '));
    final hour = time == null ? null : int.parse(time.group(1)!);
    final minute = time == null ? null : int.parse(time.group(2)!);
    if (_validDate(year, month, day, hour, minute)) {
      return SmsDateTime(
        year: year,
        month: month,
        day: day,
        hour: hour,
        minute: minute,
      );
    }
  }
  // YY/MM/DD-HH:MM (Mellat) or Y/MM/DD-HH:MM (Refah).
  match = RegExp(
    r'\b([0-9]{1,2})/([0-9]{1,2})/([0-9]{1,2})-([0-9]{1,2}):([0-9]{2})\b',
  ).firstMatch(text);
  if (match != null) {
    final shortYear = int.parse(match.group(1)!);
    final year = 1400 + shortYear;
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    final hour = int.parse(match.group(4)!);
    final minute = int.parse(match.group(5)!);
    if (_validDate(year, month, day, hour, minute)) {
      return SmsDateTime(
        year: year,
        month: month,
        day: day,
        hour: hour,
        minute: minute,
      );
    }
  }
  // Year-less MM/DD-HH:MM or M/DD-HH:MM (Refah/Sepah).
  match = RegExp(r'\b([0-9]{1,2})/([0-9]{1,2})-([0-9]{1,2}):([0-9]{2})\b')
      .firstMatch(text);
  if (match != null) {
    final month = int.parse(match.group(1)!);
    final day = int.parse(match.group(2)!);
    final hour = int.parse(match.group(3)!);
    final minute = int.parse(match.group(4)!);
    if (_validDate(null, month, day, hour, minute)) {
      return SmsDateTime(month: month, day: day, hour: hour, minute: minute);
    }
  }
  // Year-less MMDD-HH:MM (Melli).
  match = RegExp(r'\b([0-9]{2})([0-9]{2})-([0-9]{1,2}):([0-9]{2})\b')
      .firstMatch(text);
  if (match != null) {
    final month = int.parse(match.group(1)!);
    final day = int.parse(match.group(2)!);
    final hour = int.parse(match.group(3)!);
    final minute = int.parse(match.group(4)!);
    if (_validDate(null, month, day, hour, minute)) {
      return SmsDateTime(month: month, day: day, hour: hour, minute: minute);
    }
  }
  return null;
}

const _creditWords = [
  'واریز',
  'بستانکار',
  'افزایش موجودی',
  'دریافت',
  'شارژ حساب',
  'سود واریزی',
  'برگشت وجه',
  'استرداد',
  'به حساب شما نشست',
  'افزوده شد',
  'اضافه شد',
  'نشست',
];
const _debitWords = [
  'برداشت',
  'خرید',
  'پرداخت',
  'بدهکار',
  'کسر',
  'انتقال',
  'کارت به کارت',
  'پایانه فروش',
  'خودپرداز',
  'قبض',
  'قسط',
  'اقساط',
  'از حساب شما پرید',
];

TxTypeHint _typeHint(String text) {
  if (text.contains('خرید اینترنتی') || text.contains('اینترنتی')) {
    return TxTypeHint.internetPurchase;
  }
  if (text.contains('پایانه فروش') || text.contains('خرید')) {
    return TxTypeHint.purchase;
  }
  if (text.contains('سود سهام') || text.contains('سهام عدالت')) {
    return TxTypeHint.dividend;
  }
  if (text.contains('حقوق')) return TxTypeHint.salary;
  if (text.contains('مستمری') || text.contains('بازنشستگی')) {
    return TxTypeHint.pension;
  }
  if (text.contains('انتقال') || text.contains('شتاب')) {
    return TxTypeHint.transfer;
  }
  if (text.contains('کارمزد')) return TxTypeHint.fee;
  if (text.contains('واریز')) return TxTypeHint.deposit;
  if (text.contains('برداشت')) return TxTypeHint.withdrawal;
  return TxTypeHint.unknown;
}

bool _isOtp(String text) =>
    text.contains('رمز پویا') ||
    text.contains('رمز یکبار مصرف') ||
    text.contains('رمز یک بار مصرف') ||
    text.contains('رمز یک\u200cبار مصرف') ||
    text.contains('رمز دوم') ||
    text.contains('کد تایید خرید') ||
    text.contains('کد تأیید خرید') ||
    text.contains('کد تایید') ||
    text.contains('کد تأیید') ||
    text.contains('کد فعالسازی') ||
    text.contains('کد فعال‌سازی') ||
    // «رمز: 123456» and glued «رمز123456» (R-085); «رمز کارت»
    // with no digits after it is not a code.
    RegExp(r'رمز[:：][\s\u200C]*[0-9]{4,}').hasMatch(text) ||
    RegExp(r'رمز[0-9]{4,}').hasMatch(text) ||
    (text.contains('کد') && text.contains('خرید از'));

bool _isNonTransaction(String text) {
  const markers = [
    'خوش آمدید',
    'خوشامد',
    'ورود به',
    'ورود شما',
    'جشنواره',
    'قرعه‌کشی',
    'قرعه کشی',
    'تبلیغ',
    'تخفیف',
    'http',
    'www.',
    // Card-delivery service messages (R-084, Blu): never a
    // transaction even when they carry numbers.
    'تحویل کارت',
    'کارت شما ارسال',
    'ارسال کارت',
    'کارت بانکی شما در راه',
    'پست پیشتاز',
    'جایزه',
    'دو برابر',
    'campaign',
  ];
  return markers.any(text.contains);
}

/// Bank-shaped score (R-081): structural signals that a message is
/// a bank SMS even when the bank/format is unknown.
int _bankLikeScore(
  String text, {
  required bool hasAmount,
  required bool hasBalance,
  required bool hasTail,
  required bool hasDate,
  required BankId bank,
}) {
  var score = 0;
  if (bank != BankId.unknown) score += 35;
  if (hasBalance) score += 25;
  if (hasAmount) score += 20;
  if (hasTail) score += 10;
  if (hasDate) score += 5;
  if (text.contains('حساب') || text.contains('کارت')) score += 5;
  if (_creditWords.any(text.contains) || _debitWords.any(text.contains)) {
    score += 10;
  }
  if (text.contains('ریال') || text.contains('تومان')) score += 5;
  return score > 100 ? 100 : score;
}

/// Parses one bank SMS. [sender] is the SMS sender ID when known;
/// identification prefers it over body brand text, so a bank-shaped
/// body from an unknown sender stays [BankId.unknown] unless a
/// brand line is present (spoofing caution, PRD section 7 — final
/// trust still requires sender approval in step 5.3).
ParsedSms parseBankSms(String body, {String? sender}) {
  try {
    return _parse(body, sender: sender);
  } catch (_) {
    // Defensive: the contract is "never throw" (review queue).
    return const ParsedSms(
      kind: SmsKind.unparsed,
      bank: BankId.unknown,
      confidence: ParseConfidence.low,
      issues: ['internal parse failure'],
    );
  }
}

ParsedSms _parse(String body, {String? sender}) {
  final text = normalizeSmsText(body).trim();
  if (text.isEmpty) {
    return const ParsedSms(
      kind: SmsKind.unparsed,
      bank: BankId.unknown,
      confidence: ParseConfidence.low,
      issues: ['empty message'],
    );
  }
  final issues = <String>[];
  var bank = identifyBank(sender: sender, body: text);
  final lines = text
      .split(RegExp(r'[\n\r]+'))
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toList();

  // OTP first: extract merchant + amount, discard the code (R-030).
  if (_isOtp(text)) {
    final merchantMatch = RegExp(r'خرید از\s*[:：]?\s*([^\n\r]+)')
        .firstMatch(text);
    var merchant = merchantMatch?.group(1)?.trim();
    if (merchant != null) {
      // Cut anything after the amount/code part of the line.
      merchant = merchant.split(RegExp(r'\s+(?:مبلغ|کد)')).first.trim();
      if (merchant.isEmpty) merchant = null;
    }
    final amountMatch = RegExp(r'مبلغ\s*[:：]?\s*([0-9][0-9,]*)\s*(ریال|تومان)?')
        .firstMatch(text);
    return ParsedSms(
      kind: SmsKind.otp,
      bank: bank,
      confidence: bank == BankId.unknown
          ? ParseConfidence.low
          : ParseConfidence.high,
      direction: TxDirection.debit,
      amountRial: amountMatch == null
          ? null
          : _toRial(amountMatch.group(1)!, amountMatch.group(2)),
      merchant: merchant,
      typeHint: TxTypeHint.purchase,
      issues: const ['otp code discarded'],
    );
  }

  // Balance, account tail, fee, channel, date: label-driven, shared
  // across templates.
  // Several balances: the last valid one is the newest statement
  // (R-085). Implausible tokens (card numbers, bare counts) are
  // skipped and scanning continues.
  int? balanceRial;
  for (final match in _balancePattern.allMatches(text)) {
    final token = match.group(1)!;
    final unit = match.group(3);
    if (!_isPlausibleMoney(token, unit)) {
      // «موجودی کارت <16-digit> مبلغ 9,500,000 ریال»: the card
      // number names the card; the balance follows مبلغ (R-085).
      final lineEnd = text.indexOf('\n', match.end);
      final rest = text.substring(
        match.end,
        lineEnd < 0 ? text.length : lineEnd,
      );
      final mablagh = RegExp(
        r'مبلغ\s*[:：]?\s*([0-9][0-9,،\.٫]*)\s*(ریال|تومان|تومن)?',
      ).firstMatch(rest);
      if (mablagh != null &&
          _isPlausibleMoney(mablagh.group(1)!, mablagh.group(2))) {
        balanceRial = _toRial(mablagh.group(1)!, mablagh.group(2));
      }
      continue;
    }
    var value = _toRial(token, unit);
    if (value == null) continue;
    if (match.group(2) == '-' && value > 0) value = -value;
    balanceRial = value;
  }
  final accountMatch = _accountPattern.firstMatch(text);
  final accountTail = accountMatch == null
      ? null
      : _tailOf(accountMatch.group(1)!);
  final feeMatch = _feePattern.firstMatch(text);
  final feeRial = feeMatch == null
      ? null
      : _toRial(feeMatch.group(1)!, feeMatch.group(2));
  final channelMatch = _channelPattern.firstMatch(text);
  final channel = channelMatch?.group(1)?.trim();
  final occurredAt = _parseDateTime(text);

  // Amount + direction: scan lines for a labeled/signed amount.
  // Balance lines are excluded so their numbers are never
  // mistaken for the movement. Fee lines are excluded on the
  // first pass (a fee inside a bigger movement must not steal
  // it) but allowed on a second pass, because a fee-only SMS
  // («کارمزد مبلغ … کسر شد») IS the movement (R-085).
  int? amountRial;
  int? signedAmount;
  TxDirection? direction;
  String? description;

  void scanLines({required bool allowFeeLines}) {
    for (final line in lines) {
      if (_balancePattern.hasMatch(line) && !line.contains('مبلغ')) {
        continue;
      }
      if (!allowFeeLines && line.startsWith('کارمزد')) continue;
      if (_accountPattern.hasMatch(line) &&
          !_creditWords.any(line.contains) &&
          !_debitWords.any(line.contains)) {
        continue;
      }
      final hasCredit = _creditWords.any(line.contains);
      final hasDebit = _debitWords.any(line.contains);
      // First plausible money token that is not an identifier or
      // date fragment (R-085).
      RegExpMatch? number;
      String? numberUnit;
      for (final m in _numberPattern.allMatches(line)) {
        final token = m.group(0)!;
        // A leading sign glued to a label («خرید-240,000») is the
        // movement sign; a bare date/time fragment is not money.
        if (_isIdentifierToken(line, m)) continue;
        final unit = _unitAfter(line, m.end);
        if (!_isPlausibleMoney(token, unit)) continue;
        // Balance token on a مبلغ line: skip the balance figure.
        final balanceAt = _balancePattern.firstMatch(line);
        if (balanceAt != null &&
            m.start >= balanceAt.start &&
            m.start < balanceAt.end) {
          continue;
        }
        number = m;
        numberUnit = unit;
        break;
      }
      if (number == null) {
        if (description == null &&
            line.length >= 3 &&
            !_brandKeywords.values.any((words) => words.any(line.contains)) &&
            !line.contains('از طریق') &&
            _parseDateTime(line) == null &&
            (line.contains('حقوق') ||
                line.contains('مستمری') ||
                line.contains('بازنشستگی') ||
                line.contains('سود'))) {
          description = line;
        }
        continue;
      }
      final signed =
          RegExp(r'(?:^|[\s:：])[+-][0-9]').hasMatch(line) ||
          RegExp(r'\([0-9][0-9,]*\)').hasMatch(line);
      if (!hasCredit && !hasDebit && !line.contains('مبلغ') && !signed) {
        continue;
      }
      if (amountRial != null) continue;
      // Per-number unit first; a unit elsewhere on the line only
      // as fallback, and bare amounts are Rial by convention.
      final unit =
          numberUnit ??
          (line.contains('تومان') && !line.contains('ریال') ? 'تومان' : null);
      final value = _toRial(number.group(0)!, unit);
      if (value == null || value == 0) continue;
      signedAmount = value;
      amountRial = value.abs();
      if (value < 0) {
        direction = TxDirection.debit;
      } else if (number.group(0)!.startsWith('+')) {
        direction = TxDirection.credit;
      } else if (hasCredit && !hasDebit) {
        direction = TxDirection.credit;
      } else if (hasDebit && !hasCredit) {
        direction = TxDirection.debit;
      } else if (hasCredit && hasDebit) {
        // Both sides named («از حساب شما کسر شد و به حساب مقصد
        // واریز شد»): the side naming YOUR account wins; failing
        // that, the signal nearest the amount decides (R-085).
        issues.add('both credit and debit words present');
        if (line.contains('از حساب شما کسر') ||
            line.contains('از حساب شما برداشت')) {
          direction = TxDirection.debit;
        } else if (line.contains('به حساب شما واریز') ||
            line.contains('به حساب شما افزوده') ||
            line.contains('انتقال به حساب شما')) {
          direction = TxDirection.credit;
        } else {
          final numberStart = number.start;
          final numberEnd = number.end;
          int nearestDistance(List<String> words) {
            var best = 1 << 30;
            for (final word in words) {
              var from = 0;
              while (true) {
                final at = line.indexOf(word, from);
                if (at < 0) break;
                from = at + word.length;
                final distance = at + word.length <= numberStart
                    ? numberStart - (at + word.length)
                    : (at >= numberEnd ? at - numberEnd : 0);
                if (distance < best) best = distance;
              }
            }
            return best;
          }

          direction =
              nearestDistance(_creditWords) <= nearestDistance(_debitWords)
              ? TxDirection.credit
              : TxDirection.debit;
        }
      }
    }
  }

  scanLines(allowFeeLines: false);
  if (amountRial == null) scanLines(allowFeeLines: true);

  // Amount on its own مبلغ line, direction stated on another
  // line (R-085): own-account phrases first, then whichever
  // side the message names at all.
  if (amountRial != null && direction == null) {
    if (text.contains('از حساب شما کسر') ||
        text.contains('از حساب شما برداشت')) {
      direction = TxDirection.debit;
    } else if (text.contains('به حساب شما واریز') ||
        text.contains('به حساب شما افزوده') ||
        text.contains('انتقال به حساب شما')) {
      direction = TxDirection.credit;
    } else {
      final hasCredit = _creditWords.any(text.contains);
      final hasDebit = _debitWords.any(text.contains);
      if (hasCredit && !hasDebit) direction = TxDirection.credit;
      if (hasDebit && !hasCredit) direction = TxDirection.debit;
    }
  }

  // Sign vs keyword conflict is worth flagging for reconciliation.
  if (signedAmount != null && signedAmount! < 0) {
    final keywordCredit = _creditWords.any(text.contains);
    final keywordDebit = _debitWords.any(text.contains);
    if (keywordCredit && !keywordDebit) {
      issues.add('negative amount with credit keyword');
    }
  }

  final hasMovement = amountRial != null && direction != null;
  final score = _bankLikeScore(
    text,
    hasAmount: amountRial != null,
    hasBalance: balanceRial != null,
    hasTail: accountTail != null,
    hasDate: occurredAt != null,
    bank: bank,
  );

  if (!hasMovement) {
    if (_isNonTransaction(text)) {
      return ParsedSms(
        kind: SmsKind.nonTransaction,
        bank: bank,
        confidence: bank == BankId.unknown
            ? ParseConfidence.low
            : ParseConfidence.high,
        bankLikeScore: score,
        balanceRial: balanceRial,
        accountTail: accountTail,
        occurredAt: occurredAt,
        issues: issues,
      );
    }
    return ParsedSms(
      kind: SmsKind.unparsed,
      bank: bank,
      confidence: ParseConfidence.low,
      bankLikeScore: score,
      balanceRial: balanceRial,
      accountTail: accountTail,
      occurredAt: occurredAt,
      issues: [
        ...issues,
        if (amountRial == null) 'no transaction amount found',
        if (amountRial != null && direction == null) 'amount without direction',
      ],
    );
  }

  // A promotion carrying numbers and a link must never become a
  // transaction (Appendix A.1): require a balance or a known bank.
  if (_isNonTransaction(text) && balanceRial == null) {
    return ParsedSms(
      kind: SmsKind.nonTransaction,
      bank: bank,
      confidence: ParseConfidence.medium,
      occurredAt: occurredAt,
      issues: [...issues, 'promotional markers without balance'],
    );
  }

  if (bank == BankId.unknown && score >= 45) {
    issues.add('bank-like message, bank not identified');
  }
  if (balanceRial == null) issues.add('no balance in message');
  if (occurredAt == null) issues.add('no in-text date/time');

  final confidence = bank != BankId.unknown
      ? (balanceRial != null && occurredAt != null
            ? ParseConfidence.high
            : ParseConfidence.medium)
      : (score >= 65 ? ParseConfidence.medium : ParseConfidence.low);

  return ParsedSms(
    kind: SmsKind.transaction,
    bank: bank,
    confidence: confidence,
    direction: direction,
    amountRial: amountRial,
    balanceRial: balanceRial,
    feeRial: feeRial,
    accountTail: accountTail,
    occurredAt: occurredAt,
    typeHint: _typeHint('$text ${description ?? ''}'),
    channel: channel,
    description: description,
    bankLikeScore: score,
    issues: issues,
  );
}
