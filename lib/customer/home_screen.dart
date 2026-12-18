import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/apis.dart';
import '../core/auth.dart';
import '../core/format.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/query.dart';
import '../core/theme.dart';
import '../widgets/event_widgets.dart';
import '../widgets/ui.dart';
import 'common.dart';

const _categoryOrder = ['am-nhac', 'the-thao', 'hoi-thao-workshop', 'tham-quan-trai-nghiem'];

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with QueryMixin {
  bool? _newestTab;

  Future<void> _refresh() async {
    queries.invalidate('home');
    await queries.entry('home/pool').refetch();
  }

  @override
  Widget build(BuildContext context) {
    final pool = query('home/pool', () => eventsApi.search({'limit': 60, 'endDateFrom': notEndedFrom()}));
    final categories = query('categories', eventsApi.categories, staleTime: const Duration(minutes: 5)).data ?? const <Category>[];
    final featured = query('home/featured', eventsApi.featured, staleTime: const Duration(minutes: 1)).data ?? const <EventItem>[];
    final saleTabs = query('home/sale-tabs', eventsApi.saleTabs, staleTime: const Duration(minutes: 1)).data;
    final artists = query('home/artists', artistsApi.featured).data ?? const <Artist>[];
    final organizers = query('home/organizers', () => organizersApi.list(limit: 12)).data?.data ?? const <PublicOrganizer>[];

    final events = pool.data ?? const <EventItem>[];
    final rows = <String, (Category, List<EventItem>)>{};
    for (final e in events) {
      final c = e.category;
      if (c == null) continue;
      final row = rows.putIfAbsent(c.id, () => (c, []));
      if (row.$2.length < 8) row.$2.add(e);
    }
    int rank(Category c) {
      final i = _categoryOrder.indexOf(c.slug);
      return i < 0 ? _categoryOrder.length : i;
    }

    final categoryRows = rows.values.toList()..sort((a, b) => rank(a.$1).compareTo(rank(b.$1)));

    return Scaffold(
      appBar: const StoreAppBar(),
      body: PageList(
        onRefresh: _refresh,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          SearchBox(onTap: () => context.push('/search')),
          14.h,
          const _Hero(),
          18.h,
          if (categories.isNotEmpty)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              child: Row(children: [
                for (final c in categories.reversed)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: PillChip(tr(c.name), selected: false, onTap: () => context.go('/events?category=${c.slug}')),
                  ),
              ]),
            ),
          if (featured.isNotEmpty) ...[28.h, SectionTitle(tr('Sự kiện nổi bật')), 14.h, _FeaturedCarousel(featured)],
          if (artists.isNotEmpty) ...[
            30.h,
            SectionTitle(tr('Nghệ sĩ nổi bật'), trailing: LinkText(tr('Xem tất cả'), onTap: () => context.push('/artists'))),
            14.h,
            _People([for (final a in artists) (a.name, a.avatarUrl, '/artists/${a.id}')]),
          ],
          if (saleTabs != null && (saleTabs.upcoming.isNotEmpty || saleTabs.newest.isNotEmpty)) ...[30.h, ..._saleTabs(saleTabs)],
          if (pool.isLoading) ...[30.h, const EventCardSkeleton()],
          if (pool.isError) LoadError(message: tr('Đã có lỗi xảy ra, vui lòng thử lại.'), onRetry: _refresh),
          if (pool.data != null && events.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 48),
              child: Muted(tr('Chưa có sự kiện nào được công khai — hãy quay lại sau.'), align: TextAlign.center),
            ),
          for (final (category, list) in categoryRows) ...[
            30.h,
            SectionTitle(tr(category.name), trailing: LinkText(tr('Xem tất cả'), onTap: () => context.go('/events?category=${category.slug}'))),
            14.h,
            EventRow(list),
          ],
          if (events.isNotEmpty) ...[30.h, SectionTitle(tr('Điểm đến thú vị')), 14.h, const _Destinations()],
          if (organizers.isNotEmpty) ...[
            30.h,
            SectionTitle(tr('Nhà tổ chức'), trailing: LinkText(tr('Xem tất cả'), onTap: () => context.push('/organizers'))),
            14.h,
            _People([for (final o in organizers) (o.fullName, o.avatarUrl, '/organizers/${o.id}')]),
          ],
        ],
      ),
    );
  }

  List<Widget> _saleTabs(SaleTabsData data) {
    // Opens on "Sắp mở bán", unless there is nothing in it.
    final newest = _newestTab ?? data.upcoming.isEmpty;
    final events = newest ? data.newest : data.upcoming;
    Widget tab(String text, bool value) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _newestTab = value),
          child: Padding(
            padding: const EdgeInsets.only(right: 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 32,
                height: 4,
                decoration: BoxDecoration(color: newest == value ? C.ink900 : Colors.transparent, borderRadius: BorderRadius.circular(4)),
              ),
              8.h,
              Text(text.toUpperCase(),
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: 0.4, color: newest == value ? C.ink900 : C.ink400)),
            ]),
          ),
        );
    return [
      Wrap(runSpacing: 6, children: [tab(tr('Sắp mở bán'), false), tab(tr('Mới mở bán'), true)]),
      14.h,
      if (events.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 28),
          child: Muted(newest ? tr('Chưa có sự kiện nào mới mở bán.') : tr('Chưa có sự kiện nào sắp mở bán.'), align: TextAlign.center),
        )
      else
        EventRow(events, key: ValueKey(newest)),
    ];
  }
}

