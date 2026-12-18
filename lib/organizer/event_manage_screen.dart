import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/api_client.dart';
import '../core/apis.dart';
import '../core/files.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../core/query.dart';
import '../core/theme.dart';
import '../core/validation.dart';
import '../widgets/content.dart';
import '../widgets/image_fields.dart';
import '../widgets/ui.dart';
import 'events_screen.dart';
import 'rich_editor.dart';
import 'seat_designer.dart';
import 'ticket_setup.dart';

/// One event of the organizer: status and submission, what buyers read, sales, sold tickets, cancellation, and
/// (while it is a draft or was sent back) the editors.
class EventManageScreen extends StatefulWidget {
  final String id;
  const EventManageScreen({super.key, required this.id});
  @override
  State<EventManageScreen> createState() => _EventManageScreenState();
}

class _EventManageScreenState extends State<EventManageScreen> with QueryMixin, ActionMixin {
  Future<void> _submit() async {
    if (!await act(() => eventsApi.submit(widget.id), fallback: 'Không thể gửi duyệt.')) return;
    queries.invalidate('event/${widget.id}');
    queries.invalidate('events');
    if (mounted) toast(context, 'Đã gửi sự kiện để duyệt');
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.id;
    final q = query('event/$id', () => eventsApi.getById(id));
    final e = q.data;
    if (e == null) {
      return Scaffold(appBar: AppBar(), body: q.isError ? LoadError(message: errorText(q.error), onRetry: q.refetch) : const Loading());
    }
    final canEdit = e.organizerCanEdit; // from submission on, every change is the admin's
    return Scaffold(
      appBar: AppBar(title: const Text('Quản lý sự kiện'), actions: [
        IconButton(tooltip: 'Nhật ký sự kiện', icon: const Icon(Icons.history), onPressed: () => context.push('/organization/events/$id/activity')),
      ]),
      body: PageList(
        onRefresh: () async {
          queries.invalidate('event-buyers/$id');
          queries.invalidate('event-tickets/$id');
          await q.refetch();
        },
        children: [
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              AppBadge(e.statusLabel, tone: eventTone(e)),
              8.h,
              H1(e.title),
              4.h,
              Muted('${formatDateTime(e.start)} · ${e.venueName}'),
              if (e.status == 'REJECTED' && e.rejectedReason != null) ...[10.h, NoteBox('Lý do từ chối: ${e.rejectedReason}', tone: Tone.danger)],
              ErrorBox(error),
              if (canEdit) ...[
                14.h,
                Btn('Gửi duyệt sự kiện', expand: true, busy: busy, onTap: _submit),
                10.h,
                Btn('Thiết lập theo từng bước', kind: BtnKind.secondary, expand: true, onTap: () => context.push('/organization/events/$id/setup')),
              ],
            ]),
          ),
          14.h,
          _Overview(e),
          _SoldTickets(event: e),
          if (e.status == 'CANCELED' || (e.status == 'PUBLISHED' && e.cancelRequestedAt != null)) ...[14.h, _Lifecycle(e)],
          if (canEdit) ...[
            14.h,
            _DetailsEditor(e, key: ValueKey(e.id)),
            14.h,
            if (e.ticketMode == 'GENERAL') ...[ShowtimeManager(e), 14.h, TicketTypeManager(e)],
            if (e.isSeatMap) SeatMapDesigner(e.id),
            if (e.isFreeEntry) const AppCard(child: Muted('Sự kiện vào cửa tự do — không có vé hay sơ đồ ghế để thiết lập.')),
            if (categorySupportsLineup(e.category?.slug)) ...[14.h, LineupManager(event: e)],
          ],
        ],
      ),
    );
  }
}

/// The event as buyers read it, with what has been sold per category.
class _Overview extends StatelessWidget {
  final EventItem e;
  const _Overview(this.e);

