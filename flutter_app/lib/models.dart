import 'dart:convert';

import 'package:flutter/services.dart';

import 'i18n.dart';

int asInt(dynamic v, [int def = 0]) {
  if (v is int) return v;
  if (v is num) return v.round();
  return int.tryParse('${v ?? ''}'.split('.').first) ?? def;
}

List<String> toList(dynamic v) {
  if (v is List) return v.map((e) => '$e').where((e) => e.trim().isNotEmpty).toList();
  if (v is String) return v.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
  return [];
}

class Category {
  final String id, name;
  final bool active; // админ метавонад категорияро пинҳон кунад
  const Category(this.id, this.name, [this.active = true]);
}

class ColorInfo {
  final String name, hex;
  const ColorInfo(this.name, this.hex);
}

/// Каталоги асосӣ (рангҳо, категорияҳо, маҳсулоти намуна) — аз assets/data/catalog.json.
class Catalog {
  static List<Category> categories = [];
  static Map<String, ColorInfo> colors = {};
  static List<Map<String, dynamic>> defaultProducts = [];
  static List<List<String>> sizeTops = [], sizePants = [];
  static List<Map<String, dynamic>> defaultZones = [];
  static Map<String, dynamic> defaultSettings = {};

  static Future<void> load() async {
    final j = jsonDecode(await rootBundle.loadString('assets/data/catalog.json')) as Map<String, dynamic>;
    categories = (j['categories'] as List).map((c) => Category(c['id'] as String, c['name'] as String)).toList();
    colors = (j['colors'] as Map<String, dynamic>)
        .map((k, v) => MapEntry(k, ColorInfo(v['name'] as String, v['hex'] as String)));
    defaultProducts = List<Map<String, dynamic>>.from(j['products'] as List);
    sizeTops = (j['size_tops'] as List).map((r) => List<String>.from(r as List)).toList();
    sizePants = (j['size_pants'] as List).map((r) => List<String>.from(r as List)).toList();
    defaultZones = List<Map<String, dynamic>>.from(j['zones'] as List);
    defaultSettings = Map<String, dynamic>.from(j['settings'] as Map);
  }

  /// Категорияҳо аз сервер (ҷадвали categories). «Ҳама» ҳамеша аввал.
  static void setCategories(List<Map<String, dynamic>> rows) {
    final list = <Category>[];
    for (final r in rows) {
      final id = '${r['id'] ?? ''}'.trim();
      final name = '${r['name'] ?? ''}'.trim();
      if (id.isEmpty || name.isEmpty || id == 'all') continue;
      I18n.register(name, '${r['name_ru'] ?? ''}', '${r['name_en'] ?? ''}');
      list.add(Category(id, name, r['active'] != false));
    }
    if (list.isEmpty) return;
    final all = categories.firstWhere((c) => c.id == 'all', orElse: () => const Category('all', 'Ҳама'));
    categories = [all, ...list];
  }

  /// Категорияи номаълум (мас., админ онро хомӯш кард ва сервер онро намедиҳад) — пинҳон.
  static bool categoryActive(String id) =>
      categories.length <= 1 || categories.firstWhere((c) => c.id == id, orElse: () => Category(id, id, false)).active;

  static String colorName(String c) => tr(colors[c]?.name ?? c);
  static String categoryName(String id) =>
      tr(categories.firstWhere((c) => c.id == id, orElse: () => Category(id, id)).name);
}

class Product {
  final String id, name, category, garment, desc, imageUrl;
  final String videoUrl; // пайванди видео (Instagram, TikTok, YouTube)
  final int price;
  final int? oldPrice;
  final List<String> colors, sizes, tags, images;
  final int sort;

  Product({
    required this.id,
    required this.name,
    required this.category,
    required this.garment,
    required this.price,
    this.oldPrice,
    required this.colors,
    required this.sizes,
    required this.tags,
    required this.desc,
    required this.imageUrl,
    this.videoUrl = '',
    required this.images,
    required this.sort,
  });

  static const _garments = {'tshirt', 'shirt', 'hoodie', 'sweater', 'jacket', 'pants', 'cap'};

