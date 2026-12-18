import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../core/apis.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../core/query.dart';
import '../core/theme.dart';
import '../core/validation.dart';
import '../widgets/ui.dart';

const zoneColors = ['#7c3aed', '#db2777', '#ea580c', '#16a34a', '#0891b2', '#2563eb', '#ca8a04', '#dc2626'];
const _stage = 'SÂN KHẤU';
typedef Cell = (int, int);

class ZoneDraft {
  final String key;
  String name, price, color, capacity;
  final bool standing;
  ZoneDraft({required this.key, required this.name, this.price = '', required this.color, this.capacity = '', required this.standing});
}

/// The hall being drawn: a grid, its zones, and which zone each painted cell belongs to.
class HallDraft {
  static int _seq = 0;
  static String newKey() => 'z${++_seq}';

  int rows, cols;
  String stage;
  List<ZoneDraft> zones;
  Map<Cell, String> cells;
  HallDraft(this.rows, this.cols, this.stage, this.zones, this.cells);

  /// A plain block with a centre aisle as a starting point.
  factory HallDraft.blank() {
    final key = newKey();
    const rows = 10, cols = 18;
    return HallDraft(rows, cols, _stage, [ZoneDraft(key: key, name: 'Khu A', color: zoneColors[0], standing: false)], {
      for (var r = 0; r < rows; r++)
        for (var c = 0; c < cols; c++)
          if (c != cols ~/ 2) (r, c): key,
    });
  }

  /// A saved template has no prices or capacities: those start empty.
  factory HallDraft.fromTemplate(J data) {
    final canvas = asJ(data['canvas']);
    final draft = HallDraft(toInt(canvas['rows']), toInt(canvas['cols']), toStr(canvas['stageLabel']) ?? _stage, [], {});
    for (final (i, z) in listOf(data['zones'], (z) => z).indexed) {
      final key = newKey();
      draft.zones.add(ZoneDraft(key: key, name: z['name'] ?? '', color: toStr(z['color']) ?? zoneColors[i % zoneColors.length], standing: z['isGeneral'] == true));
      for (final c in listOf(z['cells'], (c) => c)) {
        draft.cells[(toInt(c['r']), toInt(c['c']))] = key;
      }
    }
    return draft;
  }

  /// The event's current map. Maps without a canvas are laid out as stacked, centred blocks.
  factory HallDraft.fromLayout(SeatMapLayout layout) {
    final zones = [
      for (final (i, z) in layout.zones.indexed)
        ZoneDraft(
          key: z.id,
          name: z.name,
          price: '${z.price.round()}',
          color: z.color ?? zoneColors[i % zoneColors.length],
          capacity: (z.capacity ?? 0) > 0 ? '${z.capacity}' : '',
          standing: z.isGeneral,
        ),
    ];
    final cells = <Cell, String>{};
    final canvas = layout.canvas;
    if (canvas != null) {
      for (final z in layout.zones) {
        for (final s in z.seats) {
          if (s.gridRow != null && s.gridCol != null) cells[(s.gridRow!, s.gridCol!)] = z.id;
        }
        for (final a in z.areaCells) {
          cells[a] = z.id;
        }
      }
      return HallDraft(canvas.rows, canvas.cols, canvas.stageLabel, zones, cells);
    }
    List<int> rowsOf(LayoutZone z) {
      final n = <String, int>{};
      for (final s in z.seats) {
        n[s.row] = (n[s.row] ?? 0) + 1;
      }
      return [for (final k in n.keys.toList()..sort()) n[k]!];
    }

    final seated = layout.zones.where((z) => !z.isGeneral && z.seats.isNotEmpty).toList();
    final cols = math.min(80, seated.expand(rowsOf).fold<int>(4, math.max));
    var r = 0;
    for (final z in seated) {
      for (final n in rowsOf(z)) {
        final width = math.min(n, cols);
        final start = (cols - width) ~/ 2;
        for (var c = 0; c < width; c++) {
          cells[(r, start + c)] = z.id;
        }
        r++;
      }
      r++; // walkway between zones
    }
    return HallDraft((r - 1).clamp(1, 60), cols, _stage, zones, cells);
  }

  ZoneDraft? zone(String? key) {
    for (final z in zones) {
      if (z.key == key) return z;
    }
    return null;
  }

  int countOf(String key) => cells.values.where((k) => k == key).length;

  List<J> _cellsOf(String key) => [for (final e in cells.entries) if (e.value == key) {'r': e.key.$1, 'c': e.key.$2}];

