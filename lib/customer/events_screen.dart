import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:go_router/go_router.dart';

import '../core/apis.dart';
import '../core/api_client.dart';
import '../core/format.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/query.dart';
import '../core/theme.dart';
import '../widgets/event_widgets.dart';
import '../widgets/ui.dart';
import 'common.dart';

/// The search filters, kept in the URL with the web's own parameter names so links work in both.
class EventFilters {
  final String keyword, category, dateFrom, dateTo, area, province, minPrice, maxPrice;
  final bool free;
  const EventFilters({
    this.keyword = '',
    this.category = '',
    this.dateFrom = '',
    this.dateTo = '',
    this.area = '',
    this.province = '',
    this.minPrice = '',
    this.maxPrice = '',
    this.free = false,
  });

  factory EventFilters.fromUri(Uri uri) {
    final q = uri.queryParameters;
    String day(String key) => RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(q[key] ?? '') ? q[key]! : '';
    String digits(String key) => (q[key] ?? '').replaceAll(RegExp(r'\D'), '');
    return EventFilters(
      keyword: q['keyword'] ?? '',
      category: q['category'] ?? '',
      dateFrom: day('tu-ngay'),
      dateTo: day('den-ngay'),
      area: q['khu-vuc'] ?? '',
      province: q['province'] ?? '',
      free: q['mien-phi'] == '1',
      minPrice: digits('gia-tu'),
      maxPrice: digits('gia-den'),
    );
  }

  String get location {
    final q = {
      'keyword': keyword,
      'category': category,
      'tu-ngay': dateFrom,
      'den-ngay': dateTo,
      'khu-vuc': area,
      'province': province,
      'mien-phi': free ? '1' : '',
      'gia-tu': free ? '' : minPrice,
      'gia-den': free ? '' : maxPrice,
    }..removeWhere((_, v) => v.isEmpty);
    return Uri(path: '/events', queryParameters: q.isEmpty ? null : q).toString();
  }

  EventFilters copyWith({
    String? keyword,
    String? category,
    String? dateFrom,
    String? dateTo,
    String? area,
    String? province,
    String? minPrice,
    String? maxPrice,
    bool? free,
  }) =>
      EventFilters(
        keyword: keyword ?? this.keyword,
        category: category ?? this.category,
        dateFrom: dateFrom ?? this.dateFrom,
        dateTo: dateTo ?? this.dateTo,
        area: area ?? this.area,
        province: province ?? this.province,
        minPrice: minPrice ?? this.minPrice,
        maxPrice: maxPrice ?? this.maxPrice,
        free: free ?? this.free,
      );

  int get moreCount => [
        area.isNotEmpty || province.isNotEmpty,
        free || minPrice.isNotEmpty || maxPrice.isNotEmpty,
        category.isNotEmpty,
      ].where((x) => x).length;
}

