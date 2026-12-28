// ignore_for_file: must_be_immutable

part of args;

final dateDays = List.generate(
  100,
  (index) => index < 10 ? '0$index' : '$index',
);
final dateHours = List.generate(
  24,
  (index) => index < 10 ? '0$index' : '$index',
).toList();
final dateMinutes = List.generate(
  60,
  (index) => index < 10 ? '0$index' : '$index',
).toList();
final dateSeconds = List.generate(
  60,
  (index) => index < 10 ? '0$index' : '$index',
).toList();

final dateTimeDelta = [dateDays, dateHours, dateMinutes, dateSeconds];
final dateTime = [dateHours, dateMinutes, dateSeconds];

String ensureTimeDeltaString(dynamic value) {
  if (value is String) {
    return value;
  }
  if (value is int || value is double) {
    final duration = Duration(seconds: value.toInt());
    final day0 = duration.inDays;
    final hour0 = duration.inHours.remainder(24);
    final minute0 = duration.inMinutes.remainder(60);
    final second = duration.inSeconds.remainder(60);

    final day = day0 < 10 ? '0$day0' : '$day0';
    final hour = hour0 < 10 ? '0$hour0' : '$hour0';
    final minute = minute0 < 10 ? '0$minute0' : '$minute0';
    final seconds = second < 10 ? '0$second' : '$second';
    return '$day $hour:$minute:$seconds';
  }
  return '00 00:00:00';
}

class DateTimePickerBase extends StatefulWidget {
  DateTimePickerBase({
    super.key,
    required this.value,
    required this.onChange,
    this.hoverStyle,
    this.notHoverStyle,
    this.displayText,
  });

  final String? displayText;
  String value = '';
  final TextStyle? hoverStyle;
  final TextStyle? notHoverStyle;
  void Function(String value) onChange = (value) {};

  @override
  State<StatefulWidget> createState() => DateTimePickerBaseState();
}

class DateTimePickerBaseState extends State<DateTimePickerBase> {
  bool _isHover = false;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return InkWell(
      onHover: (v) => setState(() => _isHover = v),
      borderRadius: BorderRadius.circular(12),
      onTap: () => showPicker(context, widget.value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.displayText == null) ...[
              Icon(Icons.schedule_rounded, size: 16, color: c.primary),
              const SizedBox(width: 7),
            ],
            Flexible(
              child: Text(
                widget.displayText ?? widget.value,
                style:
                    (_isHover ? widget.hoverStyle : widget.notHoverStyle) ??
                    TextStyle(
                      color: _isHover ? c.primary : c.onSurface,
                      fontSize: 13,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
              ),
            ),
            if (widget.displayText == null) ...[
              const SizedBox(width: 4),
              Icon(
                Icons.expand_more_rounded,
                size: 16,
                color: c.onSurfaceVariant,
              ),
            ],
          ],
        ),
      ),
    );
  }

  DefaultPickerStyle pickerTheme(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final locale = MaterialLocalizations.of(context);
    Widget action(String label, bool primary) => Container(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 5),
      decoration: BoxDecoration(
        color: primary ? c.primary : c.surface,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 14,
          color: primary ? c.onPrimary : c.onSurface,
        ),
      ),
    );
    return DefaultPickerStyle()
      ..headDecoration = BoxDecoration(
        color: c.surfaceContainerHighest,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      )
      ..backgroundColor = c.surface
      ..textColor = c.onSurface
      ..commitButton = action(locale.okButtonLabel, true)
      ..cancelButton = action(locale.cancelButtonLabel, false);
  }

  void showPicker(context, dynamic value) {
    final now = DateTime.now();
    final minDate = DateTime(now.year - 1, 1, 1);
    final maxDate = DateTime(now.year + 1, 12, 31, 23, 59, 59);
    Pickers.showDatePicker(
      context,
      mode: DateMode.YMDHMS,
      pickerStyle: pickerTheme(context),
      suffix: Suffix(
        years: I18n.year.tr,
        month: I18n.month.tr,
        days: I18n.day.tr,
        hours: I18n.hour.tr,
        minutes: I18n.minute.tr,
        seconds: I18n.seconds.tr,
      ),
      minDate: PDuration.parse(minDate),
      maxDate: PDuration.parse(maxDate),
      selectDate: _clampSelectedDate(value, minDate, maxDate),
      onConfirm: (p) => widget.onChange(_formatPickerValue(p)),
    );
  }

  PDuration _clampSelectedDate(
    dynamic value,
    DateTime minDate,
    DateTime maxDate,
  ) {
    final parsed = _parsePickerValue(value) ?? DateTime.now();
    final normalized = parsed.isBefore(minDate)
        ? minDate
        : parsed.isAfter(maxDate)
        ? maxDate
        : parsed;
    return PDuration.parse(normalized);
  }

  DateTime? _parsePickerValue(dynamic value) {
    if (value is! String) {
      return null;
    }
    final normalized = value.trim();
    if (normalized.isEmpty) {
      return null;
    }
    return DateTime.tryParse(normalized.replaceFirst(' ', 'T'));
  }

  String _formatPickerValue(PDuration value) {
    final year = value.year ?? 0;
    final month = _twoDigits(value.month);
    final day = _twoDigits(value.day);
    final hour = _twoDigits(value.hour);
    final minute = _twoDigits(value.minute);
    final second = _twoDigits(value.second);
    return '$year-$month-$day $hour:$minute:$second';
  }

  String _twoDigits(int? value) {
    final normalized = value ?? 0;
    return normalized < 10 ? '0$normalized' : '$normalized';
  }
}

class DateTimePicker extends DateTimePickerBase {
  DateTimePicker({
    super.displayText,
    super.key,
    required super.value,
    required super.onChange,
    super.hoverStyle,
    super.notHoverStyle,
  });

  @override
  State<StatefulWidget> createState() => DateTimePickerState();
}

class DateTimePickerState extends DateTimePickerBaseState {}