  void _checkShape() => check([
        zones.isEmpty ? 'Cần ít nhất một khu.' : null,
        zones.map((z) => z.name.trim().toLowerCase()).toSet().length != zones.length ? 'Tên các khu không được trùng nhau.' : null,
        for (final z in zones) Rules.length(z.name, 'Tên khu', 1, 60),
      ]);

  void _checkSeats() => check([
        for (final z in zones)
          if (!z.standing && countOf(z.key) == 0) 'Khu "${z.name}" chưa có ghế nào — tô ghế cho khu này hoặc xoá khu.',
      ]);

  J get _canvas => {'rows': rows, 'cols': cols, 'stageLabel': stage};

  /// As POST /event/events/:id/seat-map takes it; throws a FormError when something is missing.
  J toPayload() {
    _checkShape();
    check([
      for (final z in zones) ...[
        Rules.money(z.price, 'giá vé khu "${z.name}"'),
        if (z.standing) Rules.integer(z.capacity, 'Sức chứa khu "${z.name}"', 1, 100000),
      ],
    ]);
    _checkSeats();
    return {
      'canvas': _canvas,
      'zones': [
        for (final z in zones)
          {
            'name': z.name.trim(),
            'price': int.parse(z.price),
            'color': z.color,
            'isGeneral': z.standing,
            if (z.standing) 'capacity': int.parse(z.capacity),
            'cells': _cellsOf(z.key),
          },
      ],
    };
  }

  /// The hall's shape only, so it can be reused on any event.
  J toTemplate() {
    _checkShape();
    _checkSeats();
    return {
      'canvas': _canvas,
      'zones': [for (final z in zones) {'name': z.name.trim(), 'color': z.color, 'isGeneral': z.standing, 'cells': _cellsOf(z.key)}],
    };
  }
}

/// Draws the hall of a SEATMAP event: size the grid, define price zones, then paint cells with the chosen zone.
/// Saving replaces the whole map (event-service refuses once any seat is held or sold).
class SeatMapDesigner extends StatefulWidget {
  final String eventId;
  const SeatMapDesigner(this.eventId, {super.key});
  @override
  State<SeatMapDesigner> createState() => _SeatMapDesignerState();
}

class _SeatMapDesignerState extends State<SeatMapDesigner> with QueryMixin, ActionMixin {
  HallDraft? _draft;

  /// Zone key being painted; null erases.
  String? _brush;

  /// Painting takes over drags on the grid; otherwise they scroll it.
  bool _painting = true;
  bool _templates = false;
  String _templateName = '';
  String? _notice;
  double _zoom = 1;

  void _use(HallDraft d) {
    _draft = d;
    _brush = d.zones.where((z) => !z.standing).firstOrNull?.key;
  }

  void _change(VoidCallback f) => setState(() {
        _notice = null;
        f();
      });

  void _paint(Cell at) {
    final d = _draft!;
    if (at.$1 < 0 || at.$2 < 0 || at.$1 >= d.rows || at.$2 >= d.cols) return;
    if (d.cells[at] == _brush) return;
    _change(() => _brush == null ? d.cells.remove(at) : d.cells[at] = _brush!);
  }

  void _resize({int? rows, int? cols}) => _change(() {
        final d = _draft!;
        d.rows = (rows ?? d.rows).clamp(1, 60);
        d.cols = (cols ?? d.cols).clamp(1, 80);
        d.cells.removeWhere((at, _) => at.$1 >= d.rows || at.$2 >= d.cols);
      });

  void _addZone(bool standing) => _change(() {
        final d = _draft!;
        final z = ZoneDraft(
          key: HallDraft.newKey(),
          name: standing ? 'Khu đứng' : 'Khu ${String.fromCharCode(65 + d.zones.length % 26)}',
          color: zoneColors[d.zones.length % zoneColors.length],
          standing: standing,
        );
        d.zones.add(z);
        _brush = z.key;
      });

