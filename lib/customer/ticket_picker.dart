import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/pricing.dart';
import '../core/theme.dart';
import '../widgets/content.dart';
import '../widgets/event_widgets.dart';
import '../widgets/ui.dart';

/// Hard ceiling per tier per order, on top of the tier's and the event's own limits.
const _maxPerTier = 8;

/// One collapsible row per ticket tier: name, price, sale window, quantity; opening it shows what it includes.
class TicketTierList extends StatefulWidget {
  final EventItem event;
  final List<TicketType> tiers;
  final Map<String, int> quantities;
  final int presaleHours;
  final void Function(String tierId, int quantity) onChanged;
  const TicketTierList({
    super.key,
    required this.event,
    required this.tiers,
    required this.quantities,
    required this.presaleHours,
    required this.onChanged,
  });
  @override
  State<TicketTierList> createState() => _TicketTierListState();
}

class _TicketTierListState extends State<TicketTierList> {
  static bool _described(TicketType t) => (t.description ?? '').isNotEmpty;
  late final Set<String> _open = {...widget.tiers.where(_described).take(1).map((t) => t.id)};

  @override
  Widget build(BuildContext context) {
    if (widget.tiers.isEmpty) return Muted(tr('Ban tổ chức chưa thiết lập loại vé cho sự kiện này.'));
    return Column(children: [for (final t in widget.tiers) _row(t)]);
  }

  Widget _row(TicketType t) {
    final e = widget.event;
    final cap = [t.remaining, _maxPerTier, t.maxPerOrder ?? _maxPerTier, e.maxTicketsPerAccount ?? _maxPerTier].reduce(math.min);
    // Not enough left to meet the per-order minimum is as good as sold out.
    final soldOut = t.remaining == 0 || cap < t.minPerOrder;
    final expandable = _described(t);
    final open = _open.contains(t.id);
    final sale = tierSale(t, e, presaleHours: widget.presaleHours);
    final limits = [
      if (t.minPerOrder > 1) tr('tối thiểu {{minPerOrder}}', {'minPerOrder': t.minPerOrder}),
      if (t.maxPerOrder != null) tr('tối đa {{maxPerOrder}}', {'maxPerOrder': t.maxPerOrder}),
    ];
    final opens = sale.opensAt == null ? null : formatDateTime(sale.opensAt!);
    final saleText = switch (sale.state) {
          SaleState.notYet => tr('Mở bán lúc {{v0}}', {'v0': opens}),
          SaleState.presale => tr('Bạn được mua sớm · mở bán chung lúc {{v0}}', {'v0': opens}),
          SaleState.open => opens == null ? tr('Đang mở bán') : tr('Đã mở bán từ {{v0}}', {'v0': opens}),
          SaleState.ended => tr('Đã ngừng bán'),
        } +
        (sale.state != SaleState.ended && sale.closesAt != null ? tr(' · Ngừng bán {{v0}}', {'v0': formatDateTime(sale.closesAt!)}) : '');
    final saleColor = switch (sale.state) { SaleState.notYet => C.amber700, SaleState.ended => C.ink400, _ => C.brand600 };

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: soldOut ? C.ink50 : Colors.white,
        border: Border.all(color: soldOut ? C.ink100 : C.ink200),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: expandable ? () => setState(() => open ? _open.remove(t.id) : _open.add(t.id)) : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 13, 14, 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    if (expandable) Icon(open ? Icons.expand_more : Icons.chevron_right, size: 20, color: C.ink400),
                    Expanded(
                      child: Text(t.name.toUpperCase(),
                          style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: 0.3, color: soldOut ? C.ink400 : C.ink900)),
                    ),
                  ]),
                  if (!soldOut)
                    Muted(
                      '${tr('Còn')} ${formatNumber(t.remaining)} ${tr('vé')}'
                      '${limits.isEmpty ? '' : tr(' · Mỗi giao dịch {{v0}}', {'v0': limits.join(', ')})}'
                      '${t.deliveryMethod == 'PRINT_AT_HOME' ? tr(' · Vé tự in') : ''}',
                      size: 12,
                      color: C.ink400,
                    ),
                  2.h,
                  Text(saleText, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: saleColor, height: 1.4)),
                ]),
              ),
              10.w,
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                PromoPrice(
                  price: t.price,
                  ticketTypeId: t.id,
                  seatZoneId: t.seatZoneId,
                  promotions: e.promotions,
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: soldOut ? C.ink400 : C.green600),
                ),
                if (soldOut) Padding(padding: const EdgeInsets.only(top: 4), child: AppBadge(tr('Hết vé'), tone: Tone.danger)),
                if (!soldOut && sale.state == SaleState.notYet)
                  Padding(padding: const EdgeInsets.only(top: 4), child: AppBadge(tr('Chưa mở bán'), tone: Tone.warning)),
              ]),
            ]),
          ),
        ),
        if (!soldOut && sale.buyable)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            child: Align(
              alignment: Alignment.centerRight,
              child: QuantityStepper(value: widget.quantities[t.id] ?? 0, min: t.minPerOrder, max: cap, onChanged: (v) => widget.onChanged(t.id, v)),
            ),
          ),
        if (expandable && open)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.ink100))),
            child: RichContent(t.description!, size: 13.5),
          ),
      ]),
    );
  }
}

