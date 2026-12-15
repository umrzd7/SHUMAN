import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'banner_kit.dart';
import 'config.dart';
import 'i18n.dart';
import 'models.dart';
import 'notify.dart';
import 'screens/auth.dart';
import 'screens/cart.dart';
import 'screens/chat.dart';
import 'screens/info.dart';
import 'screens/orders.dart';
import 'screens/product.dart';
import 'screens/shell.dart';
import 'screens/splash.dart';
import 'secure_storage.dart';
import 'store.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Future.wait([I18n.load(), Catalog.load(), BannerKit.load()]);
  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    anonKey: AppConfig.supabaseKey,
    authOptions: FlutterAuthClientOptions(
      authFlowType: AuthFlowType.pkce,
      localStorage: SecureSessionStorage(),
    ),
  );
  await PhoneNotify.init();
  WidgetsBinding.instance.addObserver(NotifyLifecycle());
  final store = Store();
  await store.init(); // мавзӯъро ҳам аз танзимот мегузорад
  _systemBars();
  store.onTheme = _rebuildAll;
  WidgetsBinding.instance.addObserver(_ThemeWatcher(store));
  // ҳамаи хатогиҳо ба журнал: кашидани экран, ҳамчунин корҳои замина ва шабака
  FlutterError.onError = (d) {
    FlutterError.presentError(d);
    unawaited(store.report('flutter', '${d.exceptionAsString()}\n${d.stack ?? ''}'));
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('uncaught: $error');
    unawaited(store.report('async', '$error\n$stack'));
    return true; // барнома кор карданро идома медиҳад
  };
  store.notice = (msg) {
    HapticFeedback.mediumImpact();
    messengerKey.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Row(children: [
          Icon(Icons.notifications_active_outlined, color: C.primary, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(msg)),
        ]),
        duration: const Duration(seconds: 5),
      ));
  };
  runApp(ChangeNotifierProvider.value(value: store, child: const ShumanApp()));
  unawaited(store.sync()); // маълумоти нав аз сервер — дар замина, экран интизор намешавад
}

/// Сатри болои экран ва тугмаҳои поёни Android мувофиқи мавзӯъ.
void _systemBars() {
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: C.light ? Brightness.dark : Brightness.light,
    statusBarBrightness: C.light ? Brightness.light : Brightness.dark,
    systemNavigationBarColor: C.bg,
    systemNavigationBarIconBrightness: C.light ? Brightness.dark : Brightness.light,
  ));
}

/// Мавзӯъ иваз шуд — ҳамаи экранҳо бо рангҳои нав аз нав кашида мешаванд (ҳолат ва саҳифаҳо мемонанд).
void _rebuildAll() {
  _systemBars();
  void visit(Element e) {
    e.markNeedsBuild();
    e.visitChildren(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visit);
}

/// «Мисли телефон»: вақте телефон торик/равшан мешавад.
class _ThemeWatcher with WidgetsBindingObserver {
  final Store store;
  _ThemeWatcher(this.store);

  @override
  void didChangePlatformBrightness() {
    if (store.themeMode != 'system') return;
    store.applyTheme();
    _rebuildAll();
  }
}

/// Барои паёмҳое, ки аз ҳар ҷои барнома меоянд (ҳолати фармоиш ва ғ.).
final messengerKey = GlobalKey<ScaffoldMessengerState>();

class ShumanApp extends StatelessWidget {
  const ShumanApp({super.key});

  @override
  Widget build(BuildContext context) {
    context.select<Store, String>((_) => I18n.lang); // иваз кардани забон → аз нав кашидан
    return MaterialApp(
      scaffoldMessengerKey: messengerKey,
      title: AppConfig.brand,
      debugShowCheckedModeBanner: false,
      theme: appTheme(),
      themeMode: ThemeMode.light, // рангҳо аз C (торик ё равшан) — appTheme() худаш интихоб мекунад
      home: const SplashGate(child: Shell()),
      // ҳарфҳои хеле калони телефон тарҳро намешикананд (то 1.2×)
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(textScaler: mq.textScaler.clamp(minScaleFactor: 0.9, maxScaleFactor: 1.2)),
          child: child!,
        );
      },
      // пайвандҳои беруна (масалан, бозгашт аз Google) — ба саҳифаи асосӣ, на хато
      onUnknownRoute: (s) => PageRouteBuilder(opaque: false, settings: s, pageBuilder: (_, __, ___) => const _CloseSelf()),
      onGenerateRoute: (s) {
        Widget? page;
        switch (s.name) {
          case '/product':
            page = ProductScreen(id: s.arguments as String);
          case '/checkout':
            page = const CheckoutScreen();
          case '/success':
            page = SuccessScreen(number: s.arguments as String);
          case '/orders':
            page = const OrdersScreen();
          case '/login':
            page = LoginScreen(next: s.arguments as String?);
          case '/account':
            page = const AccountScreen();
          case '/chat':
            page = const ChatScreen();
          case '/page':
            page = InfoPage(slug: s.arguments as String);
          case '/contacts':
            page = const ContactsScreen();
        }
        if (page == null) return null;
        return MaterialPageRoute(builder: (_) => page!, settings: s);
      },
    );
  }
}


/// Саҳифаи номаълум (масалан, пайванди бозгашт) — фавран баста мешавад, корбар ҳеҷ чиз намебинад.
class _CloseSelf extends StatefulWidget {
  const _CloseSelf();

  @override
  State<_CloseSelf> createState() => _CloseSelfState();
}

class _CloseSelfState extends State<_CloseSelf> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
