import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:go_router/go_router.dart';

import '../core/config.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/theme.dart';
import '../widgets/ui.dart';

/// Terms, privacy, cancel policy and FAQ. The wording is the web's own, exported to assets/legal/*.json
/// (a clause is a title and paragraphs or lists; a piece of text is a translation key, maybe bold or a link).
class DocumentScreen extends StatefulWidget {
  /// terms / privacy / cancel-policy / faq
  final String name;
  const DocumentScreen(this.name, {super.key});
  @override
  State<DocumentScreen> createState() => _DocumentScreenState();
}

class _DocumentScreenState extends State<DocumentScreen> {
  J? _doc;
  final _recognizers = <TapGestureRecognizer>[];

  @override
  void initState() {
    super.initState();
    rootBundle.loadString('assets/legal/${widget.name}.json').then((s) {
      if (mounted) setState(() => _doc = asJ(jsonDecode(s)));
    });
  }

  @override
  void dispose() {
    _clearRecognizers();
    super.dispose();
  }

  void _clearRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  void _follow(String to) {
    if (to.startsWith('/my-tickets')) {
      context.go(to);
    } else if (to.startsWith('/')) {
      context.push(to);
    } else {
      openUrl(to);
    }
  }

  List<InlineSpan> _spans(dynamic pieces) {
    final out = <InlineSpan>[];
    for (final raw in pieces as List) {
      final p = asJ(raw);
      final to = p['to'] as String?;
      var style = p['b'] == true ? const TextStyle(fontWeight: FontWeight.w700, color: C.ink800) : const TextStyle();
      TapGestureRecognizer? tap;
      if (to != null) {
        tap = TapGestureRecognizer()..onTap = () => _follow(to);
        _recognizers.add(tap);
        style = const TextStyle(fontWeight: FontWeight.w600, color: C.brand600);
      }
      final text = p['s'] as String? ?? tr(p['k'] as String);
      if (p['markup'] != true) {
        out.add(TextSpan(text: text, style: style, recognizer: tap));
        continue;
      }
      // "… <b>không được hoàn tiền</b> …"
      var bold = false;
      for (final part in text.split(RegExp(r'</?b>'))) {
        out.add(TextSpan(text: part, style: bold ? const TextStyle(fontWeight: FontWeight.w700, color: C.ink800) : null));
        bold = !bold;
      }
    }
    return out;
  }

  Widget _text(dynamic pieces, {bool sub = false}) => Text.rich(
        TextSpan(children: _spans(pieces)),
        style: TextStyle(height: 1.6, color: sub ? C.ink800 : C.ink600, fontWeight: sub ? FontWeight.w700 : FontWeight.w400),
      );

  List<Widget> _blocks(dynamic body) => [
        for (final raw in body as List)
          if (asJ(raw)['ul'] != null)
            for (final li in asJ(raw)['ul'] as List)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('•   ', style: TextStyle(color: C.ink400)), Expanded(child: _text(li))]),
              )
          else
            Padding(padding: const EdgeInsets.only(top: 8), child: _text(asJ(raw)['p'], sub: asJ(raw)['sub'] == true)),
      ];

  @override
  Widget build(BuildContext context) {
    final doc = _doc;
    if (doc == null) return Scaffold(appBar: AppBar(), body: const Loading());
    _clearRecognizers();
    final faq = widget.name == 'faq';
    return Scaffold(
      appBar: AppBar(title: Text(tr(doc['title'] as String))),
      body: PageList(children: [
        if (doc['updated'] != null) Muted('${tr('Cập nhật lần cuối:')} ${doc['updated']}', size: 12.5),
        6.h,
        Text(tr(doc['intro'] as String), style: const TextStyle(color: C.ink600)),
        16.h,
        for (final raw in doc['clauses'] as List)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: faq
                ? AppCard(
                    padding: EdgeInsets.zero,
                    child: Theme(
                      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                      child: ExpansionTile(
                        title: Text(tr(asJ(raw)['title'] as String), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5, color: C.ink800)),
                        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        expandedCrossAxisAlignment: CrossAxisAlignment.start,
                        children: _blocks(asJ(raw)['body']),
                      ),
                    ),
                  )
                : AppCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [H2(tr(asJ(raw)['title'] as String)), ..._blocks(asJ(raw)['body'])]),
                  ),
          ),
        if (faq)
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 4, children: [
            Muted(tr('Không tìm thấy câu trả lời?')),
            LinkText(tr('Liên hệ chúng tôi'), onTap: () => context.push('/contact')),
          ]),
      ]),
    );
  }
}

class ContactScreen extends StatelessWidget {
  const ContactScreen({super.key});
  @override
  Widget build(BuildContext context) {
    Widget card(IconData icon, String label, String value, String note, String url) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: AppCard(
            padding: EdgeInsets.zero,
            child: InkWell(
              onTap: () => openUrl(url),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Row(children: [
                  Icon(icon, color: C.brand500, size: 28),
                  16.w,
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Muted(label),
                      Text(value, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: C.ink900)),
                      Muted(note, size: 12.5),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
        );
    return Scaffold(
      appBar: AppBar(title: Text(tr('Liên hệ'))),
      body: PageList(children: [
        Text(tr('Cần hỗ trợ về giao dịch hoặc vé? Hãy liên hệ với chúng tôi.')),
        16.h,
        card(Icons.mail_outline, 'Email', Config.supportEmail, tr('Phản hồi trong vòng 24 giờ làm việc.'), 'mailto:${Config.supportEmail}'),
        card(Icons.phone_outlined, 'Hotline', Config.supportPhone, tr('8:00 – 22:00 mỗi ngày.'), 'tel:${Config.supportPhone.replaceAll(' ', '')}'),
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            H2(tr('Để được hỗ trợ nhanh hơn')),
            8.h,
            Text(tr('Vui lòng gửi kèm mã giao dịch, email đăng ký tài khoản và ảnh chụp chuyển khoản (nếu có). Bạn cũng có thể xem trước')),
            LinkText(tr('Câu hỏi thường gặp'), onTap: () => context.push('/faq')),
          ]),
        ),
      ]),
    );
  }
}
