import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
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
import '../customer/common.dart';
import '../widgets/ui.dart';

class _AuthPage extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> children;
  const _AuthPage({required this.title, this.subtitle, required this.children});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          backgroundColor: C.page,
          // Reached by a redirect there is nothing to go back to: leave to the store instead.
          leading: context.canPop() ? null : IconButton(icon: const Icon(Icons.close), tooltip: tr('Về trang chủ'), onPressed: () => context.go('/')),
          actions: const [LanguageButton(), SizedBox(width: 4)],
        ),
        body: PageList(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: [
          const Align(alignment: Alignment.centerLeft, child: BrandLogo(size: 20)),
          22.h,
          H1(title),
          if (subtitle != null) ...[6.h, Muted(subtitle!, size: 14)],
          20.h,
          ...children,
        ]),
      );
}

/// `?loi=` codes from user-service's OAuthController.
const _oauthErrors = {
  'oauth': 'Đăng nhập bằng Google không thành công — vui lòng thử lại.',
  'oauth_chua_cau_hinh': 'Đăng nhập bằng Google chưa được cấu hình trên hệ thống này.',
  'oauth_huy': 'Bạn đã huỷ đăng nhập bằng Google.',
  'oauth_state': 'Phiên đăng nhập bằng Google đã hết hạn hoặc không hợp lệ — vui lòng thử lại.',
  'oauth_email_chua_xac_minh': 'Email của tài khoản Google này chưa được xác minh.',
  'oauth_email_da_ton_tai': 'Email này đã có tài khoản — hãy đăng nhập bằng mật khẩu hoặc Google.',
  'oauth_tai_khoan_bi_khoa': 'Tài khoản này đã bị khóa.',
  'oauth_tai_khoan_cho_xoa': 'Tài khoản này đang chờ xóa',
};

/// Buyers and organizers sign in with different accounts (two sites on the web, one switch here).
class LoginScreen extends StatefulWidget {
  final bool organizer;

  /// Where a guarded page wanted to go.
  final String? from;
  final String? email, notice;
  const LoginScreen({super.key, this.organizer = false, this.from, this.email, this.notice});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with ActionMixin {
  late bool _organizer = widget.organizer;
  late String _email = widget.email ?? '';
  String _password = '';
  bool _pendingDeletion = false;
  DateTime? _deletionDate;

  @override
  void initState() {
    super.initState();
    error = auth.takeFlash();
  }

  void _done() {
    if (!mounted) return;
    if (auth.isOrganizer) {
      context.go('/organization');
    } else if (widget.from != null) {
      context.go(widget.from!);
    } else if (context.canPop()) {
      context.pop(); // back to the page that asked for an account, as it was
    } else {
      context.go('/');
    }
  }

  Future<void> _login() async {
    setState(() => _pendingDeletion = false);
    final ok = await act(() async {
      check([Rules.email(_email)]);
      try {
        await auth.login(_email.trim(), _password, _organizer ? 'ORGANIZER' : 'CUSTOMER');
      } on ApiException catch (e) {
        if (e.code != 'ACCOUNT_PENDING_DELETION') rethrow;
        _pendingDeletion = true;
        _deletionDate = toDate(asJ(e.data)['deletionScheduledFor']);
      }
    }, fallback: tr('Email hoặc mật khẩu không đúng.'));
    if (ok && !_pendingDeletion) _done();
  }

  @override
  Widget build(BuildContext context) => _AuthPage(
        title: tr('Đăng nhập'),
        subtitle: tr('Chào mừng trở lại! Nhập thông tin để tiếp tục.'),
        children: [
          Segmented<bool>(
            value: _organizer,
            options: [(false, tr('Người mua vé')), (true, tr('Ban tổ chức'))],
            onChanged: (v) => setState(() {
              _organizer = v;
              error = null;
            }),
          ),
          16.h,
          if (widget.notice != null) ...[NoteBox(widget.notice!, tone: Tone.success), 14.h],
          AppCard(
            child: AutofillGroup(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                TextInput(
                  label: 'Email',
                  value: _email,
                  keyboard: TextInputType.emailAddress,
                  autofill: const [AutofillHints.email],
                  onChanged: (v) => setState(() => _email = v),
                ),
                14.h,
                TextInput(
                  label: tr('Mật khẩu'),
                  value: _password,
                  password: true,
                  autofill: const [AutofillHints.password],
                  onChanged: (v) => setState(() => _password = v),
                  onSubmitted: (_) => _login(),
                ),
                Align(alignment: Alignment.centerRight, child: LinkText(tr('Quên mật khẩu?'), size: 13, onTap: () => context.push('/forgot-password'))),
                ErrorBox(error, top: 8),
                12.h,
                Btn(tr('Đăng nhập'), expand: true, busy: busy, onTap: _email.trim().isEmpty || _password.isEmpty ? null : _login),
                if (_pendingDeletion) ...[14.h, _PendingDeletion(email: _email, date: _deletionDate)],
                if (!_organizer) _GoogleButton(onDone: _done),
              ]),
            ),
          ),
          14.h,
          Center(
            child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 4, children: [
              Muted(tr('Chưa có tài khoản?')),
              LinkText(tr('Đăng ký ngay'), onTap: () => context.push(_organizer ? '/register?type=organizer' : '/register')),
            ]),
          ),
        ],
      );
}

