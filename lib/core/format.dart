import 'package:intl/intl.dart';

import 'i18n.dart';
import 'models.dart';

String pad2(int n) => n.toString().padLeft(2, '0');

/// 1234567 -> "1.234.567" (grouped the way the current language does).
String formatNumber(num n) => NumberFormat.decimalPattern(i18n.locale).format(n);

String formatVnd(num amount) {
  final n = NumberFormat.decimalPattern(i18n.locale).format(amount.round());
  return i18n.lang == 'vi' ? '$n ₫' : '₫$n';
}

String _weekday(DateTime d) => DateFormat.E(i18n.locale).format(d);
String hhmm(DateTime d) => '${pad2(d.hour)}:${pad2(d.minute)}';

String formatDate(DateTime d) => i18n.lang == 'vi' ? '${pad2(d.day)}/${pad2(d.month)}/${d.year}' : DateFormat.yMd(i18n.locale).format(d);

/// "20:00 Th 7, 07/11/2026"
String formatDateTime(DateTime d) => '${hhmm(d)} ${_weekday(d)}, ${formatDate(d)}';

bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

String formatDateTimeRange(DateTime start, DateTime end) =>
    sameDay(start, end) ? '${hhmm(start)} – ${hhmm(end)} ${_weekday(start)}, ${formatDate(start)}' : '${formatDateTime(start)} – ${formatDateTime(end)}';

String weekdayShort(DateTime d) => _weekday(d);
String monthShort(DateTime d) => i18n.lang == 'vi' ? 'Thg ${d.month}' : DateFormat.MMM(i18n.locale).format(d);
String longDate(DateTime d) => DateFormat.yMMMMEEEEd(i18n.locale).format(d);

/// "2026-11-07"
String ymd(DateTime d) => '${d.year}-${pad2(d.month)}-${pad2(d.day)}';

/// "2026-11-07" -> "07/11/2026"
String ymdLabel(String v) => v.length < 10 ? v : '${v.substring(8, 10)}/${v.substring(5, 7)}/${v.substring(0, 4)}';

String iso(DateTime d) => d.toUtc().toIso8601String();

/// Only events that haven't ended; rounded down to 5 minutes so the server can cache the search.
String notEndedFrom() {
  const step = 5 * 60000;
  return iso(DateTime.fromMillisecondsSinceEpoch(DateTime.now().millisecondsSinceEpoch ~/ step * step));
}

/// "Hạng A · Ghế C12" for a seat, the ticket type's name otherwise.
String orderItemLabel(OrderItem item, EventItem? event, SeatMapLayout? layout) {
  if (item.seatId != null) {
    for (final z in layout?.zones ?? const <LayoutZone>[]) {
      for (final s in z.seats) {
        if (s.id == item.seatId) return tr('{{name}} · Ghế {{row}}{{number}}', {'name': z.name, 'row': s.row, 'number': s.number});
      }
    }
    return tr('Ghế ngồi');
  }
  return event?.tier(item.ticketTypeId)?.name ?? tr('Vé');
}

String venueLine(EventItem e) =>
    e.isOnline ? tr('Sự kiện trực tuyến · {{venueName}}', {'venueName': e.venueName}) : '${e.venueName} · ${e.venueAddress}';

String initialOf(String name) => name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
