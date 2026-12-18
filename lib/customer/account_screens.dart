import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/api_client.dart';
import '../core/apis.dart';
import '../core/auth.dart';
import '../core/config.dart';
import '../core/format.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/query.dart';
import '../core/theme.dart';
import '../core/validation.dart';
import '../widgets/event_widgets.dart';
import '../widgets/image_fields.dart';
import '../widgets/ui.dart';
import 'common.dart';
import 'people_screens.dart';

/// The "Tài khoản" tab: the web's account menu, header links and footer in one place.
class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});
  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> with QueryMixin {
  @override
  Widget build(BuildContext context) {
    final signedIn = auth.isAuthenticated;
    final me = query('me', authApi.me, enabled: signedIn, staleTime: const Duration(minutes: 5)).data;
    final name = me?.fullName ?? auth.fullName;
    Widget group(String title, List<Widget> rows) => Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 0, 8),
              child: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.ink500)),
            ),
            AppCard(padding: EdgeInsets.zero, child: Column(children: rows)),
          ]),
        );
    Widget row(IconData icon, String text, VoidCallback onTap, {Color color = C.ink800}) => ListTile(
          dense: true,
          leading: Icon(icon, size: 21, color: color == C.ink800 ? C.brand600 : color),
          title: Text(text, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: color)),
          trailing: const Icon(Icons.chevron_right, size: 20, color: C.ink300),
          onTap: onTap,
        );

    return Scaffold(
      appBar: AppBar(title: Text(tr('Tài khoản')), actions: [if (signedIn) const NotificationBell()]),
      body: PageList(children: [
        if (signedIn)
          AppCard(
            padding: EdgeInsets.zero,
            child: InkWell(
              onTap: () => context.push(auth.isOrganizer ? '/organization/profile' : '/profile'),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(children: [
                  Avatar(url: me?.avatarUrl, name: name, size: 54, color: C.brand500),
                  14.w,
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5, color: C.ink900)),
                      Muted(me?.email ?? auth.email),
                    ]),
                  ),
                  const Icon(Icons.chevron_right, color: C.ink300),
                ]),
              ),
            ),
          )
        else
          AppCard(
            child: Column(children: [
              const BrandLogo(size: 18),
              12.h,
              Muted(tr('Đăng nhập để mua vé và xem vé điện tử của bạn.'), align: TextAlign.center, size: 14),
              14.h,
              Row(children: [
                Expanded(child: Btn(tr('Đăng nhập'), expand: true, onTap: () => context.push('/login'))),
                10.w,
                Expanded(child: Btn(tr('Đăng ký'), kind: BtnKind.secondary, expand: true, onTap: () => context.push('/register'))),
              ]),
            ]),
          ),
        20.h,
        if (auth.isOrganizer) group(tr('Dành cho ban tổ chức'), [row(Icons.storefront_outlined, tr('Kênh tổ chức'), () => context.go('/organization'))]),
        if (auth.isCustomer)
          group(tr('Giao dịch của tôi'), [
            row(Icons.confirmation_number_outlined, tr('Vé của tôi'), () => context.go('/my-tickets')),
            row(Icons.card_membership, tr('Thẻ thành viên của tôi'), () => context.push('/memberships')),
            row(Icons.favorite_border, tr('Sự kiện yêu thích'), () => context.go('/favorites')),
          ]),
        group(tr('Khám phá'), [
          row(Icons.mic_external_on_outlined, tr('Nghệ sĩ'), () => context.push('/artists')),
          row(Icons.groups_outlined, tr('Nhà tổ chức'), () => context.push('/organizers')),
          if (!signedIn) row(Icons.storefront_outlined, tr('Đăng nhập ban tổ chức'), () => context.push('/login?role=organizer')),
        ]),
        group(tr('Hỗ trợ'), [
          row(Icons.help_outline, tr('Câu hỏi thường gặp'), () => context.push('/faq')),
          row(Icons.support_agent, tr('Liên hệ'), () => context.push('/contact')),
          row(Icons.description_outlined, tr('Điều khoản người dùng'), () => context.push('/terms')),
          row(Icons.lock_outline, tr('Chính sách bảo mật'), () => context.push('/privacy')),
          row(Icons.event_busy_outlined, tr('Chính sách hủy vé'), () => context.push('/cancel-policy')),
        ]),
        if (signedIn) Btn(tr('Đăng xuất'), kind: BtnKind.dangerOutline, expand: true, icon: Icons.logout, onTap: auth.logout),
        18.h,
        if (!auth.isOrganizer) const Center(child: LanguageButton()),
        8.h,
        Muted('© ${DateTime.now().year} ${tr('EventPass — đồ án booking-ticket-system.')}', size: 12, align: TextAlign.center, color: C.ink400),
      ]),
    );
  }
}

