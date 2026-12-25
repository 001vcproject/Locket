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
  BankSenderPattern(BankId.sepah, ['sepah', 'سپه']),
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
  BankId.sepah: ['بانک سپه'],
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
    // Longest keyword first.
    final entries = _brandKeywords.entries.toList()
      ..sort((a, b) => b.value.first.length.compareTo(a.value.first.length));
    for (final entry in entries) {
      if (entry.value.any(normalizedBody.contains)) return entry.key;
    }
  }
  return BankId.unknown;
}

final _numberPattern = RegExp(r'[+-]?[0-9][0-9,\.]*');
final _balancePattern = RegExp(
  r'(?:موجودی(?:\s*(?:فعلی|نهایی|حساب(?:\s*شما)?|قابل\s*برداشت|پس\s*از\s*تراکنش))?|مانده(?:\s*(?:حساب|نهایی|قابل\s*برداشت))?|باقی\s*مانده)\s*[:：]?\s*([+-]?[0-9][0-9,\.]*)\s*(ریال|تومان)?',
);
final _accountPattern = RegExp(
  r'(?:حساب|کارت|شماره\s*حساب|شماره\s*کارت)\s*(?:به\s*شماره)?\s*[:：]?\s*([0-9*][0-9*\s\-]{2,}[0-9*])',
);
final _feePattern = RegExp(
  r'کارمزد\s*[:：]?\s*([0-9][0-9,\.]*)\s*(ریال|تومان)?',
);
final _channelPattern = RegExp(r'(?:از طریق|درگاه|کانال)\s*[:：]?\s*(.+)');

int? _toRial(String digits, String? unit) {
  final value = int.tryParse(digits.replaceAll(',', '').replaceAll('.', ''));
  if (value == null) return null;
  return unit == 'تومان' ? value * 10 : value;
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
  final balanceMatch = _balancePattern.firstMatch(text);
  final balanceRial = balanceMatch == null
      ? null
      : _toRial(balanceMatch.group(1)!, balanceMatch.group(2));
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
  // The balance and fee lines are excluded so their numbers are
  // never mistaken for the transaction amount.
  int? amountRial;
  int? signedAmount;
  TxDirection? direction;
  String? description;
  for (final line in lines) {
    if (_balancePattern.hasMatch(line) && !line.contains('مبلغ')) continue;
    if (line.startsWith('کارمزد')) continue;
    if (_accountPattern.hasMatch(line) &&
        !_creditWords.any(line.contains) &&
        !_debitWords.any(line.contains)) {
      continue;
    }
    final hasCredit = _creditWords.any(line.contains);
    final hasDebit = _debitWords.any(line.contains);
    final number = _numberPattern
        .allMatches(line)
        .where(
          (m) =>
              m.group(0)!.replaceAll(RegExp(r'[^0-9]'), '').length < 10 ||
              m.group(0)!.contains(','),
        )
        .firstOrNull;
    if (number == null) {
      // Free-text line that is not brand/date/channel: description
      // seed (Refah salary/pension lines, Appendix A.5).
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
    // Signed type lines (Melli dividend/transfer) carry direction
    // in the sign alone, with no credit/debit keyword.
    final signed =
        RegExp(r'(?:^|[\s:：])[+-][0-9]').hasMatch(line) ||
        RegExp(r'\([0-9][0-9,]*\)').hasMatch(line);
    if (!hasCredit && !hasDebit && !line.contains('مبلغ') && !signed) {
      continue;
    }
    if (amountRial != null) continue;
    final unit = line.contains('تومان')
        ? 'تومان'
        : (line.contains('ریال') ? 'ریال' : null);
    final value = _toRial(number.group(0)!, unit);
    if (value == null || value == 0) continue;
    signedAmount = value;
    amountRial = value.abs();
    if (value < 0) {
      direction = TxDirection.debit;
    } else if (line.contains('+')) {
      direction = TxDirection.credit;
    } else if (hasCredit && !hasDebit) {
      direction = TxDirection.credit;
    } else if (hasDebit && !hasCredit) {
      direction = TxDirection.debit;
    }
    if (hasCredit && hasDebit) {
      issues.add('both credit and debit words present');
    }
    // Keep scanning: a description line may follow the amount
    // (Refah, Appendix A.5). Later amount lines are ignored above.
  }

  // Sign vs keyword conflict is worth flagging for reconciliation.
  if (signedAmount != null && signedAmount < 0) {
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
