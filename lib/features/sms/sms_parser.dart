// Pure-Dart parsing of Iranian bank SMS texts. No plugin imports, so
// every function here is fully unit-testable.
//
// Rules that matter for the ledger (R-032, R-037):
// - OTP and advertising messages must never create a transaction or an
//   account. [isOtpOrAd] identifies them, and the ledger refuses them.
// - Amounts and balances are in Toman, as integers, with no decimals.

const Map<String, String> _persianDigits = {
  '۰': '0',
  '۱': '1',
  '۲': '2',
  '۳': '3',
  '۴': '4',
  '۵': '5',
  '۶': '6',
  '۷': '7',
  '۸': '8',
  '۹': '9',
};

const Map<String, String> _arabicDigits = {
  '٠': '0',
  '١': '1',
  '٢': '2',
  '٣': '3',
  '٤': '4',
  '٥': '5',
  '٦': '6',
  '٧': '7',
  '٨': '8',
  '٩': '9',
};

/// Converts Persian digits (۰-۹) and Arabic digits (٠-٩) to Latin digits.
String toLatinDigits(String input) {
  final buffer = StringBuffer();
  for (var i = 0; i < input.length; i++) {
    buffer.write(
      _persianDigits[input[i]] ?? _arabicDigits[input[i]] ?? input[i],
    );
  }
  return buffer.toString();
}

/// True when the message explicitly states amounts in Rial (ریال) and
/// nowhere states Toman (تومان). Iranian bank messages use one unit per
/// message; the ledger stores Toman, so Rial-denominated values must be
/// divided by 10. When both unit words appear (ambiguous), the message
/// is treated as Toman and no conversion is applied — a wrong 10x
/// balance is worse than an unchanged value, and real statements do not
/// mix units.
bool isRialDenominated(String body) {
  final lower = body.toLowerCase();
  final hasRial = body.contains('ریال') || lower.contains('rial');
  final hasToman =
      body.contains('تومان') || body.contains('تومن') || lower.contains('toman');
  return hasRial && !hasToman;
}

/// Converts a raw parsed value to the Toman ledger unit. Rial values
/// are divided by 10 (integer floor division); Toman values pass
/// through unchanged.
int toToman(int value, {required bool rial}) {
  return rial ? value ~/ 10 : value;
}

/// Keywords that mark a message as a bank transaction message.
const List<String> transactionKeywords = [
  'مانده',
  'موجودی',
  'برداشت',
  'واریز',
  'مبلغ',
  'تراکنش',
];

bool _hasTransactionKeyword(String body) {
  return transactionKeywords.any(body.contains);
}

int? _parseNumberToken(String token) {
  final digits = token.replaceAll(RegExp(r'[\s,٬،]'), '');
  if (digits.isEmpty) {
    return null;
  }
  return int.tryParse(digits);
}

/// Amount and its distance in characters from [keyword], searching
/// after the keyword.
({int amount, int distance})? _amountAfterKeyword(
  String latin,
  String keyword,
) {
  final index = latin.indexOf(keyword);
  if (index < 0) {
    return null;
  }
  final start = index + keyword.length;
  final tail = latin.substring(start);
  final window = tail.length > 60 ? tail.substring(0, 60) : tail;
  for (final match in RegExp(r'[0-9][0-9\s,٬،]*').allMatches(window)) {
    final token = match.group(0)!;
    if (token.replaceAll(RegExp(r'\D'), '').length > 12) {
      continue;
    }
    final value = _parseNumberToken(token);
    if (value != null) {
      return (amount: value, distance: match.start);
    }
  }
  return null;
}

/// Amount and its distance in characters from [keyword], searching
/// before the keyword.
({int amount, int distance})? _amountBeforeKeyword(
  String latin,
  String keyword,
) {
  final index = latin.indexOf(keyword);
  if (index < 0) {
    return null;
  }
  final start = index - 60 < 0 ? 0 : index - 60;
  final head = latin.substring(start, index);
  final matches = RegExp(r'[0-9][0-9\s,٬،]*').allMatches(head).toList();
  for (final match in matches.reversed) {
    final token = match.group(0)!;
    if (token.replaceAll(RegExp(r'\D'), '').length > 12) {
      continue;
    }
    final value = _parseNumberToken(token);
    if (value != null) {
      return (amount: value, distance: head.length - match.end);
    }
  }
  return null;
}

