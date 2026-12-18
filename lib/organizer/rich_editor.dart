import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/config.dart';
import '../core/rich_text.dart';
import '../core/query.dart';
import '../core/theme.dart';
import '../widgets/content.dart';
import '../widgets/image_fields.dart';
import '../widgets/ui.dart';

/// The event description: a preview that opens the full-screen editor.
class RichTextField extends StatelessWidget {
  final String label;
  final bool required;
  final String value;
  final ValueChanged<String> onChanged;
  const RichTextField({super.key, required this.label, this.required = false, required this.value, required this.onChanged});

  Future<void> _open(BuildContext context) async {
    final html = await Navigator.of(context, rootNavigator: true)
        .push<String>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => RichEditorPage(title: label, initial: legacyTextToHtml(value))));
    if (html != null) onChanged(html);
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: FieldLabel(label, required: required)),
          LinkText(value.isEmpty ? 'Soạn nội dung' : 'Chỉnh sửa', size: 13, onTap: () => _open(context)),
        ]),
        GestureDetector(
          onTap: () => _open(context),
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 110),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: Colors.white, border: Border.all(color: C.ink200), borderRadius: BorderRadius.circular(10)),
            // The whole area opens the editor, links in the preview included.
            child: value.isEmpty ? const Muted('Chạm để nhập nội dung…', color: C.ink400) : IgnorePointer(child: RichContent(value)),
          ),
        ),
      ]);
}

/// assets/editor.html in a web view. Pops with the HTML, or nothing when closed without saving.
class RichEditorPage extends StatefulWidget {
  final String title, initial;
  const RichEditorPage({super.key, required this.title, required this.initial});
  @override
  State<RichEditorPage> createState() => _RichEditorPageState();
}

class _RichEditorPageState extends State<RichEditorPage> with QueryMixin, UploadMixin {
  late final WebViewController _web;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel('Editor', onMessageReceived: (m) => _message(jsonDecode(m.message) as Map<String, dynamic>))
      ..setNavigationDelegate(NavigationDelegate(
        // Nothing in the document may take the editor somewhere else.
        onNavigationRequest: (r) => r.url.startsWith('http') ? NavigationDecision.prevent : NavigationDecision.navigate,
      ))
      ..loadFlutterAsset('assets/editor.html');
  }

  void _call(String function, [List<Object?> args = const []]) => _web.runJavaScript('$function(${args.map(jsonEncode).join(',')})');

  void _message(Map<String, dynamic> m) {
    if (!mounted) return;
    switch (m['type']) {
      case 'ready':
        _call('setBase', [Config.mediaUrl('/')]);
        _call('setHtml', [widget.initial]);
      case 'save':
        Navigator.pop(context, m['data'] as String);
      case 'link':
        _link();
      case 'image':
        _image();
    }
  }

  Future<void> _link() async {
    var url = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        title: const Text('Chèn liên kết', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        content: TextInput(value: '', autofocus: true, hint: 'https://...', keyboard: TextInputType.url, onChanged: (v) => url = v),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Hủy')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Chèn')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    if (RegExp(r'^https?://\S+$', caseSensitive: false).hasMatch(url.trim())) {
      _call('insertLink', [url.trim()]);
    } else {
      toast(context, 'Liên kết phải bắt đầu bằng http:// hoặc https://');
    }
  }

  Future<void> _image() async {
    final files = await pickImages(limit: 1);
    if (files.isEmpty || !mounted) return;
    final url = await upload(files.first, 'content');
    if (!mounted) return;
    if (url == null) {
      toast(context, uploadError ?? 'Tải ảnh lên thất bại');
    } else {
      _call('insertImage', [url, files.first.name.replaceFirst(RegExp(r'\.[^.]+$'), '')]);
    }
  }

  Future<void> _close() async {
    if (await confirmDialog(context, 'Đóng mà không lưu nội dung đang soạn?', ok: 'Đóng') && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final cfg = mediaConfig().data;
    if (cfg != null) _web.runJavaScript('window.setImages && setImages(${cfg.enabled})');
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.title),
          leading: IconButton(icon: const Icon(Icons.close), tooltip: 'Đóng', onPressed: _close),
          actions: [Padding(padding: const EdgeInsets.only(right: 12), child: Btn('Xong', small: true, onTap: () => _call('save')))],
        ),
        body: SafeArea(child: Column(children: [if (uploading) const LinearProgressIndicator(minHeight: 3), Expanded(child: WebViewWidget(controller: _web))])),
      ),
    );
  }
}
