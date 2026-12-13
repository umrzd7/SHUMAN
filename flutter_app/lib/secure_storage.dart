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

  @override
  Future<bool> hasAccessToken() async => (await _s.read(key: _key)) != null;

  @override
  Future<String?> accessToken() => _s.read(key: _key);

  @override
  Future<void> removePersistedSession() => _s.delete(key: _key);

  @override
  Future<void> persistSession(String persistSessionString) => _s.write(key: _key, value: persistSessionString);
}
