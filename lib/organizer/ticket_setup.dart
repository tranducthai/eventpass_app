import 'package:flutter/material.dart';

import '../core/apis.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../core/query.dart';
import '../core/theme.dart';
import '../core/validation.dart';
import '../widgets/ui.dart';

const _deliveryLabels = {'E_TICKET': 'Vé điện tử', 'PRINT_AT_HOME': 'Vé tự in'};

// -------------------------------------------------------------- ticket types

class _TierForm {
  String name = '', price = '', total = '', delivery = 'E_TICKET', description = '', min = '1', max = '';
  bool hidden = false;
  _TierForm();
  _TierForm.of(TicketType t)
      : name = t.name,
        price = '${t.price.round()}',
        total = '${t.total}',
        delivery = t.deliveryMethod,
        description = t.description ?? '',
        min = '${t.minPerOrder}',
        max = t.maxPerOrder == null ? '' : '${t.maxPerOrder}',
        hidden = t.isHidden;

  bool get complete => name.trim().isNotEmpty && price.isNotEmpty && total.isNotEmpty;

  /// Same bounds as event-service's ticket-type DTOs.
  void validate(int sold) {
    final totalValue = int.tryParse(total) ?? 0;
    final minValue = int.tryParse(min) ?? 1;
    final maxValue = int.tryParse(max);
    check([
      Rules.length(name, 'Tên hạng vé', 1, 100),
      Rules.money(price, 'Giá vé'),
      sold > 0 && totalValue < sold ? 'Không thể giảm số lượng dưới $sold vé đã bán' : null,
      Rules.integer(total, 'Số lượng vé', 1, 100000),
      Rules.integer(min.isEmpty ? '1' : min, 'Số vé tối thiểu mỗi giao dịch', 1, 100),
      Rules.integer(max, 'Số vé tối đa mỗi giao dịch', 1, 100, optional: true),
      maxValue != null && maxValue < minValue ? 'Số vé tối đa mỗi giao dịch không được nhỏ hơn số vé tối thiểu' : null,
      minValue > totalValue ? 'Số vé tối thiểu mỗi giao dịch không được lớn hơn tổng số vé' : null,
      description.length > 2000 ? 'Mô tả quyền lợi tối đa 2000 ký tự' : null,
    ]);
  }

  J get payload => {
        'name': name.trim(),
        'price': int.parse(price),
        'quantityTotal': int.parse(total),
        'deliveryMethod': delivery,
        'description': description,
        'minPerOrder': int.tryParse(min) ?? 1,
        'maxPerOrder': int.tryParse(max),
        'isHidden': hidden,
      };
}

class TicketTypeManager extends StatelessWidget {
  final EventItem event;
  const TicketTypeManager(this.event, {super.key});

  void _edit(BuildContext context, {TicketType? tier, String? showtimeId}) =>
      showSheet<void>(context, (_) => _TierSheet(event: event, tier: tier, showtimeId: showtimeId));

  @override
  Widget build(BuildContext context) {
    final shows = event.showtimes;
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const H2('Loại vé'),
        12.h,
        if (shows.isEmpty) ...[
          if (event.ticketTypes.isEmpty) const Muted('Chưa có loại vé nào — thêm ít nhất một loại.'),
          for (final t in event.ticketTypes) _row(context, t),
          6.h,
          Btn('Thêm loại vé', kind: BtnKind.secondary, small: true, icon: Icons.add, onTap: () => _edit(context)),
        ] else
          // With a schedule, every tier belongs to one showtime.
          for (final s in shows) ...[
            Text('Buổi ${formatDateTime(s.start)}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.ink500)),
            6.h,
            if (!event.ticketTypes.any((t) => t.showtimeId == s.id)) const Muted('Chưa có hạng vé cho buổi này.'),
            for (final t in event.ticketTypes.where((t) => t.showtimeId == s.id)) _row(context, t),
            LinkText('+ Thêm loại vé cho buổi này', size: 13, onTap: () => _edit(context, showtimeId: s.id)),
            14.h,
          ],
      ]),
    );
  }

  Widget _row(BuildContext context, TicketType t) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
        decoration: BoxDecoration(border: Border.all(color: C.ink100), borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text(t.name, style: const TextStyle(fontWeight: FontWeight.w700, color: C.ink800)),
                AppBadge(_deliveryLabels[t.deliveryMethod] ?? t.deliveryMethod, tone: t.deliveryMethod == 'E_TICKET' ? Tone.brand : Tone.neutral),
                if (t.isHidden) const AppBadge('Đang ẩn', tone: Tone.warning),
                if (t.sold >= t.total) const AppBadge('Hết vé', tone: Tone.danger),
              ]),
              3.h,
              Muted('${t.price == 0 ? 'Miễn phí' : formatVnd(t.price)} · Đã bán ${formatNumber(t.sold)}/${formatNumber(t.total)}', size: 13),
              if (t.minPerOrder > 1 || t.maxPerOrder != null)
                Muted('Mỗi giao dịch: tối thiểu ${t.minPerOrder}${t.maxPerOrder == null ? '' : ', tối đa ${t.maxPerOrder}'} vé', size: 12, color: C.ink400),
              if ((t.description ?? '').isNotEmpty)
                Text(t.description!, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: C.ink500)),
            ]),
          ),
          IconButton(tooltip: 'Sửa', icon: const Icon(Icons.edit_outlined, size: 20, color: C.ink500), onPressed: () => _edit(context, tier: t)),
        ]),
      );
}