/// The amount closest to [keyword], whether it follows the keyword
/// ("برداشت ۱۰۰٬۰۰۰ تومان") or precedes it ("۱۰۰٬۰۰۰ تومان برداشت شد").
int? _amountNearKeyword(String latin, String keyword) {
  final after = _amountAfterKeyword(latin, keyword);
  final before = _amountBeforeKeyword(latin, keyword);
  if (after == null) {
    return before?.amount;
  }
  if (before == null) {
    return after.amount;
  }
  return after.distance <= before.distance ? after.amount : before.amount;
}

/// Finds the stated balance after مانده or موجودی. Handles thousand
/// separators (commas, Persian/Arabic separators ٬ ،), spaces, and
/// Persian/Arabic digits. When several balances appear, the last one
/// wins, because it is the newest statement in the message.
int? parseBalance(String body) {
  final latin = toLatinDigits(body);
  final rial = isRialDenominated(latin);
  final matches = RegExp(
    r'(?:مانده|موجودی)[^0-9]{0,40}?([0-9][0-9\s,٬،]*)',
  ).allMatches(latin);
  int? result;
  for (final match in matches) {
    final value = _parseNumberToken(match.group(1)!);
    if (value != null) {
      result = toToman(value, rial: rial);
    }
  }
  return result;
}

/// A parsed transaction: a signed amount in Toman and whether the money
/// came in (deposit) or went out (withdrawal).
class ParsedTransaction {
  ParsedTransaction({required this.amount, required this.isDeposit});

  final int amount;
  final bool isDeposit;
}

/// Parses the transaction amount from a bank SMS. The amount after
/// برداشت is a withdrawal (negative), after واریز a deposit (positive),
/// and after مبلغ it takes its sign from برداشت / واریز elsewhere in
/// the text, defaulting to positive. Returns null when no amount
/// keyword is present.
ParsedTransaction? parseTransaction(String body) {
  final latin = toLatinDigits(body);
  final rial = isRialDenominated(latin);
  final hasWithdrawal = latin.contains('برداشت');
  final hasDeposit = latin.contains('واریز');

  // The amount usually follows the keyword; in messages such as
  // "حساب شما ۱۰۰٬۰۰۰ تومان برداشت شد" it precedes it.
  int? amount;
  bool isDeposit;
  if (hasWithdrawal) {
    amount = _amountNearKeyword(latin, 'برداشت');
    isDeposit = false;
  } else if (hasDeposit) {
    amount = _amountNearKeyword(latin, 'واریز');
    isDeposit = true;
  } else if (latin.contains('مبلغ')) {
    amount = _amountNearKeyword(latin, 'مبلغ');
    isDeposit = !hasWithdrawal;
  } else {
    return null;
  }
  if (amount == null) {
    return null;
  }
  final tomanAmount = toToman(amount, rial: rial);
  return ParsedTransaction(
    amount: isDeposit ? tomanAmount : -tomanAmount,
    isDeposit: isDeposit,
  );
}

/// Finds a card or account number in the body: a 16-digit card number
/// (digits may be separated by spaces or dashes), or a number of 8 or
/// more digits after حساب / شماره / کارت. Returns the digit string,
/// or null when no clue is found.
String? extractAccountClue(String body) {
  final latin = toLatinDigits(body);
  final card = RegExp(r'[0-9](?:[\s\-]?[0-9]){15}').firstMatch(latin);
  if (card != null) {
    final digits = card.group(0)!.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 16) {
      return digits;
    }
  }
  final keyed = RegExp(
    r'(?:حساب|شماره|کارت)[^0-9]{0,30}?([0-9][0-9\s\-]{7,})',
  ).firstMatch(latin);
  if (keyed != null) {
    final digits = keyed.group(1)!.replaceAll(RegExp(r'\D'), '');
    if (digits.length >= 8) {
      return digits;
    }
  }
  return null;
}

const List<String> _otpKeywords = [
  'کد',
  'رمز یکبار مصرف',
  'رمز یکبارمصرف',
  'رمز یک بار مصرف',
  'OTP',
  'otp',
  'verification code',
  'کد تایید',
  'کد فعالسازی',
];

const List<String> _adKeywords = [
  'تبلیغات',
  'تخفیف',
  'جشنواره',
  'قرعه‌کشی',
  'قرعه کشی',
  'فروش ویژه',
  'حراج',
];

/// Returns true when the body looks like a one-time code or an
/// advertisement/promo and carries no balance or transaction keyword.
/// Such messages must never create a transaction or an account.
bool isOtpOrAd(String body) {
  if (_hasTransactionKeyword(body)) {
    return false;
  }
  return _otpKeywords.any(body.contains) ||
      _adKeywords.any(body.contains);
}
