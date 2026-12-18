import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/apis.dart';
import '../core/auth.dart';
import '../core/format.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/query.dart';
import '../core/theme.dart';
import '../core/validation.dart';
import '../widgets/ui.dart';

/// Orders whose buyer details were confirmed in this run of the app.
final _confirmedOrders = <String>{};

/// "••••••5678"
String _masked(String? v) => v == null || v.isEmpty ? '—' : '${'•' * (v.length > 4 ? v.length - 4 : 0)}${v.length > 4 ? v.substring(v.length - 4) : v}';

/// Buyer details, the order, then payment. [result] (`ket-qua`) is set once a gateway sent the buyer back,
/// [transferId] (`chuyen-khoan`) when the order is being paid by bank transfer: the web's own parameters.
class CheckoutScreen extends StatefulWidget {
  final String orderId;
  final String? result, transferId;
  const CheckoutScreen({super.key, required this.orderId, this.result, this.transferId});
  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> with QueryMixin, ActionMixin {
  late bool _returning = widget.result != null;
  late String? _transferId = widget.transferId;
  bool _agreed = false;
  String _method = 'sepay';
  bool _autoOpened = false;
  late final Timer _tick;

  String get _id => widget.orderId;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  void _finished() {
    queries.invalidate('order/$_id');
    queries.invalidate('orders');
    queries.invalidate('tickets');
    queries.invalidate('memberships');
    setState(() {
      _transferId = null;
      _returning = true;
    });
  }

  Future<void> _pay() async {
    String? url;
    if (!await act(() async => url = await paymentApi.create(_id, _method), fallback: tr('Không thể khởi tạo thanh toán.'))) return;
    if (!mounted) return;
    // A bank transfer points back at our own checkout page with the payment's id: show the QR here.
    final transfer = _ownCheckout(Uri.tryParse(url!));
    if (transfer != null) {
      _openReturn(transfer);
      return;
    }
    final back = await Navigator.of(context).push<Uri>(MaterialPageRoute(builder: (_) => _GatewayPage(url!)));
    if (!mounted) return;
    if (back != null) {
      _openReturn(back);
    } else {
      queries.invalidate('order/$_id'); // closed by hand: it may have been paid all the same
    }
  }

  void _openReturn(Uri uri) {
    final transfer = uri.queryParameters['chuyen-khoan'];
    if (transfer != null) {
      setState(() => _transferId = transfer);
    } else if (uri.queryParameters.containsKey('ket-qua')) {
      _finished();
    } else {
      queries.invalidate('order/$_id');
    }
  }

  Future<void> _confirmFree() async {
    if (await act(() => bookingApi.confirmFree(_id), fallback: tr('Không thể xác nhận đăng ký.')) && mounted) {
      queries.invalidate('orders');
      queries.invalidate('tickets');
      context.pushReplacement('/orders/$_id');
    }
  }

  Future<void> _editBuyer(User me) async {
    final ok = await showSheet<bool>(context, (_) => _BuyerSheet(me));
    if (ok == true && mounted) setState(() => _confirmedOrders.add(_id));
  }

  @override
  Widget build(BuildContext context) {
    final orderQuery = query<Order>('order/$_id', () => bookingApi.getOrder(_id),
        interval: (o) => _returning && o?.status == 'PENDING_PAYMENT' ? const Duration(milliseconds: 1500) : null);
    final order = orderQuery.data;
    final eventId = order?.eventId;
    final event = query('event/$eventId', () => eventsApi.getById(eventId!), enabled: eventId != null).data;
    final me = query('me', authApi.me, enabled: auth.isAuthenticated).data;

    return Scaffold(
      appBar: AppBar(title: Text(_transferId != null ? tr('Chuyển khoản ngân hàng') : tr('Thanh toán'))),
      body: _body(orderQuery, order, event, me),
    );
  }

  Widget _body(QueryResult<Order> orderQuery, Order? order, EventItem? event, User? me) {
    void toEvents() => context.go('/events');
    void again() => event != null
        ? context.pushReplacement('/events/${event.id}')
        : (order?.isMembership ?? false)
            ? context.pushReplacement('/memberships')
            : toEvents();

    if (order == null) {
      if (!orderQuery.isError) return const Loading();
      // An unpaid order is deleted once its 10 minutes are up.
      return _Result(
        title: tr('Hết thời gian đặt vé'),
        tone: Tone.danger,
        text: tr('Giao dịch không còn nữa vì đã quá 10 phút chưa thanh toán. Vé đã được nhả lại — bạn có thể đặt lại.'),
        actions: [Btn(tr('Xem sự kiện'), expand: true, onTap: toEvents)],
      );
    }

    final pending = order.status == 'PENDING_PAYMENT';
    if (_returning) {
      if (pending) return _Result(title: tr('Đang xác nhận thanh toán...'), busy: true, text: tr('Chỉ mất vài giây — trang sẽ tự cập nhật.'));
      if (order.isMembership && order.bought) {
        return _Result(
          title: tr('Đăng ký thành viên thành công'),
          tone: Tone.success,
          text: '${order.itemLabel ?? ''} ${tr('đã được kích hoạt. Ưu đãi mua sớm và giảm giá áp dụng ngay cho các sự kiện tham gia chương trình.')}',
          actions: [Btn(tr('Xem thẻ thành viên'), expand: true, onTap: () => context.pushReplacement('/memberships'))],
        );
      }
      if (order.bought) {
        return _Result(
          title: tr('Thanh toán thành công'),
          tone: Tone.success,
          text: '${tr('Vé điện tử của bạn đang được tạo và sẽ có trong mục')} ${tr('Vé của tôi')} ${tr('trong giây lát.')}',
          actions: [
            Btn(tr('Xem vé của tôi'), expand: true, onTap: () => context.go('/my-tickets')),
            Btn(tr('Xem giao dịch'), kind: BtnKind.secondary, expand: true, onTap: () => context.pushReplacement('/orders/$_id')),
          ],
        );
      }
      return _Result(
        title: tr('Thanh toán không thành công'),
        tone: Tone.danger,
        text: tr('Giao dịch của bạn chưa được thanh toán. Vé giữ cho bạn sẽ được nhả lại khi hết 10 phút.'),
        actions: [Btn(tr('Thử lại'), expand: true, onTap: again)],
      );
    }

    final transfer = _transferId;
    if (transfer != null && pending) {
      return _BankTransferView(paymentId: transfer, expiresAt: order.expiresAt, onDone: _finished, onBack: () => setState(() => _transferId = null));
    }

    if (!pending) {
      return _Result(
        title: tr(order.statusLabel),
        tone: order.bought ? Tone.success : Tone.neutral,
        actions: [Btn(tr('Xem giao dịch'), expand: true, onTap: () => context.pushReplacement('/orders/$_id'))],
      );
    }

    final left = order.expiresAt?.difference(DateTime.now());
    if (left != null && left <= Duration.zero) {
      return _Result(
        title: tr('Hết thời gian đặt vé'),
        tone: Tone.danger,
        text: tr('Giao dịch chưa được thanh toán trong 10 phút nên đã hết hạn và vé đã được nhả lại cho người khác. Bạn có thể đặt lại.'),
        actions: [Btn(tr('Đặt lại'), expand: true, onTap: again)],
      );
    }

    final confirmed = order.isMembership || _confirmedOrders.contains(_id);
    if (!confirmed && me != null && !_autoOpened) {
      _autoOpened = true; // once per visit
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _editBuyer(me);
      });
    }