/// Opens the gateway's Google sign-in in a browser tab; the server sends the app a one-time code back.
class _GoogleButton extends StatefulWidget {
  final VoidCallback onDone;
  const _GoogleButton({required this.onDone});
  @override
  State<_GoogleButton> createState() => _GoogleButtonState();
}

String _base64Url(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

class _GoogleButtonState extends State<_GoogleButton> with QueryMixin, ActionMixin {
  Future<void> _start() async {
    final ok = await act(() async {
      // Only the app that started the sign-in can use its result: the server gets a hash of this secret now and the
      // secret itself with the code.
      final random = Random.secure();
      final verifier = _base64Url(List.generate(32, (_) => random.nextInt(256)));
      final challenge = _base64Url(sha256.convert(ascii.encode(verifier)).bytes);
      final String result;
      try {
        result = await FlutterWebAuth2.authenticate(
          url: '${Config.apiBase}/user/auth/google/app?challenge=$challenge',
          callbackUrlScheme: Config.oauthScheme,
        );
      } catch (_) {
        throw FormError(tr(_oauthErrors['oauth_huy']!)); // closed the tab
      }
      final q = Uri.parse(result).queryParameters;
      final code = q['code'];
      if (code == null) throw FormError(tr(_oauthErrors[q['loi']] ?? _oauthErrors['oauth']!));
      await auth.save(await authApi.oauthExchange(code, verifier));
    }, fallback: tr('Không thể hoàn tất đăng nhập — vui lòng thử lại.'));
    if (ok) widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final available = query('google-login', authApi.googleAvailable, staleTime: const Duration(minutes: 5), retries: 0).data ?? false;
    if (!available) return const SizedBox.shrink();
    return Column(children: [
        16.h,
        Row(children: [
          const Expanded(child: Divider()),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Muted(tr('Hoặc').toUpperCase(), size: 12, color: C.ink400)),
          const Expanded(child: Divider()),
        ]),
        12.h,
        Btn(tr('Tiếp tục với Google'), kind: BtnKind.secondary, expand: true, busy: busy, icon: Icons.login, onTap: _start),
        ErrorBox(error),
      ]);
  }
}

/// The account is waiting to be erased: offers the emailed restore link.
class _PendingDeletion extends StatefulWidget {
  final String email;
  final DateTime? date;
  const _PendingDeletion({required this.email, required this.date});
  @override
  State<_PendingDeletion> createState() => _PendingDeletionState();
}

