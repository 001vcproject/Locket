// Jalali date picker sheet (R-117, D-142).
//
// A custom month-grid sheet built on `jalali_date`: the companion
// `jalali_calendar_picker` package (0.1.2) was too immature to
// depend on. Weeks start on Saturday, the grid shows one Jalali
// month, and tapping a day returns it. In English mode the
// platform Gregorian date picker is used instead (R-117: pickers
// in Persian mode are Jalali).
//
// Storage stays Gregorian: the sheet returns a [DateTime] at local
// midnight of the chosen day.

import 'package:material_ui/material_ui.dart';

import '../design_system/design_system.dart';
import '../l10n/app_strings.dart';
import '../utils/format.dart';
import '../utils/jalali.dart';

/// Shows a date picker and returns the chosen day, or null when the
/// sheet is dismissed without picking. [initialDate] defaults to
/// today; [firstDate] and [lastDate] bound the pickable range.
Future<DateTime?> showLocketDatePicker({
  required BuildContext context,
  required String locale,
  DateTime? initialDate,
  DateTime? firstDate,
  DateTime? lastDate,
}) {
  final initial = initialDate ?? DateTime.now();
  if (!isFaLocale(locale)) {
    return showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: firstDate ?? DateTime(1900),
      lastDate: lastDate ?? DateTime(2100),
    );
  }
  return showModalBottomSheet<DateTime>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _JalaliPickerSheet(
      initialDate: initial,
      locale: locale,
      firstDate: firstDate,
      lastDate: lastDate,
    ),
  );
}

class _JalaliPickerSheet extends StatefulWidget {
  const _JalaliPickerSheet({
    required this.initialDate,
    required this.locale,
    this.firstDate,
    this.lastDate,
  });

  final DateTime initialDate;
  final String locale;
  final DateTime? firstDate;
  final DateTime? lastDate;

  @override
  State<_JalaliPickerSheet> createState() => _JalaliPickerSheetState();
}

class _JalaliPickerSheetState extends State<_JalaliPickerSheet> {
  late PersianDate _shownMonth;
  late PersianDate _selected;

  @override
  void initState() {
    super.initState();
    _selected = toJalali(widget.initialDate);
    _shownMonth = PersianDate(_selected.year, _selected.month, 1);
  }

  bool _inRange(PersianDate day) {
    final first = widget.firstDate;
    final last = widget.lastDate;
    if (first != null && day < toJalali(first)) {
      return false;
    }
    if (last != null && day > toJalali(last)) {
      return false;
    }
    return true;
  }

  bool _canGoTo(PersianDate month) {
    final first = widget.firstDate;
    final last = widget.lastDate;
    if (first != null) {
      final firstMonth = toJalali(first);
      if (month.year < firstMonth.year ||
          (month.year == firstMonth.year &&
              month.month < firstMonth.month)) {
        return false;
      }
    }
    if (last != null) {
      final lastMonth = toJalali(last);
      if (month.year > lastMonth.year ||
          (month.year == lastMonth.year && month.month > lastMonth.month)) {
        return false;
      }
    }
    return true;
  }

  void _shiftMonth(int delta) {
    final next = _shownMonth.addMonths(delta);
    if (!_canGoTo(PersianDate(next.year, next.month, 1))) {
      return;
    }
    setState(() {
      _shownMonth = PersianDate(next.year, next.month, 1);
    });
  }

  void _goToday() {
    final today = PersianDate.now();
    setState(() {
      _shownMonth = PersianDate(today.year, today.month, 1);
      _selected = today;
    });
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final scheme = LocketTheme.colorsOf(context);
    final today = PersianDate.now();
    final firstDay = _shownMonth.firstDayOfMonth;
    // Saturday-first grid: the first row has weekdayPersian - 1
    // empty cells before day 1 (PersianDate.weekdayPersian is 1
    // for Saturday).
    final leadingBlanks = firstDay.weekdayPersian - 1;
    final daysInMonth = _shownMonth.monthLength;
    final title =
        '${jalaliMonthName(_shownMonth.month)} '
        '${toPersianDigits(_shownMonth.year.toString())}';
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(LocketSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_right),
                  tooltip: AppStrings.t('previousMonth', locale),
                  onPressed: () => _shiftMonth(-1),
                ),
                Expanded(
                  child: Text(
                    title,
                    style: LocketTypography.titleMedium,
                    textAlign: TextAlign.center,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_left),
                  tooltip: AppStrings.t('nextMonth', locale),
                  onPressed: () => _shiftMonth(1),
                ),
                LocketTextButton(
                  label: AppStrings.t('today', locale),
                  onPressed: _goToday,
                ),
              ],
            ),
            const SizedBox(height: LocketSpacing.sm),
            // Weekday headers, Saturday first.
            Row(
              children: jalaliWeekdayShortNames
                  .map(
                    (name) => Expanded(
                      child: Text(
                        name,
                        style: LocketTypography.labelMedium.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: LocketSpacing.xs),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate:
                  const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
              ),
              itemCount: leadingBlanks + daysInMonth,
              itemBuilder: (context, index) {
                if (index < leadingBlanks) {
                  return const SizedBox.shrink();
                }
                final day = index - leadingBlanks + 1;
                final date = PersianDate(
                  _shownMonth.year,
                  _shownMonth.month,
                  day,
                );
                final isSelected = date == _selected;
                final isToday = date == today;
                final enabled = _inRange(date);
                final colors = LocketTheme.colorsOf(context);
                final dayText = Text(
                  toPersianDigits(day.toString()),
                  style: LocketTypography.bodyMedium.copyWith(
                    color: isSelected
                        // D-156: the selected day is the accent fill
                        // with its on-colour — a selected state, not
                        // a primary action.
                        ? colors.onAccent
                        : enabled
                            ? colors.onSurface
                            : colors.onSurfaceVariant,
                    fontWeight:
                        isSelected ? FontWeight.w700 : FontWeight.w400,
                  ),
                );
                return Center(
                  child: InkWell(
                    onTap: enabled
                        ? () => Navigator.of(context).pop(fromJalali(date))
                        : null,
                    customBorder: const CircleBorder(),
                    child: Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isSelected ? colors.primaryText : null,
                        border: !isSelected && isToday
                            ? Border.all(color: colors.primaryText)
                            : null,
                      ),
                      child: dayText,
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: LocketSpacing.sm),
          ],
        ),
      ),
    );
  }
}