// ------------------------------------------------------------------- profile

/// "Thông tin tài khoản" for buyers; [organizer] is the organizer channel's profile (logo, name, description),
/// which is also copied onto the events they run.
class ProfileScreen extends StatefulWidget {
  final bool organizer;
  const ProfileScreen({super.key, this.organizer = false});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> with QueryMixin, ActionMixin, UploadMixin {
  String? _loadedFor;
  String _name = '', _phone = '', _dob = '', _gender = '', _nationalId = '', _description = '';
  bool _saved = false;
  bool _savingAvatar = false;
  bool get _org => widget.organizer;

  void _fill(User me) {
    _loadedFor = me.id;
    _name = me.fullName;
    _phone = me.localPhone;
    final dob = me.dateOfBirth ?? '';
    _dob = dob.length >= 10 ? dob.substring(0, 10) : '';
    _gender = me.gender ?? '';
    _nationalId = me.nationalId ?? '';
    _description = me.organizerDescription ?? '';
  }

  /// Events keep their own copy of the organizer's details: refresh it on every event they still run.
  Future<void> _syncToEvents(J patch) async {
    final mine = await eventsApi.myEvents();
    await Future.wait([
      for (final e in mine.data)
        if (e.status != 'CANCELED') eventsApi.update(e.id, patch).then<void>((_) {}, onError: (_) {}),
    ]);
    queries.invalidate('events');
    queries.invalidate('event');
  }

  Future<void> _save() async {
    final ok = await act(() async {
      check([
        Rules.personName(_name),
        Rules.phone(_phone),
        if (!_org && _nationalId.isNotEmpty) Rules.nationalId(_nationalId),
      ]);
      final updated = await authApi.updateMe({
        'fullName': cleanName(_name),
        if (_phone.isNotEmpty) 'phone': _phone,
        'dateOfBirth': _dob.isEmpty ? null : _dob,
        'gender': _gender.isEmpty ? null : _gender,
        if (_nationalId.isNotEmpty) 'nationalId': _nationalId,
        if (_org) 'organizerDescription': _description.trim(),
      });
      if (_org) await _syncToEvents({'organizerName': updated.fullName, 'organizerDescription': updated.organizerDescription ?? ''});
      queries.set<User>('me', updated);
    }, fallback: tr('Không thể lưu thay đổi.'));
    if (!ok || !mounted) return;
    setState(() => _saved = true);
    toast(context, tr('Đã lưu ✓'));
  }

  Future<void> _changeAvatar() async {
    final files = await pickImages(limit: 1);
    if (files.isEmpty || !mounted) return;
    final url = await upload(files.first, 'avatar');
    if (url == null || !mounted) return;
    setState(() => _savingAvatar = true);
    try {
      final updated = await authApi.updateMe({'avatarUrl': url});
      if (_org) await _syncToEvents({'organizerLogoUrl': url}); // their picture is their logo on the ticket pages
      queries.set<User>('me', updated);
    } catch (e) {
      uploadError = errorText(e, tr('Không thể cập nhật ảnh đại diện.'));
    }
    if (mounted) setState(() => _savingAvatar = false);
  }

  void _edit(VoidCallback f) => setState(() {
        _saved = false;
        f();
      });

  @override
  Widget build(BuildContext context) {
    final q = query('me', authApi.me);
    final me = q.data;
    final canUpload = mediaConfig().data?.enabled ?? false;
    if (me == null) {
      return Scaffold(
        appBar: AppBar(title: Text(_org ? tr('Hồ sơ') : tr('Thông tin tài khoản'))),
        body: q.isError ? LoadError(message: errorText(q.error), onRetry: q.refetch) : const Loading(),
      );
    }
    if (_loadedFor != me.id) _fill(me);
    final avatarBusy = uploading || _savingAvatar;

    return Scaffold(
      appBar: AppBar(
        title: Text(_org ? tr('Hồ sơ') : tr('Thông tin tài khoản')),
        actions: [if (_org) IconButton(tooltip: tr('Đăng xuất'), icon: const Icon(Icons.logout, color: C.red600), onPressed: auth.logout)],
      ),
      body: PageList(children: [
        Center(
          child: Stack(children: [
            Avatar(url: me.avatarUrl, name: me.fullName, size: 112, radius: _org ? 18 : null, color: C.brand500),
            Positioned(
              right: 0,
              bottom: 0,
              child: Material(
                color: canUpload ? C.brand500 : C.ink300,
                shape: const CircleBorder(side: BorderSide(color: Colors.white, width: 2)),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: canUpload && !avatarBusy ? _changeAvatar : null,
                  child: Padding(
                    padding: const EdgeInsets.all(9),
                    child: avatarBusy
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : Icon(Icons.photo_camera_outlined, size: 18, color: Colors.white, semanticLabel: _org ? tr('Đổi logo') : tr('Đổi ảnh đại diện')),
                  ),
                ),
              ),
            ),
          ]),
        ),
        if (uploadError != null) Padding(padding: const EdgeInsets.only(top: 8), child: Muted(uploadError!, color: C.red600, align: TextAlign.center)),
        if (!_org) ...[
          14.h,
          Muted(tr('Cung cấp thông tin chính xác sẽ hỗ trợ bạn trong quá trình mua vé, hoặc khi cần xác thực vé'), align: TextAlign.center),
        ],
        18.h,
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextInput(label: _org ? tr('Tên nhà tổ chức') : tr('Họ và tên'), maxLength: 100, value: _name, onChanged: (v) => _edit(() => _name = v)),
            14.h,
            TextInput(label: tr('Số điện thoại'), digits: true, maxLength: 10, value: _phone, onChanged: (v) => _edit(() => _phone = v)),
            14.h,
            Row(children: [
              const Expanded(child: FieldLabel('Email')),
              LinkText(tr('Đổi email'), size: 13, onTap: () => showSheet<void>(context, (_) => _ChangeEmailSheet(me.email))),
            ]),
            TextInput(value: me.email, enabled: false, onChanged: (_) {}),
            if (me.emailVerifiedAt != null)
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Row(children: [const Icon(Icons.check_circle, size: 15, color: C.green500), 5.w, Muted(tr('Email đã xác thực'), size: 12, color: C.green700)]),
              ),
            if (_org) ...[
              14.h,
              TextInput(
                  label: tr('Thông tin ban tổ chức'),
                  minLines: 5,
                  maxLength: 5000,
                  showCounter: true,
                  value: _description,
                  onChanged: (v) => _edit(() => _description = v)),
            ] else ...[
              14.h,
              TextInput(label: tr('Số CCCD'), digits: true, maxLength: 12, value: _nationalId, onChanged: (v) => _edit(() => _nationalId = v)),
              14.h,
              DateField(
                label: tr('Ngày tháng năm sinh'),
                value: _dob,
                clearable: true,
                max: DateTime.now(),
                initial: DateTime(2000),
                onChanged: (v) => _edit(() => _dob = v),
              ),
              14.h,
              FieldLabel(tr('Giới tính')),
              Wrap(spacing: 8, children: [
                for (final (value, label) in const [('MALE', 'Nam'), ('FEMALE', 'Nữ'), ('OTHER', 'Khác')])
                  PillChip(tr(label), selected: _gender == value, selectedColor: C.brand500, onTap: () => _edit(() => _gender = value)),
              ]),
            ],
            ErrorBox(error),
            20.h,
            Btn(_saved ? tr('Đã lưu ✓') : tr('Lưu thông tin'), expand: true, busy: busy, onTap: _save),
          ]),
        ),
        // Self-service deletion is for buyer accounts only (user-service refuses the others).
        if (!_org && me.role == 'CUSTOMER') ...[
          24.h,
          H2(tr('Xóa tài khoản')),
          4.h,
          Muted(tr('Thông tin cá nhân sẽ bị xóa vĩnh viễn sau 30 ngày. Trong thời gian đó bạn có thể đăng nhập lại để khôi phục.')),
          Align(
            alignment: Alignment.centerLeft,
            child: LinkText(tr('Xóa tài khoản của tôi'), color: C.red600, onTap: () => showSheet<void>(context, (_) => _DeleteAccountSheet(me.email))),
          ),
        ],
      ]),
    );
  }
}