class _PendingDeletionState extends State<_PendingDeletion> with ActionMixin {
  bool _sent = false;
  @override
  Widget build(BuildContext context) {
    final email = widget.email.trim();
    if (_sent) {
      return NoteBox(
        '${tr('Kiểm tra hộp thư của bạn')}\n${tr('Nếu tài khoản đang chờ xóa, chúng tôi đã gửi liên kết khôi phục tới')} $email${tr('. Mở liên kết trong email để hủy yêu cầu xóa, rồi đăng nhập lại.')}',
        tone: Tone.success,
      );
    }
    final when = widget.date != null
        ? tr('Thông tin cá nhân của tài khoản sẽ bị xóa vĩnh viễn vào ngày {{date}}.', {'date': formatDate(widget.date!)})
        : tr('Thông tin cá nhân của tài khoản sẽ bị xóa vĩnh viễn sau 30 ngày kể từ khi yêu cầu.');
    return Column(children: [
      NoteBox('${tr('Tài khoản này đang chờ xóa')}\n$when ${tr('Muốn tiếp tục dùng tài khoản? Chúng tôi sẽ gửi email xác nhận để khôi phục.')}', tone: Tone.warning),
      10.h,
      Btn(tr('Khôi phục tài khoản'), expand: true, kind: BtnKind.secondary, busy: busy, onTap: () async {
        final ok = await act(() async {
          check([Rules.email(email)]);
          await authApi.requestAccountRestore(email);
        }, fallback: tr('Không thể gửi email.'));
        if (ok && mounted) setState(() => _sent = true);
      }),
      ErrorBox(error),
    ]);
  }
}

