import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/api_client.dart';
import '../core/apis.dart';
import '../core/files.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../core/query.dart';
import '../core/theme.dart';
import '../widgets/ui.dart';
import 'dashboard_screen.dart';

enum _Tab { upcoming, past, pending, closed }

/// Status decides the tab first; only a published event is split by its end time.
_Tab _tabOf(EventItem e, DateTime now) => switch (e.status) {
      'DRAFT' || 'PENDING_APPROVAL' => _Tab.pending,
      'REJECTED' || 'CANCELED' => _Tab.closed,
      _ => e.end.isBefore(now) ? _Tab.past : _Tab.upcoming,
    };

Tone eventTone(EventItem e) => switch (e.status) {
      'PUBLISHED' => e.isPublic ? Tone.success : Tone.warning,
      'PENDING_APPROVAL' => Tone.warning,
      'REJECTED' || 'CANCELED' => Tone.danger,
      _ => Tone.neutral,
    };

class OrganizerEventsScreen extends StatefulWidget {
  const OrganizerEventsScreen({super.key});
  @override
  State<OrganizerEventsScreen> createState() => _OrganizerEventsScreenState();
}

class _OrganizerEventsScreenState extends State<OrganizerEventsScreen> with QueryMixin, ActionMixin {
  static const _pageSize = 6;
  _Tab _tab = _Tab.upcoming;
  String _term = '';
  int _page = 1;

  bool _matches(EventItem e) {
    final n = _term.trim().toLowerCase();
    return n.isEmpty || e.title.toLowerCase().contains(n) || e.venueName.toLowerCase().contains(n);
  }

  /// Every event of every tab (the search still applies), with its status as a column.
  Future<void> _export() async {
    final ok = await act(() async {
      final all = <EventItem>[];
      for (var page = 1;; page++) {
        final p = await eventsApi.myEvents(page: page);
        all.addAll(p.data);
        if (p.data.length < 100 || all.length >= p.total) break;
      }
      if (!mounted) return;
      const modes = {'GENERAL': 'Vé thường', 'SEATMAP': 'Sơ đồ ghế', 'FREE_ENTRY': 'Vào cửa tự do'};
      await shareCsv(context, 'su-kien', [
        'Mã sự kiện', 'Tên sự kiện', 'Danh mục', 'Trạng thái', 'Bắt đầu', 'Kết thúc', 'Hình thức', 'Địa điểm', 'Địa chỉ', 'Tỉnh/thành',
        'Loại vé', 'Vé đã bán', 'Tổng số vé', 'Mở bán', 'Đóng bán', 'Yêu cầu hủy lúc', 'Lý do từ chối / hủy', 'Ngày tạo', //
      ], [
        for (final e in all.where(_matches))
          [
            e.id, e.title, e.category?.name, e.statusLabel, csvDate(e.start), csvDate(e.end), e.isOnline ? 'Online' : 'Trực tiếp', e.venueName, e.venueAddress, e.province,
            modes[e.ticketMode], e.isFreeEntry ? '' : e.ticketsSold, e.isFreeEntry ? '' : e.ticketsTotal, csvDate(e.salesStart), csvDate(e.salesEnd), csvDate(e.cancelRequestedAt),
            switch (e.status) { 'REJECTED' => e.rejectedReason, 'CANCELED' => e.cancelReason, _ => e.cancelRequestReason }, csvDate(e.createdAt), //
          ],
      ]);
    }, fallback: 'Không xuất được danh sách.');
    if (!ok && mounted) toast(context, error ?? 'Không xuất được danh sách.');
  }

