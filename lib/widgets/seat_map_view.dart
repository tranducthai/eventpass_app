import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/theme.dart';
import 'event_widgets.dart';
import 'ui.dart';

/// Seat picking on the hall the organizer drew (stage on top, empty cells are aisles), or zone by zone for
/// maps built before the designer. Standing zones are bought by quantity through their ticket type.
class SeatMapView extends StatelessWidget {
  final SeatMapLayout layout;

  /// seatId -> AVAILABLE / HELD / BOOKED / BLOCKED
  final Map<String, String> state;
  final Set<String> selected;
  final ValueChanged<LayoutSeat> onToggle;
  final EventItem event;
  final Map<String, int> quantities;
  final void Function(String ticketTypeId, int quantity) onQuantity;
  const SeatMapView({
    super.key,
    required this.layout,
    required this.state,
    required this.selected,
    required this.onToggle,
    required this.event,
    required this.quantities,
    required this.onQuantity,
  });

  @override
  Widget build(BuildContext context) {
    final seated = layout.zones.where((z) => !z.isGeneral).toList();
    final standing = layout.zones.where((z) => z.isGeneral).toList();
    final canvas = layout.canvas;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 16, runSpacing: 8, children: [for (final z in [...standing, ...seated]) _ZoneLegend(zone: z, promotions: event.promotions)]),
      14.h,
      if (canvas != null)
        _HallScroller(
          grid: HallGrid.of(layout, canvas),
          state: state,
          selected: selected,
          onSeat: onToggle,
          standingOf: _standingOf,
          onStanding: (z) {
            final s = _standingOf(z);
            if (s.tier != null && s.quantity < s.max) onQuantity(s.tier!.id, s.quantity + 1);
          },
        )
      else
        for (final z in seated) ...[
          Text(z.name, style: const TextStyle(fontWeight: FontWeight.w700, color: C.ink800)),
          8.h,
          _HallScroller(
            grid: HallGrid.ofZone(z),
            state: state,
            selected: selected,
            onSeat: onToggle,
            standingOf: _standingOf,
            onStanding: (_) {},
          ),
          16.h,
        ],
      if (standing.isNotEmpty) ...[
        16.h,
        Text(tr('Khu đứng — chọn số lượng'), style: const TextStyle(fontWeight: FontWeight.w700, color: C.ink800)),
        8.h,
        for (final z in standing) _StandingRow(zone: z, info: _standingOf(z), event: event, onQuantity: onQuantity),
      ],
      14.h,
      Wrap(spacing: 14, runSpacing: 6, children: [
        _Swatch(tr('Còn trống (màu theo khu)'), Colors.white, border: C.ink300),
        _Swatch(tr('Đang chọn'), C.brand500),
        _Swatch(tr('Đang được giữ'), const Color(0xFFFDE68A)),
        _Swatch(tr('Đã bán / không khả dụng'), const Color(0xFFD1D5DB)),
      ]),
    ]);
  }

  StandingInfo _standingOf(LayoutZone z) {
    final tier = z.ticketTypeId == null ? null : event.tier(z.ticketTypeId);
    final left = tier?.remaining ?? 0;
    return StandingInfo(tier, tier == null ? 0 : quantities[tier.id] ?? 0, left, tier == null ? 0 : math.min(left, tier.maxPerOrder ?? 10));
  }
}

class StandingInfo {
  final TicketType? tier;
  final int quantity, left, max;
  StandingInfo(this.tier, this.quantity, this.left, this.max);
}

/// The hall as a grid: which seat or standing area sits on each cell.
class HallGrid {
  final int rows, cols;
  final String? stage;
  final Map<(int, int), (LayoutSeat, LayoutZone)> seats;
  final Map<(int, int), LayoutZone> areas;
  final Map<int, String> rowLabels;
  HallGrid(this.rows, this.cols, this.stage, this.seats, this.areas, this.rowLabels);

  factory HallGrid.of(SeatMapLayout layout, SeatCanvas canvas) {
    final seats = <(int, int), (LayoutSeat, LayoutZone)>{};
    final areas = <(int, int), LayoutZone>{};
    final labels = <int, String>{};
    for (final z in layout.zones) {
      for (final s in z.seats) {
        if (s.gridRow == null || s.gridCol == null) continue;
        seats[(s.gridRow!, s.gridCol!)] = (s, z);
        labels[s.gridRow!] = s.row;
      }
      if (z.isGeneral) {
        for (final cell in z.areaCells) {
          areas[cell] = z;
        }
      }
    }
    return HallGrid(canvas.rows, canvas.cols, canvas.stageLabel, seats, areas, labels);
  }

