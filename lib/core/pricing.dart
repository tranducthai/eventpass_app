import 'dart:math' as math;

import 'package:intl/intl.dart';

import 'models.dart';

// Display-side copies of event-service's promotion pricing and purchase window. The server decides
// what is charged and when; these only draw badges, struck-through prices and "Mở bán lúc …".

/// "-20%", "-50K", "-1,5M"
String badgeLabel(PromotionBadge b) => b.percent ? '-${b.value}%' : '-${compactVnd(b.value)}';

String compactVnd(num v) {
  final vi = NumberFormat('#,##0.#', 'vi_VN');
  if (v >= 1000000 && v % 100000 == 0) return '${vi.format(v / 1000000)}M';
  if (v >= 1000 && v % 1000 == 0) return '${v ~/ 1000}K';
  return '${vi.format(v)}đ';
}

class PromoPriceResult {
  final num price;
  final PromotionBadge badge;
  PromoPriceResult(this.price, this.badge);
}

num _off(PublicPromotion p, num price) {
  if (price <= 0) return 0;
  final off = p.percent ? (price * p.value / 100).floor() : p.value.floor();
  return math.max(0, math.min(price, off));
}

bool _applies(PublicPromotion p, String? ticketTypeId, String? seatZoneId) {
  if (p.ticketTypeId == null && p.seatZoneId == null) return true;
  if (p.ticketTypeId != null) return p.ticketTypeId == ticketTypeId;
  return seatZoneId != null && p.seatZoneId == seatZoneId;
}

/// The best promotion for one ticket; null when none applies.
PromoPriceResult? promoPrice(List<PublicPromotion> promotions, num price, {String? ticketTypeId, String? seatZoneId}) {
  PublicPromotion? best;
  num bestOff = 0;
  for (final p in promotions) {
    if (!_applies(p, ticketTypeId, seatZoneId)) continue;
    final off = _off(p, price);
    if (off > bestOff) {
      best = p;
      bestOff = off;
    }
  }
  return best == null ? null : PromoPriceResult(price - bestOff, best);
}

num unitPrice(List<PublicPromotion> promotions, num price, {String? ticketTypeId, String? seatZoneId}) =>
    promoPrice(promotions, price, ticketTypeId: ticketTypeId, seatZoneId: seatZoneId)?.price ?? price;

enum SaleState { notYet, presale, open, ended }

class TierSale {
  final SaleState state;
  final DateTime? opensAt, closesAt;
  TierSale(this.state, this.opensAt, this.closesAt);
  bool get buyable => state == SaleState.open || state == SaleState.presale;
}

/// The category's own window wins over the event's; a member's presale moves the opening earlier.
TierSale tierSale(TicketType? tier, EventItem event, {int presaleHours = 0, DateTime? now}) {
  final t = now ?? DateTime.now();
  final opensAt = tier?.salesStart ?? event.salesStart;
  final closesAt = tier?.salesEnd ?? event.salesEnd;
  var state = SaleState.open;
  if (!t.isBefore(closesAt ?? event.end)) {
    state = SaleState.ended;
  } else if (opensAt != null && t.isBefore(opensAt)) {
    state = presaleHours > 0 && !t.isBefore(opensAt.subtract(Duration(hours: presaleHours))) ? SaleState.presale : SaleState.notYet;
  }
  return TierSale(state, opensAt, closesAt);
}
