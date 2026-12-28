import 'dart:io';

import 'package:dental_app/core/features/auth/data/auth_repository_impl.dart';
import 'package:dental_app/core/features/auth/data/remote_data_auth_source.dart';
import 'package:dental_app/core/features/auth/providers/auth_provider.dart';
import 'package:dental_app/core/features/auth/usecases/login_user.dart';
import 'package:dental_app/core/features/auth/usecases/signup_user.dart';
import 'package:dental_app/core/features/superadmin/presentation/super_admin_dashboard_page.dart';
import 'package:dental_app/core/features/superadmin/presentation/super_admin_login_page.dart';
import 'package:dental_app/core/helpers/api_client.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// Point d'entree separe de lib/main.dart : build avec
/// `flutter build apk --flavor superadmin -t lib/main_superadmin.dart` pour
/// obtenir une app a part ("Console Toulel") qui demarre directement sur la
/// console plateforme, sans passer par le splash/login tenant de l'app
/// membre. Reutilise tel quel AuthProvider et SuperAdminDashboardPage/
/// SuperAdminLoginPage de l'app principale - aucune duplication de logique.
class MyHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return super.createHttpClient(context)
      ..badCertificateCallback =
          (X509Certificate cert, String host, int port) => true;
  }
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  if (kDebugMode) {
    HttpOverrides.global = MyHttpOverrides();
  }

  final client = ApiClient.instance;
  final authRepository = AuthRepositoryImpl(AuthRemoteDataSource(client));

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => AuthProvider(
            authRepository,
            LoginUser(authRepository),
            SignupUser(authRepository),
          ),
        ),
      ],
      child: const SuperAdminApp(),
    ),
  );
}

class SuperAdminApp extends StatelessWidget {
  const SuperAdminApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Console Toulel',
      theme: ThemeData(primarySwatch: Colors.teal),
      home: const _SuperAdminGate(),
    );
  }
}

/// Restaure une session super admin deja stockee si elle est encore valide,
/// sinon affiche directement le login - pas de flot tenant/membre ici.
class _SuperAdminGate extends StatefulWidget {
  const _SuperAdminGate();

  @override
  State<_SuperAdminGate> createState() => _SuperAdminGateState();
}

class _SuperAdminGateState extends State<_SuperAdminGate> {
  late final Future<bool> _autoLoginFuture;

  @override
  void initState() {
    super.initState();
    _autoLoginFuture =
        Provider.of<AuthProvider>(context, listen: false).tryAutoLogin();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _autoLoginFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final auth = Provider.of<AuthProvider>(context, listen: false);
        final isLoggedIn = snapshot.data ?? false;
        final isSuperAdmin = isLoggedIn && auth.isSuperAdmin;

        return isSuperAdmin
            ? const SuperAdminDashboardPage()
            : const SuperAdminLoginPage();
      },
    );
  }
}
