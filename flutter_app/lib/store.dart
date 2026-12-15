import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Brightness, PlatformDispatcher;

import 'package:flutter/foundation.dart' hide Category;
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import 'config.dart';
import 'i18n.dart';
import 'models.dart';
import 'notify.dart';
import 'theme.dart';

SupabaseClient get db => Supabase.instance.client;

/// Хатое, ки ба мизоҷ нишон дода мешавад.
class UserError implements Exception {
  final String message;
  UserError(this.message);
  @override
  String toString() => message;
}

/// Ҳолати барнома: каталог, сабад, дӯстдошта, профил, фармоишҳо. Ҳама дар як ҷо.
class Store extends ChangeNotifier {
  late SharedPreferences _prefs;
  final _secure = const FlutterSecureStorage(aOptions: AndroidOptions(encryptedSharedPreferences: true));

  List<Product> products = [];
  Map<String, Product> byId = {};
  List<Zone> zones = [];
  Map<String, dynamic> settings = {};
  List<Map<String, dynamic>> banners = [];
  final Map<String, Map<String, int>> _stock = {};

  /// Ҳамагӣ чанд дона аз ҳар маҳсулот дар анбор (барои «Тамом шуд» дар кортҳо).
  Map<String, int> stockTotal = {};

  /// Аввалин боркунӣ аз сервер анҷом ёфт / нашуд (барои скелет ва «интернет нест»).
  bool synced = false;
  bool syncFailed = false;

  /// Маҳсулот пурра тамом шуд (агар маълумоти анбор ҳаст).
  bool soldOut(String pid) => stockTotal.isNotEmpty && (stockTotal[pid] ?? 0) <= 0;

  List<CartItem> cart = [];
  List<String> favs = [];
  String promo = '';
  int promoAmount = 0;
  int promoSubtotal = -1;
  Map<String, String> profile = {'name': '', 'phone': '', 'city': '', 'address': ''};
  List<Order> orders = [];
  String role = '';
  int unread = 0;
  bool loadingOrders = false;

  // навигатсия байни табҳо (Асосӣ, Каталог, Сабад, Дӯстдошта, Профил) ва филтри каталог
  final tab = ValueNotifier<int>(0);
  String catCategory = 'all';
  String catTag = '';
  String catQuery = '';

  /// Мавзӯъ: dark | light | system. [onTheme] — main.dart тамоми барномаро аз нав мекашад.
  String themeMode = 'dark';
  void Function()? onTheme;

  void applyTheme() {
    final sysLight = PlatformDispatcher.instance.platformBrightness == Brightness.light;
    C.apply(light: themeMode == 'light' || (themeMode == 'system' && sysLight));
  }

  Future<void> setThemeMode(String m) async {
    if (!themeNames.containsKey(m)) return;
    themeMode = m;
    await _prefs.setString('theme', m);
    applyTheme();
    onTheme?.call();
    notifyListeners();
  }

  /// Ҷустуҷӯҳои охирин (то 8) ва дархости «майдони ҷустуҷӯро кушо» аз саҳифаи асосӣ.
  List<String> recentSearches = [];
  final searchFocus = ValueNotifier<int>(0);

  void addRecentSearch(String q) {
    q = q.trim();
    if (q.length < 2) return;
    recentSearches = [q, ...recentSearches.where((x) => x.toLowerCase() != q.toLowerCase())].take(8).toList();
    _prefs.setString('search.recent', jsonEncode(recentSearches));
    notifyListeners();
  }

  void clearRecentSearches() {
    recentSearches = [];
    _prefs.remove('search.recent');
    notifyListeners();
  }

  void openSearch() {
    catCategory = 'all';
    catTag = '';
    goTab(1);
    searchFocus.value++;
    notifyListeners();
  }

  void goTab(int i) {
    if (tab.value != i) HapticFeedback.selectionClick();
    tab.value = i;
  }

  void openCategory(String id, [String tag = '']) {
    catCategory = id;
    catTag = tag;
    catQuery = '';
    tab.value = 1;
    notifyListeners();
  }
  StreamSubscription<AuthState>? _authSub;
  RealtimeChannel? _ordersChannel;
  RealtimeChannel? _chatChannel;