/// One tap emails a one-time link to the current address; the new address is typed on the page it opens.
class _ChangeEmailSheet extends StatefulWidget {
  final String email;
  const _ChangeEmailSheet(this.email);
  @override
  State<_ChangeEmailSheet> createState() => _ChangeEmailSheetState();
}

class _ChangeEmailSheetState extends State<_ChangeEmailSheet> with ActionMixin {
  bool _sent = false;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (_sent) ...[
          H2(tr('Kiểm tra hộp thư của bạn')),
          10.h,
          Text('${tr('Chúng tôi đã gửi một liên kết tới')} ${widget.email}${tr('. Bấm vào liên kết trong email (có hiệu lực 30 phút) để nhập email mới.')}'),
          8.h,
          Muted(tr('Email hiện tại vẫn dùng được cho đến khi bạn hoàn tất. Sau khi đổi, bạn sẽ được đăng xuất và cần đăng nhập lại bằng email mới.')),
          18.h,
          Btn(tr('Đã hiểu'), expand: true, onTap: () => Navigator.pop(context)),
        ] else ...[
          H2(tr('Đổi email')),
          10.h,
          Text('${tr('Chúng tôi sẽ gửi một liên kết tới email hiện tại')} ${widget.email}${tr('. Mở liên kết đó để nhập email mới.')}'),
          ErrorBox(error),
          18.h,
          Row(children: [
            Expanded(child: Btn(tr('Hủy'), kind: BtnKind.secondary, expand: true, onTap: () => Navigator.pop(context))),
            12.w,
            Expanded(
              child: Btn(tr('Gửi email'), expand: true, busy: busy, onTap: () async {
                if (await act(authApi.requestEmailChange, fallback: tr('Không thể gửi email.')) && mounted) setState(() => _sent = true);
              }),
            ),
          ]),
        ],
      ]);
}

