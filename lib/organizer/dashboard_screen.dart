import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/api_client.dart';
import '../core/apis.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../core/query.dart';
import '../core/theme.dart';
import '../customer/common.dart';
import '../widgets/ui.dart';

/// The organizer channel's header: logo, notifications.
AppBar organizerAppBar(BuildContext context, String title, {List<Widget> actions = const []}) =>
    AppBar(title: Text(title), actions: [...actions, const NotificationBell(), const SizedBox(width: 4)]);

enum _Mode { all, year, month, day }

/// What the chart covers: the time range, how it is cut, and every cut's key so empty ones show as zero.
class _Period {
  final DateTime? from, to;

  /// hour / day / month
  final String bucket;
  final List<String>? keys;
  _Period(this.bucket, {this.from, this.to, this.keys});

  factory _Period.of(_Mode mode, int year, DateTime month, DateTime dayFrom, DateTime dayTo) {
    switch (mode) {
      case _Mode.all:
        return _Period('month');
      case _Mode.year:
        return _Period('month', from: DateTime(year), to: DateTime(year + 1), keys: [for (var m = 1; m <= 12; m++) '$year-${pad2(m)}']);
      case _Mode.month:
        final days = DateTime(month.year, month.month + 1, 0).day;
        return _Period('day',
            from: month,
            to: DateTime(month.year, month.month + 1),
            keys: [for (var d = 1; d <= days; d++) ymd(DateTime(month.year, month.month, d))]);
      case _Mode.day:
        // Both ends inclusive. One day: by hour; up to about two months: by day; longer: by month.
        final to = DateTime(dayTo.year, dayTo.month, dayTo.day + 1);
        final count = (to.difference(dayFrom).inHours / 24).round();
        if (count <= 1) return _Period('hour', from: dayFrom, to: to, keys: [for (var h = 0; h < 24; h++) '${ymd(dayFrom)}T${pad2(h)}']);
        if (count <= 62) {
          return _Period('day', from: dayFrom, to: to, keys: [for (var i = 0; i < count; i++) ymd(DateTime(dayFrom.year, dayFrom.month, dayFrom.day + i))]);
        }
        return _Period('month', from: dayFrom, to: to, keys: monthsBetween(ymd(dayFrom).substring(0, 7), ymd(dayTo).substring(0, 7)));
    }
  }

  static List<String> monthsBetween(String first, String last) {
    final out = <String>[];
    var d = DateTime.parse('$first-01');
    while (ymd(d).substring(0, 7).compareTo(last) <= 0) {
      out.add(ymd(d).substring(0, 7));
      d = DateTime(d.year, d.month + 1);
    }
    return out;
  }

  String keyOf(String raw) {
    final n = switch (bucket) { 'month' => 7, 'day' => 10, _ => 13 };
    return raw.length < n ? raw : raw.substring(0, n);
  }

  String label(String key, {bool short = false}) => switch (bucket) {
        'month' => short ? 'T${int.parse(key.substring(5, 7))}' : 'Tháng ${int.parse(key.substring(5, 7))}/${key.substring(0, 4)}',
        'day' => short ? '${int.parse(key.substring(8, 10))}' : ymdLabel(key),
        _ => short ? '${key.substring(11, 13)}h' : '${key.substring(11, 13)}:00 ${key.substring(8, 10)}/${key.substring(5, 7)}',
      };

