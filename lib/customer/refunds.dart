import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/apis.dart';
import '../core/format.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/query.dart';
import '../core/theme.dart';
import '../core/validation.dart';
import '../widgets/ui.dart';

/// (code = the VietQR short name, name, full name): apps/web/src/lib/banks.ts.
typedef Bank = (String, String, String);
const List<Bank> _banks = [
  ('VCB', 'Vietcombank', 'Ngân hàng TMCP Ngoại thương Việt Nam'),
  ('BIDV', 'BIDV', 'Ngân hàng TMCP Đầu tư và Phát triển Việt Nam'),
  ('ICB', 'VietinBank', 'Ngân hàng TMCP Công thương Việt Nam'),
  ('VBA', 'Agribank', 'Ngân hàng Nông nghiệp và Phát triển Nông thôn Việt Nam'),
  ('TCB', 'Techcombank', 'Ngân hàng TMCP Kỹ thương Việt Nam'),
  ('MB', 'MB Bank', 'Ngân hàng TMCP Quân đội'),
  ('ACB', 'ACB', 'Ngân hàng TMCP Á Châu'),
  ('VPB', 'VPBank', 'Ngân hàng TMCP Việt Nam Thịnh Vượng'),
  ('TPB', 'TPBank', 'Ngân hàng TMCP Tiên Phong'),
  ('STB', 'Sacombank', 'Ngân hàng TMCP Sài Gòn Thương Tín'),
  ('HDB', 'HDBank', 'Ngân hàng TMCP Phát triển TP. Hồ Chí Minh'),
  ('VIB', 'VIB', 'Ngân hàng TMCP Quốc tế Việt Nam'),
  ('SHB', 'SHB', 'Ngân hàng TMCP Sài Gòn – Hà Nội'),
  ('MSB', 'MSB', 'Ngân hàng TMCP Hàng Hải'),
  ('OCB', 'OCB', 'Ngân hàng TMCP Phương Đông'),
  ('EIB', 'Eximbank', 'Ngân hàng TMCP Xuất Nhập khẩu Việt Nam'),
  ('LPB', 'LPBank', 'Ngân hàng TMCP Lộc Phát Việt Nam'),
  ('SEAB', 'SeABank', 'Ngân hàng TMCP Đông Nam Á'),
  ('NAB', 'Nam A Bank', 'Ngân hàng TMCP Nam Á'),
  ('ABB', 'ABBANK', 'Ngân hàng TMCP An Bình'),
  ('BAB', 'Bac A Bank', 'Ngân hàng TMCP Bắc Á'),
  ('PGB', 'PGBank', 'Ngân hàng TMCP Thịnh vượng và Phát triển'),
  ('KLB', 'KienlongBank', 'Ngân hàng TMCP Kiên Long'),
  ('VAB', 'VietABank', 'Ngân hàng TMCP Việt Á'),
  ('SCB', 'SCB', 'Ngân hàng TMCP Sài Gòn'),
  ('SHBVN', 'Shinhan Bank', 'Ngân hàng TNHH MTV Shinhan Việt Nam'),
];

/// Sent as written (booking-service only accepts these); shown translated.
const _otherReason = 'Lý do khác';
const _reasons = ['Bận việc đột xuất', 'Mua nhầm vé / khu vực', 'Sự kiện thay đổi lịch hoặc nghệ sĩ', _otherReason];

/// "Yêu cầu hủy vé": asks to cancel one paid ticket and get its full price back by bank transfer. An admin transfers
/// the money and approves; until then the ticket stays usable. Ends on a "request sent" view.
class RefundRequestSheet extends StatefulWidget {
  final String ticketId, ticketLabel;
  final String? eventTitle;
  final TicketRefundInfo info;
  const RefundRequestSheet({super.key, required this.ticketId, required this.ticketLabel, this.eventTitle, required this.info});
  @override
  State<RefundRequestSheet> createState() => _RefundRequestSheetState();
}

class _RefundRequestSheetState extends State<RefundRequestSheet> with ActionMixin {
  String _reason = _reasons.first, _note = '', _account = '', _holder = '';
  Bank? _bank;
  bool _agreed = false;
  RefundRequest? _sent;

