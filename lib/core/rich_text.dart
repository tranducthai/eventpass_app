/// Event texts come in two shapes: HTML from the rich-text editor (sanitized by event-service), and the
/// older markdown subset (`##` headings, `- ` bullets, `**bold**`) still used for terms and organizer bios.
library;

bool isRichHtml(String text) => RegExp(r'^\s*<').hasMatch(text);

String _escape(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');
String _inline(String s) => _escape(s).replaceAllMapped(RegExp(r'\*\*(.+?)\*\*'), (m) => '<strong>${m[1]}</strong>');

String legacyTextToHtml(String text) {
  if (text.trim().isEmpty) return '';
  if (isRichHtml(text)) return text;
  final out = StringBuffer();
  var list = <String>[];
  var para = <String>[];
  void flush() {
    if (list.isNotEmpty) out.write('<ul>${list.map((l) => '<li>${_inline(l)}</li>').join()}</ul>');
    if (para.isNotEmpty) out.write('<p>${para.map(_inline).join('<br>')}</p>');
    list = [];
    para = [];
  }

  for (final raw in text.replaceAll('\r\n', '\n').split('\n')) {
    final line = raw.trimRight();
    final heading = RegExp(r'^(#{1,3})\s+(.*)$').firstMatch(line);
    final bullet = RegExp(r'^\s*[-*]\s+(.*)$').firstMatch(line);
    if (line.trim().isEmpty) {
      flush();
    } else if (heading != null) {
      flush();
      out.write('<h3>${_inline(heading[2]!)}</h3>');
    } else if (bullet != null) {
      if (para.isNotEmpty) flush();
      list.add(bullet[1]!);
    } else {
      if (list.isNotEmpty) flush();
      para.add(line);
    }
  }
  flush();
  return out.toString();
}

/// Visible text only: whether a description has any, and short previews.
String richTextToPlain(String text) {
  final source = isRichHtml(text) ? text.replaceAll(RegExp(r'<[^>]*>'), ' ').replaceAll('&nbsp;', ' ') : text;
  return source.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// A markdown-subset text flattened to one line: headings dropped, list items joined with commas.
String plainPreview(String? text) {
  if (text == null) return '';
  final out = StringBuffer();
  var prevWasItem = false;
  for (final raw in text.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty || RegExp(r'^#{1,6}\s').hasMatch(line)) continue;
    final isItem = RegExp(r'^[-*]\s+').hasMatch(line);
    final content = line.replaceFirst(RegExp(r'^[-*]\s+'), '').replaceAll('**', '').trim();
    if (content.isEmpty) continue;
    if (out.isNotEmpty) out.write(isItem && prevWasItem ? ', ' : ' ');
    out.write(content);
    prevWasItem = isItem;
  }
  return out.toString();
}