/// The sign-up form. Sending it emails a confirmation link; the account exists once that link is opened.
class RegisterScreen extends StatefulWidget {
  final bool organizer;
  const RegisterScreen({super.key, this.organizer = false});
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> with ActionMixin {
  late bool _organizer = widget.organizer;
  String _name = '', _email = '', _phone = '', _nationalId = '', _dob = '', _password = '', _confirm = '';
  J? _sent;
  int _cooldown = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _send(J data) async {
    final ok = await act(() => authApi.startSignup(data), fallback: tr('Không thể đăng ký — vui lòng kiểm tra lại thông tin.'));
    if (!ok || !mounted) return;
    setState(() {
      _sent = data;
      _cooldown = 60; // one email per address per minute
    });
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || _cooldown <= 1) t.cancel();
      if (mounted) setState(() => _cooldown--);
    });
  }

  void _submit() {
    try {
      check([
        Rules.personName(_name),
        Rules.email(_email),
        Rules.phone(_phone, required: _organizer),
        if (!_organizer) Rules.nationalId(_nationalId),
        if (!_organizer && _dob.isEmpty) tr('Vui lòng nhập ngày sinh'),
        Rules.password(_password),
        Rules.confirm(_confirm, _password),
      ]);
    } on FormError catch (e) {
      setState(() => error = e.message);
      return;
    }
    final phone = normalizePhone(_phone);
    _send({
      'fullName': cleanName(_name),
      'email': _email.trim(),
      'password': _password,
      if (phone.isNotEmpty) 'phone': phone,
      if (!_organizer) 'nationalId': _nationalId,
      if (!_organizer) 'dateOfBirth': _dob,
      'accountType': _organizer ? 'ORGANIZER' : 'CUSTOMER',
    });
  }

  @override
  Widget build(BuildContext context) {
    final sent = _sent;
    if (sent != null) {
      return _AuthPage(
        title: tr('Kiểm tra hộp thư của bạn'),
        subtitle: tr('Còn một bước nữa: xác nhận email để kích hoạt tài khoản.'),
        children: [
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${tr('Chúng tôi đã gửi email tới')} ${sent['email']}${tr('. Bấm')} ${tr('“Xác nhận email”')} '
                  '${tr('trong email để kích hoạt tài khoản, sau đó đăng nhập bằng email và mật khẩu bạn vừa đặt. Liên kết có hiệu lực trong 24 giờ.')}'),
              10.h,
              Muted(tr('Không thấy email? Hãy kiểm tra thư mục Spam / Quảng cáo.')),
              ErrorBox(error),
              16.h,
              Btn(_cooldown > 0 ? tr('Gửi lại sau {{cooldown}}s', {'cooldown': _cooldown}) : tr('Gửi lại email'),
                  kind: BtnKind.secondary, expand: true, busy: busy, onTap: _cooldown > 0 ? null : () => _send(sent)),
              10.h,
              Btn(tr('Quay lại màn hình đăng nhập'),
                  expand: true, onTap: () => context.pushReplacement(_organizer ? '/login?role=organizer' : '/login', extra: {'email': sent['email']})),
            ]),
          ),
        ],
      );
    }
    void edit(VoidCallback f) => setState(f);
    return _AuthPage(
      title: tr('Tạo tài khoản'),
      subtitle: _organizer ? tr('Đăng ký để tạo và bán vé sự kiện của bạn trên EventPass.') : tr('Đăng ký để mua vé, thanh toán, và lưu vé điện tử của bạn.'),
      children: [
        Row(children: [
          for (final (value, label, hint) in [(false, tr('Người mua vé'), tr('Mua vé điện tử')), (true, tr('Ban tổ chức'), tr('Tạo & bán vé sự kiện'))]) ...[
            if (value) 10.w,
            Expanded(child: _typeCard(value, label, hint)),
          ],
        ]),
        16.h,
        AppCard(
          child: AutofillGroup(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextInput(label: _organizer ? tr('Tên nhà tổ chức') : tr('Họ và tên'), maxLength: 100, value: _name, autofill: const [AutofillHints.name], onChanged: (v) => edit(() => _name = v)),
              14.h,
              TextInput(label: 'Email', value: _email, keyboard: TextInputType.emailAddress, autofill: const [AutofillHints.email], onChanged: (v) => edit(() => _email = v)),
              14.h,
              TextInput(
                label: _organizer ? tr('Số điện thoại liên hệ') : '${tr('Số điện thoại')} ${tr('(không bắt buộc)')}',
                digits: true,
                allowPlus: true,
                maxLength: 12,
                value: _phone,
                onChanged: (v) => edit(() => _phone = v),
              ),
              if (!_organizer) ...[
                14.h,
                TextInput(label: tr('Số CCCD'), digits: true, maxLength: 12, value: _nationalId, onChanged: (v) => edit(() => _nationalId = v)),
                14.h,
                DateField(label: tr('Ngày sinh'), value: _dob, max: DateTime.now(), initial: DateTime(2000), onChanged: (v) => edit(() => _dob = v)),
              ],
              14.h,
              TextInput(
                label: tr('Mật khẩu'),
                password: true,
                value: _password,
                helper: tr('Ít nhất 12 ký tự, có chữ hoa và số.'),
                autofill: const [AutofillHints.newPassword],
                onChanged: (v) => edit(() => _password = v),
              ),
              14.h,
              TextInput(label: tr('Nhập lại mật khẩu'), password: true, value: _confirm, onChanged: (v) => edit(() => _confirm = v)),
              if (_confirm.isNotEmpty && _confirm != _password)
                Padding(padding: const EdgeInsets.only(top: 4), child: Muted(tr('Mật khẩu nhập lại không khớp'), size: 12, color: C.red600)),
              ErrorBox(error),
              18.h,
              Btn(_organizer ? tr('Đăng ký ban tổ chức') : tr('Đăng ký'), expand: true, busy: busy, onTap: _submit),
              if (!_organizer)
                _GoogleButton(onDone: () {
                  if (mounted) context.go('/');
                }),
            ]),
          ),
        ),
        14.h,
        Center(
          child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 4, children: [
            Muted(tr('Đã có tài khoản?')),
            LinkText(tr('Đăng nhập'), onTap: () => context.canPop() ? context.pop() : context.go('/login')),
          ]),
        ),
      ],
    );
  }

  Widget _typeCard(bool value, String label, String hint) {
    final on = _organizer == value;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => setState(() {
        _organizer = value;
        error = null;
      }),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: on ? C.brand50 : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: on ? C.brand500 : C.ink100, width: 2),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: on ? C.brand700 : C.ink800)),
          Muted(hint, size: 12),
        ]),
      ),
    );
  }
}

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});
  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> with ActionMixin {
  String _email = '';
  bool _sent = false;

  void _back() => context.canPop() ? context.pop() : context.go('/login');

  @override
  Widget build(BuildContext context) {
    if (_sent) {
      return _AuthPage(title: tr('Kiểm tra email của bạn'), subtitle: tr('Liên kết đặt lại mật khẩu đang trên đường tới hộp thư.'), children: [
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${tr('Nếu')} $_email ${tr('đã đăng ký tài khoản, bạn sẽ nhận được email kèm liên kết đặt lại mật khẩu trong vài phút. Liên kết có hiệu lực')} '
                '${tr('30 phút')} ${tr('và chỉ dùng được một lần.')}'),
            10.h,
            Muted(tr('Không thấy email? Hãy kiểm tra thư mục Spam/Quảng cáo, hoặc thử lại sau 1 phút.')),
            16.h,
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              LinkText(tr('Gửi lại'), onTap: () => setState(() => _sent = false)),
              LinkText(tr('← Quay lại đăng nhập'), color: C.ink600, onTap: _back),
            ]),
          ]),
        ),
      ]);
    }
    return _AuthPage(title: tr('Quên mật khẩu'), subtitle: tr('Nhập email đăng ký — chúng tôi sẽ gửi liên kết để bạn tạo mật khẩu mới.'), children: [
      AppCard(
        child: Column(children: [
          TextInput(label: 'Email', value: _email, keyboard: TextInputType.emailAddress, autofill: const [AutofillHints.email], onChanged: (v) => _email = v),
          ErrorBox(error),
          16.h,
          Btn(tr('Gửi liên kết đặt lại'), expand: true, busy: busy, onTap: () async {
            final ok = await act(() async {
              check([Rules.email(_email)]);
              await authApi.forgotPassword(_email.trim());
            });
            if (ok && mounted) setState(() => _sent = true);
          }),
        ]),
      ),
      12.h,
      Center(child: LinkText(tr('Về màn hình Đăng nhập'), onTap: _back)),
    ]);
  }
}

