import 'api_client.dart';
import 'models.dart';

/// One method per endpoint the buyers' and organizers' web pages use (apps/web/src/api/*.ts).

const authApi = AuthApi();
const eventsApi = EventsApi();
const favoritesApi = FavoritesApi();
const waitingRoomApi = WaitingRoomApi();
const artistsApi = ArtistsApi();
const membershipsApi = MembershipsApi();
const organizersApi = OrganizersApi();
const bookingApi = BookingApi();
const paymentApi = PaymentApi();
const ticketsApi = TicketsApi();
const notificationsApi = NotificationsApi();
const mediaApi = MediaApi();

class AuthApi {
  const AuthApi();

  Future<void> startSignup(J data) => api.post('/user/auth/register/start', data);

  /// { email, accountType, alreadyConfirmed }
  Future<J> verifySignup(String token) async => asJ(await api.post('/user/auth/register/verify', {'token': token}));
  Future<J> oauthExchange(String code, String verifier) async =>
      asJ(await api.postAnonymous('/user/auth/oauth/exchange', {'code': code, 'verifier': verifier}));

  /// Whether this server can sign the app in with Google.
  Future<bool> googleAvailable() async => asJ(await api.get('/user/auth/google/app/status'))['enabled'] == true;
  Future<void> forgotPassword(String email) => api.post('/user/auth/forgot-password', {'email': email});
  Future<void> resetPassword(String token, String newPassword) =>
      api.post('/user/auth/reset-password', {'token': token, 'newPassword': newPassword});
  Future<void> requestEmailChange() => api.post('/user/auth/email-change');
  Future<void> confirmEmailChange(String token, String newEmail) =>
      api.post('/user/auth/confirm-email-change', {'token': token, 'newEmail': newEmail});

  /// When the account will be erased.
  Future<DateTime?> requestDeletion() async => toDate(asJ(await api.post('/user/users/me/deletion'))['deletionScheduledFor']);
  Future<void> requestAccountRestore(String email) => api.post('/user/auth/account-restore', {'email': email});
  Future<String> confirmAccountRestore(String token) async =>
      asJ(await api.post('/user/auth/account-restore/confirm', {'token': token}))['email'] ?? '';
  Future<User> me() async => User(asJ(await api.get('/user/users/me')));
  Future<User> updateMe(J data) async => User(asJ(await api.patch('/user/users/me', data)));

  Future<J> invitePreview(String token) async => asJ(await api.get('/user/partner-invites/preview', {'token': token}));
  Future<void> inviteAccept(String token, String password) =>
      api.post('/user/partner-invites/accept', {'token': token, 'password': password});
}

class EventsApi {
  const EventsApi();

  Future<SaleTabsData> saleTabs() async => SaleTabsData(asJ(await api.get('/event/events/sale-tabs')));
  Future<List<EventItem>> featured() async => listOf(await api.get('/event/events/featured'), EventItem.new);
  Future<List<EventItem>> search(Map<String, Object?> params) async =>
      listOf(asJ(await api.get('/event/events', params))['data'], EventItem.new);

  /// Cursor page, for endless scrolling.
  Future<J> searchPage(Map<String, Object?> params) async => asJ(await api.get('/event/events', params));
  Future<EventItem> getById(String id) async => EventItem(asJ(await api.get('/event/events/$id')));
  Future<List<Category>> categories() async => listOf(await api.get('/event/categories'), Category.new);
  Future<EventItem> create(J data) async => EventItem(asJ(await api.post('/event/events', data)));
  Future<EventItem> update(String id, J data) async => EventItem(asJ(await api.patch('/event/events/$id', data)));
  Future<J> privateInfo(String id) async => asJ(await api.get('/event/events/$id/private-info'));
  Future<void> savePrivateInfo(String id, J data) => api.put('/event/events/$id/private-info', data);
  Future<void> submit(String id) => api.post('/event/events/$id/submit');
  Future<EventMemberBenefits> memberBenefits(String id) async =>
      EventMemberBenefits(asJ(await api.get('/event/events/$id/member-benefits')));
  Future<Paged<EventItem>> myEvents({int page = 1, int limit = 100}) async =>
      Paged.from(await api.get('/event/events/mine', {'page': page, 'limit': limit}), EventItem.new);

  Future<void> createTicketType(String eventId, J data) => api.post('/event/events/$eventId/ticket-types', data);
  Future<void> updateTicketType(String id, J data) => api.patch('/event/ticket-types/$id', data);

  Future<int> createShowtimes(String eventId, List<J> items, {String? copyFrom}) async {
    final res = await api.post('/event/events/$eventId/showtimes', {
      'items': items,
      if (copyFrom != null && copyFrom.isNotEmpty) 'copyTicketTypesFrom': copyFrom,
    });
    return res is List ? res.length : items.length;
  }

