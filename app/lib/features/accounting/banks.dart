import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';

/// Iranian bank registry (step 5.6, R-052): every bank (and digital
/// branch) with its Persian name, brand colour token and a logo
/// mark drawn in code. No scraped logo assets are bundled, so
/// there is no third-party artwork in the repo; the mark is a
/// geometric motif plus the bank's initial on the brand colour,
/// which reads as the bank at card size and works fully offline.
/// Ids for the six parsed banks match the SMS parser's BankId
/// names; the rest are ready for parser/sender mapping as those
/// banks are approved. Unknown ids fall back to a neutral entry
/// instead of crashing the accounts screen.
enum BankMotif { arc, diamond, bars, rings, triangle, wave }

class BankInfo {
  const BankInfo({
    required this.id,
    required this.name,
    required this.shortName,
    required this.color,
    required this.motif,
  });

  final String id;

  /// Full Persian display name, e.g. بانک ملی ایران.
  final String name;

  /// Short name for card headers, e.g. ملی.
  final String shortName;
  final Color color;
  final BankMotif motif;

  String get monogram => shortName.characters.first;
}

const bankRegistry = <String, BankInfo>{
  'blu': BankInfo(
    id: 'blu',
    name: 'بلوبانک',
    shortName: 'بلو',
    color: LocketColors.bankBlu,
    motif: BankMotif.wave,
  ),
  'melli': BankInfo(
    id: 'melli',
    name: 'بانک ملی ایران',
    shortName: 'ملی',
    color: LocketColors.bankMelli,
    motif: BankMotif.arc,
  ),
  'tejarat': BankInfo(
    id: 'tejarat',
    name: 'بانک تجارت',
    shortName: 'تجارت',
    color: LocketColors.bankTejarat,
    motif: BankMotif.bars,
  ),
  'sepah': BankInfo(
    id: 'sepah',
    name: 'بانک سپه',
    shortName: 'سپه',
    color: LocketColors.bankSepah,
    motif: BankMotif.diamond,
  ),
  'refah': BankInfo(
    id: 'refah',
    name: 'بانک رفاه کارگران',
    shortName: 'رفاه',
    color: LocketColors.bankRefah,
    motif: BankMotif.rings,
  ),
  'mellat': BankInfo(
    id: 'mellat',
    name: 'بانک ملت',
    shortName: 'ملت',
    color: LocketColors.bankMellat,
    motif: BankMotif.triangle,
  ),
  'dima': BankInfo(
    id: 'dima',
    name: 'دیما (بانک ملت)',
    shortName: 'دیما',
    color: LocketColors.bankDima,
    motif: BankMotif.wave,
  ),
  'saderat': BankInfo(
    id: 'saderat',
    name: 'بانک صادرات ایران',
    shortName: 'صادرات',
    color: LocketColors.bankSaderat,
    motif: BankMotif.arc,
  ),
  'parsian': BankInfo(
    id: 'parsian',
    name: 'بانک پارسیان',
    shortName: 'پارسیان',
    color: LocketColors.bankParsian,
    motif: BankMotif.diamond,
  ),
  'pasargad': BankInfo(
    id: 'pasargad',
    name: 'بانک پاسارگاد',
    shortName: 'پاسارگاد',
    color: LocketColors.bankPasargad,
    motif: BankMotif.bars,
  ),
  'saman': BankInfo(
    id: 'saman',
    name: 'بانک سامان',
    shortName: 'سامان',
    color: LocketColors.bankSaman,
    motif: BankMotif.rings,
  ),
  'eghtesad_novin': BankInfo(
    id: 'eghtesad_novin',
    name: 'بانک اقتصاد نوین',
    shortName: 'اقتصاد نوین',
    color: LocketColors.bankEghtesadNovin,
    motif: BankMotif.triangle,
  ),
  'karafarin': BankInfo(
    id: 'karafarin',
    name: 'بانک کارآفرین',
    shortName: 'کارآفرین',
    color: LocketColors.bankKarafarin,
    motif: BankMotif.arc,
  ),
  'sina': BankInfo(
    id: 'sina',
    name: 'بانک سینا',
    shortName: 'سینا',
    color: LocketColors.bankSina,
    motif: BankMotif.wave,
  ),
  'shahr': BankInfo(
    id: 'shahr',
    name: 'بانک شهر',
    shortName: 'شهر',
    color: LocketColors.bankShahr,
    motif: BankMotif.bars,
  ),
  'ayandeh': BankInfo(
    id: 'ayandeh',
    name: 'بانک آینده',
    shortName: 'آینده',
    color: LocketColors.bankAyandeh,
    motif: BankMotif.diamond,
  ),
  'dey': BankInfo(
    id: 'dey',
    name: 'بانک دی',
    shortName: 'دی',
    color: LocketColors.bankDey,
    motif: BankMotif.rings,
  ),
  'gardeshgari': BankInfo(
    id: 'gardeshgari',
    name: 'بانک گردشگری',
    shortName: 'گردشگری',
    color: LocketColors.bankGardeshgari,
    motif: BankMotif.wave,
  ),
  'iranzamin': BankInfo(
    id: 'iranzamin',
    name: 'بانک ایران‌زمین',
    shortName: 'ایران‌زمین',
    color: LocketColors.bankIranZamin,
    motif: BankMotif.arc,
  ),
  'sarmayeh': BankInfo(
    id: 'sarmayeh',
    name: 'بانک سرمایه',
    shortName: 'سرمایه',
    color: LocketColors.bankSarmayeh,
    motif: BankMotif.bars,
  ),
  'maskan': BankInfo(
    id: 'maskan',
    name: 'بانک مسکن',
    shortName: 'مسکن',
    color: LocketColors.bankMaskan,
    motif: BankMotif.triangle,
  ),
  'keshavarzi': BankInfo(
    id: 'keshavarzi',
    name: 'بانک کشاورزی',
    shortName: 'کشاورزی',
    color: LocketColors.bankKeshavarzi,
    motif: BankMotif.wave,
  ),
  'sanat_madan': BankInfo(
    id: 'sanat_madan',
    name: 'بانک صنعت و معدن',
    shortName: 'صنعت و معدن',
    color: LocketColors.bankSanatMadan,
    motif: BankMotif.diamond,
  ),
  'tosee_saderat': BankInfo(
    id: 'tosee_saderat',
    name: 'بانک توسعه صادرات',
    shortName: 'توسعه صادرات',
    color: LocketColors.bankToseeSaderat,
    motif: BankMotif.arc,
  ),
  'post': BankInfo(
    id: 'post',
    name: 'پست‌بانک ایران',
    shortName: 'پست‌بانک',
    color: LocketColors.bankPost,
    motif: BankMotif.rings,
  ),
  'mehr_iran': BankInfo(
    id: 'mehr_iran',
    name: 'بانک قرض‌الحسنه مهر ایران',
    shortName: 'مهر ایران',
    color: LocketColors.bankMehrIran,
    motif: BankMotif.rings,
  ),
  'resalat': BankInfo(
    id: 'resalat',
    name: 'بانک قرض‌الحسنه رسالت',
    shortName: 'رسالت',
    color: LocketColors.bankResalat,
    motif: BankMotif.arc,
  ),
  'tosee_taavon': BankInfo(
    id: 'tosee_taavon',
    name: 'بانک توسعه تعاون',
    shortName: 'توسعه تعاون',
    color: LocketColors.bankToseeTaavon,
    motif: BankMotif.bars,
  ),
  'khavarmianeh': BankInfo(
    id: 'khavarmianeh',
    name: 'بانک خاورمیانه',
    shortName: 'خاورمیانه',
    color: LocketColors.bankKhavarMianeh,
    motif: BankMotif.diamond,
  ),
  'bankino': BankInfo(
    id: 'bankino',
    name: 'بانکینو (بانک خاورمیانه)',
    shortName: 'بانکینو',
    color: LocketColors.bankBankino,
    motif: BankMotif.wave,
  ),
  'wepod': BankInfo(
    id: 'wepod',
    name: 'ویپاد (بانک پاسارگاد)',
    shortName: 'ویپاد',
    color: LocketColors.bankWepod,
    motif: BankMotif.wave,
  ),
};