// ---------------------------------------------------- pages opened from emails

/// A finished or failed email link: one message and where to go next.
class _LinkResult extends StatelessWidget {
  final String title;
  final String? text, button, path;
  final Map<String, dynamic>? extra;
  const _LinkResult({required this.title, this.text, this.button, this.path, this.extra});
  @override
  Widget build(BuildContext context) => _AuthPage(title: title, subtitle: text, children: [
        if (button != null) Btn(button!, expand: true, onTap: () => context.go(path ?? '/login', extra: extra)) else const Loading(height: 120),
      ]);
}

/// /register/verify?token=…: confirming creates the account, then the user signs in.
class VerifyEmailScreen extends StatefulWidget {
  final String token;
  const VerifyEmailScreen(this.token, {super.key});
  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  String? _error;

  @override
  void initState() {
    super.initState();
    _verify();
  }

  Future<void> _verify() async {
    if (!hexToken.hasMatch(widget.token)) {
      _error = tr('Liên kết xác nhận không hợp lệ hoặc đã hết hạn — vui lòng đăng ký lại.');
      return;
    }
    try {
      final res = await authApi.verifySignup(widget.token);
      if (!mounted) return;
      context.go(res['accountType'] == 'ORGANIZER' ? '/login?role=organizer' : '/login', extra: {
        'email': res['email'],
        'notice': res['alreadyConfirmed'] == true
            ? tr('Email này đã được xác nhận trước đó. Mời bạn đăng nhập.')
            : tr('Xác nhận email thành công! Tài khoản đã được kích hoạt, mời bạn đăng nhập.'),
      });
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e, tr('Không xác nhận được email — vui lòng thử lại.')));
    }
  }

  @override
  Widget build(BuildContext context) => _error == null
      ? _LinkResult(title: tr('Đang xác nhận email…'), text: tr('Vui lòng chờ trong giây lát.'))
      : _LinkResult(title: tr('Không xác nhận được email'), text: _error, button: tr('Đăng ký lại'), path: '/register');
}

