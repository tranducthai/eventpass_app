import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../core/api_client.dart';
import '../core/apis.dart';
import '../core/auth.dart';
import '../core/files.dart';
import '../core/format.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/query.dart';
import '../core/theme.dart';
import '../widgets/ui.dart';
import 'common.dart';
import 'refunds.dart';

enum _Tab { upcoming, ended, canceled }

/// "Vé của tôi": every paid order as a card with its event, split into upcoming / ended / canceled.
class TicketsScreen extends StatefulWidget {
  const TicketsScreen({super.key});
  @override
  State<TicketsScreen> createState() => _TicketsScreenState();
}

class _TicketsScreenState extends State<TicketsScreen> with QueryMixin {
  _Tab _tab = _Tab.upcoming;
  ListFilter _filter = const ListFilter();
  bool _showFilter = false;

  @override
  Widget build(BuildContext context) {
    if (!auth.isCustomer) {
      return SignInPrompt(
        title: tr('Vé của tôi'),
        description: tr('Đăng nhập để mua vé, xem và quản lý vé của bạn.'),
        icon: Icons.confirmation_number_outlined,
      );
    }
    final ordersQuery = query('orders/mine', bookingApi.myOrders);
    final tickets = query('tickets/mine', () => ticketsApi.mine()).data ?? const <Ticket>[];
    // Orders with a ticket whose cancel request is waiting for an admin.
    final requested = {for (final r in query('refund-requests/mine', bookingApi.pendingRefunds, retries: 0).data ?? const <RefundRequest>[]) r.orderId};
    // Membership cards live on their own page; an unpaid order isn't a purchase yet.
    final orders = (ordersQuery.data ?? const <Order>[])
        .where((o) => o.eventId != null && o.status != 'PENDING_PAYMENT' && o.status != 'EXPIRED')
        .toList();
    final events = <String, EventItem>{};
    for (final id in orders.map((o) => o.eventId!).toSet()) {
      final e = query('event/$id', () => eventsApi.getById(id), staleTime: const Duration(minutes: 5), retries: 0).data;
      if (e != null) events[id] = e;
    }
    final byItem = {for (final t in tickets) t.orderItemId: t};
    final now = DateTime.now();

    final visible = orders.where((o) {
      final own = [for (final i in o.items) if (byItem[i.id] != null) byItem[i.id]!];
      if (_tab == _Tab.canceled) return own.any((t) => t.isCanceled);
      if (own.isNotEmpty && own.every((t) => t.isCanceled)) return false;
      final e = events[o.eventId];
      final ended = e != null && e.end.isBefore(now);
      return o.bought && (_tab == _Tab.ended ? ended : !ended);
    }).where((o) {
      if (_filter.subject.isNotEmpty && o.eventId != _filter.subject) return false;
      if (_filter.from.isEmpty && _filter.to.isEmpty) return true;
      final e = events[o.eventId];
      return e != null && _filter.overlaps(e.start, e.end);
    }).toList();
    final subjects = [for (final e in events.values) (e.id, e.title)]..sort((a, b) => a.$2.compareTo(b.$2));

    return Scaffold(
      appBar: AppBar(title: Text(tr('Vé của tôi')), actions: [
        IconButton(
          tooltip: tr('Bộ lọc'),
          icon: Badge(isLabelVisible: _filter.active, backgroundColor: C.sale, child: const Icon(Icons.filter_alt_outlined)),
          onPressed: () => setState(() => _showFilter = !_showFilter),
        ),
      ]),
      body: PageList(
        onRefresh: () async {
          queries.invalidate('tickets');
          queries.invalidate('refund-requests');
          await ordersQuery.refetch();
        },
        children: [
          Center(
            child: Segmented<_Tab>(
              value: _tab,
              onChanged: (t) => setState(() => _tab = t),
              options: [(_Tab.upcoming, tr('Sắp tới')), (_Tab.ended, tr('Đã kết thúc')), (_Tab.canceled, tr('Đã hủy'))],
            ),
          ),
          if (_showFilter) ...[
            12.h,
            ListFilterBar(
              value: _filter,
              onChanged: (f) => setState(() => _filter = f),
              subjectLabel: tr('Sự kiện'),
              subjectAll: tr('Tất cả sự kiện'),
              subjects: subjects,
              fromLabel: tr('Ngày diễn ra'),
              toLabel: tr('Ngày kết thúc'),
            ),
          ],
          16.h,
          if (ordersQuery.isLoading)
            const Loading()
          else if (ordersQuery.isError)
            LoadError(message: errorText(ordersQuery.error), onRetry: ordersQuery.refetch)
          else if (visible.isEmpty)
            _filter.active
                ? EmptyState(tr('Không có vé nào khớp bộ lọc'), icon: Icons.search_off)
                : _tab == _Tab.canceled
                    ? EmptyState(tr('Bạn chưa hủy vé nào'), icon: Icons.confirmation_number_outlined)
                    : EmptyState(tr('Bạn chưa có vé nào'),
                        icon: Icons.confirmation_number_outlined, action: Btn(tr('Mua vé ngay'), onTap: () => context.go('/events')))
          else
            for (final o in visible) 
              _OrderCard(
                order: o,
                event: events[o.eventId],
                byItem: byItem,
                canceledView: _tab == _Tab.canceled,
                cancelRequested: requested.contains(o.id),
              ),
        ],
      ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  final Order order;
  final EventItem? event;
  final Map<String, Ticket> byItem;
  final bool canceledView, cancelRequested;
  const _OrderCard({required this.order, required this.event, required this.byItem, required this.canceledView, required this.cancelRequested});

  @override
  Widget build(BuildContext context) {
    final e = event;
    final canceled = [for (final i in order.items) if (byItem[i.id]?.isCanceled ?? false) orderItemLabel(i, e, null)].join(', ');
    final image = e == null ? null : e.posterUrl ?? e.bannerUrl;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: AppCard(
        padding: EdgeInsets.zero,
        child: InkWell(
          onTap: () => context.push('/orders/${order.id}'),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(
                width: 98,
                child: image != null
                    ? Stack(fit: StackFit.expand, children: [
                        NetImage(image),
                        if (canceledView) Container(color: const Color(0x99FFFFFF)),
                      ])
                    : Container(
                        color: C.ink900,
                        child: e == null
                            ? null
                            : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                                Text(pad2(e.start.day), style: const TextStyle(color: Colors.white, fontSize: 27, fontWeight: FontWeight.w800, height: 1.1)),
                                Text(monthShort(e.start), style: const TextStyle(color: C.brand300, fontSize: 12, fontWeight: FontWeight.w600)),
                                Text('${e.start.year}', style: const TextStyle(color: Colors.white60, fontSize: 12)),
                              ]),
                      ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      canceledView ? AppBadge(tr('Đã hủy'), tone: Tone.danger) : AppBadge(tr(order.statusLabel), tone: order.bought ? Tone.success : Tone.neutral),
                      if (cancelRequested && !canceledView) AppBadge(tr('Đang yêu cầu hủy'), tone: Tone.warning),
                    ]),
                    6.h,
                    Text(e?.title ?? tr('Sự kiện không còn hiển thị'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: FontWeight.w700, color: e == null ? C.ink500 : C.ink900, height: 1.35)),
                    4.h,
                    Muted('${tr('Giá tiền:')} ${formatVnd(order.total)}', size: 12.5),
                    if (e != null) ...[
                      Muted(formatDateTimeRange(e.start, e.end), size: 12.5),
                      Text(venueLine(e), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: C.ink500)),
                    ],
                    if (canceledView) Muted('${tr('Vé đã hủy:')} $canceled', size: 12.5, color: C.ink700),
                    6.h,
                    Text(tr('Chi tiết giao dịch →'), style: const TextStyle(color: C.brand600, fontWeight: FontWeight.w600, fontSize: 13)),
                  ]),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// One order: what was bought, what it cost, and its e-tickets with their QR codes.
class OrderScreen extends StatefulWidget {
  final String id;
  const OrderScreen({super.key, required this.id});
  @override
  State<OrderScreen> createState() => _OrderScreenState();
}

class _OrderScreenState extends State<OrderScreen> with QueryMixin {
  @override
  Widget build(BuildContext context) {
    final q = query('order/${widget.id}', () => bookingApi.getOrder(widget.id));
    final order = q.data;
    final eventId = order?.eventId;
    final event = query('event/$eventId', () => eventsApi.getById(eventId!), enabled: eventId != null, retries: 0).data;
    final seated = order != null && order.items.any((i) => i.seatId != null);
    final layout = query('seat-layout/$eventId', () => eventsApi.seatLayout(eventId!),
        enabled: eventId != null && seated, staleTime: const Duration(minutes: 5), retries: 0).data;
    final hasTickets = order != null && !order.isMembership && (order.bought || order.status == 'CANCELED');
    final ticketsQuery = query<List<Ticket>>('tickets/event/$eventId', () => ticketsApi.mine(eventId: eventId),
        enabled: hasTickets && eventId != null,
        // Right after paying, tickets are issued in the background: look again until they are there.
        interval: (list) => order!.bought && !(list ?? const []).any((t) => order.items.any((i) => i.id == t.orderItemId)) ? const Duration(seconds: 3) : null);

    if (order == null) {
      return Scaffold(
        appBar: AppBar(title: Text(tr('Chi tiết giao dịch'))),
        body: q.isError ? LoadError(message: errorText(q.error), onRetry: q.refetch) : const Loading(),
      );
    }
    final byItem = {for (final t in ticketsQuery.data ?? const <Ticket>[]) t.orderItemId: t};
    final rows = [for (final i in order.items) if (byItem[i.id] != null) (i, byItem[i.id]!)];

    return Scaffold(
      appBar: AppBar(title: Text(tr('Chi tiết giao dịch'))),
      body: PageList(
        onRefresh: () async {
          queries.invalidate('ticket');
          queries.invalidate('tickets');
          await q.refetch();
        },
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: GestureDetector(
                onTap: event == null ? null : () => context.push('/events/${event.id}'),
                child: H1(event?.title ?? order.itemLabel ?? tr('Chi tiết giao dịch')),
              ),
            ),
            10.w,
            AppBadge(tr(order.statusLabel), tone: order.bought ? Tone.success : Tone.neutral),
          ]),
          6.h,
          if (event != null) Muted(event.venueName),
          Muted('${tr('Đặt lúc')} ${formatDateTime(order.createdAt)}'),
          16.h,
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (order.isMembership)
                Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(order.itemLabel ?? tr('Thẻ thành viên'), style: const TextStyle(fontWeight: FontWeight.w700, color: C.ink900)),
                      Muted(tr('Thẻ thành viên nghệ sĩ')),
                    ]),
                  ),
                  LinkText(tr('Xem thẻ →'), onTap: () => context.push('/memberships')),
                ]),
              for (final i in order.items)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    Expanded(
                      child: Text(
                        '${orderItemLabel(i, event, layout)}${i.quantity > 1 ? tr(' × {{quantity}}', {'quantity': i.quantity}) : ''}${i.refunded || i.canceled ? '  ${tr('(đã hủy)')}' : ''}',
                        style: TextStyle(color: i.refunded || i.canceled ? C.ink400 : C.ink600, decoration: i.refunded || i.canceled ? TextDecoration.lineThrough : null),
                      ),
                    ),
                    Text(formatVnd(i.price * i.quantity), style: const TextStyle(fontWeight: FontWeight.w600)),
                  ]),
                ),
              if (order.discount > 0)
                _money(order.discountCode != null ? tr('Khuyến mãi: {{v0}}', {'v0': order.discountCode}) : tr('Khuyến mãi'), order.discount, C.saleText),
              if (order.memberDiscount > 0) _money(tr('Ưu đãi thẻ thành viên'), order.memberDiscount, C.green700),
              const Divider(height: 24),
              Row(children: [
                Expanded(child: Text(tr('Tổng cộng'), style: const TextStyle(fontWeight: FontWeight.w800, color: C.ink900))),
                Text(formatVnd(order.total), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: C.brand600)),
              ]),
            ]),
          ),
          if (hasTickets && rows.isEmpty && order.bought) ...[16.h, NoteBox(tr('Vé của bạn đang được tạo, vui lòng chờ trong giây lát…'), tone: Tone.brand)],
          if (rows.isNotEmpty) ...[
            22.h,
            H2(tr('Vé của giao dịch')),
            12.h,
            for (final (item, ticket) in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: _TicketCard(key: ValueKey(ticket.id), ticketId: ticket.id, label: orderItemLabel(item, event, layout), item: item, event: event),
              ),
          ],
        ],
      ),
    );
  }

  Widget _money(String label, num value, Color color) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(children: [
          Expanded(child: Text(label, style: TextStyle(color: color))),
          Text('−${formatVnd(value)}', style: TextStyle(color: color, fontWeight: FontWeight.w600)),
        ]),
      );
}

