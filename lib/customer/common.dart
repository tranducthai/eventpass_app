import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/apis.dart';
import '../core/auth.dart';
import '../core/i18n.dart';
import '../core/query.dart';
import '../core/theme.dart';
import '../widgets/ui.dart';

/// Opens the login screen over the current page and comes back to it. True once a buyer is signed in.
Future<bool> requireBuyer(BuildContext context) async {
  if (auth.isCustomer) return true;
  if (auth.isOrganizer) {
    toast(context, tr('Hãy đăng nhập bằng tài khoản người mua vé để tiếp tục.'));
    return false;
  }
  await context.push('/login');
  return auth.isCustomer;
}

/// A tab that needs an account, seen signed out: what it is for, and the way in. Signing in comes back here.
class SignInPrompt extends StatelessWidget {
  final String title, description;
  final IconData icon;
  const SignInPrompt({super.key, required this.title, required this.description, required this.icon});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Column(children: [
                Container(
                  width: 92,
                  height: 92,
                  decoration: const BoxDecoration(color: C.brand50, shape: BoxShape.circle),
                  child: Icon(icon, size: 42, color: C.brand500),
                ),
                20.h,
                Muted(description, align: TextAlign.center, size: 15),
                22.h,
                Btn(tr('Đăng nhập'), expand: true, onTap: () => context.push('/login')),
                14.h,
                Wrap(alignment: WrapAlignment.center, spacing: 4, children: [
                  Muted(tr('Chưa có tài khoản?')),
                  LinkText(tr('Đăng ký ngay'), onTap: () => context.push('/register')),
                ]),
              ]),
            ),
          ),
        ),
      );
}

/// Logo, language and notifications: the store's header.
class StoreAppBar extends StatelessWidget implements PreferredSizeWidget {
  const StoreAppBar({super.key});

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) => AppBar(
        backgroundColor: C.page,
        title: const BrandLogo(size: 15),
        actions: [
          if (!auth.isOrganizer) const LanguageButton(),
          if (auth.isAuthenticated)
            const NotificationBell()
          else
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Btn(tr('Đăng nhập'), small: true, onTap: () => context.push('/login')),
            ),
        ],
      );
}

class LanguageButton extends StatelessWidget {
  const LanguageButton({super.key});
  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
        tooltip: 'Ngôn ngữ / Language',
        color: Colors.white,
        onSelected: i18n.choose,
        itemBuilder: (_) => [
          for (final l in languages.entries)
            PopupMenuItem(
              value: l.key,
              child: Row(children: [
                Expanded(child: Text(l.value, style: TextStyle(fontWeight: l.key == i18n.chosen ? FontWeight.w700 : FontWeight.w500))),
                if (l.key == i18n.chosen) const Icon(Icons.check, size: 18, color: C.brand500),
              ]),
            ),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.language, size: 20, color: C.ink600),
            4.w,
            Text(i18n.chosen.toUpperCase(), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.ink700)),
          ]),
        ),
      );
}

class NotificationBell extends StatefulWidget {
  const NotificationBell({super.key});
  @override
  State<NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<NotificationBell> with QueryMixin {
  @override
  Widget build(BuildContext context) {
    final unread = query<int>('notifications/unread', notificationsApi.unreadCount, enabled: auth.isAuthenticated).data ?? 0;
    return IconButton(
      tooltip: tr('Thông báo'),
      onPressed: () => context.push('/notifications'),
      icon: Badge(
        isLabelVisible: unread > 0,
        backgroundColor: C.sale,
        label: Text(unread > 9 ? '9+' : '$unread'),
        child: const Icon(Icons.notifications_outlined, color: C.ink700),
      ),
    );
  }
}

/// Looks like the search field, opens the search screen.
class SearchBox extends StatelessWidget {
  final VoidCallback onTap;
  final String? text;
  const SearchBox({super.key, required this.onTap, this.text});
  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        shape: const StadiumBorder(side: BorderSide(color: C.ink200)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(children: [
              const Icon(Icons.search, size: 20, color: C.ink400),
              10.w,
              Expanded(
                child: Text(
                  text == null || text!.isEmpty ? tr('Tìm sự kiện, nghệ sĩ, nhà tổ chức...') : text!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, color: text == null || text!.isEmpty ? C.ink400 : C.ink800),
                ),
              ),
            ]),
          ),
        ),
      );
}

