import 'package:dental_app/core/features/auth/data/tenant_option_model.dart';
import 'package:dental_app/core/features/auth/domain/repositories/auth_repository.dart';
import 'package:dental_app/core/helpers/api_client.dart' show ApiException;
import 'package:dental_app/core/helpers/user_storage.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:dental_app/core/features/auth/domain/entities/user_entity.dart';
import 'package:dental_app/core/features/auth/usecases/login_user.dart';
import 'package:dental_app/core/features/auth/usecases/signup_user.dart';

class AuthProvider extends ChangeNotifier {
  final AuthRepository authRepository;
  final LoginUser loginUser;
  final SignupUser signupUser;

  AuthProvider(this.authRepository, this.loginUser, this.signupUser);

  /// Traduit une erreur technique en message sûr pour l'utilisateur : ne
  /// jamais afficher le code HTTP brut ni le corps de réponse backend
  /// (JSON d'erreur, stack trace...) sur un écran d'authentification. Le
  /// détail technique reste dans les logs de debug uniquement.
  String _safeAuthError(Object e) {
    if (kDebugMode) {
      // ignore: avoid_print
      print('Auth error: $e');
    }
    if (e is ApiException) {
      switch (e.statusCode) {
        case 401:
          return 'Numéro ou mot de passe incorrect';
        case 403:
          return 'Accès refusé';
        case 404:
          return 'Compte introuvable';
        default:
          return 'Une erreur est survenue. Veuillez réessayer.';
      }
    }
    return 'Une erreur est survenue. Vérifiez votre connexion et réessayez.';
  }

  /// Traduit une erreur de changement de mot de passe : contrairement à
  /// _safeAuthError, l'utilisateur est déjà authentifié et le message
  /// backend (ex. "Mot de passe actuel incorrect") est du texte simple
  /// utile à afficher tel quel, pas un corps JSON à cacher.
  String _safePasswordChangeError(Object e) {
    if (kDebugMode) {
      // ignore: avoid_print
      print('Change password error: $e');
    }
    if (e is ApiException) {
      if (e.statusCode == 400 && e.body.isNotEmpty) {
        return e.body;
      }
      if (e.statusCode == 401) {
        return 'Session expirée, veuillez vous reconnecter';
      }
    }
    return 'Une erreur est survenue. Vérifiez votre connexion et réessayez.';
  }

  bool isLoading = false;
  User? user;
  String? error;

  /// Decode depuis le claim isSuperAdmin du JWT (jamais depuis l'objet User
  /// lui-meme, qui ne le porte pas - voir UserStorage.isSuperAdminFromToken).
  bool isSuperAdmin = false;

  /// Non vide quand plusieurs caisses correspondent au numéro saisi : l'UI
  /// doit alors proposer un choix avant de terminer la connexion.
  List<TenantOption>? tenantChoices;

  String? _pendingEmail;
  String? _pendingPassword;

  bool get canModify => user?.role.isAdmin ?? false;
  bool get isUser => user?.role.isUser ?? false;
  bool get isComptable => user?.role.isComptable ?? false;

  /// Restaure la session si un token valide est déjà stocké localement.
  Future<bool> tryAutoLogin() async {
    final token = await UserStorage.getToken();
    if (token == null || !UserStorage.isTokenValid(token)) {
      if (token != null) await UserStorage.clear();
      return false;
    }

    final storedUser = await UserStorage.getUser();
    if (storedUser == null) return false;

    user = storedUser;
    isSuperAdmin = UserStorage.isSuperAdminFromToken(token);
    notifyListeners();
    return true;
  }

