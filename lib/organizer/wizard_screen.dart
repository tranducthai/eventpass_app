import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/api_client.dart';
import '../core/apis.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../core/query.dart';
import '../core/rich_text.dart';
import '../core/theme.dart';
import '../core/validation.dart';
import '../customer/events_screen.dart' show loadProvinces;
import '../widgets/image_fields.dart';
import '../widgets/ui.dart';
import 'rich_editor.dart';
import 'seat_designer.dart';
import 'ticket_setup.dart';

const _steps = ['Thông tin sự kiện', 'Thời gian & Loại vé', 'Cài đặt', 'Thông tin thanh toán'];

const _modes = {
  'GENERAL': ('Chọn hạng vé', 'Khách chọn hạng vé & số lượng. Vé 0đ = đăng ký miễn phí, vẫn có vé QR.'),
  'SEATMAP': ('Chọn chỗ trên sơ đồ', 'Khách bấm chọn từng ghế trên sơ đồ sân khấu, như mua vé rạp phim.'),
  'FREE_ENTRY': ('Vào cửa tự do', 'Miễn phí, không cần vé hay đăng ký — trang sự kiện chỉ hiển thị thông tin.'),
};

/// What switching away from a mode deletes.
const _setupOf = {'GENERAL': 'các hạng vé và lịch diễn', 'SEATMAP': 'sơ đồ ghế', 'FREE_ENTRY': 'thiết lập'};

class _Form {
  String title = '', categoryId = '', banner = '', poster = '', logo = '', description = '';
  String organizerName = '', organizerDescription = '';
  List<String> gallery = [];
  bool online = false;
  String venue = '', province = '', ward = '', street = '', onlineUrl = '';
  List<Artist> lineup = [];

  String zoneMap = '', mode = 'GENERAL';
  DateTime? start, end;

  String maxTickets = '', minAge = '', terms = '';
  DateTime? salesStart, salesEnd;
  bool memberBenefits = false;

  String holder = '', account = '', bank = '', branch = '';
  String businessType = 'INDIVIDUAL', invoiceName = '', invoiceAddress = '', taxCode = '';

  _Form();

  _Form.of(EventItem e, J p)
      : title = e.title,
        categoryId = e.categoryId,
        banner = e.bannerUrl ?? '',
        poster = e.posterUrl ?? '',
        logo = e.organizerLogoUrl ?? '',
        description = e.description ?? '',
        organizerName = e.organizerName ?? '',
        organizerDescription = e.organizerDescription ?? '',
        gallery = [...e.galleryUrls],
        online = e.isOnline,
        venue = e.venueName,
        province = e.province ?? '',
        ward = toStr(e.raw['ward']) ?? '',
        // Older events have only the free-text address: keep it editable in the street field.
        street = (e.province ?? '').isNotEmpty || e.isOnline ? toStr(e.raw['streetAddress']) ?? '' : e.venueAddress,
        onlineUrl = toStr(p['onlineUrl']) ?? '',
        zoneMap = e.zoneMapUrl ?? '',
        mode = e.ticketMode,
        start = e.start,
        end = e.end,
        maxTickets = e.maxTicketsPerAccount == null ? '' : '${e.maxTicketsPerAccount}',
        minAge = e.minAge == null ? '' : '${e.minAge}',
        terms = e.terms ?? '',
        salesStart = e.salesStart,
        salesEnd = e.salesEnd,
        memberBenefits = e.memberBenefits,
        holder = toStr(p['payoutAccountHolder']) ?? '',
        account = toStr(p['payoutAccountNumber']) ?? '',
        bank = toStr(p['payoutBankName']) ?? '',
        branch = toStr(p['payoutBankBranch']) ?? '',
        businessType = toStr(p['invoiceBusinessType']) ?? 'INDIVIDUAL',
        invoiceName = toStr(p['invoiceName']) ?? '',
        invoiceAddress = toStr(p['invoiceAddress']) ?? '',
        taxCode = toStr(p['invoiceTaxCode']) ?? '';

