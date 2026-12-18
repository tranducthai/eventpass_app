import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'format.dart';

/// The phone's version of a browser download: the system sheet to save the file or send it on.
Future<void> shareBytes(BuildContext context, Uint8List bytes, String fileName) async {
  // iPads anchor the sheet to what was tapped.
  final box = context.findRenderObject();
  final origin = box is RenderBox && box.hasSize ? box.localToGlobal(Offset.zero) & box.size : null;
  final file = File('${(await getTemporaryDirectory()).path}/$fileName');
  await file.writeAsBytes(bytes, flush: true);
  await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], sharePositionOrigin: origin));
}

String _cell(Object? v) {
  final s = v == null ? '' : '$v';
  return RegExp(r'[",\n\r]').hasMatch(s) ? '"${s.replaceAll('"', '""')}"' : s;
}

String csvDate(DateTime? d) => d == null ? '' : '${hhmm(d)} ${ymdLabel(ymd(d))}';

/// `<name>-<yyyy-MM-dd>.csv`, starting with a BOM so Excel reads the Vietnamese text as UTF-8.
Future<void> shareCsv(BuildContext context, String name, List<String> header, List<List<Object?>> rows) {
  final text = [header, ...rows].map((r) => r.map(_cell).join(',')).join('\r\n');
  return shareBytes(context, Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(text)]), '$name-${ymd(DateTime.now())}.csv');
}
