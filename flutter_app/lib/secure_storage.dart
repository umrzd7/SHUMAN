import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Сессияи воридшавӣ дар анбори рамзгузоришудаи система (Android Keystore / iOS Keychain),
/// на дар SharedPreferences-и кушода.
class SecureSessionStorage extends LocalStorage {
  SecureSessionStorage();

  static const _key = 'shuman.session';
  final _s = const FlutterSecureStorage(aOptions: AndroidOptions(encryptedSharedPreferences: true));

  @override
  Future<void> initialize() async {}

  /// Агар анбор вайрон бошад (масалан, пас аз барқарорсозии телефон) — тоза мекунем, барнома намеафтад.
  Future<String?> _read() async {
    try {
      return await _s.read(key: _key);
    } catch (_) {
      try {
        await _s.deleteAll();
      } catch (_) {}
      return null;
    }
  }

  @override
  Future<bool> hasAccessToken() async => (await _read()) != null;

  @override
  Future<String?> accessToken() => _read();

  @override
  Future<void> removePersistedSession() async {
    try {
      await _s.delete(key: _key);
    } catch (_) {}
  }

  @override
  Future<void> persistSession(String persistSessionString) async {
    try {
      await _s.write(key: _key, value: persistSessionString);
    } catch (_) {
      try {
        await _s.deleteAll();
        await _s.write(key: _key, value: persistSessionString);
      } catch (_) {}
    }
  }
}