  J get venueFields => online
      ? {'isOnline': true, 'venueName': venue.trim().isEmpty ? 'Trực tuyến' : venue.trim(), 'venueAddress': 'Sự kiện trực tuyến', 'province': '', 'ward': '', 'streetAddress': ''}
      : {
          'isOnline': false,
          'venueName': venue.trim(),
          'venueAddress': [street.trim(), ward, province].where((s) => s.isNotEmpty).join(', '),
          'province': province,
          'ward': ward,
          'streetAddress': street.trim(),
        };

  J get info => {
        'title': title.trim(),
        'categoryId': categoryId,
        'bannerUrl': banner,
        'posterUrl': poster,
        'organizerLogoUrl': logo,
        'galleryUrls': gallery,
        'description': description,
        'organizerName': organizerName,
        'organizerDescription': organizerDescription,
        ...venueFields,
      };

  void check1() => check([
        title.trim().isEmpty ? 'Nhập tên sự kiện.' : Rules.length(title, 'Tên sự kiện', 5, 100),
        if (online && !RegExp(r'^https?://[^\s/$.?#].\S*$', caseSensitive: false).hasMatch(onlineUrl.trim()))
          'Nhập link tham gia hợp lệ (bắt đầu bằng http:// hoặc https://).',
        if (!online) ...[
          venue.trim().isEmpty ? 'Nhập tên địa điểm.' : Rules.length(venue, 'Tên địa điểm', 2, 80),
          province.isEmpty ? 'Chọn Tỉnh/Thành.' : null,
          street.trim().isEmpty ? 'Nhập số nhà, đường.' : null,
        ],
        categoryId.isEmpty ? 'Chọn thể loại sự kiện.' : null,
        richTextToPlain(description).isEmpty && !description.contains('<img') ? 'Nhập thông tin sự kiện.' : null,
      ]);

  /// An unchanged past start (an old draft) isn't checked against now again.
  void check2(EventItem? saved) {
    if (saved?.showtimes.isNotEmpty ?? false) return; // dates come from the showtimes
    check([
      start == null || end == null ? 'Chọn thời gian bắt đầu và kết thúc.' : null,
      if (start != saved?.start) Rules.future(start, 'Thời gian bắt đầu'),
      Rules.after(end, start, 'Thời gian kết thúc phải sau thời gian bắt đầu.'),
      Rules.maxSpanDays(start, end, 90, 'Sự kiện kéo dài tối đa 90 ngày.'),
    ]);
  }

  void check3(EventItem e) => check([
        Rules.after(salesEnd, salesStart, 'Thời gian đóng bán phải sau thời gian mở bán.'),
        salesEnd != null && salesEnd!.isAfter(e.end) ? 'Thời gian đóng bán không được sau khi sự kiện kết thúc.' : null,
        Rules.integer(maxTickets, 'Số vé tối đa / tài khoản', 1, 100, optional: true),
        Rules.integer(minAge, 'Độ tuổi tối thiểu', 0, 99, optional: true),
      ]);

  void check4() => check([
        account.isNotEmpty && !RegExp(r'^\d{6,20}$').hasMatch(account) ? 'Số tài khoản chỉ gồm 6–20 chữ số.' : null,
        account.isNotEmpty && holder.trim().isEmpty ? 'Nhập tên chủ tài khoản.' : null,
        account.isNotEmpty && bank.trim().isEmpty ? 'Nhập tên ngân hàng.' : null,
        holder.trim().isNotEmpty && !RegExp(r"^[\p{L}\d][\p{L}\d\s.,&'()\-]*$", unicode: true).hasMatch(holder.trim()) ? 'Tên chủ tài khoản không hợp lệ.' : null,
        taxCode.trim().isNotEmpty && !RegExp(r'^\d{10}(-\d{3})?$').hasMatch(taxCode.trim()) ? 'Mã số thuế gồm 10 chữ số (hoặc dạng 0123456789-001).' : null,
      ]);
}

/// Only what actually changed: the server rejects even an unchanged date or venue on some events.
J _changed(J next, J current) => {
      for (final e in next.entries)
        if (jsonEncode(e.value ?? '') != jsonEncode(current[e.key] ?? '')) e.key: e.value,
    };

/// Creating and setting up an event in four steps, each saved on its own. The draft is created the first time
/// step 2 is saved (ticket types hang off it); from then on every step edits that draft.
class WizardScreen extends StatefulWidget {
  final String? eventId;