  @override
  Widget build(BuildContext context) {
    // An organizer runs tens of events, not thousands: fetched once, filtered here.
    final q = query('events/mine', () => eventsApi.myEvents());
    final all = q.data?.data ?? const <EventItem>[];
    final now = DateTime.now();
    final matches = all.where(_matches).toList();
    final rows = matches.where((e) => _tabOf(e, now) == _tab).toList()
      ..sort((a, b) => _tab == _Tab.upcoming ? a.start.compareTo(b.start) : b.start.compareTo(a.start));
    final pages = rows.isEmpty ? 1 : (rows.length / _pageSize).ceil();
    final page = _page > pages ? pages : _page;
    int count(_Tab t) => matches.where((e) => _tabOf(e, now) == t).length;

    return Scaffold(
      appBar: organizerAppBar(context, 'Sự kiện của tôi', actions: [
        if (all.isNotEmpty) IconButton(tooltip: 'Xuất CSV', icon: const Icon(Icons.ios_share), onPressed: busy ? null : _export),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: C.brand500,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Tạo sự kiện'),
        onPressed: () => context.push('/organization/events/new'),
      ),
      body: PageList(padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), onRefresh: q.refetch, children: [
        TextInput(
          value: _term,
          hint: 'Tìm kiếm sự kiện',
          prefix: const Icon(Icons.search, size: 20),
          onChanged: (v) => setState(() {
            _term = v;
            _page = 1;
          }),
        ),
        12.h,
        Segmented<_Tab>(
          value: _tab,
          options: [
            (_Tab.upcoming, 'Sắp tới ${count(_Tab.upcoming)}'),
            (_Tab.past, 'Đã qua ${count(_Tab.past)}'),
            (_Tab.pending, 'Chờ duyệt ${count(_Tab.pending)}'),
            (_Tab.closed, 'Từ chối / Đã hủy ${count(_Tab.closed)}'),
          ],
          onChanged: (t) => setState(() {
            _tab = t;
            _page = 1;
          }),
        ),
        16.h,
        if (q.isLoading)
          const Loading()
        else if (q.isError)
          LoadError(message: errorText(q.error), onRetry: q.refetch)
        else if (all.isEmpty)
          const EmptyState('Chưa có sự kiện nào', description: 'Tạo sự kiện đầu tiên để bắt đầu bán vé.', icon: Icons.event_outlined)
        else if (rows.isEmpty)
          EmptyState(_term.trim().isEmpty ? 'Không có sự kiện nào trong mục này' : 'Không có sự kiện nào phù hợp')
        else
          for (final e in rows.skip((page - 1) * _pageSize).take(_pageSize)) Padding(padding: const EdgeInsets.only(bottom: 14), child: _EventCard(e)),
        Pager(page: page, pages: pages, onChanged: (p) => setState(() => _page = p)),
      ]),
    );
  }
}

class _EventCard extends StatelessWidget {
  final EventItem e;
  const _EventCard(this.e);

  @override
  Widget build(BuildContext context) {
    final base = '/organization/events/${e.id}';
    final place = e.isOnline ? 'Online' : [e.venueName, e.province ?? ''].where((s) => s.isNotEmpty).join(' · ');
    Widget line(IconData icon, String text, Color color) => Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Row(children: [
            Icon(icon, size: 16, color: color),
            6.w,
            Expanded(child: Text(text, style: TextStyle(fontSize: 13, color: color, fontWeight: FontWeight.w500))),
          ]),
        );
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InkWell(
          onTap: () => context.push(base),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AspectRatio(
              aspectRatio: 16 / 8,
              child: NetImage(e.bannerUrl, fallback: Container(color: C.ink100, alignment: Alignment.center, child: const Muted('Chưa có ảnh bìa', color: C.ink400))),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                AppBadge(e.statusLabel, tone: eventTone(e)),
                7.h,
                Text(e.title, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: C.ink900, height: 1.35)),
                line(Icons.calendar_month_outlined, formatDateTime(e.start), C.brand600),
                line(Icons.place_outlined, place, C.ink600),
                if (e.status == 'REJECTED' && e.rejectedReason != null)
                  Padding(padding: const EdgeInsets.only(top: 6), child: Text('Lý do từ chối: ${e.rejectedReason}', style: const TextStyle(color: C.red600, fontSize: 13))),
                if (!e.isFreeEntry && e.ticketsTotal > 0) ...[
                  10.h,
                  Muted('Đã bán ${formatNumber(e.ticketsSold)}/${formatNumber(e.ticketsTotal)} vé', size: 12.5),
                  4.h,
                  ProgressLine(e.ticketsSold / e.ticketsTotal, color: C.brand500, height: 6),
                ],
              ]),
            ),
          ]),
        ),
        // Once submitted for approval, an event is edited by the admin only.
        if (e.organizerCanEdit)
          Container(
            decoration: const BoxDecoration(color: C.ink50, border: Border(top: BorderSide(color: C.ink100))),
            child: Row(children: [
              if (!e.isFreeEntry) _action(context, e.isSeatMap ? 'Sơ đồ ghế' : 'Loại vé', '$base/setup?buoc=2'),
              _action(context, 'Chỉnh sửa', '$base/setup'),
            ]),
          ),
      ]),
    );
  }

  Widget _action(BuildContext context, String label, String path) => Expanded(
        child: InkWell(
          onTap: () => context.push(path),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(label, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w600, color: C.ink600, fontSize: 13.5)),
          ),
        ),
      );
}