class _TierSheet extends StatefulWidget {
  final EventItem event;
  final TicketType? tier;
  final String? showtimeId;
  const _TierSheet({required this.event, this.tier, this.showtimeId});
  @override
  State<_TierSheet> createState() => _TierSheetState();
}

class _TierSheetState extends State<_TierSheet> with ActionMixin {
  late final _f = widget.tier == null ? _TierForm() : _TierForm.of(widget.tier!);

  Future<void> _save() async {
    final tier = widget.tier;
    final ok = await act(() async {
      _f.validate(tier?.sold ?? 0);
      if (tier == null) {
        await eventsApi.createTicketType(widget.event.id, {..._f.payload, if (widget.showtimeId != null) 'showtimeId': widget.showtimeId});
      } else {
        await eventsApi.updateTicketType(tier.id, _f.payload);
      }
    }, fallback: tier == null ? 'Không thể tạo loại vé.' : 'Không thể lưu loại vé.');
    if (!ok) return;
    queries.invalidate('event/${widget.event.id}');
    queries.invalidate('events');
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final sold = widget.tier?.sold ?? 0;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      H2(widget.tier == null ? 'Thêm loại vé' : 'Sửa loại vé'),
      14.h,
      TextInput(label: 'Tên loại vé', required: true, maxLength: 100, value: _f.name, onChanged: (v) => setState(() => _f.name = v)),
      12.h,
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: TextInput(
            label: 'Giá (VND)',
            required: true,
            digits: true,
            maxLength: 10,
            hint: '0 = miễn phí',
            helper: _f.price.isEmpty ? null : (int.tryParse(_f.price) == 0 ? 'Miễn phí' : formatVnd(int.tryParse(_f.price) ?? 0)),
            value: _f.price,
            onChanged: (v) => setState(() => _f.price = v),
          ),
        ),
        12.w,
        Expanded(child: TextInput(label: 'Số lượng', required: true, digits: true, maxLength: 6, value: _f.total, onChanged: (v) => setState(() => _f.total = v))),
      ]),
      if (sold > 0) Padding(padding: const EdgeInsets.only(top: 6), child: Muted('Đã bán $sold vé — không thể giảm số lượng xuống dưới mức này.', size: 12, color: C.ink400)),
      12.h,
      TextInput(
        label: 'Quyền lợi / mô tả (không bắt buộc)',
        minLines: 3,
        maxLength: 2000,
        hint: '- Khu vực đứng gần sân khấu\n- Tặng kèm lightstick',
        value: _f.description,
        onChanged: (v) => setState(() => _f.description = v),
      ),
      12.h,
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: TextInput(label: 'Tối thiểu / giao dịch', digits: true, maxLength: 3, value: _f.min, onChanged: (v) => setState(() => _f.min = v))),
        12.w,
        Expanded(
          child: TextInput(label: 'Tối đa / giao dịch', digits: true, maxLength: 3, hint: 'Không giới hạn', value: _f.max, onChanged: (v) => setState(() => _f.max = v)),
        ),
      ]),
      12.h,
      SelectField<String>(
        label: 'Hình thức',
        value: _f.delivery,
        options: [for (final e in _deliveryLabels.entries) (e.key, e.value)],
        onChanged: (v) => setState(() => _f.delivery = v),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Ẩn (chưa mở bán)', style: TextStyle(fontSize: 14.5)),
        value: _f.hidden,
        onChanged: (v) => setState(() => _f.hidden = v),
      ),
      ErrorBox(error),
      14.h,
      Row(children: [
        Expanded(child: Btn('Hủy', kind: BtnKind.secondary, expand: true, onTap: () => Navigator.pop(context))),
        12.w,
        Expanded(child: Btn('Lưu', expand: true, busy: busy, onTap: _f.complete ? _save : null)),
      ]),
    ]);
  }
}

