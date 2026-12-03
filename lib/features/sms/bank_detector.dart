import '../../core/utils/format.dart';
import 'sms_models.dart';
import 'sms_parser.dart';

/// One Iranian bank that the app can recognise in an SMS sender or body.
/// To add a bank, add one entry here with its English name, Persian name
/// and Latin/brand keywords; no other code changes are needed.
class BankEntry {
  const BankEntry({
    required this.englishName,
    required this.persianName,
    required this.keywords,
  });

  final String englishName;
  final String persianName;
  final List<String> keywords;
}

const List<BankEntry> iranianBanks = [
  BankEntry(
    englishName: 'Melli',
    persianName: 'ملی',
    keywords: ['melli', 'ملی', 'bankmelli'],
  ),
  BankEntry(
    englishName: 'Mellat',
    persianName: 'ملت',
    // 300033 is Mellat's SMS short code: the older Mellat format was
    // sent from it with no bank name in the body at all, so sender
    // matching is the only way to recognise those messages (R-062).
    keywords: ['mellat', 'ملت', 'bankmellat', '300033'],
  ),
  BankEntry(
    englishName: 'Saderat',
    persianName: 'صادرات',
    keywords: ['saderat', 'صادرات'],
  ),
  BankEntry(
    englishName: 'Tejarat',
    persianName: 'تجارت',
    keywords: ['tejarat', 'تجارت'],
  ),
  BankEntry(
    englishName: 'Sepah',
    persianName: 'سپه',
    keywords: ['sepah', 'سپه'],
  ),
  BankEntry(
    englishName: 'Pasargad',
    persianName: 'پاسارگاد',
    keywords: ['pasargad', 'پاسارگاد'],
  ),
  BankEntry(
    englishName: 'Parsian',
    persianName: 'پارسیان',
    keywords: ['parsian', 'پارسیان'],
  ),
  BankEntry(
    englishName: 'Saman',
    persianName: 'سامان',
    keywords: ['saman', 'سامان'],
  ),
  BankEntry(
    englishName: 'Dey',
    persianName: 'دی',
    keywords: ['dey', 'دی'],
  ),
  BankEntry(
    englishName: 'Keshavarzi',
    persianName: 'کشاورزی',
    keywords: ['keshavarzi', 'کشاورزی'],
  ),
  BankEntry(
    englishName: 'Maskan',
    persianName: 'مسکن',
    keywords: ['maskan', 'مسکن'],
  ),
  BankEntry(
    englishName: 'Refah',
    persianName: 'رفاه',
    keywords: ['refah', 'رفاه'],
  ),
  BankEntry(
    englishName: 'Sina',
    persianName: 'سینا',
    keywords: ['sina', 'سینا'],
  ),
  BankEntry(
    englishName: 'Shahr',
    persianName: 'شهر',
    keywords: ['shahr', 'شهر'],
  ),
  BankEntry(
    englishName: 'Gardeshgari',
    persianName: 'گردشگری',
    keywords: ['gardeshgari', 'گردشگری'],
  ),
  BankEntry(
    englishName: 'Ansar',
    persianName: 'انصار',
    keywords: ['ansar', 'انصار'],
  ),
  BankEntry(
    englishName: 'Eghtesad Novin',
    persianName: 'اقتصاد نوین',
    keywords: ['eghtesad novin', 'eghtesadnovin', 'اقتصاد نوین', 'enbank'],
  ),
  BankEntry(
    englishName: 'Karafarin',
    persianName: 'کارآفرین',
    keywords: ['karafarin', 'کارآفرین'],
  ),
  BankEntry(
    englishName: 'Middle East',
    persianName: 'خاورمیانه',
    keywords: ['middle east', 'middleeast', 'خاورمیانه'],
  ),
  BankEntry(
    englishName: 'Post Bank',
    persianName: 'پست بانک',
    keywords: ['post bank', 'postbank', 'پست بانک'],
  ),
  BankEntry(
    englishName: 'Iran Zamin',
    persianName: 'ایران زمین',
    keywords: ['iran zamin', 'iranzamin', 'ایران زمین'],
  ),
  BankEntry(
    englishName: 'Sarmaye',
    persianName: 'سرمایه',
    keywords: ['sarmaye', 'سرمایه'],
  ),
  BankEntry(
    englishName: 'Ghavamin',
    persianName: 'قوامین',
    keywords: ['ghavamin', 'قوامین'],
  ),
  BankEntry(
    englishName: 'Blu',
    persianName: 'بلو',
    // Blu (BluBank, Saman's digital bank) heads its messages with the
    // bare name "بلو" and never writes the word "بانک", and its
    // transaction messages carry no card or account number at all —
    // detection relies on the sender or the first-line header, and
    // routing relies on the single account for the sender (R-062).
    keywords: ['blu', 'بلو', 'blubank'],
  ),
];

