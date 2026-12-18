import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/apis.dart';
import '../core/auth.dart';
import '../core/format.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/pricing.dart';
import '../core/query.dart';
import '../core/theme.dart';
import 'ui.dart';

class SaleBadge extends StatelessWidget {
  final PromotionBadge badge;
  const SaleBadge(this.badge, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        decoration: BoxDecoration(color: C.sale, borderRadius: BorderRadius.circular(6)),
        child: Text(badgeLabel(badge), style: const TextStyle(color: Colors.white, fontSize: 11, height: 1, fontWeight: FontWeight.w800)),
      );
}

/// A ticket price with the promotion in force: the old price struck through, the new one, and the tag.
class PromoPrice extends StatelessWidget {
  final num price;
  final String? ticketTypeId, seatZoneId;
  final List<PublicPromotion> promotions;
  final TextStyle style;

  /// One line; by default the old price sits above the new one.
  final bool compact;
  const PromoPrice({
    super.key,
    required this.price,
    this.ticketTypeId,
    this.seatZoneId,
    this.promotions = const [],
    this.style = const TextStyle(fontWeight: FontWeight.w600, color: C.ink500, fontSize: 13),
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final promo = promoPrice(promotions, price, ticketTypeId: ticketTypeId, seatZoneId: seatZoneId);
    String money(num v) => v == 0 ? tr('Miễn phí') : formatVnd(v);
    if (promo == null) return Text(money(price), style: style);
    final old = Row(mainAxisSize: MainAxisSize.min, children: [
      SaleBadge(promo.badge),
      5.w,
      Text(formatVnd(price), style: const TextStyle(fontSize: 11.5, color: C.ink400, decoration: TextDecoration.lineThrough)),
    ]);
    final now = Text(money(promo.price), style: style);
    return compact
        ? Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [old, now])
        : Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [old, 2.h, now]);
  }
}

/// Saved events of the buyer, for the heart on cards. Only signed-in buyers see it.
class FavoriteButton extends StatefulWidget {
  final String eventId;

  /// "Lưu sự kiện" pill on the event page instead of the round heart.
  final bool labelled;
  const FavoriteButton(this.eventId, {super.key, this.labelled = false});
  @override
  State<FavoriteButton> createState() => _FavoriteButtonState();
}

class _FavoriteButtonState extends State<FavoriteButton> with QueryMixin, ActionMixin {
  String get _key => 'favorites/is/${widget.eventId}';

  Future<void> _toggle(bool saved) async {
    queries.set<bool>(_key, !saved); // at once; put back if the server refuses
    final ok = await act(() => saved ? favoritesApi.remove(widget.eventId) : favoritesApi.add(widget.eventId));
    if (ok) {
      queries.invalidate('favorites/mine');
    } else {
      queries.set<bool>(_key, saved);
      if (mounted) toast(context, error ?? tr('Đã có lỗi xảy ra, vui lòng thử lại.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!auth.isCustomer) return const SizedBox.shrink();
    final saved = query<bool>(_key, () => _favoriteBatch.isSaved(widget.eventId), staleTime: const Duration(minutes: 1)).data ?? false;
    final heart = Icon(saved ? Icons.favorite : Icons.favorite_border, size: 19, color: saved ? C.sale : C.ink500);
    if (widget.labelled) {
      return Material(
        color: Colors.white,
        shape: const StadiumBorder(side: BorderSide(color: C.ink100)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () => _toggle(saved),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              heart,
              6.w,
              Text(saved ? tr('Đã lưu') : tr('Lưu sự kiện'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.ink600)),
            ]),
          ),
        ),
      );
    }
    return Semantics(
      button: true,
      label: saved ? tr('Bỏ lưu sự kiện') : tr('Lưu sự kiện'),
      child: Material(
        color: Colors.white,
        shape: const CircleBorder(),
        elevation: 1,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => _toggle(saved),
          child: Padding(padding: const EdgeInsets.all(7), child: heart),
        ),
      ),
    );
  }
}

/// Every card asks about its own event; the questions of one frame go out as a single request.
final _favoriteBatch = _FavoriteBatch();

class _FavoriteBatch {
  final _ids = <String>{};
  Future<Set<String>>? _pending;

  Future<bool> isSaved(String id) async {
    _ids.add(id);
    final saved = await (_pending ??= Future<Set<String>>.delayed(const Duration(milliseconds: 60), () {
      final ids = _ids.toList();
      _ids.clear();
      _pending = null;
      return favoritesApi.ids(ids);
    }));
    return saved.contains(id);
  }
}