// ----------------------------------------------------------------- showtimes

/// "Lịch diễn" of a multi-date event: list, add one or a whole series (date range + weekdays, same hours),
/// optionally copying the ticket tiers of an existing showtime, and delete unsold ones.
class ShowtimeManager extends StatefulWidget {
  final EventItem event;
  const ShowtimeManager(this.event, {super.key});
  @override
  State<ShowtimeManager> createState() => _ShowtimeManagerState();
}

class _ShowtimeManagerState extends State<ShowtimeManager> with ActionMixin {
  static const _maxPerAdd = 120;
  bool _series = false;
  String _date = '', _from = '', _to = '', _copyFrom = '';
  TimeOfDay _start = const TimeOfDay(hour: 19, minute: 0), _end = const TimeOfDay(hour: 21, minute: 0);
  final _days = {1, 2, 3, 4, 5, 6, 7};
  String? _notice;

  List<(DateTime, DateTime)> _slots() {
    final dates = <DateTime>[];
    if (!_series) {
      if (_date.isNotEmpty) dates.add(DateTime.parse(_date));
    } else if (_from.isNotEmpty && _to.isNotEmpty) {
      final last = DateTime.parse(_to);
      for (var d = DateTime.parse(_from); !d.isAfter(last); d = DateTime(d.year, d.month, d.day + 1)) {
        if (_days.contains(d.weekday)) dates.add(d);
      }
    }
    return [
      for (final d in dates)
        () {
          final start = DateTime(d.year, d.month, d.day, _start.hour, _start.minute);
          var end = DateTime(d.year, d.month, d.day, _end.hour, _end.minute);
          // An end earlier than the start means the show runs past midnight.
          if (!end.isAfter(start)) end = DateTime(d.year, d.month, d.day + 1, _end.hour, _end.minute);
          return (start, end);
        }(),
    ];
  }

  Future<void> _add() async {
    final slots = _slots();
    var added = 0;
    final ok = await act(() async {
      check([
        !_series && _date.isEmpty ? 'Chọn ngày diễn' : null,
        _series && (_from.isEmpty || _to.isEmpty) ? 'Chọn khoảng ngày' : null,
        _series && _from.isNotEmpty && _to.isNotEmpty && _to.compareTo(_from) < 0 ? 'Ngày kết thúc chuỗi phải sau ngày bắt đầu' : null,
        slots.isEmpty ? 'Không có ngày nào khớp các thứ đã chọn' : null,
        slots.length > _maxPerAdd ? 'Tối đa $_maxPerAdd buổi mỗi lần thêm' : null,
        slots.any((s) => !s.$1.isAfter(DateTime.now())) ? 'Giờ bắt đầu buổi phải sau thời điểm hiện tại' : null,
      ]);
      added = await eventsApi.createShowtimes(
        widget.event.id,
        [for (final (a, b) in slots) {'startTime': iso(a), 'endTime': iso(b)}],
        copyFrom: _copyFrom,
      );
    }, fallback: 'Không thể thêm buổi.');
    if (!mounted) return;
    setState(() => _notice = ok ? 'Đã thêm $added buổi.' : null);
    if (ok) queries.invalidate('event/${widget.event.id}');
  }

  Future<void> _remove(Showtime s) async {
    if (!await confirmDialog(context, 'Xóa buổi này cùng các hạng vé của nó?', ok: 'Xóa')) return;
    if (await act(() => eventsApi.removeShowtime(s.id), fallback: 'Không thể xóa buổi.')) queries.invalidate('event/${widget.event.id}');
  }

