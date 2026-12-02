import 'package:flutter/foundation.dart';

/// Configuration de l'application.
///
/// L'URL de l'API peut être remplacée au build :
/// flutter build apk --release \
///   --dart-define=API_BASE_URL=https://api.exemple.bf/api
///
/// L'utilisateur peut aussi la changer depuis l'écran de connexion :
/// le choix est alors enregistré sur l'appareil et survit aux redémarrages.
class AppConfig {
  static const String appName = 'ESF-GL';
  static const String appTagline = 'Gestion des loyers — Burkina Faso';

  static const String _override = String.fromEnvironment('API_BASE_URL');

  /// URL utilisée tant que l'utilisateur n'en a pas choisi une autre.
  static String get defaultApiBaseUrl {
    if (_override.isNotEmpty) return _override;
    // Build de distribution : l'API Render est utilisée par défaut.
    // L'utilisateur peut la remplacer depuis l'écran de connexion.
    if (kReleaseMode) return 'https://esf-gl-api.onrender.com/api';
    if (kIsWeb) return 'http://localhost:3000/api';
    // L'émulateur Android atteint la machine hôte via 10.0.2.2.
    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:3000/api';
    }
    return 'http://localhost:3000/api';
  }

  /// Conservé pour compatibilité avec le code existant.
  static String get apiBaseUrl => defaultApiBaseUrl;

  /// Normalise une URL saisie dans l'application.
  ///
  /// Accepte `https://esf-gl.exemple.bf`, `http://192.168.1.10:3000`,
  /// ou une URL complète se terminant par `/api`.
  static String? normalizeApiBaseUrl(String? input) {
    var value = input?.trim() ?? '';
    if (value.isEmpty) return null;
    if (!RegExp(r'^https?://', caseSensitive: false).hasMatch(value)) {
      value = 'https://$value';
    }

    final uri = Uri.tryParse(value);
    if (uri == null || uri.host.isEmpty) return null;
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') return null;

    var path = uri.path.replaceAll(RegExp(r'/+$'), '');
    if (!path.endsWith('/api')) path = '$path/api';

    return Uri(
      scheme: scheme,
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
      path: path,
    ).toString();
  }
}
