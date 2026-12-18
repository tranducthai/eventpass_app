import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/api_client.dart';
import '../core/apis.dart';
import '../core/files.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../core/query.dart';
import '../core/theme.dart';
import '../core/validation.dart';
import '../widgets/content.dart';
import '../widgets/image_fields.dart';
import '../widgets/ui.dart';
import 'dashboard_screen.dart';

const _statusLabels = {'APPROVED': 'Đang hoạt động', 'PENDING': 'Đang chờ duyệt', 'REJECTED': 'Bị từ chối'};

/// The artists an organizer created or uses in their events. New ones wait for an admin's approval; changes to
/// a profile go through an admin.
class OrganizerArtistsScreen extends StatefulWidget {
  const OrganizerArtistsScreen({super.key});
  @override
  State<OrganizerArtistsScreen> createState() => _OrganizerArtistsScreenState();
}

class _OrganizerArtistsScreenState extends State<OrganizerArtistsScreen> with QueryMixin, ActionMixin {
  String _term = '', _status = '';

  Future<void> _export(List<MyArtist> list) => shareCsv(context, 'nghe-si', [
        'Mã nghệ sĩ', 'Tên nghệ sĩ', 'Trạng thái', 'Đã xác minh', 'Sự kiện đang được gán', 'Thẻ thành viên đang hoạt động', 'Mạng xã hội', 'Lý do từ chối', 'Ngày tạo', //
      ], [
        for (final a in list)
          [
            a.id, a.name, _statusLabels[a.status], a.isVerified ? 'Có' : 'Không', a.assignedEventCount, a.activeCards,
            a.socialLinks.entries.map((e) => '${e.key}: ${e.value}').join('; '), a.status == 'REJECTED' ? a.rejectedReason : '', csvDate(toDate(a.createdAt)), //
          ],
      ]);

  Future<void> _remove(MyArtist a) async {
    if (!await confirmDialog(context, 'Xoá nghệ sĩ "${a.name}"? Không khôi phục được.', ok: 'Xoá')) return;
    final ok = await act(() => artistsApi.remove(a.id), fallback: 'Không thể xoá nghệ sĩ.');
    if (ok) {
      queries.invalidate('artists');
    } else if (mounted) {
      toast(context, error ?? 'Không thể xoá nghệ sĩ.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = query('artists/mine', artistsApi.mine);
    final all = q.data ?? const <MyArtist>[];
    final term = _term.trim().toLowerCase();
    final list = all.where((a) => (_status.isEmpty || a.status == _status) && (term.isEmpty || a.name.toLowerCase().contains(term))).toList();
    return Scaffold(
      appBar: organizerAppBar(context, 'Nghệ sĩ', actions: [
        if (list.isNotEmpty) IconButton(tooltip: 'Xuất CSV', icon: const Icon(Icons.ios_share), onPressed: () => _export(list)),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: C.brand500,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Tạo nghệ sĩ mới'),
        onPressed: () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => const _CreateArtistPage())),
      ),
      body: PageList(padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), onRefresh: q.refetch, children: [
        if (all.isNotEmpty) ...[
          Segmented<String>(
            value: _status,
            options: [('', 'Tất cả'), for (final e in _statusLabels.entries) (e.key, e.value)],
            onChanged: (v) => setState(() => _status = v),
          ),
          12.h,
        ],
        if (all.length > 4) ...[
          TextInput(value: _term, hint: 'Tìm nghệ sĩ', prefix: const Icon(Icons.search, size: 20), onChanged: (v) => setState(() => _term = v)),
          12.h,
        ],
        if (q.isLoading)
          const Loading()
        else if (q.isError)
          LoadError(message: errorText(q.error), onRetry: q.refetch)
        else if (all.isEmpty)
          const EmptyState('Chưa có nghệ sĩ nào', description: 'Tạo nghệ sĩ để thêm vào lineup sự kiện của bạn.', icon: Icons.mic_external_on_outlined)
        else if (list.isEmpty)
          const EmptyState('Không có nghệ sĩ nào.')
        else
          for (final a in list) Padding(padding: const EdgeInsets.only(bottom: 12), child: _card(a)),
      ]),
    );
  }