    // One line per ticket type and price: "VIP × 2".
    final lines = <String, (String, int, num)>{};
    for (final item in order.items) {
      final label = item.seatId != null ? tr('Ghế') : (event?.tier(item.ticketTypeId)?.name ?? tr('Vé'));
      final key = '$label:${item.price}';
      lines[key] = (label, (lines[key]?.$2 ?? 0) + item.quantity, item.price);
    }
    final free = order.total == 0;

    return PageList(padding: const EdgeInsets.only(bottom: 28), children: [
      Container(
        color: C.ink900,
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text((event?.title ?? order.itemLabel ?? tr('Giao dịch')).toUpperCase(),
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18, height: 1.3)),
          if (event != null) ...[
            8.h,
            Text(formatDateTimeRange(event.start, event.end), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13)),
            2.h,
            Text(venueLine(event), style: const TextStyle(color: Colors.white70, fontSize: 13)),
          ],
          if (left != null) ...[14.h, _Countdown(left)],
        ]),
      ),
      Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          _buyerCard(order, me, confirmed),
          14.h,
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: H2(tr('Thông tin đặt vé'))),
                if (event != null) LinkText(tr('Chọn lại vé'), size: 13, onTap: () => context.canPop() ? context.pop() : again()),
              ]),
              8.h,
              if (order.isMembership) InfoLine(order.itemLabel ?? tr('Thẻ thành viên'), '× 1'),
              for (final (label, quantity, price) in lines.values)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(label, style: const TextStyle(color: C.ink800, fontWeight: FontWeight.w600)),
                        Muted('${formatVnd(price)} × $quantity', size: 12.5),
                      ]),
                    ),
                    Text(formatVnd(price * quantity), style: const TextStyle(fontWeight: FontWeight.w600, color: C.ink800)),
                  ]),
                ),
            ]),
          ),
          14.h,
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              H2(tr('Thông tin giao dịch')),
              8.h,
              Row(children: [
                Expanded(child: Muted(tr('Tạm tính'))),
                if (order.discount > 0) ...[
                  Text(formatVnd(order.subtotal), style: const TextStyle(fontSize: 12, color: C.ink400, decoration: TextDecoration.lineThrough)),
                  8.w,
                ],
                Text(formatVnd(order.subtotal - order.discount), style: const TextStyle(fontWeight: FontWeight.w600)),
              ]),
              if (order.discount > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    order.discountCode != null
                        ? tr('Đã áp dụng khuyến mãi {{v0}}, giảm {{v1}}', {'v0': order.discountCode, 'v1': formatVnd(order.discount)})
                        : tr('Đã áp dụng khuyến mãi, giảm {{v0}}', {'v0': formatVnd(order.discount)}),
                    style: const TextStyle(color: C.saleText, fontSize: 12.5),
                  ),
                ),
              if (order.memberDiscount > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(children: [
                    Expanded(child: Text(tr('Ưu đãi thẻ thành viên'), style: const TextStyle(color: C.green600))),
                    Text('-${formatVnd(order.memberDiscount)}', style: const TextStyle(color: C.green600, fontWeight: FontWeight.w600)),
                  ]),
                ),
              const Divider(height: 24),
              Row(children: [
                Expanded(child: Text(tr('Tổng tiền'), style: const TextStyle(fontWeight: FontWeight.w700, color: C.ink900))),
                Text(formatVnd(order.total), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: C.brand600)),
              ]),
              if (!free) ...[18.h, _methods()],
              12.h,
              _terms(),
              ErrorBox(error),
              14.h,
              if (free)
                Btn(tr('Xác nhận đăng ký (miễn phí)'), expand: true, busy: busy, onTap: _agreed && confirmed ? _confirmFree : null)
              else
                Btn(_method == 'paypal' ? tr('Thanh toán bằng PayPal') : tr('Thanh toán bằng chuyển khoản'),
                    expand: true, busy: busy, onTap: _agreed && confirmed ? _pay : null),
            ]),
          ),
        ]),
      ),
    ]);
  }

  Widget _buyerCard(Order order, User? me, bool confirmed) => AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: H2(tr('Thông tin nhận vé'))),
            if (!order.isMembership && me != null)
              LinkText(confirmed ? tr('Sửa') : tr('Xác nhận thông tin'), size: 13, onTap: () => _editBuyer(me)),
          ]),
          8.h,
          if (order.isMembership)
            Text('${tr('Thẻ thành viên được kích hoạt ngay trên tài khoản')} ${auth.email}')
          else ...[
            if (me != null) ...[
              InfoLine(tr('Họ và tên'), me.fullName),
              InfoLine(tr('Số điện thoại'), me.localPhone.isEmpty ? '—' : me.localPhone),
              InfoLine(tr('Email nhận vé'), me.email),
              InfoLine(tr('Số CCCD'), _masked(me.nationalId)),
            ],
            8.h,
            Muted('${tr('Sau khi thanh toán, vé điện tử sẽ được hiển thị trong mục')} ${tr('"Vé của tôi"')} ${tr('và gửi tới email trên.')}'),
            if (!confirmed) ...[8.h, NoteBox(tr('Vui lòng xác nhận thông tin người nhận vé trước khi thanh toán.'), tone: Tone.warning)],
          ],
        ]),
      );

  Widget _methods() {
    Widget option(String id, IconData icon, String label, String hint, {List<String> accepts = const []}) {
      final on = _method == id;
      return InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => _method = id),
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: on ? C.brand50 : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: on ? C.brand500 : C.ink100, width: on ? 1.6 : 1),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(on ? Icons.radio_button_checked : Icons.radio_button_off, color: on ? C.brand500 : C.ink300, size: 21),
            10.w,
            Icon(icon, size: 22, color: C.ink700),
            10.w,
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: on ? C.brand700 : C.ink900)),
                Muted(hint, size: 12),
                if (accepts.isNotEmpty) ...[
                  6.h,
                  Wrap(spacing: 6, children: [
                    for (final a in accepts)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(border: Border.all(color: C.ink200), borderRadius: BorderRadius.circular(5), color: Colors.white),
                        child: Text(a, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: C.ink600)),
                      ),
                  ]),
                ],
              ]),
            ),
          ]),
        ),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(tr('Phương thức thanh toán'), style: const TextStyle(fontWeight: FontWeight.w700, color: C.ink900)),
      8.h,
      option('sepay', Icons.qr_code_2, tr('Chuyển khoản ngân hàng (VietQR)'), tr('Quét mã VietQR bằng ứng dụng ngân hàng')),
      option('paypal', Icons.account_balance_wallet_outlined, 'PayPal', tr('Thẻ quốc tế hoặc ví PayPal (thanh toán bằng USD)'),
          accepts: const ['VISA', 'Mastercard', 'JCB']),
    ]);
  }

  Widget _terms() => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 30, height: 30, child: Checkbox(value: _agreed, onChanged: (v) => setState(() => _agreed = v ?? false))),
        6.w,
        Expanded(
          child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 4, children: [
            GestureDetector(
              onTap: () => setState(() => _agreed = !_agreed),
              child: Muted(tr('Bằng việc tiến hành đặt mua, bạn đã đồng ý với'), size: 12.5),
            ),
            LinkText(tr('Điều khoản người dùng'), size: 12.5, onTap: () => context.push('/terms')),
            Muted(tr('và'), size: 12.5),
            LinkText(tr('Chính sách bảo mật'), size: 12.5, onTap: () => context.push('/privacy')),
            Muted(tr('của nền tảng.'), size: 12.5),
          ]),
        ),
      ]);
}