  /// 1 to 4
  final int step;
  const WizardScreen({super.key, this.eventId, this.step = 1});
  @override
  State<WizardScreen> createState() => _WizardScreenState();
}

class _WizardScreenState extends State<WizardScreen> with QueryMixin, ActionMixin {
  late String? _id = widget.eventId;
  late int _step = widget.step.clamp(1, 4);
  _Form? _form;
  String? _notice;
  bool _profileUsed = false;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _set(VoidCallback f) => setState(f);

  void _goTo(int step) {
    setState(() {
      _step = step;
      error = null;
      _notice = null;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _save(int target, EventItem? event, J? private) async {
    final f = _form!;
    EventItem? created;
    setState(() => _notice = null);
    final ok = await act(() async {
      switch (_step) {
        case 1:
          f.check1();
          if (event == null) return; // nothing to save yet: the draft is created on step 2
          final patch = _changed(f.info, event.raw);
          if (patch.isNotEmpty) await eventsApi.update(event.id, patch);
          if (f.online || (toStr(private?['onlineUrl']) ?? '').isNotEmpty) {
            await eventsApi.savePrivateInfo(event.id, {'onlineUrl': f.online ? f.onlineUrl.trim() : ''});
          }
        case 2:
          f.check1();
          f.check2(event);
          if (event == null) {
            final made = await eventsApi.create({
              for (final e in f.info.entries)
                if (e.value != '' || const {'province', 'ward', 'streetAddress'}.contains(e.key)) e.key: e.value,
              if (f.zoneMap.isNotEmpty) 'zoneMapUrl': f.zoneMap,
              'startTime': iso(f.start!),
              'endTime': iso(f.end!),
              'ticketMode': f.mode,
            });
            created = made;
            if (f.online) await eventsApi.savePrivateInfo(made.id, {'onlineUrl': f.onlineUrl.trim()});
            for (final a in f.lineup) {
              try {
                await artistsApi.attach(made.id, a.id);
              } catch (_) {
                // The draft exists: a missing artist can be added again from step 1.
              }
            }
            return;
          }
          final patch = <String, dynamic>{
            if (f.zoneMap != (event.zoneMapUrl ?? '')) 'zoneMapUrl': f.zoneMap,
            // A multi-showtime event's dates come from its showtimes: never sent from here.
            if (event.showtimes.isEmpty && f.start != event.start) 'startTime': iso(f.start!),
            if (event.showtimes.isEmpty && f.end != event.end) 'endTime': iso(f.end!),
          };
          if (patch.isNotEmpty) await eventsApi.update(event.id, patch);
        case 3:
          f.check3(event!);
          await eventsApi.update(event.id, {
            if (f.maxTickets.isNotEmpty) 'maxTicketsPerAccount': int.parse(f.maxTickets),
            'minAge': int.tryParse(f.minAge),
            'salesStartTime': f.salesStart == null ? null : iso(f.salesStart!),
            'salesEndTime': f.salesEnd == null ? null : iso(f.salesEnd!),
            'memberBenefits': f.memberBenefits,
            'terms': f.terms,
          });
        case 4:
          f.check4();
          await eventsApi.savePrivateInfo(event!.id, {
            'payoutAccountHolder': f.holder,
            'payoutAccountNumber': f.account,
            'payoutBankName': f.bank,
            'payoutBankBranch': f.branch,
            'invoiceBusinessType': f.businessType,
            'invoiceName': f.invoiceName,
            'invoiceAddress': f.invoiceAddress,
            'invoiceTaxCode': f.taxCode.trim(),
          });
      }
    }, fallback: 'Không thể lưu.');
    if (!mounted) return;
    final draft = created;
    if (draft != null) {
      // Even when a later part failed, the draft exists: continue on it instead of creating a second one.
      queries.invalidate('events');
      setState(() {
        _id = draft.id;
        _notice = ok ? 'Đã lưu sự kiện — thêm loại vé bên dưới rồi bấm Tiếp tục.' : null;
      });
      return;
    }
    if (!ok) {
      if (_scroll.hasClients) _scroll.jumpTo(0);
      return;
    }
    if (event != null) {
      queries.invalidate('event/${event.id}');
      queries.invalidate('event-private/${event.id}');
      queries.invalidate('events');
    }
    if (target > 4) {
      context.pushReplacement('/organization/events/${event!.id}');
    } else if (target != _step) {
      _goTo(target);
    } else {
      setState(() => _notice = event != null ? 'Đã lưu.' : 'Sự kiện sẽ được lưu khi bạn lưu thời gian ở bước 2.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = _id;
    final eventQuery = query('event/$id', () => eventsApi.getById(id!), enabled: id != null);
    final event = eventQuery.data;
    final private = query('event-private/$id', () => eventsApi.privateInfo(id!), enabled: id != null).data;
    final categories = query('categories', eventsApi.categories, staleTime: const Duration(minutes: 5)).data ?? const <Category>[];
    final me = query('me', authApi.me, enabled: id == null).data;

    if (_form == null && id == null) _form = _Form();
    if (_form == null && event != null && private != null) _form = _Form.of(event, private);
    final f = _form;
    // A new event starts with the organizer's profile.
    if (f != null && id == null && me != null && !_profileUsed) {
      _profileUsed = true;
      if (f.logo.isEmpty) f.logo = me.avatarUrl ?? '';
      if (f.organizerName.isEmpty) f.organizerName = me.fullName;
      if (f.organizerDescription.isEmpty) f.organizerDescription = me.organizerDescription ?? '';
    }

    if (f == null || (id != null && event == null)) {
      return Scaffold(
        appBar: AppBar(title: const Text('Thiết lập sự kiện')),
        body: eventQuery.isError ? LoadError(message: errorText(eventQuery.error), onRetry: eventQuery.refetch) : const Loading(),
      );
    }
    if (event != null && !event.organizerCanEdit) {
      return Scaffold(
        appBar: AppBar(title: const Text('Thiết lập sự kiện')),
        body: EmptyState(
          'Sự kiện đã gửi duyệt',
          description: 'Từ khi gửi duyệt, chỉ quản trị viên chỉnh sửa được sự kiện này.',
          icon: Icons.lock_outline,
          action: Btn('Xem sự kiện', onTap: () => context.pushReplacement('/organization/events/${event.id}')),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(event == null ? 'Tạo sự kiện' : 'Thiết lập sự kiện')),
      bottomNavigationBar: Material(
        color: Colors.white,
        elevation: 12,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Row(children: [
              Expanded(child: Btn('Lưu', kind: BtnKind.secondary, expand: true, onTap: busy ? null : () => _save(_step, event, private))),
              12.w,
              Expanded(flex: 2, child: Btn(_step == 4 ? 'Hoàn tất' : 'Tiếp tục', expand: true, busy: busy, onTap: () => _save(_step + 1, event, private))),
            ]),
          ),
        ),
      ),
      body: Column(children: [
        _stepper(event, private),
        Expanded(
          child: PageList(controller: _scroll, children: [
            if (error != null) ...[NoteBox(error!, tone: Tone.danger), 12.h],
            if (_notice != null && error == null) ...[NoteBox(_notice!, tone: Tone.success), 12.h],
            ...switch (_step) {
              1 => _step1(f, event, categories),
              2 => _step2(f, event),
              3 => _step3(f, event!),
              _ => _step4(f),
            },
          ]),
        ),
      ]),
    );
  }

  Widget _stepper(EventItem? event, J? private) {
    bool done(int n) => switch (n) {
          1 => event != null,
          2 => event != null && (event.ticketMode != 'GENERAL' || event.ticketTypes.isNotEmpty),
          3 => event != null && _step > 3,
          _ => (toStr(private?['payoutAccountNumber']) ?? '').isNotEmpty,
        };
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          for (var n = 1; n <= 4; n++) ...[
            if (n > 1) Expanded(child: Container(height: 2, margin: const EdgeInsets.symmetric(horizontal: 6), color: n <= _step ? C.brand300 : C.ink100)),
            Semantics(
              button: true,
              label: 'Bước $n: ${_steps[n - 1]}',
              child: InkWell(
                customBorder: const CircleBorder(),
                // Steps 3 and 4 edit the draft, so they need it to exist.
                onTap: busy || (n > 2 && event == null) ? null : () => _goTo(n),
                child: Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: n == _step || done(n) ? C.brand500 : C.ink100,
                    shape: BoxShape.circle,
                    border: n == _step ? Border.all(color: C.brand200, width: 3) : null,
                  ),
                  child: done(n) && n != _step
                      ? const Icon(Icons.check, size: 17, color: Colors.white)
                      : Text('$n', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: n == _step ? Colors.white : C.ink500)),
                ),
              ),
            ),
          ],
        ]),
        8.h,
        Text('Bước $_step: ${_steps[_step - 1]}', style: const TextStyle(fontWeight: FontWeight.w700, color: C.ink900)),
      ]),
    );
  }

  // ------------------------------------------------------------------ step 1

  List<(String, List<String>)> _provinces = [];

  @override
  void initState() {
    super.initState();
    loadProvinces().then((p) {
      if (mounted) setState(() => _provinces = p);
    });
  }

  List<Widget> _step1(_Form f, EventItem? event, List<Category> categories) {
    final slug = categories.where((c) => c.id == f.categoryId).firstOrNull?.slug;
    final wards = _provinces.where((p) => p.$1 == f.province).firstOrNull?.$2 ?? const <String>[];
    return [
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const H2('Hình ảnh'),
          12.h,
          ImageField(label: 'Ảnh bìa sự kiện', kind: 'banner', helper: 'Khuyến nghị 1280×720 (16:9).', value: f.banner, onChanged: (v) => _set(() => f.banner = v)),
          16.h,
          ImageField(
              label: 'Ảnh sự kiện (hiện trên thẻ sự kiện)',
              kind: 'banner',
              width: 180,
              aspectRatio: 4 / 5,
              helper: 'Ảnh dọc, khuyến nghị 720×900 (4:5).',
              value: f.poster,
              onChanged: (v) => _set(() => f.poster = v)),
        ]),
      ),
      14.h,
      AppCard(child: TextInput(label: 'Tên sự kiện', required: true, maxLength: 100, showCounter: true, value: f.title, onChanged: (v) => _set(() => f.title = v))),
      14.h,
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const FieldLabel('Địa chỉ sự kiện', required: true),
          Segmented<bool>(value: f.online, options: const [(false, 'Offline'), (true, 'Online')], onChanged: (v) => _set(() => f.online = v)),
          14.h,
          if (f.online) ...[
            TextInput(
                label: 'Nền tảng',
                maxLength: 80,
                hint: 'Zoom',
                helper: 'Hiển thị công khai, ví dụ: Zoom, Google Meet, YouTube Live.',
                value: f.venue,
                onChanged: (v) => _set(() => f.venue = v)),
            14.h,
            TextInput(
                label: 'Link tham gia',
                required: true,
                hint: 'https://...',
                keyboard: TextInputType.url,
                helper: 'Không hiển thị công khai — chỉ người đã mua vé thấy trên trang vé của họ.',
                value: f.onlineUrl,
                onChanged: (v) => _set(() => f.onlineUrl = v)),
          ] else ...[
            TextInput(label: 'Tên địa điểm', required: true, maxLength: 80, showCounter: true, value: f.venue, onChanged: (v) => _set(() => f.venue = v)),
            14.h,
            SelectField<String>(
              label: 'Tỉnh/Thành',
              required: true,
              searchable: true,
              value: f.province,
              options: [('', 'Chọn Tỉnh/Thành'), for (final p in _provinces) (p.$1, p.$1)],
              onChanged: (v) => _set(() {
                f.province = v;
                f.ward = '';
              }),
            ),
            14.h,
            SelectField<String>(
              label: 'Phường/Xã',
              searchable: true,
              enabled: f.province.isNotEmpty,
              value: f.ward,
              options: [('', 'Chọn Phường/Xã'), for (final w in wards) (w, w)],
              onChanged: (v) => _set(() => f.ward = v),
            ),
            14.h,
            TextInput(label: 'Số nhà, đường', required: true, maxLength: 80, showCounter: true, value: f.street, onChanged: (v) => _set(() => f.street = v)),
          ],
        ]),
      ),
      14.h,
      AppCard(
        child: SelectField<String>(
          label: 'Thể loại sự kiện',
          required: true,
          value: f.categoryId,
          options: [('', 'Vui lòng chọn'), for (final c in categories) (c.id, c.name)],
          onChanged: (v) => _set(() => f.categoryId = v),
        ),
      ),
      if (categorySupportsLineup(slug)) ...[14.h, LineupManager(event: event, draft: f.lineup, onDraft: (l) => _set(() => f.lineup = l))],
      14.h,
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          RichTextField(label: 'Thông tin sự kiện', required: true, value: f.description, onChanged: (v) => _set(() => f.description = v)),
          18.h,
          GalleryField(label: 'Ảnh minh họa', helper: 'Hiển thị trong phần giới thiệu sự kiện.', value: f.gallery, onChanged: (v) => _set(() => f.gallery = v)),
        ]),
      ),
    ];
  }

  // ------------------------------------------------------------------ step 2

  Future<void> _pickMode(String mode, _Form f, EventItem? event) async {
    if (event == null) return _set(() => f.mode = mode); // not saved yet: just a choice in the form
    if (mode == event.ticketMode) return;
    final hasSetup = event.isSeatMap || (event.ticketMode == 'GENERAL' && (event.ticketTypes.isNotEmpty || event.showtimes.isNotEmpty));
    if (hasSetup &&
        !await confirmDialog(context, 'Đổi sang "${_modes[mode]!.$1}" sẽ xóa ${_setupOf[event.ticketMode]} đã tạo cho sự kiện này.', ok: 'Đổi hình thức')) {
      return;
    }
    if (!await act(() => eventsApi.update(event.id, {'ticketMode': mode}), fallback: 'Không đổi được hình thức bán vé.') || !mounted) return;
    queries.remove('seat-layout/${event.id}');
    queries.invalidate('event/${event.id}');
    _set(() => f.mode = mode);
  }

  List<Widget> _step2(_Form f, EventItem? event) => [
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const H2('Thời gian'),
            12.h,
            if (event?.showtimes.isNotEmpty ?? false)
              const Muted('Sự kiện có nhiều buổi — thời gian được tính từ lịch các buổi bên dưới.')
            else ...[
              DateTimeField(label: 'Thời gian bắt đầu', required: true, value: f.start, min: DateTime.now(), onChanged: (v) => _set(() => f.start = v)),
              14.h,
              DateTimeField(label: 'Thời gian kết thúc', required: true, value: f.end, min: f.start ?? DateTime.now(), onChanged: (v) => _set(() => f.end = v)),
            ],
          ]),
        ),
        14.h,
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const H2('Hình minh họa sân khấu'),
            12.h,
            ImageField(
              label: 'Sơ đồ khu vé / sân khấu (ảnh)',
              kind: 'zone-map',
              fit: BoxFit.contain,
              helper: 'Hiển thị phía trên danh sách vé trên trang sự kiện, giúp khách hình dung vị trí từng hạng vé. Không bắt buộc.',
              value: f.zoneMap,
              onChanged: (v) => _set(() => f.zoneMap = v),
            ),
          ]),
        ),
        14.h,
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const H2('Hình thức bán vé'),
            12.h,
            for (final m in _modes.entries)
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: busy ? null : () => _pickMode(m.key, f, event),
                child: Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: f.mode == m.key ? C.brand50 : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(width: 2, color: f.mode == m.key ? C.brand500 : C.ink100),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(m.value.$1, style: TextStyle(fontWeight: FontWeight.w700, color: f.mode == m.key ? C.brand700 : C.ink700)),
                    Muted(m.value.$2, size: 12.5),
                  ]),
                ),
              ),
          ]),
        ),
        14.h,
        if (event == null)
          const NoteBox('Bấm Lưu hoặc Tiếp tục để lưu sự kiện — sau đó bạn thêm loại vé / sơ đồ ghế ngay tại bước này.')
        else if (event.ticketMode == 'GENERAL') ...[
          const Muted('Muốn tổ chức miễn phí nhưng vẫn cần đăng ký (giới hạn chỗ, có vé QR để check-in)? Tạo hạng vé giá 0đ.', size: 12.5),
          12.h,
          ShowtimeManager(event),
          14.h,
          TicketTypeManager(event),
        ] else if (event.isSeatMap)
          SeatMapDesigner(event.id)
        else
          const NoteBox('Vào cửa tự do — không cần thiết lập vé. Bấm Tiếp tục.', tone: Tone.success),
      ];

  // ------------------------------------------------------------- steps 3 and 4

  List<Widget> _step3(_Form f, EventItem event) => [
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const H2('Giới hạn mua vé'),
            12.h,
            TextInput(
                label: 'Số vé tối đa / tài khoản', digits: true, maxLength: 3, helper: 'Bỏ trống nếu không giới hạn.', value: f.maxTickets, onChanged: (v) => _set(() => f.maxTickets = v)),
            14.h,
            TextInput(label: 'Độ tuổi tối thiểu', digits: true, maxLength: 2, helper: 'Bỏ trống = mọi lứa tuổi.', value: f.minAge, onChanged: (v) => _set(() => f.minAge = v)),
          ]),
        ),
        14.h,
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const H2('Thời gian bán vé'),
            12.h,
            DateTimeField(
                label: 'Mở bán', clearable: true, helper: 'Bỏ trống = mở bán ngay khi sự kiện được duyệt.', value: f.salesStart, onChanged: (v) => _set(() => f.salesStart = v)),
            14.h,
            DateTimeField(label: 'Đóng bán', clearable: true, helper: 'Bỏ trống = bán đến khi sự kiện kết thúc.', value: f.salesEnd, onChanged: (v) => _set(() => f.salesEnd = v)),
          ]),
        ),
        14.h,
        AppCard(
          child: TextInput(
              label: 'Điều khoản & lưu ý', minLines: 5, maxLength: 20000, hint: 'Quy định vào cổng, đồ vật bị cấm, ...', value: f.terms, onChanged: (v) => _set(() => f.terms = v)),
        ),
        if (categorySupportsLineup(event.category?.slug)) ...[
          14.h,
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const H2('Ưu đãi thẻ thành viên'),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Áp dụng ưu đãi thẻ thành viên nghệ sĩ', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
                value: f.memberBenefits,
                onChanged: (v) => _set(() => f.memberBenefits = v),
              ),
              const Muted(
                'Khách có thẻ thành viên của nghệ sĩ trong lineup được mua vé sớm trước giờ mở bán và được giảm giá theo thẻ. Phần giảm giá trừ vào doanh thu vé của sự kiện. Cần đặt "Mở bán" ở trên để quyền mua sớm có tác dụng.',
                size: 12.5,
              ),
            ]),
          ),
        ],
      ];

  List<Widget> _step4(_Form f) {
    Widget field(String label, String value, ValueChanged<String> set, {int max = 100, String? hint, bool digits = false}) => Padding(
          padding: const EdgeInsets.only(top: 14),
          child: TextInput(label: label, value: value, maxLength: max, showCounter: true, hint: hint, digits: digits, onChanged: (v) => _set(() => set(v))),
        );
    return [
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const H2('Thông tin thanh toán'),
          6.h,
          const Muted('EventPass sẽ chuyển tiền bán vé đến tài khoản của bạn. Tiền bán vé (sau khi trừ phí dịch vụ) sẽ vào tài khoản sau khi xác nhận báo cáo bán vé từ 7 – 10 ngày.'),
          field('Chủ tài khoản', f.holder, (v) => f.holder = v),
          field('Số tài khoản', f.account, (v) => f.account = v, max: 20, digits: true),
          field('Tên ngân hàng', f.bank, (v) => f.bank = v, hint: 'VD: MB Bank'),
          field('Chi nhánh', f.branch, (v) => f.branch = v),
        ]),
      ),
      14.h,
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const H2('Hoá đơn đỏ'),
          14.h,
          SelectField<String>(
            label: 'Loại hình kinh doanh',
            value: f.businessType,
            options: const [('INDIVIDUAL', 'Cá nhân'), ('COMPANY', 'Doanh nghiệp')],
            onChanged: (v) => _set(() => f.businessType = v),
          ),
          field(f.businessType == 'COMPANY' ? 'Tên công ty' : 'Họ tên', f.invoiceName, (v) => f.invoiceName = v),
          field('Địa chỉ', f.invoiceAddress, (v) => f.invoiceAddress = v),
          field('Mã số thuế', f.taxCode, (v) => f.taxCode = v, max: 14),
        ]),
      ),
      12.h,
      const Muted('Thông tin này chỉ ban tổ chức và quản trị viên xem được.', size: 12.5, color: C.ink400),
    ];
  }
}