  Future<void> _save() async {
    final d = _draft!;
    final name = _templateName.trim();
    final ok = await act(() async {
      await eventsApi.saveSeatMap(widget.eventId, d.toPayload());
      if (name.isNotEmpty) await eventsApi.createTemplate(name, d.toTemplate());
    }, fallback: 'Không thể lưu sơ đồ.');
    queries.invalidate('seat-layout/${widget.eventId}');
    queries.invalidate('event/${widget.eventId}');
    if (!ok || !mounted) return;
    queries.invalidate('seat-templates');
    setState(() {
      _templateName = '';
      _notice = name.isEmpty ? 'Đã lưu sơ đồ' : 'Đã lưu sơ đồ và mẫu "$name" — mẫu dùng được cho các sự kiện khác.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final q = query('seat-layout/${widget.eventId}', () => eventsApi.seatLayout(widget.eventId), retries: 0);
    if (_draft == null) {
      if (q.data != null) {
        _use(HallDraft.fromLayout(q.data!));
      } else if (q.isError) {
        _use(HallDraft.blank()); // no map yet
      } else {
        return const AppCard(child: Loading(height: 120));
      }
    }
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const H2('Sơ đồ sân khấu & chỗ ngồi'),
        12.h,
        Segmented<bool>(value: _templates, options: const [(false, 'Tự vẽ sơ đồ'), (true, 'Dùng mẫu có sẵn')], onChanged: (v) => setState(() => _templates = v)),
        12.h,
        if (_templates)
          _TemplatePanel(
            eventId: widget.eventId,
            onApplied: (d) => setState(() => _use(d)),
            onOpen: (d) => _change(() {
              _use(d);
              _templates = false;
            }),
          )
        else
          ..._drawing(),
      ]),
    );
  }

  List<Widget> _drawing() {
    final d = _draft!;
    final brush = d.zone(_brush);
    final seats = d.cells.values.where((k) => !(d.zone(k)?.standing ?? false)).length;
    return [
      const Muted('Tạo các khu (tên, giá, màu), chọn một khu rồi chạm hoặc kéo trên lưới để tô ghế. Chạm số hàng để tô cả hàng.'),
      14.h,
      Row(children: [
        Expanded(child: _stepper('Số hàng', d.rows, (v) => _resize(rows: v))),
        12.w,
        Expanded(child: _stepper('Số cột', d.cols, (v) => _resize(cols: v))),
      ]),
      12.h,
      TextInput(label: 'Nhãn sân khấu', maxLength: 40, value: d.stage, onChanged: (v) => _change(() => d.stage = v)),
      18.h,
      const FieldLabel('Khu vực & giá vé'),
      for (final z in d.zones) _zoneRow(d, z),
      Wrap(spacing: 16, children: [
        LinkText('+ Thêm khu có ghế', onTap: () => _addZone(false)),
        LinkText('+ Thêm khu đứng', onTap: () => _addZone(true)),
      ]),
      14.h,
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        PillChip('Lối đi (xoá ô)', selected: _brush == null, onTap: () => setState(() => _brush = null)),
        PillChip('Tô kín ô trống', selected: false, onTap: () {
          if (brush == null) return;
          _change(() {
            for (var r = 0; r < d.rows; r++) {
              for (var c = 0; c < d.cols; c++) {
                d.cells.putIfAbsent((r, c), () => brush.key);
              }
            }
          });
        }),
        PillChip('Xoá hết ghế', selected: false, onTap: () => _change(d.cells.clear)),
      ]),
      12.h,
      Row(children: [
        Segmented<bool>(value: _painting, options: const [(true, 'Tô'), (false, 'Cuộn')], onChanged: (v) => setState(() => _painting = v)),
        const Spacer(),
        IconButton(tooltip: 'Thu nhỏ', icon: const Icon(Icons.zoom_out), onPressed: _zoom <= 0.4 ? null : () => setState(() => _zoom = math.max(0.4, _zoom - 0.2))),
        IconButton(tooltip: 'Phóng to', icon: const Icon(Icons.zoom_in), onPressed: _zoom >= 1.8 ? null : () => setState(() => _zoom = math.min(1.8, _zoom + 0.2))),
      ]),
      Text(
        '${brush == null ? 'Đang xoá ô' : 'Đang tô: ${brush.name.isEmpty ? '(chưa đặt tên)' : brush.name}'} · Tổng $seats ghế',
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.ink600),
      ),
      8.h,
      _HallCanvas(
        draft: d,
        zoom: _zoom,
        painting: _painting,
        onCell: _paint,
        onRow: (r) {
          for (var c = 0; c < d.cols; c++) {
            _paint((r, c));
          }
        },
      ),
      16.h,
      TextInput(label: 'Tên mẫu', maxLength: 80, hint: 'Nhập để lưu luôn thành mẫu dùng lại', value: _templateName, onChanged: (v) => setState(() => _templateName = v)),
      ErrorBox(error),
      if (_notice != null) Padding(padding: const EdgeInsets.only(top: 12), child: NoteBox(_notice!, tone: Tone.success)),
      12.h,
      Btn('Lưu sơ đồ', expand: true, busy: busy, onTap: _save),
    ];
  }

  Widget _stepper(String label, int value, ValueChanged<int> onChanged) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        FieldLabel(label),
        Row(children: [
          IconButton.filledTonal(icon: const Icon(Icons.remove, size: 18), tooltip: 'Giảm', onPressed: () => onChanged(value - 1)),
          Expanded(child: Text('$value', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
          IconButton.filledTonal(icon: const Icon(Icons.add, size: 18), tooltip: 'Tăng', onPressed: () => onChanged(value + 1)),
        ]),
      ]);

  Widget _zoneRow(HallDraft d, ZoneDraft z) {
    final on = _brush == z.key;
    return Container(
      key: ValueKey(z.key),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: on ? C.brand50 : Colors.white,
        border: Border.all(color: on ? C.brand400 : C.ink100, width: on ? 1.6 : 1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(children: [
        Row(children: [
          Semantics(
            button: true,
            label: 'Màu khu',
            child: GestureDetector(
              onTap: () async {
                final color = await showSheet<String>(context, (_) => _ColorSheet(z.color));
                if (color != null && mounted) _change(() => z.color = color);
              },
              child: Container(width: 34, height: 34, decoration: BoxDecoration(color: hexColor(z.color), borderRadius: BorderRadius.circular(8))),
            ),
          ),
          10.w,
          Expanded(child: TextInput(value: z.name, hint: 'Tên khu (VD: VIP)', onChanged: (v) => _change(() => z.name = v))),
          IconButton(
            tooltip: 'Xoá khu',
            icon: const Icon(Icons.delete_outline, color: C.red600, size: 20),
            onPressed: () => _change(() {
              d.zones.remove(z);
              d.cells.removeWhere((_, k) => k == z.key);
              if (on) _brush = null;
            }),
          ),
        ]),
        8.h,
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: TextInput(
              value: z.price,
              digits: true,
              maxLength: 10,
              hint: 'Giá (VND)',
              helper: z.price.isEmpty ? null : formatVnd(int.tryParse(z.price) ?? 0),
              onChanged: (v) => _change(() => z.price = v),
            ),
          ),
          if (z.standing) ...[
            8.w,
            Expanded(child: TextInput(value: z.capacity, digits: true, maxLength: 6, hint: 'Sức chứa', onChanged: (v) => _change(() => z.capacity = v))),
          ],
          8.w,
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Btn(on ? 'Đang tô' : (z.standing ? 'Tô vùng' : 'Tô ghế'), small: true, kind: on ? BtnKind.primary : BtnKind.secondary, onTap: () => setState(() => _brush = z.key)),
          ),
        ]),
        4.h,
        Align(
          alignment: Alignment.centerLeft,
          child: Muted(z.standing ? 'Khu đứng (không chia ghế) · ${d.countOf(z.key)} ô' : '${d.countOf(z.key)} ghế', size: 12, color: C.ink400),
        ),
      ]),
    );
  }
}