/// The cities with the most events, then every other place. Each opens the events list of that area.
class _Destinations extends StatelessWidget {
  const _Destinations();

  /// (name, area filter, picture); Đà Lạt addresses end in "Lâm Đồng".
  static const _places = [
    ('Tp. Hồ Chí Minh', 'Hồ Chí Minh', 'ho-chi-minh'),
    ('Hà Nội', 'Hà Nội', 'ha-noi'),
    ('Đà Lạt', 'Lâm Đồng', 'da-lat'),
    ('Vị trí khác', '', 'khac'),
  ];

  @override
  Widget build(BuildContext context) => GridView.count(
        crossAxisCount: MediaQuery.sizeOf(context).width >= 700 ? 4 : 2,
        mainAxisSpacing: 14,
        crossAxisSpacing: 14,
        padding: EdgeInsets.zero,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (final (name, area, picture) in _places)
            Semantics(
              button: true,
              child: GestureDetector(
                onTap: () => context.go(area.isEmpty ? '/events' : '/events?khu-vuc=${Uri.encodeQueryComponent(area)}'),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Stack(fit: StackFit.expand, children: [
                    Image.asset('assets/destinations/$picture.webp', fit: BoxFit.cover, excludeFromSemantics: true),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [Color(0xE6093A35), Color(0x59093A35), Colors.transparent],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 14,
                      right: 14,
                      bottom: 14,
                      child: Text(tr(name), style: const TextStyle(color: Colors.white, fontSize: 19, height: 1.2, fontWeight: FontWeight.w800)),
                    ),
                  ]),
                ),
              ),
            ),
        ],
      );
}

/// Moves a carousel on by itself every 5 seconds: not while it is touched, while another screen or app is in
/// front, or when the phone asks for reduced motion. Touching it restarts the 5 seconds.
mixin _AutoAdvance<W extends StatefulWidget> on State<W> {
  Timer? _timer;
  bool _shown = true;

  void advance();

  void restart() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      final state = WidgetsBinding.instance.lifecycleState;
      if (mounted && _shown && (state == null || state == AppLifecycleState.resumed)) advance();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _shown = TickerMode.of(context) && (ModalRoute.of(context)?.isCurrent ?? true) && !MediaQuery.disableAnimationsOf(context);
    if (_timer == null) restart();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Widget pausable(Widget child) => Listener(
        onPointerDown: (_) => _timer?.cancel(),
        onPointerUp: (_) => restart(),
        onPointerCancel: (_) => restart(),
        child: child,
      );
}

/// Two slides, for buyers and for organizers; moved by swiping or the dots, and by itself.
class _Hero extends StatefulWidget {
  const _Hero();
  @override
  State<_Hero> createState() => _HeroState();
}

class _HeroState extends State<_Hero> with _AutoAdvance {
  int _slide = 0;

  @override
  void advance() => setState(() => _slide = 1 - _slide);