bool _mentionsBank(String text, BankEntry bank, {bool isSender = false}) {
  final lower = text.toLowerCase();
  return bank.keywords.any((keyword) {
    // S-S4: a bare digit short code (Mellat '300033') matched as a
    // substring would let any sender containing those digits pose as
    // the bank. In sender text a digit-only keyword must equal the
    // whole sender; SMS sender identity is unauthenticated either
    // way, and the owner-confirmation gate remains the real defence.
    if (isSender && RegExp(r'^\d+$').hasMatch(keyword)) {
      return lower.trim() == keyword;
    }
    if (keyword.contains(RegExp(r'[a-z]'))) {
      return lower.contains(keyword.toLowerCase());
    }
    return text.contains(keyword);
  });
}

/// The display name of a bank for a saved account, for the locale.
/// In Persian mode the name is the Persian bank name with the word
/// "bank" in front, for example "بانک تجارت" for a stored "Tejarat";
/// in English mode the stored English name is shown. The stored name
/// is never changed — this is display only, and it never affects SMS
/// sender matching or parsing (R-060, D-038). A name that matches no
/// registry entry (a hand-edited name, or a name already in Persian)
/// is shown unchanged.
String bankDisplayName(String storedName, String locale) {
  final trimmed = storedName.trim();
  if (trimmed.isEmpty) {
    return trimmed;
  }
  if (isFaLocale(locale)) {
    for (final bank in iranianBanks) {
      if (bank.englishName.toLowerCase() == trimmed.toLowerCase()) {
        return 'بانک ${bank.persianName}';
      }
      if (bank.persianName == trimmed) {
        return 'بانک $trimmed';
      }
    }
    return trimmed;
  }
  for (final bank in iranianBanks) {
    if (bank.persianName == trimmed) {
      return bank.englishName;
    }
  }
  return trimmed;
}

/// True when the first line of the body is exactly the bank's name.
/// Some banks head their messages with the bare bank name and never
/// write the word "بانک" (Blu starts every message with "بلو"), so the
/// بانک-plus-name rule cannot see them. A bare-name first line is a
/// bank header, not a passing mention inside a sentence.
bool _isBankHeader(String body, BankEntry bank) {
  final firstLine = body
      .split('\n')
      .map((line) => line.trim())
      .firstWhere((line) => line.isNotEmpty, orElse: () => '');
  if (firstLine.isEmpty) {
    return false;
  }
  if (firstLine == bank.persianName) {
    return true;
  }
  return firstLine.toLowerCase() == bank.englishName.toLowerCase();
}

/// Detects the bank behind one SMS. A match needs a bank name or keyword
/// in the sender, or بانک plus a bank name in the body, or the bank's
/// name as the first line of the body (a bank header), AND a transaction
/// keyword (مانده، موجودی، برداشت، واریز، مبلغ، تراکنش) in the body.
/// Messages without a transaction keyword — OTP codes, ads — never
/// detect a bank. Returns null when no bank matches.
BankEntry? detectBank(String sender, String body) {
  if (!transactionKeywords.any(body.contains)) {
    return null;
  }
  for (final bank in iranianBanks) {
    if (_mentionsBank(sender, bank, isSender: true)) {
      return bank;
    }
    if (body.contains('بانک') && _mentionsBank(body, bank)) {
      return bank;
    }
    if (_isBankHeader(body, bank)) {
      return bank;
    }
  }
  return null;
}

/// One inbox sender that looks like a bank and needs the owner's
/// confirmation before the app monitors it (R-014).
class DetectedSender {
  DetectedSender({
    required this.sender,
    required this.bankName,
    required this.sampleBody,
    required this.sampleDateMillis,
    required this.messageCount,
  });

  final String sender;
  final String bankName;
  final String sampleBody;
  final int sampleDateMillis;
  final int messageCount;
}

/// Groups inbox messages by sender and builds the candidate senders:
/// senders whose messages detect a bank. OTP/ad-only senders are never
/// candidates. The newest message of each sender is the sample, and
/// candidates are sorted newest first.
List<DetectedSender> buildCandidates(List<SmsRecord> messages) {
  final bySender = <String, List<SmsRecord>>{};
  for (final message in messages) {
    bySender.putIfAbsent(message.sender, () => []).add(message);
  }
  final candidates = <DetectedSender>[];
  for (final entry in bySender.entries) {
    final group = List<SmsRecord>.of(entry.value)
      ..sort((a, b) => b.dateMillis.compareTo(a.dateMillis));
    if (group.every((m) => isOtpOrAd(m.body))) {
      continue;
    }
    BankEntry? bank;
    for (final message in group) {
      bank = detectBank(message.sender, message.body);
      if (bank != null) {
        break;
      }
    }
    if (bank == null) {
      continue;
    }
    candidates.add(
      DetectedSender(
        sender: entry.key,
        bankName: bank.englishName,
        sampleBody: group.first.body,
        sampleDateMillis: group.first.dateMillis,
        messageCount: group.length,
      ),
    );
  }
  candidates.sort((a, b) => b.sampleDateMillis.compareTo(a.sampleDateMillis));
  return candidates;
}
