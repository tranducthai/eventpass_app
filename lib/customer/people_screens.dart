import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/api_client.dart';
import '../core/apis.dart';
import '../core/auth.dart';
import '../core/format.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/query.dart';
import '../core/rich_text.dart';
import '../core/theme.dart';
import '../widgets/content.dart';
import '../widgets/event_widgets.dart';
import '../widgets/ui.dart';
import 'common.dart';

// --------------------------------------------------------------- directories

class ArtistsScreen extends StatelessWidget {
  const ArtistsScreen({super.key});
  @override
  Widget build(BuildContext context) => _Directory(
        title: tr('Nghệ sĩ nổi bật'),
        hint: tr('Nhập tên nghệ sĩ'),
        cacheKey: 'artists/directory',
        fetch: (q, page) async {
          final r = await artistsApi.search(q: q, page: page, limit: _Directory.pageSize);
          return Paged([for (final a in r.data) _Entry('/artists/${a.id}', a.name, a.avatarUrl, a.isVerified, a.bio?.trim() ?? '')], r.total);
        },
        noBio: tr('Nghệ sĩ chưa cập nhật giới thiệu.'),
        emptySearch: tr('Không tìm thấy nghệ sĩ phù hợp'),
        empty: tr('Chưa có nghệ sĩ nào được xác minh'),
      );
}

class OrganizersScreen extends StatelessWidget {
  const OrganizersScreen({super.key});
  @override
  Widget build(BuildContext context) => _Directory(
        title: tr('Nhà tổ chức'),
        top: Btn(tr('Trở thành nhà tổ chức và bán sự kiện của riêng bạn'),
            icon: Icons.add, small: true, onTap: () => context.push('/register?type=organizer')),
        hint: tr('Nhập tên nhà tổ chức'),
        cacheKey: 'organizers/directory',
        fetch: (q, page) async {
          final r = await organizersApi.list(q: q, page: page, limit: _Directory.pageSize);
          return Paged([for (final o in r.data) _Entry('/organizers/${o.id}', o.fullName, o.avatarUrl, o.verified, plainPreview(o.description))], r.total);
        },
        noBio: tr('Nhà tổ chức chưa cập nhật giới thiệu.'),
        emptySearch: tr('Không tìm thấy nhà tổ chức phù hợp'),
        empty: tr('Chưa có nhà tổ chức nào được xác minh'),
      );
}

class _Entry {
  final String path, name, bio;
  final String? avatar;
  final bool verified;
  _Entry(this.path, this.name, this.avatar, this.verified, this.bio);
}

class _Directory extends StatefulWidget {
  static const pageSize = 24;
  final String title, hint, cacheKey, noBio, emptySearch, empty;
  final Future<Paged<_Entry>> Function(String q, int page) fetch;
  final Widget? top;
  const _Directory({
    this.top,
    required this.title,
    required this.hint,
    required this.cacheKey,
    required this.fetch,
    required this.noBio,
    required this.emptySearch,
    required this.empty,
  });
  @override
  State<_Directory> createState() => _DirectoryState();
}

class _DirectoryState extends State<_Directory> with QueryMixin {
  String _text = '', _q = '';
  int _page = 1;
  Timer? _timer;