  @override
  Widget build(BuildContext context) {
    final buyers = _slide == 0;
    return pausable(GestureDetector(
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v.abs() > 100) setState(() => _slide = v < 0 ? 1 : 0);
      },
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Colors.white, C.brand100]),
          border: Border.all(color: Colors.white),
          boxShadow: const [BoxShadow(color: Color(0x22093A35), blurRadius: 30, offset: Offset(0, 12))],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: SizedBox(
              key: ValueKey(_slide),
              width: double.infinity,
              child: buyers ? _buyers() : _organizers(context),
            ),
          ),
          16.h,
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < 2; i++)
              Semantics(
                button: true,
                label: i == 0 ? tr('Dành cho người mua vé') : tr('Dành cho nhà tổ chức'),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _slide = i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: i == _slide ? 24 : 12,
                      height: 6,
                      decoration: BoxDecoration(color: i == _slide ? C.night900 : C.ink300, borderRadius: BorderRadius.circular(6)),
                    ),
                  ),
                ),
              ),
          ]),
        ]),
      ),
    ));
  }

  static const _title = TextStyle(fontSize: 27, height: 1.18, fontWeight: FontWeight.w800, color: C.ink900);

  Widget _buyers() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tr('Tìm sự kiện, mua vé điện tử trong vài phút'), style: _title),
        10.h,
        Muted(tr('Hòa nhạc, sân khấu, thể thao và workshop trên khắp Việt Nam. Vé có mã QR, lưu ngay trong tài khoản của bạn.'), size: 14.5, color: C.ink600),
        14.h,
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 4, children: [
          Muted(tr('Bạn tổ chức sự kiện?')),
          LinkText(tr('Tạo sự kiện và bán vé'), onTap: () => setState(() => _slide = 1)),
        ]),
      ]);

  Widget _organizers(BuildContext context) {
    final steps = [
      (tr('Tạo sự kiện'), tr('Thêm hạng vé hoặc sơ đồ chỗ ngồi, rồi gửi để được duyệt.')),
      (tr('Mở bán vé'), tr('Người mua thanh toán online và nhận vé có mã QR ngay.')),
      (tr('Quản lý sự kiện và nghệ sĩ'), tr('Theo dõi vé bán và doanh thu từng sự kiện, cập nhật nghệ sĩ và bài đăng.')),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(tr('Dành cho nhà tổ chức'), style: const TextStyle(fontWeight: FontWeight.w700, color: C.brand700, fontSize: 13.5)),
      6.h,
      Text(tr('Bán vé cho sự kiện của bạn trên EventPass'), style: _title),
      14.h,
      for (final (i, (title, text)) in steps.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: C.brand700, borderRadius: BorderRadius.circular(8)),
              child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
            ),
            12.w,
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w800, color: C.ink900)),
                Muted(text, size: 13),
              ]),
            ),
          ]),
        ),
      4.h,
      if (auth.isOrganizer)
        Btn(tr('Vào kênh tổ chức'), onTap: () => context.go('/organization'))
      else
        Btn(tr('Đăng ký làm nhà tổ chức'), onTap: () => context.push('/register?type=organizer')),
    ]);
  }
}

class _FeaturedCarousel extends StatefulWidget {
  final List<EventItem> events;
  const _FeaturedCarousel(this.events);
  @override
  State<_FeaturedCarousel> createState() => _FeaturedCarouselState();
}

class _FeaturedCarouselState extends State<_FeaturedCarousel> with _AutoAdvance {
  final _pages = PageController(viewportFraction: 0.96);
  int _page = 0;

  @override
  void advance() {
    if (widget.events.length < 2 || !_pages.hasClients) return;
    final next = _page + 1 < widget.events.length ? _page + 1 : 0; // back to the first after the last
    unawaited(_pages.animateToPage(next, duration: const Duration(milliseconds: 450), curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => pausable(Column(children: [
        AspectRatio(
          aspectRatio: 16 / 9.6,
          child: PageView.builder(
            controller: _pages,
            itemCount: widget.events.length,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (context, i) => Padding(padding: const EdgeInsets.symmetric(horizontal: 5), child: _slide(context, widget.events[i])),
          ),
        ),
        10.h,
        if (widget.events.length > 1)
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < widget.events.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == _page ? 20 : 8,
                height: 6,
                decoration: BoxDecoration(color: i == _page ? C.night900 : C.ink300, borderRadius: BorderRadius.circular(6)),
              ),
          ]),
      ]));

  Widget _slide(BuildContext context, EventItem e) {
    final isNew = e.featuredKind == 'new';
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: GestureDetector(
        onTap: () => context.push('/events/${e.id}'),
        child: Stack(fit: StackFit.expand, children: [
          NetImage(e.image, fallback: Container(color: C.night800)),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: [0.35, 1], colors: [Colors.transparent, Color(0xE60C1733)]),
            ),
          ),
          Positioned(
            left: 12,
            top: 12,
            right: 12,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                decoration: BoxDecoration(color: isNew ? C.brand600 : Colors.white, borderRadius: BorderRadius.circular(99)),
                child: Text(
                  isNew || e.salesOpenAt == null ? tr('Mới mở bán') : tr('Mở bán {{time}}', {'time': formatDateTime(e.salesOpenAt!)}),
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: isNew ? Colors.white : C.night900),
                ),
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 14,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(formatDateTime(e.start), style: const TextStyle(color: C.gold400, fontWeight: FontWeight.w600, fontSize: 13)),
              3.h,
              Text(e.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 17, height: 1.3)),
              Text(e.venueName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 13)),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Round pictures with a name: artists and organizers.
class _People extends StatelessWidget {
  final List<(String, String?, String)> people;
  const _People(this.people);
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final (name, avatar, path) in people)
            GestureDetector(
              onTap: () => context.push(path),
              child: Container(
                width: 84,
                margin: const EdgeInsets.only(right: 12),
                child: Column(children: [
                  Avatar(url: avatar, name: name, size: 68),
                  8.h,
                  Text(name,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: C.ink800, height: 1.3)),
                ]),
              ),
            ),
        ]),
      );
}