class _ColorSheet extends StatefulWidget {
  final String value;
  const _ColorSheet(this.value);
  @override
  State<_ColorSheet> createState() => _ColorSheetState();
}

class _ColorSheetState extends State<_ColorSheet> {
  late String _hex = widget.value.replaceFirst('#', '');
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const H2('Màu khu'),
        14.h,
        Wrap(spacing: 12, runSpacing: 12, children: [
          for (final c in zoneColors)
            GestureDetector(
              onTap: () => Navigator.pop(context, c),
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: hexColor(c),
                  borderRadius: BorderRadius.circular(10),
                  border: c == widget.value ? Border.all(color: C.ink900, width: 3) : null,
                ),
              ),
            ),
        ]),
        16.h,
        TextInput(label: 'Mã màu khác', value: _hex, maxLength: 6, prefix: const Center(widthFactor: 1, child: Text('  #')), onChanged: (v) => setState(() => _hex = v)),
        14.h,
        Btn('Dùng màu này', onTap: RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(_hex) ? () => Navigator.pop(context, '#${_hex.toLowerCase()}') : null),
      ]);
}

class _HallCanvas extends StatelessWidget {
  final HallDraft draft;
  final double zoom;
  final bool painting;
  final ValueChanged<Cell> onCell;
  final ValueChanged<int> onRow;
  const _HallCanvas({required this.draft, required this.zoom, required this.painting, required this.onCell, required this.onRow});