  /// An old-style zone: its rows stacked and centred.
  factory HallGrid.ofZone(LayoutZone z) {
    final byRow = <String, List<LayoutSeat>>{};
    for (final s in z.seats) {
      byRow.putIfAbsent(s.row, () => []).add(s);
    }
    final rows = byRow.keys.toList()..sort();
    final cols = byRow.values.fold<int>(1, (n, r) => math.max(n, r.length));
    final seats = <(int, int), (LayoutSeat, LayoutZone)>{};
    final labels = <int, String>{};
    for (var r = 0; r < rows.length; r++) {
      final line = byRow[rows[r]]!..sort((a, b) => (int.tryParse(a.number) ?? 0).compareTo(int.tryParse(b.number) ?? 0));
      final start = (cols - line.length) ~/ 2;
      labels[r] = rows[r];
      for (var c = 0; c < line.length; c++) {
        seats[(r, start + c)] = (line[c], z);
      }
    }
    return HallGrid(rows.length, cols, null, seats, const {}, labels);
  }
}

class _HallScroller extends StatefulWidget {
  final HallGrid grid;
  final Map<String, String> state;
  final Set<String> selected;
  final ValueChanged<LayoutSeat> onSeat;
  final StandingInfo Function(LayoutZone) standingOf;
  final ValueChanged<LayoutZone> onStanding;
  const _HallScroller({
    required this.grid,
    required this.state,
    required this.selected,
    required this.onSeat,
    required this.standingOf,
    required this.onStanding,
  });
  @override
  State<_HallScroller> createState() => _HallScrollerState();
}

class _HallScrollerState extends State<_HallScroller> {
  double _zoom = 1;

  @override
  Widget build(BuildContext context) {
    final g = widget.grid;
    final step = 32.0 * _zoom; // at 1x a seat is a comfortable thumb target
    final side = 24.0 * _zoom;
    final top = g.stage == null ? 0.0 : 58 * _zoom;
    final size = Size(side * 2 + g.cols * step, top + g.rows * step);

    void tap(TapUpDetails d) {
      final c = ((d.localPosition.dx - side) / step).floor();
      final r = ((d.localPosition.dy - top) / step).floor();
      final hit = g.seats[(r, c)];
      if (hit != null) {
        if ((widget.state[hit.$1.id] ?? 'AVAILABLE') == 'AVAILABLE') widget.onSeat(hit.$1);
        return;
      }
      final area = g.areas[(r, c)];
      if (area != null) widget.onStanding(area);
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        IconButton(
          tooltip: tr('Thu nhỏ'),
          icon: const Icon(Icons.zoom_out, color: C.ink500),
          onPressed: _zoom <= 0.4 ? null : () => setState(() => _zoom = math.max(0.4, _zoom - 0.2)),
        ),
        IconButton(
          tooltip: tr('Phóng to'),
          icon: const Icon(Icons.zoom_in, color: C.ink500),
          onPressed: _zoom >= 1.8 ? null : () => setState(() => _zoom = math.min(1.8, _zoom + 0.2)),
        ),
      ]),
      Container(
        decoration: BoxDecoration(color: C.ink50, borderRadius: BorderRadius.circular(14)),
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: box.maxWidth),
              child: Center(
                child: GestureDetector(
                  onTapUp: tap,
                  child: CustomPaint(
                    size: size,
                    painter: _HallPainter(g, widget.state, {...widget.selected}, {for (final z in g.areas.values.toSet()) z.id: widget.standingOf(z)},
                        step, side, top, _zoom),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ]);
  }
}

class _HallPainter extends CustomPainter {
  final HallGrid g;
  final Map<String, String> state;
  final Set<String> selected;
  final Map<String, StandingInfo> standing;
  final double step, side, top, zoom;
  _HallPainter(this.g, this.state, this.selected, this.standing, this.step, this.side, this.top, this.zoom);