  Future<void> removeShowtime(String id) => api.delete('/event/showtimes/$id');

  Future<List<RecommendedEvent>> recommendations(String eventId) async =>
      listOf(await api.get('/event/events/$eventId/recommendations', {'limit': 8}), RecommendedEvent.new);

  Future<SeatMapLayout> seatLayout(String eventId) async =>
      SeatMapLayout(asJ(await api.get('/event/events/$eventId/seat-map/layout')));

  /// seatId -> AVAILABLE / HELD / BOOKED / BLOCKED
  Future<Map<String, String>> seatState(String eventId) async =>
      asJ(await api.get('/event/events/$eventId/seat-map/state')).map((k, v) => MapEntry(k, '$v'));
  Future<void> saveSeatMap(String eventId, J data) => api.post('/event/events/$eventId/seat-map', data);

  Future<List<SeatMapTemplateSummary>> templates() async =>
      listOf(await api.get('/event/seat-map-templates'), SeatMapTemplateSummary.new);

  /// { id, name, data }
  Future<J> template(String id) async => asJ(await api.get('/event/seat-map-templates/$id'));
  Future<void> createTemplate(String name, J data) => api.post('/event/seat-map-templates', {'name': name, 'data': data});
  Future<void> removeTemplate(String id) => api.delete('/event/seat-map-templates/$id');
}

class FavoritesApi {
  const FavoritesApi();
  Future<List<EventItem>> mine() async =>
      Paged.from(await api.get('/event/events/favorites/mine', {'limit': 50}), EventItem.new).data;
  Future<Set<String>> ids(List<String> eventIds) async {
    if (eventIds.isEmpty) return <String>{};
    final res = asJ(await api.get('/event/events/favorites/ids', {'eventIds': eventIds.join(',')}));
    return ((res['eventIds'] as List?) ?? const []).map((e) => '$e').toSet();
  }

  Future<void> add(String eventId) => api.post('/event/events/$eventId/favorite');
  Future<void> remove(String eventId) => api.delete('/event/events/$eventId/favorite');
}

/// The queue is per account; reading the status is also the heartbeat that keeps a queued buyer's place.
class WaitingRoomApi {
  const WaitingRoomApi();
  Future<WaitingRoomStatus> status(String eventId) async =>
      WaitingRoomStatus(asJ(await api.get('/event/events/$eventId/waiting-room/status')));
  Future<WaitingRoomStatus> join(String eventId) async =>
      WaitingRoomStatus(asJ(await api.post('/event/events/$eventId/waiting-room/join')));
  Future<void> leave(String eventId) => api.post('/event/events/$eventId/waiting-room/leave');
}

class ArtistsApi {
  const ArtistsApi();
  Future<List<MyArtist>> mine() async => listOf(await api.get('/event/artists/mine'), MyArtist.new);
  Future<Paged<Artist>> search({String q = '', int page = 1, int limit = 24}) async => Paged.from(
        await api.get('/event/artists', {'q': q.isEmpty ? null : q, 'verified': true, 'page': page, 'limit': limit}),
        Artist.new,
      );
  Future<List<Artist>> featured() async => listOf(await api.get('/event/artists/featured'), Artist.new);
  Future<ArtistDetail> getById(String id) async => ArtistDetail(asJ(await api.get('/event/artists/$id')));
  Future<void> remove(String id) => api.delete('/event/artists/$id');
  Future<MembershipStats> membershipStats(String id) async =>
      MembershipStats(asJ(await api.get('/event/artists/$id/membership-stats')));
  Future<void> create(J data) => api.post('/event/artists', data);
  Future<bool> isMember(String id) async => asJ(await api.get('/event/artists/$id/viewer'))['isMember'] == true;
  Future<void> attach(String eventId, String artistId) => api.post('/event/events/$eventId/artists', {'artistId': artistId});
  Future<void> detach(String eventId, String artistId) => api.delete('/event/events/$eventId/artists/$artistId');
}

class MembershipsApi {
  const MembershipsApi();

  /// active / expired / canceled
  Future<List<Membership>> mine(String status) async =>
      listOf(await api.get('/event/memberships/mine', {'status': status}), Membership.new);
  Future<void> cancel(String id) => api.post('/event/memberships/$id/cancel');
}

