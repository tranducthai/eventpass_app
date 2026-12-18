import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/apis.dart';
import '../core/api_client.dart';
import '../core/format.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/pricing.dart';
import '../core/query.dart';
import '../core/sockets.dart';
import '../core/theme.dart';
import '../widgets/content.dart';
import '../widgets/event_widgets.dart';
import '../widgets/seat_map_view.dart';
import '../widgets/ui.dart';
import 'common.dart';
import 'ticket_picker.dart';
import 'waiting_room.dart';

class EventDetailScreen extends StatefulWidget {
  final String id;
  const EventDetailScreen({super.key, required this.id});
  @override
  State<EventDetailScreen> createState() => _EventDetailScreenState();
}

class _EventDetailScreenState extends State<EventDetailScreen> with QueryMixin, ActionMixin {
  static const _maxSeats = 8;
  String get id => widget.id;

  final _selected = <String, LayoutSeat>{};
  Map<String, int> _quantities = {};

  // Waiting room
  DateTime? _turnSeen;
  int? _startPosition;
  bool _joining = false, _leaving = false;
  String? _joinError;
  Timer? _tick;
  Timer? _turnTimer;
  DateTime? _turnTimerFor;

  SeatMapSocket? _socket;

  final _about = GlobalKey(), _tickets = GlobalKey(), _organizer = GlobalKey(), _terms = GlobalKey();

  @override
  void dispose() {
    _tick?.cancel();
    _turnTimer?.cancel();
    _closeSocket();
    super.dispose();
  }