  void _text(Canvas canvas, String s, Offset center, double size, Color color, {double spacing = 0, double? maxWidth}) {
    final p = TextPainter(
      text: TextSpan(text: s, style: TextStyle(fontFamily: 'BeVietnamPro', fontSize: size, fontWeight: FontWeight.w700, color: color, letterSpacing: spacing)),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth ?? double.infinity);
    p.paint(canvas, center - Offset(p.width / 2, p.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint();
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6 * zoom;
    if (g.stage != null) {
      final w = math.min(size.width - 8, math.max(170 * zoom, g.cols * step * 0.7));
      final rect = Rect.fromCenter(center: Offset(size.width / 2, 18 * zoom), width: w, height: 36 * zoom);
      canvas.drawRRect(
        RRect.fromRectAndCorners(rect, bottomLeft: Radius.circular(40 * zoom), bottomRight: Radius.circular(40 * zoom), topLeft: const Radius.circular(4), topRight: const Radius.circular(4)),
        fill..color = C.ink800,
      );
      _text(canvas, g.stage!, rect.center, 11.5 * zoom, Colors.white, spacing: 3 * zoom, maxWidth: w - 24 * zoom);
    }
    g.rowLabels.forEach((r, label) {
      final y = top + (r + 0.5) * step;
      _text(canvas, label, Offset(side / 2, y), 11 * zoom, C.ink400);
      _text(canvas, label, Offset(size.width - side / 2, y), 11 * zoom, C.ink400);
    });
    Rect cell((int, int) at) => Rect.fromLTWH(side + at.$2 * step, top + at.$1 * step, step, step).deflate(2 * zoom);
    g.areas.forEach((at, z) {
      final info = standing[z.id];
      final color = hexColor(z.color);
      final soldOut = info?.tier == null || (info?.left ?? 0) == 0;
      fill.color = soldOut ? const Color(0xFFE5E7EB) : ((info?.quantity ?? 0) > 0 ? color : color.withValues(alpha: 0.33));
      canvas.drawRect(cell(at).inflate(2 * zoom), fill);
    });
    g.seats.forEach((at, hit) {
      final (seat, zone) = hit;
      final status = state[seat.id] ?? 'AVAILABLE';
      final color = hexColor(zone.color);
      final picked = selected.contains(seat.id);
      final (Color bg, Color border, Color text) = picked
          ? (C.brand500, C.brand600, Colors.white)
          : switch (status) {
              'AVAILABLE' => (Color.alphaBlend(color.withValues(alpha: 0.18), Colors.white), color, color),
              'HELD' => (const Color(0xFFFDE68A), const Color(0xFFFDE68A), const Color(0xFF9CA3AF)),
              _ => (const Color(0xFFD1D5DB), const Color(0xFFD1D5DB), const Color(0xFF9CA3AF)),
            };
      final shape = RRect.fromRectAndCorners(cell(at),
          topLeft: Radius.circular(8 * zoom), topRight: Radius.circular(8 * zoom), bottomLeft: Radius.circular(3 * zoom), bottomRight: Radius.circular(3 * zoom));
      canvas.drawRRect(shape, fill..color = bg);
      canvas.drawRRect(shape, line..color = border);
      if (zoom >= 0.6) _text(canvas, seat.number, cell(at).center, 10.5 * zoom, text);
    });
  }

  @override
  bool shouldRepaint(_HallPainter old) => true;
}

class _ZoneLegend extends StatelessWidget {
  final LayoutZone zone;
  final List<PublicPromotion> promotions;
  const _ZoneLegend({required this.zone, required this.promotions});
  @override
  Widget build(BuildContext context) {
    final color = hexColor(zone.color);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: 16,
        height: 16,
        decoration: BoxDecoration(color: color.withValues(alpha: 0.25), border: Border.all(color: color, width: 2), borderRadius: BorderRadius.circular(4)),
      ),
      6.w,
      Flexible(
        child: Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text(zone.name, style: const TextStyle(fontWeight: FontWeight.w600, color: C.ink800, fontSize: 13.5)),
          PromoPrice(price: zone.price, seatZoneId: zone.id, ticketTypeId: zone.ticketTypeId, promotions: promotions, compact: true),
          if (zone.isGeneral) Muted(tr('· khu đứng')),
        ]),
      ),
    ]);
  }
}

class _StandingRow extends StatelessWidget {
  final LayoutZone zone;
  final StandingInfo info;
  final EventItem event;
  final void Function(String, int) onQuantity;
  const _StandingRow({required this.zone, required this.info, required this.event, required this.onQuantity});
  @override
  Widget build(BuildContext context) {
    final tier = info.tier;
    final left = tier == null
        ? tr('sức chứa {{v0}}', {'v0': zone.capacity ?? '—'})
        : (info.left > 0 ? tr('còn {{v0}} vé', {'v0': formatNumber(info.left)}) : tr('đã hết vé'));
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(border: Border.all(color: hexColor(zone.color, C.ink200), width: 1.6), borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(zone.name, style: const TextStyle(fontWeight: FontWeight.w700, color: C.ink800)),
            2.h,
            PromoPrice(price: zone.price, seatZoneId: zone.id, ticketTypeId: zone.ticketTypeId, promotions: event.promotions, compact: true),
            2.h,
            Muted('${tr('Khu đứng tự do, không có số ghế ·')} $left', size: 12),
          ]),
        ),
        if (tier != null) QuantityStepper(value: info.quantity, max: info.max, onChanged: (v) => onQuantity(tier.id, v)),
      ]),
    );
  }
}

class _Swatch extends StatelessWidget {
  final String label;
  final Color color;
  final Color? border;
  const _Swatch(this.label, this.color, {this.border});
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3), border: border == null ? null : Border.all(color: border!, width: 1.6)),
        ),
        5.w,
        Muted(label, size: 12),
      ]);
}