  /// Kept on screen while the next search loads.
  Paged<_Entry>? _shown;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final result = query('${widget.cacheKey}/$_page/$_q', () => widget.fetch(_q, _page), staleTime: const Duration(seconds: 30));
    if (result.data != null) _shown = result.data;
    final list = _shown;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: PageList(onRefresh: result.refetch, children: [
        if (widget.top != null) ...[widget.top!, 14.h],
        TextInput(
          value: _text,
          hint: widget.hint,
          prefix: const Icon(Icons.search, size: 20),
          onChanged: (v) {
            _text = v;
            _timer?.cancel();
            _timer = Timer(const Duration(milliseconds: 300), () {
              if (mounted) {
                setState(() {
                  _q = _text.trim();
                  _page = 1;
                });
              }
            });
          },
        ),
        16.h,
        if (list == null)
          result.isError ? LoadError(message: errorText(result.error), onRetry: result.refetch) : const Loading()
        else if (list.data.isEmpty)
          _q.isNotEmpty
              ? EmptyState(widget.emptySearch, description: tr('Thử tìm bằng tên khác.'), icon: Icons.search_off)
              : EmptyState(widget.empty, description: tr('Quay lại sau nhé.'))
        else ...[
          for (final e in list.data)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: AppCard(
                padding: EdgeInsets.zero,
                child: InkWell(
                  onTap: () => context.push(e.path),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(children: [
                      Avatar(url: e.avatar, name: e.name, size: 72),
                      14.w,
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Flexible(
                              child: Text(e.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, color: C.ink900)),
                            ),
                            if (e.verified) ...[5.w, const Icon(Icons.verified, size: 17, color: C.brand500)],
                          ]),
                          3.h,
                          Text(e.bio.isEmpty ? widget.noBio : e.bio,
                              maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: C.ink500, height: 1.4)),
                        ]),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          Pager(page: _page, pages: (list.total / _Directory.pageSize).ceil(), onChanged: (p) => setState(() => _page = p)),
        ],
      ]),
    );
  }
}

// ------------------------------------------------------------- profile pages

/// Cover, round picture and name: shared by the artist and organizer pages.
class _ProfileHeader extends StatelessWidget {
  final String name;
  final String? avatar, cover;
  final int upcoming;
  final Widget? badge, action;
  const _ProfileHeader({required this.name, this.avatar, this.cover, required this.upcoming, this.badge, this.action});

  @override
  Widget build(BuildContext context) {
    final back = cover ?? avatar;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(
        height: 232,
        child: Stack(children: [
          Positioned.fill(
            bottom: 46,
            child: Stack(fit: StackFit.expand, children: [
              const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [C.ink900, C.brand900, C.brand600]))),
              if (back != null)
                ClipRect(child: ImageFiltered(imageFilter: ImageFilter.blur(sigmaX: 24, sigmaY: 24), child: Opacity(opacity: 0.45, child: NetImage(back)))),
              if (cover != null) NetImage(cover, fit: BoxFit.contain, fallback: const SizedBox.shrink()),
            ]),
          ),
          Positioned(
            left: 16,
            bottom: 0,
            child: Container(
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 4), color: Colors.white),
              child: Avatar(url: avatar, name: name, size: 100),
            ),
          ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [H1(name), if (badge != null) badge!]),
          3.h,
          Muted('$upcoming ${tr('sự kiện sắp diễn ra')}'),
          if (action != null) action!,
        ]),
      ),
    ]);
  }
}

class ArtistScreen extends StatefulWidget {
  final String id, tab;
  const ArtistScreen({super.key, required this.id, this.tab = 'home'});
  @override
  State<ArtistScreen> createState() => _ArtistScreenState();
}

class _ArtistScreenState extends State<ArtistScreen> with QueryMixin {
  late String _tab = const {'schedule', 'memberships'}.contains(widget.tab) ? widget.tab : 'home';
  bool _past = false;

  void _schedule(bool past) => setState(() {
        _past = past;
        _tab = 'schedule';
      });