class _TicketCard extends StatefulWidget {
  final String ticketId, label;
  final OrderItem item;
  final EventItem? event;
  const _TicketCard({super.key, required this.ticketId, required this.label, required this.item, required this.event});
  @override
  State<_TicketCard> createState() => _TicketCardState();
}

class _TicketCardState extends State<_TicketCard> with QueryMixin, ActionMixin {
  void _refresh() {
    for (final k in ['ticket', 'ticket-refund', 'refund-requests', 'tickets', 'order', 'orders']) {
      queries.invalidate(k);
    }
  }

  Future<void> _cancel(TicketRefundInfo refund) async {
    if (refund.amount > 0) {
      await showSheet<void>(
        context,
        (_) => RefundRequestSheet(ticketId: widget.ticketId, ticketLabel: widget.label, eventTitle: widget.event?.title, info: refund),
      );
      _refresh();
      return;
    }
    final done = await showCancelDialog(
      context,
      title: tr('Hủy vé {{label}}?', {'label': widget.label}),
      subtitle: widget.event?.title,
      notes: [tr('Vé miễn phí: vé bị vô hiệu ngay, chỗ được mở lại cho người khác.'), tr('Không thể hoàn tác sau khi hủy.')],
      confirmLabel: tr('Xác nhận hủy vé'),
      onConfirm: () => bookingApi.cancelTicket(widget.ticketId),
    );
    if (done) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.event;
    final q = query('ticket/${widget.ticketId}', () => ticketsApi.get(widget.ticketId));
    final t = q.data;
    if (t == null) {
      return AppCard(child: q.isError ? LoadError(message: errorText(q.error), onRetry: q.refetch) : const Loading(height: 140));
    }
    // Amount, deadline and the latest refund request.
    final refund = query('ticket-refund/${t.id}', () => bookingApi.ticketRefund(t.id), enabled: t.status == 'ISSUED' || t.status == 'CANCELED', retries: 0).data;
    final request = refund?.request;
    final pending = request?.status == 'PENDING' ? request : null;
    final qr = t.qrPayload;
    final over = e != null && !e.end.isAfter(DateTime.now());
    return AppCard(
      child: Column(children: [
        if (qr != null)
          Semantics(
            button: true,
            label: tr('Bấm để phóng to'),
            child: GestureDetector(
              onTap: () => showDialog<void>(
                  context: context, builder: (_) => _QrDialog(value: qr, title: e?.title ?? widget.label, fileName: 've-${t.id.substring(0, 8)}')),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Colors.white, border: Border.all(color: C.ink100), borderRadius: BorderRadius.circular(14)),
                child: QrImageView(data: qr, size: 170, padding: EdgeInsets.zero, backgroundColor: Colors.white),
              ),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Muted(
              switch (t.status) { 'USED' => tr('Vé đã được dùng để check-in.'), 'CANCELED' => tr('Vé đã bị hủy.'), _ => tr('Mã QR tạm khóa.') },
              align: TextAlign.center,
            ),
          ),
        14.h,
        Row(children: [
          Expanded(child: Text(widget.label, style: const TextStyle(fontWeight: FontWeight.w700, color: C.ink900, fontSize: 15))),
          if (pending != null)
            AppBadge(tr('Đang yêu cầu hủy'), tone: Tone.warning)
          else if (t.status != 'ISSUED')
            AppBadge(tr(t.statusLabel), tone: t.status == 'CANCELED' ? Tone.danger : Tone.neutral),
        ]),
        6.h,
        if (e != null) ...[
          InfoLine(tr('Sự kiện'), e.title),
          InfoLine(tr('Thời gian'), refund == null ? formatDateTimeRange(e.start, e.end) : tr('Suất {{time}}', {'time': formatDateTime(refund.performanceStart)})),
          InfoLine(tr('Địa điểm'), e.isOnline ? tr('Trực tuyến · {{venueName}}', {'venueName': e.venueName}) : venueLine(e)),
        ],
        InfoLine(tr('Giá vé'), formatVnd(widget.item.price)),
        InfoLine(tr('Thời điểm mua'), formatDateTime(t.createdAt)),
        if (t.checkedInAt != null) InfoLine(tr('Check-in lúc'), formatDateTime(t.checkedInAt!)),
        if (t.onlineUrl != null) ...[
          10.h,
          Btn(tr('Tham gia sự kiện ↗'), expand: true, onTap: () => openUrl(t.onlineUrl!)),
          6.h,
          Muted(tr('Link chỉ dành cho người có vé — vui lòng không chia sẻ.'), size: 12, align: TextAlign.center),
        ],
        if (refund != null) RefundStatus(refund, ticketIssued: t.status == 'ISSUED'),
        if (pending != null) ...[
          14.h,
          Btn(tr('Rút yêu cầu, giữ vé'), kind: BtnKind.secondary, expand: true, busy: busy, onTap: () async {
            if (await act(() => bookingApi.withdrawRefund(pending.id))) _refresh();
          }),
          ErrorBox(error),
        ] else if (refund != null && t.status == 'ISSUED' && !over) ...[
          14.h,
          Btn(refund.deadlinePassed ? tr('Đã quá hạn hủy vé') : tr('Hủy vé'),
              kind: BtnKind.dangerOutline, expand: true, onTap: refund.deadlinePassed ? null : () => _cancel(refund)),
        ],
      ]),
    );
  }
}