class _Countdown extends StatelessWidget {
  final Duration left;
  const _Countdown(this.left);
  @override
  Widget build(BuildContext context) {
    Widget box(int v) => Container(
          width: 46,
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: C.red500, borderRadius: BorderRadius.circular(10)),
          child: Text(pad2(v),
              style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()])),
        );
    return Row(children: [
      Expanded(child: Text(tr('Hoàn tất đặt vé trong'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600))),
      box(left.inMinutes),
      const Text('  :  ', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
      box(left.inSeconds % 60),
    ]);
  }
}

/// "Xác nhận thông tin người nhận vé": corrections are saved to the account, because tickets are issued from it.
class _BuyerSheet extends StatefulWidget {
  final User me;
  const _BuyerSheet(this.me);
  @override
  State<_BuyerSheet> createState() => _BuyerSheetState();
}

class _BuyerSheetState extends State<_BuyerSheet> with ActionMixin {
  late String _name = widget.me.fullName;
  late String _phone = widget.me.localPhone;
  late String _nationalId = widget.me.nationalId ?? '';

  Future<void> _save() async {
    final ok = await act(() async {
      check([Rules.personName(_name), Rules.phone(_phone, required: true), Rules.nationalId(_nationalId)]);
      final name = cleanName(_name);
      final phone = normalizePhone(_phone);
      final me = widget.me;
      if (name == me.fullName && phone == normalizePhone(me.localPhone) && _nationalId == (me.nationalId ?? '')) return;
      queries.set<User>('me', await authApi.updateMe({'fullName': name, 'phone': phone, 'nationalId': _nationalId}));
    }, fallback: tr('Không thể lưu thông tin.'));
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        H2(tr('Xác nhận thông tin người nhận vé')),
        16.h,
        TextInput(label: tr('Họ và tên'), required: true, maxLength: 100, value: _name, onChanged: (v) => setState(() => _name = v)),
        12.h,
        TextInput(
            label: tr('Số điện thoại'), required: true, digits: true, allowPlus: true, maxLength: 12, value: _phone, onChanged: (v) => setState(() => _phone = v)),
        12.h,
        TextInput(label: tr('Email nhận vé'), enabled: false, value: widget.me.email, onChanged: (_) {}),
        12.h,
        TextInput(label: tr('Số CCCD'), required: true, digits: true, maxLength: 12, value: _nationalId, onChanged: (v) => setState(() => _nationalId = v)),
        ErrorBox(error),
        20.h,
        Row(children: [
          Expanded(child: Btn(tr('Hủy'), kind: BtnKind.secondary, expand: true, onTap: () => Navigator.pop(context, false))),
          12.w,
          Expanded(child: Btn(tr('Xác nhận thông tin'), expand: true, busy: busy, onTap: _save)),
        ]),
      ]);
}