class EventsScreen extends StatefulWidget {
  final Uri uri;
  const EventsScreen({super.key, required this.uri});
  @override
  State<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends State<EventsScreen> with QueryMixin {
  List<EventItem>? _events;
  String? _cursor;
  bool _loading = false;
  String? _error;
  int _generation = 0;
  String _loadedFor = '';
  late EventFilters _filters;

  Future<void> _load(List<Category> categories, {bool more = false}) async {
    final f = _filters;
    final gen = more ? _generation : ++_generation;
    setState(() {
      _loading = true;
      _error = null;
      if (!more) _events = null;
    });
    try {
      final res = await eventsApi.searchPage({
        'keyword': f.keyword.isEmpty ? null : f.keyword,
        'categoryId': categories.where((c) => c.slug == f.category).map((c) => c.id).firstOrNull,
        'location': f.area.isEmpty ? null : f.area,
        'province': f.province.isEmpty ? null : f.province,
        'minPrice': f.free || f.minPrice.isEmpty ? null : f.minPrice,
        'maxPrice': f.free ? 0 : (f.maxPrice.isEmpty ? null : f.maxPrice),
        // Whole days: "Đến ngày" includes the events starting during that day.
        'startDateFrom': f.dateFrom.isEmpty ? null : iso(DateTime.parse(f.dateFrom)),
        'startDateTo': f.dateTo.isEmpty ? null : iso(DateTime.parse('${f.dateTo}T23:59:59')),
        'endDateFrom': notEndedFrom(),
        'limit': 24,
        'cursor': more ? _cursor : null,
      });
      if (!mounted || gen != _generation) return;
      setState(() {
        _events = [if (more) ...?_events, ...listOf(res['data'], EventItem.new)];
        _cursor = res['hasMore'] == true ? toStr(res['nextCursor']) : null;
      });
    } catch (e) {
      if (mounted && gen == _generation) setState(() => _error = errorText(e));
    } finally {
      if (mounted && gen == _generation) setState(() => _loading = false);
    }
  }

  void _apply(EventFilters f) => context.go(f.location);

  @override
  Widget build(BuildContext context) {
    _filters = EventFilters.fromUri(widget.uri);
    final f = _filters;
    final categoriesQuery = query('categories', eventsApi.categories, staleTime: const Duration(minutes: 5));
    final categories = categoriesQuery.data ?? const <Category>[];
    // A category filter needs the category ids first; a failed category list must not block the search.
    final ready = f.category.isEmpty || categoriesQuery.data != null || categoriesQuery.isError;
    if (ready && _loadedFor != f.location) {
      _loadedFor = f.location;
      scheduleMicrotask(() {
        if (mounted) _load(categories);
      });
    }
    final events = _events;

    return Scaffold(
      appBar: AppBar(title: Text(tr('Khám phá sự kiện')), actions: const [LanguageButton(), SizedBox(width: 4)]),
      body: RefreshIndicator(
        onRefresh: () => _load(categories),
        child: CustomScrollView(physics: const AlwaysScrollableScrollPhysics(), slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            sliver: SliverList.list(children: [
              SearchBox(text: f.keyword, onTap: () => context.push('/search?q=${Uri.encodeComponent(f.keyword)}')),
              12.h,
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                child: Row(children: [
                  PillChip(tr('Tất cả'), selected: f.category.isEmpty, onTap: () => _apply(f.copyWith(category: ''))),
                  for (final c in categories)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: PillChip(tr(c.name), selected: f.category == c.slug, onTap: () => _apply(f.copyWith(category: c.slug))),
                    ),
                ]),
              ),
              12.h,
              Wrap(spacing: 8, runSpacing: 8, children: [
                _FilterButton(
                  icon: Icons.calendar_today_outlined,
                  label: _dateLabel(f.dateFrom, f.dateTo),
                  active: f.dateFrom.isNotEmpty || f.dateTo.isNotEmpty,
                  onTap: () => _pickDates(f),
                ),
                _FilterButton(
                  icon: Icons.filter_alt_outlined,
                  label: '${tr('Bộ lọc')}${f.moreCount > 0 ? ' (${f.moreCount})' : ''}',
                  active: f.moreCount > 0,
                  onTap: () => _pickMore(f, categories),
                ),
                if (f.keyword.isNotEmpty) _FilterButton(icon: Icons.close, label: f.keyword, active: false, onTap: () => _apply(f.copyWith(keyword: ''))),
              ]),
              if (f.keyword.isNotEmpty) ...[16.h, H2(tr('Kết quả cho "{{keyword}}"', {'keyword': f.keyword}))],
              16.h,
              if (_error != null && events == null) LoadError(message: _error!, onRetry: () => _load(categories)),
              if (events == null && _error == null) ...[const EventCardSkeleton(), 14.h, const EventCardSkeleton()],
              if (events != null && events.isEmpty)
                EmptyState(tr('Không tìm thấy sự kiện phù hợp'), description: tr('Thử một từ khóa hoặc danh mục khác.'), icon: Icons.search_off),
            ]),
          ),
          if (events != null && events.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverLayoutBuilder(builder: (context, box) {
                final columns = (box.crossAxisExtent / 360).ceil().clamp(1, 4);
                return SliverList.builder(
                  itemCount: (events.length / columns).ceil(),
                  itemBuilder: (context, row) => Padding(
                    padding: const EdgeInsets.only(bottom: 22),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      for (var c = 0; c < columns; c++) ...[
                        if (c > 0) 14.w,
                        Expanded(child: row * columns + c < events.length ? EventCard(events[row * columns + c]) : const SizedBox.shrink()),
                      ],
                    ]),
                  ),
                );
              }),
            ),
          SliverToBoxAdapter(
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: events == null || _cursor == null
                    ? const SizedBox.shrink()
                    : Center(child: Btn(tr('Xem thêm'), kind: BtnKind.secondary, busy: _loading, onTap: () => _load(categories, more: true))),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  // ------------------------------------------------------------------ filters

  static List<(String, String, String)> _presets() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    DateTime plus(int d) => DateTime(today.year, today.month, today.day + d);
    // Saturday and Sunday of this week; on a Sunday, just today.
    final sunday = today.weekday == DateTime.sunday;
    final saturday = sunday ? today : plus(DateTime.saturday - today.weekday);
    final weekendEnd = sunday ? today : DateTime(saturday.year, saturday.month, saturday.day + 1);
    return [
      (tr('Tất cả các ngày'), '', ''),
      (tr('Hôm nay'), ymd(today), ymd(today)),
      (tr('Ngày mai'), ymd(plus(1)), ymd(plus(1))),
      (tr('Cuối tuần này'), ymd(saturday), ymd(weekendEnd)),
      (tr('Tháng này'), ymd(today), ymd(DateTime(today.year, today.month + 1, 0))),
    ];
  }