  Future<void> _send() async {
    RefundRequest? made;
    final ok = await act(() async {
      final bank = _bank;
      check([
        bank == null ? tr('Vui lòng chọn ngân hàng nhận tiền') : null,
        RegExp(r'^\d{6,20}$').hasMatch(_account) ? null : tr('Số tài khoản chỉ gồm chữ số (6–20 số)'),
        _holder.trim().length < 2 ? tr('Vui lòng nhập tên chủ tài khoản') : null,
        _reason == _otherReason && _note.trim().isEmpty ? tr('Vui lòng cho biết lý do hủy vé') : null,
      ]);
      made = await bookingApi.requestRefund(widget.ticketId, {
        'reason': _reason,
        if (_reason == _otherReason) 'reasonNote': _note.trim(),
        'bankCode': bank!.$1,
        'bankName': bank.$2,
        'accountNumber': _account,
        'accountName': _holder.trim().toUpperCase(),
      });
    });
    if (ok && mounted) setState(() => _sent = made);
  }

  @override
  Widget build(BuildContext context) {
    final sent = _sent;
    if (sent != null) return _done(sent);
    final info = widget.info;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      H2(tr('Yêu cầu hủy vé')),
      14.h,
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(border: Border.all(color: C.ink100), borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.eventTitle ?? widget.ticketLabel, style: const TextStyle(fontWeight: FontWeight.w700, color: C.ink900)),
          if (widget.eventTitle != null) Muted(widget.ticketLabel, color: C.ink600),
          Muted(tr('Suất {{time}}', {'time': formatDateTime(info.performanceStart)})),
        ]),
      ),
      10.h,
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(color: C.brand50, borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          Expanded(child: Text(tr('Số tiền hoàn'), style: const TextStyle(fontWeight: FontWeight.w700, color: C.brand700))),
          Text(formatVnd(info.amount), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: C.brand600)),
        ]),
      ),
      10.h,
      Text.rich(TextSpan(children: [
        TextSpan(text: '${tr('Hạn gửi yêu cầu:')} '),
        TextSpan(text: formatDateTime(info.deadline), style: const TextStyle(fontWeight: FontWeight.w700)),
        TextSpan(text: ' ${tr('(3 ngày trước suất diễn)')}'),
      ])),
      18.h,
      FieldLabel(tr('Lý do hủy vé')),
      for (final r in _reasons)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() => _reason = r),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _reason == r ? C.brand50 : Colors.white,
                border: Border.all(color: _reason == r ? C.brand500 : C.ink100),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(children: [
                Icon(_reason == r ? Icons.radio_button_checked : Icons.radio_button_off, size: 20, color: _reason == r ? C.brand500 : C.ink300),
                10.w,
                Expanded(child: Text(tr(r))),
              ]),
            ),
          ),
        ),
      if (_reason == _otherReason)
        TextInput(minLines: 3, maxLength: 1000, hint: tr('Cho chúng tôi biết lý do của bạn'), value: _note, onChanged: (v) => setState(() => _note = v)),
      18.h,
      Text(tr('Tài khoản nhận tiền hoàn'), style: const TextStyle(fontWeight: FontWeight.w700, color: C.ink900)),
      10.h,
      FieldLabel(tr('Ngân hàng')),
      PickerBox(
        text: _bank == null ? tr('Chọn ngân hàng') : _bank!.$2,
        icon: Icons.expand_more,
        onTap: () async {
          final bank = await showSheet<Bank>(context, (_) => const _BankList());
          if (bank != null && mounted) setState(() => _bank = bank);
        },
      ),
      12.h,
      TextInput(label: tr('Số tài khoản'), digits: true, maxLength: 20, value: _account, onChanged: (v) => setState(() => _account = v)),
      12.h,
      TextInput(label: tr('Tên chủ tài khoản'), maxLength: 100, value: _holder, onChanged: (v) => setState(() => _holder = v)),
      16.h,
      NoteBox(
        '${tr('Trong lúc chờ duyệt, vé vẫn dùng bình thường.')}\n${tr('Khi yêu cầu được duyệt, vé bị hủy và tiền đã được chuyển vào tài khoản của bạn.')}',
        tone: Tone.warning,
      ),
      10.h,
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Checkbox(value: _agreed, onChanged: (v) => setState(() => _agreed = v ?? false)),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Wrap(spacing: 4, children: [
              Muted(tr('Bằng việc gửi yêu cầu, bạn đã đồng ý với')),
              LinkText(tr('Chính sách hủy vé'), size: 13.5, onTap: () => context.push('/cancel-policy')),
              Muted(tr('và')),
              LinkText(tr('Điều khoản người dùng'), size: 13.5, onTap: () => context.push('/terms')),
              Muted(tr('của nền tảng.')),
            ]),
          ),
        ),
      ]),
      ErrorBox(error),
      14.h,
      Row(children: [
        Expanded(child: Btn(tr('Giữ vé'), kind: BtnKind.secondary, expand: true, onTap: busy ? null : () => Navigator.pop(context))),
        12.w,
        Expanded(flex: 2, child: Btn(tr('Gửi yêu cầu hoàn tiền'), kind: BtnKind.danger, expand: true, busy: busy, onTap: _agreed ? _send : null)),
      ]),
    ]);
  }

  Widget _done(RefundRequest r) => Column(children: [
        const CircleAvatar(radius: 32, backgroundColor: C.brand50, child: Icon(Icons.check, size: 32, color: C.brand500)),
        14.h,
        H2(tr('Đã gửi yêu cầu hoàn tiền')),
        6.h,
        Muted(tr('Chúng tôi sẽ xem xét và duyệt yêu cầu trong vài ngày tới. Vui lòng theo dõi trạng thái vé và email để nhận thông tin.'), align: TextAlign.center),
        16.h,
        InfoLine(tr('Mã yêu cầu'), r.code),
        InfoLine(tr('Vé'), r.ticketLabel),
        InfoLine(tr('Nhận về'), '${r.bankName} ••• ${r.accountLast4}'),
        InfoLine(tr('Số tiền hoàn'), formatVnd(r.amount)),
        18.h,
        Btn(tr('Đóng'), expand: true, onTap: () => Navigator.pop(context)),
      ]);
}

