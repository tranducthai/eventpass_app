import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/config.dart';
import '../core/i18n.dart';
import '../core/rich_text.dart';
import '../core/theme.dart';
import 'ui.dart';

/// Organizer-written text: editor HTML or the older markdown subset.
class RichContent extends StatelessWidget {
  final String text;
  final double size;
  const RichContent(this.text, {super.key, this.size = 14.5});

  @override
  Widget build(BuildContext context) => HtmlWidget(
        // Images stored by a local backend carry a localhost address.
        legacyTextToHtml(text).replaceAllMapped(RegExp(r'src="(http://localhost[^"]*)"'), (m) => 'src="${Config.mediaUrl(m[1]!)}"'),
        textStyle: TextStyle(fontSize: size, height: 1.55, color: C.ink700),
        customStylesBuilder: (e) => switch (e.localName) {
          'h1' => {'font-size': '22px', 'font-weight': '800'},
          'h2' => {'font-size': '19px', 'font-weight': '700'},
          'h3' => {'font-size': '16.5px', 'font-weight': '700'},
          'a' => {'color': '#0B6B61'},
          'blockquote' => {'border-left': '3px solid #A6EBDB', 'margin': '8px 0', 'padding': '2px 0 2px 12px'},
          _ => null,
        },
        onTapUrl: openUrl,
      );
}

/// The venue on Google Maps, the same embed as the web.
class VenueMap extends StatefulWidget {
  final String place;
  const VenueMap(this.place, {super.key});
  @override
  State<VenueMap> createState() => _VenueMapState();
}

class _VenueMapState extends State<VenueMap> {
  late final WebViewController _web = WebViewController()
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..setNavigationDelegate(NavigationDelegate(
      // Links inside the map open outside instead of replacing it.
      onNavigationRequest: (r) {
        if (!r.isMainFrame || r.url.startsWith('about:') || r.url.startsWith('data:') || r.url.startsWith(Config.customerUrl)) {
          return NavigationDecision.navigate;
        }
        openUrl(r.url);
        return NavigationDecision.prevent;
      },
    ))
    ..loadHtmlString(_html, baseUrl: Config.customerUrl);

  String get _html {
    final src = const HtmlEscape().convert('https://maps.google.com/maps?q=${Uri.encodeComponent(widget.place)}&output=embed');
    return '<!doctype html><meta name="viewport" content="width=device-width,initial-scale=1">'
        '<style>html,body,iframe{margin:0;padding:0;border:0;width:100%;height:100%}</style><iframe src="$src"></iframe>';
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(height: 230, child: WebViewWidget(controller: _web)),
      );
}

/// Thumbnails; a tap opens them full screen, swipe to page and pinch to zoom.
class ImageGallery extends StatelessWidget {
  final List<String> urls;
  const ImageGallery(this.urls, {super.key});

  @override
  Widget build(BuildContext context) => GridView.count(
        crossAxisCount: 3,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (var i = 0; i < urls.length; i++)
            GestureDetector(onTap: () => openImages(context, urls, i), child: NetImage(urls[i], radius: 10)),
        ],
      );
}

void openImages(BuildContext context, List<String> urls, [int index = 0]) =>
    Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => _Lightbox(urls, index)));

class _Lightbox extends StatefulWidget {
  final List<String> urls;
  final int index;
  const _Lightbox(this.urls, this.index);
  @override
  State<_Lightbox> createState() => _LightboxState();
}

class _LightboxState extends State<_Lightbox> {
  late int _i = widget.index;
  late final _pages = PageController(initialPage: widget.index);

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: widget.urls.length < 2 ? null : Text('${_i + 1} / ${widget.urls.length}', style: const TextStyle(color: Colors.white, fontSize: 15)),
          leading: IconButton(icon: const Icon(Icons.close), tooltip: tr('Đóng'), onPressed: () => Navigator.pop(context)),
        ),
        body: PageView.builder(
          controller: _pages,
          itemCount: widget.urls.length,
          onPageChanged: (i) => setState(() => _i = i),
          itemBuilder: (_, i) => InteractiveViewer(maxScale: 5, child: Center(child: NetImage(widget.urls[i], fit: BoxFit.contain))),
        ),
      );
}

const _socialLabels = {'facebook': 'Facebook', 'instagram': 'Instagram', 'youtube': 'YouTube', 'spotify': 'Spotify', 'tiktok': 'TikTok'};
const _socialIcons = {
  'facebook': Icons.facebook,
  'instagram': Icons.camera_alt_outlined,
  'youtube': Icons.smart_display_outlined,
  'spotify': Icons.graphic_eq,
  'tiktok': Icons.music_note,
};

class SocialLinks extends StatelessWidget {
  final Map<String, String> links;
  const SocialLinks(this.links, {super.key});
  @override
  Widget build(BuildContext context) => Wrap(spacing: 16, runSpacing: 4, children: [
        for (final e in links.entries)
          if (e.value.isNotEmpty)
            InkWell(
              onTap: () => openUrl(e.value),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(_socialIcons[e.key] ?? Icons.link, size: 18, color: C.brand600),
                  6.w,
                  Text(_socialLabels[e.key] ?? e.key, style: const TextStyle(color: C.brand600, fontWeight: FontWeight.w600, fontSize: 13.5)),
                ]),
              ),
            ),
      ]);
}