  @override
  Widget build(BuildContext context) {
    final shows = widget.event.showtimes;
    final tiers = widget.event.ticketTypes;
    final count = _slots().length;
    final today = DateTime.now();
    const weekdays = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const H2('Lịch diễn'),
        4.h,
        Muted(shows.isEmpty
            ? 'Sự kiện đang diễn một buổi. Thêm buổi nếu sự kiện diễn ra nhiều ngày / nhiều khung giờ — mỗi buổi có hạng vé và số lượng riêng.'
            : '${shows.length} buổi — thời gian sự kiện được tính tự động từ buổi sớm nhất đến buổi muộn nhất.'),
        10.h,
        for (final s in shows)
          Builder(builder: (context) {
            final own = tiers.where((t) => t.showtimeId == s.id);
            final sold = own.fold<int>(0, (n, t) => n + t.sold);
            final total = own.fold<int>(0, (n, t) => n + t.total);
            return Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
              decoration: BoxDecoration(border: Border.all(color: C.ink100), borderRadius: BorderRadius.circular(10)),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${formatDateTime(s.start)} → ${hhmm(s.end)}', style: const TextStyle(fontWeight: FontWeight.w600, color: C.ink800, fontSize: 13.5)),
                    Muted('${own.length} hạng vé · $sold/$total vé', size: 12),
                  ]),
                ),
                IconButton(
                  tooltip: sold > 0 ? 'Đã bán vé — không thể xóa' : 'Xóa buổi',
                  icon: Icon(Icons.delete_outline, size: 20, color: sold > 0 ? C.ink300 : C.red600),
                  onPressed: sold > 0 || busy ? null : () => _remove(s),
                ),
              ]),
            );
          }),
        const Divider(height: 28),
        Segmented<bool>(value: _series, options: const [(false, 'Thêm 1 buổi'), (true, 'Thêm nhiều buổi')], onChanged: (v) => setState(() => _series = v)),
        12.h,
        if (!_series)
          DateField(label: 'Ngày diễn', value: _date, min: today, onChanged: (v) => setState(() => _date = v))
        else ...[
          Row(children: [
            Expanded(child: DateField(label: 'Từ ngày', value: _from, min: today, onChanged: (v) => setState(() => _from = v))),
            12.w,
            Expanded(
              child: DateField(label: 'Đến ngày', value: _to, min: _from.isEmpty ? today : DateTime.parse(_from), onChanged: (v) => setState(() => _to = v)),
            ),
          ]),
          12.h,
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final (i, label) in weekdays.indexed)
              PillChip(label,
                  selected: _days.contains(i + 1),
                  selectedColor: C.green600,
                  onTap: () => setState(() => _days.contains(i + 1) ? _days.remove(i + 1) : _days.add(i + 1))),
          ]),
        ],
        12.h,
        Row(children: [
          Expanded(child: _time('Giờ bắt đầu', _start, (t) => _start = t)),
          12.w,
          Expanded(child: _time('Giờ kết thúc', _end, (t) => _end = t)),
        ]),
        if (shows.isNotEmpty) ...[
          12.h,
          SelectField<String>(
            label: 'Sao chép hạng vé từ',
            value: _copyFrom,
            options: [
              ('', '— Không sao chép —'),
              for (final s in shows) (s.id, '${formatDateTime(s.start)} (${tiers.where((t) => t.showtimeId == s.id).length} hạng vé)'),
            ],
            onChanged: (v) => setState(() => _copyFrom = v),
          ),
        ],
        ErrorBox(error),
        if (_notice != null && error == null) Padding(padding: const EdgeInsets.only(top: 12), child: NoteBox(_notice!, tone: Tone.success)),
        14.h,
        Btn(count > 1 ? 'Thêm $count buổi' : 'Thêm buổi', busy: busy, onTap: count == 0 ? null : _add),
      ]),
    );
  }

  Widget _time(String label, TimeOfDay value, ValueChanged<TimeOfDay> set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        FieldLabel(label),
        PickerBox(
          text: '${pad2(value.hour)}:${pad2(value.minute)}',
          icon: Icons.schedule,
          onTap: () async {
            final t = await showTimePicker(context: context, initialTime: value);
            if (t != null && mounted) setState(() => set(t));
          },
        ),
      ]);
}