  @override
  Widget build(BuildContext context) {
    final step = 28 * zoom, side = 28 * zoom, top = 46 * zoom;
    Cell at(Offset p) => (((p.dy - top) / step).floor(), ((p.dx - side) / step).floor());
    void touch(Offset p, {required bool down}) {
      final (r, c) = at(p);
      if (c < 0) {
        if (down && r >= 0 && r < draft.rows) onRow(r);
      } else {
        onCell((r, c));
      }
    }

    Widget hall = CustomPaint(size: Size(side + draft.cols * step, top + draft.rows * step), painter: HallDraftPainter(draft, step, side, top, zoom));
    if (painting) {
      hall = Listener(
        onPointerDown: (e) => touch(e.localPosition, down: true),
        onPointerMove: (e) => touch(e.localPosition, down: false),
        child: RawGestureDetector(
          // Claims the drag at once, so the page and the grid don't scroll under the finger.
          gestures: {EagerGestureRecognizer: GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(EagerGestureRecognizer.new, (_) {})},
          child: hall,
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
      decoration: BoxDecoration(color: C.ink50, borderRadius: BorderRadius.circular(12)),
      child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: hall),
    );
  }
}

class HallDraftPainter extends CustomPainter {
  final HallDraft draft;
  final double step, side, top, zoom;
  HallDraftPainter(this.draft, this.step, this.side, this.top, this.zoom);

