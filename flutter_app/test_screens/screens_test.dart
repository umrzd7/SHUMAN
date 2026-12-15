// Аксҳои экранҳо (ҳамаи саҳифаҳои мизоҷ ва панели админ) бо маълумоти намуна — барои санҷиши тарҳ.
// Иҷро: flutter test --update-goldens test_screens/   →  test_screens/goldens/*.png
// Шабака лозим нест: ҳамаи дархостҳои Supabase ба MockClient мераванд.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shuman/admin/admin_banners.dart';
import 'package:shuman/admin/admin_chats.dart';
import 'package:shuman/admin/admin_customers.dart';
import 'package:shuman/admin/admin_delivery.dart';
import 'package:shuman/admin/admin_errors.dart';
import 'package:shuman/admin/admin_home.dart';
import 'package:shuman/admin/admin_orders.dart';
import 'package:shuman/admin/admin_products.dart';
import 'package:shuman/admin/admin_promos.dart';
import 'package:shuman/admin/admin_report.dart';
import 'package:shuman/admin/admin_settings.dart';
import 'package:shuman/admin/admin_staff.dart';
import 'package:shuman/admin/admin_stock.dart';
import 'package:shuman/admin/admin_widgets.dart';
import 'package:shuman/banner_kit.dart';
import 'package:shuman/i18n.dart';
import 'package:shuman/models.dart';
import 'package:shuman/screens/auth.dart';
import 'package:shuman/screens/info.dart';
import 'package:shuman/screens/product.dart';
import 'package:shuman/screens/shell.dart';
import 'package:shuman/screens/splash.dart';
import 'package:shuman/store.dart';
import 'package:shuman/theme.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final _now = DateTime.now().toUtc();
String _ago(int h) => _now.subtract(Duration(hours: h)).toIso8601String();

List<Map<String, dynamic>> _products() => [
      for (var i = 0; i < Catalog.defaultProducts.length; i++)
        {
          ...Catalog.defaultProducts[i],
          'description': Catalog.defaultProducts[i]['desc'] ?? '',
          'image_url': '',
          'images': [],
          'active': i != 3,
          'sort': i * 10,
        },
    ];

Map<String, dynamic> _order(int id, String status, String pay, int h) => {
      'id': id,
      'number': '${1040 + id}',
      'status': status,
      'payment_status': pay,
      'amount_collected': pay == 'paid' ? 620 : 0,
      'paid_at': pay == 'paid' ? _ago(h - 1) : null,
      'created_at': _ago(h),
      'phone': '+992 90 123 45 6$id',
      'city': 'Душанбе',
      'customer': {
        'name': ['Фаррух Назаров', 'Шаҳзод Раҳимов', 'Бахтиёр Каримов'][id % 3],
        'phone': '+992 90 123 45 6$id',
        'city': 'Душанбе',
        'address': 'кӯч. Рӯдакӣ 45, ҳуҷраи 12',
        'comment': id == 1 ? 'Пеш аз омадан занг занед' : '',
      },
      'items': [
        {'name': 'Футболка Essential', 'color': 'black', 'size': 'L', 'qty': 2, 'unit_price': 180, 'line_total': 360},
        {'name': 'Худи Classic', 'color': 'beige', 'size': 'M', 'qty': 1, 'unit_price': 260, 'line_total': 260},
      ],
      'subtotal': 620,
      'discount': id == 1 ? 62 : 0,
      'promo': id == 1 ? 'NAVRUZ10' : '',
      'delivery': 20,
      'total': id == 1 ? 578 : 640,
    };