  @override
  Widget build(BuildContext context) {
    final q = query('artist/${widget.id}', () => artistsApi.getById(widget.id));
    final isMember = query('artist/${widget.id}/viewer', () => artistsApi.isMember(widget.id)).data ?? false;
    final a = q.data;
    if (a == null) {
      return Scaffold(appBar: AppBar(), body: q.isError ? LoadError(message: errorText(q.error), onRetry: q.refetch) : const Loading());
    }
    final plan = a.plan;
    return Scaffold(
      appBar: AppBar(title: Text(a.name)),
      body: PageList(padding: const EdgeInsets.only(bottom: 28), onRefresh: q.refetch, children: [
        _ProfileHeader(
          name: a.name,
          avatar: a.avatarUrl,
          cover: a.coverUrl,
          upcoming: a.upcoming.length,
          action: plan != null && plan.isActive && !isMember ? LinkText(tr('Thẻ thành viên'), onTap: () => setState(() => _tab = 'memberships')) : null,
        ),
        14.h,
        LineTabs<String>(value: _tab, onChanged: (t) => setState(() => _tab = t), options: [
          ('home', tr('Trang chủ')),
          ('schedule', tr('Lịch diễn')),
          ('memberships', tr('Thẻ thành viên')),
        ]),
        Padding(
          padding: const EdgeInsets.all(16),
          child: switch (_tab) {
            'schedule' => EventSchedule(upcoming: a.upcoming, past: a.past, showPast: _past, onChanged: (v) => setState(() => _past = v)),
            'memberships' => plan == null ? EmptyState(tr('Nghệ sĩ chưa mở thẻ thành viên'), icon: Icons.card_membership) : _MembershipOffer(artist: a, plan: plan),
            _ => Column(children: [
                EventPreviewCard(events: a.upcoming, onSeeAll: () => _schedule(false)),
                14.h,
                EventPreviewCard(events: a.past, past: true, onSeeAll: () => _schedule(true)),
                14.h,
                AppCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    H2(tr('Giới thiệu')),
                    8.h,
                    Text((a.bio ?? '').isEmpty ? tr('Nghệ sĩ chưa cập nhật giới thiệu.') : a.bio!),
                    if (a.socialLinks.isNotEmpty) ...[10.h, SocialLinks(a.socialLinks)],
                  ]),
                ),
                if (plan != null && plan.isActive) ...[
                  14.h,
                  AppCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      H2(tr('Thẻ thành viên')),
                      6.h,
                      Text(plan.name),
                      if (plan.discountPercent > 0) Muted('${tr('✓ Giảm')} ${plan.discountPercent}${tr('% giá vé')}'),
                      if (plan.presaleHours > 0) Muted('${tr('✓ Mua vé sớm')} ${plan.presaleHours} ${tr('giờ')}'),
                      12.h,
                      Btn(tr('Xem thẻ thành viên'), expand: true, onTap: () => setState(() => _tab = 'memberships')),
                    ]),
                  ),
                ],
              ]),
          },
        ),
      ]),
    );
  }
}

/// What the card gives and a button to buy it. A current member only sees their card; renewing comes back
/// once it has expired.
class _MembershipOffer extends StatefulWidget {
  final ArtistDetail artist;
  final MembershipPlan plan;
  const _MembershipOffer({required this.artist, required this.plan});
  @override
  State<_MembershipOffer> createState() => _MembershipOfferState();
}

class _MembershipOfferState extends State<_MembershipOffer> with QueryMixin, ActionMixin {
  Future<void> _buy() async {
    if (!await requireBuyer(context) || !mounted) return;
    Order? order;
    if (!await act(() async => order = await bookingApi.membershipCheckout(widget.plan.id), fallback: tr('Không thể đăng ký thẻ thành viên.'))) return;
    if (!mounted) return;
    queries.invalidate('memberships');
    queries.invalidate('artist/${widget.artist.id}');
    context.push(order!.status == 'PAID' ? '/memberships' : '/checkout/${order!.id}');
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.artist;
    final p = widget.plan;
    final active = query('memberships/active', () => membershipsApi.mine('active'), enabled: auth.isCustomer).data ?? const <Membership>[];
    final expired = query('memberships/expired', () => membershipsApi.mine('expired'), enabled: auth.isCustomer).data ?? const <Membership>[];
    final latest = active.where((m) => m.artistId == a.id).lastOrNull;
    final renewing = expired.any((m) => m.artistId == a.id);
    final free = p.price == 0;
    final perks = [
      if (p.discountPercent > 0)
        tr('Giảm {{discountPercent}}% giá vé các sự kiện có {{name}} tham gia chương trình', {'discountPercent': p.discountPercent, 'name': a.name}),
      if (p.presaleHours > 0) tr('Mua vé sớm {{presaleHours}} giờ trước giờ mở bán chung', {'presaleHours': p.presaleHours}),
      ...benefitLines(p.benefits),
    ];
    return AppCard(
      borderColor: C.brand100,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tr('Thẻ thành viên').toUpperCase(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: C.brand600, letterSpacing: 0.5)),
        4.h,
        H2(p.name),
        10.h,
        for (final text in perks) PerkLine(text),
        8.h,
        Muted('${tr('Thời hạn')} ${p.durationDays} ${tr('ngày. Ưu đãi áp dụng cho sự kiện được ban tổ chức bật "Ưu đãi thành viên".')}', size: 12.5),
        const Divider(height: 28),
        if (latest != null) ...[
          Text(tr('Bạn là thành viên'), style: const TextStyle(fontWeight: FontWeight.w700, color: C.green600)),
          Muted('${tr('Hết hạn')} ${formatDate(latest.expiresAt)}'),
          LinkText(tr('Xem thẻ của tôi'), size: 13, onTap: () => context.push('/memberships')),
        ] else ...[
          Text(free ? tr('Miễn phí') : formatVnd(p.price), style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800, color: C.brand600)),
          12.h,
          if (p.isActive)
            Btn(
              renewing
                  ? tr('Gia hạn{{v0}}', {'v0': free ? '' : ' · ${formatVnd(p.price)}'})
                  : free
                      ? tr('Đăng ký thành viên')
                      : tr('Mua thẻ thành viên'),
              expand: true,
              busy: busy,
              onTap: _buy,
            )
          else
            Muted(tr('Tạm ngừng đăng ký')),
        ],
        ErrorBox(error),
      ]),
    );
  }
}