  @override
  Widget build(BuildContext context) {
    final hasPage = e.isPublic && (e.status == 'PUBLISHED' || e.status == 'CANCELED');
    Widget part(String title, Widget child) => Padding(
          padding: const EdgeInsets.only(top: 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700, color: C.ink700)),
            8.h,
            child,
          ]),
        );
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (e.image != null) AspectRatio(aspectRatio: 16 / 7, child: NetImage(e.image)),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const H2('Thông tin sự kiện'),
            6.h,
            if (hasPage)
              LinkText('Xem trang công khai →', size: 13, onTap: () => context.push('/events/${e.id}'))
            else
              const Muted('Chưa có trang công khai — sự kiện chưa hiện với người mua.', color: C.ink400),
            8.h,
            InfoLine('Thời gian', formatDateTimeRange(e.start, e.end)),
            InfoLine('Địa điểm', e.isOnline ? 'Sự kiện trực tuyến · ${e.venueName}' : '${e.venueName} · ${e.venueAddress}'),
            if (e.category != null) InfoLine('Danh mục', e.category!.name),
            if (e.salesStart != null) InfoLine('Mở bán', formatDateTime(e.salesStart!)),
            if (e.salesEnd != null) InfoLine('Ngừng bán', formatDateTime(e.salesEnd!)),
            if (e.minAge != null) InfoLine('Độ tuổi', 'Từ ${e.minAge} tuổi'),
            if (e.lineup.isNotEmpty) InfoLine('Nghệ sĩ', e.lineup.map((a) => a.name).join(', ')),
            part('Giới thiệu', (e.description ?? '').isEmpty ? const Muted('Chưa có nội dung giới thiệu.') : RichContent(e.description!)),
            part('Thông tin vé — đã bán theo hạng', _SalesBreakdown(e)),
            if (e.galleryUrls.isNotEmpty) part('Ảnh minh họa', ImageGallery(e.galleryUrls)),
            if (e.zoneMapUrl != null)
              part('Sơ đồ khu vực', GestureDetector(onTap: () => openImages(context, [e.zoneMapUrl!]), child: NetImage(e.zoneMapUrl, fit: BoxFit.contain, radius: 12))),
            if ((e.organizerName ?? '').isNotEmpty || (e.organizerDescription ?? '').isNotEmpty)
              part(
                'Ban tổ chức',
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if ((e.organizerName ?? '').isNotEmpty) Text(e.organizerName!, style: const TextStyle(fontWeight: FontWeight.w600, color: C.ink900)),
                  if ((e.organizerDescription ?? '').isNotEmpty) RichContent(e.organizerDescription!),
                ]),
              ),
            if ((e.terms ?? '').isNotEmpty) part('Điều khoản', RichContent(e.terms!)),
          ]),
        ),
      ]),
    );
  }
}

class _SaleRow {
  final String name;
  final num price;
  final int? sold; // null when it can't be read right now
  final int total;
  final String? showtimeId;
  _SaleRow(this.name, this.price, this.sold, this.total, [this.showtimeId]);
}

/// One row per ticket type (per showtime), or per zone of the seat map.
class _SalesBreakdown extends StatefulWidget {
  final EventItem event;
  const _SalesBreakdown(this.event);
  @override
  State<_SalesBreakdown> createState() => _SalesBreakdownState();
}

class _SalesBreakdownState extends State<_SalesBreakdown> with QueryMixin {
  @override
  Widget build(BuildContext context) {
    final e = widget.event;
    if (e.isFreeEntry) return const Muted('Sự kiện vào cửa tự do — không có hạng vé.');
    final layout = query('seat-layout/${e.id}', () => eventsApi.seatLayout(e.id), enabled: e.isSeatMap, retries: 0).data;
    final state = query('seat-state/${e.id}', () => eventsApi.seatState(e.id), enabled: e.isSeatMap, retries: 0).data;
    final rows = e.isSeatMap
        ? [
            for (final z in layout?.zones ?? const <LayoutZone>[])
              z.isGeneral
                  ? _SaleRow('${z.name} (khu đứng)', z.price, e.tier(z.ticketTypeId)?.sold, e.tier(z.ticketTypeId)?.total ?? z.capacity ?? 0)
                  : _SaleRow(z.name, z.price, state == null ? null : z.seats.where((s) => state[s.id] == 'BOOKED').length, z.seats.length),
          ]
        : [for (final t in e.ticketTypes) _SaleRow(t.name, t.price, t.sold, t.total, t.showtimeId)];
    if (rows.isEmpty) return const Muted('Chưa có hạng vé nào.');

    final groups = <(String?, List<_SaleRow>)>[];
    if (e.isSeatMap || e.showtimes.isEmpty) {
      groups.add((null, rows));
    } else {
      final shows = [...e.showtimes]..sort((a, b) => a.start.compareTo(b.start));
      for (final (i, s) in shows.indexed) {
        groups.add(('Buổi ${i + 1} · ${formatDateTimeRange(s.start, s.end)}', rows.where((r) => r.showtimeId == s.id).toList()));
      }
      final loose = rows.where((r) => !shows.any((s) => s.id == r.showtimeId)).toList();
      if (loose.isNotEmpty) groups.add(('Chưa gắn buổi', loose));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Muted('Tổng ${formatNumber(rows.fold<int>(0, (n, r) => n + (r.sold ?? 0)))}/${formatNumber(rows.fold<int>(0, (n, r) => n + r.total))} vé'),
      for (final (title, list) in groups) ...[
        if (title != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.ink800))),
        if (list.isEmpty) const Muted('Buổi này chưa có hạng vé.'),
        for (final r in list)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Column(children: [
              Row(children: [
                Expanded(
                  child: Text.rich(TextSpan(children: [
                    TextSpan(text: r.name, style: const TextStyle(fontWeight: FontWeight.w600, color: C.ink900)),
                    TextSpan(text: '  ${r.price == 0 ? 'Miễn phí' : formatVnd(r.price)}', style: const TextStyle(color: C.ink400, fontSize: 13)),
                  ])),
                ),
                Muted('${r.sold == null ? '—' : formatNumber(r.sold!)}/${formatNumber(r.total)} vé'),
              ]),
              5.h,
              ProgressLine(r.total == 0 ? 0 : (r.sold ?? 0) / r.total),
            ]),
          ),
      ],
    ]);
  }
}