class _DeleteAccountSheet extends StatefulWidget {
  final String email;
  const _DeleteAccountSheet(this.email);
  @override
  State<_DeleteAccountSheet> createState() => _DeleteAccountSheetState();
}

class _DeleteAccountSheetState extends State<_DeleteAccountSheet> with ActionMixin {
  String _typed = '';

  Future<void> _delete() async {
    DateTime? when;
    if (!await act(() async => when = await authApi.requestDeletion(), fallback: tr('Không thể gửi yêu cầu xóa tài khoản.')) || !mounted) return;
    final notice = tr('Đã ghi nhận yêu cầu xóa tài khoản. Dữ liệu sẽ bị xóa vào ngày {{date}} — đăng nhập lại trước ngày đó nếu muốn khôi phục.',
        {'date': when == null ? '' : formatDate(when!)});
    final router = GoRouter.of(context);
    Navigator.pop(context);
    await auth.clear(); // the server already revoked every session
    router.go('/login', extra: {'email': widget.email, 'notice': notice});
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        H2(tr('Xóa tài khoản')),
        10.h,
        for (final t in [
          tr('Bạn sẽ được đăng xuất khỏi mọi thiết bị ngay lập tức.'),
          tr('Sau 30 ngày, họ tên, email, số điện thoại, CCCD, ngày sinh và ảnh đại diện sẽ bị xóa vĩnh viễn; vé đã mua sẽ không còn dùng được.'),
          tr('Trong 30 ngày đó, bạn có thể đăng nhập lại và khôi phục tài khoản qua email xác nhận.'),
        ])
          Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('•  $t')),
        10.h,
        TextInput(
            label: tr('Nhập email của bạn để xác nhận'), hint: widget.email, keyboard: TextInputType.emailAddress, value: _typed, onChanged: (v) => setState(() => _typed = v)),
        ErrorBox(error),
        18.h,
        Row(children: [
          Expanded(child: Btn(tr('Hủy'), kind: BtnKind.secondary, expand: true, onTap: () => Navigator.pop(context))),
          12.w,
          Expanded(
            child: Btn(tr('Xóa tài khoản'),
                kind: BtnKind.danger, expand: true, busy: busy, onTap: _typed.trim().toLowerCase() == widget.email.toLowerCase() ? _delete : null),
          ),
        ]),
      ]);
}