  void _closeSocket() {
    _socket?.connected.removeListener(_rebuild);
    _socket?.dispose();
    _socket = null;
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  /// Re-renders every second only for a gated event (countdowns, the room opening).
  void _syncTicker(bool on) {
    if (on && _tick == null) {
      _tick = Timer.periodic(const Duration(seconds: 1), (_) => _rebuild());
    } else if (!on) {
      _tick?.cancel();
      _tick = null;
    }
  }

  /// When the turn runs out, ask the server right away instead of waiting for the next poll.
  void _syncTurnTimer(DateTime? endsAt) {
    if (endsAt == _turnTimerFor) return;
    _turnTimerFor = endsAt;
    _turnTimer?.cancel();
    if (endsAt == null) return;
    final wait = endsAt.difference(DateTime.now());
    _turnTimer = Timer((wait.isNegative ? Duration.zero : wait) + const Duration(milliseconds: 500), () => queries.invalidate('waiting-room/$id'));
  }

  Future<void> _join() async {
    if (!await requireBuyer(context) || !mounted) return;
    setState(() {
      _joining = true;
      _joinError = null;
    });
    try {
      queries.set<WaitingRoomStatus>('waiting-room/$id', await waitingRoomApi.join(id));
    } catch (e) {
      _joinError = errorText(e, tr('Không thể vào phòng chờ — vui lòng thử lại.'));
    }
    if (mounted) setState(() => _joining = false);
  }

  Future<void> _leave() async {
    setState(() => _leaving = true);
    try {
      await waitingRoomApi.leave(id);
    } catch (_) {
      // Not answering the heartbeat gives the place up anyway.
    }
    queries.invalidate('waiting-room/$id');
    if (mounted) setState(() => _leaving = false);
  }

  Future<void> _buy(EventItem event) async {
    if (!await requireBuyer(context) || !mounted) return;
    final items = <J>[
      for (final seat in _selected.keys) {'seatId': seat},
      for (final e in _quantities.entries)
        if (e.value > 0) {'ticketTypeId': e.key, 'quantity': e.value},
    ];
    if (items.isEmpty) {
      setState(() => error = event.isSeatMap ? tr('Chọn ít nhất một ghế hoặc vé khu đứng.') : tr('Chọn số lượng vé.'));
      return;
    }
    Order? order;
    final ok = await act(() async {
      final held = await bookingApi.hold(id, items);
      // A free registration is confirmed right away: there is nothing to pay.
      order = held.total == 0 ? await bookingApi.confirmFree(held.id) : held;
    }, fallback: tr('Không thể đặt vé — vui lòng thử lại.'));
    queries.invalidate('seat-state/$id');
    if (!ok || !mounted) return;
    queries.invalidate('waiting-room/$id'); // holding ends a waiting-room turn
    queries.invalidate('event/$id');
    queries.invalidate('orders');
    queries.invalidate('tickets');
    setState(() {
      _selected.clear();
      _quantities = {};
    });
    context.push(order!.total == 0 ? '/orders/${order!.id}' : '/checkout/${order!.id}');
  }

  void _toggleSeat(LayoutSeat seat) {
    if (_selected.containsKey(seat.id)) {
      setState(() => _selected.remove(seat.id));
    } else if (_selected.length < _maxSeats) {
      setState(() => _selected[seat.id] = seat);
    } else {
      toast(context, tr('Mỗi lần mua tối đa {{n}} ghế.', {'n': _maxSeats}));
    }
  }

  void _scrollTo(GlobalKey key) {
    final target = key.currentContext;
    if (target != null) Scrollable.ensureVisible(target, duration: const Duration(milliseconds: 350), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    final eventQuery = query('event/$id', () => eventsApi.getById(id));
    final event = eventQuery.data;

    // Polling the status is also the heartbeat that keeps a queued buyer's place.
    final room = query<WaitingRoomStatus>('waiting-room/$id', () => waitingRoomApi.status(id), interval: (s) {
      if (s == null || !s.gated) return null;
      if (s.state == 'WAITING') return Duration(seconds: s.position > s.maxActive ? 10 : 3);
      return s.state == 'ADMITTED' ? const Duration(seconds: 15) : null;
    }).data;
    final now = DateTime.now();
    final gated = room?.gated ?? false;
    final admitted = room?.state == 'ADMITTED';
    final roomOpen = gated && (room?.opensAt == null || !now.isBefore(room!.opensAt!));
    final canChoose = !gated || admitted;
    _syncTicker(gated);
    _syncTurnTimer(admitted ? room?.turnEndsAt : null);
    _startPosition = room?.state == 'WAITING' ? (_startPosition ?? room?.position) : null;

    final seatMap = event != null && event.isSeatMap && canChoose;
    if (seatMap && _socket == null) {
      _socket = SeatMapSocket(id)..connected.addListener(_rebuild);
    } else if (!seatMap && _socket != null) {
      _closeSocket();
    }
    final layout = query('seat-layout/$id', () => eventsApi.seatLayout(id), enabled: seatMap, staleTime: const Duration(minutes: 1)).data;
    final live = _socket?.connected.value ?? false;
    // Colours arrive over the socket; this poll is the safety net: slow while it is up, fast if it drops.
    final seatState = query<Map<String, String>>('seat-state/$id', () => eventsApi.seatState(id),
        enabled: seatMap, interval: (_) => Duration(seconds: live ? 10 : 3)).data;
    final benefits = query('member-benefits/$id', () => eventsApi.memberBenefits(id), enabled: event != null && event.memberBenefits && !event.isFreeEntry).data;

    if (event == null) {
      return Scaffold(
        appBar: AppBar(),
        body: eventQuery.isError
            ? LoadError(message: errorText(eventQuery.error, tr('Không tìm thấy sự kiện.')), onRetry: eventQuery.refetch)
            : const Loading(),
      );
    }

    if (room?.state == 'WAITING') {
      return Scaffold(
        appBar: AppBar(title: Text(tr('Phòng chờ'))),
        body: WaitingRoomQueue(eventTitle: event.title, status: room!, startPosition: _startPosition, now: now, leaving: _leaving, onLeave: _leave),
      );
    }
    if (room?.state == 'SOLD_OUT') {
      return Scaffold(
        appBar: AppBar(),
        body: WaitingRoomSoldOut(onBrowse: () {
          _leave();
          context.go('/events');
        }),
      );
    }
    final turnEnds = room?.turnEndsAt;
    if (admitted && turnEnds != null && _turnSeen != turnEnds) {
      return Scaffold(body: WaitingRoomYourTurn(turnEndsAt: turnEnds, now: now, onContinue: () => setState(() => _turnSeen = turnEnds)));
    }

    final showRoomEntry = roomOpen && !admitted;
    final summary = _Summary.of(event, layout, _selected.values, _quantities, benefits?.member, now);
    final sections = <(GlobalKey, String)>[
      (_about, tr('Giới thiệu')),
      if (!event.isFreeEntry) (_tickets, event.isSeatMap ? tr('Chọn ghế') : tr('Thông tin vé')),
      if (_hasOrganizer(event)) (_organizer, tr('Ban tổ chức')),
      if ((event.terms ?? '').isNotEmpty) (_terms, tr('Điều khoản')),
    ];

    return Scaffold(
      appBar: AppBar(title: Text(event.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
      bottomNavigationBar: event.isFreeEntry || showRoomEntry ? null : _buyBar(event, summary),
      body: Column(children: [
        if (admitted && turnEnds != null) WaitingRoomTurnBar(turnEndsAt: turnEnds, now: now),
        Expanded(
          child: PageList(
            padding: const EdgeInsets.only(bottom: 28),
            onRefresh: eventQuery.refetch,
            children: [
              _Banner(event.bannerUrl ?? event.posterUrl),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _header(event),
                  12.h,
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(children: [
                      for (final (key, label) in sections)
                        Padding(padding: const EdgeInsets.only(right: 8), child: PillChip(label, selected: false, onTap: () => _scrollTo(key))),
                    ]),
                  ),
                  12.h,
                  KeyedSubtree(key: _about, child: _aboutCard(event)),
                  if (!event.isFreeEntry) ...[
                    14.h,
                    KeyedSubtree(
                      key: _tickets,
                      child: AppCard(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          H2(event.isSeatMap ? tr('Chọn ghế') : tr('Thông tin vé')),
                          if (event.maxTicketsPerAccount != null)
                            Muted('${tr('Mỗi tài khoản tối đa')} ${event.maxTicketsPerAccount} ${tr('vé cho sự kiện này.')}'),
                          if (benefits != null) _BenefitsBox(benefits, summary.salesStart),
                          if (event.zoneMapUrl != null) ...[
                            14.h,
                            FieldLabel(tr('Sơ đồ hạng mục vé')),
                            GestureDetector(
                              onTap: () => openImages(context, [event.zoneMapUrl!]),
                              child: Container(
                                color: C.ink50,
                                width: double.infinity,
                                constraints: const BoxConstraints(maxHeight: 360),
                                child: NetImage(event.zoneMapUrl, fit: BoxFit.contain, radius: 12),
                              ),
                            ),
                          ],
                          16.h,
                          if (showRoomEntry)
                            _roomEntry()
                          else if (event.isSeatMap)
                            layout == null
                                ? const Loading()
                                : SeatMapView(
                                    layout: layout,
                                    state: seatState ?? const {},
                                    selected: _selected.keys.toSet(),
                                    onToggle: _toggleSeat,
                                    event: event,
                                    quantities: _quantities,
                                    onQuantity: (tier, q) => setState(() => _quantities = {..._quantities, tier: q}),
                                  )
                          else if (event.showtimes.isNotEmpty)
                            ShowtimeSchedule(
                              event: event,
                              quantities: _quantities,
                              presaleHours: benefits?.member?.presaleHours ?? 0,
                              onChanged: (q) => setState(() => _quantities = q),
                            )
                          else
                            TicketTierList(
                              event: event,
                              tiers: event.ticketTypes,
                              quantities: _quantities,
                              presaleHours: benefits?.member?.presaleHours ?? 0,
                              onChanged: (tier, q) => setState(() => _quantities = {..._quantities, tier: q}),
                            ),
                          if (!showRoomEntry) _summaryLines(summary, event),
                        ]),
                      ),
                    ),
                  ],
                  if (_hasOrganizer(event)) ...[14.h, KeyedSubtree(key: _organizer, child: _OrganizerCard(event))],
                  if ((event.terms ?? '').isNotEmpty) ...[
                    14.h,
                    KeyedSubtree(
                      key: _terms,
                      child: AppCard(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [H2(tr('Điều khoản & lưu ý')), 10.h, RichContent(event.terms!)]),
                      ),
                    ),
                  ],
                  _Recommended(event.id),
                ]),
              ),
            ],
          ),
        ),
      ]),
    );
  }

  static bool _hasOrganizer(EventItem e) =>
      (e.organizerName ?? '').isNotEmpty || (e.organizerDescription ?? '').isNotEmpty || e.organizerLogoUrl != null;

  Widget _header(EventItem e) {
    final names = e.promotions.map((p) => p.name).where((n) => n.isNotEmpty).toSet().join(' · ');
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          if (e.category != null) AppBadge(tr(e.category!.name), tone: Tone.brand),
          const Spacer(),
          FavoriteButton(e.id, labelled: true),
        ]),
        10.h,
        H1(e.title),
        if (e.promotion != null) ...[
          8.h,
          Row(children: [
            SaleBadge(e.promotion!),
            8.w,
            Expanded(child: Text(names, style: const TextStyle(color: C.saleText, fontWeight: FontWeight.w600, fontSize: 13.5))),
          ]),
        ],
        14.h,
        _info(
          Icons.calendar_month_outlined,
          e.showtimes.length > 1
              ? tr('{{length}} buổi · từ {{v1}} đến {{v2}}', {'length': e.showtimes.length, 'v1': formatDateTime(e.start), 'v2': formatDateTime(e.end)})
              : formatDateTimeRange(e.start, e.end),
        ),
        8.h,
        _info(Icons.place_outlined, '${e.venueName} · ${e.venueAddress}'),
        if ((e.minAge ?? 0) > 0) ...[
          10.h,
          AppBadge('${tr('Dành cho khán giả từ')} ${e.minAge} ${tr('tuổi trở lên')}', tone: Tone.warning),
        ],
      ]),
    );
  }

  Widget _info(IconData icon, String text) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 19, color: C.brand500),
        9.w,
        Expanded(child: Text(text, style: const TextStyle(color: C.ink600))),
      ]);

  Widget _aboutCard(EventItem e) {
    final place = '${e.venueName}, ${e.venueAddress}';
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        H2(tr('Giới thiệu')),
        10.h,
        if ((e.description ?? '').isEmpty) Muted(tr('Ban tổ chức chưa cập nhật mô tả cho sự kiện này.')) else RichContent(e.description!),
        if (e.galleryUrls.isNotEmpty) ...[const Divider(height: 32), FieldLabel(tr('Ảnh minh họa')), ImageGallery(e.galleryUrls)],
        if (e.lineup.isNotEmpty) ...[
          const Divider(height: 32),
          FieldLabel(tr('Nghệ sĩ tham gia')),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final a in e.lineup)
              Material(
                color: Colors.white,
                shape: const StadiumBorder(side: BorderSide(color: C.ink100)),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => context.push('/artists/${a.id}'),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(5, 5, 14, 5),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Avatar(url: a.avatarUrl, name: a.name, size: 30),
                      8.w,
                      Flexible(child: Text(a.name, style: const TextStyle(fontWeight: FontWeight.w600, color: C.ink700, fontSize: 13.5))),
                    ]),
                  ),
                ),
              ),
          ]),
        ],
        const Divider(height: 32),
        if (e.isOnline) ...[
          FieldLabel(tr('Địa điểm')),
          Muted('${tr('Sự kiện trực tuyến')} · ${e.venueName}${tr('. Link tham gia hiển thị trong vé của bạn sau khi mua.')}'),
        ] else ...[
          Row(children: [
            Expanded(child: FieldLabel(tr('Địa điểm'))),
            LinkText(tr('Mở Google Maps ↗'), size: 13, onTap: () => openUrl('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(place)}')),
          ]),
          Muted('${e.venueName} · ${e.venueAddress}'),
          10.h,
          VenueMap(place),
        ],
      ]),
    );
  }

  Widget _roomEntry() => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(border: Border.all(color: C.ink100), borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AppBadge(tr('Phòng chờ đang mở'), tone: Tone.brand),
          ErrorBox(_joinError),
          14.h,
          Btn(tr('Vào phòng chờ'), expand: true, busy: _joining, onTap: _join),
        ]),
      );

  Widget _summaryLines(_Summary s, EventItem e) {
    Widget line(String a, String b, [Color? color]) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Expanded(child: Text(a, style: TextStyle(color: color ?? C.ink500))),
            Text(b, style: TextStyle(color: color ?? C.ink800, fontWeight: FontWeight.w600)),
          ]),
        );
    final start = s.salesStart;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Divider(height: 28),
      Text(tr('Tóm tắt'), style: const TextStyle(fontWeight: FontWeight.w700, color: C.ink700)),
      6.h,
      line(tr('Đã chọn'), '${s.count} ${e.isSeatMap ? tr('ghế') : tr('vé')}'),
      if (s.promo > 0) line(tr('Khuyến mãi'), '−${formatVnd(s.promo)}', C.saleText),
      if (s.member > 0) line('${tr('Ưu đãi thành viên −')}${s.memberPercent}%', '−${formatVnd(s.member)}', C.green600),
      line(tr('Tạm tính'), s.count > 0 && s.list == 0 ? tr('Miễn phí') : formatVnd(s.total), C.brand600),
      if (s.closed)
        Padding(padding: const EdgeInsets.only(top: 8), child: NoteBox(tr('Đã hết thời gian bán vé.')))
      else if (s.presale)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: NoteBox(
            '${tr('Bạn đang mua sớm dành cho thành viên')}${start == null ? '' : tr(' — mở bán chung lúc {{v0}}', {'v0': formatDateTime(start)})}.',
            tone: Tone.brand,
          ),
        )
      else if (s.notOpen && s.nextOpening != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: NoteBox('${tr('Vé mở bán sớm nhất lúc')} ${formatDateTime(s.nextOpening!)}.', tone: Tone.warning),
        ),
      8.h,
      Muted(s.count > 0 && s.list == 0 ? tr('Vé miễn phí — đăng ký xong là có vé ngay.') : tr('Vé được giữ cho bạn trong 10 phút để hoàn tất thanh toán.'),
          size: 12, color: C.ink400),
    ]);
  }

  Widget _buyBar(EventItem e, _Summary s) {
    final free = s.count > 0 && s.list == 0;
    return Material(
      color: Colors.white,
      elevation: 12,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (error != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: NoteBox(error!, tone: Tone.danger)),
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Muted('${tr('Đã chọn')}: ${s.count} ${e.isSeatMap ? tr('ghế') : tr('vé')}', size: 12.5),
                  Text(free ? tr('Miễn phí') : formatVnd(s.total), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: C.brand600)),
                ]),
              ),
              // With nothing picked yet the button leads to the tickets.
              if (s.count == 0 && !s.blocked)
                Btn(tr('Chọn vé'), onTap: () => _scrollTo(_tickets))
              else
                Btn(free ? tr('Đăng ký miễn phí') : tr('Mua vé'), busy: busy, onTap: s.count == 0 || s.blocked ? null : () => _buy(e)),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// What is picked, what it costs after promotions and membership, and whether it can be bought now.
