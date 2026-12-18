import 'dart:convert';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';

/// Buyers' pages in Vietnamese (default), English, Chinese, Japanese or Korean, from the same files as
/// the web (assets/i18n, copied from apps/web/src/i18n). The Vietnamese text itself is the key; a missing
/// zh/ja/ko text falls back to English, then to the Vietnamese. The organizer console stays Vietnamese.
final i18n = I18n();

const languages = {'vi': 'Tiếng Việt', 'en': 'English', 'zh': '中文', 'ja': '日本語', 'ko': '한국어'};
const _locales = {'vi': 'vi_VN', 'en': 'en_US', 'zh': 'zh_CN', 'ja': 'ja_JP', 'ko': 'ko_KR'};

class I18n extends ChangeNotifier {
  static const _key = 'eventpass.lang';
  String _chosen = 'vi';
  Map<String, String> _table = {};
  Map<String, String> _english = {};

  String get chosen => _chosen;
  String get lang => auth.isOrganizer ? 'vi' : _chosen;
  String get locale => _locales[lang]!;

  Future<void> load() async {
    for (final l in _locales.values) {
      await initializeDateFormatting(l);
    }
    final saved = (await SharedPreferences.getInstance()).getString(_key);
    final device = PlatformDispatcher.instance.locale.languageCode;
    await _read(languages.containsKey(saved) ? saved! : (languages.containsKey(device) ? device : 'en'));
  }

  Future<void> choose(String lang) async {
    if (lang == _chosen) return;
    await _read(lang);
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString(_key, lang);
  }

  Future<void> _read(String lang) async {
    if (lang != 'vi') {
      if (_english.isEmpty) _english = await _file('en');
      _table = lang == 'en' ? _english : await _file(lang);
    }
    _chosen = lang;
  }

  static Future<Map<String, String>> _file(String lang) async {
    final raw = jsonDecode(await rootBundle.loadString('assets/i18n/$lang.json')) as Map<String, dynamic>;
    // Texts only the app has.
    final own = jsonDecode(await rootBundle.loadString('assets/i18n/app.json')) as Map<String, dynamic>;
    return {
      for (final e in raw.entries) e.key: '${e.value}',
      for (final e in own.entries) e.key: '${(e.value as Map)[lang] ?? ''}',
    };
  }

  String translate(String key, Map<String, Object?> args) {
    var text = key;
    if (lang != 'vi') {
      final own = _table[key];
      final en = _english[key];
      text = own != null && own.isNotEmpty ? own : (en != null && en.isNotEmpty ? en : key);
    }
    if (args.isEmpty) return text;
    return text.replaceAllMapped(RegExp(r'\{\{\s*(\w+)\s*\}\}'), (m) => '${args[m[1]] ?? ''}');
  }
}

String tr(String key, [Map<String, Object?> args = const {}]) => i18n.translate(key, args);