  String get unit => switch (bucket) { 'month' => 'tháng', 'day' => 'ngày', _ => 'giờ' };
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> with QueryMixin {
  static final _today = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
  String _eventId = '';
  _Mode _mode = _Mode.month;
  int _year = _today.year;
  DateTime _month = DateTime(_today.year, _today.month);
  DateTime _from = DateTime(_today.year, _today.month, _today.day - 6);
  DateTime _to = _today;
  bool _tickets = true;
  OrganizerStats? _shown;

  @override
  Widget build(BuildContext context) {
    final eventsQuery = query('events/mine', () => eventsApi.myEvents());
    final events = eventsQuery.data?.data ?? const <EventItem>[];
    final period = _Period.of(_mode, _year, _month, _from, _to);
    final rangeKey = switch (_mode) {
      _Mode.all => 'all',
      _Mode.year => '$_year',
      _Mode.month => ymd(_month),
      _Mode.day => '${ymd(_from)}_${ymd(_to)}',
    };
    final statsQuery = query(
      'stats/$_eventId/${_mode.name}/$rangeKey',
      () => bookingApi.organizerStats({
        'eventId': _eventId.isEmpty ? null : _eventId,
        'from': period.from == null ? null : iso(period.from!),
        'to': period.to == null ? null : iso(period.to!),
        'bucket': period.bucket,
      }),
    );
    if (statsQuery.data != null) _shown = statsQuery.data; // the last figures stay while the next load
    final stats = _shown;
    final now = DateTime.now();
    final upcoming = events.where((e) => e.status == 'PUBLISHED' && e.end.isAfter(now)).toList()..sort((a, b) => a.start.compareTo(b.start));

    return Scaffold(
      appBar: organizerAppBar(context, 'Thống kê'),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: C.brand500,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Tạo sự kiện'),
        onPressed: () => context.push('/organization/events/new'),
      ),
      body: PageList(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        onRefresh: () async {
          queries.invalidate('events');
          await statsQuery.refetch();
        },
        children: [
          _filters(events),
          14.h,
          if (stats == null)
            statsQuery.isError ? LoadError(message: errorText(statsQuery.error), onRetry: statsQuery.refetch) : const Loading()
          else ...[
            _cards(stats),
            14.h,
            AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Xu hướng theo ${period.unit}', style: const TextStyle(fontWeight: FontWeight.w700, color: C.ink700)),
                10.h,
                Segmented<bool>(value: _tickets, options: const [(false, 'Giao dịch'), (true, 'Vé bán')], onChanged: (v) => setState(() => _tickets = v)),
                10.h,
                _TrendChart(key: ValueKey('$_eventId$rangeKey$_tickets'), stats: stats, period: period, tickets: _tickets),
              ]),
            ),
            14.h,
            _eventId.isEmpty
                ? _byEvent(stats, events)
                : _TicketTypes(stats: stats, eventId: _eventId),
          ],
          14.h,
          if (eventsQuery.data != null && events.isEmpty)
            const EmptyState('Chưa có sự kiện nào', description: 'Tạo sự kiện đầu tiên để bắt đầu bán vé.', icon: Icons.event_outlined)
          else
            AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Expanded(child: Text('Sắp diễn ra', style: TextStyle(fontWeight: FontWeight.w700, color: C.ink700))),
                  LinkText('Tất cả sự kiện →', size: 13, onTap: () => context.go('/organization/events')),
                ]),
                if (upcoming.isEmpty) const Muted('Không có sự kiện đang bán nào sắp diễn ra.'),
                for (final e in upcoming.take(5))
                  InkWell(
                    onTap: () => context.push('/organization/events/${e.id}'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, color: C.ink900)),
                            Muted(formatDateTime(e.start), size: 12.5),
                          ]),
                        ),
                        10.w,
                        Text('${e.ticketsSold}/${e.ticketsTotal} vé', style: const TextStyle(fontWeight: FontWeight.w600, color: C.ink700)),
                      ]),
                    ),
                  ),
              ]),
            ),
        ],
      ),
    );
  }

  Widget _filters(List<EventItem> events) => AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SelectField<String>(
            label: 'Sự kiện',
            value: _eventId,
            searchable: events.length > 8,
            options: [('', 'Tất cả sự kiện'), for (final e in events) (e.id, e.title)],
            onChanged: (v) => setState(() => _eventId = v),
          ),
          12.h,
          const FieldLabel('Thời gian'),
          Segmented<_Mode>(
            value: _mode,
            options: const [(_Mode.all, 'Toàn bộ'), (_Mode.year, 'Theo năm'), (_Mode.month, 'Theo tháng'), (_Mode.day, 'Theo ngày')],
            onChanged: (m) => setState(() => _mode = m),
          ),
          if (_mode == _Mode.year) ...[
            12.h,
            SelectField<int>(label: 'Năm', value: _year, options: [for (var i = 0; i < 6; i++) (_today.year - i, '${_today.year - i}')], onChanged: (v) => setState(() => _year = v)),
          ],
          if (_mode == _Mode.month) ...[
            12.h,
            SelectField<DateTime>(
              label: 'Tháng',
              value: _month,
              options: [
                for (var i = 0; i < 36; i++)
                  (DateTime(_today.year, _today.month - i), 'Tháng ${DateTime(_today.year, _today.month - i).month}/${DateTime(_today.year, _today.month - i).year}'),
              ],
              onChanged: (v) => setState(() => _month = v),
            ),
          ],
          if (_mode == _Mode.day) ...[
            12.h,
            Row(children: [
              Expanded(child: DateField(label: 'Từ ngày', value: ymd(_from), max: _to, onChanged: (v) => setState(() => _from = DateTime.parse(v)))),
              12.w,
              Expanded(child: DateField(label: 'Đến ngày', value: ymd(_to), min: _from, max: _today, onChanged: (v) => setState(() => _to = DateTime.parse(v)))),
            ]),
          ],
        ]),
      );

  Widget _cards(OrganizerStats s) {
    final issued = s.ticketsSold + s.ticketsCanceled;
    final cards = [
      StatCard('Giao dịch đã thanh toán', formatNumber(s.orders)),
      StatCard('Vé đã bán', formatNumber(s.ticketsSold), sub: 'Không tính vé đã hủy'),
      StatCard('Vé đã hủy', formatNumber(s.ticketsCanceled),
          sub: issued > 0 ? '${formatNumber((s.ticketsCanceled / issued * 1000).round() / 10)}% số vé · không hoàn tiền' : 'Chủ vé tự hủy, không hoàn tiền'),
      StatCard('Thẻ hội viên đã bán', _eventId.isEmpty ? formatNumber(s.membershipOrders) : '—', sub: _eventId.isEmpty ? null : 'Thẻ không bán theo sự kiện'),
      StatCard('Số người mua', formatNumber(s.buyers)),
    ];
    return StatGrid(cards);
  }

  Widget _byEvent(OrganizerStats s, List<EventItem> events) {
    final titles = {for (final e in events) e.id: e.title};
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Theo sự kiện', style: TextStyle(fontWeight: FontWeight.w700, color: C.ink700)),
        6.h,
        if (s.byEvent.isEmpty) const Muted('Chưa có giao dịch nào trong khoảng thời gian này.'),
        for (final r in s.byEvent)
          InkWell(
            onTap: () => setState(() => _eventId = r.eventId),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titles[r.eventId] ?? 'Sự kiện đã xoá', style: const TextStyle(fontWeight: FontWeight.w600, color: C.ink900)),
                6.h,
                ProgressLine(s.ticketsSold == 0 ? 0 : r.tickets / s.ticketsSold, height: 5),
                6.h,
                Text.rich(
                  TextSpan(children: [
                    TextSpan(text: '${formatNumber(r.orders)} giao dịch · ${formatNumber(r.tickets)} vé · '),
                    TextSpan(text: '${formatNumber(r.canceled)} vé hủy', style: TextStyle(color: r.canceled > 0 ? C.red600 : null)),
                    TextSpan(text: ' · ${formatNumber(r.buyers)} người mua'),
                  ]),
                  style: const TextStyle(fontSize: 12.5, color: C.ink500),
                ),
              ]),
            ),
          ),
      ]),
    );
  }
}