class OrganizersApi {
  const OrganizersApi();
  Future<Paged<PublicOrganizer>> list({String q = '', int page = 1, int limit = 24}) async =>
      Paged.from(await api.get('/user/organizers', {'q': q.isEmpty ? null : q, 'page': page, 'limit': limit}), PublicOrganizer.new);
  Future<PublicOrganizer> getById(String id) async => PublicOrganizer(asJ(await api.get('/user/organizers/$id')));
  Future<OrganizerEvents> events(String id) async => OrganizerEvents(asJ(await api.get('/event/organizers/$id/events')));
}

class BookingApi {
  const BookingApi();

  /// items: { seatId } or { ticketTypeId, quantity }
  Future<Order> hold(String eventId, List<J> items) async =>
      Order(asJ(await api.post('/booking/cart/hold', {'eventId': eventId, 'items': items})));
  Future<Order> getOrder(String id) async => Order(asJ(await api.get('/booking/orders/$id')));
  Future<List<Order>> myOrders() async => Paged.from(await api.get('/booking/orders', {'limit': 50}), Order.new).data;

  /// A free card comes back already PAID; otherwise pay it at /checkout/:id.
  Future<Order> membershipCheckout(String planId) async =>
      Order(asJ(await api.post('/booking/memberships/checkout', {'planId': planId})));
  Future<Order> confirmFree(String orderId) async => Order(asJ(await api.post('/booking/orders/$orderId/confirm-free')));
  /// Free tickets only; a paid one goes through [requestRefund].
  Future<void> cancelTicket(String ticketId) => api.post('/booking/orders/tickets/$ticketId/cancel');
  Future<TicketRefundInfo> ticketRefund(String ticketId) async => TicketRefundInfo(asJ(await api.get('/booking/orders/tickets/$ticketId/refund')));
  Future<RefundRequest> requestRefund(String ticketId, J body) async =>
      RefundRequest(asJ(await api.post('/booking/orders/tickets/$ticketId/refund-requests', body)));
  /// The buyer's requests still waiting for an admin.
  Future<List<RefundRequest>> pendingRefunds() async => listOf(await api.get('/booking/refund-requests/mine'), RefundRequest.new);
  Future<void> withdrawRefund(String id) => api.post('/booking/refund-requests/$id/withdraw');
  Future<List<EventBuyerOrder>> eventBuyers(String eventId) async =>
      listOf(await api.get('/booking/orders/event-buyers', {'eventId': eventId}), EventBuyerOrder.new);
  Future<OrganizerStats> organizerStats(Map<String, Object?> params) async =>
      OrganizerStats(asJ(await api.get('/booking/orders/organizer-stats', params)));
}

class PaymentApi {
  const PaymentApi();

  /// method: "sepay" (VietQR) or "paypal". Answers where to send the buyer.
  Future<String> create(String orderId, String method) async =>
      asJ(await api.post('/payment/payments', {'orderId': orderId, 'method': method}))['redirectUrl'] as String;
  Future<Payment> get(String id) async => Payment(asJ(await api.get('/payment/payments/$id')));
}

class TicketsApi {
  const TicketsApi();
  Future<List<Ticket>> mine({String? eventId}) async =>
      Paged.from(await api.get('/ticket/tickets/mine', {'limit': 100, 'eventId': eventId}), Ticket.new).data;

  /// Only this single read carries the QR.
  Future<Ticket> get(String id) async => Ticket(asJ(await api.get('/ticket/tickets/$id')));
  Future<List<Ticket>> ofEvent(String eventId) async => listOf(await api.get('/ticket/events/$eventId/attendees'), Ticket.new);
}

class NotificationsApi {
  const NotificationsApi();
  Future<Paged<AppNotification>> list({int page = 1, int limit = 20}) async =>
      Paged.from(await api.get('/notification/notifications', {'page': page, 'limit': limit}), AppNotification.new);
  Future<int> unreadCount() async => toInt(asJ(await api.get('/notification/notifications/unread-count'))['count']);
  Future<void> markRead(String id) => api.patch('/notification/notifications/$id/read');
  Future<void> markAllRead() => api.patch('/notification/notifications/read-all');
}

class MediaConfig {
  final bool enabled;
  final int maxBytes;
  MediaConfig(J j)
      : enabled = j['uploadEnabled'] == true,
        maxBytes = toInt(j['maxBytes']);
}

class MediaApi {
  const MediaApi();
  Future<MediaConfig> config() async => MediaConfig(asJ(await api.get('/event/media/config')));
}

/// One service's page of an event's activity log: rows + the cursor of the next page.
Future<(List<ActivityLog>, String?)> fetchEventActivity(String source, String eventId, String? before, int limit) async {
  final res = asJ(await api.get('/$source/activity-logs/events/$eventId', {'before': before, 'limit': limit}));
  return (listOf(res['data'], ActivityLog.new), toStr(res['nextBefore']));
}
