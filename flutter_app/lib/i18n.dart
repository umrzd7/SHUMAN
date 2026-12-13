import 'dart:convert';

import 'package:flutter/services.dart';

/// Се забон: тоҷикӣ (асосӣ, матнҳои код), русӣ ва англисӣ — ҳамон луғати барномаи Python
/// (assets/data/i18n.json аз tools/export_flutter_data.py).
class I18n {
  static String lang = 'tg';
  static Map<String, List<String>> _tr = {};
  static final List<(RegExp, List<String>)> _patterns = [];
  static final Map<String, String> _cache = {};
  static final RegExp _count = RegExp(r'^(.*\S)\s*\((\d+)\)$', dotAll: true);
  static final RegExp _cyr = RegExp('[А-Яа-яӮӯҚқҲҳҶҷҒғӢӣЁё]');

  static const langs = [('tg', 'Тоҷикӣ', 'TJ'), ('ru', 'Русский', 'RU'), ('en', 'English', 'EN')];

  static Future<void> load() async {
    final raw = jsonDecode(await rootBundle.loadString('assets/data/i18n.json')) as Map<String, dynamic>;
    _tr = (raw['tr'] as Map<String, dynamic>).map((k, v) => MapEntry(k, List<String>.from(v as List)));
    final tpl = (raw['templates'] as Map<String, dynamic>).map((k, v) => MapEntry(k, List<String>.from(v as List)));
    final entries = tpl.entries.toList()..sort((a, b) => b.key.length.compareTo(a.key.length));
    for (final e in entries) {
      final parts = e.key.split('{}').map(RegExp.escape).join('(.+?)');
      _patterns.add((RegExp('^$parts\$', dotAll: true), e.value));
    }
  }

  static void setLang(String code) {
    lang = const ['tg', 'ru', 'en'].contains(code) ? code : 'tg';
    _cache.clear();
  }

  /// Тарҷумаи матни тоҷикӣ ба забони ҷорӣ (агар набошад — худи матн).
  static String t(String text) {
    if (lang == 'tg' || text.isEmpty || !_cyr.hasMatch(text)) return text;
    return _cache.putIfAbsent(text, () => _translate(text));
  }

  static String _translate(String text) {
    final i = lang == 'ru' ? 0 : 1;
    final row = _tr[text];
    if (row != null) return row[i];
    final s = text.trim();
    if (s != text && _tr[s] != null) return text.replaceFirst(s, _tr[s]![i]);
    if (text == text.toUpperCase()) {
      for (final e in _tr.entries) {
        if (e.key.toUpperCase() == text) return e.value[i].toUpperCase();
      }
    }
    for (final (rx, dst) in _patterns) {
      final m = rx.firstMatch(text);
      if (m != null) {
        var out = dst[i];
        for (var g = 1; g <= m.groupCount; g++) {
          out = out.replaceFirst('{}', t(m.group(g) ?? ''));
        }
        return out;
      }
    }
    final m = _count.firstMatch(text);
    if (m != null) {
      final head = t(m.group(1)!);
      if (head != m.group(1)) return '$head (${m.group(2)})';
    }
    if (text.contains(' · ')) return text.split(' · ').map(t).join(' · ');
    if (text.contains('\n')) return text.split('\n').map(t).join('\n');
    return text;
  }

  /// Тарҷумаи маҳсулот аз база (name_ru, name_en …).
  static void register(String src, String ru, String en) {
    if (src.trim().isEmpty || (ru.trim().isEmpty && en.trim().isEmpty)) return;
    final old = _tr[src] ?? [src, src];
    _tr[src] = [ru.trim().isEmpty ? old[0] : ru.trim(), en.trim().isEmpty ? old[1] : en.trim()];
    _cache.clear();
  }
}

/// Кӯтоҳ: tr('Сабад')
String tr(String s) => I18n.t(s);