enum _ShowStatus { ended, soldOut, open }

/// "Lịch diễn" of a multi-date event: a list, or a month calendar whose marked days open their showtimes.
/// One order covers one showtime: picking tickets of another one clears the previous picks.
class ShowtimeSchedule extends StatefulWidget {
  final EventItem event;
  final Map<String, int> quantities;
  final int presaleHours;
  final ValueChanged<Map<String, int>> onChanged;
  const ShowtimeSchedule({super.key, required this.event, required this.quantities, required this.presaleHours, required this.onChanged});
  @override
  State<ShowtimeSchedule> createState() => _ShowtimeScheduleState();
}

class _ShowtimeScheduleState extends State<ShowtimeSchedule> {
  late bool _calendar = widget.event.showtimes.length > 6;
  late DateTime _month;
  String? _expanded;
  String? _day;

  List<Showtime> get _shows => widget.event.showtimes;
  List<TicketType> _tiersOf(Showtime s) => widget.event.ticketTypes.where((t) => t.showtimeId == s.id).toList();

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final first = _shows.where((s) => s.end.isAfter(now)).firstOrNull ?? _shows.first;
    _month = DateTime(first.start.year, first.start.month);
    if (_status(first) == _ShowStatus.open) _expanded = first.id;
  }

  _ShowStatus _status(Showtime s) {
    if (!s.end.isAfter(DateTime.now())) return _ShowStatus.ended;
    return _tiersOf(s).every((t) => t.remaining == 0) ? _ShowStatus.soldOut : _ShowStatus.open;
  }

  void _setQuantity(String tierId, int value) {
    final showtime = widget.event.tier(tierId)?.showtimeId;
    widget.onChanged({
      for (final e in widget.quantities.entries)
        if (e.value > 0 && widget.event.tier(e.key)?.showtimeId == showtime) e.key: e.value,
      tierId: value,
    });
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(tr('Các hạng mục vé'), style: const TextStyle(fontWeight: FontWeight.w700, color: C.ink700))),
          Segmented<bool>(value: _calendar, options: [(false, tr('Danh sách')), (true, tr('Lịch'))], onChanged: (v) => setState(() => _calendar = v)),
        ]),
        12.h,
        if (!_calendar) for (final s in _shows) _showRow(s, withDate: true),
        if (_calendar) ..._calendarView(context),
      ]);

  Widget _showRow(Showtime s, {required bool withDate}) {
    final status = _status(s);
    final open = _expanded == s.id;
    void toggle() => setState(() => _expanded = open ? null : s.id);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(border: Border.all(color: C.ink100), borderRadius: BorderRadius.circular(12)),
      child: Column(children: [
        InkWell(
          onTap: toggle,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(children: [
              Icon(open ? Icons.expand_more : Icons.chevron_right, size: 20, color: C.ink400),
              6.w,
              Expanded(
                child: Text('${hhmm(s.start)} - ${hhmm(s.end)}${withDate ? ', ${formatDate(s.start)}' : ''}',
                    style: TextStyle(fontWeight: FontWeight.w700, color: status == _ShowStatus.ended ? C.ink400 : C.ink900)),
              ),
              if (status == _ShowStatus.open)
                Btn(tr('Mua vé ngay'), small: true, onTap: () => setState(() => _expanded = s.id))
              else
                AppBadge(status == _ShowStatus.ended ? tr('Đã kết thúc') : tr('Hết vé')),
            ]),
          ),
        ),
        if (open)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.ink100))),
            child: status == _ShowStatus.ended
                ? Muted(tr('Buổi này đã kết thúc.'))
                : TicketTierList(
                    event: widget.event,
                    tiers: _tiersOf(s),
                    quantities: widget.quantities,
                    presaleHours: widget.presaleHours,
                    onChanged: _setQuantity,
                  ),
          ),
      ]),
    );
  }

  List<Widget> _calendarView(BuildContext context) {
    final byDay = <String, List<Showtime>>{};
    for (final s in _shows) {
      byDay.putIfAbsent(ymd(s.start), () => []).add(s);
    }
    final lead = _month.weekday - 1; // Monday first
    final days = DateTime(_month.year, _month.month + 1, 0).day;
    final count = _shows.where((s) => s.start.year == _month.year && s.start.month == _month.month).length;
    const weekdays = ['Thứ 2', 'Thứ 3', 'Thứ 4', 'Thứ 5', 'Thứ 6', 'Thứ 7', 'Chủ nhật'];
    final dayShows = _day == null ? null : byDay[_day];
    void shift(int by) => setState(() {
          _month = DateTime(_month.year, _month.month + by);
          _day = null;
        });

    Widget cell(int i) {
      if (i < lead) return const SizedBox.shrink();
      final date = DateTime(_month.year, _month.month, i - lead + 1);
      final key = ymd(date);
      final shows = byDay[key] ?? const <Showtime>[];
      final live = shows.any((s) => _status(s) == _ShowStatus.open);
      return InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: shows.isEmpty
            ? null
            : () => setState(() {
                  _day = key;
                  _expanded = shows.length == 1 ? shows.first.id : null;
                }),
        child: Container(
          decoration: BoxDecoration(
            color: _day == key ? C.green50 : null,
            borderRadius: BorderRadius.circular(8),
            border: sameDay(date, DateTime.now()) ? Border.all(color: C.green500) : null,
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(pad2(date.day),
                style: TextStyle(fontWeight: shows.isEmpty ? FontWeight.w400 : FontWeight.w700, color: shows.isEmpty ? C.ink300 : C.ink900, height: 1.2)),
            if (shows.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 3),
                width: 22,
                height: 4,
                decoration: BoxDecoration(color: live ? C.green500 : C.ink300, borderRadius: BorderRadius.circular(4)),
              ),
          ]),
        ),
      );
    }

    return [
      Row(children: [
        IconButton(tooltip: tr('Tháng trước'), icon: const Icon(Icons.chevron_left), onPressed: () => shift(-1)),
        Expanded(
          child: Column(children: [
            Text(tr('Tháng {{v0}}, {{v1}}', {'v0': _month.month, 'v1': _month.year}),
                style: const TextStyle(fontWeight: FontWeight.w700, color: C.green600)),
            Muted('$count ${tr('buổi')}', size: 12),
          ]),
        ),
        IconButton(tooltip: tr('Tháng sau'), icon: const Icon(Icons.chevron_right), onPressed: () => shift(1)),
      ]),
      Row(children: [
        for (final w in weekdays)
          Expanded(
            child: Text(tr(w), textAlign: TextAlign.center, maxLines: 1, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: C.ink500)),
          ),
      ]),
      6.h,
      GridView.count(
        crossAxisCount: 7,
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        children: [for (var i = 0; i < lead + days; i++) cell(i)],
      ),
      if (count == 0) Muted(tr('Không có buổi nào trong tháng này.'), align: TextAlign.center),
      if (dayShows != null) ...[
        14.h,
        Text(longDate(dayShows.first.start), style: const TextStyle(fontWeight: FontWeight.w700, color: C.green600)),
        8.h,
        for (final s in dayShows) _showRow(s, withDate: false),
      ],
    ];
  }
}