Object? _data(String path, http.Request r) {
  final q = r.url.queryParameters;
  switch (path) {
    case 'rpc/admin_stats':
      return {
        'orders_total': 42,
        'placed_value': 21480,
        'delivered_value': 16220,
        'customers_new': 12,
        'top_categories': [
          {'category': 'tshirts', 'qty': 61},
          {'category': 'hoodies', 'qty': 27},
          {'category': 'jackets', 'qty': 9},
        ],
        'by_status': {'new': 3, 'confirmed': 4, 'shipped': 5, 'delivered': 28, 'cancelled': 2},
        'collected': 18640,
        'avg_order': 512,
        'customers_total': 87,
        'customers_new': 12,
        'products_active': 16,
        'low_stock': 5,
        'out_of_stock': 2,
        'daily': [
          for (var d = 13; d >= 0; d--)
            {
              'day': _now.subtract(Duration(days: d)).toIso8601String().substring(0, 10),
              'orders': (d * 7) % 5 + 1,
              'value': ((d * 37) % 9 + 2) * 230,
            },
        ],
        'top_products': [
          {'name': 'Футболка Essential', 'qty': 34, 'value': 6120},
          {'name': 'Худи Classic', 'qty': 21, 'value': 5460},
          {'name': 'Куртка Bomber', 'qty': 9, 'value': 4950},
        ],
      };
    case 'rpc/chat_inbox':
      return [
        {
          'id': 1, 'customer_email': 'farrukh@mail.tj', 'customer_name': 'Фаррух', 'status': 'open',
          'last_message_at': _ago(1), 'staff_unread': 2, 'last_body': 'Салом! Андозаи L ҳаст?',
        },
        {
          'id': 2, 'customer_email': 'shahzod@mail.tj', 'customer_name': '', 'status': 'closed',
          'last_message_at': _ago(30), 'staff_unread': 0, 'last_body': 'Ташаккур!',
        },
      ];
    case 'rpc/admin_list_staff':
      return [
        {'user_id': 'o', 'email': 'owner@shuman.tj', 'role': 'owner', 'suspended': false, 'support_access': false,
          'granted_at': _ago(500), 'granted_by_email': null},
        {'user_id': 's', 'email': 'manager@shuman.tj', 'role': 'super_admin', 'suspended': false, 'support_access': false,
          'granted_at': _ago(100), 'granted_by_email': 'owner@shuman.tj'},
        {'user_id': 'w', 'email': 'worker@shuman.tj', 'role': 'marketing', 'suspended': true, 'support_access': true,
          'granted_at': _ago(20), 'granted_by_email': 'owner@shuman.tj'},
      ];
    case 'rpc/admin_list_customers':
      return [
        {'user_id': 'a', 'email': 'farrukh@mail.tj', 'name': 'Фаррух Назаров', 'phone': '+992901234561',
          'created_at': _ago(400), 'orders_count': 5, 'orders_value': 2840, 'last_order': _ago(2)},
        {'user_id': 'b', 'email': 'shahzod@mail.tj', 'name': '', 'phone': '', 'created_at': _ago(90),
          'orders_count': 0, 'orders_value': 0, 'last_order': null},
        {'user_id': 'c', 'email': 'bakhtiyor@gmail.com', 'name': 'Бахтиёр', 'phone': '+992 93 555 11 22',
          'created_at': _ago(30), 'orders_count': 2, 'orders_value': 980, 'last_order': _ago(26)},
      ];
    case 'orders':
      final all = [_order(1, 'new', 'unpaid', 2), _order(2, 'shipped', 'paid', 26), _order(3, 'delivered', 'paid', 80)];
      final id = q['id'];
      if (id != null) return all.firstWhere((o) => 'eq.${o['id']}' == id, orElse: () => all.first);
      return all;
    case 'order_status_history':
      return [
        {'to_status': 'new', 'created_at': _ago(2), 'actor_email': ''},
      ];
    case 'products':
      final all = _products();
      final id = q['id'];
      if (id != null) return all.firstWhere((p) => 'eq.${p['id']}' == id, orElse: () => all.first);
      return all;
    case 'product_variants':
      final out = <Map<String, dynamic>>[];
      var k = 0;
      for (final p in _products().take(8)) {
        for (final c in toList(p['colors'])) {
          for (final z in toList(p['sizes'])) {
            out.add({'product_id': p['id'], 'color': c, 'size': z, 'stock': (k++ * 7) % 9});
          }
        }
      }
      return out;
    case 'discount_codes':
      return [
        {'code': 'NAVRUZ10', 'kind': 'percent', 'value': 10, 'min_total': 300, 'max_uses': 100, 'used': 37,
          'starts_at': null, 'ends_at': _now.add(const Duration(days: 9)).toIso8601String(), 'active': true},
        {'code': 'WELCOME50', 'kind': 'amount', 'value': 50, 'min_total': 0, 'max_uses': null, 'used': 4,
          'starts_at': null, 'ends_at': null, 'active': false},
      ];
    case 'delivery_zones':
      return [
        for (var i = 0; i < Catalog.defaultZones.length; i++)
          {...Catalog.defaultZones[i], 'id': i + 1, 'active': i != 2, 'sort': i * 10},
      ];
    case 'settings':
      return [for (final e in Catalog.defaultSettings.entries) {'key': e.key, 'value': e.value}];
    case 'banners':
      return [
        if (BannerKit.templates.isNotEmpty)
          {...BannerKit.templates.first.toRow(), 'id': 1, 'impressions': 1240, 'clicks': 87, 'created_at': _ago(5)},
        if (BannerKit.templates.length > 5)
          {...BannerKit.templates[5].toRow(publish: false), 'id': 2, 'impressions': 0, 'clicks': 0, 'created_at': _ago(9)},
      ];
    case 'client_errors':
      return [
        {'id': 1, 'place': 'flutter', 'platform': 'flutter-android', 'version': '3.1.0', 'created_at': _ago(3),
          'message': 'RenderFlex overflowed by 12 pixels on the right.'},
        {'id': 2, 'place': 'flutter', 'platform': 'flutter-android', 'version': '3.1.0', 'created_at': _ago(4),
          'message': 'RenderFlex overflowed by 12 pixels on the right.'},
      ];
    case 'messages':
      return [
        {'id': 3, 'sender_kind': 'staff', 'body': 'Салом! Бале, ҳаст. Ранги сиёҳ ё бежевӣ?', 'image_url': '',
          'created_at': _ago(1), 'read_at': _ago(1)},
        {'id': 2, 'sender_kind': 'customer', 'body': 'Салом! Андозаи L ҳаст?', 'image_url': '',
          'created_at': _ago(2), 'read_at': _ago(1)},
      ];
  }
  return <dynamic>[];
}