List<String> benefitLines(String? text) =>
    [for (final l in (text ?? '').split('\n')) l.replaceFirst(RegExp(r'^\s*[-•*]\s*'), '').trim()].where((l) => l.isNotEmpty).toList();

class PerkLine extends StatelessWidget {
  final String text;
  const PerkLine(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(padding: EdgeInsets.only(top: 2), child: Icon(Icons.check, size: 17, color: C.brand500)),
          8.w,
          Expanded(child: Text(text)),
        ]),
      );
}

class OrganizerScreen extends StatefulWidget {
  final String id, tab;
  const OrganizerScreen({super.key, required this.id, this.tab = 'home'});
  @override
  State<OrganizerScreen> createState() => _OrganizerScreenState();
}

class _OrganizerScreenState extends State<OrganizerScreen> with QueryMixin {
  late String _tab = widget.tab == 'schedule' ? 'schedule' : 'home';
  bool _past = false;

  void _schedule(bool past) => setState(() {
        _past = past;
        _tab = 'schedule';
      });

  @override
  Widget build(BuildContext context) {
    final id = widget.id;
    final profile = query('organizer/$id', () => organizersApi.getById(id), retries: 0);
    final eventsQuery = query('organizer/$id/events', () => organizersApi.events(id));
    final o = profile.data;
    final events = eventsQuery.data;
    if (o == null || events == null) {
      return Scaffold(
        appBar: AppBar(),
        body: profile.isError || eventsQuery.isError ? EmptyState(tr('Không tìm thấy ban tổ chức'), icon: Icons.search_off) : const Loading(),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(o.fullName)),
      body: PageList(padding: const EdgeInsets.only(bottom: 28), onRefresh: eventsQuery.refetch, children: [
        _ProfileHeader(
          name: o.fullName,
          avatar: o.avatarUrl,
          upcoming: events.upcoming.length,
          badge: o.verified ? AppBadge(tr('Đã xác minh'), tone: Tone.success) : null,
        ),
        14.h,
        LineTabs<String>(value: _tab, onChanged: (t) => setState(() => _tab = t), options: [('home', tr('Trang chủ')), ('schedule', tr('Sự kiện'))]),
        Padding(
          padding: const EdgeInsets.all(16),
          child: _tab == 'schedule'
              ? EventSchedule(upcoming: events.upcoming, past: events.past, showPast: _past, onChanged: (v) => setState(() => _past = v))
              : Column(children: [
                  EventPreviewCard(events: events.upcoming, onSeeAll: () => _schedule(false)),
                  14.h,
                  EventPreviewCard(events: events.past, past: true, onSeeAll: () => _schedule(true)),
                  14.h,
                  AppCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      H2(tr('Giới thiệu')),
                      8.h,
                      if ((o.description ?? '').isEmpty) Muted(tr('Ban tổ chức chưa cập nhật giới thiệu.')) else RichContent(o.description!),
                    ]),
                  ),
                ]),
        ),
      ]),
    );
  }
}
