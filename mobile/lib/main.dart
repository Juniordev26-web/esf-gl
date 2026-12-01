import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';

import 'app_scope.dart';
import 'core/api_client.dart';
import 'core/auth_controller.dart';
import 'screens/admin/admin_shell.dart';
import 'screens/landlord/landlord_shell.dart';
import 'screens/login_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/tenant/tenant_shell.dart';
import 'ui/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final api = ApiClient();
  final auth = AuthController(api);
  auth.restore();
  runApp(EsfGlApp(api: api, auth: auth));
}

class EsfGlApp extends StatelessWidget {
  const EsfGlApp({super.key, required this.api, required this.auth});

  final ApiClient api;
  final AuthController auth;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      api: api,
      auth: auth,
      child: AnimatedBuilder(
        animation: auth,
        builder: (context, _) {
          return MaterialApp(
            title: 'ESF-GL',
            debugShowCheckedModeBanner: false,
            theme: buildAppTheme(),
            locale: const Locale('fr', 'FR'),
            supportedLocales: const [Locale('fr', 'FR')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: _resolveHome(),
          );
        },
      ),
    );
  }

  Widget _resolveHome() {
    if (auth.initializing) {
      return const SplashScreen();
    }
    final user = auth.user;
    if (user == null) {
      return const LoginScreen();
    }
    return switch (user.role) {
      'TENANT' => const TenantShell(),
      'LANDLORD' => const LandlordShell(),
      'SUPER_ADMIN' => const AdminShell(),
      _ => const LoginScreen(),
    };
  }
}