  /// Connexion console plateforme : contrairement a login(), pas de
  /// resolveTenants (le super admin n'a aucun Membership) - on se connecte
  /// directement sur le sous-domaine reserve a la plateforme.
  Future<bool> loginAsSuperAdmin(String email, String password) async {
    isLoading = true;
    error = null;
    notifyListeners();

    try {
      await UserStorage.saveSubdomain('admin');
      final loggedInUser = await loginUser(email, password);
      final token = loggedInUser.token;
      if (token == null || !UserStorage.isSuperAdminFromToken(token)) {
        error = "Ce compte n'est pas un compte super admin";
        return false;
      }

      user = loggedInUser;
      isSuperAdmin = true;
      await UserStorage.saveUser(user!, token);
      notifyListeners();
      return true;
    } catch (e) {
      error = _safeAuthError(e);
      return false;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// Le gateway exige un tenant résolu sur chaque requête, mais l'écran de
  /// login ne le connaît pas — on le retrouve d'abord via les Membership
  /// actifs du numéro saisi (voir POST /auth/resolve-tenant), avant de se
  /// connecter réellement.
  Future<bool> login(String email, String password) async {
    isLoading = true;
    error = null;
    tenantChoices = null;
    notifyListeners();

    try {
      final options = await authRepository.resolveTenants(email);

      if (options.isEmpty) {
        error = "Aucune caisse trouvée pour ce numéro";
        return false;
      }

      if (options.length > 1) {
        tenantChoices = options;
        _pendingEmail = email;
        _pendingPassword = password;
        return false;
      }

      return await _loginWithSubdomain(options.first.subdomain, email, password);
    } catch (e) {
      error = _safeAuthError(e);
      return false;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// Termine la connexion après que l'utilisateur a choisi sa caisse parmi
  /// [tenantChoices].
  Future<bool> loginWithChosenTenant(TenantOption option) async {
    final email = _pendingEmail;
    final password = _pendingPassword;
    if (email == null || password == null) return false;

    isLoading = true;
    tenantChoices = null;
    notifyListeners();

    try {
      return await _loginWithSubdomain(option.subdomain, email, password);
    } catch (e) {
      error = _safeAuthError(e);
      return false;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> _loginWithSubdomain(
      String subdomain, String email, String password) async {
    await UserStorage.saveSubdomain(subdomain);
    user = await loginUser(email, password);
    error = null;
    if (user != null) {
      isSuperAdmin = UserStorage.isSuperAdminFromToken(user!.token!);
      await UserStorage.saveUser(user!, user!.token!);
    }
    notifyListeners();
    return true;
  }

  bool isChangingPassword = false;
  String? passwordChangeError;

  /// Change le mot de passe du compte connecté. Retourne true en cas de
  /// succès ; sinon [passwordChangeError] porte un message affichable.
  Future<bool> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final currentUser = user;
    if (currentUser == null) {
      passwordChangeError = 'Utilisateur non connecté';
      notifyListeners();
      return false;
    }

    isChangingPassword = true;
    passwordChangeError = null;
    notifyListeners();

    try {
      await authRepository.changePassword(
        userId: currentUser.userId,
        currentPassword: currentPassword,
        newPassword: newPassword,
      );
      return true;
    } catch (e) {
      passwordChangeError = _safePasswordChangeError(e);
      return false;
    } finally {
      isChangingPassword = false;
      notifyListeners();
    }
  }

  Future<bool> signup({
    required String tenantName,
    required String subdomain,
    required String planId,
    required String username,
    required String email,
    required String password,
  }) async {
    isLoading = true;
    error = null;
    notifyListeners();

    try {
      user = await signupUser(
        tenantName: tenantName,
        subdomain: subdomain.trim(),
        planId: planId,
        username: username,
        email: email,
        password: password,
      );
      // Le tenant vient d'être créé avec ce sous-domaine : on le mémorise
      // pour toutes les requêtes suivantes (même mécanisme que login()).
      await UserStorage.saveSubdomain(subdomain.trim());
      if (user != null) {
        await UserStorage.saveUser(user!, user!.token!);
      }
      notifyListeners();
      return true;
    } catch (e) {
      error = _safeAuthError(e);
      return false;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }
}