/// A paper ticket: the banner, a tear line with a notch at each end, then date and title.
class EventCard extends StatelessWidget {
  final EventItem event;
  const EventCard(this.event, {super.key});

  @override
  Widget build(BuildContext context) {
    final e = event;
    return LayoutBuilder(builder: (context, box) {
      final imageHeight = box.maxWidth * 9 / 16;
      return PhysicalShape(
        clipper: TicketClipper(imageHeight),
        color: Colors.white,
        elevation: 1.5,
        shadowColor: const Color(0x3311121D),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: () => context.push('/events/${e.id}'),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              SizedBox(
                height: imageHeight,
                width: double.infinity,
                child: Stack(fit: StackFit.expand, children: [
                  NetImage(
                    e.image,
                    fallback: Container(
                      color: C.night800,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.all(16),
                      child: Text(e.title, textAlign: TextAlign.center, maxLines: 3, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  if (e.promotion != null) Positioned(left: 10, top: 10, child: SaleBadge(e.promotion!)),
                  Positioned(right: 10, top: 10, child: FavoriteButton(e.id)),
                ]),
              ),
              const Padding(padding: EdgeInsets.symmetric(horizontal: 12), child: DashedLine()),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(
                    width: 44,
                    child: Column(children: [
                      Text(weekdayShort(e.start), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: C.ink400, height: 1.2)),
                      Text(pad2(e.start.day), style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800, color: C.night900, height: 1.2)),
                      Text(monthShort(e.start), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: C.brand600, height: 1.2)),
                    ]),
                  ),
                  Container(width: 1, height: 58, color: C.ink100, margin: const EdgeInsets.symmetric(horizontal: 10)),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      // Always two lines tall, so cards in a row line up.
                      SizedBox(
                        height: MediaQuery.textScalerOf(context).scale(15) * 1.35 * 2,
                        child: Text(e.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 15, height: 1.35, fontWeight: FontWeight.w700, color: C.ink900)),
                      ),
                      3.h,
                      Row(children: [
                        const Icon(Icons.place, size: 14, color: C.ink400),
                        3.w,
                        Expanded(
                          child: Text(e.venueName,
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: C.ink500)),
                        ),
                      ]),
                    ]),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      );
    });
  }
}

/// Rounded card with a half-circle cut out of each side at [notchY].
class TicketClipper extends CustomClipper<Path> {
  final double notchY;
  const TicketClipper(this.notchY);

  @override
  Path getClip(Size size) {
    final card = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(14)));
    final notches = Path()
      ..addOval(Rect.fromCircle(center: Offset(0, notchY), radius: 8))
      ..addOval(Rect.fromCircle(center: Offset(size.width, notchY), radius: 8));
    return Path.combine(PathOperation.difference, card, notches);
  }

  @override
  bool shouldReclip(TicketClipper old) => old.notchY != notchY;
}

class DashedLine extends StatelessWidget {
  final Color color;
  const DashedLine({super.key, this.color = C.ink200});
  @override
  Widget build(BuildContext context) => SizedBox(height: 1, width: double.infinity, child: CustomPaint(painter: _DashPainter(color)));
}

class _DashPainter extends CustomPainter {
  final Color color;
  _DashPainter(this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, 0), Offset(x + 4, 0), p);
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}

/// Cards side by side, scrolled sideways.
class EventRow extends StatelessWidget {
  final List<EventItem> events;
  const EventRow(this.events, {super.key});
  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context).width;
    final width = screen > 600 ? 300.0 : screen * 0.78;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final e in events) Padding(padding: const EdgeInsets.only(right: 18), child: SizedBox(width: width, child: EventCard(e))),
      ]),
    );
  }
}

class EventCardSkeleton extends StatelessWidget {
  const EventCardSkeleton({super.key});
  @override
  Widget build(BuildContext context) => Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AspectRatio(aspectRatio: 16 / 9, child: Container(color: C.ink100)),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(height: 15, width: 220, color: C.ink100),
              10.h,
              Container(height: 12, width: 140, color: C.ink100),
            ]),
          ),
        ]),
      );
}