/// /restore-account?token=…: cancels the pending deletion as soon as it opens.
class RestoreAccountScreen extends StatefulWidget {
  final String token;
  const RestoreAccountScreen(this.token, {super.key});
  @override
  State<RestoreAccountScreen> createState() => _RestoreAccountScreenState();
}

class _RestoreAccountScreenState extends State<RestoreAccountScreen> {
  String? _error, _email;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    if (!hexToken.hasMatch(widget.token)) {
      _error = tr('Liên kết khôi phục tài khoản bị thiếu hoặc sai.');
      return;
    }
    try {
      final email = await authApi.confirmAccountRestore(widget.token);
      if (mounted) setState(() => _email = email);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e, tr('Liên kết khôi phục tài khoản không hợp lệ hoặc đã hết hạn.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return _LinkResult(title: tr('Liên kết không hợp lệ'), text: '$_error ${tr('Đăng nhập lại để nhận liên kết khôi phục mới.')}', button: tr('Về trang đăng nhập'));
    }
    if (_email == null) return _LinkResult(title: tr('Đang khôi phục tài khoản…'), text: tr('Vui lòng chờ trong giây lát.'));
    return _LinkResult(
      title: tr('Đã khôi phục tài khoản ✓'),
      text: tr('Yêu cầu xóa đã được hủy. Hãy đăng nhập để tiếp tục dùng tài khoản.'),
      button: tr('Đăng nhập ngay'),
      extra: {'email': _email},
    );
  }
}

/// /reset-password?token=… and /accept-invite?token=…: both end in choosing a password.
class NewPasswordScreen extends StatefulWidget {
  final String token;
  final bool invite;
  const NewPasswordScreen(this.token, {super.key, this.invite = false});
  @override
  State<NewPasswordScreen> createState() => _NewPasswordScreenState();
}

class _NewPasswordScreenState extends State<NewPasswordScreen> with ActionMixin {
  String _password = '', _confirm = '';
  bool _done = false;
  bool _badInvite = false;
  J? _invite;

  @override
  void initState() {
    super.initState();
    if (widget.invite && hexToken.hasMatch(widget.token)) {
      authApi.invitePreview(widget.token).then((i) {
        if (mounted) setState(() => _invite = i);
      }, onError: (_) {
        if (mounted) setState(() => _badInvite = true);
      });
    }
  }

  Future<void> _save() async {
    final ok = await act(() async {
      check([Rules.password(_password), Rules.confirm(_confirm, _password)]);
      await (widget.invite ? authApi.inviteAccept(widget.token, _password) : authApi.resetPassword(widget.token, _password));
    }, fallback: widget.invite ? tr('Lời mời không hợp lệ hoặc đã hết hạn.') : tr('Liên kết đặt lại mật khẩu không hợp lệ hoặc đã hết hạn.'));
    if (ok && mounted) setState(() => _done = true);
  }