  Widget _card(MyArtist a) {
    // Why "Xóa" is off (event-service checks the same).
    final reasons = [
      if ((a.activeCards ?? 0) > 0) 'còn ${a.activeCards} thẻ đang hiệu lực',
      if (a.assignedEventCount > 0) 'đang được gán vào ${a.assignedEventCount} sự kiện',
    ];
    return AppCard(
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: () => context.push('/organization/artists/${a.id}'),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Avatar(url: a.avatarUrl, name: a.name, size: 52, radius: 10),
            12.w,
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(a.name, style: const TextStyle(fontWeight: FontWeight.w700, color: C.ink900)),
                if (a.status == 'REJECTED' || a.status == 'PENDING')
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: AppBadge(a.status == 'REJECTED' ? 'Bị từ chối' : 'Chờ duyệt', tone: a.status == 'REJECTED' ? Tone.danger : Tone.warning),
                  ),
                if (a.status == 'REJECTED') Muted('Lý do từ chối: ${a.rejectedReason ?? ''}', size: 12.5, color: C.red600),
                Muted('${a.assignedEventCount} sự kiện đang được gán · ${a.activeCards == null ? '—' : formatNumber(a.activeCards!)} thẻ đang hoạt động', size: 12.5),
                if (toDate(a.createdAt) != null) Muted('Tạo ngày ${formatDate(toDate(a.createdAt)!)}', size: 12.5, color: C.ink400),
              ]),
            ),
            // Only for artists this organizer manages.
            if (a.activeCards != null)
              IconButton(
                tooltip: 'Xóa',
                icon: Icon(Icons.delete_outline, color: reasons.isEmpty ? C.red600 : C.ink300),
                onPressed: busy ? null : () => reasons.isEmpty ? _remove(a) : toast(context, 'Không xoá được: ${reasons.join(' và ')}'),
              ),
          ]),
        ),
      ),
    );
  }
}

class _CreateArtistPage extends StatefulWidget {
  const _CreateArtistPage();
  @override
  State<_CreateArtistPage> createState() => _CreateArtistPageState();
}

class _CreateArtistPageState extends State<_CreateArtistPage> with ActionMixin {
  static const _networks = [('facebook', 'Facebook'), ('instagram', 'Instagram'), ('youtube', 'YouTube'), ('spotify', 'Spotify'), ('tiktok', 'TikTok')];
  String _name = '', _avatar = '', _cover = '', _bio = '';
  final _links = <String, String>{};

  Future<void> _create() async {
    final ok = await act(() async {
      check([
        Rules.length(_name, 'Tên nghệ sĩ', 1, 100),
        for (final (key, label) in _networks)
          if ((_links[key] ?? '').trim().isNotEmpty && !RegExp(r'^https?://\S+$', caseSensitive: false).hasMatch(_links[key]!.trim()))
            'Link $label phải bắt đầu bằng http:// hoặc https://',
      ]);
      await artistsApi.create({
        'name': _name.trim(),
        'bio': _bio.trim(),
        'socialLinks': {for (final e in _links.entries) if (e.value.trim().isNotEmpty) e.key: e.value.trim()},
        if (_avatar.isNotEmpty) 'avatarUrl': _avatar,
        if (_cover.isNotEmpty) 'coverUrl': _cover,
      });
    }, fallback: 'Không thể tạo nghệ sĩ.');
    if (!ok || !mounted) return;
    queries.invalidate('artists');
    toast(context, 'Đã gửi yêu cầu tạo nghệ sĩ');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Tạo nghệ sĩ mới')),
        body: PageList(children: [
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextInput(label: 'Tên nghệ sĩ', required: true, maxLength: 100, value: _name, onChanged: (v) => setState(() => _name = v)),
              16.h,
              ImageField(label: 'Ảnh đại diện', kind: 'artist', circle: true, width: 128, aspectRatio: 1, value: _avatar, onChanged: (v) => setState(() => _avatar = v)),
              16.h,
              ImageField(label: 'Ảnh bìa', kind: 'banner', aspectRatio: 5 / 1.6, helper: 'Khuyến nghị tỉ lệ 5:1', value: _cover, onChanged: (v) => setState(() => _cover = v)),
              16.h,
              TextInput(label: 'Giới thiệu', minLines: 6, maxLength: 2000, showCounter: true, value: _bio, onChanged: (v) => setState(() => _bio = v)),
              18.h,
              const Text('Mạng xã hội', style: TextStyle(fontWeight: FontWeight.w700, color: C.ink700)),
              for (final (key, label) in _networks) ...[
                10.h,
                TextInput(label: label, hint: 'https://...', keyboard: TextInputType.url, value: _links[key] ?? '', onChanged: (v) => setState(() => _links[key] = v)),
              ],
            ]),
          ),
          ErrorBox(error),
          14.h,
          const Muted('Yêu cầu được gửi tới quản trị viên. Sau khi được duyệt, nghệ sĩ hiện công khai và bạn thêm được vào sự kiện của mình.', size: 12.5),
          14.h,
          Btn('Gửi yêu cầu tạo nghệ sĩ', expand: true, busy: busy, onTap: _create),
        ]),
      );
}

