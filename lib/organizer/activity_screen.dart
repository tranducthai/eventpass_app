import 'dart:convert';

import 'package:flutter/material.dart';

import '../core/api_client.dart';
import '../core/apis.dart';
import '../core/auth.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../core/query.dart';
import '../core/theme.dart';
import '../widgets/ui.dart';

const _sourceLabels = {'event': 'Sự kiện', 'booking': 'Giao dịch', 'payment': 'Thanh toán', 'ticket': 'Vé'};
const _sourceTones = {'event': Tone.brand, 'booking': Tone.success, 'payment': Tone.gold, 'ticket': Tone.warning};
const _views = [
  ('Tất cả', ['event', 'booking', 'payment', 'ticket']),
  ('Quản lý sự kiện', ['event']),
  ('Mua vé & thanh toán', ['booking', 'payment']),
  ('Vé & check-in', ['ticket']),
];

class _Source {
  final buffer = <ActivityLog>[]; // fetched, not shown yet
  String? cursor, error;
  bool exhausted = false;
}

/// Who changed the event, who bought, canceled and checked in. Each service keeps its own log: their pages are
/// merged by time, and an item is shown only once every service that may still have newer ones has been asked.
class EventActivityScreen extends StatefulWidget {
  final String eventId;
  const EventActivityScreen({super.key, required this.eventId});
  @override
  State<EventActivityScreen> createState() => _EventActivityScreenState();
}

class _EventActivityScreenState extends State<EventActivityScreen> with QueryMixin {
  static const _pageSize = 30;
  int _view = 0;
  Map<String, _Source> _sources = {};
  List<ActivityLog> _items = [];
  bool _loading = false, _hasMore = true;
  int _generation = 0;
  final _open = <String>{};

  @override
  void initState() {
    super.initState();
    _reset();
  }

  Future<void> _reset() {
    _generation++;
    _sources = {for (final s in _views[_view].$2) s: _Source()};
    _items = [];
    _hasMore = true;
    return _more();
  }

  static bool _newer(ActivityLog a, ActivityLog b) => a.createdAt != b.createdAt ? a.createdAt.compareTo(b.createdAt) > 0 : a.id.compareTo(b.id) > 0;

  Future<void> _more() async {
    final gen = _generation;
    final sources = _sources;
    if (mounted) setState(() => _loading = true);
    final out = <ActivityLog>[];
    List<_Source> live() => sources.values.where((s) => !s.exhausted || s.buffer.isNotEmpty).toList();
    // Refill the dry ones, merge, repeat: a source draining mid-merge would otherwise cut the page short.
    for (var round = 0; round < 10 && live().isNotEmpty && out.length < _pageSize; round++) {
      await Future.wait([
        for (final e in sources.entries)
          if (!e.value.exhausted && e.value.buffer.isEmpty) _fill(e.key, e.value),
      ]);
      if (gen != _generation || !mounted) return; // another view was picked meanwhile
      while (out.length < _pageSize) {
        final candidates = live();
        if (candidates.isEmpty || candidates.any((s) => s.buffer.isEmpty)) break;
        final best = candidates.reduce((a, b) => _newer(b.buffer.first, a.buffer.first) ? b : a);
        out.add(best.buffer.removeAt(0));
      }
    }
    setState(() {
      _items = [..._items, ...out];
      _hasMore = live().isNotEmpty;
      _loading = false;
    });
  }

  Future<void> _fill(String name, _Source s) async {
    try {
      final (rows, next) = await fetchEventActivity(name, widget.eventId, s.cursor, _pageSize);
      s.buffer.addAll(rows);
      s.cursor = next;
      s.exhausted = next == null;
    } catch (e) {
      // A service that is down is reported and left out instead of blanking the whole list.
      s.exhausted = true;
      s.error = errorText(e, 'lỗi không xác định');
    }
  }

  @override
  Widget build(BuildContext context) {
    final event = query('event/${widget.eventId}', () => eventsApi.getById(widget.eventId)).data;
    return Scaffold(
      appBar: AppBar(title: const Text('Nhật ký sự kiện')),
      body: PageList(onRefresh: _reset, children: [
        if (event != null) ...[Text(event.title, style: const TextStyle(fontWeight: FontWeight.w700, color: C.ink800)), 12.h],
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (i, (label, _)) in _views.indexed)
            PillChip(label, selected: i == _view, onTap: () {
              _view = i;
              _reset();
            }),
        ]),
        14.h,
        for (final e in _sources.entries)
          if (e.value.error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: NoteBox('Không tải được nhật ký mục "${_sourceLabels[e.key]}" (${e.value.error}) — danh sách bên dưới có thể thiếu.', tone: Tone.warning),
            ),
        if (_items.isEmpty && !_loading) const EmptyState('Chưa có hoạt động nào', icon: Icons.history),
        if (_items.isNotEmpty) AppCard(padding: EdgeInsets.zero, child: Column(children: [for (final log in _items) _row(log)])),
        if (_loading)
          const Loading(height: 100)
        else if (_hasMore && _items.isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: 16), child: Center(child: Btn('Tải thêm', kind: BtnKind.secondary, onTap: _more))),
      ]),
    );
  }

  Widget _row(ActivityLog log) {
    final alert = log.action.endsWith('_failed') || log.action.endsWith('_rejected');
    const roles = {'CUSTOMER': 'Khách', 'ORGANIZER': 'BTC', 'ADMIN': 'Admin', 'SYSTEM': 'Hệ thống'};
    final actor = log.actorId == 'system'
        ? 'Hệ thống'
        : log.actorId == 'anonymous'
            ? 'Không xác định'
            : log.actorId == auth.userId
                ? 'Bạn'
                : '${roles[log.actorRole] ?? 'Người dùng'} #${log.actorId.length > 8 ? log.actorId.substring(0, 8) : log.actorId}';
    final key = '${log.source}:${log.id}';
    final open = _open.contains(key);
    final time = toDate(log.createdAt);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: alert ? C.red50 : null, border: const Border(bottom: BorderSide(color: C.ink100))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (time != null) Muted(formatDateTime(time), size: 12, color: C.ink400),
        3.h,
        Text(log.summary, style: TextStyle(color: alert ? C.red700 : C.ink800, fontWeight: alert ? FontWeight.w600 : FontWeight.w400)),
        6.h,
        Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          AppBadge(_sourceLabels[log.source] ?? log.source, tone: _sourceTones[log.source] ?? Tone.neutral),
          Muted(actor, size: 12.5),
          if (log.metadata.isNotEmpty || log.ip != null)
            LinkText(open ? 'Ẩn chi tiết' : 'Chi tiết', size: 12.5, color: C.ink500, onTap: () => setState(() => open ? _open.remove(key) : _open.add(key))),
        ]),
        if (open)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: C.ink50, borderRadius: BorderRadius.circular(8)),
            child: Text(
              [
                if (log.ip != null) 'IP: ${log.ip}',
                if (log.userAgent != null) 'Thiết bị: ${log.userAgent}',
                if (log.metadata.isNotEmpty) const JsonEncoder.withIndent(' ').convert(log.metadata),
              ].join('\n'),
              style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5, color: C.ink600),
            ),
          ),
      ]),
    );
  }
}
