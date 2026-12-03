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

  Future<LoginOutcome> login(String identifier, String password) async {
    final outcome = await api.login(identifier, password);
    final session = outcome.session;
    if (session != null) {
      _user = session.user;
      notifyListeners();
    }
    return outcome;
  }

  Future<void> verifyTwoFactor(String challengeToken, String code) async {
    final result = await api.verifyTwoFactor(challengeToken, code);
    _user = result.user;
    notifyListeners();
  }

  Future<void> changePassword(String current, String next) async {
    final result = await api.changePassword(current, next);
    _user = result.user;
    notifyListeners();
  }

  Future<void> register({
    required String fullName,
    required String phone,
    required String email,
    required String password,
    required String role,
  }) async {
    final result = await api.register(
      fullName: fullName,
      phone: phone,
      email: email,
      password: password,
      role: role,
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