/// One of the organizer's artists: profile, the membership card on offer, how many bought it, and the shows.
class OrganizerArtistScreen extends StatefulWidget {
  final String id;
  const OrganizerArtistScreen({super.key, required this.id});
  @override
  State<OrganizerArtistScreen> createState() => _OrganizerArtistScreenState();
}

class _OrganizerArtistScreenState extends State<OrganizerArtistScreen> with QueryMixin {
  @override
  Widget build(BuildContext context) {
    final id = widget.id;
    final q = query('artist/$id', () => artistsApi.getById(id));
    final statsQuery = query('artist/$id/stats', () => artistsApi.membershipStats(id), retries: 0);
    final a = q.data;
    if (a == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Nghệ sĩ')),
        body: q.isError ? LoadError(message: errorText(q.error, 'Không tải được nghệ sĩ.'), onRetry: q.refetch) : const Loading(),
      );
    }
    final plan = a.plan;
    final stats = statsQuery.data;
    String figure(int? n) => n == null ? '—' : formatNumber(n);
    return Scaffold(
      appBar: AppBar(title: Text(a.name)),
      body: PageList(onRefresh: q.refetch, children: [
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (a.coverUrl != null) AspectRatio(aspectRatio: 16 / 6, child: NetImage(a.coverUrl)),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Avatar(url: a.avatarUrl, name: a.name, size: 68),
                  14.w,
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      H2(a.name),
                      Muted('${a.upcoming.length} sự kiện sắp diễn ra · ${a.past.length} đã diễn ra'),
                    ]),
                  ),
                ]),
                12.h,
                Text((a.bio ?? '').isEmpty ? 'Chưa có giới thiệu.' : a.bio!),
                SocialLinks(a.socialLinks),
                if (a.status == null || a.status == 'APPROVED') ...[
                  12.h,
                  Btn('Xem trang công khai', kind: BtnKind.secondary, small: true, onTap: () => context.push('/artists/${a.id}')),
                ],
              ]),
            ),
          ]),
        ),
        14.h,
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Expanded(child: H2('Thẻ thành viên')),
              if (plan != null) AppBadge(plan.isActive ? 'Đang mở đăng ký' : 'Tạm ngừng đăng ký', tone: plan.isActive ? Tone.success : Tone.neutral),
            ]),
            8.h,
            if (plan == null)
              const Muted('Nghệ sĩ này chưa có thẻ thành viên.')
            else ...[
              InfoLine('Tên thẻ', plan.name),
              InfoLine('Giá', plan.price == 0 ? 'Miễn phí' : formatVnd(plan.price)),
              InfoLine('Thời hạn', '${plan.durationDays} ngày'),
              InfoLine('Giảm giá vé', plan.discountPercent > 0 ? '${plan.discountPercent}%' : 'Không'),
              InfoLine('Mua vé sớm', plan.presaleHours > 0 ? 'Trước ${plan.presaleHours} giờ' : 'Không'),
              if ((plan.benefits ?? '').isNotEmpty) InfoLine('Quyền lợi khác', plan.benefits!),
            ],
          ]),
        ),
        14.h,
        if (statsQuery.isError)
          NoteBox(errorText(statsQuery.error, 'Không tải được số liệu thẻ.'), tone: Tone.danger)
        else
          StatGrid([
            StatCard('Số người đã mua', figure(stats?.buyers), sub: stats == null ? null : '${formatNumber(stats.sold)} lượt mua thẻ'),
            StatCard('Thẻ đang hoạt động', figure(stats?.active)),
            StatCard('Thẻ đã hết hạn', figure(stats?.expired)),
            StatCard('Thẻ đã huỷ', figure(stats?.canceled)),
          ]),
        14.h,
        _shows('Sự kiện sắp diễn ra', a.upcoming, 'Chưa có lịch diễn mới.'),
        14.h,
        _shows('Sự kiện đã diễn ra', a.past, 'Chưa có sự kiện đã diễn ra.'),
      ]),
    );
  }

  Widget _shows(String title, List<EventItem> events, String empty) => AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          H2(title),
          6.h,
          if (events.isEmpty) Muted(empty),
          for (final e in events)
            InkWell(
              onTap: () => context.push('/events/${e.id}'),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, color: C.ink900)),
                      Muted('${formatDateTime(e.start)} · ${e.venueName}', size: 12.5),
                    ]),
                  ),
                  const Icon(Icons.chevron_right, color: C.ink300),
                ]),
              ),
            ),
        ]),
      );
}