class _Summary {
  final int count, memberPercent;
  final num list, promo, member;
  final bool closed, notOpen, presale;
  final DateTime? nextOpening, salesStart;
  _Summary(this.count, this.memberPercent, this.list, this.promo, this.member, this.closed, this.notOpen, this.presale, this.nextOpening, this.salesStart);

  num get total => list - promo - member;
  bool get blocked => closed || (notOpen && !presale);

  factory _Summary.of(EventItem e, SeatMapLayout? layout, Iterable<LayoutSeat> seats, Map<String, int> quantities, MemberCard? card, DateTime now) {
    num list = 0, promo = 0;
    var count = 0;
    quantities.forEach((tierId, q) {
      final t = e.tier(tierId);
      final price = t?.price ?? 0;
      list += price * q;
      promo += (price - unitPrice(e.promotions, price, ticketTypeId: tierId, seatZoneId: t?.seatZoneId)) * q;
      count += q;
    });
    if (seats.isNotEmpty && layout != null) {
      final zoneOf = {for (final z in layout.zones) for (final s in z.seats) s.id: z};
      for (final s in seats) {
        final z = zoneOf[s.id];
        final price = z?.price ?? 0;
        list += price;
        promo += price - unitPrice(e.promotions, price, seatZoneId: z?.id);
        count++;
      }
    }
    // A seat map sells on the event's dates; otherwise every ticket category has its own.
    final tiers = e.isSeatMap || e.ticketTypes.isEmpty ? <TicketType?>[null] : e.ticketTypes;
    final windows = [for (final t in tiers) tierSale(t, e, presaleHours: card?.presaleHours ?? 0, now: now)];
    final waiting = [for (final w in windows) if (w.state == SaleState.notYet && w.opensAt != null) w.opensAt!]..sort();
    final starts = [for (final w in windows) if (w.opensAt != null) w.opensAt!]..sort();
    final percent = card?.discountPercent ?? 0;
    return _Summary(
      count,
      percent,
      list,
      promo,
      // Same order as booking-service: the promotion first, the membership discount on what's left.
      ((list - promo) * percent / 100).floor(),
      windows.every((w) => w.state == SaleState.ended),
      !windows.any((w) => w.buyable) && waiting.isNotEmpty,
      !windows.any((w) => w.state == SaleState.open) && windows.any((w) => w.state == SaleState.presale),
      waiting.firstOrNull,
      starts.firstOrNull,
    );
  }
}