/// What the account-list filter holds: one event or artist, and a date range.
class ListFilter {
  final String subject, from, to;
  const ListFilter({this.subject = '', this.from = '', this.to = ''});
  bool get active => subject.isNotEmpty || from.isNotEmpty || to.isNotEmpty;

  /// True when [start, end] overlaps the range (whole days, local time).
  bool overlaps(DateTime start, DateTime end) {
    if (from.isNotEmpty && end.isBefore(DateTime.parse(from))) return false;
    if (to.isNotEmpty && !start.isBefore(DateTime.parse(to).add(const Duration(days: 1)))) return false;
    return true;
  }
}

class ListFilterBar extends StatelessWidget {
  final ListFilter value;
  final ValueChanged<ListFilter> onChanged;
  final String subjectLabel, subjectAll, fromLabel, toLabel;
  final List<(String, String)> subjects;
  const ListFilterBar({
    super.key,
    required this.value,
    required this.onChanged,
    required this.subjectLabel,
    required this.subjectAll,
    required this.subjects,
    required this.fromLabel,
    required this.toLabel,
  });

  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          SelectField<String>(
            label: subjectLabel,
            value: value.subject,
            options: [('', subjectAll), ...subjects],
            searchable: subjects.length > 8,
            onChanged: (v) => onChanged(ListFilter(subject: v, from: value.from, to: value.to)),
          ),
          10.h,
          Row(children: [
            Expanded(
              child: DateField(
                label: fromLabel,
                value: value.from,
                clearable: true,
                max: value.to.isEmpty ? null : DateTime.parse(value.to),
                onChanged: (v) => onChanged(ListFilter(subject: value.subject, from: v, to: value.to)),
              ),
            ),
            10.w,
            Expanded(
              child: DateField(
                label: toLabel,
                value: value.to,
                clearable: true,
                min: value.from.isEmpty ? null : DateTime.parse(value.from),
                onChanged: (v) => onChanged(ListFilter(subject: value.subject, from: value.from, to: v)),
              ),
            ),
          ]),
          if (value.active)
            Align(alignment: Alignment.centerRight, child: LinkText(tr('Xóa bộ lọc'), size: 13, onTap: () => onChanged(const ListFilter()))),
        ]),
      );
}

/// Confirm step before canceling something that was paid for; shows the no-refund notes and the policy.
Future<bool> showCancelDialog(
  BuildContext context, {
  required String title,
  String? subtitle,
  required List<String> notes,
  required String confirmLabel,
  required Future<void> Function() onConfirm,
}) async {
  final done = await showSheet<bool>(
    context,
    (_) => _CancelSheet(title: title, subtitle: subtitle, notes: notes, confirmLabel: confirmLabel, onConfirm: onConfirm),
  );
  return done ?? false;
}

class _CancelSheet extends StatefulWidget {
  final String title, confirmLabel;
  final String? subtitle;
  final List<String> notes;
  final Future<void> Function() onConfirm;
  const _CancelSheet({required this.title, this.subtitle, required this.notes, required this.confirmLabel, required this.onConfirm});
  @override
  State<_CancelSheet> createState() => _CancelSheetState();
}

class _CancelSheetState extends State<_CancelSheet> with ActionMixin {
  @override
  Widget build(BuildContext context) => Column(children: [
        Text(widget.title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: C.ink900)),
        if (widget.subtitle != null) Padding(padding: const EdgeInsets.only(top: 4), child: Muted(widget.subtitle!, align: TextAlign.center)),
        16.h,
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: C.ink50, borderRadius: BorderRadius.circular(12)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final n in widget.notes)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('•  ', style: TextStyle(color: C.ink400)),
                  Expanded(child: Text(n)),
                ]),
              ),
          ]),
        ),
        10.h,
        LinkText('${tr('Xem đầy đủ')} ${tr('Chính sách hủy vé')}', size: 13, onTap: () => context.push('/cancel-policy')),
        ErrorBox(error),
        16.h,
        Row(children: [
          Expanded(child: Btn(tr('Hủy'), kind: BtnKind.secondary, expand: true, onTap: busy ? null : () => Navigator.pop(context, false))),
          12.w,
          Expanded(
            child: Btn(
              widget.confirmLabel,
              kind: BtnKind.danger,
              expand: true,
              busy: busy,
              onTap: () async {
                if (await act(widget.onConfirm) && context.mounted) Navigator.pop(context, true);
              },
            ),
          ),
        ]),
      ]);
}