/// The VietQR; polls the payment until the bank's confirmation arrives.
class _BankTransferView extends StatefulWidget {
  final String paymentId;
  final DateTime? expiresAt;
  final VoidCallback onDone, onBack;
  const _BankTransferView({required this.paymentId, required this.expiresAt, required this.onDone, required this.onBack});
  @override
  State<_BankTransferView> createState() => _BankTransferViewState();
}

class _BankTransferViewState extends State<_BankTransferView> with QueryMixin {
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    final q = query<Payment>('payment/${widget.paymentId}', () => paymentApi.get(widget.paymentId),
        interval: (p) => p == null || p.status == 'PENDING' ? const Duration(seconds: 3) : null);
    final payment = q.data;
    if (payment != null && payment.status != 'PENDING' && !_done) {
      _done = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onDone();
      });
    }
    if (q.isError) {
      return _Result(
        title: tr('Không tải được thông tin chuyển khoản'),
        tone: Tone.danger,
        actions: [Btn(tr('Quay lại'), expand: true, onTap: widget.onBack)],
      );
    }
    final info = payment?.bankTransfer;
    if (info == null) return const Loading();
    final left = widget.expiresAt?.difference(DateTime.now());
    final rows = [
      (tr('Ngân hàng'), info.bankName, false),
      (tr('Số tài khoản'), info.accountNumber, true),
      (tr('Chủ tài khoản'), info.accountName, false),
      (tr('Số tiền'), formatVnd(info.amount), false),
      (tr('Nội dung'), info.content, true),
    ];
    return PageList(children: [
      if (left != null && left > Duration.zero)
        Text('${tr('Hoàn tất đặt vé trong')} ${pad2(left.inMinutes)}:${pad2(left.inSeconds % 60)}',
            textAlign: TextAlign.center, style: const TextStyle(color: C.brand600, fontWeight: FontWeight.w700))
      else if (left != null)
        NoteBox(tr('Đã hết thời gian giữ vé — vé đã được nhả lại. Nếu bạn vừa chuyển khoản, hãy liên hệ hỗ trợ kèm ảnh chụp giao dịch.'), tone: Tone.warning),
      14.h,
      AppCard(
        child: Column(children: [
          ConstrainedBox(constraints: const BoxConstraints(maxWidth: 320), child: AspectRatio(aspectRatio: 1, child: NetImage(info.qrImageUrl, fit: BoxFit.contain))),
          14.h,
          Muted(tr('Quét mã bằng ứng dụng ngân hàng, hoặc chuyển khoản thủ công với thông tin sau:'), align: TextAlign.center),
          10.h,
          for (final (label, value, copy) in rows)
            Container(
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.ink100))),
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: InfoLine(
                label,
                value,
                trailing: copy
                    ? InkWell(
                        onTap: () => copyText(context, value),
                        child: Padding(
                          padding: const EdgeInsets.only(left: 10),
                          child: Icon(Icons.copy, size: 18, color: C.brand600, semanticLabel: tr('Sao chép')),
                        ),
                      )
                    : null,
              ),
            ),
        ]),
      ),
      12.h,
      Btn(tr('Quay lại'), kind: BtnKind.ghost, onTap: widget.onBack),
    ]);
  }
}