// ----------------------------------------------------------------- favorites

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});
  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> with QueryMixin {
  @override
  Widget build(BuildContext context) {
    if (!auth.isCustomer) {
      return SignInPrompt(
        title: tr('Sự kiện yêu thích'),
        description: tr('Đăng nhập để lưu và xem lại các sự kiện yêu thích của bạn.'),
        icon: Icons.favorite_border,
      );
    }
    final q = query('favorites/mine', favoritesApi.mine);
    final list = q.data;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Sự kiện yêu thích'))),
      body: PageList(onRefresh: q.refetch, children: [
        if (list == null)
          q.isError ? LoadError(message: errorText(q.error), onRetry: q.refetch) : const EventCardSkeleton()
        else if (list.isEmpty)
          EmptyState(tr('Chưa lưu sự kiện nào'), icon: Icons.favorite_border, action: Btn(tr('Khám phá sự kiện'), onTap: () => context.go('/events')))
        else
          for (final e in list) Padding(padding: const EdgeInsets.only(bottom: 22), child: EventCard(e, key: ValueKey(e.id))),
      ]),
    );
  }
}

// --------------------------------------------------------------- memberships

class MembershipsScreen extends StatefulWidget {
  const MembershipsScreen({super.key});
  @override
  State<MembershipsScreen> createState() => _MembershipsScreenState();
}

class _MembershipsScreenState extends State<MembershipsScreen> with QueryMixin {
  String _tab = 'active';
  ListFilter _filter = const ListFilter();

  Future<void> _cancel(Membership m) async {
    final done = await showCancelDialog(
      context,
      title: tr('Hủy thẻ {{name}}?', {'name': m.artistName}),
      subtitle: m.planName,
      notes: [
        '${tr('Thẻ bị hủy ngay và')} ${tr('không được hoàn tiền')}${tr(', kể cả thời hạn còn lại.')}',
        tr('Quyền lợi giảm giá và mua sớm chấm dứt ngay.'),
        tr('Không thể hoàn tác sau khi hủy.'),
      ],
      confirmLabel: tr('Xác nhận hủy thẻ'),
      onConfirm: () => membershipsApi.cancel(m.id),
    );
    if (done) queries.invalidate('memberships');
  }

  @override
  Widget build(BuildContext context) {
    final tab = _tab;
    final q = query('memberships/$tab', () => membershipsApi.mine(tab));
    final all = q.data ?? const <Membership>[];
    final artists = {for (final m in all) m.artistId: m.artistName}.entries.map((e) => (e.key, e.value)).toList()..sort((a, b) => a.$2.compareTo(b.$2));
    final shown = all.where((m) => (_filter.subject.isEmpty || m.artistId == _filter.subject) && _filter.overlaps(m.startsAt, m.expiresAt)).toList();
    return Scaffold(
      appBar: AppBar(title: Text(tr('Thẻ thành viên'))),
      body: PageList(onRefresh: q.refetch, children: [
        LineTabs<String>(
          value: tab,
          onChanged: (t) => setState(() => _tab = t),
          options: [('active', tr('Đang hoạt động')), ('expired', tr('Đã hết hạn')), ('canceled', tr('Đã hủy'))],
        ),
        14.h,
        if (all.isNotEmpty || _filter.active) ...[
          ListFilterBar(
            value: _filter,
            onChanged: (f) => setState(() => _filter = f),
            subjectLabel: tr('Nghệ sĩ'),
            subjectAll: tr('Tất cả nghệ sĩ'),
            subjects: artists,
            fromLabel: tr('Ngày bắt đầu'),
            toLabel: tr('Ngày hết hạn'),
          ),
          16.h,
        ],
        if (q.isLoading)
          const Loading()
        else if (q.isError)
          LoadError(message: errorText(q.error), onRetry: q.refetch)
        else if (shown.isEmpty)
          _filter.active
              ? EmptyState(tr('Không có thẻ nào khớp bộ lọc'), icon: Icons.search_off)
              : EmptyState(
                  switch (tab) {
                    'expired' => tr('Bạn chưa có thẻ nào hết hạn'),
                    'canceled' => tr('Bạn chưa hủy thẻ nào'),
                    _ => tr('Bạn chưa có thẻ nào đang hoạt động'),
                  },
                  icon: Icons.card_membership,
                  action: tab == 'active' ? Btn(tr('Khám phá nghệ sĩ'), onTap: () => context.push('/artists')) : null,
                )
        else
          for (final m in shown) Padding(padding: const EdgeInsets.only(bottom: 16), child: _card(m)),
      ]),
    );
  }