  static String _dateLabel(String from, String to) {
    for (final p in _presets()) {
      if (p.$2 == from && p.$3 == to) return p.$1;
    }
    String short(String v) => '${v.substring(8, 10)}/${v.substring(5, 7)}';
    if (from.isNotEmpty && to.isNotEmpty) return from == to ? short(from) : '${short(from)} – ${short(to)}';
    return from.isNotEmpty ? tr('Từ {{v0}}', {'v0': short(from)}) : tr('Đến {{v0}}', {'v0': short(to)});
  }

  Future<void> _pickDates(EventFilters f) async {
    final picked = await showSheet<(String, String)>(context, (context) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        H2(tr('Ngày diễn ra')),
        14.h,
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final p in _presets())
            PillChip(p.$1,
                selected: p.$2 == f.dateFrom && p.$3 == f.dateTo, selectedColor: C.brand500, onTap: () => Navigator.pop(context, (p.$2, p.$3))),
        ]),
        18.h,
        Btn(
          tr('Chọn khoảng ngày'),
          kind: BtnKind.secondary,
          expand: true,
          icon: Icons.date_range,
          onTap: () async {
            final now = DateTime.now();
            final from = DateTime.tryParse(f.dateFrom);
            final to = DateTime.tryParse(f.dateTo);
            final range = await showDateRangePicker(
              context: context,
              firstDate: DateTime(now.year - 1),
              lastDate: DateTime(now.year + 3, 12, 31),
              initialDateRange: from != null && to != null && !to.isBefore(from) ? DateTimeRange(start: from, end: to) : null,
            );
            if (range != null && context.mounted) Navigator.pop(context, (ymd(range.start), ymd(range.end)));
          },
        ),
      ]);
    });
    if (picked != null && mounted) _apply(f.copyWith(dateFrom: picked.$1, dateTo: picked.$2));
  }

  Future<void> _pickMore(EventFilters f, List<Category> categories) async {
    final picked = await showSheet<EventFilters>(context, (_) => _MoreFilters(f, categories));
    if (picked != null && mounted) _apply(picked);
  }
}