  static Product? fromRow(Map<String, dynamic> r) {
    final id = '${r['id'] ?? ''}'.trim();
    final name = '${r['name'] ?? ''}'.trim();
    if (id.isEmpty || name.isEmpty) return null;
    final colors = toList(r['colors']).where(Catalog.colors.containsKey).toList();
    final old = asInt(r['old_price']);
    final desc = '${r['description'] ?? r['desc'] ?? ''}';
    I18n.register(name, '${r['name_ru'] ?? ''}', '${r['name_en'] ?? ''}');
    I18n.register(desc, '${r['description_ru'] ?? r['desc_ru'] ?? ''}', '${r['description_en'] ?? r['desc_en'] ?? ''}');
    return Product(
      id: id,
      name: name,
      category: '${r['category'] ?? ''}'.trim().isEmpty ? 'tshirts' : '${r['category']}'.trim(),
      garment: _garments.contains(r['garment']) ? r['garment'] as String : 'tshirt',
      price: asInt(r['price']).clamp(0, 1 << 30),
      oldPrice: old > 0 ? old : null,
      colors: colors.isEmpty ? ['black'] : colors,
      sizes: toList(r['sizes']).isEmpty ? ['One size'] : toList(r['sizes']),
      tags: toList(r['tags']).where((t) => const {'new', 'hit', 'sale'}.contains(t)).toList(),
      desc: desc,
      imageUrl: '${r['image_url'] ?? ''}'.trim(),
      videoUrl: '${r['video_url'] ?? ''}'.trim(),
      images: toList(r['images']),
      sort: asInt(r['sort'], 100),
    );
  }

  int get discount => (oldPrice == null || oldPrice! <= price) ? 0 : ((oldPrice! - price) * 100 / oldPrice!).round();

  /// Акс: аз сервер ё аз `assets/products/{garment}_{color}.jpg`
  String image([String? color]) {
    if (imageUrl.isNotEmpty) return imageUrl;
    return 'assets/products/${garment}_${color ?? colors.first}.jpg';
  }

  bool get isPants => category == 'pants';
}

class Zone {
  final String name;
  final int fee, freeFrom;
  const Zone(this.name, this.fee, this.freeFrom);

  int deliveryFor(int amount) => freeFrom > 0 && amount >= freeFrom ? 0 : fee;

  static Zone? fromRow(Map<String, dynamic> r) {
    final n = '${r['name'] ?? ''}'.trim();
    if (n.isEmpty || r['active'] == false) return null;
    return Zone(n, asInt(r['fee']), asInt(r['free_from']));
  }
}

class CartItem {
  final String pid, color, size;
  int qty;
  CartItem(this.pid, this.color, this.size, this.qty);

  Map<String, dynamic> toJson() => {'pid': pid, 'color': color, 'size': size, 'qty': qty};
  static CartItem? fromJson(dynamic j) {
    if (j is! Map) return null;
    return CartItem('${j['pid']}', '${j['color']}', '${j['size']}', asInt(j['qty'], 1));
  }

  bool same(String p, String c, String s) => pid == p && color == c && size == s;
}

/// Ҳолатҳои фармоиш: рамзи сервер → номи тоҷикӣ.
const statusLabels = {
  'new': 'Қабул шуд',
  'confirmed': 'Тасдиқ шуд',
  'processing': 'Омода мешавад',
  'packed': 'Бастабандӣ шуд',
  'shipped': 'Дар роҳ',
  'delivered': 'Расонида шуд',
  'cancelled': 'Бекор шуд',
  'returned': 'Баргардонида шуд',
};
const customerSteps = ['new', 'confirmed', 'shipped', 'delivered'];
int stepIndex(String code) =>
    const {'new': 0, 'confirmed': 1, 'processing': 1, 'packed': 1, 'shipped': 2, 'delivered': 3}[code] ?? 0;

class Order {
  final int id;
  final String number, status, createdAt, paymentStatus;
  final Map<String, dynamic> customer;
  final List<Map<String, dynamic>> items;
  final int subtotal, discount, delivery, total;
  final String promo;
  Map<String, String> steps = {};

  Order.fromRow(Map<String, dynamic> r)
      : id = asInt(r['id']),
        number = '${r['number'] ?? ''}',
        status = '${r['status'] ?? 'new'}',
        createdAt = '${r['created_at'] ?? ''}',
        paymentStatus = '${r['payment_status'] ?? 'unpaid'}',
        customer = Map<String, dynamic>.from((r['customer'] as Map?) ?? {}),
        items = ((r['items'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList(),
        subtotal = asInt(r['subtotal']),
        discount = asInt(r['discount']),
        delivery = asInt(r['delivery']),
        total = asInt(r['total']),
        promo = '${r['promo'] ?? ''}';

  String get statusLabel => statusLabels[status] ?? status;
  bool get stopped => status == 'cancelled' || status == 'returned';
  int get count => items.fold(0, (s, i) => s + asInt(i['qty']));
}

String fmtDate(String iso, {bool time = true}) {
  final d = DateTime.tryParse(iso)?.toLocal();
  if (d == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  final date = '${two(d.day)}.${two(d.month)}.${d.year}';
  return time ? '$date ${two(d.hour)}:${two(d.minute)}' : date;
}