  Widget _card(Membership m) {
    final dim = _tab != 'active';
    final perks = [
      if (m.discountPercent > 0) tr('Giảm {{discountPercent}}% giá vé', {'discountPercent': m.discountPercent}),
      if (m.presaleHours > 0) tr('Mua vé sớm {{presaleHours}} giờ', {'presaleHours': m.presaleHours}),
      ...benefitLines(m.benefits),
    ];
    final validity = m.canceledAt != null
        ? tr('Đã hủy ngày {{v0}}', {'v0': formatDate(m.canceledAt!)})
        : m.startsAt.isAfter(DateTime.now())
            ? tr('Hiệu lực từ {{v0}}', {'v0': formatDate(m.startsAt)})
            : '${_tab == 'expired' ? tr('Đã hết hạn') : tr('Hết hạn')} ${formatDate(m.expiresAt)}';
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Stack(children: [
          Positioned.fill(
            child: m.artistCover != null
                ? NetImage(m.artistCover)
                : DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: dim ? const [C.ink500, C.ink700] : const [C.brand500, C.brand600, C.ink900]),
                    ),
                  ),
          ),
          Positioned.fill(child: Container(color: dim ? const Color(0x991B1E30) : const Color(0x66000000))),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              InkWell(
                onTap: () => context.push('/artists/${m.artistId}'),
                child: Row(children: [
                  Avatar(url: m.artistAvatar, name: m.artistName, size: 48, color: Colors.white24),
                  12.w,
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(tr('Thẻ thành viên').toUpperCase(), style: const TextStyle(color: Colors.white70, fontSize: 11, letterSpacing: 0.6)),
                      Text(m.artistName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                      Text(m.planName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                    ]),
                  ),
                ]),
              ),
              22.h,
              Text(validity, style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600)),
            ]),
          ),
        ]),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('Quyền lợi').toUpperCase(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: C.ink400, letterSpacing: 0.5)),
            6.h,
            if (perks.isEmpty) Muted(tr('Không có quyền lợi kèm theo.')),
            for (final p in perks) PerkLine(p),
            if (_tab != 'canceled')
              Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: _tab == 'active'
                      ? Btn(tr('Hủy thẻ'), kind: BtnKind.secondary, small: true, onTap: () => _cancel(m))
                      : Btn(tr('Gia hạn'), small: true, onTap: () => context.push('/artists/${m.artistId}?tab=memberships')),
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------- notifications

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> with QueryMixin, ActionMixin {
  int _limit = 20;

  Future<void> _open(AppNotification n) async {
    if (!n.read) {
      notificationsApi.markRead(n.id).then((_) => queries.invalidate('notifications'), onError: (_) {});
    }
    final path = n.path;
    if (path != null) context.push(path);
  }

  @override
  Widget build(BuildContext context) {
    final limit = _limit;
    final q = query('notifications/list/$limit', () => notificationsApi.list(limit: limit));
    final list = q.data ?? queries.peek<Paged<AppNotification>>('notifications/list/${limit - 20}');
    return Scaffold(
      appBar: AppBar(title: Text(tr('Thông báo')), actions: [
        if (list?.data.any((n) => !n.read) ?? false)
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: LinkText(tr('Đánh dấu đã đọc tất cả'), size: 12.5, onTap: () async {
              if (await act(notificationsApi.markAllRead)) queries.invalidate('notifications');
            }),
          ),
      ]),
      body: PageList(onRefresh: q.refetch, children: [
        ErrorBox(error),
        if (list == null)
          q.isError ? LoadError(message: errorText(q.error), onRetry: q.refetch) : const Loading()
        else if (list.data.isEmpty)
          EmptyState(tr('Chưa có thông báo nào.'), icon: Icons.notifications_none)
        else ...[
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(children: [
              for (final n in list.data)
                InkWell(
                  onTap: () => _open(n),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(color: n.read ? null : C.brand50, border: const Border(bottom: BorderSide(color: C.ink50))),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(n.title, style: const TextStyle(fontWeight: FontWeight.w600, color: C.ink800)),
                      2.h,
                      Muted(n.body, size: 13),
                      3.h,
                      Muted(formatDateTime(n.createdAt), size: 11.5, color: C.ink400),
                    ]),
                  ),
                ),
            ]),
          ),
          if (list.total > list.data.length && limit < 100)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Center(child: Btn(tr('Xem thêm'), kind: BtnKind.secondary, busy: q.fetching, onTap: () => setState(() => _limit += 20))),
            ),
        ],
      ]),
    );
  }
}

/// The public web address of a page, for "Xem trang công khai" and sharing.
String publicUrl(String path) => '${Config.customerUrl}$path';