class _FilterButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  const _FilterButton({required this.icon, required this.label, required this.active, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final fg = active ? Colors.white : C.ink700;
    return Material(
      color: active ? C.brand500 : Colors.white,
      shape: StadiumBorder(side: BorderSide(color: active ? C.brand500 : C.ink200)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 16, color: fg),
            7.w,
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 200),
              child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: fg, fontSize: 13.5, fontWeight: FontWeight.w600)),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Vietnam's provinces and their wards, shared with the event wizard.
Future<List<(String, List<String>)>> loadProvinces() async {
  final raw = jsonDecode(await rootBundle.loadString('assets/data/vn-admin-units.json')) as List;
  return [for (final p in raw) (p['n'] as String, [for (final w in p['w'] as List) '$w'])];
}

class _MoreFilters extends StatefulWidget {
  final EventFilters value;
  final List<Category> categories;
  const _MoreFilters(this.value, this.categories);
  @override
  State<_MoreFilters> createState() => _MoreFiltersState();
}

class _MoreFiltersState extends State<_MoreFilters> {
  // Đà Lạt addresses end with their province.
  static const _areas = [('', 'Toàn quốc'), ('Hồ Chí Minh', 'Hồ Chí Minh'), ('Hà Nội', 'Hà Nội'), ('Lâm Đồng', 'Đà Lạt')];
  late EventFilters _f = widget.value;
  late bool _other = _f.province.isNotEmpty;
  List<String> _provinces = [];

  @override
  void initState() {
    super.initState();
    loadProvinces().then((p) {
      if (mounted) setState(() => _provinces = [for (final x in p) x.$1]);
    });
  }

  @override
  Widget build(BuildContext context) {
    final priceError = !_f.free && _f.minPrice.isNotEmpty && _f.maxPrice.isNotEmpty && int.parse(_f.minPrice) > int.parse(_f.maxPrice)
        ? tr('Giá từ không được lớn hơn giá đến')
        : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      H2(tr('Vị trí')),
      10.h,
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (value, label) in _areas)
          PillChip(tr(label), selected: !_other && _f.area == value, selectedColor: C.brand500, onTap: () {
            setState(() {
              _other = false;
              _f = _f.copyWith(area: value, province: '');
            });
          }),
        PillChip(tr('Vị trí khác'), selected: _other, selectedColor: C.brand500, onTap: () {
          setState(() {
            _other = true;
            _f = _f.copyWith(area: '');
          });
        }),
      ]),
      if (_other) ...[
        10.h,
        SelectField<String>(
          value: _f.province,
          searchable: true,
          options: [('', tr('— Chọn tỉnh / thành phố —')), for (final p in _provinces) (p, p)],
          onChanged: (v) => setState(() => _f = _f.copyWith(province: v)),
        ),
      ],
      22.h,
      H2(tr('Giá tiền')),
      10.h,
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: TextInput(label: tr('Giá từ'), hint: '0', digits: true, maxLength: 9, enabled: !_f.free, value: _f.minPrice, onChanged: (v) => setState(() => _f = _f.copyWith(minPrice: v))),
        ),
        12.w,
        Expanded(
          child: TextInput(label: tr('Giá đến'), digits: true, maxLength: 9, enabled: !_f.free, value: _f.maxPrice, onChanged: (v) => setState(() => _f = _f.copyWith(maxPrice: v))),
        ),
      ]),
      ErrorBox(priceError, top: 8),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(tr('Miễn phí'), style: const TextStyle(fontSize: 14.5)),
        value: _f.free,
        onChanged: (v) => setState(() => _f = _f.copyWith(free: v)),
      ),
      10.h,
      H2(tr('Thể loại')),
      10.h,
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final c in widget.categories)
          PillChip(tr(c.name),
              selected: _f.category == c.slug,
              selectedColor: C.brand500,
              onTap: () => setState(() => _f = _f.copyWith(category: _f.category == c.slug ? '' : c.slug))),
      ]),
      24.h,
      Row(children: [
        Expanded(
          child: Btn(tr('Thiết lập lại'), kind: BtnKind.secondary, expand: true, onTap: () {
            final v = widget.value;
            Navigator.pop(context, EventFilters(keyword: v.keyword, dateFrom: v.dateFrom, dateTo: v.dateTo));
          }),
        ),
        12.w,
        Expanded(child: Btn(tr('Áp dụng'), expand: true, onTap: priceError != null ? null : () => Navigator.pop(context, _f))),
      ]),
    ]);
  }
}