/// The whole banner (nothing cropped) over a blurred copy that fills the sides.
class _Banner extends StatelessWidget {
  final String? url;
  const _Banner(this.url);
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 220,
        child: Stack(fit: StackFit.expand, children: [
          Container(color: C.ink900),
          if (url != null) ...[
            ClipRect(child: ImageFiltered(imageFilter: ImageFilter.blur(sigmaX: 24, sigmaY: 24), child: Opacity(opacity: 0.5, child: NetImage(url)))),
            GestureDetector(onTap: () => openImages(context, [url!]), child: NetImage(url, fit: BoxFit.contain, fallback: const SizedBox.shrink())),
          ],
        ]),
      );
}

/// Which artists' membership cards count here, and what they give.
class _BenefitsBox extends StatelessWidget {
  final EventMemberBenefits benefits;
  final DateTime? salesStart;
  const _BenefitsBox(this.benefits, this.salesStart);
  @override
  Widget build(BuildContext context) {
    final m = benefits.member;
    if (!benefits.enabled || (benefits.offers.isEmpty && m == null)) return const SizedBox.shrink();
    final start = salesStart;
    final presale = m != null && start != null && m.presaleHours > 0 && start.isAfter(DateTime.now()) ? start.subtract(Duration(hours: m.presaleHours)) : null;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: C.brand50, border: Border.all(color: C.brand100), borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tr('Ưu đãi thẻ thành viên'), style: const TextStyle(fontWeight: FontWeight.w700, color: C.brand700)),
        4.h,
        if (m != null)
          Text('${tr('Bạn có thẻ thành viên')} ${m.artistName} (${m.cardNumber})'
              '${m.discountPercent > 0 ? ' ${tr('— được giảm')} ${m.discountPercent}% ${tr('giá vé')}' : ''}'
              '${presale != null ? ' ${tr('và mua sớm từ')} ${formatDateTime(presale)}' : ''}.')
        else
          for (final o in benefits.offers)
            Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 4, children: [
              Text('${tr('Thành viên')} ${o.artistName}:'
                  '${o.discountPercent > 0 ? tr(' giảm {{discountPercent}}%', {'discountPercent': o.discountPercent}) : ''}'
                  '${o.discountPercent > 0 && o.presaleHours > 0 ? ',' : ''}'
                  '${o.presaleHours > 0 ? tr(' mua sớm {{presaleHours}} giờ', {'presaleHours': o.presaleHours}) : ''}.'),
              LinkText(o.price == 0 ? tr('Đăng ký miễn phí') : tr('Mua thẻ {{v0}}', {'v0': formatVnd(o.price)}),
                  onTap: () => context.push('/artists/${o.artistId}?tab=memberships')),
            ]),
      ]),
    );
  }
}

