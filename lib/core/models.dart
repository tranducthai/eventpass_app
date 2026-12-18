/// Typed views over the API's JSON, mirroring apps/web/src/api/types.ts.
library;

typedef J = Map<String, dynamic>;

/// Prisma decimals arrive as strings, counts as numbers.
num toNum(dynamic v) => v is num ? v : (v is String ? num.tryParse(v) ?? 0 : 0);
int toInt(dynamic v) => toNum(v).toInt();
int? toIntOrNull(dynamic v) => v == null ? null : toNum(v).toInt();
String? toStr(dynamic v) => v?.toString();
DateTime? toDate(dynamic v) => v is String && v.isNotEmpty ? DateTime.tryParse(v)?.toLocal() : null;
J asJ(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

List<T> listOf<T>(dynamic v, T Function(J) f) => v is List ? v.map((e) => f(asJ(e))).toList() : <T>[];

class Paged<T> {
  final List<T> data;
  final int total;
  Paged(this.data, this.total);
  factory Paged.from(dynamic j, T Function(J) f) {
    if (j is List) {
      final rows = listOf(j, f);
      return Paged(rows, rows.length);
    }
    final m = asJ(j);
    final rows = listOf(m['data'], f);
    return Paged(rows, m['total'] == null ? rows.length : toInt(m['total']));
  }
}

class User {
  final String id, email, fullName, role;
  final String? phone, avatarUrl, dateOfBirth, gender, nationalId, organizerDescription, emailVerifiedAt;
  User(J j)
      : id = j['id'] ?? '',
        email = j['email'] ?? '',
        fullName = j['fullName'] ?? '',
        role = j['role'] ?? 'CUSTOMER',
        phone = toStr(j['phone']),
        avatarUrl = toStr(j['avatarUrl']),
        dateOfBirth = toStr(j['dateOfBirth']),
        gender = toStr(j['gender']),
        nationalId = toStr(j['nationalId']),
        organizerDescription = toStr(j['organizerDescription']),
        emailVerifiedAt = toStr(j['emailVerifiedAt']);

  /// "+84912345678" -> "0912345678".
  String get localPhone => (phone ?? '').replaceFirst(RegExp(r'^\+84'), '0');
}

class PublicOrganizer {
  final String id, fullName;
  final String? avatarUrl, description;
  final bool verified;
  PublicOrganizer(J j)
      : id = j['id'] ?? '',
        fullName = j['fullName'] ?? '',
        avatarUrl = toStr(j['avatarUrl']),
        description = toStr(j['organizerDescription']),
        verified = j['isOrganizerVerified'] == true;
}

class Category {
  final String id, name, slug;
  Category(J j)
      : id = j['id'] ?? '',
        name = j['name'] ?? '',
        slug = j['slug'] ?? '';
}

class PromotionBadge {
  final bool percent;
  final num value;
  PromotionBadge({required this.percent, required this.value});
  factory PromotionBadge.from(J j) => PromotionBadge(percent: j['discountType'] == 'PERCENT', value: toNum(j['value']));
}

/// A promotion in force: whole event (both ids null), one tier, or one seat-map zone.
class PublicPromotion extends PromotionBadge {
  final String name;
  final String? ticketTypeId, seatZoneId;
  PublicPromotion(J j)
      : name = j['name'] ?? '',
        ticketTypeId = toStr(j['ticketTypeId']),
        seatZoneId = toStr(j['seatZoneId']),
        super(percent: j['discountType'] == 'PERCENT', value: toNum(j['value']));
}

class Showtime {
  final String id;
  final DateTime start, end;
  Showtime(J j)
      : id = j['id'] ?? '',
        start = toDate(j['startTime']) ?? DateTime(2000),
        end = toDate(j['endTime']) ?? DateTime(2000);
}

class TicketType {
  final String id, name, deliveryMethod;
  final num price;
  final int total, sold, minPerOrder;
  final int? maxPerOrder;
  final DateTime? salesStart, salesEnd;
  final String? showtimeId, description, seatZoneId;
  final bool isHidden;
  TicketType(J j)
      : id = j['id'] ?? '',
        name = j['name'] ?? '',
        deliveryMethod = j['deliveryMethod'] ?? 'E_TICKET',
        price = toNum(j['price']),
        total = toInt(j['quantityTotal']),
        sold = toInt(j['quantitySold']),
        minPerOrder = toIntOrNull(j['minPerOrder']) ?? 1,
        maxPerOrder = toIntOrNull(j['maxPerOrder']),
        salesStart = toDate(j['salesStart']),
        salesEnd = toDate(j['salesEnd']),
        showtimeId = toStr(j['showtimeId']),
        description = toStr(j['description']),
        seatZoneId = toStr(j['seatZoneId']),
        isHidden = j['isHidden'] == true;

  int get remaining => total > sold ? total - sold : 0;
}

class Artist {
  final String id, name;
  final String? avatarUrl, coverUrl, bio, status, rejectedReason, createdAt;
  final Map<String, String> socialLinks;
  final bool isVerified;
  Artist(J j)
      : id = j['id'] ?? '',
        name = j['name'] ?? '',
        avatarUrl = toStr(j['avatarUrl']),
        coverUrl = toStr(j['coverUrl']),
        bio = toStr(j['bio']),
        status = toStr(j['status']),
        rejectedReason = toStr(j['rejectedReason']),
        createdAt = toStr(j['createdAt']),
        socialLinks = asJ(j['socialLinks']).map((k, v) => MapEntry(k, '${v ?? ''}')),
        isVerified = j['isVerified'] == true;
}

/// GET /artists/mine: an artist in the organizer's list.
class MyArtist extends Artist {
  final int assignedEventCount;

  /// Null for an artist someone else manages.
  final int? activeCards;
  MyArtist(super.j)
      : assignedEventCount = toInt(j['assignedEventCount']),
        activeCards = toIntOrNull(j['activeCards']);
}

class MembershipPlan {
  final String id, name;
  final num price;
  final int durationDays, discountPercent, presaleHours;
  final String? benefits;
  final bool isActive;
  MembershipPlan(J j)
      : id = j['id'] ?? '',
        name = j['name'] ?? '',
        price = toNum(j['price']),
        durationDays = toInt(j['durationDays']),
        discountPercent = toInt(j['discountPercent']),
        presaleHours = toInt(j['presaleHours']),
        benefits = toStr(j['benefits']),
        isActive = j['isActive'] == true;
}

class ArtistDetail extends Artist {
  final List<EventItem> upcoming, past;
  final MembershipPlan? plan;
  ArtistDetail(super.j)
      : upcoming = listOf(j['upcomingEvents'], EventItem.new),
        past = listOf(j['pastEvents'], EventItem.new),
        plan = j['membershipPlan'] == null ? null : MembershipPlan(asJ(j['membershipPlan']));
}

class Membership {
  final String id, artistId, artistName, planName;
  final String? artistAvatar, artistCover, benefits;
  final int discountPercent, presaleHours;
  final DateTime startsAt, expiresAt;
  final DateTime? canceledAt;
  Membership(J j)
      : id = j['id'] ?? '',
        artistId = j['artistId'] ?? asJ(j['artist'])['id'] ?? '',
        artistName = asJ(j['artist'])['name'] ?? '',
        artistAvatar = toStr(asJ(j['artist'])['avatarUrl']),
        artistCover = toStr(asJ(j['artist'])['coverUrl']),
        planName = asJ(j['plan'])['name'] ?? '',
        benefits = toStr(asJ(j['plan'])['benefits']),
        discountPercent = toInt(j['discountPercent']),
        presaleHours = toInt(j['presaleHours']),
        startsAt = toDate(j['startsAt']) ?? DateTime(2000),
        expiresAt = toDate(j['expiresAt']) ?? DateTime(2000),
        canceledAt = toDate(j['canceledAt']);
}

class BenefitOffer {
  final String artistId, artistName;
  final num price;
  final int discountPercent, presaleHours;
  BenefitOffer(J j)
      : artistId = j['artistId'] ?? '',
        artistName = j['artistName'] ?? '',
        price = toNum(j['price']),
        discountPercent = toInt(j['discountPercent']),
        presaleHours = toInt(j['presaleHours']);
}

class MemberCard {
  final String artistName, cardNumber;
  final int discountPercent, presaleHours;
  MemberCard(J j)
      : artistName = j['artistName'] ?? '',
        cardNumber = j['cardNumber'] ?? '',
        discountPercent = toInt(j['discountPercent']),
        presaleHours = toInt(j['presaleHours']);
}

class EventMemberBenefits {
  final bool enabled;
  final List<BenefitOffer> offers;
  final MemberCard? member;
  EventMemberBenefits(J j)
      : enabled = j['memberBenefits'] == true,
        offers = listOf(j['offers'], BenefitOffer.new),
        member = j['member'] == null ? null : MemberCard(asJ(j['member']));
}

class EventItem {
  /// As received: the wizard compares edited fields against it.
  final J raw;
  final String id, title, venueName, venueAddress, ticketMode, status, organizerId, categoryId;
  final bool isPublic, isOnline, memberBenefits;
  final Category? category;
  final String? description, bannerUrl, posterUrl, organizerName, organizerLogoUrl, organizerDescription, terms;
  final String? zoneMapUrl, province, rejectedReason, cancelRequestReason, cancelReason;
  final List<String> galleryUrls;
  final int? maxTicketsPerAccount, minAge;
  final DateTime start, end;
  final DateTime? salesStart, salesEnd, cancelRequestedAt, canceledAt, postponedAt, createdAt, salesOpenAt;
  final List<Showtime> showtimes;
  final List<TicketType> ticketTypes;
  final List<Artist> lineup;
  final PromotionBadge? promotion;
  final List<PublicPromotion> promotions;

  /// Organizer lists only.
  final int ticketsSold, ticketsTotal;

  /// "new" / "upcoming" on the featured list.
  final String? featuredKind;

  /// Organizer page and recommendations.
  final num? minPrice;

  EventItem(J j)
      : raw = j,
        id = j['id'] ?? '',
        title = j['title'] ?? '',
        venueName = j['venueName'] ?? '',
        venueAddress = j['venueAddress'] ?? '',
        ticketMode = j['ticketMode'] ?? 'GENERAL',
        status = j['status'] ?? 'PUBLISHED',
        organizerId = j['organizerId'] ?? '',
        categoryId = j['categoryId'] ?? '',
        isPublic = j['isPublic'] == true,
        isOnline = j['isOnline'] == true,
        memberBenefits = j['memberBenefits'] == true,
        category = j['category'] is Map ? Category(asJ(j['category'])) : null,
        description = toStr(j['description']),
        bannerUrl = _url(j['bannerUrl']),
        posterUrl = _url(j['posterUrl']),
        organizerName = toStr(j['organizerName']),
        organizerLogoUrl = _url(j['organizerLogoUrl']),
        organizerDescription = toStr(j['organizerDescription']),
        terms = toStr(j['terms']),
        zoneMapUrl = _url(j['zoneMapUrl']),
        province = toStr(j['province']),
        rejectedReason = toStr(j['rejectedReason']),
        cancelRequestReason = toStr(j['cancelRequestReason']),
        cancelReason = toStr(j['cancelReason']),
        galleryUrls = j['galleryUrls'] is List ? (j['galleryUrls'] as List).map((e) => '$e').toList() : <String>[],
        maxTicketsPerAccount = toIntOrNull(j['maxTicketsPerAccount']),
        minAge = toIntOrNull(j['minAge']),
        start = toDate(j['startTime']) ?? DateTime(2000),
        end = toDate(j['endTime']) ?? DateTime(2000),
        salesStart = toDate(j['salesStartTime']),
        salesEnd = toDate(j['salesEndTime']),
        cancelRequestedAt = toDate(j['cancelRequestedAt']),
        canceledAt = toDate(j['canceledAt']),
        postponedAt = toDate(j['postponedAt']),
        createdAt = toDate(j['createdAt']),
        salesOpenAt = toDate(j['salesOpenAt']),
        showtimes = listOf(j['showtimes'], Showtime.new),
        ticketTypes = listOf(j['ticketTypes'], TicketType.new),
        lineup = listOf(j['lineup'], (e) => Artist(asJ(e['artist']))),
        promotion = j['promotion'] is Map ? PromotionBadge.from(asJ(j['promotion'])) : null,
        promotions = listOf(j['promotions'], PublicPromotion.new),
        ticketsSold = toInt(j['ticketsSold']),
        ticketsTotal = toInt(j['ticketsTotal']),
        featuredKind = toStr(j['featuredKind']),
        minPrice = j['minPrice'] == null ? null : toNum(j['minPrice']);

  static String? _url(dynamic v) => v is String && v.isNotEmpty ? v : null;

  /// Landscape first, like the web's cards.
  String? get image => bannerUrl ?? posterUrl;
  String? get shortProvince => province?.replaceFirst(RegExp(r'^(Thành phố|Tỉnh) '), '');
  bool get isSeatMap => ticketMode == 'SEATMAP';
  bool get isFreeEntry => ticketMode == 'FREE_ENTRY';

  /// An organizer edits an event only while it is a draft or was sent back.
  bool get organizerCanEdit => status == 'DRAFT' || status == 'REJECTED';

  TicketType? tier(String? id) {
    for (final t in ticketTypes) {
      if (t.id == id) return t;
    }
    return null;
  }

  String get statusLabel => switch (status) {
        'DRAFT' => 'Nháp',
        'PENDING_APPROVAL' => 'Chờ duyệt',
        'PUBLISHED' => isPublic ? 'Đã công khai' : 'Nháp',
        'REJECTED' => 'Bị từ chối',
        'CANCELED' => 'Đã hủy',
        _ => status,
      };
}

class RecommendedEvent {
  final String id, title, city;
  final String? bannerUrl, reasonCode, reasonText;
  final DateTime start;
  final num? minPrice;
  final PromotionBadge? promotion;
  RecommendedEvent(J j)
      : id = j['id'] ?? '',
        title = j['title'] ?? '',
        city = j['city'] ?? '',
        bannerUrl = toStr(j['bannerUrl']),
        reasonCode = toStr(asJ(j['reason'])['code']),
        reasonText = toStr(asJ(j['reason'])['artist'] ?? asJ(j['reason'])['category']),
        start = toDate(j['startTime']) ?? DateTime(2000),
        minPrice = j['minPrice'] == null ? null : toNum(j['minPrice']),
        promotion = j['promotion'] is Map ? PromotionBadge.from(asJ(j['promotion'])) : null;
}

class OrganizerEvents {
  final List<EventItem> upcoming, past;
  OrganizerEvents(J j)
      : upcoming = listOf(j['upcomingEvents'], EventItem.new),
        past = listOf(j['pastEvents'], EventItem.new);
}

class SaleTabsData {
  final List<EventItem> upcoming, newest;
  SaleTabsData(J j)
      : upcoming = listOf(j['upcoming'], EventItem.new),
        newest = listOf(j['newest'], EventItem.new);
}

// ------------------------------------------------------------------ seat map

class LayoutSeat {
  final String id, row, number;
  final int? gridRow, gridCol;
  LayoutSeat(J j)
      : id = j['id'] ?? '',
        row = '${j['row'] ?? ''}',
        number = '${j['number'] ?? ''}',
        gridRow = toIntOrNull(j['gridRow']),
        gridCol = toIntOrNull(j['gridCol']);
}

class LayoutZone {
  final String id, name;
  final num price;
  final bool isGeneral;
  final int? capacity;
  final String? color, ticketTypeId;
  final List<LayoutSeat> seats;

  /// Standing zone: the canvas cells it covers.
  final List<(int, int)> areaCells;
  LayoutZone(J j)
      : id = j['id'] ?? '',
        name = j['name'] ?? '',
        price = toNum(j['price']),
        isGeneral = j['isGeneral'] == true,
        capacity = toIntOrNull(j['capacity']),
        color = toStr(j['color']),
        ticketTypeId = toStr(j['ticketTypeId']),
        seats = listOf(j['seats'], LayoutSeat.new),
        areaCells = listOf(j['areaCells'], (c) => (toInt(c['r']), toInt(c['c'])));
}

class SeatCanvas {
  final int rows, cols;
  final String stageLabel;
  SeatCanvas(J j)
      : rows = toInt(j['rows']),
        cols = toInt(j['cols']),
        stageLabel = toStr(j['stageLabel']) ?? 'SÂN KHẤU';
}

class SeatMapLayout {
  final String id;
  final SeatCanvas? canvas;
  final List<LayoutZone> zones;
  SeatMapLayout(J j)
      : id = j['id'] ?? '',
        canvas = j['canvas'] is Map ? SeatCanvas(asJ(j['canvas'])) : null,
        zones = listOf(j['zones'], LayoutZone.new);
}

class SeatMapTemplateSummary {
  final String id, name;
  final int seats, standingAreas;
  SeatMapTemplateSummary(J j)
      : id = j['id'] ?? '',
        name = j['name'] ?? '',
        seats = toInt(j['seats']),
        standingAreas = toInt(j['standingAreas']);
}

class WaitingRoomStatus {
  final bool gated;
  final DateTime? opensAt, salesStartAt, turnEndsAt;
  final int maxActive;

  /// OUT · WAITING · ADMITTED · SOLD_OUT
  final String state;
  final int position;
  final int? queueLength;
  final num? etaSeconds;
  WaitingRoomStatus(J j)
      : gated = j['gated'] == true,
        opensAt = toDate(j['opensAt']),
        salesStartAt = toDate(j['salesStartAt']),
        turnEndsAt = toDate(j['turnEndsAt']),
        maxActive = toInt(j['maxActive']),
        state = j['state'] ?? 'OUT',
        position = toInt(j['position']),
        queueLength = toIntOrNull(j['queueLength']),
        etaSeconds = j['etaSeconds'] == null ? null : toNum(j['etaSeconds']);
}

// -------------------------------------------------------- orders and tickets

class OrderItem {
  final String id;
  final String? ticketTypeId, seatId;
  final num price;
  final int quantity;
  final bool refunded, canceled, transferred;

  /// Organizer's list only: the holder asked to cancel and an admin hasn't decided yet. The ticket is still valid.
  final DateTime? cancelRequestedAt;
  OrderItem(J j)
      : id = j['id'] ?? '',
        ticketTypeId = toStr(j['ticketTypeId']),
        seatId = toStr(j['seatId']),
        price = toNum(j['price']),
        quantity = toIntOrNull(j['quantity']) ?? 1,
        refunded = j['refundedAt'] != null,
        canceled = j['canceledAt'] != null,
        transferred = j['transferredAt'] != null,
        cancelRequestedAt = toDate(j['refundRequestedAt']);
}

class Order {
  final String id, kind, status;
  final String? eventId, itemLabel, discountCode;
  final num subtotal, memberDiscount, discount, total;
  final DateTime? expiresAt;
  final DateTime createdAt;
  final List<OrderItem> items;
  Order(J j)
      : id = j['id'] ?? '',
        kind = j['kind'] ?? 'TICKETS',
        status = j['status'] ?? '',
        eventId = toStr(j['eventId']),
        itemLabel = toStr(j['itemLabel']),
        discountCode = toStr(j['discountCode']),
        subtotal = toNum(j['subtotal']),
        memberDiscount = toNum(j['memberDiscountAmount']),
        discount = toNum(j['discountAmount']),
        total = toNum(j['totalAmount']),
        expiresAt = toDate(j['expiresAt']),
        createdAt = toDate(j['createdAt']) ?? DateTime(2000),
        items = listOf(j['items'], OrderItem.new);

  bool get isMembership => kind == 'MEMBERSHIP';
  bool get bought => status == 'PAID' || status == 'TICKET_ISSUED';

  static const labels = {
    'PENDING_PAYMENT': 'Chờ thanh toán',
    'PAID': 'Đã thanh toán',
    'TICKET_ISSUED': 'Đã mua thành công',
    'CANCELED': 'Đã hủy',
    'EXPIRED': 'Hết hạn thanh toán',
  };
  String get statusLabel => labels[status] ?? status;
}

class BankTransfer {
  final String qrImageUrl, bankName, accountNumber, accountName, content;
  final num amount;
  BankTransfer(J j)
      : qrImageUrl = j['qrImageUrl'] ?? '',
        bankName = j['bankName'] ?? '',
        accountNumber = '${j['accountNumber'] ?? ''}',
        accountName = j['accountName'] ?? '',
        content = j['transferContent'] ?? '',
        amount = toNum(j['amount']);
}

class Payment {
  final String id, status;
  final BankTransfer? bankTransfer;
  Payment(J j)
      : id = j['id'] ?? '',
        status = j['status'] ?? 'PENDING',
        bankTransfer = j['bankTransfer'] is Map ? BankTransfer(asJ(j['bankTransfer'])) : null;
}

class Ticket {
  final String id, orderItemId, eventId, status;
  final String? cancelReason, qrPayload, onlineUrl;
  final DateTime? checkedInAt;
  final DateTime createdAt;
  Ticket(J j)
      : id = j['id'] ?? '',
        orderItemId = j['orderItemId'] ?? '',
        eventId = j['eventId'] ?? '',
        status = j['status'] ?? '',
        cancelReason = toStr(j['cancelReason']),
        qrPayload = toStr(j['qrPayload']),
        onlineUrl = toStr(j['onlineUrl']),
        checkedInAt = toDate(j['checkedInAt']),
        createdAt = toDate(j['createdAt']) ?? DateTime(2000);

  /// Canceled by its holder or with the event, not one passed on through the (removed) resale feature.
  bool get isCanceled => status == 'CANCELED' && cancelReason != 'RESOLD';

  static const labels = {'ISSUED': 'Có thể sử dụng', 'USED': 'Đã sử dụng', 'CANCELED': 'Đã hủy'};
  String get statusLabel => labels[status] ?? status;
}

class AppNotification {
  final String id, type, title, body;
  final String? orderId, eventId;
  final bool read;
  final DateTime createdAt;
  AppNotification(J j)
      : id = j['id'] ?? '',
        type = j['type'] ?? '',
        title = j['title'] ?? '',
        body = j['body'] ?? '',
        orderId = toStr(asJ(j['data'])['orderId']),
        eventId = toStr(asJ(j['data'])['eventId']),
        read = j['readAt'] != null,
        createdAt = toDate(j['createdAt']) ?? DateTime(2000);

  /// Where a tap goes, by type.
  String? get path => switch (type) {
        'EVENT_APPROVED' || 'EVENT_REJECTED' => eventId == null ? null : '/organization/events/$eventId',
        'EVENT_REMINDER' || 'EVENT_CANCELED' || 'EVENT_POSTPONED' => eventId == null ? null : '/events/$eventId',
        'ORDER_PAID' || 'TICKET_ISSUED' || 'REFUND_APPROVED' || 'REFUND_REJECTED' => orderId == null ? null : '/orders/$orderId',
        _ => null,
      };
}

// ------------------------------------------------------------------ refunds

class RefundRequest {
  final String id, orderId, code, status, ticketLabel, bankName, accountLast4;
  final num amount;
  final String? rejectReason;
  final DateTime? decidedAt;
  RefundRequest(J j)
      : id = j['id'] ?? '',
        orderId = j['orderId'] ?? '',
        code = j['code'] ?? '',
        status = j['status'] ?? '',
        ticketLabel = j['ticketLabel'] ?? '',
        bankName = j['bankName'] ?? '',
        accountLast4 = j['accountLast4'] ?? '',
        amount = toNum(j['amount']),
        rejectReason = toStr(j['rejectReason']),
        decidedAt = toDate(j['decidedAt']);
}

/// What the buyer sees for one ticket before (and after) asking for a refund.
class TicketRefundInfo {
  final num amount;
  final DateTime performanceStart, deadline;
  final bool deadlinePassed, canRequest;
  final RefundRequest? request;
  TicketRefundInfo(J j)
      : amount = toNum(j['amount']),
        performanceStart = toDate(j['performanceStartsAt']) ?? DateTime(2000),
        deadline = toDate(j['deadline']) ?? DateTime(2000),
        deadlinePassed = j['deadlinePassed'] == true,
        canRequest = j['canRequest'] == true,
        request = j['request'] is Map ? RefundRequest(asJ(j['request'])) : null;
}

// ----------------------------------------------------------------- organizer

class StatsPoint {
  final String bucket;
  final num orders, tickets;
  StatsPoint(J j)
      : bucket = j['bucket'] ?? '',
        orders = toNum(j['orders']),
        tickets = toNum(j['tickets']);
}

class StatsByEvent {
  final String eventId;
  final int orders, buyers, tickets, canceled;
  StatsByEvent(J j)
      : eventId = j['eventId'] ?? '',
        orders = toInt(j['orders']),
        buyers = toInt(j['buyers']),
        tickets = toInt(j['tickets']),
        canceled = toInt(j['canceled']);
}

class StatsByTicketType {
  final String? ticketTypeId;
  final bool seat;
  final int quantity, canceled;
  StatsByTicketType(J j)
      : ticketTypeId = toStr(j['ticketTypeId']),
        seat = j['seat'] == true,
        quantity = toInt(j['quantity']),
        canceled = toInt(j['canceled']);
}

class OrganizerStats {
  final int orders, buyers, ticketsSold, ticketsCanceled, membershipOrders;
  final List<StatsPoint> series;
  final List<StatsByEvent> byEvent;
  final List<StatsByTicketType> byTicketType;
  OrganizerStats(J j)
      : orders = toInt(asJ(j['totals'])['orders']),
        buyers = toInt(asJ(j['totals'])['buyers']),
        ticketsSold = toInt(asJ(j['totals'])['ticketsSold']),
        // Free tickets given up by their holder, and paid ones whose refund was approved.
        ticketsCanceled = toInt(asJ(j['totals'])['ticketsCanceled']) + toInt(asJ(j['totals'])['ticketsRefunded']),
        membershipOrders = toInt(asJ(j['totals'])['membershipOrders']),
        series = listOf(j['series'], StatsPoint.new),
        byEvent = listOf(j['byEvent'], StatsByEvent.new),
        byTicketType = listOf(j['byTicketType'], StatsByTicketType.new);
}

class EventBuyerOrder {
  final String orderId, userId;
  final String? fullName, email, phone;
  final DateTime createdAt;
  final List<OrderItem> items;
  EventBuyerOrder(J j)
      : orderId = j['orderId'] ?? '',
        userId = j['userId'] ?? '',
        fullName = toStr(j['fullName']),
        email = toStr(j['email']),
        phone = toStr(j['phone']),
        createdAt = toDate(j['createdAt']) ?? DateTime(2000),
        items = listOf(j['items'], OrderItem.new);
}

class MembershipStats {
  final int sold, buyers, active, expired, canceled;
  MembershipStats(J j)
      : sold = toInt(j['sold']),
        buyers = toInt(j['buyers']),
        active = toInt(j['active']),
        expired = toInt(j['expired']),
        canceled = toInt(j['canceled']);
}

class ActivityLog {
  final String id, source, actorId, action, summary;
  final String? actorRole, ip, userAgent;
  final J metadata;

  /// ISO, compared as text when feeds are merged.
  final String createdAt;
  ActivityLog(J j)
      : id = '${j['id'] ?? ''}',
        source = j['source'] ?? '',
        actorId = j['actorId'] ?? '',
        action = j['action'] ?? '',
        summary = j['summary'] ?? '',
        actorRole = toStr(j['actorRole']),
        ip = toStr(j['ip']),
        userAgent = toStr(j['userAgent']),
        metadata = asJ(j['metadata']),
        createdAt = j['createdAt'] ?? '';
}