class _Result extends StatelessWidget {
  final String title;
  final String? text;
  final Tone tone;
  final bool busy;
  final List<Widget> actions;
  const _Result({required this.title, this.text, this.tone = Tone.neutral, this.busy = false, this.actions = const []});
  @override
  Widget build(BuildContext context) {
    final (_, color) = toneColors(tone);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(children: [
          if (busy)
            const CircularProgressIndicator()
          else
            Icon(switch (tone) { Tone.success => Icons.check_circle, Tone.danger => Icons.error_outline, _ => Icons.info_outline }, size: 62, color: color),
          18.h,
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: C.ink900)),
          if (text != null) ...[10.h, Muted(text!, size: 14.5, align: TextAlign.center)],
          24.h,
          for (final a in actions) Padding(padding: const EdgeInsets.only(bottom: 10), child: a),
        ]),
      ),
    );
  }
}

/// Our own /checkout/<id>?ket-qua=… or ?chuyen-khoan=… page, whichever host the server names.
Uri? _ownCheckout(Uri? uri) {
  if (uri == null || !RegExp(r'/checkout/[^/]+/?$').hasMatch(uri.path)) return null;
  final q = uri.queryParameters;
  return q.containsKey('ket-qua') || q.containsKey('chuyen-khoan') ? uri : null;
}