enum _Check { checked, waiting, dead, issuing }

class _Sold {
  final EventBuyerOrder order;
  final OrderItem item;
  final Ticket? ticket;
  final String label;
  _Sold(this.order, this.item, this.ticket, this.label);

  /// Booking's view of the ticket, whatever ticket-service still says. A paid ticket is canceled once its money was
  /// refunded, so both read "Đã hủy".
  String? get deadReason => item.canceled || item.refunded
      ? 'Đã hủy'
      : item.transferred
          ? 'Đã bán lại'
          : ticket?.status == 'CANCELED'
              ? 'Đã hủy'
              : null;

  /// Still valid, but its holder asked to cancel and an admin hasn't decided yet.
  bool get cancelRequested => deadReason == null && item.cancelRequestedAt != null;

  _Check get check => deadReason != null
      ? _Check.dead
      : ticket?.checkedInAt != null
          ? _Check.checked
          : ticket == null
              ? _Check.issuing // paid, but the ticket hasn't been issued yet
              : _Check.waiting;

  String get code {
    final id = ticket?.id.replaceAll('-', '') ?? '';
    return id.isEmpty ? '—' : id.substring(0, id.length < 8 ? id.length : 8).toUpperCase();
  }
}

/// Sold tickets with their holder and check-in state. Refreshes by itself while the gate is admitting people.
class _SoldTickets extends StatefulWidget {
  final EventItem event;
  const _SoldTickets({required this.event});
  @override
  State<_SoldTickets> createState() => _SoldTicketsState();
}

class _SoldTicketsState extends State<_SoldTickets> with QueryMixin {
  static const _page = 20;
  String _q = '';
  String _filter = 'all';
  int _shown = _page;