class StatCard extends StatelessWidget {
  final String label, value;
  final String? sub;
  const StatCard(this.label, this.value, {super.key, this.sub});
  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label.toUpperCase(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: C.ink400, letterSpacing: 0.3)),
          5.h,
          Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: C.ink900)),
          if (sub != null) Muted(sub!, size: 11.5, color: C.ink400),
        ]),
      );
}

class StatGrid extends StatelessWidget {
  final List<Widget> cards;
  const StatGrid(this.cards, {super.key});
  @override
  Widget build(BuildContext context) => Column(children: [
        for (var i = 0; i < cards.length; i += 2) ...[
          if (i > 0) 12.h,
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: cards[i]),
              if (i + 1 < cards.length) ...[12.w, Expanded(child: cards[i + 1])],
            ]),
          ),
        ],
      ]);
}

/// Tickets or orders over time. A month of days fits one view; longer day ranges are paged, newest first.
/// Touching a bar shows its number.
class _TrendChart extends StatefulWidget {
  final OrganizerStats stats;
  final _Period period;
  final bool tickets;
  const _TrendChart({super.key, required this.stats, required this.period, required this.tickets});
  @override
  State<_TrendChart> createState() => _TrendChartState();
}

class _TrendChartState extends State<_TrendChart> {
  static const _perView = 31;
  int _back = 0;
  int? _touched;