class _OrganizerCard extends StatefulWidget {
  final EventItem event;
  const _OrganizerCard(this.event);
  @override
  State<_OrganizerCard> createState() => _OrganizerCardState();
}

class _OrganizerCardState extends State<_OrganizerCard> with QueryMixin {
  @override
  Widget build(BuildContext context) {
    final e = widget.event;
    final others = (query('organizer/${e.organizerId}/events', () => organizersApi.events(e.organizerId)).data?.upcoming ?? const <EventItem>[])
        .where((o) => o.id != e.id)
        .take(4)
        .toList();
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        H2(tr('Ban tổ chức')),
        14.h,
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Avatar(url: e.organizerLogoUrl, name: e.organizerName ?? '?', size: 60, radius: 12),
          14.w,
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if ((e.organizerName ?? '').isNotEmpty) Text(e.organizerName!, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5, color: C.ink900)),
              if ((e.organizerDescription ?? '').isNotEmpty) RichContent(e.organizerDescription!, size: 13.5),
              LinkText(tr('Xem trang ban tổ chức'), size: 13.5, onTap: () => context.push('/organizers/${e.organizerId}')),
            ]),
          ),
        ]),
        if (others.isNotEmpty) ...[
          const Divider(height: 30),
          Row(children: [
            Expanded(child: Text(tr('Sự kiện khác của ban tổ chức'), style: const TextStyle(fontWeight: FontWeight.w700, color: C.ink900))),
            LinkText(tr('Xem tất cả'), size: 13, onTap: () => context.push('/organizers/${e.organizerId}?tab=schedule')),
          ]),
          12.h,
          TileGrid([
            for (final o in others)
              EventTile(id: o.id, title: o.title, image: o.bannerUrl, start: o.start, place: o.shortProvince, minPrice: o.minPrice, promotion: o.promotion),
          ]),
        ],
      ]),
    );
  }
}

class _Recommended extends StatefulWidget {
  final String eventId;
  const _Recommended(this.eventId);
  @override
  State<_Recommended> createState() => _RecommendedState();
}

class _RecommendedState extends State<_Recommended> with QueryMixin {
  static String? _reason(RecommendedEvent e) => switch (e.reasonCode) {
        'artist' => tr('Cùng nghệ sĩ {{artist}}', {'artist': e.reasonText}),
        'collab' => tr('Người thích sự kiện này cũng thích'),
        'category' => tr('Cùng thể loại {{category}}', {'category': tr(e.reasonText ?? '')}),
        'city' => tr('Cùng thành phố'),
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    final id = widget.eventId;
    final list = query('recommendations/$id', () => eventsApi.recommendations(id), staleTime: const Duration(minutes: 5)).data ?? const <RecommendedEvent>[];
    if (list.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 30),
      child: Column(children: [
        H2(tr('Có thể bạn cũng thích')),
        16.h,
        TileGrid([
          for (final e in list)
            EventTile(id: e.id, title: e.title, image: e.bannerUrl, start: e.start, place: e.city, minPrice: e.minPrice, promotion: e.promotion, note: _reason(e)),
        ]),
      ]),
    );
  }
}