final _client = MockClient((r) async {
  final path = r.url.path.replaceFirst('/rest/v1/', '');
  final single = (r.headers['Accept'] ?? r.headers['accept'] ?? '').contains('vnd.pgrst.object');
  var body = _data(path, r);
  if (single && body is List) body = body.isEmpty ? <String, dynamic>{} : body.first;
  return http.Response(jsonEncode(body), 200,
      request: r, headers: {'content-type': 'application/json; charset=utf-8', 'content-range': '0-10/*'});
});

Future<void> _loadFonts() async {
  Future<ByteData> asset(String p) => rootBundle.load(p);
  await (FontLoader('Inter')..addFont(asset('assets/fonts/Inter-Regular.otf'))).load();
  await (FontLoader('Cormorant')..addFont(asset('assets/fonts/Cormorant-SemiBold.ttf'))).load();
  final root = Platform.environment['FLUTTER_ROOT'] ?? '';
  final icons = File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final bytes = icons.readAsBytesSync();
    await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  }
}

late Store store;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    adminRealtimeEnabled = false;
    await _loadFonts();
    await I18n.load();
    await Catalog.load();
    await BannerKit.load();
    await Supabase.initialize(
      url: 'https://test.supabase.co',
      anonKey: 'test',
      httpClient: _client,
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
        detectSessionInUri: false,
        autoRefreshToken: false,
      ),
    );
    store = Store();
    await store.init();
    await store.sync();
    store.role = 'owner';
    store.addToCart(store.products[0].id, store.products[0].colors.first, store.products[0].sizes[1], 2);
    store.addToCart(store.products[4].id, store.products[4].colors.first, store.products[4].sizes.first, 1);
    store.toggleFav(store.products[1].id);
    store.toggleFav(store.products[2].id);
  });

  Future<void> shot(WidgetTester t, String name, Widget w,
      {double height = 915, int tab = -1, bool light = false, Future<void> Function(WidgetTester t)? act}) async {
    C.apply(light: light);
    t.view.physicalSize = Size(412 * 2, height * 2);
    t.view.devicePixelRatio = 2;
    if (tab >= 0) store.tab.value = tab;
    await t.pumpWidget(ChangeNotifierProvider.value(
      value: store,
      child: MaterialApp(debugShowCheckedModeBanner: false, theme: appTheme(), home: w),
    ));
    for (var i = 0; i < 5; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
      await t.pump(const Duration(milliseconds: 400));
    }
    if (act != null) await act(t);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
    t.view.resetPhysicalSize();
    C.apply(light: false);
  }

  // ---------------------------------------------------------------- мизоҷ
  testWidgets('01 splash', (t) async {
    t.view.physicalSize = const Size(824, 1830);
    t.view.devicePixelRatio = 2;
    await t.pumpWidget(MaterialApp(theme: appTheme(), home: const SplashGate(child: SizedBox())));
    await t.pump(const Duration(milliseconds: 1400));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/01_splash.png'));
    await t.pump(const Duration(seconds: 3));
    t.view.resetPhysicalSize();
  });
  testWidgets('02 home', (t) => shot(t, '02_home', const Shell(), tab: 0, height: 1800));
  testWidgets('03 catalog', (t) => shot(t, '03_catalog', const Shell(), tab: 1));
  testWidgets('04 cart', (t) => shot(t, '04_cart', const Shell(), tab: 2));
  testWidgets('05 favorites', (t) => shot(t, '05_favorites', const Shell(), tab: 3));
  testWidgets('06 profile', (t) => shot(t, '06_profile', const Shell(), tab: 4, height: 1500));
  testWidgets('07 product', (t) => shot(t, '07_product', ProductScreen(id: store.products[0].id), height: 1600));
  testWidgets('08 login', (t) => shot(t, '08_login', const LoginScreen()));
  testWidgets('09 contacts', (t) => shot(t, '09_contacts', const ContactsScreen()));
  testWidgets('11 search suggestions', (t) => shot(t, '11_search', const Shell(), tab: 1, act: (t) async {
        store.addRecentSearch('худи');
        store.addRecentSearch('куртка сиёҳ');
        await t.tap(find.byType(TextField).first);
        for (var i = 0; i < 4; i++) {
          await t.pump(const Duration(milliseconds: 200));
        }
      }));
  testWidgets('12 search typing', (t) => shot(t, '12_search_typing', const Shell(), tab: 1, act: (t) async {
        await t.tap(find.byType(TextField).first);
        await t.enterText(find.byType(TextField).first, 'фут');
        for (var i = 0; i < 4; i++) {
          await t.pump(const Duration(milliseconds: 200));
        }
      }));
  testWidgets('13 fullscreen photo', (t) => shot(t, '13_fullscreen', ProductScreen(id: store.products[0].id),
      act: (t) async {
        await t.tapAt(const Offset(206, 250));
        for (var i = 0; i < 4; i++) {
          await t.pump(const Duration(milliseconds: 200));
        }
      }));
  testWidgets('14 light home', (t) => shot(t, '14_light_home', const Shell(), tab: 0, height: 1500, light: true));
  testWidgets('15 light catalog', (t) => shot(t, '15_light_catalog', const Shell(), tab: 1, light: true));
  testWidgets('16 light product', (t) => shot(t, '16_light_product', ProductScreen(id: store.products[1].id), height: 1300, light: true));
  testWidgets('17 light profile', (t) => shot(t, '17_light_profile', const Shell(), tab: 4, height: 1500, light: true));
  testWidgets('18 light cart', (t) => shot(t, '18_light_cart', const Shell(), tab: 2, light: true));
  testWidgets('10 product sold out', (t) => shot(t, '10_product_soldout', ProductScreen(id: store.products.last.id)));

  // ---------------------------------------------------------------- админ
  testWidgets('20 admin home', (t) => shot(t, '20_admin_home', const AdminHome(), height: 1900));
  testWidgets('21 admin orders', (t) => shot(t, '21_admin_orders', const AdminOrders()));
  testWidgets('22 admin order', (t) => shot(t, '22_admin_order', const AdminOrderDetails(id: 1), height: 1500));
  testWidgets('23 admin products', (t) => shot(t, '23_admin_products', const AdminProducts()));
  testWidgets('24 admin product edit', (t) => shot(t, '24_admin_product_edit', ProductEditor(id: store.products[0].id), height: 2600));
  testWidgets('25 admin stock', (t) => shot(t, '25_admin_stock', const AdminStock(), height: 1300));
  testWidgets('26 admin chats', (t) => shot(t, '26_admin_chats', const AdminChats()));
  testWidgets('27 admin thread', (t) => shot(t, '27_admin_thread',
      const AdminThread(conv: {'id': 1, 'customer_name': 'Фаррух', 'customer_email': 'farrukh@mail.tj', 'status': 'open'})));
  testWidgets('28 admin customers', (t) => shot(t, '28_admin_customers', const AdminCustomers()));
  testWidgets('29 admin promos', (t) => shot(t, '29_admin_promos', const AdminPromos()));
  testWidgets('30 admin delivery', (t) => shot(t, '30_admin_delivery', const AdminDelivery()));
  testWidgets('31 admin banners', (t) => shot(t, '31_admin_banners', const AdminBanners(), height: 1200));
  testWidgets('32 admin settings', (t) => shot(t, '32_admin_settings', const AdminSettings(), height: 1700));
  testWidgets('33 admin errors', (t) => shot(t, '33_admin_errors', const AdminErrors()));
  testWidgets('39 banner templates', (t) => shot(t, '39_banner_templates', const AdminBanners(), height: 2400, act: (t) async {
        await t.tap(find.byType(FloatingActionButton));
        for (var i = 0; i < 6; i++) {
          await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
          await t.pump(const Duration(milliseconds: 300));
        }
      }));
  testWidgets('37 admin report', (t) => shot(t, '37_admin_report', const AdminReport(), height: 1700));
  testWidgets('38 light admin home', (t) => shot(t, '38_light_admin_home', const AdminHome(), height: 1300, light: true));
  testWidgets('35 admin staff', (t) => shot(t, '35_admin_staff', const AdminStaff(), height: 1300));
  testWidgets('36 worker home', (t) => shot(t, '36_worker_home', const WorkerHome()));
  testWidgets('34 admin promo form', (t) => shot(t, '34_admin_promo_form', const AdminPromos(), act: (t) async {
        await t.tap(find.byType(FloatingActionButton));
        for (var i = 0; i < 4; i++) {
          await t.pump(const Duration(milliseconds: 300));
        }
      }));
}
