import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'config.dart';
import 'models.dart';

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode = 0});

  final String message;
  final int statusCode;

  @override
  String toString() => message;
}

class UploadFile {
  const UploadFile({
    required this.bytes,
    required this.filename,
    required this.mimeType,
  });

  final Uint8List bytes;
  final String filename;
  final String mimeType;
}

/// Client HTTP de l'API ESF-GL : jetons, rafraîchissement automatique,
/// envoi de fichiers et téléchargement des reçus.
class ApiClient {
  ApiClient({String? baseUrl}) : baseUrl = baseUrl ?? AppConfig.apiBaseUrl;

  /// Modifiable à chaud depuis l'écran de connexion.
  String baseUrl;
  final http.Client _client = http.Client();

  static const _baseUrlKey = 'esfgl.apiBaseUrl';
  static const _accessKey = 'esfgl.accessToken';
  static const _refreshKey = 'esfgl.refreshToken';
  static const _userKey = 'esfgl.user';

  /// Coffre chiffré Android (Keystore) pour les jetons de session.
  static const _secure = FlutterSecureStorage();

  String? _accessToken;
  String? _refreshToken;
  Future<bool>? _refreshing;

  /// Appelé lorsque la session ne peut plus être rafraîchie.
  void Function()? onSessionExpired;

  bool get hasSession =>
      (_accessToken?.isNotEmpty ?? false) &&
      (_refreshToken?.isNotEmpty ?? false);

  // ---------------------------------------------------------------- session

  Future<void> restore() async {
    final prefs = await SharedPreferences.getInstance();
    final savedUrl = AppConfig.normalizeApiBaseUrl(prefs.getString(_baseUrlKey));
    if (savedUrl != null) baseUrl = savedUrl;

    final secureAccess = await _readSecure(_accessKey);
    final secureRefresh = await _readSecure(_refreshKey);
    final legacyAccess = prefs.getString(_accessKey);
    final legacyRefresh = prefs.getString(_refreshKey);

    if (secureAccess != null) {
      _accessToken = secureAccess;
      _refreshToken = secureRefresh;
    } else if (legacyAccess != null) {
      // Migration depuis l'ancien stockage en clair.
      _accessToken = legacyAccess;
      _refreshToken = legacyRefresh;
      await _persistToken(_accessKey, legacyAccess);
      if (legacyRefresh != null) {
        await _persistToken(_refreshKey, legacyRefresh);
      }
      await prefs.remove(_accessKey);
      await prefs.remove(_refreshKey);
    }
  }

  /// Change le serveur et invalide la session courante : les jetons appartiennent
  /// à l'ancien serveur et ne doivent pas être réutilisés ailleurs.
  Future<void> setBaseUrl(String url) async {
    final normalized = AppConfig.normalizeApiBaseUrl(url);
    if (normalized == null) {
      throw ApiException(
        'Adresse du serveur invalide. Utilisez une URL complète, '
        'par exemple https://esf-gl.exemple.bf/api',
      );
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_baseUrlKey, normalized);
    baseUrl = normalized;
    await clearSession();
  }