  @override
  Widget build(BuildContext context) {
    final invite = widget.invite;
    if (!hexToken.hasMatch(widget.token) || _badInvite) {
      return invite
          ? _LinkResult(
              title: tr('Lời mời không hợp lệ'),
              text: tr('Liên kết bị thiếu, đã được dùng hoặc đã hết hạn. Hãy nhờ quản trị viên gửi lại lời mời.'),
              button: tr('Về trang chủ'),
              path: '/')
          : _LinkResult(
              title: tr('Liên kết không hợp lệ'), text: tr('Liên kết đặt lại mật khẩu bị thiếu hoặc sai.'), button: tr('Yêu cầu liên kết mới'), path: '/forgot-password');
    }
    if (_done) {
      return invite
          ? _LinkResult(
              title: tr('Đã kích hoạt tài khoản ✓'),
              text: tr('Tài khoản ban tổ chức của bạn đã sẵn sàng. Hãy đăng nhập bằng email và mật khẩu vừa đặt.'),
              button: tr('Đăng nhập ngay'),
              path: '/login?role=organizer')
          : _LinkResult(
              title: tr('Đã đổi mật khẩu ✓'),
              text: tr('Hãy đăng nhập bằng mật khẩu mới. Các phiên đăng nhập cũ đã được đăng xuất.'),
              button: tr('Đăng nhập ngay'));
    }
    if (invite && _invite == null) return Scaffold(appBar: AppBar(), body: const Loading());
    return _AuthPage(
      title: invite ? tr('Kích hoạt tài khoản đối tác') : tr('Đặt lại mật khẩu'),
      subtitle: invite
          ? tr('Xin chào {{fullName}}! Đặt mật khẩu để hoàn tất tài khoản ban tổ chức.', {'fullName': _invite?['fullName']})
          : tr('Tạo mật khẩu mới cho tài khoản của bạn.'),
      children: [
        AppCard(
          child: Column(children: [
            if (invite) ...[TextInput(label: tr('Email đăng nhập'), enabled: false, value: '${_invite?['email'] ?? ''}', onChanged: (_) {}), 14.h],
            TextInput(
              label: invite ? tr('Mật khẩu') : tr('Mật khẩu mới'),
              password: true,
              hint: tr('Ít nhất 12 ký tự, có chữ hoa và số'),
              value: _password,
              autofill: const [AutofillHints.newPassword],
              onChanged: (v) => _password = v,
            ),
            14.h,
            TextInput(label: invite ? tr('Nhập lại mật khẩu') : tr('Nhập lại mật khẩu mới'), password: true, value: _confirm, onChanged: (v) => _confirm = v),
            ErrorBox(error),
            16.h,
            Btn(invite ? tr('Kích hoạt tài khoản') : tr('Đổi mật khẩu'), expand: true, busy: busy, onTap: _save),
          ]),
        ),
        if (!invite && error != null) Center(child: LinkText(tr('Gửi lại liên kết'), onTap: () => context.push('/forgot-password'))),
      ],
    );
  }
}

/// /change-email?token=…, from the link sent to the account's current address.
class ChangeEmailScreen extends StatefulWidget {
  final String token;
  const ChangeEmailScreen(this.token, {super.key});
  @override
  State<ChangeEmailScreen> createState() => _ChangeEmailScreenState();
}

class _ChangeEmailScreenState extends State<ChangeEmailScreen> with ActionMixin {
  String _email = '', _again = '';
  bool _done = false;

  Future<void> _save() async {
    final email = _email.trim().toLowerCase();
    final ok = await act(() async {
      check([Rules.email(_email), if (email != _again.trim().toLowerCase()) tr('Hai email nhập chưa khớp nhau.')]);
      await authApi.confirmEmailChange(widget.token, email);
    }, fallback: tr('Liên kết đổi email không hợp lệ hoặc đã hết hạn.'));
    if (!ok || !mounted) return;
    setState(() => _done = true);
    if (auth.isAuthenticated) await auth.clear(); // the server signed every device out
  }

  @override
  Widget build(BuildContext context) {
    if (!hexToken.hasMatch(widget.token)) {
      return _LinkResult(title: tr('Liên kết không hợp lệ'), text: tr('Liên kết đổi email bị thiếu hoặc sai.'), button: tr('Về trang hồ sơ để gửi lại'), path: '/profile');
    }
    if (_done) {
      return _LinkResult(
          title: tr('Đã đổi email ✓'), text: tr('Hãy đăng nhập bằng email mới. Các phiên đăng nhập cũ đã được đăng xuất.'), button: tr('Đăng nhập ngay'));
    }
    return _AuthPage(title: tr('Đổi email'), subtitle: tr('Nhập email mới cho tài khoản. Bạn sẽ dùng email này để đăng nhập.'), children: [
      AppCard(
        child: Column(children: [
          TextInput(label: tr('Email mới'), keyboard: TextInputType.emailAddress, value: _email, onChanged: (v) => _email = v),
          14.h,
          TextInput(label: tr('Nhập lại email mới'), keyboard: TextInputType.emailAddress, value: _again, onChanged: (v) => _again = v),
          ErrorBox(error),
          16.h,
          Btn(tr('Đổi email'), expand: true, busy: busy, onTap: _save),
        ]),
      ),
    ]);
  }
}