  /// A round number at or above the highest bar, divisible into four steps.
  static num _axisTop(num max) {
    if (max <= 4) return 4;
    final step = max / 4;
    final power = math.pow(10, (math.log(step) / math.ln10).floor());
    for (final m in const [1, 2, 2.5, 5, 10]) {
      final v = m * power;
      if (v >= step && v == v.roundToDouble()) return v * 4;
    }
    return step.ceil() * 4;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.period;
    final values = <String, num>{for (final s in widget.stats.series) p.keyOf(s.bucket): widget.tickets ? s.tickets : s.orders};
    final known = values.keys.toList()..sort();
    final keys = p.keys ?? (known.isEmpty ? const <String>[] : _Period.monthsBetween(known.first, known.last));
    if (keys.isEmpty || values.isEmpty) {
      return const SizedBox(height: 180, child: Center(child: Muted('Chưa có dữ liệu trong khoảng thời gian này.', color: C.ink400)));
    }
    final pages = p.bucket == 'day' ? (keys.length / _perView).ceil() : 1;
    final end = keys.length - _back * _perView;
    final shown = pages > 1 ? keys.sublist(math.max(0, end - _perView), end) : keys;
    final bars = [for (final k in shown) values[k] ?? 0];
    final unit = widget.tickets ? 'vé' : 'giao dịch';
    final sum = bars.fold<num>(0, (a, b) => a + b);
    var best = 0;
    for (var i = 1; i < bars.length; i++) {
      if (bars[i] > bars[best]) best = i;
    }
    final t = _touched;
    final caption = t != null && t < bars.length
        ? '${p.label(shown[t])}: ${formatNumber(bars[t])} $unit'
        : sum == 0
            ? 'Không có số liệu trong khoảng đang xem.'
            : 'Tổng ${formatNumber(sum)} $unit · Cao nhất: ${p.label(shown[best])} (${formatNumber(bars[best])})';

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (pages > 1)
        Row(children: [
          IconButton(tooltip: 'Trước', icon: const Icon(Icons.chevron_left), onPressed: _back >= pages - 1 ? null : () => setState(() => _page(1))),
          Expanded(child: Muted('${p.label(shown.first)} – ${p.label(shown.last)}', size: 12.5, align: TextAlign.center)),
          IconButton(tooltip: 'Sau', icon: const Icon(Icons.chevron_right), onPressed: _back == 0 ? null : () => setState(() => _page(-1))),
        ]),
      Text(caption, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.ink700)),
      10.h,
      LayoutBuilder(builder: (context, box) {
        void touch(Offset at) {
          final w = (box.maxWidth - _ChartPainter.left) / bars.length;
          final i = ((at.dx - _ChartPainter.left) / w).floor();
          if (i >= 0 && i < bars.length) setState(() => _touched = i);
        }

        return Semantics(
          label: 'Biểu đồ $unit theo thời gian. $caption',
          child: GestureDetector(
            onTapDown: (d) => touch(d.localPosition),
            onHorizontalDragUpdate: (d) => touch(d.localPosition),
            child: CustomPaint(
              size: Size(box.maxWidth, 220),
              painter: _ChartPainter(bars, [for (final k in shown) p.label(k, short: true)], _axisTop(bars.reduce(math.max)), t),
            ),
          ),
        );
      }),
      if (bars.length > 12) Muted('Chạm vào cột để xem số', size: 12, align: TextAlign.center, color: C.ink400),
    ]);
  }

  void _page(int by) {
    _back += by;
    _touched = null;
  }
}

class _ChartPainter extends CustomPainter {
  static const left = 38.0;
  static const _bottom = 22.0, _top = 16.0;
  final List<num> bars;
  final List<String> labels;
  final num top;
  final int? touched;
  _ChartPainter(this.bars, this.labels, this.top, this.touched);

