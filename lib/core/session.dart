import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'api.dart';
import 'push.dart';
import 'realtime.dart';

/// Signed-in state, the API client and the realtime connection.
class Session extends ChangeNotifier {
  final api = ApiClient();
  final realtime = Realtime();
  final _storage = const FlutterSecureStorage();

  Map<String, dynamic>? me;
  bool ready = false;
  ThemeMode themeMode = ThemeMode.system;

  bool get signedIn => api.token != null && me != null;
  String get firstName => ((me?['name'] as String?) ?? '').split(' ').first;

  Future<void> load() async {
    final saved = await _storage.read(key: 'theme');
    themeMode = ThemeMode.values.firstWhere((m) => m.name == saved, orElse: () => ThemeMode.system);
    final token = await _storage.read(key: 'token');
    if (token != null) {
      api.token = token;
      try {
        me = await api.get('/me');
        realtime.connect(token);
        unawaited(Push.instance.register(api));
      } on ApiException catch (e) {
        if (e.status == 401 || e.status == 403) await logout(notify: false, sessionValid: false);
      }
    }
    ready = true;
    notifyListeners();
  }

  /// Returns the development code when the API runs with OTP_DEV_ECHO.
  Future<String?> requestOtp(String phone) async {
    final res = await api.post('/auth/otp/request', {'phone': phone});
    return res['devCode'] as String?;
  }

  Future<void> verifyOtp(String phone, String code) async {
    final res = await api.post('/auth/otp/verify', {'phone': phone, 'code': code, 'app': 'passenger'});
    final token = res['token'] as String;
    api.token = token;
    await _storage.write(key: 'token', value: token);
    me = await api.get('/me');
    realtime.connect(token);
    unawaited(Push.instance.register(api));
    notifyListeners();
  }

  Future<void> updateName(String name) async {
    me = await api.patch('/me', {'name': name});
    notifyListeners();
  }

  Future<void> setTheme(ThemeMode mode) async {
    themeMode = mode;
    await _storage.write(key: 'theme', value: mode.name);
    notifyListeners();
  }

  Future<void> logout({bool notify = true, bool sessionValid = true}) async {
    if (sessionValid) await Push.instance.unregister(api);
    realtime.disconnect();
    api.token = null;
    me = null;
    await _storage.delete(key: 'token');
    if (notify) notifyListeners();
  }
}
