import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'config.dart';

/// Хабар дар телефон, вақте барнома баста аст (танҳо Android).
///
/// Телефон ҳангоми воридшавӣ калиди худро мегирад (register_device). Android ҳар ~15 дақиқа дар замина
/// бо ҳамин калид хабарҳои навро мепурсад (poll_notifications) — бе сессия ва бе Firebase.
/// Калид танҳо хондани хабарҳои ҳамин ҳисобро иҷозат медиҳад; ҳангоми баромадан нест карда мешавад.
class PhoneNotify {
  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static const _task = 'shuman.poll';
  static const _kToken = 'notify.token';
  static const _kLast = 'notify.last';
  static const _kForeground = 'notify.foreground';
  static final _fln = FlutterLocalNotificationsPlugin();
  static bool _pluginReady = false;

  static Future<void> init() async {
    if (!supported) return;
    try {
      await Workmanager().initialize(callbackDispatcher);
    } catch (e) {
      debugPrint('workmanager: $e');
    }
  }

  /// Барнома дар пеш аст — хабарҳои замина нишон дода намешаванд (дар барнома SnackBar ҳаст).
  static Future<void> setForeground(bool v) async {
    if (!supported) return;
    try {
      final p = await SharedPreferences.getInstance();
      // вақт ҳам: агар барнома ногаҳон баста шавад (бе «paused»), пас аз 30 дақиқа боз хабар меояд
      await p.setInt(_kForeground, v ? DateTime.now().millisecondsSinceEpoch : 0);
    } catch (_) {}
  }

  /// Пас аз воридшавӣ: калид, иҷозати хабар (Android 13+) ва кори замина.
  static Future<void> enable(Future<String?> Function() register) async {
    if (!supported) return;
    try {
      final p = await SharedPreferences.getInstance();
      var token = p.getString(_kToken);
      if (token == null || token.isEmpty) {
        token = await register();
        if (token == null || token.isEmpty) return;
        await p.setString(_kToken, token);
        // хабарҳои кӯҳна як бор нишон дода намешаванд — танҳо навҳо
        final rows = await _poll(token, 0);
        await p.setInt(_kLast, rows.fold<int>(0, (m, r) => _id(r) > m ? _id(r) : m));
      }
      await _initPlugin();
      await _fln
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      await Workmanager().registerPeriodicTask(
        _task,
        _task,
        frequency: const Duration(minutes: 15),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      );
    } catch (e) {
      debugPrint('notify enable: $e');
    }
  }

  /// Баромадан: кори замина қатъ ва калид дар сервер нест мешавад.
  static Future<void> disable() async {
    if (!supported) return;
    try {
      await Workmanager().cancelByUniqueName(_task);
    } catch (_) {}
    try {
      final p = await SharedPreferences.getInstance();
      final token = p.getString(_kToken);
      await p.remove(_kToken);
      await p.remove(_kLast);
      if (token != null) await _rpc('unregister_device', {'p_token': token});
    } catch (_) {}
  }

  static int _id(Map<String, dynamic> r) => r['id'] is int ? r['id'] as int : int.tryParse('${r['id']}') ?? 0;

  static Future<void> _initPlugin() async {
    if (_pluginReady) return;
    await _fln.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
    );
    _pluginReady = true;
  }

  static Future<dynamic> _rpc(String fn, Map<String, dynamic> body) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.postUrl(Uri.parse('${AppConfig.supabaseUrl}/rest/v1/rpc/$fn'));
      req.headers
        ..set('apikey', AppConfig.supabaseKey)
        ..set('Content-Type', 'application/json');
      req.add(utf8.encode(jsonEncode(body)));
      final res = await req.close().timeout(const Duration(seconds: 20));
      final text = await res.transform(utf8.decoder).join();
      if (res.statusCode >= 300) throw HttpException('${res.statusCode}');
      return text.isEmpty ? null : jsonDecode(text);
    } finally {
      client.close(force: true);
    }
  }

  static Future<List<Map<String, dynamic>>> _poll(String token, int after) async {
    final r = await _rpc('poll_notifications', {'p_token': token, 'p_after': after});
    if (r is! List) return [];
    return r.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  /// Кори замина: хабарҳои навро мегирад ва дар телефон нишон медиҳад.
  static Future<void> runBackground() async {
    final p = await SharedPreferences.getInstance();
    await p.reload(); // қиматҳои навро аз барномаи асосӣ мехонем
    final token = p.getString(_kToken);
    if (token == null || token.isEmpty) return;
    final last = p.getInt(_kLast) ?? 0;
    final rows = await _poll(token, last);
    if (rows.isEmpty) return;
    final maxId = rows.fold<int>(last, (m, r) => _id(r) > m ? _id(r) : m);
    await p.setInt(_kLast, maxId);
    final fg = p.getInt(_kForeground) ?? 0;
    if (fg > 0 && DateTime.now().millisecondsSinceEpoch - fg < 30 * 60 * 1000) return; // барнома кушода аст
    await _initPlugin();
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'shuman_main',
        'SHUMAN',
        channelDescription: 'Фармоишҳо ва паёмҳо',
        importance: Importance.high,
        priority: Priority.high,
        color: Color(0xFFC29B61),
      ),
    );
    // навтаринҳо — то 3 хабар, на зиёда
    for (final r in rows.take(3)) {
      await _fln.show(
        id: _id(r) % 100000,
        title: '${r['title'] ?? 'SHUMAN'}',
        body: '${r['body'] ?? ''}',
        notificationDetails: details,
      );
    }
  }
}

/// Ҳолати барнома: дар пеш ё дар замина.
class NotifyLifecycle with WidgetsBindingObserver {
  NotifyLifecycle() {
    PhoneNotify.setForeground(true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    PhoneNotify.setForeground(state == AppLifecycleState.resumed);
  }
}

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      WidgetsFlutterBinding.ensureInitialized();
      await PhoneNotify.runBackground();
    } catch (e) {
      debugPrint('notify bg: $e');
    }
    return true;
  });
}