  void _text(Canvas canvas, String s, Offset at, {bool right = false, Color color = C.ink400, FontWeight weight = FontWeight.w400}) {
    final p = TextPainter(
      text: TextSpan(text: s, style: TextStyle(fontFamily: 'BeVietnamPro', fontSize: 10.5, color: color, fontWeight: weight)),
      textDirection: TextDirection.ltr,
    )..layout();
    p.paint(canvas, Offset(right ? at.dx - p.width : at.dx - p.width / 2, at.dy - p.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height - _bottom - _top;
    final slot = (size.width - left) / bars.length;
    for (var i = 0; i <= 4; i++) {
      final y = _top + h * (1 - i / 4);
      canvas.drawLine(Offset(left, y), Offset(size.width, y), Paint()..color = i == 0 ? C.ink300 : C.ink100);
      _text(canvas, formatNumber(top / 4 * i), Offset(left - 6, y), right: true);
    }
    final width = math.min(slot * 0.72, 44.0);
    final every = (bars.length * 22 / (size.width - left)).ceil().clamp(1, bars.length);
    for (var i = 0; i < bars.length; i++) {
      final x = left + slot * (i + 0.5);
      if (bars[i] > 0) {
        final bar = math.max(3.0, h * bars[i] / top);
        canvas.drawRRect(
          RRect.fromRectAndCorners(Rect.fromLTWH(x - width / 2, _top + h - bar, width, bar), topLeft: const Radius.circular(4), topRight: const Radius.circular(4)),
          Paint()..color = i == touched ? C.brand600 : C.brand400,
        );
        if (bars.length <= 12) _text(canvas, formatNumber(bars[i]), Offset(x, _top + h - bar - 8), color: C.ink800, weight: FontWeight.w700);
      }
      if (i % every == 0) _text(canvas, labels[i], Offset(x, size.height - _bottom / 2), color: C.ink500);
    }
  }

  @override
  bool shouldRepaint(_ChartPainter old) => old.bars != bars || old.touched != touched;
}

/// One event's sales by ticket category, against what there is to sell.
class _TicketTypes extends StatefulWidget {
  final OrganizerStats stats;
  final String eventId;
  const _TicketTypes({required this.stats, required this.eventId});
  @override
  State<_TicketTypes> createState() => _TicketTypesState();
}

class _TicketTypesState extends State<_TicketTypes> with QueryMixin {
  @override
  Widget build(BuildContext context) {
    final id = widget.eventId;
    final rows = widget.stats.byTicketType;
    final event = query('event/$id', () => eventsApi.getById(id)).data;
    final layout = query('seat-layout/$id', () => eventsApi.seatLayout(id), enabled: rows.any((r) => r.seat && r.ticketTypeId == null), retries: 0).data;
    final seats = layout?.zones.where((z) => !z.isGeneral).fold<int>(0, (n, z) => n + z.seats.length);
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(child: Text('Theo hạng vé', style: TextStyle(fontWeight: FontWeight.w700, color: C.ink700))),
          LinkText('Quản lý sự kiện →', size: 13, onTap: () => context.push('/organization/events/$id')),
        ]),
        if (rows.isEmpty) const Muted('Chưa bán được vé nào trong khoảng thời gian này.'),
        for (final r in rows)
          Builder(builder: (context) {
            final tier = event?.tier(r.ticketTypeId);
            final total = r.ticketTypeId != null ? tier?.total : (r.seat ? seats : null);
            final name = r.ticketTypeId != null ? tier?.name ?? 'Hạng vé đã xoá' : (r.seat ? 'Ghế chọn trên sơ đồ' : 'Vé');
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(name, style: const TextStyle(fontWeight: FontWeight.w600, color: C.ink900))),
                  Muted('${formatNumber(r.quantity)}${total == null ? '' : '/${formatNumber(total)}'} vé'),
                  if (r.canceled > 0) Muted(' · ${formatNumber(r.canceled)} đã hủy', color: C.red600),
                ]),
                6.h,
                ProgressLine(total == null || total == 0 ? 1 : r.quantity / total),
              ]),
            );
          }),
      ]),
    );
  }
}