const unknownBank = BankInfo(
  id: 'unknown',
  name: 'بانک نامشخص',
  shortName: 'بانک',
  color: LocketColors.bankUnknown,
  motif: BankMotif.rings,
);

/// Radiant bank-card gradient (R-088): brand colour stays vivid
/// like the prototype instead of the old uniform dark wash; the
/// shade deepens only as much as white small text needs for
/// 4.5:1 contrast (bright banks like Post darken more).
List<Color> bankCardGradient(Color brand) {
  double contrastWithWhite(Color c) {
    final l = c.computeLuminance();
    return 1.05 / (l + 0.05);
  }

  var t = 0.0;
  while (t < 0.65 &&
      contrastWithWhite(Color.lerp(brand, LocketColors.cardShade, t)!) < 5.3) {
    t += 0.05;
  }
  final start = Color.lerp(brand, LocketColors.cardShade, t)!;
  final mid = Color.lerp(brand, LocketColors.cardShade, t + 0.14)!;
  final dark = Color.lerp(brand, LocketColors.cardShade, t + 0.28)!;
  return [start, mid, dark];
}

BankInfo bankInfoOf(String bankId) => bankRegistry[bankId] ?? unknownBank;

/// Bundled bank logo mark: brand-colour rounded square, geometric
/// motif and the bank initial, all drawn in code (R-052). On a
/// coloured bank card it renders as a glass tile instead.
class BankLogoMark extends StatelessWidget {
  const BankLogoMark(this.bank, {super.key, this.size = 48, this.onColor});