  /// Экрани чат кушода аст — хабари «паёми нав» лозим нест.
  bool chatOpen = false;

  /// Паёми умумӣ (масалан «Фармоиш № 12 · Дар роҳ») — main.dart онро ҳамчун SnackBar нишон медиҳад.
  void Function(String message)? notice;
  String _ordersSig = '';

  User? get user => db.auth.currentUser;
  bool get loggedIn => user != null;
  bool get verified => user?.emailConfirmedAt != null;
  String get email => user?.email ?? '';
  String get displayName {
    final m = user?.userMetadata ?? {};
    return (profile['name'] ?? '').isNotEmpty
        ? profile['name']!
        : '${m['name'] ?? m['full_name'] ?? ''}'.trim();
  }

  // ------------------------------------------------------------------ оғоз
  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    I18n.setLang(_prefs.getString('lang') ?? 'tg');
    themeMode = _prefs.getString('theme') ?? 'dark';
    if (!themeNames.containsKey(themeMode)) themeMode = 'dark';
    applyTheme();
    final cats = _cachedList('cache.categories');
    if (cats != null) Catalog.setCategories(cats);
    stockTotal = _cachedMap('cache.stock')?.map((k, v) => MapEntry(k, asInt(v))) ?? {};
    _applyProducts(_cachedList('cache.products') ?? const []); // маҳсулоти намуна нишон дода намешавад
    _applyZones(_cachedList('cache.zones') ?? Catalog.defaultZones);
    settings = {...Catalog.defaultSettings, ...?_cachedMap('cache.settings')};
    banners = _cachedList('cache.banners') ?? [];
    cart = ((jsonDecode(_prefs.getString('cart') ?? '[]') as List).map(CartItem.fromJson).whereType<CartItem>())
        .where((i) => byId.containsKey(i.pid))
        .toList();
    for (final i in cart) {
      i.qty = i.qty.clamp(1, AppConfig.maxQty);
    }
    favs = List<String>.from(jsonDecode(_prefs.getString('favs') ?? '[]') as List);
    try {
      recentSearches = List<String>.from(jsonDecode(_prefs.getString('search.recent') ?? '[]') as List);
    } catch (_) {}
    promo = _prefs.getString('promo') ?? '';
    try {
      final p = await _secure.read(key: 'shuman.profile');
      if (p != null) profile = Map<String, String>.from((jsonDecode(p) as Map).map((k, v) => MapEntry('$k', '$v')));
    } catch (_) {}
    if ((profile['city'] ?? '').isEmpty && zones.isNotEmpty) profile['city'] = zones.first.name;
    _authSub = db.auth.onAuthStateChange.listen((s) {
      if (s.event == AuthChangeEvent.signedIn) {
        unawaited(_afterLogin());
      } else if (s.event == AuthChangeEvent.signedOut) {
        _clearPrivate();
      }
      notifyListeners();
    });
    if (loggedIn) unawaited(_afterLogin());
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _stopRealtime();
    super.dispose();
  }

  List<Map<String, dynamic>>? _cachedList(String k) {
    final s = _prefs.getString(k);
    if (s == null) return null;
    try {
      return List<Map<String, dynamic>>.from((jsonDecode(s) as List).map((e) => Map<String, dynamic>.from(e as Map)));
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic>? _cachedMap(String k) {
    final s = _prefs.getString(k);
    if (s == null) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(s) as Map);
    } catch (_) {
      return null;
    }
  }

  /// Сервер — манбаи ҳақиқат: агар маҳсулот нест карда шуда бошад, аз барнома ҳам нест мешавад.
  /// Маҳсулоти категорияи хомӯшкарда ба мизоҷ нишон дода намешавад.
  void _applyProducts(List<Map<String, dynamic>> rows) {
    final list = rows
        .map(Product.fromRow)
        .whereType<Product>()
        .where((p) => Catalog.categoryActive(p.category))
        .toList()
      ..sort((a, b) => a.sort.compareTo(b.sort));
    // тамомшудаҳо дар охир (тартиби дигар ҳамон мемонад)
    final avail = list.where((p) => !soldOut(p.id)).toList();
    products = [...avail, ...list.where((p) => soldOut(p.id))];
    byId = {for (final p in list) p.id: p};
  }

  void _applyZones(List<Map<String, dynamic>> rows) {
    final z = rows.map(Zone.fromRow).whereType<Zone>().toList();
    if (z.isNotEmpty) zones = z;
  }

  /// Маълумоти витринаро аз сервер мегирад (дар замина).
  Future<void> sync() async {
    try {
      final results = await Future.wait<List<Map<String, dynamic>>>([
        db.from('settings').select('key,value'),
        db.from('products').select().eq('active', true).order('sort').order('name'),
        db.from('delivery_zones').select('name,fee,free_from,active,sort').eq('active', true).order('sort'),
        db
            .from('banners')
            .select()
            .eq('status', 'published')
            .eq('active', true)
            .order('priority')
            .order('created_at', ascending: false)
            .limit(20),
        db.from('categories').select('id,name,name_ru,name_en,active,sort').order('sort'),
        db.from('product_variants').select('product_id,stock').limit(5000),
      ]);
      final totals = <String, int>{};
      for (final r in results[5]) {
        final id = '${r['product_id']}';
        totals[id] = (totals[id] ?? 0) + asInt(r['stock']).clamp(0, 1 << 20);
      }
      stockTotal = totals;
      await _prefs.setString('cache.stock', jsonEncode(totals));
      if (results[4].isNotEmpty) {
        Catalog.setCategories(results[4]);
        await _prefs.setString('cache.categories', jsonEncode(results[4]));
      }
      final s = {for (final r in results[0]) '${r['key']}': r['value']};
      settings = {...Catalog.defaultSettings, ...s};
      await _prefs.setString('cache.settings', jsonEncode(settings));
      _applyProducts(results[1]);
      await _prefs.setString('cache.products', jsonEncode(results[1]));
      if (results[2].isNotEmpty) {
        _applyZones(results[2]);
        await _prefs.setString('cache.zones', jsonEncode(results[2]));
      }
      synced = true;
      syncFailed = false;
      final now = DateTime.now().toUtc();
      banners = results[3].where((b) {
        final st = DateTime.tryParse('${b['starts_at'] ?? ''}');
        final en = DateTime.tryParse('${b['ends_at'] ?? ''}');
        return (st == null || !st.isAfter(now)) && (en == null || en.isAfter(now));
      }).toList();
      await _prefs.setString('cache.banners', jsonEncode(banners));
      final nCart = cart.length, nFavs = favs.length;
      cart.removeWhere((i) => !byId.containsKey(i.pid));
      favs.removeWhere((id) => !byId.containsKey(id));
      if (cart.length != nCart) await _prefs.setString('cart', jsonEncode(cart.map((e) => e.toJson()).toList()));
      if (favs.length != nFavs) await _prefs.setString('favs', jsonEncode(favs));
      notifyListeners();
    } catch (e) {
      debugPrint('sync: $e');
      syncFailed = true;
      notifyListeners();
    }
  }

  /// Категорияҳое, ки ба мизоҷ нишон дода мешаванд: фаъол ва ақаллан бо як маҳсулот.
  List<Category> get shopCategories => Catalog.categories
      .where((c) => c.id != 'all' && c.active && products.any((p) => p.category == c.id))
      .toList();

  String setting(String k) => '${settings[k] ?? ''}'.trim();

  /// Тамос нишон дода шавад? (холӣ набошад ва админ онро пинҳон накарда бошад)
  bool showContact(String k) {
    final on = settings['${k}_enabled'];
    return setting(k).isNotEmpty && on != false && on != 'false';
  }

  // ------------------------------------------------------------------ забон
  Future<void> setLang(String code) async {
    I18n.setLang(code);
    await _prefs.setString('lang', I18n.lang);
    if (loggedIn) {
      unawaited(db.from('profiles').update({'language': I18n.lang}).eq('id', user!.id).then((_) {}, onError: (_) {}));
    }
    notifyListeners();
  }

  // ------------------------------------------------------------------ дӯстдошта
  bool isFav(String id) => favs.contains(id);
  bool toggleFav(String id) {
    HapticFeedback.selectionClick();
    if (!favs.remove(id)) favs.insert(0, id);
    _prefs.setString('favs', jsonEncode(favs));
    notifyListeners();
    return favs.contains(id);
  }

  // ------------------------------------------------------------------ анбор
  Map<String, int>? stockOf(String pid) => _stock[pid];
  Future<void> loadStock(String pid) async {
    try {
      final rows = await db.from('product_variants').select('color,size,stock').eq('product_id', pid);
      _stock[pid] = {for (final r in rows) '${r['color']}|${r['size']}': asInt(r['stock'])};
      if (stockTotal.isNotEmpty) {
        stockTotal = {...stockTotal, pid: _stock[pid]!.values.fold(0, (a, b) => a + b.clamp(0, 1 << 20))};
      }
      notifyListeners();
    } catch (_) {}
  }

  // ------------------------------------------------------------------ сабад
  int get cartCount => cart.fold(0, (s, i) => s + i.qty);
  int get subtotal => cart.fold(0, (s, i) => s + (byId[i.pid]?.price ?? 0) * i.qty);
  int qtyInCart(String p, String c, String s) =>
      cart.firstWhere((i) => i.same(p, c, s), orElse: () => CartItem(p, c, s, 0)).qty;

  /// Ҳадди аксар 5 дона барои як вариант. Миқдори иловашударо бармегардонад.
  int addToCart(String pid, String color, String size, int qty) {
    final existing = cart.where((i) => i.same(pid, color, size)).toList();
    int added;
    if (existing.isNotEmpty) {
      final it = existing.first;
      added = (it.qty + qty).clamp(0, AppConfig.maxQty) - it.qty;
      it.qty += added;
    } else {
      added = qty.clamp(0, AppConfig.maxQty);
      if (added > 0) cart.add(CartItem(pid, color, size, added));
    }
    if (added > 0) HapticFeedback.lightImpact();
    _saveCart();
    return added;
  }

  void setQty(CartItem item, int q) {
    if (q <= 0) {
      cart.remove(item);
    } else {
      item.qty = q.clamp(1, AppConfig.maxQty);
    }
    _saveCart();
  }

  void clearCart() {
    cart = [];
    promo = '';
    promoAmount = 0;
    promoSubtotal = -1;
    _prefs.remove('promo');
    _saveCart();
  }

  void _saveCart() {
    _prefs.setString('cart', jsonEncode(cart.map((e) => e.toJson()).toList()));
    notifyListeners();
  }

  // ------------------------------------------------------------------ тахфиф ва расонидан
  bool get promoStale => promo.isNotEmpty && promoSubtotal != subtotal;
  int get discount => promo.isEmpty || promoStale ? 0 : promoAmount.clamp(0, subtotal);

  /// Тахфифро танҳо сервер ҳисоб мекунад.
  Future<int> checkPromo(String code) async {
    code = code.trim().toUpperCase();
    if (code.isEmpty) {
      promo = '';
      promoAmount = 0;
      await _prefs.remove('promo');
      notifyListeners();
      return 0;
    }
    if (!loggedIn) throw UserError(tr('Барои рамзи тахфиф аввал ворид шавед.'));
    try {
      final r = await db.rpc('check_promo', params: {'p_code': code, 'p_subtotal': subtotal});
      promo = code;
      promoAmount = asInt(r);
      promoSubtotal = subtotal;
      await _prefs.setString('promo', promo);
      notifyListeners();
      return promoAmount;
    } on PostgrestException catch (e) {
      // рамзи нодуруст тоза мешавад — вагарна сабад онро беохир аз нав месанҷад
      promo = '';
      promoAmount = 0;
      promoSubtotal = -1;
      await _prefs.remove('promo');
      notifyListeners();
      throw UserError(_promoError(e.message));
    } catch (e) {
      if (e is UserError) rethrow;
      throw UserError(tr('Рамзро санҷидан нашуд. Боз кӯшиш кунед.'));
    }
  }

  String _promoError(String msg) {
    if (msg.startsWith('promo_min_total')) {
      return tr('Барои ин рамз маблағи фармоиш бояд аз {} смн зиёд бошад.')
          .replaceFirst('{}', msg.split(':').last.trim());
    }
    if (msg.startsWith('promo_invalid')) return tr('Ин рамз эътибор надорад ё мӯҳлаташ гузашт.');
    return tr('Рамзро санҷидан нашуд. Боз кӯшиш кунед.');
  }

  Zone? zoneFor(String city) {
    for (final z in zones) {
      if (z.name == city) return z;
    }
    return zones.isEmpty ? null : zones.first;
  }

  int deliveryFor(String city) => cart.isEmpty ? 0 : (zoneFor(city)?.deliveryFor(subtotal - discount) ?? 0);
  int totalFor(String city) => (subtotal - discount + deliveryFor(city)).clamp(0, 1 << 30);

  // ------------------------------------------------------------------ фармоиш
  String? _orderToken;
  String? _orderSig;

  Future<Map<String, dynamic>> placeOrder(Map<String, String> customer) async {
    if (!loggedIn) throw UserError(tr('Барои фармоиш аввал ворид шавед.'));
    if (promoStale) await checkPromo(promo);
    final sig = jsonEncode([customer, cart.map((e) => e.toJson()).toList(), promo]);
    if (sig != _orderSig) {
      _orderSig = sig;
      _orderToken = const Uuid().v4(); // ҳамон калид ҳангоми такрор — фармоиши дукарата намешавад
    }
    try {
      final r = await db.rpc('create_order', params: {
        'p_token': _orderToken,
        'p_items': cart.map((i) => {'product_id': i.pid, 'color': i.color, 'size': i.size, 'qty': i.qty}).toList(),
        'p_customer': {...customer, 'payment': 'cash'},
        'p_promo': promo,
      });
      final res = Map<String, dynamic>.from(r as Map);
      profile = {
        'name': customer['name'] ?? '',
        'phone': customer['phone'] ?? '',
        'city': customer['city'] ?? '',
        'address': customer['address'] ?? '',
      };
      await _saveProfileLocal();
      unawaited(pushProfile());
      clearCart();
      _orderSig = null;
      unawaited(loadOrders());
      return res;
    } on PostgrestException catch (e) {
      throw UserError(orderError(e.message));
    } catch (e) {
      if (e is UserError) rethrow;
      throw UserError(tr('Интернет нест. Пайвастро санҷед ва боз кӯшиш кунед — сабади шумо нигоҳ дошта шуд.'));
    }
  }

  static const _orderErrors = {
    'out_of_stock': 'Баъзе андозаҳо ё рангҳо дигар дар анбор нестанд. Сабадро санҷед.',
    'product_unavailable': 'Баъзе маҳсулот дигар фурӯхта намешавад. Онро аз сабад хориҷ кунед.',
    'invalid_name': 'Номро дуруст нависед.',
    'invalid_phone': 'Рақами телефонро дуруст нависед.',
    'invalid_address': 'Суроғаро пурра нависед.',
    'invalid_city': 'Шаҳрро интихоб кунед.',
    'invalid_qty': 'Миқдори маҳсулот нодуруст аст.',
    'invalid_items': 'Сабад холӣ аст.',
    'promo_invalid': 'Рамзи тахфиф эътибор надорад.',
    'too_many_orders': 'Фармоиш зиёд шуд. Каме дертар кӯшиш кунед ё ба мо занг занед.',
    'too_many_open_orders': 'Шумо 3 фармоиши пардохтнашуда доред. Пас аз гирифтани онҳо фармоиши нав диҳед.',
    'login_required': 'Барои фармоиш аввал ворид шавед.',
    'email_not_verified': 'Аввал почтаи худро тасдиқ кунед (мактубро дар почта бинед).',
  };

  String orderError(String msg) {
    if (msg.startsWith('out_of_stock:')) {
      return tr('Дар анбор кофӣ нест: {}. Миқдорро кам кунед ё онро хориҷ кунед.')
          .replaceFirst('{}', msg.split(':').skip(1).join(':').trim());
    }
    if (msg.startsWith('promo_min_total')) return _promoError(msg);
    for (final e in _orderErrors.entries) {
      if (msg.startsWith(e.key)) return tr(e.value);
    }
    return tr('Фармоиш фиристода нашуд. Боз кӯшиш кунед.');
  }

  /// [silent] — бе нишони боркунӣ; экран танҳо агар чизе иваз шуда бошад, нав мешавад.
  Future<void> loadOrders({bool silent = false}) async {
    if (!loggedIn) return;
    if (!silent) {
      loadingOrders = true;
      notifyListeners();
    }
    var changed = !silent;
    try {
      final rows = await db
          .from('orders')
          .select()
          .eq('user_id', user!.id)
          .order('created_at', ascending: false)
          .limit(100);
      final list = rows.map(Order.fromRow).toList();
      try {
        final tl = await db.rpc('order_timeline', params: {'p_tokens': <String>[]}) as List;
        for (final r in tl) {
          final o = list.where((x) => x.number == r['number']);
          if (o.isNotEmpty) o.first.steps['${r['to_status'] ?? 'new'}'] = fmtDate('${r['at']}');
        }
      } catch (_) {}
      final sig = jsonEncode(list.map((o) => [o.number, o.status, o.paymentStatus, o.steps]).toList());
      if (sig != _ordersSig && orders.isNotEmpty && notice != null) {
        // мизоҷ дар ҳар ҷои барнома бошад — хабар мегирад, ки ҳолати фармоиш иваз шуд
        final old = {for (final o in orders) o.number: o.status};
        for (final o in list) {
          final was = old[o.number];
          if (was != null && was != o.status) {
            notice!('${tr('Фармоиш')} № ${o.number} · ${tr(statusLabels[o.status] ?? o.status)}');
          }
        }
      }
      if (sig != _ordersSig) {
        _ordersSig = sig;
        orders = list;
        changed = true;
      }
    } catch (_) {
    } finally {
      loadingOrders = false;
      if (changed) notifyListeners();
    }
  }

  // ------------------------------------------------------------------ Realtime: ҳолати фармоиш фавран
  void _startRealtime() {
    _stopRealtime();
    final uid = user?.id;
    if (uid == null) return;
    _ordersChannel = db
        .channel('orders-$uid')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'orders',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'user_id', value: uid),
          callback: (_) => unawaited(loadOrders(silent: true)),
        )
        .subscribe();
    // ҷавоби мағоза дар чат: нишони «нохонда» ва хабар (RLS танҳо паёмҳои суҳбати худи мизоҷро медиҳад)
    _chatChannel = db
        .channel('chat-notify-$uid')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          callback: (p) => unawaited(_onChatInsert(p.newRecord, uid)),
        )
        .subscribe();
  }

  /// Суҳбатҳое, ки мизоҷашон худи корбар аст. Барои кормандон RLS ҳамаи паёмҳоро медиҳад —
  /// бе ин санҷиш админ ба ҳар ҷавоби худ ба мизоҷи дигар «ҷавоби нав» мегирифт.
  final Set<int> _myConvs = {};

  Future<void> _onChatInsert(Map<String, dynamic> m, String uid) async {
    if (m['sender_kind'] != 'staff' || '${m['sender_id'] ?? ''}' == uid) return;
    final conv = asInt(m['conversation_id']);
    if (!_myConvs.contains(conv)) {
      try {
        final rows = await db.from('conversations').select('id').eq('id', conv).eq('customer_id', uid);
        if (rows.isEmpty) return;
        _myConvs.add(conv);
      } catch (_) {
        return;
      }
    }
    unawaited(refreshUnread());
    if (!chatOpen) notice?.call(tr('Ҷавоби нав аз SHUMAN — чатро кушоед'));
  }

  void _stopRealtime() {
    _myConvs.clear();
    for (final c in [_ordersChannel, _chatChannel]) {
      if (c != null) unawaited(db.removeChannel(c).then((_) {}, onError: (_) {}));
    }
    _ordersChannel = null;
    _chatChannel = null;
  }

  // ------------------------------------------------------------------ ҳисоб
  Future<void> _afterLogin() async {
    try {
      final r = await db.rpc('my_role');
      role = r is String ? r : '';
    } catch (_) {
      role = '';
    }
    try {
      final rows = await db.from('profiles').select().eq('id', user!.id);
      if (rows.isNotEmpty) {
        for (final k in ['name', 'phone', 'city', 'address']) {
          final v = '${rows.first[k] ?? ''}';
          if (v.isNotEmpty) profile[k] = v;
        }
        await _saveProfileLocal();
      }
    } catch (_) {}
    unawaited(loadOrders());
    unawaited(refreshUnread());
    _startRealtime();
    // хабар дар телефон, вақте барнома баста аст
    unawaited(PhoneNotify.enable(() async {
      final t = await db.rpc('register_device', params: {'p_platform': 'android'});
      return t == null ? null : '$t';
    }));
    notifyListeners();
  }

  Future<void> _saveProfileLocal() async {
    try {
      await _secure.write(key: 'shuman.profile', value: jsonEncode(profile));
    } catch (_) {}
  }

  /// true — дар сервер нигоҳ дошта шуд.
  Future<bool> pushProfile() async {
    if (!loggedIn) return false;
    try {
      await db.from('profiles').upsert({'id': user!.id, ...profile});
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> saveProfile(Map<String, String> p) async {
    profile = {...profile, ...p};
    await _saveProfileLocal();
    final ok = await pushProfile();
    notifyListeners();
    return ok;
  }

  Future<void> _clearPrivate() async {
    _stopRealtime();
    _ordersSig = '';
    orders = [];
    role = '';
    unread = 0;
    profile = {'name': '', 'phone': '', 'city': zones.isEmpty ? '' : zones.first.name, 'address': ''};
    promo = '';
    promoAmount = 0;
    try {
      await _secure.delete(key: 'shuman.profile');
    } catch (_) {}
    await _prefs.remove('promo');
    notifyListeners();
  }

  /// «Тоза кардани маълумоти дастгоҳ»: сабад, дӯстдошта, рамз, забон ва кеш. Ҳисоб ва фармоишҳо дар сервер мемонанд.
  Future<void> clearDevice() async {
    favs = [];
    recentSearches = [];
    clearCart();
    for (final k in [
      'favs', 'cart', 'promo', 'lang', 'cache.products', 'cache.zones', 'cache.settings', 'cache.banners', 'cache.stock',
      'search.recent'
    ]) {
      await _prefs.remove(k);
    }
    I18n.setLang('tg');
    notifyListeners();
    unawaited(sync());
  }

  /// Баромадан: сабад ва дӯстдошта ҳам тоза мешаванд (дар телефони умумӣ шахси дигар намебинад).
  Future<void> signOut() async {
    await PhoneNotify.disable();
    try {
      await db.auth.signOut();
    } catch (_) {}
    favs = [];
    await _prefs.remove('favs');
    clearCart();
    await _clearPrivate();
  }

  Future<void> refreshUnread() async {
    if (!loggedIn) return;
    try {
      unread = asInt(await db.rpc('my_unread'));
      notifyListeners();
    } catch (_) {}
  }

  // ------------------------------------------------------------------ хатогиҳо
  final Set<String> _reported = {};

  Future<void> report(String place, Object error) async {
    // як хато як бор; на зиёда аз 30 дар як сессия — то журнал пур нашавад
    final key = '$place|${'$error'.split('\n').first}';
    if (_reported.length >= 30 || !_reported.add(key)) return;
    try {
      await db.rpc('log_client_error', params: {
        'p_place': place,
        'p_message': '$error'.substring(0, '$error'.length.clamp(0, 1900)),
        'p_platform': kIsWeb ? 'web' : 'flutter-${defaultTargetPlatform.name}',
        'p_version': AppConfig.version,
      });
    } catch (_) {}
  }
}
