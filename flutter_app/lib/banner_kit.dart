import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

/// Шаблонҳои баннер (ҷашнҳо, фаслҳо, тахфифҳо) ва рангҳои онҳо — аз assets/data/banners.json
/// (ҳамон рӯйхати барномаи Python: src/shop/banners.py).
class BannerKit {
  static Map<String, List<Color>> styles = {};
  static List<(String, String)> groups = [];
  static List<BannerTemplate> templates = [];

  static Future<void> load() async {
    try {
      final j = jsonDecode(await rootBundle.loadString('assets/data/banners.json')) as Map<String, dynamic>;
      styles = (j['styles'] as Map<String, dynamic>)
          .map((k, v) => MapEntry(k, (v as List).map((h) => hexColor('$h')).toList()));
      groups = [for (final g in j['groups'] as List) ('${(g as List)[0]}', '${g[1]}')];
      templates = [for (final t in j['templates'] as List) BannerTemplate.fromJson(Map<String, dynamic>.from(t as Map))];
    } catch (_) {
      // бе шаблонҳо ҳам барнома кор мекунад
    }
  }

  static List<Color> gradient(String? style) => styles[style] ?? const [Color(0xFF231A12), Color(0xFF6E472B)];

  static const _icons = <String, IconData>{
    'AC_UNIT': Icons.ac_unit,
    'CARD_GIFTCARD': Icons.card_giftcard,
    'CELEBRATION': Icons.celebration,
    'CHECKROOM': Icons.checkroom,
    'DIAMOND': Icons.diamond_outlined,
    'FILTER_VINTAGE': Icons.filter_vintage,
    'FLAG': Icons.flag,
    'FLAG_OUTLINED': Icons.flag_outlined,
    'HANDSHAKE': Icons.handshake_outlined,
    'LOCAL_FIRE_DEPARTMENT': Icons.local_fire_department,
    'LOCAL_FLORIST': Icons.local_florist,
    'LOCAL_OFFER': Icons.local_offer,
    'LOCAL_SHIPPING': Icons.local_shipping_outlined,
    'MASKS': Icons.masks_outlined,
    'MENU_BOOK': Icons.menu_book,
    'MILITARY_TECH': Icons.military_tech,
    'MOSQUE': Icons.mosque,
    'NIGHTLIGHT': Icons.nightlight_round,
    'PARK': Icons.park,
    'SCHOOL': Icons.school,
    'SELL': Icons.sell_outlined,
    'SPA': Icons.spa,
    'STARS': Icons.stars,
    'WB_SUNNY': Icons.wb_sunny,
  };

  static IconData icon(String? name) => _icons[name] ?? Icons.campaign_outlined;

  /// Расми баннер: акси худи админ (image_url) ё расми тайёри шаблон (assets/banners/<id>.jpg).
  static String? artFor(Map row) {
    final img = '${row['image_url'] ?? ''}'.trim();
    if (img.startsWith('http')) return img;
    final t = '${row['template'] ?? ''}';
    if (templates.any((x) => x.id == t)) return 'assets/banners/$t.jpg';
    return null;
  }

  static String templateArt(String id) => 'assets/banners/$id.jpg';
  static List<String> get iconNames => _icons.keys.toList();
}

class BannerTemplate {
  final String id, group, style, icon, target;
  final List<List<int>>? window;
  final List<String> tg, ru, en;
  const BannerTemplate(this.id, this.group, this.style, this.icon, this.target, this.window, this.tg, this.ru, this.en);

  factory BannerTemplate.fromJson(Map<String, dynamic> j) => BannerTemplate(
        '${j['id']}',
        '${j['group']}',
        '${j['style']}',
        '${j['icon']}',
        '${j['target']}',
        j['window'] == null ? null : [for (final w in j['window'] as List) List<int>.from(w as List)],
        List<String>.from(j['tg'] as List),
        List<String>.from(j['ru'] as List),
        List<String>.from(j['en'] as List),
      );

  /// Давраи пешниҳодшуда барои соли ҷорӣ ё оянда (агар ин сол гузашта бошад).
  (DateTime, DateTime)? suggestedDates([DateTime? today]) {
    final w = window;
    if (w == null) return null;
    final now = today ?? DateTime.now();
    for (final y in [now.year, now.year + 1]) {
      final start = DateTime(y, w[0][0], w[0][1]);
      final crosses = (w[1][0] < w[0][0]) || (w[1][0] == w[0][0] && w[1][1] < w[0][1]);
      final end = DateTime(crosses ? y + 1 : y, w[1][0], w[1][1], 23, 59);
      if (!end.isBefore(DateTime(now.year, now.month, now.day))) return (start, end);
    }
    return null;
  }

  Map<String, dynamic> toRow({bool publish = true, bool scheduled = false}) {
    final row = <String, dynamic>{
      'kind': 'campaign', 'template': id, 'style': style, 'icon': icon, 'target': target,
      'badge': tg[0], 'title': tg[1], 'subtitle': tg[2], 'cta_label': tg[3],
      'badge_ru': ru[0], 'title_ru': ru[1], 'subtitle_ru': ru[2], 'cta_ru': ru[3],
      'badge_en': en[0], 'title_en': en[1], 'subtitle_en': en[2], 'cta_en': en[3],
      'position': 'home_top', 'priority': 100, 'status': publish ? 'published' : 'draft', 'active': true,
    };
    if (scheduled) {
      final d = suggestedDates();
      if (d != null) {
        row['starts_at'] = d.$1.toUtc().toIso8601String();
        row['ends_at'] = d.$2.toUtc().toIso8601String();
      }
    }
    return row;
  }
}


/// Рангҳои матн дар болои расми баннер (расм ҳамеша торик аст — дар ҳар ду мавзӯъ равшан менависем).
class OnArt {
  static const title = Color(0xFFF7F1E6);
  static const sub = Color(0xFFDCCFBC);
  static const badge = Color(0xFFE9C988);
  static const button = Color(0xFFE2B66A);
  static const onButton = Color(0xFF1A130C);
}

/// Баннер бо расм: расм пурра, тарафи чап нарм торик (матн ҳамеша хонда мешавад).
class BannerCanvas extends StatelessWidget {
  final String art;
  final Widget child;
  final BorderRadius radius;
  const BannerCanvas({super.key, required this.art, required this.child, this.radius = const BorderRadius.all(Radius.circular(14))});

  @override
  Widget build(BuildContext context) {
    final img = art.startsWith('http')
        ? Image.network(art, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF1A140E)))
        : Image.asset(art, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF1A140E)));
    return ClipRRect(
      borderRadius: radius,
      child: Stack(fit: StackFit.expand, children: [
        img,
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              stops: [0, 0.55, 1],
              colors: [Color(0xB0080604), Color(0x55080604), Color(0x00080604)],
            ),
          ),
        ),
        child,
      ]),
    );
  }
}