// -------------------------------------------------------------------- search

/// Search as you type: events, artists and organizers together; "Xem tất cả" opens the full results.
class SearchScreen extends StatefulWidget {
  final String initial;
  const SearchScreen({super.key, this.initial = ''});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> with QueryMixin {
  late String _text = widget.initial;
  late String _debounced = widget.initial.trim();
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _typed(String v) {
    setState(() => _text = v);
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 250), () {
      if (mounted) setState(() => _debounced = _text.trim());
    });
  }

  void _seeAll() => context.go(EventFilters(keyword: _text.trim()).location);

  @override
  Widget build(BuildContext context) {
    final q = _debounced;
    final on = q.isNotEmpty;
    const fresh = Duration(seconds: 30);
    final events = query('suggest/events/$q', () => eventsApi.search({'keyword': q, 'endDateFrom': notEndedFrom(), 'limit': 5, 'sort': 'relevance'}),
        enabled: on, staleTime: fresh);
    final artists = query('suggest/artists/$q', () => artistsApi.search(q: q, limit: 5), enabled: on, staleTime: fresh);
    final organizers = query('suggest/organizers/$q', () => organizersApi.list(q: q, limit: 5), enabled: on, staleTime: fresh);
    final eventList = events.data ?? const <EventItem>[];
    final artistList = artists.data?.data ?? const <Artist>[];
    final organizerList = organizers.data?.data ?? const <PublicOrganizer>[];
    final nothing = eventList.isEmpty && artistList.isEmpty && organizerList.isEmpty;
    final loading = events.isLoading || artists.isLoading || organizers.isLoading || q != _text.trim();

    Widget heading(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
          child: Text(t.toUpperCase(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: C.ink400, letterSpacing: 0.5)),
        );
    Widget row(Widget image, String title, String? sub, String path) => InkWell(
          onTap: () => context.push(path),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            child: Row(children: [
              image,
              12.w,
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, color: C.ink800)),
                  if (sub != null) Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: C.ink500)),
                ]),
              ),
            ]),
          ),
        );

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsets.only(right: 16),
          child: TextInput(
            value: _text,
            autofocus: true,
            hint: tr('Tìm sự kiện, nghệ sĩ, nhà tổ chức...'),
            onChanged: _typed,
            onSubmitted: (_) => _seeAll(),
          ),
        ),
      ),
      body: !on
          ? const SizedBox.shrink()
          : PageList(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
              if (nothing)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Muted(loading ? tr('Đang tìm…') : '${tr('Không tìm thấy kết quả cho “')}$q”.'),
                ),
              if (eventList.isNotEmpty) heading(tr('Sự kiện')),
              for (final e in eventList)
                row(NetImage(e.posterUrl ?? e.bannerUrl, width: 44, height: 44, radius: 8), e.title, '${formatDate(e.start)} · ${e.venueName}', '/events/${e.id}'),
              if (artistList.isNotEmpty) heading(tr('Nghệ sĩ')),
              for (final a in artistList) row(Avatar(url: a.avatarUrl, name: a.name), a.name, null, '/artists/${a.id}'),
              if (organizerList.isNotEmpty) heading(tr('Nhà tổ chức')),
              for (final o in organizerList) row(Avatar(url: o.avatarUrl, name: o.fullName), o.fullName, null, '/organizers/${o.id}'),
              12.h,
              Align(
                alignment: Alignment.centerLeft,
                child: LinkText('${tr('Xem tất cả kết quả cho “')}${_text.trim()}” →', onTap: _seeAll),
              ),
            ]),
    );
  }
}
