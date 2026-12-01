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
    keywords: ['mellat', 'ملت'],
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
];

bool _mentionsBank(String text, BankEntry bank) {
  final lower = text.toLowerCase();
  return bank.keywords.any((keyword) {
    if (keyword.contains(RegExp(r'[a-z]'))) {
      return lower.contains(keyword.toLowerCase());
    }
    return text.contains(keyword);
  });
}

/// Detects the bank behind one SMS. A match needs a bank name or keyword
/// in the sender, or بانک plus a bank name in the body, AND a transaction
/// keyword (مانده، موجودی، برداشت، واریز، مبلغ، تراکنش) in the body.
/// Messages without a transaction keyword — OTP codes, ads — never
/// detect a bank. Returns null when no bank matches.
BankEntry? detectBank(String sender, String body) {
  if (!transactionKeywords.any(body.contains)) {
    return null;
  }
  for (final bank in iranianBanks) {
    if (_mentionsBank(sender, bank)) {
      return bank;
    }
    if (body.contains('بانک') && _mentionsBank(body, bank)) {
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