/// The QR at full size, with a button to save or share it as an image.
class _QrDialog extends StatelessWidget {
  final String value, title, fileName;
  const _QrDialog({required this.value, required this.title, required this.fileName});

  Future<void> _share(BuildContext context) async {
    const size = 600.0, margin = 40.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..drawRect(const Rect.fromLTWH(0, 0, size, size), Paint()..color = Colors.white);
    canvas.translate(margin, margin);
    QrPainter(data: value, version: QrVersions.auto).paint(canvas, const Size(size - margin * 2, size - margin * 2));
    final image = await recorder.endRecording().toImage(size.toInt(), size.toInt());
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    if (png == null || !context.mounted) return;
    await shareBytes(context, png.buffer.asUint8List(), '$fileName.png');
  }

  @override
  Widget build(BuildContext context) => Dialog(
        backgroundColor: Colors.white,
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(title, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, color: C.ink900)),
            14.h,
            SizedBox(width: 280, height: 280, child: QrImageView(data: value, padding: EdgeInsets.zero, backgroundColor: Colors.white)),
            18.h,
            Row(children: [
              Expanded(child: Btn(tr('Tải xuống'), expand: true, onTap: () => _share(context))),
              10.w,
              Expanded(child: Btn(tr('Đóng'), kind: BtnKind.secondary, expand: true, onTap: () => Navigator.pop(context))),
            ]),
          ]),
        ),
      );
}