class _BankList extends StatefulWidget {
  const _BankList();
  @override
  State<_BankList> createState() => _BankListState();
}

class _BankListState extends State<_BankList> {
  String _q = '';
  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final list = _banks.where((b) => '${b.$1} ${b.$2} ${b.$3}'.toLowerCase().contains(q)).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      TextInput(value: _q, hint: tr('Tìm ngân hàng'), prefix: const Icon(Icons.search, size: 20), onChanged: (v) => setState(() => _q = v)),
      8.h,
      if (list.isEmpty) Padding(padding: const EdgeInsets.all(20), child: Muted(tr('Không tìm thấy ngân hàng'))),
      for (final b in list)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: SizedBox(width: 44, height: 44, child: NetImage('https://api.vietqr.io/img/${b.$1}.png', fit: BoxFit.contain, radius: 8)),
          title: Text(b.$2, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
          subtitle: Text(b.$3, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: C.ink500)),
          onTap: () => Navigator.pop<Bank>(context, b),
        ),
    ]);
  }
}

/// The latest refund request of a ticket: waiting, refunded, or rejected (the ticket then stays valid).
class RefundStatus extends StatelessWidget {
  final TicketRefundInfo info;
  final bool ticketIssued;
  const RefundStatus(this.info, {super.key, required this.ticketIssued});

  @override
  Widget build(BuildContext context) {
    final r = info.request;
    final text = switch (r?.status) {
      'PENDING' => '${tr('Yêu cầu {{code}}', {'code': r!.code})} · ${formatVnd(r.amount)}\n'
          '${tr('Đang chờ duyệt. Vé vẫn dùng được tới khi yêu cầu được duyệt. Tiền về {{bank}} ••• {{last4}}.', {'bank': r.bankName, 'last4': r.accountLast4})}',
      'APPROVED' => '${tr('Đã hoàn tiền')}\n${tr('{{amount}} đã chuyển vào {{bank}} ••• {{last4}} lúc {{time}}.', {
              'amount': formatVnd(r!.amount),
              'bank': r.bankName,
              'last4': r.accountLast4,
              'time': r.decidedAt == null ? '' : formatDateTime(r.decidedAt!),
            })}',
      'REJECTED' when ticketIssued => '${tr('Bị từ chối')}\n${tr('Lý do: “{{reason}}”', {'reason': r!.rejectReason ?? ''})}'
          '${info.canRequest ? '\n${tr('Bạn có thể gửi lại trước hạn hủy vé.')}' : ''}',
      _ => null,
    };
    if (text == null) return const SizedBox.shrink();
    final tone = switch (r?.status) { 'APPROVED' => Tone.brand, 'REJECTED' => Tone.danger, _ => Tone.neutral };
    return Padding(padding: const EdgeInsets.only(top: 14), child: NoteBox(text, tone: tone));
  }
}