  final BankInfo bank;
  final double size;

  /// Glass variant for the expanded coloured card.
  final bool? onColor;

  @override
  Widget build(BuildContext context) {
    final glass = onColor ?? false;
    // Step 10.2: darkened start too -- white monogram on the
    // pure brand colour measured as low as 1.97:1 (Post Bank).
    final grad = bankCardGradient(bank.color);
    return Semantics(
      label: 'نشان ${bank.name}',
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: glass
              ? null
              : LinearGradient(
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: grad,
                ),
          color: glass ? LocketColors.onColor.withValues(alpha: 0.22) : null,
          borderRadius: BorderRadius.circular(size * 0.31),
          border: glass
              ? Border.all(color: LocketColors.onColor.withValues(alpha: 0.35))
              : null,
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _MotifPainter(
                  bank.motif,
                  LocketColors.onColor.withValues(alpha: glass ? 0.5 : 0.35),
                ),
              ),
            ),
            Center(
              child: Text(
                bank.monogram,
                style: TextStyle(
                  color: LocketColors.onColor,
                  fontSize: size * 0.4,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MotifPainter extends CustomPainter {
  const _MotifPainter(this.motif, this.color);
  final BankMotif motif;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.045
      ..strokeCap = StrokeCap.round;
    final w = size.width, h = size.height;
    switch (motif) {
      case BankMotif.arc:
        canvas.drawArc(
          Rect.fromLTWH(w * 0.12, h * 0.18, w * 0.76, h * 0.76),
          3.6,
          4.2,
          false,
          paint,
        );
      case BankMotif.diamond:
        final path = Path()
          ..moveTo(w * 0.5, h * 0.1)
          ..lineTo(w * 0.9, h * 0.5)
          ..lineTo(w * 0.5, h * 0.9)
          ..lineTo(w * 0.1, h * 0.5)
          ..close();
        canvas.drawPath(path, paint);
      case BankMotif.bars:
        for (var i = 0; i < 3; i++) {
          final x = w * (0.28 + i * 0.22);
          canvas.drawLine(
            Offset(x, h * (0.72 - i * 0.18)),
            Offset(x, h * 0.84),
            paint,
          );
        }
      case BankMotif.rings:
        canvas.drawCircle(Offset(w * 0.38, h * 0.5), w * 0.24, paint);
        canvas.drawCircle(Offset(w * 0.64, h * 0.5), w * 0.24, paint);
      case BankMotif.triangle:
        final path = Path()
          ..moveTo(w * 0.5, h * 0.12)
          ..lineTo(w * 0.88, h * 0.84)
          ..lineTo(w * 0.12, h * 0.84)
          ..close();
        canvas.drawPath(path, paint);
      case BankMotif.wave:
        final path = Path()..moveTo(w * 0.08, h * 0.68);
        path.quadraticBezierTo(w * 0.3, h * 0.42, w * 0.5, h * 0.68);
        path.quadraticBezierTo(w * 0.7, h * 0.94, w * 0.92, h * 0.68);
        canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_MotifPainter old) =>
      old.motif != motif || old.color != color;
}