  @override
  Widget build(BuildContext context) {
    final e = widget.event;
    final orders = query('event-buyers/${e.id}', () => bookingApi.eventBuyers(e.id), retries: 0).data ?? const <EventBuyerOrder>[];
    final tickets = query('event-tickets/${e.id}', () => ticketsApi.ofEvent(e.id),
                enabled: orders.isNotEmpty, retries: 0, interval: (_) => const Duration(seconds: 30))
            .data ??
        const <Ticket>[];
    final seated = orders.any((o) => o.items.any((i) => i.seatId != null));
    final layout = query('seat-layout/${e.id}', () => eventsApi.seatLayout(e.id), enabled: seated, staleTime: const Duration(minutes: 5), retries: 0).data;
    if (orders.isEmpty) return const SizedBox.shrink();

    final byItem = {for (final t in tickets) t.orderItemId: t};
    final rows = [for (final o in orders) for (final i in o.items) _Sold(o, i, byItem[i.id], orderItemLabel(i, e, layout))]
      ..sort((a, b) => b.order.createdAt.compareTo(a.order.createdAt));
    final live = rows.where((r) => r.check != _Check.dead).toList();
    final checked = live.where((r) => r.check == _Check.checked).length;
    final requested = rows.where((r) => r.cancelRequested).length;
    final needle = _q.trim().toLowerCase();
    final list = rows.where((r) {
      if (_filter == 'checked' && r.check != _Check.checked) return false;
      if (_filter == 'waiting' && r.check != _Check.waiting && r.check != _Check.issuing) return false;
      if (_filter == 'requested' && !r.cancelRequested) return false;
      return needle.isEmpty ||
          [r.order.fullName, r.order.email, r.order.phone, r.order.orderId, r.label, r.code].any((v) => v?.toLowerCase().contains(needle) ?? false);
    }).toList();

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Expanded(child: H2('Danh sách vé đã mua')),
            IconButton(
              tooltip: 'Xuất CSV',
              icon: const Icon(Icons.ios_share, size: 20),
              onPressed: () => shareCsv(context, 've-da-mua-${e.id.substring(0, 8)}', [
                'Mã vé', 'Vé', 'Họ tên', 'Email', 'Số điện thoại', 'Mã giao dịch', 'Ngày mua', 'Trạng thái vé', 'Check-in lúc', //
              ], [
                for (final r in list)
                  [
                    r.code, r.label, r.order.fullName, r.order.email, r.order.phone, r.order.orderId, csvDate(r.order.createdAt),
                    r.deadReason ?? (r.check == _Check.issuing ? 'Đang xuất vé' : r.cancelRequested ? 'Hợp lệ · đang yêu cầu hủy' : 'Hợp lệ'), csvDate(r.ticket?.checkedInAt), //
                  ],
              ]),
            ),
          ]),
          Muted('${live.length} vé hợp lệ · $checked đã check-in · ${live.length - checked} chưa check-in${requested > 0 ? ' · $requested đang yêu cầu hủy' : ''}${rows.length > live.length ? ' · ${rows.length - live.length} vé đã hủy' : ''}'),
          10.h,
          if (live.isNotEmpty) ProgressLine(checked / live.length, color: C.green500),
          14.h,
          Segmented<String>(
            value: _filter,
            options: [
              ('all', 'Tất cả vé ${rows.length}'),
              ('checked', 'Đã check-in $checked'),
              ('waiting', 'Chưa check-in ${live.length - checked}'),
              if (requested > 0 || _filter == 'requested') ('requested', 'Đang yêu cầu hủy $requested'),
            ],
            onChanged: (v) => setState(() => _filter = v),
          ),
          10.h,
          TextInput(value: _q, hint: 'Tìm theo tên, email, số điện thoại, mã vé…', prefix: const Icon(Icons.search, size: 20), onChanged: (v) => setState(() => _q = v)),
          8.h,
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Muted(needle.isNotEmpty
                  ? 'Không có vé nào khớp từ khóa'
                  : _filter == 'checked'
                      ? 'Chưa có vé nào check-in'
                      : _filter == 'requested'
                          ? 'Không có vé nào đang yêu cầu hủy'
                          : 'Không còn vé nào chưa check-in'),
            ),
          for (final r in list.take(_shown)) _row(r),
          if (list.length > _shown) Center(child: LinkText('Xem thêm ${list.length - _shown} vé', onTap: () => setState(() => _shown += _page))),
        ]),
      ),
    );
  }

  Widget _row(_Sold r) {
    final dead = r.check == _Check.dead;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.ink100))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(r.order.fullName ?? '—', style: TextStyle(fontWeight: FontWeight.w600, color: dead ? C.ink400 : C.ink900)),
            Muted([r.order.email ?? r.order.userId, if (r.order.phone != null) r.order.phone!].join(' · '), size: 12.5),
            Text('${r.label} · ${r.code}', style: TextStyle(fontSize: 12.5, color: dead ? C.ink400 : C.ink700, decoration: dead ? TextDecoration.lineThrough : null)),
            Muted('Mua ${formatDateTime(r.order.createdAt)}', size: 12, color: C.ink400),
          ]),
        ),
        10.w,
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          switch (r.check) {
            _Check.checked => const AppBadge('Đã check-in', tone: Tone.success),
            _Check.waiting => const AppBadge('Chưa check-in'),
            _Check.issuing => const AppBadge('Đang xuất vé'),
            _Check.dead => AppBadge(r.deadReason ?? 'Đã hủy', tone: Tone.danger),
          },
          if (r.cancelRequested) const Padding(padding: EdgeInsets.only(top: 4), child: AppBadge('Đang yêu cầu hủy', tone: Tone.warning)),
          if (r.ticket?.checkedInAt != null) Muted(formatDateTime(r.ticket!.checkedInAt!), size: 11.5),
        ]),
      ]),
    );
  }
}

/// What became of the event: canceled, or a cancellation waiting for an admin. Organizers don't cancel here,
/// exactly like on the website.
class _Lifecycle extends StatelessWidget {
  final EventItem e;
  const _Lifecycle(this.e);