  void _text(Canvas canvas, String s, Offset center, double size, Color color, {double spacing = 0}) {
    final p = TextPainter(
      text: TextSpan(text: s, style: TextStyle(fontFamily: 'BeVietnamPro', fontSize: size, fontWeight: FontWeight.w700, color: color, letterSpacing: spacing)),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    p.paint(canvas, center - Offset(p.width / 2, p.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint();
    final line = Paint()..style = PaintingStyle.stroke;
    final hall = draft.cols * step;
    final stage = Rect.fromCenter(center: Offset(side + hall / 2, 14 * zoom), width: math.min(hall, math.max(120 * zoom, hall * 0.7)), height: 28 * zoom);
    canvas.drawRRect(
      RRect.fromRectAndCorners(stage, bottomLeft: Radius.circular(30 * zoom), bottomRight: Radius.circular(30 * zoom), topLeft: const Radius.circular(4), topRight: const Radius.circular(4)),
      fill..color = C.ink800,
    );
    _text(canvas, draft.stage.isEmpty ? _stage : draft.stage, stage.center, 10.5 * zoom, Colors.white, spacing: 2 * zoom);
    final zones = {for (final z in draft.zones) z.key: (hexColor(z.color), z.standing)};
    for (var r = 0; r < draft.rows; r++) {
      if (side > 0) _text(canvas, '${r + 1}', Offset(side / 2, top + (r + 0.5) * step), 10.5 * zoom, C.ink400);
      for (var c = 0; c < draft.cols; c++) {
        final rect = Rect.fromLTWH(side + c * step, top + r * step, step, step).deflate(1.5 * zoom);
        final shape = RRect.fromRectAndRadius(rect, Radius.circular(4 * zoom));
        final zone = zones[draft.cells[(r, c)]];
        if (zone == null) {
          canvas.drawRRect(shape, line..color = C.ink200..strokeWidth = 0.8);
        } else {
          final (color, standing) = zone;
          // A standing zone reads as one flat area, a seat as its own box.
          canvas.drawRRect(standing ? RRect.fromRectAndRadius(rect.inflate(1.5 * zoom), Radius.zero) : shape, fill..color = color.withValues(alpha: standing ? 0.33 : 0.67));
          if (!standing) canvas.drawRRect(shape, line..color = color..strokeWidth = 1.2);
        }
      }
    }
  }

  @override
  bool shouldRepaint(HallDraftPainter old) => true;
}

/// Pick a saved hall, enter each zone's price (and a standing zone's capacity), and the event gets that map;
/// or open it in the designer first.
class _TemplatePanel extends StatefulWidget {
  final String eventId;
  final ValueChanged<HallDraft> onApplied, onOpen;
  const _TemplatePanel({required this.eventId, required this.onApplied, required this.onOpen});
  @override
  State<_TemplatePanel> createState() => _TemplatePanelState();
}

class _TemplatePanelState extends State<_TemplatePanel> with QueryMixin, ActionMixin {
  String _picked = '';
  HallDraft? _draft;
  String _draftOf = '';
  String? _notice;

  Future<void> _apply() async {
    final d = _draft!;
    final ok = await act(() => eventsApi.saveSeatMap(widget.eventId, d.toPayload()), fallback: 'Không thể áp dụng mẫu.');
    if (!ok || !mounted) return;
    queries.invalidate('seat-layout/${widget.eventId}');
    queries.invalidate('event/${widget.eventId}');
    setState(() => _notice = 'Đã dùng mẫu cho sự kiện.');
    widget.onApplied(d);
  }

  Future<void> _remove() async {
    if (!await confirmDialog(context, 'Xoá mẫu này? Các sự kiện đã dùng mẫu không bị ảnh hưởng.', ok: 'Xoá')) return;
    if (!await act(() => eventsApi.removeTemplate(_picked), fallback: 'Không thể xoá mẫu.') || !mounted) return;
    queries.invalidate('seat-templates');
    setState(() {
      _picked = '';
      _draft = null;
      _notice = 'Đã xoá mẫu.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final list = query('seat-templates', eventsApi.templates);
    final template = query('seat-template/$_picked', () => eventsApi.template(_picked), enabled: _picked.isNotEmpty).data;
    if (template != null && _draftOf != _picked) {
      _draftOf = _picked;
      _draft = HallDraft.fromTemplate(asJ(template['data']));
    }
    final d = _picked.isEmpty ? null : _draft;
    final templates = list.data ?? const <SeatMapTemplateSummary>[];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Muted('Chọn một mẫu đã lưu, nhập giá cho từng khu rồi áp dụng. Mẫu chỉ có hình dạng sơ đồ và các loại ghế/khu, giá do bạn nhập cho từng sự kiện.'),
      12.h,
      if (list.isLoading)
        const Loading(height: 80)
      else if (templates.isEmpty)
        const NoteBox('Chưa có mẫu nào. Hãy chuyển sang "Tự vẽ sơ đồ", vẽ rồi đặt tên mẫu khi lưu.')
      else
        Row(children: [
          Expanded(
            child: SelectField<String>(
              value: _picked,
              options: [
                ('', '— Chọn mẫu —'),
                for (final t in templates) (t.id, '${t.name} · ${t.seats} ghế${t.standingAreas > 0 ? ' + ${t.standingAreas} khu đứng' : ''}'),
              ],
              onChanged: (v) => setState(() {
                _picked = v;
                _draft = null;
                _draftOf = '';
                _notice = null;
              }),
            ),
          ),
          IconButton(tooltip: 'Xoá mẫu', icon: const Icon(Icons.delete_outline, color: C.red600), onPressed: _picked.isEmpty || busy ? null : _remove),
        ]),
      if (_picked.isNotEmpty && d == null) const Loading(height: 120),
      if (d != null) ...[
        14.h,
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: C.ink50, borderRadius: BorderRadius.circular(12)),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: CustomPaint(size: Size(d.cols * 14.0, 23 + d.rows * 14.0), painter: HallDraftPainter(d, 14, 0, 23, 0.5)),
          ),
        ),
        14.h,
        const FieldLabel('Giá vé từng khu'),
        for (final z in d.zones)
          Padding(
            key: ValueKey(z.key),
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(width: 18, height: 18, decoration: BoxDecoration(color: hexColor(z.color), borderRadius: BorderRadius.circular(4))),
                8.w,
                Expanded(child: Text(z.name, style: const TextStyle(fontWeight: FontWeight.w600, color: C.ink800))),
                Muted(z.standing ? 'Khu đứng' : '${d.countOf(z.key)} ghế', size: 12.5),
              ]),
              6.h,
              Row(children: [
                Expanded(child: TextInput(value: z.price, digits: true, maxLength: 10, hint: 'Giá (VND)', onChanged: (v) => setState(() => z.price = v))),
                if (z.standing) ...[
                  8.w,
                  Expanded(child: TextInput(value: z.capacity, digits: true, maxLength: 6, hint: 'Sức chứa', onChanged: (v) => setState(() => z.capacity = v))),
                ],
              ]),
            ]),
          ),
        6.h,
        Row(children: [
          Expanded(child: Btn('Mở để chỉnh sửa', kind: BtnKind.secondary, expand: true, onTap: () => widget.onOpen(d))),
          10.w,
          Expanded(child: Btn('Dùng mẫu', expand: true, busy: busy, onTap: _apply)),
        ]),
      ],
      ErrorBox(error),
      if (_notice != null && error == null) Padding(padding: const EdgeInsets.only(top: 12), child: NoteBox(_notice!, tone: Tone.success)),
    ]);
  }
}