/// The payment gateway's page. Closes itself when the gateway sends the buyer back to our checkout page,
/// returning that address.
class _GatewayPage extends StatefulWidget {
  final String url;
  const _GatewayPage(this.url);
  @override
  State<_GatewayPage> createState() => _GatewayPageState();
}

class _GatewayPageState extends State<_GatewayPage> {
  bool _loading = true;
  bool _closed = false;
  late final WebViewController _web;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: (r) => _leaving(r.url) ? NavigationDecision.prevent : NavigationDecision.navigate,
        // Android doesn't announce the redirect of a submitted form: catch it when the page changes.
        onUrlChange: (c) => _leaving(c.url ?? ''),
        onPageStarted: (url) => _leaving(url),
        onPageFinished: (_) {
          if (mounted) setState(() => _loading = false);
        },
      ))
      ..loadRequest(Uri.parse(widget.url));
  }

  bool _leaving(String url) {
    final uri = Uri.tryParse(url);
    // /checkout (no id) is where PayPal's "cancel" goes, /orders where an unreadable callback does.
    final home = uri != null && (uri.path == '/checkout' || uri.path == '/orders');
    final own = _ownCheckout(uri);
    if (own == null && !home) return false;
    if (!_closed && mounted) {
      _closed = true;
      Navigator.pop(context, own);
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('Thanh toán')), leading: IconButton(icon: const Icon(Icons.close), tooltip: tr('Đóng'), onPressed: () => Navigator.pop(context))),
        body: Stack(children: [WebViewWidget(controller: _web), if (_loading) const LinearProgressIndicator(minHeight: 3)]),
      );
}