// -------------------------------------------------------------------- lineup

/// Artists of a music or stage event. With an [event] changes are saved at once; before the event exists the
/// wizard passes [draft] and attaches them after creating it.
class LineupManager extends StatefulWidget {
  final EventItem? event;
  final List<Artist> draft;
  final ValueChanged<List<Artist>>? onDraft;
  const LineupManager({super.key, this.event, this.draft = const [], this.onDraft});
  @override
  State<LineupManager> createState() => _LineupManagerState();
}

class _LineupManagerState extends State<LineupManager> with ActionMixin {
  List<Artist> get _items => widget.event?.lineup ?? widget.draft;

  Future<void> _remove(Artist a) async {
    final event = widget.event;
    if (event == null) {
      widget.onDraft?.call(widget.draft.where((x) => x.id != a.id).toList());
    } else if (await act(() => artistsApi.detach(event.id, a.id), fallback: 'Không thể xóa nghệ sĩ.')) {
      queries.invalidate('event/${event.id}');
    }
  }

  Future<void> _pick() async {
    final artist = await showSheet<Artist>(context, (_) => _ArtistPicker({for (final a in _items) a.id}));
    if (artist == null || !mounted) return;
    final event = widget.event;
    if (event == null) {
      widget.onDraft?.call([...widget.draft, artist]);
    } else if (await act(() => artistsApi.attach(event.id, artist.id), fallback: 'Không thể thêm nghệ sĩ.')) {
      queries.invalidate('event/${event.id}');
    }
  }

  @override
  Widget build(BuildContext context) => AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const H2('Nghệ sĩ tham gia (Lineup)'),
          10.h,
          if (_items.isNotEmpty)
            Wrap(spacing: 8, children: [
              for (final a in _items)
                InputChip(
                  avatar: Avatar(url: a.avatarUrl, name: a.name, size: 24),
                  label: Text(a.name),
                  onDeleted: busy ? null : () => _remove(a),
                  deleteButtonTooltipMessage: 'Xóa ${a.name}',
                ),
            ]),
          8.h,
          Btn('Chọn nghệ sĩ', kind: BtnKind.secondary, small: true, icon: Icons.add, busy: busy, onTap: _pick),
          ErrorBox(error),
        ]),
      );
}

class _ArtistPicker extends StatefulWidget {
  final Set<String> added;
  const _ArtistPicker(this.added);
  @override
  State<_ArtistPicker> createState() => _ArtistPickerState();
}

class _ArtistPickerState extends State<_ArtistPicker> with QueryMixin {
  String _q = '';
  @override
  Widget build(BuildContext context) {
    final mine = query('artists/mine', artistsApi.mine);
    final term = _q.trim().toLowerCase();
    final list = (mine.data ?? const <MyArtist>[]).where((a) => a.status == 'APPROVED' && (term.isEmpty || a.name.toLowerCase().contains(term))).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const H2('Chọn nghệ sĩ đang hoạt động'),
      12.h,
      TextInput(value: _q, hint: 'Tìm theo tên...', prefix: const Icon(Icons.search, size: 20), onChanged: (v) => setState(() => _q = v)),
      8.h,
      if (mine.isLoading) const Loading(height: 120),
      if (!mine.isLoading && list.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Muted(term.isEmpty
              ? 'Bạn chưa có nghệ sĩ nào đang hoạt động. Gửi yêu cầu thêm nghệ sĩ ở mục Nghệ sĩ, chờ quản trị viên duyệt.'
              : 'Không có nghệ sĩ nào khớp.'),
        ),
      for (final a in list)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Avatar(url: a.avatarUrl, name: a.name),
          title: Text(a.name, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
          trailing: widget.added.contains(a.id) ? const Muted('✓ Đã thêm', color: C.green600) : const Icon(Icons.add, color: C.brand600),
          onTap: widget.added.contains(a.id) ? null : () => Navigator.pop<Artist>(context, a),
        ),
    ]);
  }
}

/// Sports or workshop events have no lineup; category slugs vary, hence the loose match.
bool categorySupportsLineup(String? slug) =>
    slug != null && const ['music', 'am-nhac', 'san-khau-nghe-thuat', 'nhac-song'].any((s) => slug.contains(s));