  @override
  Widget build(BuildContext context) {
    if (e.status == 'CANCELED') {
      return AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Sự kiện đã bị hủy', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: C.red700)),
          6.h,
          Text('${e.canceledAt == null ? '' : 'Lúc ${formatDateTime(e.canceledAt!)}. '}Lý do: ${e.cancelReason ?? '—'}. Toàn bộ vé đã bị vô hiệu.'),
        ]),
      );
    }
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const H2('Hủy sự kiện'),
        if (e.postponedAt != null) Muted('Đã dời lịch lúc ${formatDateTime(e.postponedAt!)}.'),
        10.h,
        NoteBox(
          'Đã gửi yêu cầu hủy lúc ${formatDateTime(e.cancelRequestedAt!)} — đang chờ quản trị viên duyệt. Sự kiện đã ngừng bán vé.\nLý do: ${e.cancelRequestReason ?? ''}',
          tone: Tone.warning,
        ),
      ]),
    );
  }
}

/// The descriptive half of an event: none of it changes what a buyer paid for.
class _DetailsEditor extends StatefulWidget {
  final EventItem event;
  const _DetailsEditor(this.event, {super.key});
  @override
  State<_DetailsEditor> createState() => _DetailsEditorState();
}

class _DetailsEditorState extends State<_DetailsEditor> with ActionMixin {
  late final _f = <String, String>{
    'description': widget.event.description ?? '',
    'organizerName': widget.event.organizerName ?? '',
    'organizerLogoUrl': widget.event.organizerLogoUrl ?? '',
    'organizerDescription': widget.event.organizerDescription ?? '',
    'terms': widget.event.terms ?? '',
    'zoneMapUrl': widget.event.zoneMapUrl ?? '',
    'minAge': widget.event.minAge == null ? '' : '${widget.event.minAge}',
  };
  bool _dirty = false;

  void _set(String key, String v) => setState(() {
        _f[key] = v;
        _dirty = true;
      });

  Future<void> _save() async {
    final ok = await act(() async {
      check([
        Rules.integer(_f['minAge']!, 'Độ tuổi tối thiểu', 0, 99, optional: true),
        _f['terms']!.length > 20000 ? 'Điều khoản tối đa 20.000 ký tự' : null,
      ]);
      await eventsApi.update(widget.event.id, {..._f, 'minAge': int.tryParse(_f['minAge']!)});
    }, fallback: 'Không thể lưu thông tin.');
    if (!ok || !mounted) return;
    queries.invalidate('event/${widget.event.id}');
    setState(() => _dirty = false);
    toast(context, 'Đã lưu ✓');
  }

  @override
  Widget build(BuildContext context) => AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const H2('Thông tin chi tiết'),
          4.h,
          const Muted('Giới thiệu ban tổ chức và điều khoản hỗ trợ định dạng đơn giản: "## " tiêu đề, "- " gạch đầu dòng, **chữ đậm**, dòng trống để xuống đoạn.', size: 12, color: C.ink400),
          14.h,
          RichTextField(label: 'Giới thiệu sự kiện', value: _f['description']!, onChanged: (v) => _set('description', v)),
          14.h,
          TextInput(label: 'Tên ban tổ chức', maxLength: 120, value: _f['organizerName']!, onChanged: (v) => _set('organizerName', v)),
          14.h,
          ImageField(label: 'Logo ban tổ chức', kind: 'logo', width: 140, aspectRatio: 1, fit: BoxFit.contain, value: _f['organizerLogoUrl']!, onChanged: (v) => _set('organizerLogoUrl', v)),
          14.h,
          TextInput(label: 'Giới thiệu ban tổ chức', minLines: 3, maxLength: 5000, value: _f['organizerDescription']!, onChanged: (v) => _set('organizerDescription', v)),
          14.h,
          TextInput(
              label: 'Điều khoản & lưu ý',
              minLines: 4,
              maxLength: 20000,
              hint: '- Vé đã mua không đổi trả trừ khi sự kiện bị hủy\n- Mang theo CCCD khi check-in',
              value: _f['terms']!,
              onChanged: (v) => _set('terms', v)),
          14.h,
          ImageField(
              label: 'Sơ đồ hạng mục vé',
              kind: 'zone-map',
              fit: BoxFit.contain,
              helper: 'Ảnh sơ đồ các khu vực / hạng vé, hiển thị cạnh danh sách vé.',
              value: _f['zoneMapUrl']!,
              onChanged: (v) => _set('zoneMapUrl', v)),
          14.h,
          TextInput(label: 'Độ tuổi tối thiểu', digits: true, maxLength: 2, hint: 'Bỏ trống = mọi lứa tuổi', value: _f['minAge']!, onChanged: (v) => _set('minAge', v)),
          ErrorBox(error),
          16.h,
          Btn('Lưu thông tin', expand: true, busy: busy, onTap: _dirty ? _save : null),
        ]),
      );
}