  Future<AppUser?> cachedUser() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_userKey);
    if (raw == null) return null;
    try {
      return AppUser.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<String?> _readSecure(String key) async {
    try {
      return await _secure.read(key: key);
    } catch (_) {
      return null;
    }
  }

  /// Écrit dans le coffre chiffré ; en cas d'échec (plateforme non prise en
  /// charge), replie sur les préférences pour ne pas bloquer la connexion.
  Future<void> _persistToken(String key, String value) async {
    var secured = false;
    try {
      await _secure.write(key: key, value: value);
      secured = true;
    } catch (_) {
      secured = false;
    }
    final prefs = await SharedPreferences.getInstance();
    if (secured) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, value);
    }
  }

  Future<void> _deleteToken(String key) async {
    try {
      await _secure.delete(key: key);
    } catch (_) {
      // Ignoré : on supprime aussi la copie de repli ci-dessous.
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }

  Future<void> _saveSession(AuthResult result) async {
    _accessToken = result.accessToken;
    _refreshToken = result.refreshToken;
    await _persistToken(_accessKey, result.accessToken);
    await _persistToken(_refreshKey, result.refreshToken);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_userKey, jsonEncode(result.user.toJson()));
  }

  Future<void> clearSession() async {
    _accessToken = null;
    _refreshToken = null;
    await _deleteToken(_accessKey);
    await _deleteToken(_refreshKey);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_userKey);
  }

  // ------------------------------------------------------------------- auth

  Future<LoginOutcome> login(String identifier, String password) async {
    final data = await _request(
      'POST',
      '/auth/login',
      body: {'identifier': identifier.trim(), 'password': password},
    );
    final outcome = LoginOutcome.fromJson(data as Map<String, dynamic>);
    if (outcome.session != null) {
      await _saveSession(outcome.session!);
    }
    return outcome;
  }

  Future<AuthResult> verifyTwoFactor(String challengeToken, String code) async {
    final data = await _request(
      'POST',
      '/auth/2fa/verify',
      body: {'challengeToken': challengeToken, 'code': code},
    );
    final result = AuthResult.fromJson(data as Map<String, dynamic>);
    await _saveSession(result);
    return result;
  }

  Future<AuthResult> changePassword(
    String currentPassword,
    String newPassword,
  ) async {
    final data = await _request(
      'POST',
      '/auth/change-password',
      body: {
        'currentPassword': currentPassword,
        'newPassword': newPassword,
      },
    );
    final result = AuthResult.fromJson(data as Map<String, dynamic>);
    await _saveSession(result);
    return result;
  }

  Future<Map<String, dynamic>> forgotPassword(String identifier) async {
    final data = await _request(
      'POST',
      '/auth/forgot-password',
      body: {'identifier': identifier.trim()},
    );
    return data as Map<String, dynamic>;
  }

  Future<void> resetPassword({
    required String identifier,
    required String code,
    required String newPassword,
  }) async {
    await _request(
      'POST',
      '/auth/reset-password',
      body: {
        'identifier': identifier.trim(),
        'code': code,
        'newPassword': newPassword,
      },
    );
  }

  Future<TwoFactorStatus> twoFactorStatus() async {
    final data = await _request('GET', '/auth/2fa/status');
    return TwoFactorStatus.fromJson(data as Map<String, dynamic>);
  }

  Future<TwoFactorSetup> setupTwoFactor() async {
    final data = await _request('POST', '/auth/2fa/setup');
    return TwoFactorSetup.fromJson(data as Map<String, dynamic>);
  }

  Future<void> enableTwoFactor(String code) async {
    await _request('POST', '/auth/2fa/enable', body: {'code': code});
  }

  Future<void> disableTwoFactor(String password, String code) async {
    await _request(
      'POST',
      '/auth/2fa/disable',
      body: {'password': password, 'code': code},
    );
  }

  Future<AuthResult> register({
    required String fullName,
    required String phone,
    required String password,
    required String role,
    String? email,
  }) async {
    final data = await _request(
      'POST',
      '/auth/register',
      body: {
        'fullName': fullName.trim(),
        'phone': phone.trim(),
        'password': password,
        'role': role,
        if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
      },
    );
    final result = AuthResult.fromJson(data as Map<String, dynamic>);
    await _saveSession(result);
    return result;
  }

  Future<AppUser> me() async {
    final data = await _request('GET', '/auth/me');
    return AppUser.fromJson(data as Map<String, dynamic>);
  }

  Future<void> logout() async {
    final token = _refreshToken;
    if (token != null) {
      try {
        await _request('POST', '/auth/logout', body: {'refreshToken': token});
      } catch (_) {
        // La déconnexion locale reste valable même hors ligne.
      }
    }
    await clearSession();
  }

  Future<bool> _refresh() {
    final pending = _refreshing;
    if (pending != null) return pending;

    final future = _performRefresh();
    _refreshing = future;
    return future.whenComplete(() => _refreshing = null);
  }

  Future<bool> _performRefresh() async {
    final token = _refreshToken;
    if (token == null) return false;

    try {
      final response = await _client
          .post(
            Uri.parse('$baseUrl/auth/refresh'),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode({'refreshToken': token}),
          )
          .timeout(const Duration(seconds: 30));

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final result = AuthResult.fromJson(
          jsonDecode(response.body) as Map<String, dynamic>,
        );
        await _saveSession(result);
        return true;
      }
    } catch (_) {
      // Ignoré : la session sera invalidée ci-dessous.
    }

    await clearSession();
    onSessionExpired?.call();
    return false;
  }

  // -------------------------------------------------------------- transport

  Future<dynamic> get(String path, {Map<String, String>? query}) =>
      _request('GET', path, query: query);

  Future<dynamic> post(String path, {Object? body}) =>
      _request('POST', path, body: body);

  Future<dynamic> patch(String path, {Object? body}) =>
      _request('PATCH', path, body: body);

  Future<dynamic> delete(String path) => _request('DELETE', path);

  Future<dynamic> upload(
    String path, {
    required Map<String, String> fields,
    UploadFile? file,
    String fileField = 'proof',
  }) async {
    Future<http.Response> send() async {
      final request = http.MultipartRequest('POST', Uri.parse('$baseUrl$path'));
      request.headers['Accept'] = 'application/json';
      if (_accessToken != null) {
        request.headers['Authorization'] = 'Bearer $_accessToken';
      }
      request.fields.addAll(fields);
      if (file != null) {
        request.files.add(
          http.MultipartFile.fromBytes(
            fileField,
            file.bytes,
            filename: file.filename,
            contentType: MediaType.parse(file.mimeType),
          ),
        );
      }
      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 60));
      return http.Response.fromStream(streamed);
    }

    http.Response response;
    try {
      response = await send();
      if (response.statusCode == 401 && await _refresh()) {
        response = await send();
      }
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException(
        'Envoi impossible ($baseUrl). Vérifiez le réseau et l’adresse du serveur.',
      );
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return _decode(response);
    }
    throw _errorFrom(response);
  }

  Future<Uint8List> download(String path) async {
    Future<http.Response> send() async {
      final request = http.Request('GET', Uri.parse('$baseUrl$path'));
      request.headers['Accept'] = 'application/pdf';
      if (_accessToken != null) {
        request.headers['Authorization'] = 'Bearer $_accessToken';
      }
      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 60));
      return http.Response.fromStream(streamed);
    }

    http.Response response;
    try {
      response = await send();
      if (response.statusCode == 401 && await _refresh()) {
        response = await send();
      }
    } catch (_) {
      throw ApiException(
        'Téléchargement impossible ($baseUrl). '
        'Vérifiez le réseau et l’adresse du serveur.',
      );
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response.bodyBytes;
    }
    throw _errorFrom(response);
  }

  Future<dynamic> _request(
    String method,
    String path, {
    Object? body,
    Map<String, String>? query,
    bool retry = true,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final finalUri = query == null || query.isEmpty
        ? uri
        : uri.replace(queryParameters: query);

    final request = http.Request(method, finalUri);
    request.headers['Accept'] = 'application/json';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    if (_accessToken != null) {
      request.headers['Authorization'] = 'Bearer $_accessToken';
    }

    late http.Response response;
    try {
      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 60));
      response = await http.Response.fromStream(streamed);
    } on TimeoutException {
      throw ApiException('Le serveur met trop de temps à répondre.');
    } catch (_) {
      throw ApiException(
        'Connexion au serveur impossible ($baseUrl).\n'
        'Vérifiez le réseau et l’adresse du serveur.',
      );
    }

    final isAuthEndpoint = path.startsWith('/auth/login') ||
        path.startsWith('/auth/register') ||
        path.startsWith('/auth/refresh') ||
        path.startsWith('/auth/logout');

    if (response.statusCode == 401 && retry && !isAuthEndpoint) {
      if (await _refresh()) {
        return _request(method, path, body: body, query: query, retry: false);
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return _decode(response);
    }
    throw _errorFrom(response);
  }

  dynamic _decode(http.Response response) {
    if (response.bodyBytes.isEmpty) return null;
    final text = utf8.decode(response.bodyBytes);
    if (text.isEmpty) return null;
    try {
      return jsonDecode(text);
    } catch (_) {
      return text;
    }
  }

  ApiException _errorFrom(http.Response response) {
    var message = 'Une erreur est survenue (${response.statusCode}).';
    try {
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (data is Map<String, dynamic>) {
        final raw = data['message'];
        if (raw is String && raw.isNotEmpty) {
          message = raw;
        } else if (raw is List && raw.isNotEmpty) {
          message = raw.map((e) => e.toString()).join('\n');
        }
      }
    } catch (_) {
      // Corps non JSON : on garde le message générique.
    }
    return ApiException(message, statusCode: response.statusCode);
  }
}
