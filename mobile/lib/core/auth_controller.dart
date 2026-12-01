import 'package:flutter/foundation.dart';

import 'api_client.dart';
import 'models.dart';

class AuthController extends ChangeNotifier {
  AuthController(this.api) {
    api.onSessionExpired = _onSessionExpired;
  }

  final ApiClient api;

  AppUser? _user;
  bool _initializing = true;

  AppUser? get user => _user;
  bool get initializing => _initializing;
  bool get isAuthenticated => _user != null;

  Future<void> restore() async {
    try {
      await api.restore();
      if (api.hasSession) {
        try {
          _user = await api.me();
        } catch (_) {
          await api.clearSession();
          _user = null;
        }
      }
    } finally {
      _initializing = false;
      notifyListeners();
    }
  }

  Future<void> login(String identifier, String password) async {
    final result = await api.login(identifier, password);
    _user = result.user;
    notifyListeners();
  }

  Future<void> register({
    required String fullName,
    required String phone,
    required String password,
    required String role,
    String? email,
  }) async {
    final result = await api.register(
      fullName: fullName,
      phone: phone,
      password: password,
      role: role,
      email: email,
    );
    _user = result.user;
    notifyListeners();
  }

  Future<void> logout() async {
    await api.logout();
    _user = null;
    notifyListeners();
  }

  void _onSessionExpired() {
    _user = null;
    notifyListeners();
  }
}