/// Small banner card: "Có thể bạn cũng thích" and the organizer's other events.
class EventTile extends StatelessWidget {
  final String id, title;
  final String? image, place, note;
  final DateTime start;
  final num? minPrice;
  final PromotionBadge? promotion;
  const EventTile({
    super.key,
    required this.id,
    required this.title,
    required this.start,
    this.image,
    this.place,
    this.note,
    this.minPrice,
    this.promotion,
  });

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () => context.push('/events/$id'),
        borderRadius: BorderRadius.circular(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Stack(children: [
            AspectRatio(
              aspectRatio: 16 / 10,
              child: NetImage(
                image,
                radius: 12,
                fallback: Container(
                  color: C.ink800,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(10),
                  child: Text(title, textAlign: TextAlign.center, maxLines: 3, style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700, fontSize: 12)),
                ),
              ),
            ),
            if (promotion != null) Positioned(left: 8, top: 8, child: SaleBadge(promotion!)),
          ]),
          8.h,
          Text(title,
              maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: C.ink900, height: 1.35)),
          if (minPrice != null)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(minPrice == 0 ? tr('Miễn phí') : tr('Từ {{v0}}', {'v0': formatVnd(minPrice!)}),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: C.green600)),
            ),
          3.h,
          Muted('${place == null || place!.isEmpty ? '' : '$place • '}${start.day} ${monthShort(start)}', size: 12),
          if (note != null) Muted(note!, size: 11, color: C.ink400),
        ]),
      );
}

/// Two tiles per row.
class TileGrid extends StatelessWidget {
  final List<Widget> tiles;
  const TileGrid(this.tiles, {super.key});
  @override
  Widget build(BuildContext context) => Column(children: [
        for (var i = 0; i < tiles.length; i += 2)
          Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: tiles[i]),
              14.w,
              Expanded(child: i + 1 < tiles.length ? tiles[i + 1] : const SizedBox.shrink()),
            ]),
          ),
      ]);
}

/// A row of the artist / organizer schedule.
class ScheduleRow extends StatelessWidget {
  final EventItem event;
  final bool past;
  const ScheduleRow(this.event, {super.key, this.past = false});
  @override
  Widget build(BuildContext context) {
    final e = event;
    void open() => context.push('/events/${e.id}');
    final where = e.shortProvince == null || e.shortProvince!.isEmpty ? e.venueName : '${e.venueName}, ${e.shortProvince}';
    return InkWell(
      onTap: open,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(children: [
          NetImage(e.posterUrl ?? e.bannerUrl, width: 58, height: 74, radius: 10),
          12.w,
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(e.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, color: C.ink900)),
              3.h,
              Muted('${formatDateTime(e.start)} · $where', size: 12.5),
            ]),
          ),
          10.w,
          past ? Muted(tr('Đã diễn ra'), size: 12, color: C.ink400) : Btn(tr('Mua vé'), onTap: open, small: true),
        ]),
      ),
    );
  }
}

/// First three events with "Xem tất cả" opening the schedule tab.
class EventPreviewCard extends StatelessWidget {
  final List<EventItem> events;
  final bool past;
  final VoidCallback onSeeAll;
  const EventPreviewCard({super.key, required this.events, this.past = false, required this.onSeeAll});
  @override
  Widget build(BuildContext context) => AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: H2(past ? tr('Sự kiện đã diễn ra') : tr('Sự kiện sắp diễn ra'))),
            if (events.length > 3) LinkText(tr('Xem tất cả'), onTap: onSeeAll),
          ]),
          if (events.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Muted(past ? tr('Chưa có sự kiện đã diễn ra.') : tr('Chưa có lịch diễn mới.')),
            ),
          for (final e in events.take(3)) ScheduleRow(e, past: past),
        ]),
      );
}

class EventSchedule extends StatelessWidget {
  final List<EventItem> upcoming, past;
  final bool showPast;
  final ValueChanged<bool> onChanged;
  const EventSchedule({super.key, required this.upcoming, required this.past, required this.showPast, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    final list = showPast ? past : upcoming;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Center(
        child: LineTabs<bool>(value: showPast, onChanged: onChanged, options: [
          (false, tr('Sắp diễn ra ({{length}})', {'length': upcoming.length})),
          (true, tr('Đã diễn ra ({{length}})', {'length': past.length})),
        ]),
      ),
      16.h,
      AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: list.isEmpty
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Muted(showPast ? tr('Chưa có sự kiện đã diễn ra.') : tr('Chưa có lịch diễn sắp tới.'), align: TextAlign.center),
              )
            : Column(children: [for (final e in list) ScheduleRow(e, past: showPast)]),
      ),
    ]);
  }
}
